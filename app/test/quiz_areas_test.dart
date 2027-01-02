import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/grammar.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/quiz.dart';
import 'package:lyrics_translator/ui/quiz_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Original lines written for these tests (퀴즈 영역별 개편, 2026-12-29).
const _text = ['너도 알잖아 우리 사이를', '오늘 밤 하늘이 너무 예뻐서', '천천히 걸어가고 싶었어', '창문을 열면 바람이 불어와', '너도 알잖아 우리 사이를', '작은 꿈들이 반짝이고 있어', '기다리고 있었지만 너는 없었어', '조용한 거리를 혼자 걸었어'];

const _words = {
  '너도': '너',
  '알잖아': '알다',
  '우리': '우리',
  '사이를': '사이',
  '오늘': '오늘',
  '밤': '밤',
  '하늘이': '하늘',
  '너무': '너무',
  '예뻐서': '예쁘다',
  '천천히': '천천히',
  '걸어가고': '걸어가다',
  '싶었어': '싶다',
  '창문을': '창문',
  '열면': '열다',
  '바람이': '바람',
  '불어와': '불어오다',
  '작은': '작다',
  '꿈들이': '꿈',
  '반짝이고': '반짝이다',
  '있어': '있다',
  '기다리고': '기다리다',
  '있었지만': '있다',
  '너는': '너',
  '없었어': '없다',
  '조용한': '조용하다',
  '거리를': '거리',
  '혼자': '혼자',
  '걸었어': '걷다',
};
const _meanings = {
  '너': 'you',
  '알다': 'know',
  '우리': 'we',
  '사이': 'between',
  '오늘': 'today',
  '밤': 'night',
  '하늘': 'sky',
  '너무': 'too',
  '예쁘다': 'pretty',
  '천천히': 'slowly',
  '걸어가다': 'walk to',
  '싶다': 'want',
  '창문': 'window',
  '열다': 'open',
  '바람': 'wind',
  '불어오다': 'blow in',
  '작다': 'small',
  '꿈': 'dream',
  '반짝이다': 'twinkle',
  '있다': 'be',
  '기다리다': 'wait',
  '없다': 'not exist',
  '조용하다': 'quiet',
  '거리': 'street',
  '혼자': 'alone',
  '걷다': 'walk',
};
final _order = _words.keys.toList();

QuizWord? _lookup(String word, String? translation, [String? before, String? after]) {
  final head = _words[word.replaceAll(RegExp(r'[^가-힣]'), '')];
  if (head == null) return null;
  return QuizWord(headword: head, pos: '동사', meanings: [_meanings[head]!], level: 1 + _order.indexOf(word) % 20);
}

const _knowing = GrammarCard(
  id: 'you_know',
  title: '-잖아',
  level: 6,
  meaning: 'you know',
  note: 'Says the listener knows it too.',
  example: '알잖아',
  translation: 'you know',
);
const _but = GrammarCard(id: 'but', title: '-지만', level: 8, meaning: 'but', note: 'Joins two opposite things.', example: '좋지만', translation: 'it is good, but');
const _cards = [
  _knowing,
  _but,
  GrammarCard(id: 'because', title: '-어서', level: 5, meaning: 'because', note: '', example: '', translation: ''),
  GrammarCard(id: 'want', title: '-고 싶다', level: 4, meaning: 'want to', note: '', example: '', translation: ''),
  GrammarCard(id: 'if', title: '-면', level: 5, meaning: 'if, when', note: '', example: '', translation: ''),
];

/// What a finder would say of the lines: -잖아 in 알잖아, -지만 in 있었지만.
Map<int, List<GrammarHit>> _hits() => {
  for (final (i, l) in _text.indexed)
    if (l.indexOf('잖아') case final at when at >= 0)
      i: [GrammarHit(_knowing, start: at, end: at + 2)]
    else if (l.indexOf('지만') case final at when at >= 0)
      i: [GrammarHit(_but, start: at, end: at + 2)],
};

List<LyricLine> _lines() => [for (final (i, s) in _text.indexed) LyricLine(songID: 's', index: i, text: s)];
Map<int, String> _tr() => {for (final (i, _) in _text.indexed) i: 'line $i'};

void main() {
  test('every kind has its area; W2 is writing and listening', () {
    for (final k in QuizKind.values) {
      expect(k.areas, isNotEmpty);
    }
    expect(QuizKind.grammarFind.area, QuizArea.grammar);
    expect(QuizKind.dictate.areas, [QuizArea.writing, QuizArea.listening]);
    expect(QuizKind.listenBlank.area, QuizArea.listening);
  });

  test('a written word: case, marks and spaces do not count, one slip in a long English word', () {
    expect(QuizBuilder.written("Don't", 'dont'), WrittenGrade.right);
    expect(QuizBuilder.written('window', 'WINDOW!'), WrittenGrade.right);
    expect(QuizBuilder.written('window', 'windwo'), WrittenGrade.nearly);
    expect(QuizBuilder.written('window', 'windo'), WrittenGrade.nearly);
    expect(QuizBuilder.written('rain', 'rian'), WrittenGrade.nearly); // 4 letters: one slip
    expect(QuizBuilder.written('sky', 'skt'), WrittenGrade.wrong); // short: as it is
    expect(QuizBuilder.written('beautiful', 'beutifull'), WrittenGrade.nearly); // 8 or more: two
    expect(QuizBuilder.written('cries', 'cry'), WrittenGrade.nearly); // another form
    expect(QuizBuilder.written('wishes', 'wish'), WrittenGrade.nearly);
    expect(QuizBuilder.written('stopping', 'stop'), WrittenGrade.wrong); // nor -ing
    expect(QuizBuilder.written('children', 'child'), WrittenGrade.nearly);
    expect(QuizBuilder.written('cried', 'cry'), WrittenGrade.wrong); // but not the past (Jun 12/31)
    expect(QuizBuilder.written('went', 'go'), WrittenGrade.wrong);
    String? head(String w) => const {'걸었어': '걷다', '걷다': '걷다', '걸어': '걷다', '걸어요': '걷다'}[w];
    expect(QuizBuilder.written('걸었어', '걷다', head: head), WrittenGrade.wrong); // the past and not
    expect(QuizBuilder.written('걸어', '걸어요', head: head), WrittenGrade.nearly); // only the ending
    expect(QuizBuilder.written('window', 'wnidwo'), WrittenGrade.wrong);
    expect(QuizBuilder.written('걸어가고', '걸어 가고'), WrittenGrade.right);
    expect(QuizBuilder.written('걸어가고', '걸어가구'), WrittenGrade.nearly); // 3 syllables or more: one
    expect(QuizBuilder.written('걸어가고', '걸어오구'), WrittenGrade.wrong);
    expect(QuizBuilder.written('window', ''), WrittenGrade.wrong);
  });

  test('G1 and G2 ask the cards of the lines; without cards they give way to B and D', () {
    final g1 = <QuizQuestion>[], g2 = <QuizQuestion>[];
    for (var seed = 0; seed < 20; seed++) {
      for (var level = 2; level <= 3; level++) {
        final qs = QuizBuilder.build(
          lines: _lines(),
          translations: _tr(),
          lookup: _lookup,
          level: level,
          rng: Random(seed),
          grammar: _hits(),
          grammarCards: _cards,
        );
        expect(qs.length, inInclusiveRange(QuizBuilder.perStage(level) - 2, QuizBuilder.perStage(level)));
        g1.addAll(qs.where((q) => q.kind == QuizKind.grammarMeaning));
        g2.addAll(qs.where((q) => q.kind == QuizKind.grammarFind));
        final none = QuizBuilder.build(lines: _lines(), translations: _tr(), lookup: _lookup, level: level, rng: Random(seed));
        expect(none.map((q) => q.kind).toSet().intersection(grammarKinds), isEmpty);
      }
    }
    expect(g1, isNotEmpty);
    expect(g2, isNotEmpty);
    for (final q in g1) {
      expect(q.options.length, 4);
      expect(q.options.where(q.checkOption).single, q.grammar!.meaning);
      expect(q.prompt, anyOf('잖아', '지만'));
      expect(q.marked, isNotEmpty);
    }
    // 07 K2 (12/31 draft): the ending left out of its word, among other cards' endings.
    for (final q in g2) {
      expect(q.isFill, isTrue);
      expect(q.slotWords.single, anyOf('잖아', '지만'));
      expect(q.tokens[q.slots.single].glued, isTrue);
      expect(q.line, _text[q.lineIndex]);
      expect(q.chips.length, 4);
      expect(q.checkWords(q.slotWords), isTrue);
    }
  });

  test('W1 and W2: the words to write are words of the line; their chips make them', () {
    for (var seed = 0; seed < 10; seed++) {
      for (final kind in [QuizKind.write, QuizKind.dictate]) {
        for (final q in QuizBuilder.practice(lines: _lines(), translations: _tr(), lookup: _lookup, kind: kind, band: 1, rng: Random(seed))) {
          expect(q.isWrite, isTrue);
          expect(q.isFill, isFalse);
          expect(q.typed.length, kind == QuizKind.write ? 1 : inInclusiveRange(2, 3));
          if (kind == QuizKind.write) {
            // its letters, and two that don't belong
            expect(q.chips.length, q.typedWords.single.length + 2);
          } else {
            expect(q.typed.last - q.typed.first, q.typed.length - 1); // in a row
            for (final w in q.typedWords) {
              expect(q.chips, contains(w));
            }
          }
        }
      }
    }
  });

  testWidgets('W1 on screen: typed and checked, then by chips without the keyboard', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final song = Song(title: 'Night Road', artist: 'Test', lyricsType: LyricsType.plain, sourceProvider: 'manual');
    final model = AppModel.test(
      collection: CollectionSnapshot()
        ..songs.add(song)
        ..lines.addAll([for (final (i, s) in _text.indexed) LyricLine(songID: song.id, index: i, text: s)]),
      settings: AppSettings()..hasOnboarded = true,
      prefs: await SharedPreferences.getInstance(),
      baseDir: Directory.systemTemp.createTempSync(),
    );
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: MaterialApp(
          home: QuizSessionView(songID: song.id, level: 2, kind: QuizKind.write, words: (_, _) async => _lookup, rng: Random(1)),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    final dynamic state = tester.state(find.byType(QuizSessionView));
    var q = state.q as QuizQuestion;
    expect(find.text('빈칸에 들어갈 단어를 쓰세요'), findsOneWidget);
    expect(find.text(q.typedWords.single), findsNothing); // the word isn't shown
    await tester.enterText(find.byType(TextField), q.typedWords.single);
    await tester.pump();
    await tester.tap(find.text('확인'));
    await tester.pump();
    expect(state.right, isTrue);
    await tester.tap(find.text('계속'));
    await tester.pump(const Duration(milliseconds: 400));

    // Without the keyboard: the letters in order.
    await tester.tap(find.text('키보드 없이 풀기'));
    await tester.pump();
    expect(model.settings.quizWriteChips, isTrue);
    expect(find.byType(TextField), findsNothing);
    q = state.q as QuizQuestion;
    final letters = [...q.typedWords.single.split('')];
    for (final c in letters) {
      await tester.tap(find.text(c).last);
      await tester.pump();
    }
    await tester.tap(find.text('확인'));
    await tester.pump();
    expect(state.right, isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('14 on screen: a blank in each of three lines, one after another, all right to be right', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final song = Song(title: 'Night Road', artist: 'Test', lyricsType: LyricsType.plain, sourceProvider: 'manual');
    final model = AppModel.test(
      collection: CollectionSnapshot()
        ..songs.add(song)
        ..lines.addAll([for (final (i, s) in _text.indexed) LyricLine(songID: song.id, index: i, text: s)]),
      settings: AppSettings()..hasOnboarded = true,
      prefs: await SharedPreferences.getInstance(),
      baseDir: Directory.systemTemp.createTempSync(),
    );
    await tester.pumpWidget(
      AppScope(
        model: model,
        child: MaterialApp(
          home: QuizSessionView(songID: song.id, level: 2, kind: QuizKind.multiBlank, words: (_, _) async => _lookup, rng: Random(1)),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    final dynamic state = tester.state(find.byType(QuizSessionView));
    var q = state.q as QuizQuestion;
    expect(q.kind, QuizKind.multiBlank);
    expect(find.text('줄마다 빈칸을 채우세요'), findsOneWidget);
    expect(find.text('확인'), findsOneWidget); // a tap answers; 확인 stands there greyed (Jun 1/3)
    for (final row in q.rows) {
      await tester.tap(find.text(row.slotWords.single).last);
      await tester.pump(const Duration(milliseconds: 700));
    }
    await tester.pump();
    expect(state.right, isTrue);
    expect(find.text('정답!'), findsOneWidget);
    await tester.tap(find.text('계속'));
    await tester.pump(const Duration(milliseconds: 400));

    // One line missed: the right word shows there, the rest go on, and it is wrong.
    q = state.q as QuizQuestion;
    final first = q.rows.first;
    await tester.tap(find.text(first.chips.firstWhere((c) => !QuizBuilder.same(c, first.slotWords.single))).last);
    await tester.pump(const Duration(milliseconds: 1200));
    expect(state.right, isNull);
    for (final row in q.rows.skip(1)) {
      await tester.tap(find.text(row.slotWords.single).last);
      await tester.pump(const Duration(milliseconds: 700));
    }
    await tester.pump();
    expect(state.right, isFalse);
    expect(find.textContaining('정답: '), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
  });
}
