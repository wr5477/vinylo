import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/app/dictionaries.dart';
import 'package:lyrics_translator/app/quiz_check_store.dart';
import 'package:lyrics_translator/app/quiz_words.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/llm.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/quiz.dart';
import 'package:lyrics_translator/core/quiz_check.dart';
import 'package:lyrics_translator/ui/quiz_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A light AI checks the words of a song's quiz once (Jun 1/2). The lines were written for this test.
class _Engine extends CloudChatEngine {
  final FutureOr<String> Function(String user) answer;
  var asked = 0;
  _Engine(this.answer) : super('k', 'm', null);
  @override
  String get id => 'test';
  @override
  EngineKind get kind => EngineKind.gemini;
  @override
  Future<String> complete({required String system, required String user, required int maxTokens}) async {
    asked++;
    return answer(user);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => rootBundle.clear());

  const text = ['The high was worth it all', 'We read the Reddit subs all night', 'Lift me up again'];
  const korean = {0: '그 쾌감은 그럴 가치가 있었어', 1: '우린 밤새 게시판 글을 읽었어', 2: '나를 다시 일으켜 줘'};
  final lines = [for (final (i, s) in text.indexed) LyricLine(songID: 's', index: i, text: s)];
  QuizWord? at(QuizLookup l, int line, String word) {
    final ts = QuizToken.split(text[line]);
    final i = ts.indexWhere((t) => t.word == word);
    return l(word, korean[line], QuizQuestion.textUpTo(ts, i), QuizQuestion.textAfter(ts, i));
  }

  test('the wrong ones are read by id, and one for another word is left out', () {
    const asked = [CheckItem('a|high', 'high', '높은'), CheckItem('b|go', 'go', '바둑'), CheckItem('c|off', 'off', '떨어져'), CheckItem("d|livin'", "livin'", '살다')];
    expect(QuizCheck.parse('{"w":{"1":["high","쾌감",0],"#2":["Go","가자",0],"3":["ice","얼음",0],"4":["livin\'","살다",0],"9":["x","y",0]}}', asked).wrong, {'a|high', 'b|go'});
    expect(QuizCheck.parse('{"w":{"1":["high","높은",1]}}', asked).wrong, isEmpty);
    expect(() => QuizCheck.parse('{"x":1}', asked), throwsA(isA<LLMError>()));
    final many = [for (var i = 0; i < 10; i++) CheckItem('$i', 'w$i', 'm')];
    expect(() => QuizCheck.parse('{"w":{${[for (var i = 0; i < 10; i++) '"${i + 1}":["w$i","z",0]'].join(',')}}}', many), throwsA(isA<LLMError>()));
  });

  test('only what the quiz would ask is shown, and a wrong one is not asked; nothing is added', () async {
    final base = (await quizLookup(lines, 'ko'))!;
    final items = {for (final l in wordsToCheck(base, lines, korean)) for (final x in l.items) x.word: x};
    expect(at(base, 0, 'high')!.sure, isFalse);
    expect(items.keys, isNot(contains('high')));
    expect(items['night']!.meaning, at(base, 1, 'night')!.meanings.first);
    final l = withCheck(base, QuizCheck({items['night']!.key}));
    expect(at(l, 1, 'night')!.sure, isFalse);
    expect(at(l, 1, 'night')!.meanings, at(base, 1, 'night')!.meanings);
    expect(at(l, 0, 'high')!.sure, isFalse);
  });

  test('an idiom is sure only when the translation says it, also with one meaning', () {
    expect(QuizWord.sureIdiom(null, '나를 들어 올려'), isFalse);
    expect(QuizWord.sureIdiom(0, '포기하지 마'), isTrue);
    expect(QuizWord.sureIdiom(null, null), isTrue);
  });

  test('a song is asked about once and kept; a failure is left alone for a while', () async {
    final dir = Directory.systemTemp.createTempSync();
    addTearDown(() => dir.deleteSync(recursive: true));
    final ko = Language.korean;
    List<CheckLine> words() => [(text: text[0], translation: korean[0], items: const [CheckItem('k', 'high', '높은')])];
    final e = _Engine((_) => '{"w":{"1":["high","쾌감",0]}}');
    final store = QuizCheckStore(dir);
    await Future.wait([store.ask('s', lines, korean, ko, e, words), store.ask('s', lines, korean, ko, e, words)]);
    expect(e.asked, 1);
    expect(QuizCheckStore(dir).known('s', lines, korean, 'ko')!.wrong, {'k'});
    expect(QuizCheckStore(dir).known('s', lines, {...korean, 0: '다른 번역'}, 'ko'), isNull);
    store.forget('s');
    expect(QuizCheckStore(dir).known('s', lines, korean, 'ko'), isNull);

    final bad = _Engine((_) => throw LLMError.refused);
    expect(await store.ask('t', lines, korean, ko, bad, words), isNull);
    expect(await store.ask('t', lines, korean, ko, bad, words), isNull);
    expect(bad.asked, 1);
  });

  test('renew keeps what was asked, the second tries and the number of questions', () {
    QuizQuestion q(String p) => QuizQuestion(kind: QuizKind.meaning, lineIndex: 0, prompt: p, options: const ['a', 'b'], answer: 'a');
    final run = QuizRun([q('a'), q('b'), q('c'), q('d')])..answer(false)..next();
    run.renew([q('a'), q('b'), q('x'), q('y'), q('z')]);
    expect([for (final x in run.left) x.prompt], ['b', 'x', 'y', 'a']);
    run.renew([q('b')]);
    expect([for (final x in run.left) x.prompt], ['b', 'a']);
    while (!run.done) {
      run
        ..answer(true)
        ..next();
    }
    expect(run.progress, 1);
  });

  testWidgets('the quiz starts without waiting, and the questions to come use the answer', (t) async {
    const lyric = ['The glass is empty on the table', 'A yellow bird sings in the garden', 'Every window holds a quiet story', 'We follow the river to the city', 'The high was worth the quiet pain'];
    const said = ['탁자 위의 잔은 비어 있어', '노란 새가 정원에서 노래해', '모든 창문은 조용한 이야기를 품고 있어', '우리는 강을 따라 도시로 가', '그 쾌감은 조용한 아픔만큼 값졌어'];
    SharedPreferences.setMockInitialValues({});
    final song = Song(title: 'Song', artist: 'Test', lyricsType: LyricsType.plain, sourceProvider: 'manual');
    final ls = [for (final (i, x) in lyric.indexed) LyricLine(songID: song.id, index: i, text: x)];
    final snap = CollectionSnapshot()
      ..songs.add(song)
      ..lines.addAll(ls);
    for (final (i, k) in said.indexed) {
      snap.translations.add(Translation(songID: song.id, index: i, targetLanguage: 'ko', text: k, engineID: 'x', promptVersion: 'x', outcome: Outcome.translated));
    }
    late QuizLookup words;
    await t.runAsync(() async {
      words = (await quizLookup(ls, 'ko'))!;
      await Dictionaries.instance.cardMaker('glass', 'ko');
    });
    final wait = Completer<String>();
    var prompt = '';
    final engine = _Engine((u) {
      prompt = u;
      return wait.future;
    });
    final model = AppModel.test(collection: snap, settings: AppSettings()..hasOnboarded = true, prefs: await SharedPreferences.getInstance(), baseDir: Directory.systemTemp.createTempSync())
      ..engineForTest = engine;
    await t.pumpWidget(AppScope(model: model, child: MaterialApp(home: QuizSessionView(songID: song.id, level: 1, kind: QuizKind.meaning, words: (_, _) async => words, rng: Random(3)))));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    final dynamic state = t.state(find.byType(QuizSessionView));
    final first = state.q as QuizQuestion;
    final before = (state.run as QuizRun).count;
    expect(engine.asked, 1);
    final coming = (state.run as QuizRun).left.skip(1).firstWhere((x) => x.prompt != first.prompt && !x.prompt.contains(' '));
    final id = RegExp('#(\\d+) ${coming.prompt}:', caseSensitive: false).firstMatch(prompt)![1];
    wait.complete('{"w":{"$id":["${coming.prompt}","x",0]}}');
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(state.q, same(first));
    expect((state.run as QuizRun).count, lessThanOrEqualTo(before));
    expect([for (final x in (state.run as QuizRun).left.skip(1)) x.prompt], isNot(contains(coming.prompt)));
    expect(model.quizChecks.known(song.id, ls, model.translationsFor(song.id), 'ko'), isNotNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });
}
