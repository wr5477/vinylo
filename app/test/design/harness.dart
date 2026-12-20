// Shared harness for the factory design previews (test/design/*_test.dart).
// Renders widgets with the app's real theme and the SUIT font to PNGs:
//   flutter test test/design --dart-define=DESIGN_OUT=<dir>
// Default output: build/design/<stage>/<name>.png (phone frames at 390×844, 3x).
import 'dart:io';
import 'dart:math' as math;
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

  await family('SUIT', [
    for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) 'assets/fonts/SUIT-$w.ttf',
  ]);
  final sdk = Platform.environment['FLUTTER_ROOT'] ?? '${Platform.environment['HOME']}/sdk/flutter';
  await family('MaterialIcons', ['$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
  // SUIT has Hangul and Latin but no kana/kanji; the phone falls back to the system CJK font.
  await family('CJKFallback', ['/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc']);
  await family('GowunBatang', ['assets/fonts/GowunBatang-Bold.ttf']);
  await family('NanumGothic', ['assets/fonts/NanumGothic-Regular.ttf', 'assets/fonts/NanumGothic-ExtraBold.ttf']);
  await family('CourierPrime', ['assets/fonts/CourierPrime-Regular.ttf', 'assets/fonts/CourierPrime-Bold.ttf']);
  await family('NanumPenScript', ['assets/fonts/NanumPenScript-Regular.ttf']);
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
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('design-shot'),
      child: AppThemeScope(
        theme: t,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: _withFallback(t.material),
          home: Material(
            type: MaterialType.transparency,
            child: Center(child: child),
          ),
        ),
      ),
    ),
  );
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
          decoration: on ? BoxDecoration(borderRadius: BorderRadius.circular(27), color: t.isDark ? Colors.white.withValues(alpha: 0.13) : Colors.black.withValues(alpha: 0.065)) : null,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SizedBox(height: 28, child: Center(child: icon(on, c))),
              Text(
                caption,
                style: TextStyle(fontSize: 10.5, fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: c),
              ),
            ],
          ),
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
            child: Row(
              children: [
                tab(0, (on, c) => Icon(on ? Icons.home_rounded : Icons.home_outlined, size: 25, color: c), '홈'),
                tab(1, (on, c) => Icon(on ? Icons.star_rounded : Icons.star_outline_rounded, size: 26, color: c), '저장'),
                tab(2, (on, c) => LpTabIcon(size: 28, color: t.textPrimary), '퀴즈'),
                tab(3, (on, c) => GalleryIcon(size: 24, color: c, bold: on), '갤러리'),
                tab(4, (on, c) => Icon(on ? Icons.person_rounded : Icons.person_outline_rounded, size: 26, color: c), '마이'),
              ],
            ),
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

/// Stand-in for a real album photo in previews (no network/licensed art): a painted scene —
/// 0 sunset sea, 1 city night, 2 field & sky, 3 room window, 4 neon portrait-ish blur.
class StandInPhoto extends StatelessWidget {
  final int kind;
  final int seed;
  const StandInPhoto(this.kind, {super.key, this.seed = 1});
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _PhotoPainter(kind % 5, seed), size: Size.infinite);
}

class _PhotoPainter extends CustomPainter {
  final int kind, seed;
  _PhotoPainter(this.kind, this.seed);
  @override
  void paint(Canvas c, Size s) {
    final r = math.Random(seed);
    final rect = Offset.zero & s;
    Paint grad(List<Color> cs, {Alignment b = Alignment.topCenter, Alignment e = Alignment.bottomCenter}) => Paint()..shader = LinearGradient(begin: b, end: e, colors: cs).createShader(rect);
    switch (kind) {
      case 0: // sunset sea
        c.drawRect(rect, grad([const Color(0xFF3B4A7A), const Color(0xFFE38A5B), const Color(0xFFF6C66B)]));
        c.drawCircle(Offset(s.width * 0.62, s.height * 0.58), s.width * 0.12, Paint()..color = const Color(0xFFFFE3A0));
        c.drawRect(Rect.fromLTWH(0, s.height * 0.62, s.width, s.height * 0.38), grad([const Color(0xFF2C3E5C), const Color(0xFF16202F)]));
        for (var i = 0; i < 14; i++) {
          c.drawRect(Rect.fromLTWH(s.width * (0.5 + r.nextDouble() * 0.25), s.height * (0.64 + i * 0.022), s.width * (0.05 + r.nextDouble() * 0.1), 1.2), Paint()..color = const Color(0x99FFD58A));
        }
      case 1: // moon over night hills (one big shape; tiny lit windows read as glitches)
        c.drawRect(rect, grad([const Color(0xFF0E1426), const Color(0xFF2B2440)]));
        c.drawCircle(Offset(s.width * 0.66, s.height * 0.34), s.width * 0.13, Paint()..color = const Color(0xFFF3E6C4));
        c.drawCircle(
          Offset(s.width * 0.66, s.height * 0.34),
          s.width * 0.22,
          Paint()
            ..color = const Color(0x33F3E6C4)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
        );
        final hill = Path()..moveTo(0, s.height * 0.78);
        hill.quadraticBezierTo(s.width * 0.3, s.height * 0.6, s.width * 0.6, s.height * 0.74);
        hill.quadraticBezierTo(s.width * 0.82, s.height * 0.84, s.width, s.height * 0.7);
        hill
          ..lineTo(s.width, s.height)
          ..lineTo(0, s.height)
          ..close();
        c.drawPath(hill, Paint()..color = const Color(0xFF141826));
      case 2: // field & sky
        c.drawRect(rect, grad([const Color(0xFF8DB6D9), const Color(0xFFD9E6EE)]));
        for (var i = 0; i < 4; i++) {
          c.drawOval(
            Rect.fromCenter(center: Offset(r.nextDouble() * s.width, s.height * (0.15 + r.nextDouble() * 0.25)), width: s.width * 0.35, height: s.height * 0.08),
            Paint()
              ..color = Colors.white.withValues(alpha: 0.7)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
          );
        }
        c.drawRect(Rect.fromLTWH(0, s.height * 0.6, s.width, s.height * 0.4), grad([const Color(0xFF7E9A4A), const Color(0xFF4C6430)]));
        final tree = Paint()..color = const Color(0xFF2E3A22);
        c.drawRect(Rect.fromLTWH(s.width * 0.3, s.height * 0.42, s.width * 0.025, s.height * 0.2), tree);
        c.drawCircle(Offset(s.width * 0.31, s.height * 0.4), s.width * 0.1, tree);
      case 3: // room window light
        c.drawRect(rect, grad([const Color(0xFF6B4A33), const Color(0xFF2B1D14)], b: Alignment.topLeft, e: Alignment.bottomRight));
        final win = Rect.fromLTWH(s.width * 0.18, s.height * 0.14, s.width * 0.42, s.height * 0.5);
        c.drawRect(win, Paint()..color = const Color(0xFFF4D9A6));
        c.drawLine(
          Offset(win.center.dx, win.top),
          Offset(win.center.dx, win.bottom),
          Paint()
            ..color = const Color(0xFF4A3424)
            ..strokeWidth = 3,
        );
        c.drawLine(
          Offset(win.left, win.center.dy),
          Offset(win.right, win.center.dy),
          Paint()
            ..color = const Color(0xFF4A3424)
            ..strokeWidth = 3,
        );
        c.drawPath(
          Path()
            ..moveTo(win.left, win.bottom)
            ..lineTo(win.right, win.bottom)
            ..lineTo(s.width * 0.95, s.height)
            ..lineTo(s.width * 0.05, s.height)
            ..close(),
          Paint()..color = const Color(0x55F4D9A6),
        );
        c.drawCircle(Offset(s.width * 0.78, s.height * 0.7), s.width * 0.12, Paint()..color = const Color(0xFF1C130D));
      default: // neon blur portrait-ish
        c.drawRect(rect, grad([const Color(0xFF3A0F2E), const Color(0xFF0F1E3A)], b: Alignment.topLeft, e: Alignment.bottomRight));
        c.drawOval(
          Rect.fromCenter(center: Offset(s.width * 0.5, s.height * 0.42), width: s.width * 0.34, height: s.height * 0.42),
          Paint()
            ..color = const Color(0xFFE59A8A)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10),
        );
        c.drawRect(
          Rect.fromLTWH(s.width * 0.25, s.height * 0.62, s.width * 0.5, s.height * 0.4),
          Paint()
            ..color = const Color(0xFF1B1330)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
        );
        c.drawCircle(
          Offset(s.width * 0.15, s.height * 0.2),
          s.width * 0.2,
          Paint()
            ..color = const Color(0x66FF4FA0)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20),
        );
        c.drawCircle(
          Offset(s.width * 0.85, s.height * 0.75),
          s.width * 0.22,
          Paint()
            ..color = const Color(0x664FC3FF)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 20),
        );
    }
    // Film-ish noise.
    final n = Paint();
    for (var i = 0; i < 500; i++) {
      n.color = (r.nextBool() ? Colors.white : Colors.black).withValues(alpha: 0.06);
      c.drawRect(Rect.fromLTWH(r.nextDouble() * s.width, r.nextDouble() * s.height, 1.2, 1.2), n);
    }
  }

  @override
  bool shouldRepaint(_PhotoPainter old) => false;
}
