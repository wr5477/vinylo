import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../core/quiz.dart';
import 'speech.dart';

/// What was heard since [Listening.start]: [texts] are the recognizer's guesses at all of it, the
/// best first. [settled] when the voice paused and the last words won't change.
typedef OnHeard = void Function(List<String> texts, bool settled);

/// The quiz's microphone: it stays on from question to question and hears lyric lines through the
/// phone's own speech recognizer. Vinylo keeps no recording. The permission is asked at the first
/// [start], not before.
///
/// Android 13 and later go through SpeechEar.kt, which makes no sound and loses nothing between two
/// hearings. Elsewhere the recognizer is started again whenever it stops.
class Listening {
  Listening._() {
    _ear.setMethodCallHandler(_fromEar);
    Speech.instance.speaking.addListener(_hush);
    Speech.instance.beforeSound = _clearForSound;
  }

  /// The microphone stops hearing before a sound plays, so it doesn't cut it (QA #147).
  Future<void> _clearForSound() async {
    if (_native) {
      _unmute?.cancel();
      await _ear.invokeMethod('mute', {'on': true}).catchError((_) => null);
    } else if (_onHeard != null && _stt.isListening) {
      _again?.cancel();
      await _stt.cancel();
    } else {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 120));
  }

  /// Replaced in tests.
  static Listening instance = Listening._();

  static const _ear = MethodChannel('vinylo/ear');
  final _stt = SpeechToText();

  /// How loud it is now, 0 to 1, for the wave on screen.
  final level = ValueNotifier<double>(0);

  int _turn = 0; // the hearing that counts; a new number forgets the ones before
  bool _native = false, _on = false;
  String? _language;
  String _line = '', _before = ''; // what was heard in the settled part
  String _now = '', _skip = ''; // the words not settled yet, and those of them said to another question
  OnHeard? _onHeard;
  VoidCallback? _onLost;
  Timer? _again, _unmute;
  int _silent = 0;

  /// Hears [line], in its language ([language] where the letters don't tell), from now on; what was heard before is forgotten. [hints] are
  /// lines it may hold; while they and the language stay the same, the phone hears on without a break. [onLost] comes when the phone gives up. False when the phone can't
  /// listen or the user said no.
  Future<bool> start(String line, {String? language, List<String> hints = const [], required OnHeard onHeard, required VoidCallback onLost}) async {
    _forget();
    final turn = _turn;
    _on = true;
    try {
      final ok = await _stt.initialize(
        options: [SpeechToText.androidNoBluetooth],
        onError: (e) => debugPrint('listening: ${e.errorMsg}'),
        onStatus: (s) {
          if (s == SpeechToText.doneStatus) _sttEnded();
        },
      );
      if (turn != _turn) return true;
      if (!ok) return false;
      _line = line;
      _language = language;
      _before = '';
      _skip = _now;
      _silent = 0;
      _onHeard = onHeard;
      _onLost = onLost;
      if (defaultTargetPlatform == TargetPlatform.android) {
        final native =
            await _ear.invokeMethod<bool>('start', {'language': Speech.languageOf(line, language), 'hints': hints}).catchError((Object _) => false);
        // Stopped while it was starting.
        if (!_on) {
          if (native ?? false) unawaited(_ear.invokeMethod('stop'));
          return true;
        }
        _native = native ?? false;
        if (turn != _turn) return true;
        if (_native) return true;
      }
      await _sttListen(turn);
      return true;
    } catch (e) {
      debugPrint('listening: $e');
      return turn != _turn;
    }
  }

  /// Keeps the microphone, but what it hears goes nowhere: the question is answered.
  void rest() => _forget();

  void stop() {
    _forget();
    _on = false;
    level.value = 0;
    _now = _skip = '';
    if (_native) unawaited(_ear.invokeMethod('stop'));
    _native = false;
  }

  void _forget() {
    _turn++;
    _again?.cancel();
    _onHeard = null;
    _onLost = null;
    if (_stt.isListening) _stt.cancel();
  }

  void _heard(List<String> texts, bool settled) {
    final skip = _skip;
    _now = settled ? '' : texts.first;
    if (settled) _skip = '';
    if (_onHeard == null) return;
    final fresh = skip.isEmpty ? texts : [for (final t in texts) QuizQuestion.saidAfter(skip, t)];
    if (fresh.first.isEmpty) return;
    final all = [for (final t in fresh) '$_before $t'.trim()];
    if (settled) _before = all.first;
    _onHeard?.call(all, settled);
  }

  void _lost() {
    final f = _onLost;
    stop();
    f?.call();
  }

  Future<void> _fromEar(MethodCall call) async {
    switch (call.method) {
      case 'level':
        level.value = (call.arguments as num).toDouble();
      case 'words':
        final m = call.arguments as Map;
        _heard((m['texts'] as List).cast<String>(), m['settled'] as bool);
      case 'lost':
        // The phone's recognizer may still do without the pipe.
        _native = false;
        _now = _skip = '';
        if (_onHeard == null) return;
        try {
          await _sttListen(_turn);
        } catch (_) {
          _lost();
        }
    }
  }

  /// The app's own voice isn't the user's.
  void _hush() {
    final on = Speech.instance.speaking.value;
    _unmute?.cancel();
    if (_native) {
      if (on) {
        unawaited(_ear.invokeMethod('mute', {'on': true}));
      } else {
        _unmute = Timer(const Duration(milliseconds: 250), () => _ear.invokeMethod('mute', {'on': false}));
      }
    } else if (_onHeard != null) {
      if (on) {
        _again?.cancel();
        _stt.cancel();
      } else {
        _relisten();
      }
    }
  }

  Future<void> _sttListen(int turn) async {
    var heard = false;
    _now = _skip = '';
    await _stt.listen(
      onResult: (r) {
        if (turn != _turn || r.recognizedWords.isEmpty) return;
        heard = true;
        _silent = 0;
        _heard([for (final a in r.alternates) a.recognizedWords], r.finalResult);
      },
      onSoundLevelChange: (v) => level.value = (defaultTargetPlatform == TargetPlatform.iOS ? (v + 50) / 40 : (v + 2) / 12).clamp(0, 1).toDouble(),
      listenOptions: SpeechListenOptions(
        partialResults: true,
        cancelOnError: true,
        localeId: Speech.languageOf(_line, _language).replaceAll('-', '_'),
        listenFor: const Duration(seconds: 50),
        pauseFor: const Duration(seconds: 50),
      ),
    );
    if (!heard) _silent++;
  }

  void _sttEnded() {
    if (_native || _onHeard == null || Speech.instance.speaking.value) return;
    // Older Androids sound a tone at every start: not over and over into a silence.
    if (_silent > 3 && defaultTargetPlatform == TargetPlatform.android) return _lost();
    _relisten();
  }

  void _relisten() {
    final turn = _turn;
    _again?.cancel();
    // The phone needs a moment to let go of the last hearing.
    _again = Timer(const Duration(milliseconds: 300), () async {
      if (turn != _turn) return;
      try {
        await _sttListen(turn);
      } catch (_) {
        if (turn == _turn) _lost();
      }
    });
  }
}
