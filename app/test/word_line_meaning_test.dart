import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/ui/word_card.dart';

Explanation _e(List<(String, String)> xs) => Explanation(
      expressions: [for (final (p, m) in xs) Expression(phrase: p, meaning: m)],
      structure: '',
      usage: '',
      example: '',
    );

void main() {
  test('the word itself wins over a longer phrase that holds it', () {
    final e = _e([('in my hour of darkness', '가장 어둡고 힘든 시기에'), ('hour', '특정한 시간이나 순간')]);
    expect(wordLineMeaning(e, 'hour', 'hour')?.meaning, '특정한 시간이나 순간');
  });

  test('the headword matches too (held → hold)', () {
    final e = _e([('hold on to me', '나를 꼭 붙잡아'), ('hold', '붙잡다')]);
    expect(wordLineMeaning(e, 'held', 'hold')?.meaning, '붙잡다');
  });

  test('with no exact match, a phrase holding the word is used', () {
    final e = _e([('in my hour of darkness', '가장 어둡고 힘든 시기에')]);
    expect(wordLineMeaning(e, 'darkness,', 'darkness')?.phrase, 'in my hour of darkness');
  });

  test('a part of a word does not match', () {
    final e = _e([('going through', '겪다')]);
    expect(wordLineMeaning(e, 'go', 'go'), isNull);
  });

  test('the word book keeps the dictionary meanings, the line one first, at most two', () {
    const card = DictCard(word: 'hour', headword: 'hour', parts: [], pos: '명사', meanings: ['시간', '시각', '때'], matchedTranslation: true);
    expect(savedMeaning(card), '시간, 시각');
    expect(savedMeaning(null), isNull);
    expect(savedMeaning(const DictCard(word: 'x', headword: 'x', parts: [], pos: '', meanings: [])), isNull);
  });
}
