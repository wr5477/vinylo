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
import 'package:lyrics_translator/core/ko_join.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/main.dart';
import 'package:lyrics_translator/ui/grammar_section.dart';
import 'package:lyrics_translator/ui/phrase_box.dart';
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

  test('an example of how to attach says what it means, and a card saved without that gets it', () {
    final now = grammar.allCards.firstWhere((c) => c.id == 'since_so');
    expect(now.forms.first, isA<(String, String, List<String>)>().having((f) => f.$2, 'examples', '가다 → 가니까').having((f) => f.$3, 'meanings', ['go → because I go']));
    final old = GrammarCard.fromJson({...now.toJson(), 'note': 'About this line.', 'forms': [['after a vowel', '가다 → 가니까']]});
    expect(old.forms.first.$3, isEmpty);
    final fresh = old.refreshed(now);
    expect(fresh.note, 'About this line.');
    expect(fresh.forms.first.$3, ['go → because I go']);
    expect(GrammarCard.fromJson(fresh.toJson()).forms.first.$3, ['go → because I go']);
  });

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

  test('the easiest cards come first, two of them', () {
    GrammarHit hit(String id, int level) => GrammarHit(GrammarCard(id: id, title: id, level: level, meaning: '', note: '', example: '', translation: ''));
    final hits = [hit('c', 9), hit('a', 1), hit('b', 3)];
    final o = orderGrammar(hits);
    expect(([for (final h in o.hits) h.card.id].join(), o.first), ('abc', 2));
  });

  test('the word card has a piece for each ending and particle', () {
    String pieces(String w) => grammar.withPieces(ko.card(w))!.pieces.map((p) => '${p.card.title}: ${p.meaning}').join(', ');
    expect(pieces('오랜만이네'), '이다: to be, -네: oh, ~!');
    expect(pieces('기다렸지만'), '-았 / 었: past, -지만: but');
    expect(pieces('나는'), '은 / 는: as for');
    expect(pieces('예쁜'), '-ㄴ / 은 (adjective): that is ~');
    expect(pieces('사랑'), '');
  });

  test('a saved card keeps its text, and is apart from a word of the same letters', () {
    final card = grammar.find('눈이 오네').single.card;
    final c = CollectionSnapshot(words: [SavedWord(text: '네', meaning: 'yes', lang: 'ko')]);
    expect(c.isGrammarSaved(card.id, 'ko'), isFalse);
    expect(c.toggleWord(SavedWord(text: card.title, meaning: card.meaning, kind: WordKind.grammar, lang: 'ko', grammar: card)), isTrue);
    final back = CollectionSnapshot.fromJson(jsonDecode(jsonEncode(c.toJson(DateCodec.local))) as Map<String, dynamic>, DateCodec.local);
    expect(back.words, hasLength(2));
    expect(back.isGrammarSaved('oh', 'ko'), isTrue);
    expect(back.words.last.grammar!.example, card.example);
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

  test('every card has a level and says how it is put on a word', () {
    for (final c in grammar.allCards) {
      expect(c.level, inInclusiveRange(1, 18), reason: c.id);
      expect(c.forms, isNotEmpty, reason: c.id);
      for (final (_, examples, means) in c.forms) {
        expect(means, hasLength(examples.split(' · ').length), reason: '${c.id}: every example has its meaning');
      }
    }
  });

  test('a tapped word says why it looks as it does', () {
    String? how(String w, {String? after, String? translation}) {
      final p = grammar.withPieces(ko.card(w, translation: translation), after: after)!.pieces.first;
      return p.how == null ? null : '${p.how!.$1} | ${p.how!.$2}';
    }

    expect(how('어긋나'), '어긋나 + 아 → 어긋나 | The last vowel is ㅏ, so it takes 아. The two ㅏ merge into one.');
    expect(how('먹어'), startsWith('먹 + 어 → 먹어'));
    expect(how('사랑해'), startsWith('사랑하 + 여 → 사랑해'));
    expect(how('갔어', translation: 'went'), startsWith('가 + 았 → 갔'));
    expect(how('마셔'), startsWith('마시 + 어 → 마셔'));
    expect(how('추워'), startsWith('춥 + 어 → 추워'));
    expect(how('불러'), startsWith('부르 + 어 → 불러'));
    expect(how('먹으면'), startsWith('먹 + 으면 → 먹으면'));
    expect(how('오면'), startsWith('오 + 면 → 오면'));
    expect(how('마지막까지'), startsWith('마지막 + 까지'));
    expect(how('내어'), startsWith('내 + 어 → 내어'));
    expect(how('떠나버린'), startsWith('떠나 + 아 → 떠나 |'));
    expect(how('사랑이야'), startsWith('사랑 + 이다 → 사랑이- |'));
    expect(how('하얀'), '하얗 + ㄴ → 하얀 | A special stem: ㅎ drops out.');
    expect(how('바다는'), '바다 + 는 → 바다는 | The noun ends in a vowel.');
    expect(grammar.withPieces(ko.card('어긋나'))!.parts, ['어긋나다', '아']);
  });

  test('an ending and the word after it can be one grammar', () {
    String card(String w, String? after) => grammar.withPieces(ko.card(w), after: after)!.pieces.last.card.id;
    expect(card('어긋나', ' 버린'), 'done');
    expect(card('어긋나', null), 'casual');
    expect(card('어긋나', ', 버린'), 'casual');
    expect(card('보고', ' 싶어'), 'want');
    expect(card('울지', ' 마'), 'dont');
    expect(card('불러', ' 줘'), 'for_me');
  });

  test('the examples of the cards are what the word card would say', () {
    // the endings as the analyzer names them, for the cards whose examples are bare forms
    const endings = {'casual': '어', 'so': '어서', 'polite': '어요', 'if': '으면', 'mod_past': '은', 'mod_fut': '을', 'noun_m': '음', 'formal': '읍니다', 'since_so': '으니까', 'oh': '네', 'and': '고', 'mod_adj': '은', 'please_do': '으세요', 'have_to_do': '어야지'};
    final by = {for (final c in grammar.allCards) c.id: c};
    var n = 0;
    for (final MapEntry(:key, :value) in endings.entries) {
      for (final (_, examples, _) in by[key]!.forms) {
        for (final e in examples.split(' · ')) {
          final [from, to] = e.split(' → ');
          if (value == '읍니다' && to.endsWith('습니다')) continue; // named 습니다
          expect(koJoin(from, value, to)?.made, to, reason: '$key: $e');
          n++;
        }
      }
    }
    expect(n, greaterThan(60));
  });

  testWidgets('each piece of a tapped word opens and is saved by its own star', (t) async {
    const line = '참 오랜만이네 잠시 잊고 지낸 나의 바다';
    final m = await app(t, line, "It's been a long time");
    showWordCard(t.element(find.byType(GrammarSection)), at: const Offset(120, 60), word: '오랜만이네', target: 'en', translation: "It's been a long time", songID: 'ko', index: 0);
    await t.pumpAndSettle();
    // what it is made of comes first, over the word itself
    expect(t.getTopLeft(find.text('오랜만이네 = 오랜만 + 이다 + 네')).dy, lessThan(t.getTopLeft(find.text('오랜만')).dy));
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

  testWidgets('the word card shows the level, the reason and the ways to attach', (t) async {
    const line = '마지막까지 어긋나 버린';
    await app(t, line, 'gone wrong until the very end');
    showWordCard(t.element(find.byType(GrammarSection)), at: const Offset(120, 40), word: '어긋나', before: '마지막까지 ', after: ' 버린', target: 'en', translation: 'gone wrong until the very end', songID: 'ko', index: 0);
    await t.pumpAndSettle();
    final piece = find.byKey(const ValueKey('grammar-piece-done'));
    expect(find.descendant(of: piece, matching: find.text('Lv.7')), findsOneWidget);
    await t.tap(piece);
    await t.pumpAndSettle();
    expect(find.text('어긋나 + 아 → 어긋나'), findsOneWidget);
    expect(find.text('How to attach it'), findsOneWidget);
    await shot(t, 'attach');
  });

  testWidgets('two cards, an example under more, the rest behind a count, and one saved', (t) async {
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
    expect(find.text('Got it'), findsNothing);
    await t.tap(find.byTooltip('Save to word book').first);
    await t.pumpAndSettle();
    expect(m.collection.words.single.kind, WordKind.grammar);
  });

  testWidgets('the saved box has grammar in a tab of its own', (t) async {
    const line = '눈이 오네';
    final m = await app(t, line, "Oh, it's snowing");
    final card = grammar.find(line).single.card;
    m.toggleWord(card.title, card.meaning, kind: WordKind.grammar, songID: 'ko', index: 0, lang: 'ko', grammar: card);
    m.toggleWord('눈', 'snow', songID: 'ko', index: 0, lang: 'ko');
    m.toggleSaved('ko', 0); // the empty sentences tab has a picture too small for the test font
    Navigator.of(t.element(find.byType(GrammarSection)), rootNavigator: true).push(MaterialPageRoute<void>(builder: (_) => const PhraseBoxView()));
    await t.pumpAndSettle();
    await t.tap(find.text('Words 1', findRichText: true));
    await t.pumpAndSettle();
    expect(find.text('snow'), findsOneWidget);
    expect(find.text(card.note), findsNothing);
    await t.tap(find.text('Grammar 1', findRichText: true));
    await t.pumpAndSettle();
    expect(find.text(card.note), findsOneWidget);
    expect(find.text('snow'), findsNothing);
    await shot(t, 'saved_grammar');
    await t.tap(find.byIcon(Icons.star_rounded).last);
    await t.pumpAndSettle();
    expect(m.collection.words.single.text, '눈');
  });

  testWidgets('no section for a line without grammar, or for readers of another language', (t) async {
    await app(t, 'la la la', '');
    expect(find.text('Grammar'), findsNothing);
    await app(t, '너도 알잖아', '君も知ってるでしょ', target: 'ja');
    expect(find.textContaining('you know'), findsNothing);
  });
}
