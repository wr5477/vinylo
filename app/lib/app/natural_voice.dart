import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'platform_services.dart' show LocalLlama;

/// The two people who read aloud, by their place in the model's voice file.
enum Voice {
  f1(0),
  m2(6);

  final int speaker;
  const Voice(this.speaker);
  Voice get other => this == f1 ? m2 : f1;
}

/// The natural voice's files, part of the app: Supertonic 3 with 8-bit weights (tools/voice). The
/// weights are under OpenRAIL-M (assets/licenses).
class VoiceModel {
  /// New for every change of the files, so that the phone's copy is replaced.
  static const _version = '1';
  static const files = <String, int>{
    'duration_predictor.onnx': 3700147,
    'text_encoder.onnx': 9731456,
    'tts.json': 8253,
    'unicode_indexer.bin': 262144,
    'vector_estimator.onnx': 65858951,
    'vocoder.onnx': 25819210,
    'voice.bin': 517168,
  };

  /// Where the copy goes; null where there is no natural voice, such as in tests.
  static Directory? baseDir;
  static Future<String>? _installing;

  /// The folder with the files. The model is read from real files: iOS keeps the app's own that way,
  /// Android needs a copy, made once.
  static Future<String> install() => _installing ??= _install().whenComplete(() => _installing = null);

  static bool _whole(String dir) => files.entries.every((f) => FileStat.statSync('$dir/${f.key}').size == f.value);

  static Future<String> _install() async {
    if (Platform.isIOS) {
      final own = '${File(Platform.resolvedExecutable).parent.path}/Frameworks/App.framework/flutter_assets/assets/voice';
      if (_whole(own)) return own;
    }
    final all = Directory('${baseDir!.path}/Voice'), dir = Directory('${all.path}/$_version');
    if (_whole(dir.path)) return dir.path;
    if (all.existsSync()) await all.delete(recursive: true);
    await dir.create(recursive: true);
    for (final name in files.keys) {
      final d = await rootBundle.load('assets/voice/$name');
      final part = File('${dir.path}/$name.part');
      await part.writeAsBytes(d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes), flush: true);
      await part.rename('${dir.path}/$name');
      await LocalLlama.excludeFromBackup('${dir.path}/$name');
    }
    if (!_whole(dir.path)) throw FileSystemException('incomplete', dir.path);
    return dir.path;
  }
}

class _Job {
  final String text;
  final Voice voice;
  bool wanted; // the user is waiting for it, not only prepared
  final done = Completer<Uint8List?>();
  final String? language;
  final bool slow;
  _Job(this.text, this.voice, this.wanted, this.language, this.slow);
  (String, Voice, String?, bool) get key => (text, voice, language, slow);
}

/// Makes speech on the phone, one text at a time, in an isolate of its own. The last few sounds stay
/// in memory only. The model is let go after a while without work.
class NaturalVoice {
  NaturalVoice({this.library});
  static NaturalVoice instance = NaturalVoice();

  /// Where the native library is, for tests off the phone.
  final String? library;

  static const _steps = 8;
  static const _kept = 12, _ahead = 3;
  static const _idle = Duration(minutes: 2);

  final _sounds = <(String, Voice, String?, bool), _Job>{}; // the oldest first
  final _queue = <_Job>[];
  _Job? _current;
  SendPort? _worker;
  ReceivePort? _port;
  Timer? _rest;
  bool _broken = false;

  bool get ready => !_broken && VoiceModel.baseDir != null;

  /// How fast a slow reading goes (QA #148, "말이 너무 빠르다").
  static const slowSpeed = 0.7;

  /// [text] as a WAV file, or null when it couldn't be made. What the user waits for goes first.
  /// [language] ('es') when the letters alone don't tell it.
  /// [slow]: at [slowSpeed], for a line heard again (QA #148).
  Future<Uint8List?> make(String text, Voice voice, {bool wanted = false, String? language, bool slow = false}) {
    if (!ready) return Future.value();
    final key = (text, voice, language, slow);
    var job = _sounds.remove(key);
    if (job == null) {
      job = _Job(text, voice, wanted, language, slow);
      _queue.add(job);
    }
    _sounds[key] = job;
    if (wanted) {
      job.wanted = true;
      if (_queue.remove(job)) _queue.insert(0, job);
    }
    // Only the newest few are worth preparing.
    final ahead = _queue.where((j) => !j.wanted).toList();
    for (final old in ahead.take(max(0, ahead.length - _ahead))) {
      _queue.remove(old);
      _finish(old, null);
    }
    for (final k in _sounds.keys.take(max(0, _sounds.length - _kept)).toList()) {
      if (_sounds[k]!.done.isCompleted) _sounds.remove(k);
    }
    _next();
    return job.done.future;
  }

  void _finish(_Job job, Uint8List? wav) {
    final key = job.key;
    if (wav == null && identical(_sounds[key], job)) _sounds.remove(key);
    if (!job.done.isCompleted) job.done.complete(wav);
  }

  void _next() {
    if (_current != null || _queue.isEmpty) return;
    _rest?.cancel();
    _current = _queue.removeAt(0);
    if (_worker != null) {
      _send();
    } else if (_port == null) {
      _start();
    }
  }

  void _send() {
    final job = _current;
    if (job != null) _worker!.send((job.text, job.voice.speaker, languageOf(job.text, job.language), job.slow ? slowSpeed : 1.0));
  }

  void _start() {
    final port = _port = ReceivePort();
    port.listen((m) {
      if (!identical(port, _port)) {
        // A worker that was let go while it started.
        if (m is SendPort) m.send(null);
        port.close();
        return;
      }
      switch (m) {
        case final SendPort p:
          _worker = p;
          _send();
        case final TransferableTypedData d:
          _made(d.materialize().asUint8List());
        case 'empty':
          _made(null);
        default: // the model couldn't be loaded, or the isolate died
          debugPrint('natural voice: $m');
          reset(broken: true);
          port.close();
      }
    });
    VoiceModel.install().then<void>((dir) async {
      if (!identical(port, _port)) return port.close();
      await Isolate.spawn(_work, (port.sendPort, dir, library), onError: port.sendPort, errorsAreFatal: true);
    }).catchError((Object e) {
      port.close();
      if (!identical(port, _port)) return;
      debugPrint('natural voice: $e');
      reset(broken: true);
    });
  }

  void _made(Uint8List? wav) {
    final job = _current;
    _current = null;
    if (job != null) _finish(job, wav);
    if (_queue.isEmpty) {
      _rest?.cancel();
      _rest = Timer(_idle, _letGo);
    } else {
      _next();
    }
  }

  void _letGo() {
    _rest?.cancel();
    if (_worker != null) {
      _worker!.send(null);
      _port?.close();
    }
    // A worker that is still starting is told to stop when it reports (see _start).
    _worker = null;
    _port = null;
  }

  /// Forgets everything.
  void reset({bool broken = false}) {
    _broken = broken;
    final jobs = [?_current, ..._queue];
    _current = null;
    _queue.clear();
    _letGo();
    for (final j in jobs) {
      _finish(j, null);
    }
    _sounds.clear();
  }

  static void _work((SendPort, String, String?) args) {
    final (out, dir, library) = args;
    sherpa.initBindings(library);
    final tts = sherpa.OfflineTts(sherpa.OfflineTtsConfig(
      model: sherpa.OfflineTtsModelConfig(
        supertonic: sherpa.OfflineTtsSupertonicModelConfig(
          durationPredictor: '$dir/duration_predictor.onnx',
          textEncoder: '$dir/text_encoder.onnx',
          vectorEstimator: '$dir/vector_estimator.onnx',
          vocoder: '$dir/vocoder.onnx',
          ttsJson: '$dir/tts.json',
          unicodeIndexer: '$dir/unicode_indexer.bin',
          voiceStyle: '$dir/voice.bin',
        ),
        numThreads: 2,
        debug: false,
      ),
    ));
    final jobs = ReceivePort();
    jobs.listen((m) {
      if (m == null) {
        tts.free();
        jobs.close();
        return;
      }
      final (text, speaker, language, speed) = m as (String, int, String, double);
      final clock = Stopwatch()..start();
      final a = tts.generateWithConfig(
        text: text,
        config: sherpa.OfflineTtsGenerationConfig(sid: speaker, numSteps: _steps, speed: speed, extra: {'lang': language}),
      );
      // Only the time: the text may be a lyric.
      debugPrint('natural voice: speaker $speaker, ${clock.elapsedMilliseconds} ms');
      out.send(a.samples.isEmpty ? 'empty' : TransferableTypedData.fromList([toWav(a.samples, a.sampleRate)]));
    });
    out.send(jobs.sendPort);
  }

  static String languageOf(String text, [String? language]) => RegExp(r'[가-힣]').hasMatch(text) ? 'ko' : (language == 'es' ? 'es' : 'en');

  /// 16-bit WAV without the silence around the speech, so it sounds at once, and about as loud as the
  /// phone's own voice (the model speaks softly).
  @visibleForTesting
  static Uint8List toWav(Float32List s, int rate) {
    var peak = 0.0;
    for (final x in s) {
      peak = max(peak, x.abs());
    }
    final quiet = peak * 0.01;
    var from = s.indexWhere((x) => x.abs() > quiet), to = s.lastIndexWhere((x) => x.abs() > quiet) + 1;
    from = max(0, from - rate * 50 ~/ 1000);
    to = min(s.length, to + rate * 120 ~/ 1000);
    final gain = peak == 0 ? 1.0 : min(3.0, 0.9 / peak);
    final n = to - from;
    final d = ByteData(44 + n * 2);
    void tag(int at, String t) {
      for (var i = 0; i < 4; i++) {
        d.setUint8(at + i, t.codeUnitAt(i));
      }
    }

    tag(0, 'RIFF');
    d.setUint32(4, 36 + n * 2, Endian.little);
    tag(8, 'WAVE');
    tag(12, 'fmt ');
    d.setUint32(16, 16, Endian.little);
    d.setUint16(20, 1, Endian.little); // PCM
    d.setUint16(22, 1, Endian.little); // mono
    d.setUint32(24, rate, Endian.little);
    d.setUint32(28, rate * 2, Endian.little);
    d.setUint16(32, 2, Endian.little);
    d.setUint16(34, 16, Endian.little);
    tag(36, 'data');
    d.setUint32(40, n * 2, Endian.little);
    for (var i = 0; i < n; i++) {
      d.setInt16(44 + i * 2, (s[from + i] * gain * 32767).round().clamp(-32768, 32767), Endian.little);
    }
    return d.buffer.asUint8List();
  }
}
