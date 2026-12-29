import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Route;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/app/dictionaries.dart';
import 'package:lyrics_translator/app/theme.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/grammar.dart';
import 'package:lyrics_translator/core/ko_grammar.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/main.dart';
import 'package:lyrics_translator/ui/grammar_section.dart';
import 'package:lyrics_translator/ui/word_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The grammar cards of Korean lines for readers of English (QA #129). The lines were written for the test.
/// SHOTS=`dir` writes pictures, FONT=`file` with a font that has hangul.
const shots = String.fromEnvironment('SHOTS'), font = String.fromEnvironment('FONT');

void main() {
  late KoDict ko;
  late KoGrammar grammar;
  setUpAll(() {
    Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
    ko = KoDict.fromJson(read('ko_en'));
    grammar = KoGrammar.fromJson(read('ko_grammar'), ko);
  });

  List<String> ids(String line, [String? translation]) => [for (final h in grammar.find(line, translation: translation)) h.card.id];

  test('reads every check line as the build script does', () {
    final lines = jsonDecode(File('test/fixtures_ko_grammar.json').readAsStringSync()) as List;
    expect(lines.length, greaterThan(250));
    for (final [line as String, translation as String, tokens as String, cards as List] in lines.cast<List>()) {
      expect(grammar.tokens(line, translation: translation).map((t) => t.$1).join(' '), tokens, reason: line);
      expect([for (final h in grammar.all(line, translation: translation)) h.card.id], cards, reason: line);
    }
  });

  test('levels are on the scale of the words, 1 to 18', () {
    final all = grammar.find('너도 알잖아');
    expect(all.single.card.level, inInclusiveRange(1, 18));
  });

  test('the bigger pattern hides the smaller ones, and very common ones are no card', () {
    expect(ids('꿈이었으면 좋겠어', 'I wish it was a dream'), ['wish']);
    expect(ids('나는 너를', 'I, you'), isEmpty);
    expect(ids('la la la'), isEmpty);
    expect(ids(''), isEmpty);
  });

  test('a hit says which words it is about', () {
    const line = 'Oh (너도 알잖아), 가고 싶어!';
    final by = {for (final h in grammar.find(line)) h.card.id: h.words(line)};
    expect(by['you_know'], '알잖아');
    expect(by['want'], '가고 싶어');
  });

  test('the easiest unknown cards come first, two of them; known ones last', () {
    GrammarHit hit(String id, int level) => GrammarHit(GrammarCard(id: id, title: id, level: level, meaning: '', note: '', example: '', translation: ''));
    final hits = [hit('c', 9), hit('a', 1), hit('b', 3)];
    var o = orderGrammar(hits, 'ko', const {});
    expect(([for (final h in o.hits) h.card.id].join(), o.first), ('abc', 2));
    o = orderGrammar(hits, 'ko', {'ko:a', 'ko:b'});
    expect(([for (final h in o.hits) h.card.id].join(), o.first), ('cab', 1));
  });

  test('the word card has a piece for each ending and particle', () {
    String pieces(String w) => grammar.withPieces(ko.card(w))!.pieces.map((p) => '${p.card.title}: ${p.meaning}').join(', ');
    expect(pieces('오랜만이네'), '이다: to be, -네: oh, ~!');
    expect(pieces('기다렸지만'), '-았 / 었: past, -지만: but');
    expect(pieces('나는'), '은 / 는: as for');
    expect(pieces('예쁜'), '-ㄴ / 은 (adjective): that is ~');
    expect(pieces('사랑'), '');
  });

  test('known cards are kept with the settings', () {
    final s = AppSettings()..knownGrammar = {'ko:want'};
    expect(AppSettings.fromJson(jsonDecode(jsonEncode(s.toJson())) as Map).knownGrammar, {'ko:want'});
    expect(AppSettings.fromJson({}).knownGrammar, isEmpty);
  });

  Future<AppModel> app(WidgetTester t, String line, String translation, {String target = 'en'}) async {
    if (shots.isNotEmpty) {
      await t.runAsync(() async {
        await (FontLoader('KG')..addFont(Future.value(ByteData.sublistView(File(font).readAsBytesSync())))).load();
        final flutter = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
        final icons = File('$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
        if (icons.existsSync()) await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
      });
      AppTheme.fontFamilyOverride = 'KG';
    }
    Dictionaries.instance.useForTests(ko: ko, koGrammar: grammar);
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final m = AppModel.test(
      collection: CollectionSnapshot(lines: [LyricLine(songID: 'ko', index: 0, text: line)]),
      settings: AppSettings()
        ..hasOnboarded = true
        ..uiLanguage = target
        ..targetLanguage = target,
      prefs: await SharedPreferences.getInstance(),
      baseDir: Directory.systemTemp.createTempSync(),
    );
    await t.pumpWidget(RepaintBoundary(key: const ValueKey('shot'), child: LyricsTranslatorApp(model: m)));
    await t.pumpAndSettle();
    Navigator.of(t.element(find.byType(Scaffold).first), rootNavigator: true).push(MaterialPageRoute<void>(
        builder: (_) => Scaffold(
            body: SafeArea(child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: GrammarSection(line: line, translation: translation, target: target))))));
    await t.pumpAndSettle();
    return m;
  }

  Future<void> shot(WidgetTester t, String name) async {
    if (shots.isEmpty) return;
    final ro = t.firstRenderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
    final png = await t.runAsync(() async => (await (await ro.toImage(pixelRatio: 2)).toByteData(format: ui.ImageByteFormat.png))!);
    Directory(shots).createSync(recursive: true);
    File('$shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  }

  testWidgets('each piece of a tapped word opens and is saved by its own star', (t) async {
    const line = '참 오랜만이네 잠시 잊고 지낸 나의 바다';
    final m = await app(t, line, "It's been a long time");
    showWordCard(t.element(find.byType(GrammarSection)), at: const Offset(120, 60), word: '오랜만이네', target: 'en', translation: "It's been a long time", songID: 'ko', index: 0);
    await t.pumpAndSettle();
    expect(find.text('오랜만이네 = 오랜만 + 이다 + 네'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('grammar-piece-copula')));
    await t.pumpAndSettle();
    expect(find.text('벌써 봄이네'), findsOneWidget);
    Finder star(String id) => find.descendant(of: find.byType(GrammarPieces), matching: find.byKey(ValueKey('grammar-star-$id')));
    await t.tap(star('oh'));
    await t.pumpAndSettle();
    await shot(t, 'word_card');
    final w = m.collection.words.single;
    expect((w.text, w.meaning, w.kind, w.line), ('-네', 'oh, ~!', WordKind.grammar, line));
    // the ending is not the word 네
    expect(m.collection.isWordSaved('네', lang: 'ko'), isFalse);
    await t.tap(star('oh'));
    await t.pumpAndSettle();
    expect(m.collection.words, isEmpty);
  });

  testWidgets('two cards, an example under more, the rest behind a count, and one marked as known', (t) async {
    const line = '울지 말고 네가 보고 싶을 때마다 불러 줘';
    final m = await app(t, line, "Don't cry, call me every time you miss me");
    final n = grammar.find(line, translation: "Don't cry, call me every time you miss me").length;
    expect(n, greaterThan(2));
    expect(find.textContaining(RegExp(r'^Lv\.\d+$')), findsNWidgets(2));
    await shot(t, 'grammar_first');
    await t.tap(find.text('More').first);
    await t.pumpAndSettle();
    expect(find.text('Less'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('grammar-more')));
    await t.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^Lv\.\d+$')), findsNWidgets(n));
    await shot(t, 'grammar_all');
    await t.tap(find.text('Got it').first);
    await t.pumpAndSettle();
    expect(m.settings.knownGrammar.single, startsWith('ko:'));
    expect(find.text('Show again'), findsOneWidget);
    await t.tap(find.text('Show again'));
    await t.pumpAndSettle();
    expect(m.settings.knownGrammar, isEmpty);
  });

  testWidgets('no section for a line without grammar, or for readers of another language', (t) async {
    await app(t, 'la la la', '');
    expect(find.text('Grammar'), findsNothing);
    await app(t, '너도 알잖아', '君も知ってるでしょ', target: 'ja');
    expect(find.textContaining('you know'), findsNothing);
  });
}
