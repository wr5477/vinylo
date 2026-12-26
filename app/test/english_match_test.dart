import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/english_match.dart';
import 'package:lyrics_translator/core/quiz.dart';

/// Finding an English meaning in an English translation, in whatever form it takes. The sentences were
/// written for the test.
void main() {
  String? found(String meaning, String translation) {
    final s = englishMeaningSpan(meaning, translation);
    return s == null ? null : translation.substring(s.$1, s.$2);
  }

  test('regular and irregular forms', () {
    const rows = [
      ('to miss', 'I missed you all winter', 'missed'), ('to miss', 'I keep missing the sea', 'missing'), ('to miss', 'She misses me', 'misses'),
      ('to love', "I've been loving you", 'loving'), ('to cry, weep', 'You cried alone', 'cried'), ('to cry, weep', 'she wept', 'wept'),
      ('to forget', "I haven't forgotten your voice", 'forgotten'), ('to tell', 'what they told me', 'told'), ('to feel', 'I felt the rain', 'felt'),
      ('to leave', 'and you left at dawn', 'left'), ('to dance', 'dancing in the kitchen', 'dancing'), ('to stop', 'the clock stopped', 'stopped'),
      ('to go', 'he went north', 'went'), ('to die', 'I am dying to see it', 'dying'), ('woman', 'two women laugh', 'women'), ('night', 'those nights', 'nights'),
      ('to be', "I'm yours", "I'm"), ('to want', 'I wanna stay', 'wanna'),
    ];
    for (final (m, t, want) in rows) {
      expect(found(m, t), want, reason: '$m / $t');
    }
  });

  test('phrases, in order, with little words between', () {
    expect(found('to fall in love', 'I fell in love on a Tuesday'), 'fell in love');
    expect(found('to give up', 'I gave it all up'), 'gave it all up');
    expect(found("to lose one's mind", 'I am losing my mind'), 'losing my mind');
    expect(found('to be sorry, regret', "I'm so sorry"), 'sorry');
    expect(found('little by little', 'Little by little it heals'), 'Little by little');
    expect(found('to give up', 'up the hill he gave me water'), isNull);
    expect(found('to have to (tener que)', 'I have to go'), 'have to');
  });

  test('words that only look alike', () {
    for (final (m, t) in [('to miss', 'a mission'), ('to rain', 'the train'), ('to be', 'the best bed'), ('sun', 'on Sunday'), ('a, an', 'answer'), ('him, to him', 'the hymn')]) {
      expect(found(m, t), isNull, reason: '$m / $t');
    }
  });

  test('the quiz marks a Spanish word in its English translation; other languages as before', () {
    (int, int)? span(String t, List<String> m, [String? l]) => QuizBuilder.meaningSpan(t, m, language: l);
    expect(span('I felt cold', ['to feel'], 'es'), (2, 6));
    expect(span('I felt cold', ['to feel']), isNull);
    expect(span('나는 널 사랑해', ['사랑하다'], 'es'), isNotNull);
  });
}
