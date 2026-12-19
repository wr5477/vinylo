import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The quiz's small sounds (QA #127): a right answer, a wrong one, a run of right answers and a
/// stage passed. They are made here as short WAV tones, so no sound files ship with the app, and
/// played on the voice channel the word voices use. The user can turn them off in the quiz.
enum QuizSound { right, wrong, streak, win }

class QuizSounds {
  QuizSounds._();
  static final instance = QuizSounds._();

  static const prefKey = 'quizSound';
  static const _player = MethodChannel('vinylo/voice');
  static const _rate = 22050;

  final _made = <QuizSound, Uint8List>{};

  Future<void> play(QuizSound s) async {
    final wav = _made[s] ??= _make(s);
    try {
      await _player.invokeMethod('play', wav);
    } catch (e) {
      debugPrint('quiz sound: $e');
    }
  }

  /// The notes of each sound: (frequency Hz, length ms).
  static List<(double, int)> _notes(QuizSound s) => switch (s) {
        QuizSound.right => const [(880, 70), (1318.5, 140)], // A5 → E6: a bright "ding-ding"
        QuizSound.wrong => const [(220, 90), (196, 170)], // A3 → G3: a soft low "bum-bum"
        QuizSound.streak => const [(659.3, 70), (830.6, 70), (987.8, 70), (1318.5, 160)], // E major run up
        QuizSound.win => const [(523.3, 90), (659.3, 90), (784, 90), (1046.5, 320)], // C major fanfare
      };

  static Uint8List _make(QuizSound s) {
    final samples = <int>[];
    final soft = s == QuizSound.wrong ? 0.22 : 0.18;
    for (final (hz, ms) in _notes(s)) {
      final n = _rate * ms ~/ 1000;
      for (var i = 0; i < n; i++) {
        final t = i / _rate;
        // A quick rise and a plucked fall, with a touch of the octave for a bell-like sound.
        final attack = min(1.0, i / (_rate * 0.004));
        final decay = exp(-3.2 * i / n);
        final v = (sin(2 * pi * hz * t) + 0.25 * sin(4 * pi * hz * t)) * attack * decay * soft;
        samples.add((v * 32767).round().clamp(-32768, 32767));
      }
    }
    final data = ByteData(44 + samples.length * 2);
    void text(int at, String s) {
      for (var i = 0; i < s.length; i++) {
        data.setUint8(at + i, s.codeUnitAt(i));
      }
    }

    text(0, 'RIFF');
    data.setUint32(4, 36 + samples.length * 2, Endian.little);
    text(8, 'WAVE');
    text(12, 'fmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little); // PCM
    data.setUint16(22, 1, Endian.little); // mono
    data.setUint32(24, _rate, Endian.little);
    data.setUint32(28, _rate * 2, Endian.little);
    data.setUint16(32, 2, Endian.little);
    data.setUint16(34, 16, Endian.little);
    text(36, 'data');
    data.setUint32(40, samples.length * 2, Endian.little);
    for (final (i, v) in samples.indexed) {
      data.setInt16(44 + i * 2, v, Endian.little);
    }
    return data.buffer.asUint8List();
  }
}
