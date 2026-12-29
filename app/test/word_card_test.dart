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
import 'package:lyrics_translator/main.dart';
import 'package:lyrics_translator/ui/word_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The word card as people see it: numbered meanings in a fixed order, the line's own underlined,
/// "더보기" for the rest and for words of the same form, ☆ for the word whatever song it is in.
/// With --dart-define=SHOTS=`dir` it also writes the cards as pictures.
const shots = String.fromEnvironment('SHOTS');

void main() {
  late KoDict ko;
  late EnDict en;

  setUpAll(() {
    ko = KoDict.fromJson(decodeDictionary(File('assets/dict/ko_en.json.gz').readAsBytesSync()));
    en = EnDict(decodeDictionary(File('assets/dict/en_ko.json.gz').readAsBytesSync()));
  });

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
    // handed in inside the test, so the card's future settles in its fake time
    Dictionaries.instance.useForTests(ko: ko, en: en);
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final m = AppModel.test(
      collection: CollectionSnapshot(),
      settings: AppSettings()..hasOnboarded = true,
      prefs: await SharedPreferences.getInstance(),
      baseDir: Directory.systemTemp.createTempSync(),
    );
    await t.pumpWidget(RepaintBoundary(key: const ValueKey('shot'), child: LyricsTranslatorApp(model: m)));
    await t.pumpAndSettle();
    return m;
  }

  Future<void> open(WidgetTester t, String word, {String before = '', String? after, String? translation, String song = 'a'}) async {
    final ctx = t.element(find.byType(Scaffold).first);
    showWordCard(ctx,
        at: const Offset(195, 200), word: word, target: 'ko', translation: translation, songID: song, index: 0, before: before, after: after);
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

  Finder underlined() => find.byWidgetPredicate((w) => w is Text && w.style?.decoration == TextDecoration.underline);
  String underlinedText(WidgetTester t) => t.widget<Text>(underlined()).data!;
  Finder containing(String s) => find.byWidgetPredicate((w) => w is Text && (w.data ?? '').contains(s));

  Finder word(String h) => find.byKey(ValueKey('word-card-open-$h'));

  testWidgets('an English verb lists its past, past participle and future, a noun its plural', (t) async {
    await app(t);
    await open(t, 'go');
    expect(find.text('과거 went  ·  과거분사 gone  ·  미래 will go', findRichText: true), findsOneWidget);
    await shot(t, 'forms_go');
    await close(t);
    await open(t, 'children');
    expect(find.text('복수 children', findRichText: true), findsOneWidget);
    await close(t);
    await open(t, 'photo');
    expect(find.text('복수 photos', findRichText: true), findsOneWidget);
    await close(t);
    await open(t, 'book');
    await shot(t, 'forms_book');
    await close(t);
    await open(t, 'music');
    expect(find.byKey(const ValueKey('word-card-forms')), findsNothing);
    await close(t);
  });

  testWidgets('기대 걸어봐도: the idiom 기대를 걸다; 걸다, then 걷다 under 헷갈리는 단어, each opening its card', (t) async {
    await app(t);
    await open(t, '걸어봐도', before: '기대 ', translation: 'I put my hope in you');
    expect(find.text('기대를 걸다'), findsOneWidget);
    expect(containing('put hope in'), findsOneWidget);
    expect(containing('rich'), findsNothing);
    await shot(t, 'ko_hope');
    await t.tap(find.byKey(const ValueKey('word-card-more')));
    await t.pumpAndSettle();
    expect(word('걸다'), findsOneWidget);
    expect(find.text('헷갈리는 단어'), findsOneWidget);
    expect(word('걷다'), findsOneWidget);
    expect(t.getTopLeft(word('걸다')).dy, lessThan(t.getTopLeft(word('걷다')).dy));
    await shot(t, 'ko_hope_more');
    await t.tap(word('걷다'));
    await t.pumpAndSettle();
    expect(find.text('걷다'), findsOneWidget);
    expect(containing('walk'), findsWidgets);
    await shot(t, 'ko_hope_walk');
    await t.tap(find.byKey(const ValueKey('word-card-back')));
    await t.pumpAndSettle();
    expect(find.text('기대를 걸다'), findsOneWidget);
    await close(t);
    // from the noun too
    await open(t, '기대', after: '걸어봐도', translation: 'I count on you');
    expect(find.text('기대를 걸다'), findsOneWidget);
  });

  testWidgets('기대 걸어봐도 with no hope in the translation: 걸다 first, the idiom under more, opening its card', (t) async {
    await app(t);
    await open(t, '걸어봐도', before: '기대 ', translation: 'Even if I try');
    expect(find.text('걸다'), findsOneWidget);
    expect(find.text('기대를 걸다'), findsNothing);
    await t.tap(find.byKey(const ValueKey('word-card-more')));
    await t.pumpAndSettle();
    expect(find.text('이 단어가 든 숙어'), findsOneWidget);
    await t.tap(word('기대를 걸다'));
    await t.pumpAndSettle();
    expect(find.text('기대를 걸다'), findsOneWidget);
    expect(containing('put hope in'), findsOneWidget);
  });

  testWidgets('정이 들어: the idiom card; 멍이 들어: a rare sense in the fourth place, on this line only', (t) async {
    await app(t);
    await open(t, '들어', before: '정이 ', translation: "I've grown fond of you");
    expect(find.text('정이 들다'), findsOneWidget);
    await close(t);
    await open(t, '들어', before: '멍이 ');
    expect(find.text('들다'), findsOneWidget);
    expect(underlinedText(t), startsWith('4. '));
    await shot(t, 'ko_bruise');
    await close(t);
    await open(t, '들어', before: '가방을 ');
    expect(containing('bruise'), findsNothing);
  });

  testWidgets('길을 걸어 is 걷다 · walk; 전화를 걸어 is call; 노래를 불러 is sing', (t) async {
    await app(t);
    await open(t, '걸어', before: '길을 ');
    expect(find.text('걷다'), findsOneWidget);
    expect(underlinedText(t), contains('walk'));
    await close(t);
    await open(t, '걸어', before: '전화를 ');
    expect(find.text('걸다'), findsOneWidget);
    expect(underlinedText(t), contains('call'));
    await shot(t, 'ko_call');
    await close(t);
    await open(t, '불러', before: '노래를 ');
    expect(find.text('부르다'), findsOneWidget);
    expect(underlinedText(t), contains('sing'));
    final n = int.parse(underlinedText(t).split('.').first);
    expect(n, lessThanOrEqualTo(4));
  });

  testWidgets('give up from any of its words; give under more', (t) async {
    await app(t);
    for (final (word, before, after) in [('give', "I'll never", 'you up'), ('up', "I'll never give you", ''), ('gave', 'She', 'up')]) {
      await open(t, word, before: before, after: after);
      expect(find.text('give up'), findsOneWidget, reason: word);
      await close(t);
    }
    await open(t, 'up', before: "I'll never give you", after: '');
    await shot(t, 'en_give_up');
    await t.tap(find.byKey(const ValueKey('word-card-more')));
    await t.pumpAndSettle();
    expect(word('up'), findsOneWidget);
    await close(t);
    await open(t, 'up', before: 'I look', after: 'at the sky');
    expect(find.text('look up'), findsNothing);
  });

  testWidgets('☆ saves the word: lit in another song too', (t) async {
    final m = await app(t);
    await open(t, '걸어', before: '전화를 ', song: 'a');
    await t.tap(find.byIcon(Icons.star_outline_rounded).last);
    await t.pumpAndSettle();
    expect(m.collection.isWordSaved('걸다'), isTrue);
    await close(t);
    await open(t, '걸었어', before: '전화 ', song: 'b');
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
    await close(t);
    // an idiom is saved as itself
    await open(t, '걸어봐도', before: '기대 ', translation: 'I put hope in it', song: 'b');
    await t.tap(find.byIcon(Icons.star_outline_rounded).last);
    await t.pumpAndSettle();
    expect(m.collection.isWordSaved('기대를 걸다'), isTrue);
  });
}
