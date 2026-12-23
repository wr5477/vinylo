import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Route;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/app/dictionaries.dart';
import 'package:lyrics_translator/app/quiz_words.dart';
import 'package:lyrics_translator/app/speech.dart';
import 'package:lyrics_translator/app/theme.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/es_dictionary.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/word_language.dart';
import 'package:lyrics_translator/main.dart';
import 'package:lyrics_translator/ui/say_button.dart';
import 'package:lyrics_translator/ui/word_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The word card in a Spanish song (QA #129): Spanish meanings, the switch to English, the voice, the
/// level and the word book. The lines were written for the test. SHOTS=`dir` writes pictures.
const shots = String.fromEnvironment('SHOTS');

const _es = [
  'Son las once y no llegas', 'camino sin ti por la calle', 'Te quiero y no sé por qué', 'dámelo todo esta noche', 'Sin embargo te espero',
  'I only want you to stay with me', 'y bailo solo en la cocina', 'No, no, no',
];
const _en = ['I was only here once before', 'and it was a sin to leave you', 'Now I bake a pie for the two of us', 'and the rain is on the window'];

void main() {
  late EnDict en;
  late EsDict es;
  late WordLanguage guess;
  late Map<String, int> levels;

  setUpAll(() {
    Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
    en = EnDict(read('en_ko'));
    es = EsDict.fromJson(read('es_ko'));
    guess = WordLanguage.fromJson(read('es_en_words'));
    levels = read('es_levels').map((k, v) => MapEntry(k, (v as num).toInt()));
  });

  List<LyricLine> lines(String id, List<String> text) => [for (final (i, t) in text.indexed) LyricLine(songID: id, index: i, text: t)];

  Future<AppModel> app(WidgetTester t) async {
    if (shots.isNotEmpty) {
      await t.runAsync(() async {
        final suit = FontLoader('SUIT');
        for (final w in ['Regular', 'Bold']) {
          suit.addFont(Future.value(ByteData.sublistView(File('assets/fonts/SUIT-$w.ttf').readAsBytesSync())));
        }
        await suit.load();
        final flutter = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
        final icons = File('$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
        if (icons.existsSync()) {
          await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
        }
      });
      AppTheme.fontFamilyOverride = 'SUIT';
    }
    Dictionaries.instance.useForTests(en: en, es: es, guess: guess, esLevels: levels);
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final m = AppModel.test(
      collection: CollectionSnapshot(lines: [...lines('es', _es), ...lines('en', _en)]),
      settings: AppSettings()..hasOnboarded = true,
      prefs: await SharedPreferences.getInstance(),
      baseDir: Directory.systemTemp.createTempSync(),
    );
    await t.pumpWidget(RepaintBoundary(key: const ValueKey('shot'), child: LyricsTranslatorApp(model: m)));
    await t.pumpAndSettle();
    return m;
  }

  Future<void> open(WidgetTester t, String song, int index, String word, {String? translation}) async {
    final text = (song == 'es' ? _es : _en)[index];
    final at = text.indexOf(word);
    showWordCard(t.element(find.byType(Scaffold).first),
        at: const Offset(195, 200), word: word, target: 'ko', translation: translation, songID: song, index: index,
        before: text.substring(0, at), after: text.substring(at + word.length));
    await t.pumpAndSettle();
  }

  Future<void> close(WidgetTester t) async {
    await t.tapAt(const Offset(195, 800));
    await t.pumpAndSettle();
  }

  Future<void> shot(WidgetTester t, String name) async {
    if (shots.isEmpty) return;
    final ro = t.firstRenderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
    final png = await t.runAsync(() async => (await (await ro.toImage(pixelRatio: 2)).toByteData(format: ui.ImageByteFormat.png))!);
    Directory(shots).createSync(recursive: true);
    File('$shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  }

  Finder containing(String s) => find.byWidgetPredicate((w) => w is Text && (w.data ?? '').contains(s));
  final swap = find.byKey(const ValueKey('word-card-language'));
  String? voice(WidgetTester t) => t.widget<SayButton>(find.byType(SayButton).last).language;

  testWidgets('once in a Spanish song: 열하나, a Spanish voice and level, and the switch to English and back', (t) async {
    await app(t);
    await open(t, 'es', 0, 'once');
    expect(containing('열하나'), findsOneWidget);
    expect(voice(t), 'es');
    expect(find.text('Lv.${levels['once']}'), findsOneWidget);
    await shot(t, 'es_once');
    await t.tap(swap);
    await t.pumpAndSettle();
    expect(containing('열하나'), findsNothing);
    expect(containing('한 번'), findsWidgets);
    expect(voice(t), isNull);
    await shot(t, 'es_once_english');
    await t.tap(swap);
    await t.pumpAndSettle();
    expect(containing('열하나'), findsOneWidget);
  });

  testWidgets('forms, pronouns, articles and phrases', (t) async {
    await app(t);
    await open(t, 'es', 2, 'quiero', translation: '너를 사랑해, 왜인지 몰라');
    expect(find.text('querer'), findsOneWidget);
    expect(find.text('quiero → querer · 현재 · 나'), findsOneWidget);
    await shot(t, 'es_quiero');
    await close(t);
    await open(t, 'es', 3, 'dámelo');
    expect(containing('dámelo = dar + me'), findsOneWidget);
    await shot(t, 'es_damelo');
    await close(t);
    await open(t, 'es', 1, 'calle');
    expect(find.text('명사 · la'), findsOneWidget);
    await shot(t, 'es_calle');
    await close(t);
    await open(t, 'es', 4, 'embargo');
    expect(find.text('sin embargo'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('word-card-more')));
    await t.pumpAndSettle();
    await shot(t, 'es_sin_embargo');
    await t.tap(find.byKey(const ValueKey('word-card-open-embargo')));
    await t.pumpAndSettle();
    expect(find.text('embargo'), findsOneWidget); // still the Spanish dictionary's
    expect(voice(t), 'es');
  });

  testWidgets('an English line in the Spanish song; an English song as before, without the switch', (t) async {
    await app(t);
    await open(t, 'es', 5, 'stay');
    expect(find.text('stay'), findsOneWidget);
    expect(voice(t), isNull);
    await close(t);
    for (final (i, w) in [(0, 'once'), (1, 'sin'), (2, 'pie')]) {
      final before = en.card(w)!;
      await open(t, 'en', i, w);
      expect(find.text('1. ${before.meanings.first}'), findsOneWidget, reason: w);
      expect(swap, findsNothing);
      expect(voice(t), isNull);
      await close(t);
    }
  });

  testWidgets('☆ keeps the Spanish word with its meaning', (t) async {
    final m = await app(t);
    await open(t, 'es', 2, 'quiero');
    await t.tap(find.byIcon(Icons.star_outline_rounded).last);
    await t.pumpAndSettle();
    expect(m.collection.isWordSaved('querer'), isTrue);
    final w = m.collection.words.single;
    expect(w.meaning, contains('원하다'));
    expect(w.line, _es[2]);
    expect(Dictionaries.instance.languageNow(w.text, song: _es, line: w.line), 'es');
  });

  test('the quiz reads Spanish words from the Spanish dictionary, English ones as before', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    Dictionaries.instance.useForTests(en: en, es: es, guess: guess, esLevels: levels);
    final spanish = (await quizLookup(lines('es', _es), 'ko'))!;
    final once = spanish('once', null, 'Son las ', ' y no llegas')!;
    expect(once.meanings.first, contains('열하나'));
    final want = spanish('quiero', '너를 사랑해', 'Te ', ' y no sé por qué')!;
    expect((want.headword, want.content), ('querer', true));
    expect(spanish('stay', null, 'I only want you to ', ' with me')!.headword, 'stay');
    final english = (await quizLookup(lines('en', _en), 'ko'))!;
    expect(english('sin', null, 'and it was a ', ' to leave you')!.meanings, en.card('sin')!.meanings);
    expect(Dictionaries.instance.voiceNow(_es[0], song: _es), 'es');
    expect(Dictionaries.instance.voiceNow(_es[5], song: _es), isNull);
    expect(Dictionaries.instance.voiceNow(_en[0], song: _en), isNull);
  });

  test('voices', () {
    expect(Speech.languageOf('noche', 'es'), 'es-ES');
    expect(Speech.languageOf('noche'), 'en-US');
    expect(Speech.languageOf('밤', 'es'), 'ko-KR');
  });
}
