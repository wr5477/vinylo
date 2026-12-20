// Shared harness for the factory design previews (test/design/*_test.dart).
// Renders widgets with the app's real theme and the SUIT font to PNGs:
//   flutter test test/design --dart-define=DESIGN_OUT=<dir>
// Default output: build/design/<stage>/<name>.png (phone frames at 390×844, 3x).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/theme.dart';
import 'package:lyrics_translator/ui/tab_bar.dart';

const designOut = String.fromEnvironment('DESIGN_OUT', defaultValue: 'build/design');
const phone = Size(390, 844);

Future<void> loadDesignFonts() async {
  Future<void> family(String name, List<String> paths) async {
    final l = FontLoader(name);
    for (final p in paths) {
      l.addFont(Future.value(ByteData.sublistView(File(p).readAsBytesSync())));
    }
    await l.load();
  }

  await family('SUIT', [for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) 'assets/fonts/SUIT-$w.ttf']);
  final sdk = Platform.environment['FLUTTER_ROOT'] ?? '${Platform.environment['HOME']}/sdk/flutter';
  await family('MaterialIcons', ['$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
  // SUIT has Hangul and Latin but no kana/kanji; the phone falls back to the system CJK font.
  await family('CJKFallback', ['/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc']);
  AppTheme.fontFamilyOverride = 'SUIT';
}

/// Wraps [child] in the app theme, at phone size, with a key for [shot].
Widget designFrame(AppTheme t, Widget child, {Size size = phone, EdgeInsets padding = const EdgeInsets.only(top: 44, bottom: 24)}) {
  return RepaintBoundary(
    key: const ValueKey('design-shot'),
    child: AppThemeScope(
      theme: t,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _withFallback(t.material),
        home: MediaQuery(
          data: MediaQueryData(size: size, padding: padding, viewPadding: padding, devicePixelRatio: 3),
          child: child,
        ),
      ),
    ),
  );
}

Future<void> shot(WidgetTester tester, String stage, String name, {double pixelRatio = 3}) async {
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 400));
  final ro = tester.firstRenderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('design-shot')));
  final bytes = await tester.runAsync(() async {
    final i = await ro.toImage(pixelRatio: pixelRatio);
    final d = await i.toByteData(format: ui.ImageByteFormat.png);
    i.dispose();
    return d!;
  });
  final dir = Directory('$designOut/$stage')..createSync(recursive: true);
  File('${dir.path}/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
}

/// Renders a widget alone (no phone frame) at [size] logical pixels.
Future<void> renderAt(WidgetTester tester, AppTheme t, Size size, Widget child, String stage, String name, {double pixelRatio = 3}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  await tester.pumpWidget(RepaintBoundary(
    key: const ValueKey('design-shot'),
    child: AppThemeScope(
      theme: t,
      child: MaterialApp(debugShowCheckedModeBanner: false, theme: _withFallback(t.material), home: Material(type: MaterialType.transparency, child: Center(child: child))),
    ),
  ));
  await shot(tester, stage, name, pixelRatio: pixelRatio);
}

Future<void> renderPhone(WidgetTester tester, AppTheme t, Widget screen, String stage, String name) async {
  tester.view.physicalSize = phone * 3;
  tester.view.devicePixelRatio = 3;
  await tester.pumpWidget(designFrame(t, screen));
  await shot(tester, stage, name);
}

/// A still copy of the app's floating tab bar (the real one needs AppModel).
class MockTabBar extends StatelessWidget {
  final int selected; // 0 home · 1 저장 · 2 퀴즈 · 3 갤러리 · 4 마이
  const MockTabBar({super.key, required this.selected});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    Widget tab(int i, Widget Function(bool on, Color c) icon, String caption) {
      final on = i == selected;
      final c = on ? t.textPrimary : t.textTertiary;
      return Expanded(
        child: Container(
          margin: const EdgeInsets.all(5),
          decoration: on
              ? BoxDecoration(borderRadius: BorderRadius.circular(27), color: t.isDark ? Colors.white.withValues(alpha: 0.13) : Colors.black.withValues(alpha: 0.065))
              : null,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            SizedBox(height: 28, child: Center(child: icon(on, c))),
            Text(caption, style: TextStyle(fontSize: 10.5, fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: c)),
          ]),
        ),
      );
    }

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Glass(
          radius: 34,
          child: SizedBox(
            height: 64,
            child: Row(children: [
              tab(0, (on, c) => Icon(on ? Icons.home_rounded : Icons.home_outlined, size: 25, color: c), '홈'),
              tab(1, (on, c) => Icon(on ? Icons.star_rounded : Icons.star_outline_rounded, size: 26, color: c), '저장'),
              tab(2, (on, c) => LpTabIcon(size: 28, color: t.textPrimary), '퀴즈'),
              tab(3, (on, c) => GalleryIcon(size: 24, color: c, bold: on), '갤러리'),
              tab(4, (on, c) => Icon(on ? Icons.person_rounded : Icons.person_outline_rounded, size: 26, color: c), '마이'),
            ]),
          ),
        ),
      ),
    );
  }
}

ThemeData _withFallback(ThemeData d) => d.copyWith(
      textTheme: d.textTheme.apply(fontFamilyFallback: const ['CJKFallback']),
      appBarTheme: d.appBarTheme.copyWith(titleTextStyle: d.appBarTheme.titleTextStyle?.copyWith(fontFamilyFallback: const ['CJKFallback'])),
    );
