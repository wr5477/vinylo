import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'speech.dart';

/// Hears a lyric line through the phone's own speech recognizer (the quiz's 따라 말하기). Vinylo
/// keeps no recording. The permission is asked at the first [listen], not before.
class Listening {
  Listening._();
  static final instance = Listening._();

  final _stt = SpeechToText();
  VoidCallback? _onEnd;
  Timer? _quiet;

  /// How long to wait for a voice, and how long a silence after it ends the line.
  static const patience = Duration(seconds: 12), _afterWords = Duration(milliseconds: 2500);

  /// Starts hearing a line in the language of [line]. [onWords] gets what was heard so far and
  /// [onEnd] comes once, when it stops. False when the phone can't or the user said no.
  Future<bool> listen(String line, {required ValueChanged<String> onWords, required VoidCallback onEnd}) async {
    try {
      // The word card's voice must not be what is heard.
      await Speech.instance.stop();
      final ok = await _stt.initialize(
        onError: (e) {
          debugPrint('listening: ${e.errorMsg}');
          _end();
        },
        onStatus: (s) {
          if (s == SpeechToText.doneStatus) _end();
        },
      );
      if (!ok) return false;
      _onEnd = onEnd;
      await _stt.listen(
        onResult: (r) {
          if (_onEnd == null || r.recognizedWords.isEmpty) return;
          _quiet?.cancel();
          _quiet = Timer(_afterWords, stop);
          onWords(r.recognizedWords);
        },
        listenOptions: SpeechListenOptions(
          partialResults: true,
          cancelOnError: true,
          localeId: Speech.languageOf(line).replaceAll('-', '_'),
          listenFor: patience,
          pauseFor: patience,
        ),
      );
      return true;
    } catch (e) {
      debugPrint('listening: $e');
      _onEnd = null;
      return false;
    }
  }

  void _end() {
    _quiet?.cancel();
    final f = _onEnd;
    _onEnd = null;
    f?.call();
  }

  /// Stops and gives what was heard.
  Future<void> stop() => _stt.stop();

  /// Stops and forgets: the question is gone.
  void cancel() {
    _quiet?.cancel();
    if (_onEnd == null) return;
    _onEnd = null;
    _stt.cancel();
  }
}
