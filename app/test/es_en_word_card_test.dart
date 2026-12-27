import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Route;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/app/dictionaries.dart';
import 'package:lyrics_translator/app/i18n.dart';
import 'package:lyrics_translator/app/quiz_words.dart';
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

/// The word card in a Spanish song read in English (QA #129, 6). The lines were written for the test.
/// SHOTS=`dir` writes pictures.
const shots = String.fromEnvironment('SHOTS');

const _es = [
  'Son las once y no llegas', 'camino sin ti por la calle', 'Te quiero y no sé por qué', 'dámelo todo esta noche', 'Sin embargo te espero',
  'I only want you to stay with me', 'y bailo solo en la cocina', 'No, no, no',
];
const _ko = ['너를 사랑해 정말로', 'Baby come back to me', '하늘을 보며 걸어가', '너만 기다려 오늘도'];
const _en = ['I was only here once before', 'and it was a sin to leave you', 'Now I bake a pie for the two of us', 'and the rain is on the window'];

void main() {
  late EnDict en;
  late EsDict es, esEnglish;
  late WordLanguage guess;
  late Map<String, int> levels;

  setUpAll(() {
    Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
    en = EnDict(read('en_ko'));
    es = EsDict.fromJson(read('es_ko'));
    esEnglish = EsDict.fromJson(read('es_ko'), english: read('es_en'));
    guess = WordLanguage.fromJson(read('es_en_words'));
    levels = read('es_levels').map((k, v) => MapEntry(k, (v as num).toInt()));
  });

  List<LyricLine> lines(String id, List<String> text) => [for (final (i, t) in text.indexed) LyricLine(songID: id, index: i, text: t)];

  Future<AppModel> app(WidgetTester t, {String ui = 'en'}) async {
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
    Dictionaries.instance.useForTests(en: en, es: es, esEnglish: esEnglish, guess: guess, esLevels: levels);
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final m = AppModel.test(
      collection: CollectionSnapshot(lines: [...lines('es', _es), ...lines('en', _en), ...lines('ko', _ko)]),
      settings: AppSettings()
        ..hasOnboarded = true
        ..uiLanguage = ui,
      prefs: await SharedPreferences.getInstance(),
      baseDir: Directory.systemTemp.createTempSync(),
    );
    await t.pumpWidget(RepaintBoundary(key: const ValueKey('shot'), child: LyricsTranslatorApp(model: m)));
    await t.pumpAndSettle();
    return m;
  }

  Future<void> open(WidgetTester t, String song, int index, String word, {String? translation, String target = 'en'}) async {
    final text = (song == 'es' ? _es : _en)[index];
    final at = text.indexOf(word);
    showWordCard(t.element(find.byType(Scaffold).first),
        at: const Offset(195, 200), word: word, target: target, translation: translation, songID: song, index: index,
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

  final hangul = RegExp('[가-힣]');

  /// All the words on the card.
  String cardText(WidgetTester t) => [
        for (final e in find.descendant(of: find.byType(SingleChildScrollView).last, matching: find.byType(RichText)).evaluate()) (e.widget as RichText).text.toPlainText(),
      ].join(' / ');

  testWidgets('forms, pronouns, articles and phrases, all in English', (t) async {
    addTearDown(() => I18n.lang = 'ko');
    await app(t);
    await open(t, 'es', 2, 'quiero', translation: "I love you and I don't know why");
    expect(find.text('querer'), findsOneWidget);
    expect(find.text('verb'), findsOneWidget);
    expect(find.text('quiero → querer · present · I'), findsOneWidget);
    expect(find.text('1. to want'), findsOneWidget);
    expect(t.widget<Text>(find.text('2. to love')).style!.decoration, TextDecoration.underline);
    expect(voice(t), 'es');
    expect(find.text('Lv.${levels['querer']}'), findsOneWidget);
    expect(swap, findsNothing);
    expect(cardText(t), isNot(matches(hangul)));
    await shot(t, 'es_en_quiero');
    await close(t);
    await open(t, 'es', 3, 'dámelo');
    expect(find.text('dámelo = dar + me(me) + lo(it, him)'), findsOneWidget);
    expect(cardText(t), isNot(matches(hangul)));
    await shot(t, 'es_en_damelo');
    await close(t);
    await open(t, 'es', 1, 'calle');
    expect(find.text('noun · la'), findsOneWidget);
    await close(t);
    await open(t, 'es', 0, 'once');
    expect(find.text('1. eleven'), findsOneWidget);
    expect(swap, findsNothing);
    await close(t);
    await open(t, 'es', 4, 'embargo', translation: "Still, I'm waiting for you");
    expect(find.text('sin embargo'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('word-card-more')));
    await t.pumpAndSettle();
    expect(cardText(t), isNot(matches(hangul)));
    await shot(t, 'es_en_sin_embargo');
    await t.tap(find.byKey(const ValueKey('word-card-open-embargo')));
    await t.pumpAndSettle();
    expect(cardText(t), isNot(matches(hangul)));
    expect(voice(t), 'es');
  });

  testWidgets('☆ keeps the Spanish word with its English meaning', (t) async {
    addTearDown(() => I18n.lang = 'ko');
    final m = await app(t);
    await open(t, 'es', 2, 'quiero');
    await t.tap(find.byIcon(Icons.star_outline_rounded).last);
    await t.pumpAndSettle();
    final w = m.collection.words.single;
    expect((w.text, w.meaning, w.lang), ('querer', 'to want, to love', 'es'));
    // a one-word expression of the explanation saves the same
    final d = await dictionaryEntry('quiero', 'en', null, line: _es[2], song: _es);
    expect(d, (headword: 'querer', meaning: 'to want, to love', lang: 'es'));
  });

  testWidgets("read in English: Spanish and Korean words tap, the reader's own English ones do not", (t) async {
    addTearDown(() => I18n.lang = 'ko');
    await app(t);
    Future<List<String>> tappable(String song, int index, {String target = 'en'}) async {
      final text = {'en': _en, 'es': _es, 'ko': _ko}[song]![index];
      final key = GlobalKey();
      final overlay = Navigator.of(t.element(find.byType(Scaffold).first), rootNavigator: true).overlay!;
      final entry = OverlayEntry(
          builder: (_) => Material(key: key, child: TappableLine(text: text, style: const TextStyle(fontSize: 18), target: target, translation: null, songID: song, index: index)));
      overlay.insert(entry);
      await t.pumpAndSettle();
      final out = <String>[];
      for (final r in t.widgetList<RichText>(find.descendant(of: find.byKey(key), matching: find.byType(RichText)))) {
        r.text.visitChildren((s) {
          if (s is TextSpan && s.recognizer is TapGestureRecognizer) out.add(s.text!);
          return true;
        });
      }
      entry.remove();
      await t.pumpAndSettle();
      return out;
    }

    expect(await tappable('es', 2), _es[2].split(' '));
    expect(await tappable('es', 5), isEmpty); // the English line of the Spanish song
    expect(await tappable('en', 0), isEmpty);
    expect(await tappable('ko', 0), _ko[0].split(' '));
    expect(await tappable('ko', 1), isEmpty);
    // read in Korean both open a card, as before
    expect(await tappable('ko', 1, target: 'ko'), _ko[1].split(' '));
    expect(await tappable('es', 5, target: 'ko'), _es[5].split(' '));
  });

  test('no Korean meaning for an English word read in English', () async {
    Dictionaries.instance.useForTests(en: en, es: es, esEnglish: esEnglish, guess: guess, esLevels: levels);
    for (final l in [null, 'en', 'es']) {
      expect((await Dictionaries.instance.cardMaker('window', 'en', language: l))(null), isNull, reason: '$l');
    }
    expect((await Dictionaries.instance.cardMaker('window', 'ko'))(null)!.meanings.first, matches(hangul));
    expect(await dictionaryEntry('window', 'en', null, line: _en[3], song: _en), isNull);
    // the quiz of an English song read in English has no meanings to ask
    expect(await quizLookup(lines('en', _en), 'en'), isNull);
  });

  testWidgets('read in Korean: the Korean card, as before', (t) async {
    addTearDown(() => I18n.lang = 'ko');
    await app(t, ui: 'ko');
    await open(t, 'es', 2, 'quiero', target: 'ko');
    expect(find.text('quiero → querer · 현재 · 나'), findsOneWidget);
    expect(containing('원하다'), findsOneWidget);
    await close(t);
    await open(t, 'es', 0, 'once', target: 'ko');
    expect(swap, findsOneWidget);
  });
}
