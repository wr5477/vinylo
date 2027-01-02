import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/app/listening.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/quiz.dart';
import 'package:lyrics_translator/ui/quiz_session.dart';
import 'package:lyrics_translator/ui/quiz_mini_player.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Original lines written for these tests.
const _text = [
  'Morning light is falling on the window',
  'I keep walking slowly down the river',
  'We follow Marlowe to the harbor',
  'Every little dream becomes a story',
  'Hold the silver moon above the city',
  'Morning light is falling on the window',
  'Paper boats are sailing through the rain',
  'You say that Marlowe never wanted gold',
  'Sing my name and I will answer',
  'Sing my name and I will wait here',
  'The garden sleeps beneath a quiet cloud tonight while nobody is watching over it',
  'Morning light is falling on the window',
  'Paper boats are sailing through the rain',
];

const _words = {
  'morning': '아침', 'light': '빛', 'falling': '내리다', 'window': '창문', 'keep': '계속하다', 'walking': '걷다', 'slowly': '천천히',
  'river': '강물', 'follow': '따르다', 'harbor': '항구', 'every': '모든', 'little': '작은', 'dream': '꿈꾸다', 'becomes': '되다',
  'story': '이야기', 'hold': '붙잡다', 'silver': '은빛', 'moon': '달님', 'above': '위에', 'city': '도시', 'paper': '종이', 'boats': '배들',
  'sailing': '항해하다', 'through': '통하여', 'rain': '빗물', 'say': '말하다', 'never': '결코', 'wanted': '원하다', 'gold': '금괴',
  'sing': '노래하다', 'name': '이름', 'answer': '대답하다', 'wait': '기다리다', 'here': '여기', 'garden': '정원', 'sleeps': '자다',
  'beneath': '아래', 'quiet': '조용한', 'cloud': '구름', 'tonight': '오늘 밤', 'while': '동안', 'nobody': '아무도', 'watching': '지켜보다',
  'over': '너머', 'marlowe': '말로',
}; // made up for the tests

final _order = _words.keys.toList();

QuizWord? _lookup(String word, String? translation, [String? before, String? after]) {
  final k = QuizBuilder.fold(word);
  final m = _words[k];
  return m == null ? null : QuizWord(headword: k, pos: '명사', meanings: [m], level: 1 + _order.indexOf(k) % 30);
}

List<LyricLine> _lines([List<String> text = _text]) => [for (final (i, s) in text.indexed) LyricLine(songID: 's', index: i, text: s)];
Map<int, String> _tr([List<String> text = _text]) => {for (final (i, _) in text.indexed) i: '$i번째 줄의 뜻'};

List<QuizQuestion> _build(int level, int seed, {Set<int> saved = const {}, bool canSpeak = true, QuizLookup? lookup = _lookup}) => QuizBuilder.build(
    lines: _lines(), translations: _tr(), saved: saved, lookup: lookup, canSpeak: canSpeak, level: level, rng: Random(seed));

/// A microphone the test speaks into.
class _FakeEar implements Listening {
  OnHeard? _heard;
  int starts = 0;
  bool on = false;

  @override
  final level = ValueNotifier<double>(0);

  @override
  Future<bool> start(String line, {String? language, List<String> hints = const [], required OnHeard onHeard, required VoidCallback onLost}) async {
    starts++;
    on = true;
    _heard = onHeard;
    return true;
  }

  bool get listening => _heard != null;
  void say(String all, {bool settled = false}) => _heard?.call([all], settled);

  @override
  void rest() => _heard = null;

  @override
  void stop() {
    _heard = null;
    on = false;
  }
}

void main() {
  group('the questions', () {
    test('every one can be answered, at every stage', () {
      for (var seed = 0; seed < 30; seed++) {
        for (var level = 1; level <= QuizBuilder.levels; level++) {
          final qs = _build(level, seed);
          expect(qs.length, inInclusiveRange(QuizBuilder.perLevelShort, QuizBuilder.perLevel));
          for (final q in qs) {
            expect(q.kind, isNot(QuizKind.dictate)); // 받아쓰기 is out (Jun 12/30)
            if (q.isFill) {
              final left = [...q.chips];
              for (final w in q.slotWords) {
                final i = left.indexWhere((c) => QuizBuilder.same(c, w));
                expect(i, isNonNegative, reason: '$w in ${q.chips}');
                left.removeAt(i);
              }
              expect(q.checkWords(q.slotWords), isTrue);
              expect(q.line, _text[q.lineIndex]);
              if (q.kind == QuizKind.blank) expect(q.chips.length, min(level + 2, 4));
              expect(q.chips.length - q.slots.length, lessThanOrEqualTo(3)); // at most four to choose from
            } else if (q.kind == QuizKind.multiBlank) {
              // 14: three lines in a row, a word of four in each
              expect(q.rows.length, 3);
              for (var i = q.rows.first.lineIndex + 1; i < q.rows.last.lineIndex; i++) {
                expect(i == q.lineIndex || _text[i].trim().isEmpty, isTrue, reason: 'line $i between'); // nothing sung between
              }
              expect(q.rows[1].lineIndex, q.lineIndex);
              for (final x in q.rows) {
                expect(x.chips.length, 4);
                expect(x.chips.where((c) => QuizBuilder.same(c, x.slotWords.single)).length, 1);
                expect(x.line, _text[x.lineIndex]);
              }
            } else if (q.kind == QuizKind.pairs) {
              expect(q.pairs.length, 4);
              expect(q.pairs.map((p) => p.$2).toSet().length, q.pairs.length);
            } else if (q.isWrite) {
              expect([for (final (n, w) in q.typedWords.indexed) q.gradeWritten(n, w.toUpperCase())], everyElement(WrittenGrade.right));
            } else if (!speakingKinds.contains(q.kind)) {
              expect(q.options.toSet().length, q.options.length);
              expect(q.options.where(q.checkOption).length, 1);
            }
          }
        }
      }
    });

    test('names are never the answer, and a capital does not tell which word opens the line', () {
      for (var seed = 0; seed < 30; seed++) {
        for (final q in _build(2, seed).where((q) => q.kind == QuizKind.blank || q.kind == QuizKind.blanks)) {
          expect(q.slotWords, isNot(contains('Marlowe')));
          expect(q.chips.where((c) => c != c.toLowerCase()), isEmpty);
        }
      }
    });

    test('stages ask harder words', () {
      // Lv. not by the place of the word in the song: stages 1 and 2 ask different parts of it.
      int lvOf(String w) => 1 + QuizBuilder.fold(w).codeUnits.fold(0, (a, c) => a * 7 + c) % 30;
      QuizWord? lookup(String word, String? translation, [String? before, String? after]) {
        final w = _lookup(word, translation);
        return w == null ? null : QuizWord(headword: w.headword, pos: w.pos, meanings: w.meanings, level: lvOf(word));
      }

      double mean(int level) {
        final lv = [
          for (var seed = 0; seed < 40; seed++)
            for (final q in _build(level, seed, lookup: lookup).where((q) => q.kind == QuizKind.blank || q.kind == QuizKind.blanks))
              for (final w in q.slotWords) lvOf(w),
        ];
        return lv.reduce((a, b) => a + b) / lv.length;
      }

      expect(mean(1), lessThan(mean(2)));
      expect(mean(2), lessThan(mean(3)));
    });

    test('a saved line comes up more', () {
      int times(Set<int> saved) => [
            for (var seed = 0; seed < 40; seed++) ..._build(3, seed, saved: saved).where((q) => q.lineIndex == 3),
          ].length;
      expect(times({3}), greaterThan(times(const {})));
    });

    test('speaking only when the phone can; no meanings without a dictionary', () {
      for (var level = 1; level <= 3; level++) {
        // Stage 3 says only J's line, which can be left unsaid (no H since 2026-12-22).
        expect(_build(level, 1).map((q) => q.kind).toSet().intersection({...speakingKinds, QuizKind.next}), isNotEmpty);
        expect(_build(level, 1, canSpeak: false).map((q) => q.kind).toSet().intersection(speakingKinds), isEmpty);
        final plain = _build(level, 1, lookup: null).map((q) => q.kind).toSet();
        expect(plain.intersection({QuizKind.pairs, QuizKind.meaning}), isEmpty);
      }
    });

    test('a K-pop song asks a Korean reader only its English', () {
      const text = [
        '오늘 밤 we run away together',
        '너와 나 under silver moonlight',
        '멈추지 마 keep moving closer baby',
        '하늘 위로 higher than mountains',
      ];
      for (var seed = 0; seed < 20; seed++) {
        for (final q in QuizBuilder.build(lines: _lines(text), translations: _tr(text), level: 1, rng: Random(seed))) {
          if (q.kind != QuizKind.blank) continue;
          expect(q.chips.where((c) => RegExp('[가-힣]').hasMatch(c)), isEmpty);
        }
      }
    });
  });

  test('a stage starts with a blank, meets a few lines again and again, harder, and closes with the words it asked', () {
    for (var seed = 0; seed < 30; seed++) {
      final qs = _build(1, seed);
      // what each meeting may ask: the table's kinds for it, its kind of meeting's, and what they give way to
      final groups = QuizBuilder.groups(1, QuizBuilder.traits(_lines(), lookup: _lookup));
      Set<QuizKind> may(int m) {
        final ks = {for (final k in groups[m].keys) if (groups[m][k]! > 0) k, ...QuizBuilder.meetingKinds[m]};
        return {...ks, for (final k in ks) ?QuizBuilder.instead[k]};
      }
      // a blank first: not read aloud while its voice is still being made (QA 12/29)
      expect(qs.first.kind, QuizKind.blank);
      expect(qs.where((q) => QuizBuilder.spokenKinds.contains(q.kind)).length, lessThanOrEqualTo(QuizBuilder.maxSpoken));
      final lines = [for (final q in qs) if (q.lineIndex >= 0) q.lineIndex];
      expect(lines.toSet().length, inInclusiveRange(4, 5));
      // in lyric order the first time, never twice in a row, two or three times each, harder each time
      final firsts = [for (final (i, l) in lines.indexed) if (lines.indexOf(l) == i) l];
      expect(firsts, [...firsts]..sort());
      for (var i = 1; i < lines.length; i++) {
        expect(lines[i], isNot(lines[i - 1]));
      }
      for (final l in lines.toSet()) {
        final kinds = [for (final q in qs) if (q.lineIndex == l) q.kind];
        expect(kinds.length, inInclusiveRange(2, 3));
        expect(kinds.first, isIn(may(0)));
        expect(kinds[1], isIn(may(1)));
        expect(kinds[1], isNot(kinds.first));
        if (kinds.length == 3) expect(kinds[2], isIn(may(2)));
      }
      expect(qs.last.kind, QuizKind.pairs);
      // the words of the lines the stage asked
      final asked = {
        for (final q in qs)
          if (q.lineIndex >= 0) ...q.tokens.map((t) => QuizBuilder.fold(t.word)),
      };
      for (final (w, _) in qs.last.pairs) {
        expect(asked, contains(QuizBuilder.fold(w)));
      }
    }
  });

  test('stage 1 asks the first verse and chorus, stage 2 the rest, stage 3 the whole song', () {
    const text = [
      'I keep walking slowly', 'You never wanted gold', 'Sing my name tonight', 'The garden sleeps beneath', //
      'Morning light is falling', 'Hold the silver moon', 'Paper boats are sailing', 'Every dream becomes a story',
      'We follow the harbor', 'Little stories never end', 'Quiet clouds are watching', 'Nobody answers here',
      'Morning light is falling', 'Hold the silver moon', 'Paper boats are sailing', 'Every dream becomes a story',
    ];
    final front = {for (var i = 0; i < 8; i++) text[i]};
    var three = <String>{};
    for (var seed = 0; seed < 20; seed++) {
      Set<String> asked(int level) => {
            for (final q in QuizBuilder.build(lines: _lines(text), translations: _tr(text), lookup: _lookup, level: level, rng: Random(seed)))
              if (q.lineIndex >= 0) text[q.lineIndex],
          };
      expect(asked(1).difference(front), isEmpty);
      // the chorus comes again in the back of the song
      expect(asked(2).intersection(front.difference({'Morning light is falling', 'Hold the silver moon', 'Paper boats are sailing', 'Every dream becomes a story'})), isEmpty);
      three = {...three, ...asked(3)};
    }
    expect(three.intersection(front), isNotEmpty);
    expect(three.difference(front), isNotEmpty);
  });

  test('a word whose meaning the translation shows is asked first', () {
    const text = [
      'Morning light is falling on the window', 'Hold the silver moon above the city', 'Paper boats are sailing through the rain', //
      'The garden sleeps beneath a quiet cloud', 'Every little dream becomes a story',
    ];
    final tr = {for (var i = 0; i < 5; i++) i: ['창문에 햇살', '도시 위로 달님', '빗물 사이로 종이', '정원 위의 구름', '이야기'][i]};
    final clear = {'window', 'city', 'moon', 'rain', 'paper', 'garden', 'cloud', 'story'};
    var hit = 0, all = 0;
    for (var seed = 0; seed < 20; seed++) {
      for (final q in QuizBuilder.build(lines: _lines(text), translations: tr, lookup: _lookup, level: 1, rng: Random(seed))) {
        if (q.kind != QuizKind.meaning) continue;
        all++;
        if (clear.contains(QuizBuilder.fold(q.prompt))) hit++;
      }
    }
    expect(hit / all, greaterThan(0.9));
  });

  test('the bar runs fast, then slow, and is full only with the last answer', () {
    QuizQuestion q(int i) => QuizQuestion(kind: QuizKind.meaning, lineIndex: i, options: const ['a', 'b'], answer: 'a');
    final run = QuizRun([for (var i = 0; i < 12; i++) q(i)], rng: Random(1));
    final seen = <double>[0];
    var n = 0;
    while (!run.done) {
      expect(run.bar, lessThan(1));
      run
        ..answer(!(n == 0 || n == 5 || n == 12)) // two misses, and one of them missed again
        ..next();
      n++;
      expect(run.bar, greaterThanOrEqualTo(seen.last));
      seen.add(run.bar);
    }
    expect(n, 15);
    expect(run.bar, 1);
    expect(seen[7], greaterThan(5 / 12 + 0.1)); // five of twelve done
  });

  group('a spoken answer', () {
    QuizQuestion fill(QuizKind kind, String line, List<int> slots, List<String> chips) => QuizQuestion(
        kind: kind, lineIndex: 0, tokens: [for (final w in line.split(' ')) QuizToken.of(w)], slots: slots, chips: chips);

    test('fills a blank from the word alone or the whole line', () {
      final q = fill(QuizKind.blank, 'Hold the silver moon', [2], ['golden', 'silver', 'quiet']);
      expect(q.chipsFrom('silver'), [1]);
      expect(q.chipsFrom('hold the silver moon'), [1]);
      expect(q.chipsFrom('quiet'), [2]); // a wrong word is taken as said
      expect(q.chipsFrom('hello'), isEmpty);
    });

    test('puts a line together in the order said', () {
      final q = fill(QuizKind.build, 'Sing my name again', [0, 1, 2, 3], ['name', 'again', 'sing', 'my', 'moon']);
      expect(q.checkWords([for (final i in q.chipsFrom('sing my name again')) q.chips[i]]), isTrue);
      expect(q.checkWords([for (final i in q.chipsFrom('my name sing again')) q.chips[i]]), isFalse);
    });

    test('takes Korean however the recognizer spaces it', () {
      final q = fill(QuizKind.build, '새벽 바람만 불어와', [0, 1, 2], ['불어와', '새벽', '구름', '바람만']);
      for (final said in ['새벽 바람만 불어와', '새벽바람만 불어 와']) {
        expect([for (final i in q.chipsFrom(said)) q.chips[i]], ['새벽', '바람만', '불어와']);
      }
      expect(q.hear('새벽바람만 불어 와').right, isTrue);
    });

    test('is right wherever it was said, after a slip or inside the whole line', () {
      final blank = fill(QuizKind.blank, 'Hold the silver moon', [2], ['golden', 'silver', 'quiet']);
      expect(blank.hear('quiet').right, isFalse);
      expect(blank.hear('quiet').chips, [2]);
      expect(blank.hear('quiet golden').chips, [0]);
      expect(blank.hear('quiet silver').right, isTrue);
      expect(blank.hear('hold the silver moon').right, isTrue);
      final two = fill(QuizKind.blanks, 'Hold the silver moon above', [2, 4], ['golden', 'silver', 'quiet', 'above']);
      expect(two.hear('hold the silver moon above').right, isTrue);
      expect(two.hear('above silver').right, isFalse);
      final line = fill(QuizKind.build, 'Sing my name again', [0, 1, 2, 3], ['name', 'again', 'sing', 'my', 'moon']);
      expect(line.hear('my name sing again sing my name again').right, isTrue);
      expect([for (final i in line.answerChips) line.chips[i]], ['sing', 'my', 'name', 'again']);
    });

    test('forgives what the recognizer mishears', () {
      // The case that failed: the first word was never caught, however often it was said.
      final q = fill(QuizKind.half, 'Turn it down left right', [2, 3, 4], ['right', 'down', 'left']);
      expect(q.hear('left right').near, isTrue);
      expect(q.hear('town left write').right, isTrue);
      // One word alone doesn't fill the blanks: most of them must be said (QA, 2026-12-22).
      expect(q.hear('left').near, isFalse);
      expect(q.hear('the').near, isFalse);
      // But a choice said plainly is that choice.
      final blank = fill(QuizKind.blank, 'All through the night', [3], ['night', 'light', 'fight']);
      expect(blank.hear('light').right, isFalse);
      expect(blank.hear('knight').right, isTrue);
      final ko = fill(QuizKind.build, '새벽 바람만 불어와', [0, 1, 2], ['불어와', '새벽', '구름', '바람만']);
      expect(ko.hear('새벽바람은 불어 와').right, isTrue);
      expect(ko.hear('구름 구름 구름').near, isFalse);
    });

    test('takes most of the blanks, and a line sung again from its start', () {
      expect(QuizBuilder.mostOf(['a'], []), isFalse);
      expect(QuizBuilder.mostOf(['a', 'b'], [0]), isFalse);
      expect(QuizBuilder.mostOf(['a', 'b'], [0, 1]), isTrue);
      expect(QuizBuilder.mostOf(['a', 'b', 'c', 'd', 'e'], [0, 2]), isFalse);
      expect(QuizBuilder.mostOf(['a', 'b', 'c', 'd', 'e'], [0, 2, 4]), isTrue);
      final q = fill(QuizKind.build, 'Sing my name again', [0, 1, 2, 3], ['name', 'again', 'sing', 'my', 'moon']);
      expect(q.hear('sing').near, isFalse);
      expect(q.hear('sing').chips, [2]);
      final again = q.hear('sing moon sing my name again');
      expect([for (final i in again.chips) q.chips[i]], ['sing', 'my', 'name', 'again']);
      expect(q.hear('sing moon sing my').chips, [2, 3]);
    });

    test('goes on from the words placed by hand', () {
      final q = fill(QuizKind.build, 'Sing my name again', [0, 1, 2, 3], ['name', 'again', 'sing', 'my', 'moon']);
      expect(q.hear('name', kept: [2, 3]).chips, [2, 3, 0]);
      expect(q.hear('name again', kept: [2, 3]).right, isTrue);
      expect(q.hear('name again', kept: [3, 2]).right, isFalse);
      expect(q.hear('sing my name again', kept: [4]).right, isTrue); // said whole after all
      expect(q.hear('name', kept: [3, 2, 0, 1]).chips, [3, 2, 0, 1]); // a stray word doesn't clear a full line
      expect(q.hear('name', kept: [3, 2, 0, 1, 4]).chips, [3, 2, 0, 1, 4]);
      expect(QuizQuestion.saidAfter('sing my', 'sing my name'), 'name');
      expect(QuizQuestion.saidAfter('sing my', 'singing my'), '');
      expect(QuizQuestion.saidAfter('새벽 바람만', '새벽바람만 불어와'), '불어와');
    });
  });

  test('a line of ad-libs is nothing to learn', () {
    for (final w in ['oh', 'Ooh', 'yeah', 'la-la-la', 'uh-huh', 'whoa', '워어', '나나나', 'hey']) {
      expect(QuizBuilder.adLib(w), isTrue, reason: w);
    }
    for (final w in ['love', 'on', 'me', 'have', 'year', 'day', '나', '나를', '와', '오늘', '아마도']) {
      expect(QuizBuilder.adLib(w), isFalse, reason: w);
    }
    const text = [
      'Oh yeah oh yeah dancing', 'Oh yeah oh yeah dancing', 'Hold the silver moon', 'Paper boats are sailing', 'Sing my name tonight', //
    ];
    for (var seed = 0; seed < 20; seed++) {
      for (var level = 1; level <= 3; level++) {
        for (final q in QuizBuilder.build(lines: _lines(text), translations: _tr(text), canSpeak: true, level: level, rng: Random(seed))) {
          if (const {QuizKind.build, QuizKind.half, QuizKind.speak}.contains(q.kind)) expect(q.lineIndex, greaterThan(1));
        }
      }
    }
  });

  test('ad-libs in brackets are shown, not asked', () {
    const text = [
      'Paper boats are sailing (oh, yes, yeah)',
      'Hold the silver moon above (come on, baby) the quiet city',
      'Every little dream becomes a story (yeah)',
      'Morning light is falling on the window',
    ];
    for (var seed = 0; seed < 20; seed++) {
      for (var level = 1; level <= 3; level++) {
        for (final q in QuizBuilder.build(lines: _lines(text), translations: _tr(text), level: level, rng: Random(seed))) {
          expect(q.slotWords.toSet().intersection({'oh', 'yes', 'yeah', 'come', 'on', 'baby'}).difference(q.lineIndex == 3 ? {'on'} : {}), isEmpty);
        }
      }
    }
    final line = QuizQuestion(kind: QuizKind.speak, lineIndex: 0, tokens: [for (final w in text[0].split(' ')) QuizToken.of(w)]);
    expect(line.sungIn('paper boats are sailing'), line.sungTokens.toSet());
  });

  test('a whole line has its "oh", swearing is no answer, and hard ones wait', () {
    const text = [
      'Move the paper boats around, oh',
      'Nobody gives a fuck about the rain',
      'Hold the silver moon above, oh',
      'Every little dream becomes a story',
      'Sing my name and wait',
      'The garden sleeps beneath a cloud',
    ];
    var oh = 0;
    for (var seed = 0; seed < 40; seed++) {
      for (var level = 1; level <= 3; level++) {
        final qs = QuizBuilder.build(lines: _lines([...text, ...text]), translations: _tr([...text, ...text]), level: level, rng: Random(seed));
        for (final (i, q) in qs.indexed) {
          expect([...q.slotWords, ...q.chips, q.prompt, ...q.options], isNot(contains('fuck')));
          if (q.kind != QuizKind.build) continue;
          expect(i, greaterThanOrEqualTo(2)); // a line put together once it was met
          expect(q.slots.length, lessThanOrEqualTo(5));
          expect(q.chips, hasLength(q.slots.length)); // no word that doesn't belong
          if (!q.line.endsWith('oh')) continue;
          oh++;
          expect(q.slotWords.last, 'oh');
          // Saying it without the "oh" is fine.
          expect(q.hear(q.slotWords.take(q.slots.length - 1).join(' ')).right, isTrue);
          final again = q.again(Random(seed));
          expect(again.kind, QuizKind.half);
          expect(again.slots.length, lessThan(q.slots.length));
          expect(again.chips, unorderedEquals([for (final w in again.slotWords) w.toLowerCase()]));
        }
      }
    }
    expect(oh, greaterThan(0));
    for (final w in ['fucks', 'Bullshit', 'f**k', 'asshole', '씨발']) {
      expect(QuizBuilder.rude(w), isTrue, reason: w);
    }
    for (final w in ['pass', 'class', 'hello', 'assume', '시간', 'cocktail']) {
      expect(QuizBuilder.rude(w), isFalse, reason: w);
    }
  });

  test('the mix follows the song: 하, 중, 상 by its different words', () {
    const few = SongTraits(uniqueLines: 12, totalLines: 40, vocabulary: 20, wordsPerLine: 5, words: 60);
    const some = SongTraits(uniqueLines: 30, totalLines: 34, vocabulary: 80, wordsPerLine: 8, words: 120);
    const many = SongTraits(uniqueLines: 60, totalLines: 64, vocabulary: 200, wordsPerLine: 13, words: 300);
    expect([few.tier, some.tier, many.tier], [0, 1, 2]);
    expect(const SongTraits(uniqueLines: 0, totalLines: 0, vocabulary: 0, wordsPerLine: 0, words: 80).tier, 1);
    expect(const SongTraits(uniqueLines: 0, totalLines: 0, vocabulary: 0, wordsPerLine: 0, words: 170).tier, 2);
    int total(Map<QuizKind, int> m) => m.values.reduce((a, b) => a + b);
    for (var level = 1; level <= 3; level++) {
      for (final s in [few, some, many]) {
        // 11, 12, 13 by stage (퀴즈 영역별 개편, 2026-12-29)
        expect(total(QuizBuilder.mix(level, s)), QuizBuilder.perStage(level));
        expect(total(QuizBuilder.mix(level, s, canSpeak: false)), total(QuizBuilder.mix(level, s)));
        for (final k in speakingKinds) {
          expect(QuizBuilder.mix(level, s, canSpeak: false)[k], 0);
        }
        expect(QuizBuilder.mix(level, s)[QuizKind.next], level == 3 ? 2 : 0); // J only in stage 3
        // at most three to say aloud; stage 1 hears a line now and then, and fills in more
        expect([for (final k in QuizBuilder.spokenKinds) QuizBuilder.mix(level, s)[k]!].reduce((a, b) => a + b), lessThanOrEqualTo(QuizBuilder.maxSpoken));
        expect(QuizBuilder.mix(level, s)[QuizKind.idiom], 1);
        expect(QuizBuilder.mix(1, s)[QuizKind.half], greaterThan(0));
        // writing and grammar from stage 2 on
        for (final k in [...writingKinds, ...grammarKinds]) {
          expect(QuizBuilder.mix(1, s)[k], 0);
        }
        expect(QuizBuilder.mix(level, s)[QuizKind.pairs], level == 2 ? 0 : 1);
      }
      // a short song hears and says more, a long one reads more
      expect(QuizBuilder.mix(level, few)[QuizKind.listen]! + QuizBuilder.mix(level, few)[QuizKind.echo]!,
          greaterThanOrEqualTo(QuizBuilder.mix(level, many)[QuizKind.listen]! + QuizBuilder.mix(level, many)[QuizKind.echo]!));
    }
  });

  test('a spoken line is judged loosely', () {
    final q = QuizQuestion(
        kind: QuizKind.speak, lineIndex: 0, tokens: [for (final w in '(Oh) I keep walking slowly down the river, yeah'.split(' ')) QuizToken.of(w)]);
    expect(q.sungTokens, [1, 2, 3, 4, 5, 6, 7]); // neither the ad-libs
    expect(q.sungIn('I keep walking slowly down the river'), q.sungTokens.toSet());
    expect(q.sungIn('I keep working slowly'), {1, 2, 3, 4});
    bool near(String said) {
      final sung = q.sungTokens, heard = q.sungIn(said);
      return QuizBuilder.someOf([for (final i in sung) q.tokens[i].word], [for (final (n, i) in sung.indexed) if (heard.contains(i)) n]);
    }
    expect(near('what is the weather'), isFalse); // "the" alone isn't singing along
    expect(near('walking'), isTrue); // one real word is (QA #33)
    expect(q.sungIn(''), isEmpty);
  });

  test('the translation shows where the word is, particle and all', () {
    const ko = '나는 세상을 다스렸었지, 한때는';
    final s = QuizBuilder.meaningSpan(ko, ['세계', '세상'])!;
    expect(ko.substring(s.$1, s.$2), '세상을');
    expect(QuizBuilder.meaningSpan(ko, ['바다']), isNull);
    const en = 'I miss your love.';
    final e = QuizBuilder.meaningSpan(en, ['love'])!;
    expect(en.substring(e.$1, e.$2), 'love');
  });

  group('a run', () {
    QuizQuestion q(int i, [QuizKind k = QuizKind.meaning]) => QuizQuestion(kind: k, lineIndex: i, options: const ['a', 'b'], answer: 'a');

    test('missed questions come back at the end; the score keeps the first tries', () {
      final run = QuizRun([q(0), q(1), q(2)], rng: Random(1));
      void go(bool ok) => run
        ..answer(ok)
        ..next();
      go(true);
      go(false);
      go(true);
      expect(run.done, isFalse);
      expect(run.question.lineIndex, 1);
      expect(run.isRetry, isTrue);
      expect(run.progress, closeTo(2 / 3, 0.01));
      go(true);
      expect(run.done, isTrue);
      expect(run.progress, 1);
      expect(run.score, 67);
      expect(run.bestCombo, 2);
    });

    test('it always ends, even when every answer is wrong', () {
      final run = QuizRun([q(0), q(1)], rng: Random(1));
      var n = 0;
      while (!run.done) {
        run
          ..answer(false)
          ..next();
        n++;
      }
      expect(n, 2 * (1 + QuizRun.maxRetries));
      expect(run.score, 0);
    });

    test('not being able to speak costs nothing', () {
      final run = QuizRun([q(0), q(1, QuizKind.speak), q(2), q(3, QuizKind.speak)]);
      run
        ..answer(true)
        ..next()
        ..skipSpeaking();
      expect(run.question.lineIndex, 2);
      run
        ..answer(true)
        ..next();
      expect(run.done, isTrue);
      expect(run.score, 100);
    });
  });

  testWidgets('a stage can be played to its end, with misses, and passes', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final song = Song(title: 'Paper Boats', artist: 'Test', lyricsType: LyricsType.plain, sourceProvider: 'manual');
    final snap = CollectionSnapshot()
      ..songs.add(song)
      ..lines.addAll([for (final (i, s) in _text.indexed) LyricLine(songID: song.id, index: i, text: s)]);
    final model = AppModel.test(
      collection: snap,
      settings: AppSettings()..hasOnboarded = true,
      prefs: await SharedPreferences.getInstance(),
      baseDir: Directory.systemTemp.createTempSync(),
    );
    await tester.pumpWidget(AppScope(
      model: model,
      child: MaterialApp(home: QuizSessionView(songID: song.id, level: 1, words: (_, _) async => _lookup, rng: Random(3))),
    ));
    await tester.pump();
    await tester.pump();

    final dynamic state = tester.state(find.byType(QuizSessionView));
    final kinds = <QuizKind>{};
    var missed = false;
    for (var i = 0; i < 60 && !(state.finished as bool); i++) {
      final q = state.q as QuizQuestion;
      kinds.add(q.kind);
      if (speakingKinds.contains(q.kind)) {
        await tester.tap(find.text('지금은 말할 수 없어요'));
        await tester.pump();
        await tester.tap(find.text('계속'));
        await tester.pump(const Duration(milliseconds: 400));
        continue;
      }
      if (q.kind == QuizKind.pairs) {
        for (final (w, m) in q.pairs) {
          expect((tester.getCenter(find.text(w)).dy - tester.getCenter(find.text(m)).dy).abs(), greaterThan(30));
        }
        for (final (w, m) in q.pairs) {
          await tester.tap(find.text(w));
          await tester.pump();
          await tester.tap(find.text(m));
          await tester.pump();
        }
      } else {
        if (q.isFill) {
          final left = [for (final i in Iterable<int>.generate(q.chips.length)) i];
          for (final w in q.slotWords) {
            final at = left.firstWhere((i) => QuizBuilder.same(q.chips[i], w));
            left.remove(at);
            // The chips come after the sentence, so the last of a word is the chip.
            await tester.tap(find.text(q.chips[at]).last, warnIfMissed: false);
            await tester.pump();
          }
        } else {
          final pick = missed ? q.answer : q.options.firstWhere((o) => o != q.answer);
          missed = true;
          await tester.tap(find.text(pick).last);
          await tester.pump();
        }
        // A right answer needs no 확인.
        if (state.right == null) {
          await tester.tap(find.text('확인'));
          await tester.pump();
        }
      }
      expect(tester.takeException(), isNull);
      expect(state.right, isNotNull, reason: '${q.kind} ${q.line} ${q.chips}');
      await tester.tap(find.text('계속'));
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(state.finished, isTrue);
    expect(kinds, containsAll([QuizKind.pairs, QuizKind.blank, QuizKind.listen, QuizKind.meaning, QuizKind.echo]));
    expect(find.text('1단계 완료!'), findsOneWidget);
    expect(model.quiz.level(song.id), 1);
    expect(model.quiz.scores[song.id]![1], lessThan(100));
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('the mini player (실험중) takes the top of a quiz only when it is on', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    for (final on in [false, true]) {
      SharedPreferences.setMockInitialValues({});
      final song = Song(title: 'Paper Boats', artist: 'Test', lyricsType: LyricsType.plain, sourceProvider: 'manual');
      final snap = CollectionSnapshot()
        ..songs.add(song)
        ..lines.addAll([for (final (i, s) in _text.indexed) LyricLine(songID: song.id, index: i, text: s)]);
      final model = AppModel.test(
        collection: snap,
        settings: AppSettings()
          ..hasOnboarded = true
          ..quizMiniPlayer = on,
        prefs: await SharedPreferences.getInstance(),
        baseDir: Directory.systemTemp.createTempSync(),
      );
      await tester.pumpWidget(AppScope(
        key: ValueKey(on),
        model: model,
        child: MaterialApp(home: QuizSessionView(songID: song.id, level: 1, words: (_, _) async => _lookup, rng: Random(3))),
      ));
      await tester.pump();
      await tester.pump();
      expect(find.byType(QuizMiniPlayer), on ? findsOneWidget : findsNothing);
      expect(find.text(' · 1단계'), on ? findsNothing : findsOneWidget); // the top bar T1
      expect(find.text('Test · 1단계'), on ? findsOneWidget : findsNothing);
      expect(find.byTooltip('닫기'), findsOneWidget);
      // Not playing: only the play button; plain lyrics have no lines to step through.
      if (on) expect(find.descendant(of: find.byType(QuizMiniPlayer), matching: find.byIcon(Icons.play_arrow_rounded)), findsOneWidget);
    }
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('placed words change places by dragging, and every word of the line opens a card', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final song = Song(title: 'Paper Boats', artist: 'Test', lyricsType: LyricsType.plain, sourceProvider: 'manual');
    final snap = CollectionSnapshot()
      ..songs.add(song)
      ..lines.addAll([for (final (i, s) in _text.indexed) LyricLine(songID: song.id, index: i, text: s)]);
    final model = AppModel.test(
      collection: snap,
      settings: AppSettings()..hasOnboarded = true,
      prefs: await SharedPreferences.getInstance(),
      baseDir: Directory.systemTemp.createTempSync(),
    );
    await tester.pumpWidget(AppScope(
      model: model,
      child: MaterialApp(home: QuizSessionView(songID: song.id, level: 3, words: (_, _) async => _lookup, rng: Random(3))),
    ));
    await tester.pump();
    await tester.pump();
    final dynamic state = tester.state(find.byType(QuizSessionView));
    for (var i = 0; (state.q as QuizQuestion).kind != QuizKind.build; i++) {
      expect(i, lessThan(30));
      state.setState(() {
        final run = state.run as QuizRun;
        run
          ..answer(true)
          ..next();
      });
      await tester.pump();
    }
    final q = state.q as QuizQuestion;
    for (final c in q.chips.take(3)) {
      await tester.tap(find.text(c).last, warnIfMissed: false);
      await tester.pump();
    }
    expect(state.placed, [0, 1, 2]);
    final to = tester.getCenter(find.byKey(const ValueKey('placed 2')));
    final g = await tester.startGesture(tester.getCenter(find.byKey(const ValueKey('placed 0'))));
    await g.moveBy(const Offset(30, 0));
    await tester.pump();
    await g.moveTo(to);
    await tester.pump();
    await g.up();
    await tester.pumpAndSettle();
    expect(state.placed, unorderedEquals([0, 1, 2]));
    expect(state.placed, [2, 1, 0]);
    // A word taken out leaves its place, and the next one goes there.
    await tester.tap(find.byKey(const ValueKey('placed 1')));
    await tester.pump();
    expect(state.placed, [2, -1, 0]);
    await tester.tap(find.text(q.chips[1]).last);
    await tester.pump();
    expect(state.placed, [2, 1, 0]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the last stage conquers the song, and its LP can be shown off or hung', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final song = Song(title: 'Paper Boats', artist: 'Test', lyricsType: LyricsType.plain, sourceProvider: 'manual');
    final model = AppModel.test(
      collection: CollectionSnapshot()
        ..songs.add(song)
        ..lines.addAll([for (final (i, s) in _text.indexed) LyricLine(songID: song.id, index: i, text: s)]),
      settings: AppSettings()..hasOnboarded = true,
      prefs: await SharedPreferences.getInstance(),
      baseDir: Directory.systemTemp.createTempSync(),
    );
    model.quiz
      ..pass(song.id, 1)
      ..pass(song.id, 2);
    await tester.pumpWidget(AppScope(
      model: model,
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(context,
                MaterialPageRoute<void>(builder: (_) => QuizSessionView(songID: song.id, level: 3, words: (_, _) async => _lookup, rng: Random(3)))),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final dynamic state = tester.state(find.byType(QuizSessionView));
    for (var i = 0; i < 80 && !(state.finished as bool); i++) {
      state.right = true;
      (state.run as QuizRun).answer(true);
      state.goOn();
      await tester.pump();
    }
    expect(state.finished, isTrue);
    expect(model.collection.song(song.id)!.isConquered, isTrue);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('자랑하기'), findsOneWidget);
    expect(find.text('닫기'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // Conquered is in the gallery already: no button for it (B안, 2026-12-22).
    expect(find.text('갤러리에 걸기'), findsNothing);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('닫기'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(QuizSessionView), findsNothing);
    await tester.pump(const Duration(seconds: 5));
  });

  group('by voice', () {
    late _FakeEar ear;
    late AppModel model;

    Future<dynamic> open(WidgetTester tester, {int level = 2}) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final real = Listening.instance;
      Listening.instance = ear = _FakeEar();
      addTearDown(() => Listening.instance = real);
      SharedPreferences.setMockInitialValues({});
      final song = Song(title: 'Paper Boats', artist: 'Test', lyricsType: LyricsType.plain, sourceProvider: 'manual');
      model = AppModel.test(
        collection: CollectionSnapshot()
          ..songs.add(song)
          ..lines.addAll([for (final (i, s) in _text.indexed) LyricLine(songID: song.id, index: i, text: s)]),
        settings: AppSettings()
          ..hasOnboarded = true
          ..quizSayButton = true,
        prefs: await SharedPreferences.getInstance(),
        baseDir: Directory.systemTemp.createTempSync(),
      );
      await tester.pumpWidget(AppScope(
        model: model,
        child: MaterialApp(home: QuizSessionView(songID: song.id, level: level, words: (_, _) async => _lookup, rng: Random(3))),
      ));
      await tester.pump();
      await tester.pump();
      return tester.state(find.byType(QuizSessionView));
    }

    Future<QuizQuestion> goTo(WidgetTester tester, dynamic state, QuizKind kind, {Set<QuizKind>? orAny}) async {
      // the question on screen when it is not answered yet, else one after it
      final i = [for (final e in state.run.left as List<QuizQuestion>) e.kind]
          .indexWhere((k) => k == kind || (orAny?.contains(k) ?? false), state.right == null ? 0 : 1);
      expect(i, isNonNegative);
      for (var n = 0; n < i; n++) {
        state.right = true;
        (state.run as QuizRun).answer(true);
        state.goOn();
        await tester.pump();
      }
      return state.q as QuizQuestion;
    }

    /// A blank further on, or in a stage-1 quiz when this one has none left.
    Future<(dynamic, QuizQuestion)> blankAfter(WidgetTester tester, dynamic state) async {
      if ([for (final e in state.run.left as List<QuizQuestion>) e.kind].contains(QuizKind.blank)) return (state, await goTo(tester, state, QuizKind.blank));
      await tester.pumpWidget(const SizedBox());
      final fresh = await open(tester, level: 1);
      return (fresh, await goTo(tester, fresh, QuizKind.blank));
    }

    testWidgets('a right answer counts at once, a wrong one waits, and the microphone stays on', (tester) async {
      final state = await open(tester, level: 3);
      final q = await goTo(tester, state, QuizKind.build);
      await tester.tap(find.byTooltip('말해서 채우기'));
      await tester.pump();
      // Nothing of the answer: it waits.
      ear.say('the', settled: true);
      await tester.pump(const Duration(seconds: 2));
      expect(state.right, isNull);

      final right = state.run.right as int;
      ear.say('the ${q.slotWords.join(' ')}');
      await tester.pump();
      expect(state.right, isTrue);
      expect(state.run.right, right + 1);
      expect(ear.listening, isFalse);
      expect(ear.on, isTrue);

      // The next question that can be said is heard without another tap.
      final starts = ear.starts;
      await goTo(tester, state, QuizKind.blank, orAny: {QuizKind.blanks, QuizKind.build, QuizKind.listen, QuizKind.half});
      // A line read aloud first (K): the microphone waits for it (QA #147).
      await tester.pump(const Duration(seconds: 9));
      await tester.pump();
      expect(ear.listening, isTrue);
      expect(ear.starts, greaterThan(starts));
      await tester.pumpWidget(const SizedBox());
      expect(ear.on, isFalse);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a speaking question listens from the start, and a word of the line is enough', (tester) async {
      final state = await open(tester, level: 1);
      final q = await goTo(tester, state, QuizKind.speak, orAny: {QuizKind.echo});
      // L reads its line first, and the microphone waits for it (QA #147).
      await tester.pump(const Duration(seconds: 9));
      await tester.pump();
      // 듣고 따라 말하기 listens only once its button is pressed (QA 12/29); 말하기 at once.
      if (q.kind == QuizKind.echo) {
        expect(ear.listening, isFalse);
        await tester.tap(find.byIcon(Icons.mic_none_rounded));
        await tester.pump();
      }
      expect(ear.listening, isTrue);
      expect(find.byTooltip('말하기'), findsNothing);
      final words = [for (final i in q.sungTokens) q.tokens[i].word];
      ear.say('the');
      await tester.pump(const Duration(seconds: 2));
      expect(state.right, isNull); // a small word alone isn't singing along
      ear.say(words.take(words.length - 1).join(' '));
      await tester.pump();
      expect(state.right, isNull); // the rest may still come
      await tester.pump(const Duration(seconds: 1));
      expect(state.right, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('"지금은 말할 수 없어요" ends them for this quiz only', (tester) async {
      final state = await open(tester, level: 1);
      await goTo(tester, state, QuizKind.speak, orAny: {QuizKind.echo});
      await tester.pump();
      await tester.tap(find.text('지금은 말할 수 없어요'));
      await tester.pump();
      // It ends like an answer: a word about it, and a button to go on.
      expect(find.text('알겠어요! 이번 퀴즈에서는 이 유형이 안 나와요'), findsOneWidget);
      expect((state.run as QuizRun).counted, (state.run as QuizRun).step);
      await tester.tap(find.text('계속'));
      await tester.pump();
      expect([for (final q in state.run.left as List<QuizQuestion>) q.kind].where(speakingKinds.contains), isEmpty);
      expect(ear.on, isFalse);
      await tester.pump(const Duration(seconds: 5));
      // The next quiz asks them again.
      await tester.pumpWidget(const SizedBox());
      final next = await open(tester, level: 1);
      expect([for (final q in next.run.left as List<QuizQuestion>) q.kind].where(speakingKinds.contains), isNotEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a short answer can be checked, and a right tap needs no 확인', (tester) async {
      final state = await open(tester, level: 3);
      final q = await goTo(tester, state, QuizKind.build);
      await tester.tap(find.text(q.chips.first).last);
      await tester.pump();
      await tester.tap(find.text('확인'));
      await tester.pump();
      expect(state.right, isFalse);
      // The word stays where it was put; the right line is below.
      expect(find.text(q.chips.first), findsWidgets);
      state.goOn();
      await tester.pump();
      final (state2, blank) = await blankAfter(tester, state);
      await tester.tap(find.text(blank.chips[blank.answerChips.first]).last);
      await tester.pump();
      expect(state2.right, isTrue);
      expect(find.byTooltip('단어장에 저장'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('a wrong tap counts at once, a wrong order too, and shows what was put where', (tester) async {
      final state = await open(tester);
      final two = await goTo(tester, state, QuizKind.blanks);
      for (final i in two.answerChips.reversed) {
        await tester.tap(find.text(two.chips[i]).last);
        await tester.pump();
      }
      expect(state.right, isFalse); // every blank filled by hand and wrong: wrong at once (QA 12/29)
      expect(find.byTooltip('단어장에 저장'), findsNWidgets(2)); // both words asked have their card
      final at = [for (final w in two.slotWords) tester.getTopLeft(find.text(w).first)];
      expect(at[0].dy > at[1].dy || at[0].dy == at[1].dy && at[0].dx > at[1].dx, isTrue);
      state.goOn();
      await tester.pump();

      final (state2, blank) = await blankAfter(tester, state);
      // the check stays at the bottom, off until something is picked (v3)
      expect(tester.widget<Semantics>(find.bySemanticsLabel('확인').first).properties.enabled, isFalse);
      await tester.tap(find.text(blank.chips.firstWhere((c) => !QuizBuilder.same(c, blank.slotWords.first))).last);
      await tester.pump();
      expect(state2.right, isFalse);
      await tester.pump(const Duration(seconds: 5));
    });
  });
}
