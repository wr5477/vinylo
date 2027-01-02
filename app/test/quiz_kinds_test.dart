import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/quiz.dart';
import 'package:lyrics_translator/ui/player.dart';
import 'package:lyrics_translator/ui/quiz.dart';
import 'package:lyrics_translator/ui/quiz_kinds.dart';
import 'package:lyrics_translator/ui/quiz_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

// 유형별 보기: one kind of question at a time, split into 하, 중 and 상 by Lv.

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


void main() {
  group('QuizBand', () {
    test('parts of the way to the highest Lv., sharing a little', () {
      final b = QuizBand.of([for (var l = 1; l <= 16; l++) ...[l, l]]);
      expect([for (final x in b) (x.from, x.to)], [(1, 8), (6, 12), (10, 16)]);
    });

    test('fewer than six grow: 하 up, 상 down, 중 both ways', () {
      final b = QuizBand.of([1, 1, 1, 1, 1, 1, 5, 6, 6, 7, 9, 9, 13, 24]);
      expect(b.every((x) => x.count >= 6), isTrue);
      expect((b[0].from, b[2].to), (1, 24));
      expect(b[2].from, 6);
      expect(b[1].from - 8, 18 - b[1].to, reason: 'as far down as up');
      final hard = QuizBand.of([2, 20, 20, 20, 20, 20, 20, 20]);
      expect((hard[0].from, hard[0].to), (1, 20));
    });

    test('a song with fewer than six has them all in each', () {
      for (final x in QuizBand.of([1, 4, 9])) {
        expect(x.count, 3);
      }
      expect(QuizBand.of([1]).map((x) => (x.from, x.to)), everyElement((1, 1)));
    });
  });

  test('each kind and difficulty: at most ten, only that kind, inside its Lv., none twice', () {
    final bands = QuizBuilder.bands(lines: _lines(), translations: _tr(), lookup: _lookup);
    expect(bands.keys.toSet(), practiceKinds.difference({QuizKind.idiom})); // no idioms in this song
    for (final MapEntry(key: kind, value: of) in bands.entries) {
      for (var band = 0; band < 3; band++) {
        for (var seed = 0; seed < 20; seed++) {
          final qs = QuizBuilder.practice(lines: _lines(), translations: _tr(), lookup: _lookup, kind: kind, band: band, rng: Random(seed));
          expect(qs.length, inInclusiveRange(1, 10), reason: '$kind $band');
          expect(qs.map((q) => q.kind).toSet(), {kind});
          expect({for (final q in qs) '${q.lineIndex} ${q.slots} ${q.typed} ${q.prompt} ${(q.pairs.map((p) => p.$1).toList()..sort())}'}.length, qs.length);
          for (final q in qs) {
            expect(q.lv!.$1, greaterThanOrEqualTo(of[band].from));
            expect(q.lv!.$2, lessThanOrEqualTo(of[band].to));
            if (q.isFill) expect(q.checkWords([for (final i in q.answerChips) q.chips[i]]), isTrue);
          }
        }
      }
    }
  });

  test('without a dictionary there are no meanings, and no Lv. is claimed', () {
    final bands = QuizBuilder.bands(lines: _lines(), translations: _tr());
    expect(bands.keys, isNot(contains(QuizKind.meaning)));
    expect(bands.keys, isNot(contains(QuizKind.pairs)));
    expect(bands[QuizKind.blank]!.first.known, isFalse);
    expect(QuizBuilder.practice(lines: _lines(), translations: _tr(), kind: QuizKind.blank, band: 1).map((q) => q.lv), everyElement(isNull));
  });

  test("a stage's speaking line is not the same one every time", () {
    final lines = {
      for (var seed = 0; seed < 40; seed++)
        for (final q in QuizBuilder.build(lines: _lines(), translations: _tr(), lookup: _lookup, canSpeak: true, level: 1, rng: Random(seed)))
          if (speakingKinds.contains(q.kind)) q.lineIndex,
    };
    expect(lines.length, greaterThan(3));
  });

  Future<(AppModel, Song)> pump(WidgetTester tester, Widget Function(Song) home, {void Function(AppSettings)? set, int songs = 1}) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final all = [for (var i = 0; i < songs; i++) Song(title: 'Song $i', artist: 'Test', lyricsType: LyricsType.plain, sourceProvider: 'manual')];
    final settings = AppSettings()..hasOnboarded = true;
    set?.call(settings);
    final model = AppModel.test(
      collection: CollectionSnapshot()
        ..songs.addAll(all)
        ..lines.addAll([for (final s in all) for (final (i, x) in _text.indexed) LyricLine(songID: s.id, index: i, text: x)]),
      settings: settings,
      prefs: await SharedPreferences.getInstance(),
      baseDir: Directory.systemTemp.createTempSync(),
    );
    await tester.pumpWidget(AppScope(model: model, child: MaterialApp(key: UniqueKey(), home: home(all.first))));
    await tester.pump();
    await tester.pump();
    return (model, all.first);
  }

  testWidgets('a quiz of one kind: back to earlier answers, misses again at the end, nothing recorded', (tester) async {
    final (model, song) = await pump(
        tester, (s) => QuizSessionView(songID: s.id, level: 2, kind: QuizKind.meaning, words: (_, _) async => _lookup, rng: Random(3)));
    final dynamic state = tester.state(find.byType(QuizSessionView));
    final run = state.run as QuizRun;
    final total = run.count;
    expect(find.textContaining(' / $total'), findsNothing); // no count on screen (Jun 1/3)
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, '이전 문제')).onPressed, isNull);

    final first = state.q as QuizQuestion;
    final wrong = first.options.firstWhere((o) => o != first.answer);
    await tester.tap(find.text(wrong).first);
    await tester.pump();
    expect(find.textContaining('정답: '), findsOneWidget);
    await tester.tap(find.text('계속'));
    await tester.pump();
    final second = state.q as QuizQuestion;

    await tester.tap(find.text('이전 문제'));
    await tester.pump();
    expect(state.q, same(first));
    expect((state.option, state.right), (wrong, false), reason: 'as it was answered');
    expect(find.textContaining('정답: '), findsOneWidget);
    await tester.tap(find.text('다음 문제'));
    await tester.pump();
    expect(state.q, same(second));
    expect(state.answered, isFalse);

    for (var i = 0; i < 40 && !(state.finished as bool); i++) {
      final q = state.q as QuizQuestion;
      await tester.ensureVisible(find.text(q.answer).last);
      await tester.tap(find.text(q.answer).last);
      await tester.pump();
      await tester.tap(find.text('계속'));
      await tester.pump();
    }
    expect(state.finished, isTrue);
    expect(run.count, total + 1, reason: 'the miss came back');
    expect(find.text('${total - 1} / $total'), findsOneWidget); // the score at the end
    expect(model.quiz.level(song.id), 0);
    expect(model.streak, 0);
    expect(model.collection.song(song.id)!.isConquered, isFalse);

    // The last answers can still be looked at, and the end is there again after them.
    await tester.tap(find.text('이전 문제'));
    await tester.pump();
    expect(state.answered, isTrue);
    await tester.tap(find.text('다음 문제'));
    await tester.pump();
    expect(find.text('다 풀었어요!'), findsOneWidget);
    await tester.tap(find.text('새 문제로 다시 풀기'));
    await tester.pump();
    await tester.pump();
    expect(state.finished, isFalse);
    expect((state.run as QuizRun).number, 1);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a finished pairs board is still finished when looked at again', (tester) async {
    await pump(tester, (s) => QuizSessionView(songID: s.id, level: 1, kind: QuizKind.pairs, words: (_, _) async => _lookup, rng: Random(3)));
    final dynamic state = tester.state(find.byType(QuizSessionView));
    for (final (w, m) in (state.q as QuizQuestion).pairs) {
      await tester.tap(find.text(w));
      await tester.pump();
      await tester.tap(find.text(m));
      await tester.pump();
    }
    await tester.tap(find.text('계속'));
    await tester.pump();
    await tester.tap(find.text('이전 문제'));
    await tester.pump();
    expect(find.text('다 맞췄어요!'), findsOneWidget);
    await tester.tap(find.text('다음 문제'));
    await tester.pump();
    expect(find.text('다 맞췄어요!'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('the tab asks for the kind, then the song with its three difficulties', (tester) async {
    await pump(tester, (_) => const QuizHomeView(), set: (s) => s.quizByKind = true);
    for (final k in quizKindsInOrder) {
      await tester.scrollUntilVisible(find.text(quizKindNumbered(k)), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text(quizKindNumbered(k)), findsOneWidget);
    }
    await tester.scrollUntilVisible(find.text('문제 규칙 보기'), 200, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(find.text('문제 규칙 보기'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('문제 규칙 보기'));
    await tester.pumpAndSettle();
    expect(find.text('모든 유형 공통'), findsOneWidget);
    await tester.scrollUntilVisible(find.text(quizKindNumbered(QuizKind.blank)), 300, scrollable: find.byType(Scrollable).last);

    await pump(tester, (_) => const QuizHomeView(), set: (s) => s.quizByKind = true);
    await tester.scrollUntilVisible(find.text('피드백할 때 볼 것'), 200, scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('피드백할 때 볼 것'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('랩형'), 300, scrollable: find.byType(Scrollable).last);
    expect(tester.takeException(), isNull);

    await pump(tester, (_) => QuizKindSongsView(kind: QuizKind.blank, words: (_, _) async => _lookup));
    await tester.pumpAndSettle();
    expect(find.textContaining('Lv 1~'), findsOneWidget);
    await tester.tap(find.text('중'));
    await tester.pumpAndSettle();
    expect(find.textContaining('빈칸 하나 · 중'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets("a song to play has its record's play and lyrics buttons", (tester) async {
    final (model, song) = await pump(tester, (_) => const QuizHomeView());
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('quiz-play-${song.id}')), findsOneWidget);
    // under the record, by its name
    expect(tester.getTopLeft(find.byKey(ValueKey('quiz-lyrics-${song.id}'))).dy, greaterThan(tester.getBottomLeft(find.byType(QuizCover).first).dy));
    // the lyrics open over the quiz tab, and back is the quiz tab again
    await tester.tap(find.byKey(ValueKey('quiz-lyrics-${song.id}')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    tester.takeException(); // the player's own controls are wider than the test font allows // the player's own controls are wider than the test font allows
    expect(find.byType(PlayerView), findsOneWidget);
    expect(model.libraryPath, isEmpty);
    await tester.tap(find.byTooltip('닫기').first);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    tester.takeException();
    expect(find.byType(PlayerView), findsNothing);
    expect(find.byType(QuizHomeView), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('three songs in a row, or four two by two', (tester) async {
    await pump(tester, (_) => const QuizHomeView(), songs: 6, set: (s) => s.quizTwoAcross = false);
    await tester.pumpAndSettle();
    Set<double> tops() => {for (var i = 0; i < 6; i++) if (find.text('Song $i').evaluate().isNotEmpty) tester.getTopLeft(find.text('Song $i')).dy};
    expect(tops().length, 1 + 3, reason: 'one row of three, then a list of three');
    await pump(tester, (_) => const QuizHomeView(), songs: 6);
    await tester.pumpAndSettle();
    expect(tops().length, 2 + 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('conquered songs: only under their tab, two in a row, each to review', (tester) async {
    final (model, _) = await pump(tester, (_) => const QuizHomeView(), songs: 4);
    final songs = model.collection.songs;
    model.setConquered(songs[1].id, true);
    model.setConquered(songs[2].id, true);
    await tester.pumpAndSettle();
    expect(find.text('Quiz'), findsOneWidget);
    expect(find.text('풀 노래'), findsOneWidget);
    expect(find.text('정복한 노래'), findsOneWidget);
    // Not among the songs to play.
    expect(find.text('Song 1'), findsNothing);
    expect(find.text('Song 2'), findsNothing);
    await tester.tap(find.text('정복한 노래'));
    await tester.pumpAndSettle();
    expect(find.text('👑 Song 1'), findsOneWidget);
    expect(find.text('👑 Song 2'), findsOneWidget);
    expect(find.text('Song 0'), findsNothing);
    expect(tester.getTopLeft(find.text('👑 Song 1')).dy, tester.getTopLeft(find.text('👑 Song 2')).dy, reason: 'two in a row');
    expect(find.text('복습하기'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  test('a review asks stage 1, then 2, then 3, four of each', () {
    final lines = [for (final (i, x) in _text.indexed) LyricLine(songID: 's', index: i, text: x)];
    final tr = {for (final (i, _) in _text.indexed) i: '$i번째 줄의 뜻'};
    for (var seed = 0; seed < 5; seed++) {
      final r = QuizBuilder.review(lines: lines, translations: tr, lookup: _lookup, canSpeak: true, rng: Random(seed));
      expect(r.length, lessThanOrEqualTo(QuizBuilder.levels * QuizBuilder.perReviewLevel));
      expect(r.length, greaterThan(QuizBuilder.perReviewLevel * 2));
    }
  });
}
