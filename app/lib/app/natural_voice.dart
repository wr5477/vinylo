import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../core/llm.dart' show CancelledException;
import 'platform_services.dart' show LocalLlama;

/// The two people who read aloud, by their place in the model's voice file.
enum Voice {
  f1(0),
  m2(6);

  final int speaker;
  const Voice(this.speaker);
  Voice get other => this == f1 ? m2 : f1;
}

/// The natural voice's files: Supertonic 3, int8, as packed by the sherpa-onnx author (145 MB).
/// Optional; without them the phone's own voice reads. Each file resumes from a `.part` and is
/// checked against its hash. The weights are under OpenRAIL-M (assets/licenses).
class VoiceModel {
  static const _revision = 'cca5a0e6c96e1d2c720986bf7e75fcc81dee3ae4';
  static const _repo = 'https://huggingface.co/csukuangfj2/sherpa-onnx-supertonic-3-tts-int8-2026-05-11/resolve/$_revision';
  static const files = <String, (int, String)>{
    'tts.json': (8253, '42078d3aef1cd43ab43021f3c54f47d2d75ceb4e75f627f118890128b06a0d09'),
    'unicode_indexer.bin': (262144, '8402ca48e5189a8950138580b0fff64db6f072f24ac07cd54ba8b2fbb9883b30'),
    'voice.bin': (517168, '67d5209b0ee8ce6c74105ffbe12fe6a7628aea3b4ba2fcb308a4a67938a93ce8'),
    'duration_predictor.int8.onnx': (3700147, 'c3eb91414d5ff8a7a239b7fe9e34e7e2bf8a8140d8375ffb14718b1c639325db'),
    'vocoder.int8.onnx': (25991073, 'e923d60f53f95eb1ce235f1dc33ec56d9c057823c96fa6f8acf98f32b0da6152'),
    'text_encoder.int8.onnx': (36416150, 'c7befd5ea8c3119769e8a6c1486c4edc6a3bc8365c67621c881bbb774b9902ff'),
    'vector_estimator.int8.onnx': (78400833, '20cd86fa5c6effedfda0e7cffe5b0569ca401c440a0c3a1d72bf39286c0db3fd'),
  };
  static final int totalBytes = files.values.fold(0, (n, f) => n + f.$1);

  static Directory? baseDir;
  static String get path => '${baseDir!.path}/Voice';

  /// 0 to 1 while downloading, else null. It outlives the settings screen.
  static final progress = ValueNotifier<double?>(null);
  static bool _cancel = false;

  static bool get isInstalled =>
      baseDir != null && files.entries.every((f) => FileStat.statSync('$path/${f.key}').size == f.value.$1);

  static void cancelDownload() => _cancel = true;

  static Future<void> download({http.Client? client}) async {
    if (progress.value != null) return;
    _cancel = false;
    progress.value = 0;
    final web = client ?? http.Client();
    try {
      Directory(path).createSync(recursive: true);
      var before = 0;
      for (final MapEntry(key: name, value: (size, hash)) in files.entries) {
        final file = File('$path/$name');
        if (!file.existsSync() || file.lengthSync() != size) {
          await _fetch(web, name, file, size, hash, (got) => progress.value = (before + got) / totalBytes);
        }
        before += size;
        progress.value = before / totalBytes;
      }
      NaturalVoice.instance.reset();
    } finally {
      web.close();
      progress.value = null;
    }
  }

  static Future<void> _fetch(http.Client web, String name, File file, int size, String hash, void Function(int) got) async {
    final part = File('${file.path}.part');
    var have = part.existsSync() ? part.lengthSync() : 0;
    if (have < size) {
      final req = http.Request('GET', Uri.parse('$_repo/$name'));
      if (have > 0) req.headers['range'] = 'bytes=$have-';
      final res = await web.send(req);
      if (res.statusCode != 200 && res.statusCode != 206) throw HttpException('HTTP ${res.statusCode}');
      if (res.statusCode == 200) have = 0;
      final sink = part.openWrite(mode: have > 0 ? FileMode.append : FileMode.write);
      try {
        await for (final chunk in res.stream) {
          if (_cancel) throw const CancelledException();
          sink.add(chunk);
          got(have += chunk.length);
        }
      } finally {
        await sink.close();
      }
    }
    if (part.lengthSync() < size) throw FileSystemException('incomplete', name);
    if (part.lengthSync() != size || '${await sha256.bind(part.openRead()).first}' != hash) {
      part.deleteSync();
      throw FileSystemException('checksum mismatch', name);
    }
    part.renameSync(file.path);
    await LocalLlama.excludeFromBackup(file.path);
  }

  static void delete() {
    _cancel = true;
    NaturalVoice.instance.reset();
    try {
      if (baseDir != null && Directory(path).existsSync()) Directory(path).deleteSync(recursive: true);
    } catch (_) {}
  }
}

class _Job {
  final String text;
  final Voice voice;
  bool wanted; // the user is waiting for it, not only prepared
  final done = Completer<Uint8List?>();
  _Job(this.text, this.voice, this.wanted);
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

  final _sounds = <(String, Voice), _Job>{}; // the oldest first
  final _queue = <_Job>[];
  _Job? _current;
  SendPort? _worker;
  ReceivePort? _port;
  Timer? _rest;
  bool _broken = false;

  bool get ready => !_broken && VoiceModel.isInstalled;

  /// [text] as a WAV file, or null when it couldn't be made. What the user waits for goes first.
  Future<Uint8List?> make(String text, Voice voice, {bool wanted = false}) {
    if (!ready) return Future.value();
    final key = (text, voice);
    var job = _sounds.remove(key);
    if (job == null) {
      job = _Job(text, voice, wanted);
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
    final key = (job.text, job.voice);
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
    if (job != null) _worker!.send((job.text, job.voice.speaker));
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
    Isolate.spawn(_work, (port.sendPort, VoiceModel.path, library), onError: port.sendPort, errorsAreFatal: true)
        .then<void>((_) {}, onError: (Object e) {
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

  /// Forgets everything, such as when the files change.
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
          durationPredictor: '$dir/duration_predictor.int8.onnx',
          textEncoder: '$dir/text_encoder.int8.onnx',
          vectorEstimator: '$dir/vector_estimator.int8.onnx',
          vocoder: '$dir/vocoder.int8.onnx',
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
      final (text, speaker) = m as (String, int);
      final clock = Stopwatch()..start();
      final a = tts.generateWithConfig(
        text: text,
        config: sherpa.OfflineTtsGenerationConfig(sid: speaker, numSteps: _steps, extra: {'lang': languageOf(text)}),
      );
      // Only the time: the text may be a lyric.
      debugPrint('natural voice: ${clock.elapsedMilliseconds} ms');
      out.send(a.samples.isEmpty ? 'empty' : TransferableTypedData.fromList([toWav(a.samples, a.sampleRate)]));
    });
    out.send(jobs.sendPort);
  }

  static String languageOf(String text) => RegExp(r'[가-힣]').hasMatch(text) ? 'ko' : 'en';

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
