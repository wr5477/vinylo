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
import 'package:lyrics_translator/core/en_japanese.dart';
import 'package:lyrics_translator/core/japanese.dart';
import 'package:lyrics_translator/core/japanese_meaning.dart';
import 'package:lyrics_translator/core/ko_grammar.dart';
import 'package:lyrics_translator/core/ko_japanese.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/word_language.dart';
import 'package:lyrics_translator/main.dart';
import 'package:lyrics_translator/ui/say_button.dart';
import 'package:lyrics_translator/ui/word_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The word card of a Korean word in a song translated into Japanese (QA #129), with the app in Japanese.
/// The lines were written for the test. SHOTS=`dir` writes pictures, FONT=`file` with a font that has kanji.
const shots = String.fromEnvironment('SHOTS'), font = String.fromEnvironment('FONT');

const _ko = ['너를 기다렸지만 오지 않는 밤', 'Baby come back to me', '너에게 기대를 걸어 봐도', '길을 걸어 너에게 갈게'];

void main() {
  late KoDict ja, en;
  late KoGrammar grammar;
  late EnDict english;
  late Map<String, int> levels;
  late WordLanguage guess;
  setUpAll(() {
    Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
    JapaneseMeaning.morph = JaMorph.fromJson(read('ja_morph'));
    ja = koDictInJapanese(read('ko_en'), read('ko_ja'));
    en = KoDict.fromJson(read('ko_en'));
    grammar = KoGrammar.fromJson(read('ko_grammar'), en);
    english = enDictInJapanese(read('en_ko'), read('en_ja'));
    levels = read('ko_levels').map((k, v) => MapEntry(k, (v as num).toInt()));
    guess = WordLanguage.fromJson(read('es_en_words'));
  });

  Future<AppModel> app(WidgetTester t, {String target = 'ja'}) async {
    if (shots.isNotEmpty) {
      await t.runAsync(() async {
        await (FontLoader('KJ')..addFont(Future.value(ByteData.sublistView(File(font).readAsBytesSync())))).load();
        final flutter = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
        final icons = File('$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
        if (icons.existsSync()) await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
      });
      AppTheme.fontFamilyOverride = 'KJ';
    }
    Dictionaries.instance.useForTests(ko: en, koGrammar: grammar, koJapanese: ja, enJapanese: english, koLevels: levels, guess: guess);
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final m = AppModel.test(
      collection: CollectionSnapshot(lines: [for (final (i, l) in _ko.indexed) LyricLine(songID: 'ko', index: i, text: l)]),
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

  Future<void> open(WidgetTester t, int index, String word, {String? translation, String target = 'ja'}) async {
    final text = _ko[index], at = text.indexOf(word);
    showWordCard(t.element(find.byType(Scaffold).first),
        at: const Offset(195, 200), word: word, target: target, translation: translation, songID: 'ko', index: index,
        before: text.substring(0, at), after: text.substring(at + word.length));
    await t.pumpAndSettle();
  }

  Future<void> shot(WidgetTester t, String name) async {
    if (shots.isEmpty) return;
    final ro = t.firstRenderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
    final png = await t.runAsync(() async => (await (await ro.toImage(pixelRatio: 2)).toByteData(format: ui.ImageByteFormat.png))!);
    Directory(shots).createSync(recursive: true);
    File('$shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  }

  final more = find.byKey(const ValueKey('word-card-more'));

  testWidgets('a form: its base word, part of speech and ending in Japanese, the marked meaning, the level, the word book', (t) async {
    final m = await app(t);
    await open(t, 0, '기다렸지만', translation: '君を待っていたけど来ない夜');
    expect(find.text('기다리다'), findsOneWidget);
    expect(find.text('動詞'), findsOneWidget);
    expect(find.text('기다렸지만 = 기다리다 + 었（過去） + 지만（〜けど）'), findsOneWidget);
    final marked = t.widgetList<Text>(find.byType(Text)).where((w) => w.style?.decoration == TextDecoration.underline && w.style?.fontWeight == FontWeight.w700);
    expect(marked.single.data, contains('待つ'));
    expect(find.text('Lv.${levels['기다리다']}'), findsOneWidget);
    expect(find.byType(SayButton), findsWidgets);
    await shot(t, 'ko_ja_wait');
    await t.tap(find.byIcon(Icons.star_outline_rounded).last);
    await t.pumpAndSettle();
    final saved = m.collection.words.single;
    expect((saved.text, saved.lang), ('기다리다', 'ko'));
    expect(saved.meaning, ja.card('기다리다')!.meanings.take(2).join('、'));
  });

  testWidgets('an idiom, and the word itself under more', (t) async {
    await app(t);
    await open(t, 2, '걸어', translation: '君に期待をかけてみても');
    expect(find.text('기대를 걸다'), findsOneWidget);
    expect(find.text('熟語'), findsOneWidget);
    await t.tap(more);
    await t.pumpAndSettle();
    await shot(t, 'ko_ja_idiom');
    await t.tap(find.byKey(const ValueKey('word-card-open-걸다')));
    await t.pumpAndSettle();
    expect(find.text('動詞'), findsOneWidget);
    await shot(t, 'ko_ja_idiom_word');
  });

  testWidgets('the words of the same form under more', (t) async {
    await app(t);
    await open(t, 3, '걸어', translation: '道を歩いて君のところへ行くよ');
    expect(find.text('걷다'), findsOneWidget);
    await t.tap(more);
    await t.pumpAndSettle();
    expect(find.text('紛らわしい単語'), findsOneWidget);
    await shot(t, 'ko_ja_more');
  });

  testWidgets('the line: Korean words tap, and English ones', (t) async {
    await app(t);
    Future<List<String>> tappable(int index) async {
      final key = GlobalKey();
      final overlay = Navigator.of(t.element(find.byType(Scaffold).first), rootNavigator: true).overlay!;
      final entry = OverlayEntry(
          builder: (_) => Material(key: key, child: TappableLine(text: _ko[index], style: const TextStyle(fontSize: 18), target: 'ja', translation: null, songID: 'ko', index: index)));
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

    expect(await tappable(0), ['너를', '기다렸지만', '오지', '않는', '밤']);
    expect(await tappable(1), ['Baby', 'come', 'back', 'to', 'me']);
  });

  testWidgets('read in English the endings have English notes', (t) async {
    await app(t, target: 'en');
    await open(t, 0, '기다렸지만', translation: 'I waited for you', target: 'en');
    expect(find.text('기다렸지만 = 기다리다 + 었 (past) + 지만 (but)'), findsOneWidget);
    expect(find.text(en.card('기다리다')!.meanings.first, findRichText: true), findsNothing);
    expect(find.textContaining('wait'), findsWidgets);
  });
}
