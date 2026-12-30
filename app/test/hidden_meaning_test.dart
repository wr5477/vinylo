import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/llm.dart';
import 'package:lyrics_translator/core/lyrics.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Answers with a hidden meaning, or fails.
class _Engine implements TranslationEngine {
  final bool fails;
  String? song;
  _Engine({this.fails = false});
  @override
  String get id => 'test';
  @override
  bool get isAvailable => true;
  @override
  EngineKind get kind => EngineKind.gemini;
  @override
  Stream<LineResult> translateSong(List<LyricLine> lines, Language target) => const Stream.empty();
  @override
  Future<Explanation> explain(LyricLine line, List<LyricLine> context, Language target, {String? song}) async {
    this.song = song;
    if (fails) throw const LLMError(LLMErrorKind.server);
    return Explanation(expressions: const [], hidden: const HiddenMeaning(kind: HiddenKind.context, quote: 'q', text: '새 해설'));
  }
}

/// The punchline or context box of a line's explanation: what is kept, and what is dropped.
void main() {
  final line = LyricLine(songID: 's', index: 0, text: "Quiet as the G in lasagna");
  Explanation read(Object? hidden, {String target = 'ko', List? expressions = const []}) => OutputValidator.explanation(
      jsonEncode({'expressions': ?expressions, 'hidden': hidden}), target: target, context: [line]);
  Map<String, String> box({String kind = 'punchline', String quote = 'G in Lasagna', String text = 'G가 소리 나지 않아요.'}) => {'kind': kind, 'quote': quote, 'text': text};

  test('a hidden meaning is read, kept and stored', () {
    final h = read(box()).hidden!;
    expect(h.kind, HiddenKind.punchline);
    expect(Explanation.fromJson(jsonDecode(jsonEncode(read(box()).toJson())) as Map<String, dynamic>).hidden!.text, h.text);
    expect(read(null).hidden, isNull);
    expect(read(box(), expressions: null).hidden, isNotNull);
  });

  test('one with made-up words, another kind or another language is dropped, not the explanation', () {
    expect(read(box(quote: 'silent as a mouse')).hidden, isNull);
    expect(read(box(kind: 'mood')).hidden, isNull);
    expect(read(box(text: 'The g is silent.')).hidden, isNull);
    expect(read('none').hidden, isNull);
  });

  test('a shortened word keeps its whole form; an English pick of a Korean line is not shown to an English reader', () {
    final answer = jsonEncode({
      'expressions': [
        {'phrase': '따바라', 'full': '따뜻한 바닐라 라떼', 'meaning': 'hot vanilla latte'},
        {'phrase': "kickin' in", 'full': "kickin' in", 'meaning': 'taking effect'},
      ],
    });
    const korean = "따바라 한 모금, caffeine이 kickin' in";
    final x = OutputValidator.explanation(answer, target: 'en', line: korean).expressions.single;
    expect(x.full, '따뜻한 바닐라 라떼');
    expect(Expression.fromJson(x.toJson()).full, x.full);
    final both = OutputValidator.explanation(answer, target: 'es', line: korean).expressions;
    expect(both, hasLength(2));
    expect(both.last.full, isEmpty);
  });

  test('the on-device prompt does not ask for one', () {
    expect(Prompts.explanationSystem(Language.korean), contains('"hidden"'));
    expect(Prompts.explanationSystem(Language.korean, hidden: false), isNot(contains('hidden')));
  });

  Future<(AppModel, String, int)> kept(_Engine engine, String version) async {
    SharedPreferences.setMockInitialValues({});
    final snap = CollectionSnapshot();
    final song = Song(title: 'T', artist: 'A', duration: 52, lyricsType: LyricsType.synced, sourceProvider: 'x', status: SongStatus.done, addedAt: DateTime(2026));
    snap.addSong(song, LRCParser.parse(DemoContent.lrc));
    final index = snap.linesFor(song.id).first.index;
    snap.cacheExplanation(ExplanationRecord(
        songID: song.id, index: index, targetLanguage: 'ko', engineID: 'x', promptVersion: version,
        explanation: Explanation(expressions: const [Expression(phrase: 'low', meaning: '예전 해설')])));
    final model = AppModel.test(collection: snap, settings: AppSettings()..hasOnboarded = true,
        prefs: await SharedPreferences.getInstance(), baseDir: Directory.systemTemp.createTempSync())..engineForTest = engine;
    return (model, song.id, index);
  }

  test('an explanation from an earlier prompt is written anew, with the song named', () async {
    final engine = _Engine();
    final (model, id, index) = await kept(engine, 'p5');
    expect((await model.explain(id, index)).hidden!.text, '새 해설');
    expect(engine.song, 'T — A');
    expect(model.explanationIsOld(id, index), isFalse);
  });

  test('it stays when no new one comes, and a current one is not asked for again', () async {
    final (old, id, index) = await kept(_Engine(fails: true), 'p5');
    expect((await old.explain(id, index)).expressions.single.meaning, '예전 해설');
    final engine = _Engine();
    final (now, id2, index2) = await kept(engine, Prompts.explanationVersion);
    expect((await now.explain(id2, index2)).expressions.single.meaning, '예전 해설');
    expect(engine.song, isNull);
  });
}
