import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Says a word aloud with the phone's own voice (the word card's sound button). The song that is
/// playing keeps playing: it only gets quieter for the moment the word is spoken (ducking), on
/// Android through transient audio focus, on iOS through a mixing session that lets go after.
class Speech {
  Speech._();
  static final instance = Speech._();

  FlutterTts? _tts;
  bool _ready = false;

  FlutterTts get _engine => _tts ??= FlutterTts();

  Future<void> _setUp() async {
    if (_ready) return;
    _ready = true;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      await _engine.setSharedInstance(true);
      await _engine.setIosAudioCategory(IosTextToSpeechAudioCategory.playback, [
        IosTextToSpeechAudioCategoryOptions.mixWithOthers,
        IosTextToSpeechAudioCategoryOptions.duckOthers,
      ]);
    }
    await _engine.setSpeechRate(defaultTargetPlatform == TargetPlatform.iOS ? 0.45 : 0.5);
  }

  /// The voice for [text]: Korean for Hangul, else English.
  static String languageOf(String text) => RegExp(r'[가-힣]').hasMatch(text) ? 'ko-KR' : 'en-US';

  /// Silence, if a word is being spoken.
  Future<void> stop() async {
    try {
      await _tts?.stop();
    } catch (_) {}
  }

  /// Speaks [text]; a word spoken while another is still sounding cuts it off.
  Future<void> say(String text) async {
    final w = text.trim();
    if (w.isEmpty) return;
    try {
      await _setUp();
      await _engine.stop();
      await _engine.setLanguage(languageOf(w));
      await _engine.speak(w, focus: true);
    } catch (e) {
      debugPrint('speech: $e');
    }
  }
}
