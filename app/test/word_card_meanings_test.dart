import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/dictionary.dart';

/// The word card's numbered meanings and English phrases, on small hand-made dictionaries so the
/// rules hold whatever the data. tools/dict/en_phrases.py (Matcher) reads phrases the same way.
void main() {
  DictCard card(int n, int? line) =>
      DictCard(word: 'w', headword: 'w', parts: const [], pos: '', meanings: [for (var i = 0; i < n; i++) 'm$i'], lineIndex: line);

  test('meanings stay in order; the line\'s own is marked, not moved', () {
    final c = card(6, 1);
    expect(c.shown(), [0, 1, 2, 3]);
    expect(c.matchedTranslation, isTrue);
    expect(c.more(), ['m4', 'm5']);
  });

  test('a line meaning 5th or further down takes the 4th place; 1-3 stay', () {
    expect(card(6, 4).shown(), [0, 1, 2, 4]);
    expect(card(6, 5).shown(), [0, 1, 2, 5]);
    expect(card(6, 5).more(), ['m3', 'm4']);
    expect(card(6, 5).shown(max: 2), [0, 5]);
    expect(card(2, null).shown(), [0, 1]);
    expect(card(6, null).matchedTranslation, isFalse);
    expect(card(3, null).more(), isEmpty);
  });

  test('the old matchedTranslation flag still marks the first meaning', () {
    const c = DictCard(word: 'w', headword: 'w', parts: [], pos: '', meanings: ['a', 'b'], matchedTranslation: true);
    expect(c.lineIndex, 0);
  });

  group('English phrases', () {
    final en = EnDict({
      'give': {'p': '동사', 'm': ['주다']},
      'gave': {'b': 'give', 'f': '과거'},
      'given': {'b': 'give', 'f': '과거분사'},
      'up': {'p': '부사', 'm': ['위로']},
      'look': {'p': '동사', 'm': ['보다']},
      'never': {'p': '부사', 'm': ['결코']},
      'you': {'p': '대명사', 'm': ['너']},
      'it': {'p': '대명사', 'm': ['그것']},
      'love': {'p': '명사', 'm': ['사랑']},
      'give up': {'p': '숙어', 'm': ['포기하다', '그만두다']},
      'give up on': {'p': '숙어', 'm': ['단념하다']},
      'look up': {'p': '숙어', 'm': ['찾아보다'], 'x': ['at', 'to']},
      'lose one\'s mind': {'p': '숙어', 'm': ['미치다'], 'h': 'lose one\'s mind'},
      'lose': {'p': '동사', 'm': ['잃다']},
      'mind': {'p': '명사', 'm': ['마음']},
    });
    List<String> w(String s) => s.split(' ');
    Object? at(String line, int i) => switch (en.phraseAt(w(line), i)) { (final k, final idx) => '$k $idx', null => null };

    test('from any of its words, with short words between and any form of the verb', () {
      for (final line in ["I'll never give you up", 'gave it up', 'She gave up']) {
        final words = w(line);
        for (final i in [words.indexWhere((x) => x.startsWith('g')), words.length - 1]) {
          final c = en.card(words[i], before: words.take(i).join(' '), after: words.skip(i + 1).join(' '))!;
          expect(c.headword, 'give up', reason: '$line @$i');
          expect(c.pos, '숙어');
          expect(c.meanings.first, '포기하다');
        }
      }
      final c = en.card('give', before: "I'll never", after: 'you up')!;
      expect(c.span, [0, 2]);
      expect(c.own, ('give', '주다'));
    });

    test('the meaning the translation uses is marked', () {
      final c = en.card('up', before: 'never give', translation: '절대 그만두지 않아')!;
      expect(c.lineIndex, 1);
    });

    test('no phrase across a long gap, a literal look up, or a word alone', () {
      expect(at('give my love up', 0), isNull); // "my" may not stand inside
      expect(at('give you it you up', 0), isNull); // three between
      expect(at('look up at the sky', 0), isNull);
      expect(at('look up the word', 0), 'look up [0, 1]');
      expect(en.card('give', translation: '줘')!.headword, 'give');
      expect(en.card('give', before: '', after: 'me love')!.headword, 'give');
    });

    test('the longer phrase wins, and one\'s stands for my, your…', () {
      expect(at("don't give up on me", 1), 'give up on [1, 2, 3]');
      expect(at('I lose my mind', 3), "lose one's mind [1, 2, 3]");
      expect(at('I lose the mind', 1), isNull);
    });
  });
}
