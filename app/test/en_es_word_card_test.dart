import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Route;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/app/dictionaries.dart';
import 'package:lyrics_translator/app/theme.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/en_spanish.dart';
import 'package:lyrics_translator/core/es_dictionary.dart';
import 'package:lyrics_translator/core/ko_spanish.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/word_language.dart';
import 'package:lyrics_translator/main.dart';
import 'package:lyrics_translator/ui/say_button.dart';
import 'package:lyrics_translator/ui/word_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The word card of an English word in a song translated into Spanish (QA #129, 5), with the app in
/// Spanish. The lines were written for the test. SHOTS=`dir` writes pictures.
const shots = String.fromEnvironment('SHOTS');

const _en = ['I will never give you up tonight', 'She held my hand in the rain', 'We were lovin\' every minute', 'Dancing slowly with the lights down'];
const _es = ['Camino solo por la calle mojada', 'I need you, mi amor', 'La luna mira desde el balcón', 'Baby, no me dejes esta noche'];
const _ko = ['너를 기다리는 밤', 'Baby come back to me', '비가 내리는 거리'];

void main() {
  late EnDict en, enSpanish;
  late EsDict es;
  late KoDict koSpanish;
  late WordLanguage guess;
  late Map<String, int> levels, koLevels;

  setUpAll(() {
    Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
    en = EnDict(read('en_ko'));
    enSpanish = enDictInSpanish(read('en_ko'), read('en_es'));
    es = EsDict.fromJson(read('es_ko'));
    koSpanish = koDictInSpanish(read('ko_en'), read('ko_es'));
    koLevels = read('ko_levels').map((k, v) => MapEntry(k, (v as num).toInt()));
    guess = WordLanguage.fromJson(read('es_en_words'));
    levels = read('en_levels').map((k, v) => MapEntry(k, (v as num).toInt()));
  });

  List<LyricLine> lines(String id, List<String> text) => [for (final (i, t) in text.indexed) LyricLine(songID: id, index: i, text: t)];

  Future<AppModel> app(WidgetTester t, {String target = 'es'}) async {
    if (shots.isNotEmpty) {
      await t.runAsync(() async {
        final suit = FontLoader('SUIT');
        for (final w in ['Regular', 'Bold']) {
          suit.addFont(Future.value(ByteData.sublistView(File('assets/fonts/SUIT-$w.ttf').readAsBytesSync())));
        }
        await suit.load();
        final flutter = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
        for (final (name, f) in [('MaterialIcons', 'MaterialIcons-Regular.otf'), ('Roboto', 'Roboto-Regular.ttf')]) {
          final file = File('$flutter/bin/cache/artifacts/material_fonts/$f');
          if (file.existsSync()) await (FontLoader(name)..addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())))).load();
        }
      });
      AppTheme.fontFamilyOverride = 'Roboto';
    }
    Dictionaries.instance.useForTests(koSpanish: koSpanish, koLevels: koLevels, en: en, enSpanish: enSpanish, es: es, guess: guess, enLevels: levels);
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final m = AppModel.test(
      collection: CollectionSnapshot(lines: [...lines('en', _en), ...lines('es', _es), ...lines('ko', _ko)]),
      settings: AppSettings()
        ..hasOnboarded = true
        ..uiLanguage = target
        ..targetLanguage = target,
      prefs: await SharedPreferences.getInstance(),
      baseDir: Directory.systemTemp.createTempSync(),
    );
    await t.pumpWidget(RepaintBoundary(key: const ValueKey('shot'), child: LyricsTranslatorApp(model: m)));
    await t.pumpAndSettle();
    return m;
  }

  Future<void> open(WidgetTester t, String song, int index, String word, {String? translation, String target = 'es'}) async {
    final text = {'en': _en, 'es': _es, 'ko': _ko}[song]![index];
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

  /// Nothing on the open card is in Korean.
  void noKorean(WidgetTester t) {
    for (final w in t.widgetList<RichText>(find.descendant(of: find.byType(Dialog).evaluate().isEmpty ? find.byType(Overlay).last : find.byType(Dialog), matching: find.byType(RichText)))) {
      expect(RegExp('[가-힣]').hasMatch(w.text.toPlainText()), isFalse, reason: w.text.toPlainText());
    }
  }

  final more = find.byKey(const ValueKey('word-card-more'));

  testWidgets('a form: its base word, its name in Spanish, the marked meaning, the level, the voice, the word book', (t) async {
    final m = await app(t);
    await open(t, 'en', 1, 'held', translation: 'Me sostuvo la mano bajo la lluvia');
    expect(find.text('hold'), findsOneWidget);
    expect(find.text('verbo'), findsOneWidget);
    expect(find.text('held → hold · pasado · participio'), findsOneWidget);
    final marked = t.widgetList<Text>(find.byType(Text)).where((w) => w.style?.decoration == TextDecoration.underline && w.style?.fontWeight == FontWeight.w700);
    expect(marked.single.data, contains('sostener'));
    expect(find.text('Lv.${levels['hold']}'), findsWidgets);
    expect(t.widget<SayButton>(find.byType(SayButton).last).language, isNull); // the English voice
    noKorean(t);
    await shot(t, 'en_es_held');
    await t.tap(find.byIcon(Icons.star_outline_rounded).last);
    await t.pumpAndSettle();
    final saved = m.collection.words.single;
    expect((saved.text, saved.lang), ('hold', 'en'));
    expect(saved.meaning, enSpanish.card('held')!.meanings.take(2).join(', '));
  });

  testWidgets('a phrase lights its words; the word itself under more, opening its own Spanish card', (t) async {
    await app(t);
    await open(t, 'en', 0, 'give', translation: 'Esta noche no me rendiré');
    expect(find.text('give up'), findsOneWidget);
    expect(find.text('expresión'), findsOneWidget);
    expect(find.textContaining('rendirse'), findsWidgets);
    await t.tap(more);
    await t.pumpAndSettle();
    noKorean(t);
    await shot(t, 'en_es_give_up');
    await t.tap(find.byKey(const ValueKey('word-card-open-give')));
    await t.pumpAndSettle();
    expect(find.text('give'), findsOneWidget);
    expect(find.textContaining('dar'), findsWidgets);
    noKorean(t);
    await shot(t, 'en_es_give');
  });

  testWidgets('the line: English and Korean words tap, Spanish ones do not', (t) async {
    await app(t);
    Future<List<String>> tappable(String song, int index) async {
      final text = {'en': _en, 'es': _es, 'ko': _ko}[song]![index];
      final key = GlobalKey();
      final overlay = Navigator.of(t.element(find.byType(Scaffold).first), rootNavigator: true).overlay!;
      final entry = OverlayEntry(
          builder: (_) => Material(key: key, child: TappableLine(text: text, style: const TextStyle(fontSize: 18), target: 'es', translation: null, songID: song, index: index)));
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

    expect(await tappable('en', 0), ['I', 'will', 'never', 'give', 'you', 'up', 'tonight']);
    expect(await tappable('es', 0), isEmpty);
    expect(await tappable('es', 1), containsAll(['need', 'you,']));
    expect(await tappable('es', 1), isNot(contains('amor')));
    expect(await tappable('ko', 0), ['너를', '기다리는', '밤']);
    expect(await tappable('ko', 1), ['Baby', 'come', 'back', 'to', 'me']);
  });

  testWidgets('an English word in a Spanish song has no switch to a Korean card', (t) async {
    await app(t);
    await open(t, 'es', 1, 'need');
    expect(find.textContaining('necesitar'), findsOneWidget);
    expect(find.byKey(const ValueKey('word-card-language')), findsNothing);
    noKorean(t);
  });

  testWidgets('a Korean word: its Spanish meanings, how it is built, its level and the word book', (t) async {
    final m = await app(t);
    await open(t, 'ko', 0, '기다리는', translation: 'La noche en que te espero');
    expect(find.text('기다리다'), findsOneWidget);
    expect(find.text('verbo'), findsOneWidget);
    expect(find.textContaining('esperar'), findsWidgets);
    expect(find.text('Lv.${koLevels['기다리다']}'), findsOneWidget);
    await shot(t, 'ko_es_wait');
    await t.tap(find.byIcon(Icons.star_outline_rounded).last);
    await t.pumpAndSettle();
    expect((m.collection.words.single.text, m.collection.words.single.lang), ('기다리다', 'ko'));
    expect(m.collection.words.single.meaning, contains('esperar'));
  });

  testWidgets('read in Korean the card is as before', (t) async {
    await app(t, target: 'ko');
    await open(t, 'en', 1, 'held', translation: '그녀가 내 손을 잡았어', target: 'ko');
    expect(find.text('held → hold · 과거·과거분사'), findsOneWidget);
    expect(find.text('동사'), findsOneWidget);
    await close(t);
  });
}
