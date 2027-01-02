import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/app/dictionaries.dart';
import 'package:lyrics_translator/app/theme.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/en_grammar.dart';
import 'package:lyrics_translator/core/llm.dart';
import 'package:lyrics_translator/core/lyrics.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/word_language.dart';
import 'package:lyrics_translator/ui/explain_loader.dart';
import 'package:lyrics_translator/ui/line_detail.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The line sheet's words from the app's own dictionaries, there before the AI answers and when it can't, and how the
/// AI's answer joins them (Jun, 2026-12-30). With --dart-define=SHOTS=`dir` it also writes the sheets as pictures.
const shots = String.fromEnvironment('SHOTS');

class _Engine implements TranslationEngine {
  var answer = Completer<Explanation>();
  @override
  String get id => 'test';
  @override
  bool get isAvailable => true;
  @override
  EngineKind get kind => EngineKind.gemini;
  @override
  Stream<LineResult> translateSong(List<LyricLine> lines, Language target) => const Stream.empty();
  @override
  Future<Explanation> explain(LyricLine line, List<LyricLine> context, Language target, {String? song}) => answer.future;
}

void main() {
  late KoDict ko;
  late EnDict en;
  late EnGrammar grammar;
  late WordLanguage guess;
  late Map<String, int> levels;
  dynamic read(String name) => decodeDictionary(File('assets/dict/$name.json.gz').readAsBytesSync());

  setUpAll(() {
    ko = KoDict.fromJson(read('ko_en'));
    en = EnDict(read('en_ko'));
    grammar = EnGrammar.fromJson(read('en_grammar_ko'), en);
    guess = WordLanguage.fromJson(read('es_en_words'));
    levels = {for (final e in (read('en_levels') as Map).entries) e.key as String: (e.value as num).toInt()};
  });
  void use() => Dictionaries.instance.useForTests(ko: ko, en: en, enGrammar: grammar, enLevels: levels, guess: guess);

  Future<List<DictionaryPick>> picks(String line, String? translation) {
    use();
    return Dictionaries.instance.picks(line, 'ko', song: [line], translation: translation);
  }

  test('words whose meaning the translation shows come alone', () async {
    final p = await picks('Who picks up when you call?', '네가 전화하면 누가 받아?');
    expect(p.map((x) => (x.card.headword, x.meaning, x.sure)), [('pick up', '전화를 받다', true)]);
  });

  test('without one, a single word that may be wrong here', () async {
    final p = await picks('She ate and left no crumbs', '그 애 무대는 흠잡을 데 없었어');
    expect(p, hasLength(1));
    expect(p.single.sure, isFalse);
  });

  test('easy lines have something too, and only a line without words has nothing', () async {
    for (final line in ['I love you', 'You and me', 'Oh yeah, oh yeah', 'We walked home']) {
      expect(await picks(line, null), isNotEmpty, reason: line);
    }
    expect(await picks('123 ...', null), isEmpty);
  });

  test('an expression is about the same words when it covers them in the line', () async {
    const line = 'Who picks up when you call?';
    final p = (await picks(line, null)).first;
    expect(p.sameWords('picks up', line), isTrue);
    expect(p.sameWords('pick up', line), isTrue); // not as it stands in the line
    expect(p.sameWords('when you call', line), isFalse);
  });

  final key = GlobalKey();
  Future<void> shot(WidgetTester t, String name) async {
    if (shots.isEmpty) return;
    await t.runAsync(() async {
      final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  Future<(AppModel, _Engine, String)> open(WidgetTester t, String text, String translation, {bool ready = false}) async {
    if (shots.isNotEmpty) {
      await t.runAsync(() async {
        final suit = FontLoader('SUIT');
        for (final w in ['Regular', 'Bold']) {
          suit.addFont(Future.value(ByteData.sublistView(File('assets/fonts/SUIT-$w.ttf').readAsBytesSync())));
        }
        await suit.load();
        final flutter = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
        await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(File('$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').readAsBytesSync())))).load();
      });
      AppTheme.fontFamilyOverride = 'SUIT';
    }
    use();
    t.view.physicalSize = const Size(780, 1500);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final snap = CollectionSnapshot();
    final song = Song(title: 'T', artist: 'A', duration: 52, lyricsType: LyricsType.synced, sourceProvider: 'demo', status: SongStatus.done, addedAt: DateTime(2026));
    snap.addSong(song, LRCParser.parse('[00:01.00] $text'));
    snap.translations.add(Translation(songID: song.id, index: 0, targetLanguage: 'ko', text: translation, engineID: 'x', promptVersion: 'x', outcome: Outcome.translated));
    final model = AppModel.test(collection: snap, settings: AppSettings()..hasOnboarded = true, prefs: await SharedPreferences.getInstance(), baseDir: Directory.systemTemp.createTempSync());
    final engine = _Engine();
    if (ready) model.engineForTest = engine;
    await t.pumpWidget(AppScope(
      model: model,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(fontFamily: shots.isEmpty ? null : 'SUIT'),
        home: RepaintBoundary(key: key, child: Scaffold(backgroundColor: const Color(0xFF16171B), body: LineDetailView(songID: song.id, index: 0, canReplay: true, engine: engine))),
      ),
    ));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    return (model, engine, song.id);
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 1));
  }

  const picksUp = Expression(phrase: 'picks up', meaning: '받다', note: '걸려 온 전화를 받을 때 써요.', markedExample: 'She never [picks up].', exampleTranslation: '걔는 전화를 절대 안 받아.', level: 8);

  testWidgets('the dictionary first, the AI after, its meaning in place of the same words', (t) async {
    final (model, engine, _) = await open(t, 'Who picks up when you call?', '네가 전화하면 누가 받아?');
    expect(find.text('전화를 받다'), findsOneWidget);
    expect(find.byType(ExplainLoader), findsOneWidget);
    await shot(t, '1-loading');

    engine.answer.complete(Explanation(expressions: const [picksUp]));
    await settle(t);
    expect(find.byType(ExplainLoader), findsNothing);
    expect(find.text('전화를 받다'), findsNothing);
    expect(find.text('받다'), findsOneWidget);
    await shot(t, '2-replaced');
    expect(model.collection.words, isEmpty);
    await close(t);
  });

  testWidgets('a word saved before the AI answers stays saved, once', (t) async {
    final (model, engine, _) = await open(t, 'Who picks up when you call?', '네가 전화하면 누가 받아?');
    await t.tap(find.byTooltip('단어장에 저장').first);
    await t.pump();
    engine.answer.complete(Explanation(expressions: const [picksUp]));
    await settle(t);
    expect(find.byTooltip('단어장에서 빼기'), findsOneWidget);
    expect(model.collection.words.map((w) => w.text), ['pick up']);
    await close(t);
  });

  testWidgets('a line always has a word while the AI works, though it may be wrong until then', (t) async {
    final (_, engine, _) = await open(t, 'She ate and left no crumbs', '그 애 무대는 흠잡을 데 없었어');
    expect(find.text('이 줄의 단어와 표현'), findsOneWidget);
    expect(find.text('eat and leave no crumbs'), findsOneWidget);
    await shot(t, '5-slang-waiting');
    engine.answer.complete(Explanation(
      expressions: const [Expression(phrase: 'ate and left no crumbs', meaning: '완벽하게 해내다', note: '무대나 옷차림이 흠잡을 데 없을 때 쓰는 슬랭이에요.')],
    ));
    await settle(t);
    expect(find.text('완벽하게 해내다'), findsOneWidget);
    expect(find.text('eat and leave no crumbs'), findsNothing);
    expect(find.textContaining('Lv.'), findsOneWidget); // the engine gave none: estimated
    await shot(t, '5-slang');
    await close(t);
  });

  testWidgets('one card before the AI answers: the hardest', (t) async {
    final (_, engine, _) = await open(t, "I'm a baker, I need that dough", '난 제빵사야, 그 돈이 필요해', ready: true);
    expect(find.textContaining('Lv.'), findsOneWidget);
    engine.answer.complete(Explanation(expressions: const []));
    await settle(t);
    await close(t);
  });

  testWidgets('a retry hides nothing: not the words, nor what the AI had found', (t) async {
    final (_, engine, _) = await open(t, 'She ate and left no crumbs', '그 애 무대는 흠잡을 데 없었어');
    engine.answer.completeError(const LLMError(LLMErrorKind.unavailable));
    await settle(t);
    expect(find.text('eat and leave no crumbs'), findsOneWidget);
    engine.answer = Completer();
    await t.tap(find.text('다시 시도'));
    await t.pump(const Duration(milliseconds: 50));
    expect(find.text('eat and leave no crumbs'), findsOneWidget);
    await settle(t);
    await close(t);
  });

  testWidgets('nothing more to say, and a hidden meaning', (t) async {
    var (_, engine, _) = await open(t, 'We walked home in the rain', '우리는 비를 맞으며 집까지 걸었어');
    engine.answer.complete(Explanation(expressions: const []));
    await settle(t);
    expect(find.text('이 줄의 단어와 표현'), findsOneWidget);
    expect(find.text('더 알아둘 슬랭이나 숨은 맥락은 없어요.'), findsOneWidget);
    await shot(t, '3-nothing');
    await close(t);

    (_, engine, _) = await open(t, "I'm a baker, I need that dough", '난 제빵사야, 그 돈이 필요해');
    engine.answer.complete(Explanation(
      expressions: const [Expression(phrase: 'dough', meaning: '돈', note: '돈을 뜻하는 슬랭이에요.', level: 18)],
      hidden: const HiddenMeaning(kind: HiddenKind.punchline, quote: 'dough', text: 'dough는 빵 반죽이면서 돈을 뜻하는 슬랭이에요. 제빵사라서 두 뜻이 다 통해요.'),
    ));
    await settle(t);
    expect(find.text('펀치라인'), findsOneWidget);
    await shot(t, '6-punchline');
    await close(t);
  });

  testWidgets('when the AI fails the words stay, with a retry', (t) async {
    final (_, engine, _) = await open(t, 'Who picks up when you call?', '네가 전화하면 누가 받아?');
    engine.answer.completeError(const LLMError(LLMErrorKind.unavailable));
    await settle(t);
    expect(find.text('전화를 받다'), findsOneWidget);
    expect(find.text('다시 시도'), findsOneWidget);
    await shot(t, '4-failed');
    await close(t);
  });
}
