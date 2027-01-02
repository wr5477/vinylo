import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/quiz.dart';

// Original lines written for these tests (기획안 v1, 2026-12-22).
const _text = [
  'I will never give up on the morning',
  'Hold the silver moon above the city',
  'Paper boats are sailing through the rain',
  'Oh oh oh',
  'We keep walking slowly down the river',
  'Every little dream becomes a story',
  'Sing my name and I will answer you',
  'The garden sleeps beneath a quiet cloud',
  'Do not give up when the river is cold',
];

const _words = {
  'never': '결코',
  'give': '주다',
  'morning': '아침',
  'hold': '붙잡다',
  'silver': '은빛',
  'moon': '달님',
  'above': '위에',
  'city': '도시',
  'paper': '종이',
  'boats': '배들',
  'sailing': '항해하다',
  'through': '통하여',
  'rain': '빗물',
  'keep': '계속하다',
  'walking': '걷다',
  'slowly': '천천히',
  'river': '강물',
  'every': '모든',
  'little': '작은',
  'dream': '꿈',
  'becomes': '되다',
  'story': '이야기',
  'sing': '노래하다',
  'name': '이름',
  'answer': '대답하다',
  'garden': '정원',
  'sleeps': '자다',
  'beneath': '아래',
  'quiet': '조용한',
  'cloud': '구름',
  'cold': '차갑다',
  'when': '때',
};
final _order = _words.keys.toList();

QuizWord? _lookup(String word, String? translation, [String? before, String? after]) {
  final k = QuizBuilder.fold(word);
  final m = _words[k];
  if (m == null) return null;
  // give up: an idiom when "up" comes next
  final idiom = k == 'give' && (after ?? '').startsWith('up') ? (key: 'give up', meanings: ['포기하다'], span: [0, 1], level: 12, sure: true) : null;
  return QuizWord(headword: k, pos: '명사', meanings: [m], level: 1 + _order.indexOf(k) % 30, idiom: idiom);
}

List<LyricLine> _lines() => [for (final (i, s) in _text.indexed) LyricLine(songID: 's', index: i, text: s)];
Map<int, String> _tr() => {
      for (final (i, _) in _text.indexed) i: i == 0 ? '난 아침을 절대 포기하지 않아' : (i == 8 ? '강물이 차가워도 포기하지 마' : '$i번째 줄의 뜻'),
    };

void main() {
  test('the song tier counts different words, without ad-libs', () {
    final t = QuizBuilder.traits(_lines(), lookup: _lookup);
    expect(t.words, lessThan(SongTraits.fewWords));
    expect(t.tier, 0);
  });

  test('M: an idiom has its words left out and its meaning marked; its words are not asked alone', () {
    final qs = QuizBuilder.practice(lines: _lines(), translations: _tr(), lookup: _lookup, kind: QuizKind.idiom, band: 1, rng: Random(1));
    expect(qs, isNotEmpty);
    for (final q in qs) {
      // v3 (1/2): one blank for the whole idiom, idioms to choose from
      expect(q.slotWords.map(QuizBuilder.fold), [QuizBuilder.fold('give up')]);
      expect(q.idiomMeanings, ['포기하다']);
      expect(q.chips.length, 4);
      expect(q.chips.every((c) => c.split(' ').length == 2), isTrue);
      expect(q.checkWords(['give up']), isTrue);
    }
    final m = qs.firstWhere((q) => q.lineIndex == 0, orElse: () => qs.first);
    if (m.lineIndex == 0) expect(QuizBuilder.meaningSpan(m.translation!, m.idiomMeanings), isNotNull);
    for (var seed = 0; seed < 20; seed++) {
      for (var level = 1; level <= 3; level++) {
        for (final q in QuizBuilder.build(lines: _lines(), translations: _tr(), lookup: _lookup, level: level, rng: Random(seed))) {
          if (q.kind == QuizKind.blank || q.kind == QuizKind.blanks) expect(q.slotWords.map(QuizBuilder.fold), isNot(contains('give')));
          if (q.kind == QuizKind.meaning && q.idiomMeanings.isEmpty) expect(q.prompt, isNot('give'));
        }
      }
    }
  });

  test('F and E: idioms come up as words do; meanings are four, two by two', () {
    final prompts = <String>{};
    for (var seed = 0; seed < 40; seed++) {
      for (var band = 0; band < 3; band++) {
        for (final q in QuizBuilder.practice(lines: _lines(), translations: _tr(), lookup: _lookup, kind: QuizKind.meaning, band: band, rng: Random(seed))) {
          expect(q.options.length, 4);
          prompts.add(q.prompt);
        }
      }
      for (var level = 1; level <= 3; level++) {
        for (final q in QuizBuilder.build(lines: _lines(), translations: _tr(), lookup: _lookup, level: level, rng: Random(seed))) {
          if (q.kind == QuizKind.meaning) {
            expect(q.options.length, 4);
            prompts.add(q.prompt);
          }
        }
      }
    }
    // A song opens with a blank, so its first line's "give up" waits for its last line's.
    expect(prompts, contains('give up'));
  });

  test('J: the two lines before (no ad-libs only), then the right line of two', () {
    final qs = QuizBuilder.practice(lines: _lines(), translations: _tr(), lookup: _lookup, kind: QuizKind.next, band: 1, rng: Random(2));
    expect(qs, isNotEmpty);
    for (final q in qs) {
      expect(q.before.length, 2);
      expect(q.before, isNot(contains('Oh oh oh')));
      expect(q.options.length, 2);
      expect(q.options.where(q.checkOption).single, _text[q.lineIndex]);
      expect(q.before.last, isNot(q.answer));
    }
  });

  test('K and L: a line heard, put together or said; K gives the first half of a long line', () {
    for (var seed = 0; seed < 10; seed++) {
      for (final q in QuizBuilder.practice(lines: _lines(), translations: _tr(), lookup: _lookup, kind: QuizKind.listen, band: 1, rng: Random(seed))) {
        expect(q.isFill, isTrue);
        expect(q.translationFirst, isFalse); // heard, not read
        expect(q.chips.length, q.slots.length); // no word that doesn't belong
      }
      for (final q in QuizBuilder.practice(lines: _lines(), translations: _tr(), lookup: _lookup, kind: QuizKind.echo, band: 0, rng: Random(seed))) {
        expect(q.sungTokens, isNotEmpty);
      }
    }
    expect(readAloudKinds, {QuizKind.listen, QuizKind.echo, QuizKind.next, QuizKind.listenBlank, QuizKind.dictate});
  });

  test('saved lines come up about once over the stages, never more than half a stage', () {
    final saved = {1, 2, 5, 6, 7};
    final seen = <int>{};
    for (var level = 1; level <= 3; level++) {
      final qs = QuizBuilder.build(lines: _lines(), translations: _tr(), lookup: _lookup, saved: saved, level: level, rng: Random(4));
      final fromSaved = qs.where((q) => saved.contains(q.lineIndex)).length;
      expect(fromSaved * 2, lessThanOrEqualTo(qs.length + 2));
      seen.addAll([
        for (final q in qs)
          if (saved.contains(q.lineIndex)) q.lineIndex,
      ]);
    }
    expect(seen.length, greaterThanOrEqualTo(4));
  });

  test('a Korean word on a pairs board is in its dictionary form', () {
    const text = ['너를 보니 웃음이 나', '친구들이 모두 떠나도', '우리는 다시 만나', '하늘을 보면 생각나'];
    final heads = {
      '보니': '보다',
      '친구들이': '친구',
      '웃음이': '웃음',
      '떠나도': '떠나다',
      '다시': '다시',
      '만나': '만나다',
      '하늘을': '하늘',
      '보면': '보다',
      '생각나': '생각나다',
      '모두': '모두',
      '우리는': '우리',
    };
    QuizWord? ko(String w, String? t, [String? b, String? a]) =>
        heads[w] == null ? null : QuizWord(headword: heads[w]!, pos: 'n', meanings: ['m-${heads[w]}'], level: 3);
    final lines = [for (final (i, s) in text.indexed) LyricLine(songID: 's', index: i, text: s)];
    for (var seed = 0; seed < 10; seed++) {
      for (final q in QuizBuilder.practice(lines: lines, translations: const {}, lookup: ko, target: 'en', kind: QuizKind.pairs, band: 1, rng: Random(seed))) {
        for (final (w, _) in q.pairs) {
          expect(heads.values, contains(w));
        }
      }
    }
  });
}
