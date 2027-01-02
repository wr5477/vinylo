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

class _Translator extends _Engine {
  final Map<int, String> said;
  _Translator(super.answer, this.said);
  @override
  Stream<LineResult> translateSong(List<LyricLine> lines, Language target) => Stream.fromIterable([for (final l in lines) Translated(l.index, said[l.index]!)]);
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
    expect(items['read']!.meaning, at(base, 1, 'read')!.meanings.first);
    final l = withCheck(base, QuizCheck({items['read']!.key}));
    expect(at(l, 1, 'read')!.sure, isFalse);
    expect(at(l, 1, 'read')!.meanings, at(base, 1, 'read')!.meanings);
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

  test('an idiom the translation does not show is asked about for the word card, first when there are too many', () async {
    const words = ['She left her glass on the table', 'We left it all on the table', 'Never give up on me'];
    const said = {0: '그녀는 잔을 탁자 위에 두고 갔어', 1: '우린 아쉬움 없이 다 쏟아부었어', 2: '나를 포기하지 마'};
    final ls = [for (final (i, s) in words.indexed) LyricLine(songID: 's', index: i, text: s)];
    final base = (await quizLookup(ls, 'ko'))!;
    final en = await Dictionaries.instance.en();
    final without = [for (final l in wordsToCheck(base, ls, said)) ...l.items];
    final asked = [for (final l in wordsToCheck(base, ls, said, en: en)) ...l.items];
    expect(without.every((x) => x.sure), isTrue);
    expect([for (final x in asked) if (x.sure) x.key], containsAll([for (final x in without) x.key]));
    for (final x in asked.where((x) => !x.sure)) {
      expect(en.entries.containsKey(x.word.toLowerCase()) || x.word.contains(' '), isTrue);
    }

    final many = [for (var i = 0; i < 450; i++) (text: 'l$i', translation: null, items: [CheckItem('$i', 'w$i', 'm', sure: i < 430)])];
    final sent = QuizCheck.user(many).$2;
    expect(sent.length, QuizCheck.maxItems);
    expect(sent.where((x) => !x.sure).length, 20);
  });

  test('many unsure idioms may be wrong; the sure words may not', () {
    final items = [for (var i = 0; i < 20; i++) CheckItem('$i', 'w$i', 'm', sure: i < 9)];
    String answer(bool Function(int) wrong) => '{"w":{${[for (var i = 0; i < 20; i++) '"${i + 1}":["w$i","z",${wrong(i) ? 0 : 1}]'].join(',')}}}';
    expect(QuizCheck.parse(answer((i) => i >= 9), items).wrong.length, 11);
    expect(() => QuizCheck.parse(answer((i) => i < 5), items), throwsA(isA<LLMError>()));
  });

  test('the word card shows the word, not an idiom the AI found to be none in the line', () async {
    final d = Dictionaries.instance;
    const before = 'Never ', after = ' up on me', line = 'Never give up on me';
    final idiom = (await d.cardMaker('give', 'ko', before: before, after: after))(null)!;
    expect(idiom.span.length, greaterThan(1));
    final check = QuizCheck({QuizCheck.keyOf(line, idiom.headword)});
    final own = (await d.cardMaker('give', 'ko', before: before, after: after, check: check))(null)!;
    expect(own.headword, 'give');
    expect(own.span, isEmpty);
    // the same words in another line keep the idiom
    final other = (await d.cardMaker('give', 'ko', before: 'Do not ', after: after, check: check))(null)!;
    expect(other.headword, idiom.headword);
    final picks = await d.picks(line, 'ko', song: [line], check: check);
    expect([for (final p in picks) p.card.headword], isNot(contains(idiom.headword)));
  });

  test('a song is checked right after its translation, and a failure leaves it as it was', () async {
    Future<(AppModel, String, _Engine)> add(FutureOr<String> Function(String) answer) async {
      SharedPreferences.setMockInitialValues({});
      final song = Song(title: 'Song', artist: 'Test', lyricsType: LyricsType.plain, sourceProvider: 'manual', status: SongStatus.done);
      final snap = CollectionSnapshot()
        ..songs.add(song)
        ..lines.addAll([for (final (i, x) in text.indexed) LyricLine(songID: song.id, index: i, text: x)]);
      final engine = _Translator(answer, korean);
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final model = AppModel.test(collection: snap, settings: AppSettings()..hasOnboarded = true, prefs: await SharedPreferences.getInstance(), baseDir: dir)..engineForTest = engine;
      model.startTranslation(song.id);
      for (var i = 0; i < 200 && (model.isTranslating(song.id) || engine.asked == 0); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await model.checkSong(song.id);
      return (model, song.id, engine);
    }

    final (model, id, engine) = await add((_) => '{"w":{"1":["x","y",1]}}');
    expect(model.collection.song(id)!.status, SongStatus.done);
    expect(engine.asked, 1);
    expect(model.songCheck(id), isNotNull);
    final (failed, other, again) = await add((_) => throw LLMError.refused);
    expect(failed.collection.song(other)!.status, SongStatus.done);
    expect(again.asked, 1);
    expect(failed.songCheck(other), isNull);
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
    final song = Song(title: 'Song', artist: 'Test', lyricsType: LyricsType.plain, sourceProvider: 'manual', status: SongStatus.done);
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
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50))); // the dictionary read above
    await t.pump();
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
