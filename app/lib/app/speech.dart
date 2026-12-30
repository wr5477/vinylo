import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'natural_voice.dart';
import 'platform_services.dart';

/// Says a word or a line aloud: with the natural voice, or with the phone's own when that one can't
/// in time. The song that is playing keeps playing: it only gets quieter for the moment (ducking), on
/// Android through transient audio focus, on iOS through a mixing session that lets go after.
class Speech {
  Speech._();
  static final instance = Speech._();

  static const _player = MethodChannel('vinylo/voice');

  /// Longer than this and the phone's own voice reads instead.
  static const _patience = Duration(seconds: 8);

  FlutterTts? _tts;
  bool _ready = false;

  /// True while a word sounds, so that the quiz's microphone doesn't take it for the user's.
  final speaking = ValueNotifier(false);

  /// From the tap to the end of the sound, its making included: the microphone keeps away from it
  /// all that time (QA #147, 2026-12-28).
  final busy = ValueNotifier(false);

  /// What was asked to sound and how (text, slow), from the tap to its end: its button shows it
  /// at once, the making of the sound included (QA 12/29).
  final pending = ValueNotifier<(String, bool)?>(null);

  /// Run right before a sound starts, so that the microphone is off before it, not after.
  Future<void> Function()? beforeSound;

  /// What is sounding now, trimmed, so that its button can show it plays (QA, 2026-12-22).
  final sounding = ValueNotifier<String?>(null);
  int _turn = 0;

  FlutterTts get _engine => _tts ??= FlutterTts();

  /// How the phone's own voice shares the sound on iOS. Without the ducking option the engine keeps the
  /// session when it has spoken, so music that Vinylo paused stays paused (Jun, 12/30).
  @visibleForTesting
  static Future<List<IosTextToSpeechAudioCategoryOptions>> sessionOptions() async => [
        if (!await OtherAudio.isHolding()) ...[
          IosTextToSpeechAudioCategoryOptions.mixWithOthers,
          IosTextToSpeechAudioCategoryOptions.duckOthers,
        ],
      ];

  Future<void> _setUp() async {
    if (_ready) return;
    _ready = true;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      await _engine.setSharedInstance(true);
    }
    await _engine.awaitSpeakCompletion(true);
    await _engine.setSpeechRate(defaultTargetPlatform == TargetPlatform.iOS ? 0.45 : 0.5);
  }

  static final _hangul = RegExp(r'[가-힣]'), _kana = RegExp(r'[ぁ-ゖァ-ヺ]');

  /// The voice for [text]: Korean for Hangul, Japanese for kana or when [language] says 'ja' (a word of
  /// kanji only may be Chinese), else [language] ('es') when it is known, else English.
  static String languageOf(String text, [String? language]) => _hangul.hasMatch(text)
      ? 'ko-KR'
      : language == 'ja' || _kana.hasMatch(text)
          ? 'ja-JP'
          : (language == 'es' ? 'es-ES' : 'en-US');

  /// The natural voice reads Korean, English and Spanish; Japanese is read by the phone's own.
  static bool _natural(String text, String? language) => languageOf(text, language) != 'ja-JP';

  /// Makes the sound of [text] ahead, so that it plays at once. Nothing with the phone's own voice.
  void prepare(String text, Voice voice, {String? language, bool slow = false}) {
    final w = text.trim();
    if (w.isNotEmpty && _natural(w, language)) unawaited(NaturalVoice.instance.make(w, voice, language: language, slow: slow));
  }

  /// Speaks [text]; a word spoken while another is still sounding cuts it off. [onSound] comes when
  /// the wait is over.
  /// [slow]: slower, for a line heard again (QA #148).
  Future<bool> say(String text, {Voice voice = Voice.f1, String? language, VoidCallback? onSound, bool slow = false}) async {
    final w = text.trim();
    if (w.isEmpty) return false;
    final turn = ++_turn;
    busy.value = true;
    pending.value = (w, slow);
    try {
      if (NaturalVoice.instance.ready && _natural(w, language)) {
        if (speaking.value) {
          speaking.value = false;
          sounding.value = null;
          await _hush();
        }
        final wav = await NaturalVoice.instance.make(w, voice, wanted: true, language: language, slow: slow).timeout(_patience, onTimeout: () => null);
        if (turn != _turn) return false;
        if (wav != null) {
          await beforeSound?.call();
          if (turn != _turn) return false;
          speaking.value = true;
          sounding.value = w;
          onSound?.call();
          try {
            await _player.invokeMethod('play', wav);
            return true;
          } catch (e) {
            debugPrint('speech: $e');
            if (turn != _turn) return false;
          }
        }
      }
      await beforeSound?.call();
      if (turn != _turn) return false;
      speaking.value = true;
      sounding.value = w;
      onSound?.call();
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        // Before the session opens, each time.
        await _engine.setIosAudioCategory(IosTextToSpeechAudioCategory.playback, await sessionOptions());
      }
      await _setUp();
      await _hush();
      await _engine.setLanguage(languageOf(w, language));
      final normal = defaultTargetPlatform == TargetPlatform.iOS ? 0.45 : 0.5;
      await _engine.setSpeechRate(slow ? normal * 0.7 : normal);
      await _engine.speak(w, focus: true);
      return true;
    } catch (e) {
      debugPrint('speech: $e');
      return false;
    } finally {
      if (turn == _turn) {
        speaking.value = false;
        sounding.value = null;
        busy.value = false;
        pending.value = null;
      }
    }
  }

  Future<void> _hush() async {
    if (NaturalVoice.instance.ready) {
      try {
        await _player.invokeMethod('stop');
      } catch (_) {}
    }
    await _tts?.stop();
  }

  /// Forgets a word that was asked for but doesn't sound yet, such as when its screen is gone.
  void forget() {
    if (!speaking.value) _turn++;
  }
}
