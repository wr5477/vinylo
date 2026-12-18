import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/quiz.dart';
import 'package:lyrics_translator/ui/quiz_session.dart';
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

QuizWord? _lookup(String word, String? translation, [String? before]) {
  final k = QuizBuilder.fold(word);
  final m = _words[k];
  return m == null ? null : QuizWord(headword: k, pos: '명사', meanings: [m], level: 1 + _order.indexOf(k) % 30);
}

List<LyricLine> _lines([List<String> text = _text]) => [for (final (i, s) in text.indexed) LyricLine(songID: 's', index: i, text: s)];
Map<int, String> _tr([List<String> text = _text]) => {for (final (i, _) in text.indexed) i: '$i번째 줄의 뜻'};

List<QuizQuestion> _build(int level, int seed, {Set<int> saved = const {}, bool canSpeak = true, QuizLookup? lookup = _lookup}) => QuizBuilder.build(
    lines: _lines(), translations: _tr(), saved: saved, lookup: lookup, canSpeak: canSpeak, level: level, rng: Random(seed));

void main() {
  group('the questions', () {
    test('every one can be answered, at every stage', () {
      for (var seed = 0; seed < 30; seed++) {
        for (var level = 1; level <= QuizBuilder.levels; level++) {
          final qs = _build(level, seed);
          expect(qs.length, inInclusiveRange(QuizBuilder.perLevelShort, QuizBuilder.perLevel));
          for (final q in qs) {
            if (q.isFill) {
              final left = [...q.chips];
              for (final w in q.slotWords) {
                final i = left.indexWhere((c) => QuizBuilder.same(c, w));
                expect(i, isNonNegative, reason: '$w in ${q.chips}');
                left.removeAt(i);
              }
              expect(q.checkWords(q.slotWords), isTrue);
              expect(q.line, _text[q.lineIndex]);
              if (q.kind == QuizKind.blank) expect(q.chips.length, level + 2);
            } else if (q.kind == QuizKind.pairs) {
              expect(q.pairs.length, 4);
              expect(q.pairs.map((p) => p.$2).toSet().length, q.pairs.length);
            } else if (q.kind != QuizKind.speak) {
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
      double mean(int level) {
        final lv = [
          for (var seed = 0; seed < 40; seed++)
            for (final q in _build(level, seed).where((q) => q.kind == QuizKind.blank || q.kind == QuizKind.blanks))
              for (final w in q.slotWords) _lookup(w, null)!.level!,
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

    test('the next line never has two right answers', () {
      // "Morning light …" is followed by three different lines over the song.
      final follows = {1, 6, 12}.map((i) => _text[i]).toSet();
      for (var seed = 0; seed < 60; seed++) {
        for (final q in _build(3, seed).where((q) => q.kind == QuizKind.next && q.prompt == _text[0])) {
          expect(q.options.where(follows.contains).length, 1);
        }
      }
    });

    test('speaking only when the phone can; no meanings without a dictionary', () {
      for (var level = 1; level <= 3; level++) {
        expect(_build(level, 1).map((q) => q.kind), contains(QuizKind.speak));
        expect(_build(level, 1, canSpeak: false).map((q) => q.kind), isNot(contains(QuizKind.speak)));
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

  test('stage 1 asks no whole line, and closes with the words it asked', () {
    for (var seed = 0; seed < 30; seed++) {
      final qs = _build(1, seed);
      expect(qs.map((q) => q.kind), isNot(contains(QuizKind.build)));
      expect(qs.first.kind, QuizKind.meaning);
      expect(qs.last.kind, QuizKind.pairs);
      final asked = {
        for (final q in qs)
          if (q.kind == QuizKind.blank) ...q.slotWords.map(QuizBuilder.fold) else if (q.kind == QuizKind.meaning) QuizBuilder.fold(q.prompt),
      };
      for (final (w, _) in qs.last.pairs) {
        expect(asked, contains(QuizBuilder.fold(w)));
      }
    }
  });

  test('stage 2 puts together only the chorus, stage 3 other lines too', () {
    const text = [
      'Morning light is falling', 'Hold the silver moon', 'Paper boats are sailing', 'Every dream becomes a story', //
      'I keep walking slowly', 'You never wanted gold', 'Sing my name tonight', 'The garden sleeps beneath',
      'Morning light is falling', 'Hold the silver moon', 'Paper boats are sailing', 'Every dream becomes a story',
    ];
    for (var seed = 0; seed < 20; seed++) {
      List<int> built(int level) => [
            for (final q in QuizBuilder.build(lines: _lines(text), translations: _tr(text), lookup: _lookup, level: level, rng: Random(seed)))
              if (q.kind == QuizKind.build) q.lineIndex,
          ];
      expect(built(2), everyElement(lessThan(4)));
      expect(built(3).where((i) => i < 4), isNotEmpty);
      expect(built(3).where((i) => i >= 4), isNotEmpty);
    }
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
      expect(QuizBuilder.heard('새벽 바람만 불어와', '새벽바람만 불어 와'), 1);
    });

    test('chooses the next line', () {
      const q = QuizQuestion(
          kind: QuizKind.next, lineIndex: 0, options: ['Paper boats are sailing', 'Hold the silver moon'], answer: 'Hold the silver moon');
      expect(q.optionFrom('hold the silver moon'), 'Hold the silver moon');
      expect(q.optionFrom('good morning'), isNull);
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
          if (const {QuizKind.build, QuizKind.half, QuizKind.speak, QuizKind.next}.contains(q.kind)) expect(q.lineIndex, greaterThan(1));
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
    expect(QuizBuilder.heard(text[0], 'paper boats are sailing'), 1);
  });

  test('the mix follows the song', () {
    const story = SongTraits(uniqueLines: 30, totalLines: 34, vocabulary: 80, wordsPerLine: 8);
    const chorus = SongTraits(uniqueLines: 24, totalLines: 58, vocabulary: 55, wordsPerLine: 7);
    const rap = SongTraits(uniqueLines: 60, totalLines: 64, vocabulary: 200, wordsPerLine: 13);
    const sparse = SongTraits(uniqueLines: 12, totalLines: 40, vocabulary: 20, wordsPerLine: 5);
    int total(Map<QuizKind, int> m) => m.values.reduce((a, b) => a + b);
    for (var level = 1; level <= 3; level++) {
      for (final s in [story, chorus, rap]) {
        expect(total(QuizBuilder.mix(level, s)), QuizBuilder.perLevel);
      }
      expect(total(QuizBuilder.mix(level, sparse)), QuizBuilder.perLevelShort);
      expect(QuizBuilder.mix(level, rap)[QuizKind.build], 0);
      expect(QuizBuilder.mix(1, story)[QuizKind.build], 0);
    }
    expect(QuizBuilder.mix(2, chorus)[QuizKind.next], greaterThan(QuizBuilder.mix(2, story)[QuizKind.next]!));
  });

  test('a spoken line is judged loosely', () {
    const line = "I keep walking slowly down the river";
    expect(QuizBuilder.heard(line, 'i keep walking slowly down the river'), 1);
    expect(QuizBuilder.heard(line, 'I keep working slowly down a river'), greaterThanOrEqualTo(QuizBuilder.heardEnough));
    expect(QuizBuilder.heard(line, 'what is the weather'), lessThan(QuizBuilder.heardEnough));
    expect(QuizBuilder.heard(line, ''), 0);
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
      if (q.kind == QuizKind.speak) {
        await tester.tap(find.text('지금은 말할 수 없어요'));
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
        await tester.tap(find.text('확인'));
        await tester.pump();
      }
      expect(tester.takeException(), isNull);
      expect(state.right, isNotNull, reason: '${q.kind} ${q.line} ${q.chips}');
      await tester.tap(find.text('계속하기'));
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(state.finished, isTrue);
    expect(kinds, containsAll([QuizKind.pairs, QuizKind.blank, QuizKind.half, QuizKind.meaning]));
    expect(find.text('1단계 완료!'), findsOneWidget);
    expect(model.quiz.level(song.id), 1);
    expect(model.quiz.scores[song.id]![1], lessThan(100));
    await tester.pump(const Duration(seconds: 5));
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
      child: MaterialApp(home: QuizSessionView(songID: song.id, level: 2, words: (_, _) async => _lookup, rng: Random(3))),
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
    expect(state.placed.last, 0);
    await tester.tap(find.byKey(const ValueKey('placed 1')));
    await tester.pump();
    expect(state.placed, isNot(contains(1)));
    expect(tester.takeException(), isNull);
  });
}
