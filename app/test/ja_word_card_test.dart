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
import 'package:lyrics_translator/core/japanese.dart';
import 'package:lyrics_translator/main.dart';
import 'package:lyrics_translator/ui/say_button.dart';
import 'package:lyrics_translator/ui/word_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The Japanese word card as people see it (QA #129). With --dart-define=SHOTS=`dir` it writes pictures;
/// --dart-define=JAFONT=`file` gives them a font with Japanese.
const shots = String.fromEnvironment('SHOTS'), jaFont = String.fromEnvironment('JAFONT');

void main() {
  late JaDict ja;
  late EnDict en;
  late Map<String, int> levels;

  setUpAll(() {
    Map<String, dynamic> read(String name) => decodeDictionary(File('assets/dict/$name.json.gz').readAsBytesSync());
    ja = JaDict.fromJson(read('ja_ko'), JaMorph.fromJson(read('ja_morph')));
    en = EnDict(read('en_ko'));
    levels = read('ja_levels').cast<String, int>();
  });

  Future<AppModel> app(WidgetTester t, String line, {String? translation, String target = 'ko'}) async {
    if (shots.isNotEmpty) {
      await t.runAsync(() async {
        Future<ByteData> font(String p) async => ByteData.sublistView(File(p).readAsBytesSync());
        final suit = FontLoader('SUIT')..addFont(font('assets/fonts/SUIT-Regular.ttf'))..addFont(font('assets/fonts/SUIT-Bold.ttf'));
        await suit.load();
        if (jaFont.isNotEmpty) await (FontLoader('JA')..addFont(font(jaFont))).load();
        final flutter = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
        final icons = File('$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
        if (icons.existsSync()) await (FontLoader('MaterialIcons')..addFont(font(icons.path))).load();
      });
      AppTheme.fontFamilyOverride = jaFont.isEmpty ? 'SUIT' : 'JA';
    }
    Dictionaries.instance.useForTests(ja: ja, en: en, jaLevels: levels);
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
    final ctx = t.element(find.byType(Scaffold).first);
    Navigator.of(ctx, rootNavigator: true).push(MaterialPageRoute<void>(
        builder: (_) => Scaffold(
              body: Padding(
                padding: const EdgeInsets.fromLTRB(20, 120, 20, 0),
                child: TappableLine(
                    text: line, style: TextStyle(fontSize: 18, fontFamily: AppTheme.fontFamilyOverride), target: target, translation: translation, songID: 'a', index: 0),
              ),
            )));
    await t.pumpAndSettle();
    return m;
  }

  /// The words of the line that can be tapped.
  Map<String, TapGestureRecognizer> tappable(WidgetTester t) {
    final out = <String, TapGestureRecognizer>{};
    for (final r in t.widgetList<RichText>(find.descendant(of: find.byType(TappableLine), matching: find.byType(RichText)))) {
      r.text.visitChildren((s) {
        if (s is TextSpan && s.recognizer is TapGestureRecognizer) out[s.text!] = s.recognizer! as TapGestureRecognizer;
        return true;
      });
    }
    return out;
  }

  Future<void> tap(WidgetTester t, String word) async {
    tappable(t)[word]!.onTapUp!(TapUpDetails(kind: PointerDeviceKind.touch, globalPosition: const Offset(120, 140)));
    await t.pumpAndSettle();
  }

  Future<void> shot(WidgetTester t, String name) async {
    if (shots.isEmpty) return;
    final ro = t.firstRenderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
    final png = await t.runAsync(() async => (await (await ro.toImage(pixelRatio: 2)).toByteData(format: ui.ImageByteFormat.png))!);
    Directory(shots).createSync(recursive: true);
    File('$shots/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  }

  Finder containing(String s) => find.byWidgetPredicate((w) => w is Text && (w.data ?? w.textSpan?.toPlainText() ?? '').contains(s));

  testWidgets('a line without spaces: each word opens its card, with reading, level and Japanese voice', (t) async {
    final m = await app(t, '君に会いたくて走った', translation: '너를 만나고 싶어서 달렸어');
    expect(tappable(t).keys, ['君', 'に', '会いたくて', '走った']);
    await tap(t, '会いたくて');
    expect(find.text('会う'), findsOneWidget);
    expect(find.text('あう'), findsOneWidget);
    expect(containing('만나다'), findsOneWidget);
    expect(containing('会いたくて → 会う'), findsOneWidget);
    expect(containing('Lv.'), findsOneWidget);
    final say = t.widget<SayButton>(find.byType(SayButton));
    expect((say.text, say.language), ('あう', 'ja'));
    await shot(t, 'ja_word');
    await t.tap(find.byIcon(Icons.star_outline_rounded));
    await t.pumpAndSettle();
    expect(m.collection.isWordSaved('会う'), isTrue);
    expect(m.collection.words.single.meaning, contains('만나다'));
    expect(t.takeException(), isNull);
  });

  testWidgets('気になる: the phrase card, its word under more', (t) async {
    await app(t, '君のことが気になる', translation: '네가 신경 쓰여');
    await tap(t, '気');
    expect(find.text('気になる'), findsOneWidget);
    expect(find.text('きになる'), findsOneWidget);
    await shot(t, 'ja_phrase');
    await t.tap(find.byKey(const ValueKey('word-card-more')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('word-card-open-気')));
    await t.pumpAndSettle();
    expect(find.text('き'), findsOneWidget); // the reading of 気 in its own card
    await shot(t, 'ja_phrase_word');
  });

  testWidgets('English words in a Japanese line keep their English card', (t) async {
    await app(t, 'Baby 今夜は踊ろう');
    expect(tappable(t).keys, ['Baby', '今夜', 'は', '踊ろう']);
    await tap(t, 'Baby');
    expect(containing('아기'), findsWidgets);
  });

  testWidgets('no cards when the song is not translated into Korean', (t) async {
    await app(t, '君に会いたい', target: 'en');
    expect(tappable(t), isEmpty);
    expect(find.byType(SelectableText), findsOneWidget);
  });
}
