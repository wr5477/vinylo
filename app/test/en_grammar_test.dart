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
import 'package:lyrics_translator/core/en_grammar.dart';
import 'package:lyrics_translator/core/grammar.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/word_language.dart';
import 'package:lyrics_translator/main.dart';
import 'package:lyrics_translator/ui/grammar_section.dart';
import 'package:lyrics_translator/ui/phrase_box.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The grammar cards of English lines for readers of Korean (QA #129). The lines were written for the test.
/// SHOTS=`dir` writes pictures, FONT=`file` with a font that has hangul.
const shots = String.fromEnvironment('SHOTS'), font = String.fromEnvironment('FONT');

void main() {
  late EnDict en;
  late EnGrammar grammar;
  setUpAll(() {
    Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
    en = EnDict(read('en_ko'));
    final guess = WordLanguage.fromJson(read('es_en_words'));
    grammar = EnGrammar.fromJson(read('en_grammar_ko'), en, spanish: (l) => guess.line(l, song: guess.song(const []), around: const []) == 'es');
  });

  Map<String, String?> words(String line, [String? before]) => {for (final h in grammar.find(line, before: before)) h.card.id: h.words(line)};

  test('finds in every check line what the build script finds, and each card in its own example', () {
    final lines = (jsonDecode(File('test/fixtures_en_grammar.json').readAsStringSync()) as List).cast<List>();
    expect(lines.length, greaterThan(450));
    for (final [before as String, line as String, cards as Map] in lines) {
      expect(words(line, before).keys.toSet(), cards.keys.toSet(), reason: line);
    }
    for (final c in grammar.cards.values) {
      expect(words(c.example).keys, contains(c.id), reason: c.example);
    }
  });

  test('says how a clause is used, and which words it is', () {
    expect(words('I heard that you liked me'), {'that_noun': 'that you liked me'});
    expect(words("That's what I'm expecting")['what_be'], "what I'm expecting");
    expect(words("You're the one that got away")['rel_subj'], 'that got away');
    expect(words('That girl is mine').keys, isNot(anyElement(anyOf('that_noun', 'rel_subj'))));
    expect(words('That you were mine', 'I never knew')['that_noun'], 'That you were mine');
    expect(words('Never have I felt so alive')['inv_neg'], 'Never have I');
  });

  test('places are right with capitals, curly quotes and marks', () {
    expect(words('Oh (I CAN’T stop thinking about you), yeah')['cant_stop'], 'CAN’T stop thinking');
    expect(words('İ said I’m gonna go')['gonna'], 'gonna go');
  });

  test('cards that look nothing alike are cards of their own, sent to from each other', () {
    expect(words("I feel it like I'm dreaming").keys, contains('like_cl'));
    expect(words('You act as if you never knew me').keys, allOf(contains('as_if'), isNot(contains('like_cl'))));
    expect(words('I gotta go').keys, allOf(contains('gotta'), isNot(contains('have_to'))));
    expect(words('I could never have known').keys, contains('could_have'));
    expect(words('In spite of it all').keys, isNot(contains('despite')));
    for (final c in grammar.cards.values) {
      for (final id in c.related) {
        expect(grammar.cards[id]?.related, contains(c.id), reason: '${c.id} $id');
      }
    }
    expect(grammar.cards['as_if']!.related, ['like_cl']);
    expect(grammar.cards['ing_drop']!.title, "-in'");
  });

  test('the note is told with the words of the line, where that is safe', () {
    String note(String line, String id) => grammar.find(line).firstWhere((h) => h.card.id == id).card.note;
    expect(note("Looking for blessings that God'll hand me", 'rel_obj'), startsWith('"God\'ll hand me"가 앞의 "blessings"를 꾸며요.'));
    expect(note("Drunk textin', I should not go", 'ing_drop'), startsWith('"textin\'"은 "texting"을 줄여'));
    expect(note('The song that you sang and I heard it', 'rel_obj'), startsWith('"you sang"'));
    // the second verb may not be part of the clause: the card's own note
    expect(note('The song that you sang to me is playing', 'rel_obj'), grammar.cards['rel_obj']!.note);
    expect(note('All the roads that lead you there were winding', 'rel_subj'), grammar.cards['rel_subj']!.note);
    for (final c in grammar.cards.values) {
      for (final h in grammar.find(c.example)) {
        expect(h.card.note, isNot(matches(r'[{}\[\]]')), reason: c.example);
      }
    }
  });

  test('the words of the line are shown with some around them', () {
    String? seen(String line, String id) {
      final x = grammar.find(line).firstWhere((h) => h.card.id == id).excerpt(line);
      return x == null ? null : '${x.before}[${x.words}]${x.after}';
    }

    expect(seen('No text backs or call misses, I feel like we all victims', 'feel_like'), 'I [feel like] we all victims');
    expect(seen('Now I should go home and never come back here again', 'should'), 'Now I [should] go home and never come back here …');
  });

  test('an idiom about somebody needs somebody', () {
    List<String> idioms(String l) => [for (final (k, _) in en.phrases(l.split(' '))) k];
    expect(idioms('Had to do wrong order to do you'), isNot(contains('do wrong')));
    expect(idioms("You're doing it wrong"), isNot(contains('do wrong')));
    expect(idioms('You done me wrong'), contains('do wrong'));
    expect(en.card('feel', before: 'I ', after: ' like dancing')!.headword, 'feel like');
  });

  test('the level of an expression is the one our files have', () async {
    Dictionaries.instance.useForTests(en: en, enGrammar: grammar, enLevels: {'fall in love': 8, 'demon': 12});
    Future<int?> level(String s) => Dictionaries.instance.expressionLevel(s, 'ko', language: 'en');
    expect(await level('fall in love'), 8);
    expect(await level('fell in love'), 8);
    expect(await level('Demon'), 12);
    expect(await level('as if'), grammar.cards['as_if']!.level);
    expect(await level('left no crumbs'), isNull);
    expect(await level('fell in love with a demon'), isNull);
  });

  test('levels go from 1 to 30, and the rare inversions are at the hard end', () {
    final levels = {for (final c in grammar.cards.values) c.id: c.level};
    expect(levels.values.toSet().containsAll([1, 30]), isTrue);
    expect(levels['can'], lessThan(5));
    expect(levels['were_not_for'], greaterThan(25));
  });

  test('nothing for an empty line or another language', () {
    for (final l in ['', '...', 'la la la', '너도 알잖아', 'Ich will dich nicht verlieren', 'Je ne veux pas que tu partes', 'No me digas que me quieres', 'Solo tu amor me hace vivir']) {
      expect(words(l), isEmpty, reason: l);
    }
  });

  Future<AppModel> app(WidgetTester t, String line, String translation, {String target = 'ko'}) async {
    if (shots.isNotEmpty) {
      await t.runAsync(() async {
        await (FontLoader('KG')..addFont(Future.value(ByteData.sublistView(File(font).readAsBytesSync())))).load();
        final flutter = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
        final icons = File('$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
        if (icons.existsSync()) await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
      });
      AppTheme.fontFamilyOverride = 'KG';
    }
    Dictionaries.instance.useForTests(en: en, enGrammar: grammar);
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final m = AppModel.test(
      collection: CollectionSnapshot(lines: [LyricLine(songID: 'en', index: 0, text: line)]),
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

  test('a word that is a grammar of its own has its card; one with more meanings has the line\'s below its own', () {
    (String?, List<String>) of(String marked) {
      final i = marked.indexOf('['), j = marked.indexOf(']');
      final w = marked.substring(i + 1, j), b = marked.substring(0, i).trimRight(), a = marked.substring(j + 1).trimLeft();
      final c = grammar.of(en.card(w, before: b, after: a), w, before: b, after: a);
      return (c?.grammar?.id, [for (final p in c?.pieces ?? const <GrammarPiece>[]) p.card.id]);
    }

    void check(String line, String? own, List<String> below) {
      final (o, b) = of(line);
      expect(o, own, reason: line);
      expect(b, below, reason: line);
    }

    check('you [should] go', 'should', []);
    check('I [should] have told you', 'should', ['should_have']);
    check('I feel [like] we all victims', 'feel_like', []);
    check('[If] you go away', null, ['if_real']);
    check('If you go, [if] you stay', null, ['if_real']);
    check('I [like] you', null, []);
    check('the girl [that] you love', null, ['rel_obj']);
    // may and can only where they are the verbs
    check('I [may] be wrong', 'may', []);
    check('see you in [May]', null, []);
    check('a [can] of beer', null, []);
    check("[Let's] go", 'lets', []);
    expect(grammar.levelOf('Should'), 7);
    expect(grammar.levelOf('may'), isNull);
    expect(grammar.levelOf('love'), isNull);
  });

  testWidgets('two cards, the rest behind a count, and one saved by its star', (t) async {
    const line = "I know that I'm not what you want, but I can't stop loving you";
    final m = await app(t, line, '네가 원하는 사람이 아니란 걸 알지만, 널 사랑하는 걸 멈출 수 없어');
    final n = grammar.find(line).length;
    expect(n, greaterThan(2));
    expect(find.textContaining(RegExp(r'^Lv\.\d+$')), findsNWidgets(2));
    await shot(t, 'en_grammar_first');
    await t.tap(find.byKey(const ValueKey('grammar-more')));
    await t.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^Lv\.\d+$')), findsNWidgets(n));
    await t.tap(find.text('더보기').first);
    await t.pumpAndSettle();
    await shot(t, 'en_grammar_all');
    await t.tap(find.byTooltip('단어장에 저장').first);
    await t.pumpAndSettle();
    final w = m.collection.words.single;
    expect((w.kind, w.language, w.grammar!.title), (WordKind.grammar, 'en', w.text));

    // the saved box shows it with its Korean note, and the star takes it out again
    m.toggleSaved('en', 0); // the empty sentences tab has a picture too small for the test font
    Navigator.of(t.element(find.byType(GrammarSection)), rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => const PhraseBoxView()));
    await t.pumpAndSettle();
    await t.tap(find.text('문법 1', findRichText: true));
    await t.pumpAndSettle();
    await shot(t, 'en_grammar_saved');
    expect(find.text(w.text), findsWidgets);
    expect(find.text(w.grammar!.note), findsWidgets);
    Navigator.of(t.element(find.byType(PhraseBoxView)), rootNavigator: true).pop();
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('단어장에서 빼기'));
    await t.pumpAndSettle();
    expect(m.collection.words, isEmpty);
    expect(m.collection.isGrammarSaved(w.grammar!.id, 'en'), isFalse);
  });

  testWidgets('the level is left of the star, and a like card opens under more', (t) async {
    const line = "Looking for blessings that God'll hand me like I'm a king";
    await app(t, line, '');
    if (find.byKey(const ValueKey('grammar-more')).evaluate().isNotEmpty) {
      await t.tap(find.byKey(const ValueKey('grammar-more')));
      await t.pumpAndSettle();
    }
    await shot(t, 'en_line');
    double right(Finder f) => t.getTopRight(f).dx;
    final levels = find.textContaining(RegExp(r'^Lv\.\d+$'));
    expect({for (final e in levels.evaluate()) right(find.byWidget(e.widget)).round()}, hasLength(1));
    await t.tap(find.byKey(const ValueKey('grammar-example-like_cl')));
    await t.pumpAndSettle();
    expect(find.text('비슷한 문법'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('grammar-piece-as_if')));
    await t.pumpAndSettle();
    expect(find.text(grammar.cards['as_if']!.example), findsOneWidget);
    await shot(t, 'en_related');
  });

  testWidgets('no section for a Spanish line, or for readers of another language', (t) async {
    await app(t, 'No me digas que me quieres', '');
    expect(find.text('문법'), findsNothing);
    await app(t, 'I heard that you liked me', '', target: 'ja');
    expect(find.textContaining('Lv.'), findsNothing);
  });
}
