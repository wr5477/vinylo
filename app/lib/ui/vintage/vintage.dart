import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../app/theme.dart';

// "노랑 빈티지" kit shared by the phrase box (movie dual subtitles) and the gallery (record zine).
// Jun 12/20: "완전 그 영화 이중자막 같이 … 둘다 노랑 빈티지 느낌". Notion UI/UX refs: film stills,
// collage / photo prints on paper, a crate of records, thread-connected index boards.

abstract final class Vintage {
  // Fonts (spec 08 §1, all OFL, see assets/fonts/OFL-*.txt).
  /// Subtitle body, Korean + Latin in one face like DVD subtitles. ExtraBold = w800 (lyric),
  /// Regular = w400 (translation). KS X 1001 2,350 syllables bundled; SUIT (full Hangul) as fallback.
  static const subtitleFont = 'NanumGothic';

  /// Timecodes, labels, dates: film slate / typewriter.
  static const mono = 'CourierPrime';

  /// Record-shop signage and song titles in the gallery (Bold only is bundled).
  static const serif = 'GowunBatang';

  /// Sticky-note handwriting.
  static const hand = 'NanumPenScript';

  /// For syllables outside the bundled 2,350.
  static const fallback = ['SUIT'];

  // Palette (spec 08 §0 "VintageTokens"). Mint is not used on these two screens.
  static const filmBlack = Color(0xFF12100D);
  static const subYellow = Color(0xFFF3D04A);
  static const subYellowDim = Color(0xFFC9AC3E);
  static const paper = Color(0xFFEFE3C4);
  static const paperDeep = Color(0xFFE0CFA3);
  static const mustard = Color(0xFFD9A62B);
  static const burgundy = Color(0xFF7B2D28);
  static const ink = Color(0xFF2B241B);
  static const rackBlack = Color(0xFF1E1B17);
  static const stickyYellow = Color(0xFFF7DC6F);
  static const gold = Color(0xFFE3B341);

  // Supporting shades (not in the spec table; derived from it).
  static const filmRaised = Color(0xFF1C1915);
  static const filmEdge = Color(0xFF17140F);
  static const inkSoft = Color(0xFF6F6250);

  /// Night record shop (spec 08 §3-7): the gallery in dark theme swaps two tokens.
  static const nightPaper = Color(0xFF1C1813);
  static const nightCard = Color(0xFFCDBF9E);

  /// Black-and-white then sepia: the album cover as a film scene. Applied once (cache the
  /// result with ResizeImage 360px in the app); no blur, per spec 08 §2-1.
  static const ColorFilter sepia = ColorFilter.matrix([
    0.393, 0.769, 0.189, 0, 0, //
    0.349, 0.686, 0.168, 0, 0, //
    0.272, 0.534, 0.131, 0, 0, //
    0, 0, 0, 1, 0,
  ]);

  /// 14 days without review: grey, almost no colour (spec 08 rev: sepia vanished on paper).
  static const ColorFilter dusty = ColorFilter.matrix([
    0.30, 0.55, 0.10, 0, 34, //
    0.26, 0.60, 0.09, 0, 32, //
    0.24, 0.52, 0.17, 0, 30, //
    0, 0, 0, 1, 0,
  ]);

  /// Softer grade for photo prints on paper (faded, warm).
  static const ColorFilter print = ColorFilter.matrix([
    0.82, 0.14, 0.04, 0, 14, //
    0.08, 0.80, 0.08, 0, 10, //
    0.06, 0.14, 0.66, 0, 8, //
    0, 0, 0, 1, 0,
  ]);
}

/// [size] logical pixels of a painting, kept as a picture: thousands of specks would otherwise be
/// drawn again on every frame something moves over them.
ui.Image bakePainting(Size size, void Function(Canvas canvas) paint, {double scale = 3}) {
  final recorder = ui.PictureRecorder();
  paint(Canvas(recorder)..scale(scale));
  final picture = recorder.endRecording();
  final image = picture.toImageSync((size.width * scale).ceil(), (size.height * scale).ceil());
  picture.dispose();
  return image;
}

/// Film grain / paper fibre: deterministic speckles, on a tile drawn once.
class Grain extends StatelessWidget {
  final double opacity;
  final bool light; // light specks (on dark) or dark specks (on paper)
  final int seed;
  const Grain({super.key, this.opacity = 0.08, this.light = true, this.seed = 3});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(painter: _GrainPainter(opacity, light, seed), size: Size.infinite),
  );
}

class _GrainPainter extends CustomPainter {
  final double opacity;
  final bool light;
  final int seed;
  _GrainPainter(this.opacity, this.light, this.seed);

  static const _tile = 256.0, _scale = 3.0;
  static final _tiles = <(double, bool, int), ui.ImageShader>{};

  Color get _base => light ? Colors.white : const Color(0xFF3A2C1A);

  ui.ImageShader _specks() {
    final image = bakePainting(const Size.square(_tile), scale: _scale, (canvas) {
      final r = Random(seed);
      final paint = Paint();
      for (var i = 0; i < _tile * _tile / 90; i++) {
        paint.color = _base.withValues(alpha: opacity * (0.3 + r.nextDouble()));
        // Inside the tile, so none is cut at its edge.
        canvas.drawRect(Rect.fromLTWH(r.nextDouble() * (_tile - 2), r.nextDouble() * (_tile - 2), 0.9 + r.nextDouble() * 0.8, 0.9 + r.nextDouble() * 0.8), paint);
      }
    });
    return ui.ImageShader(image, TileMode.repeated, TileMode.repeated, Matrix4.diagonal3Values(1 / _scale, 1 / _scale, 1).storage, filterQuality: FilterQuality.low);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.drawRect(Offset.zero & size, Paint()..shader = _tiles[(opacity, light, seed)] ??= _specks());
    // A few long scratches, like old film / creased paper.
    final r = Random(seed);
    final paint = Paint()
      ..color = _base.withValues(alpha: opacity * 0.9)
      ..strokeWidth = 0.6;
    for (var i = 0; i < 3; i++) {
      final x = r.nextDouble() * size.width;
      canvas.drawLine(Offset(x, r.nextDouble() * size.height * 0.4), Offset(x + r.nextDouble() * 4 - 2, size.height * (0.5 + r.nextDouble() * 0.5)), paint);
    }
  }

  @override
  bool shouldRepaint(_GrainPainter old) => old.opacity != opacity || old.light != light || old.seed != seed;
}

/// The colours of what opens over the phrase box: black film and yellow, no mint.
const cinemaTheme = AppTheme(
  isDark: true,
  background: Vintage.filmBlack,
  surface: Color(0xFF1B1813),
  surfaceRaised: Color(0xFF2A251C),
  stroke: Color(0xFF463E2E),
  textPrimary: Color(0xFFF1EADB),
  textSecondary: Color(0xFFC2B79F),
  textTertiary: Color(0xFF968B75),
  disabled: Color(0xFF4F4839),
  accent: Vintage.subYellow,
  onAccent: Vintage.filmBlack,
  brand: Vintage.subYellow,
  brandInk: Vintage.subYellow,
  marker: Color(0xFF3A3115),
  gold: Color(0xFFE3B341),
);

/// A bottom sheet in [cinemaTheme].
Future<T?> showCinemaSheet<T>(BuildContext context, WidgetBuilder builder) => showModalBottomSheet<T>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: cinemaTheme.background,
  builder: (_) => AppThemeScope(
    theme: cinemaTheme,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 32,
          height: 4,
          margin: const EdgeInsets.symmetric(vertical: 18),
          decoration: BoxDecoration(color: Vintage.subYellowDim, borderRadius: BorderRadius.circular(2)),
        ),
        Flexible(child: Builder(builder: builder)),
      ],
    ),
  ),
);

/// Soft dark corners.
class Vignette extends StatelessWidget {
  final double strength;
  const Vignette({super.key, this.strength = 0.55});
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          radius: 0.95,
          colors: [
            Colors.transparent,
            Colors.black.withValues(alpha: strength),
          ],
          stops: const [0.55, 1],
        ),
      ),
    ),
  );
}

/// A strip of sprocket holes (top/bottom edge of a film frame or a reel label).
class Sprockets extends StatelessWidget {
  final double height;
  final Color color;
  const Sprockets({super.key, this.height = 12, this.color = Vintage.filmEdge});
  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: CustomPaint(painter: _SprocketPainter(color), size: Size.infinite),
  );
}

class _SprocketPainter extends CustomPainter {
  final Color color;
  _SprocketPainter(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = color);
    final hole = Paint()..color = const Color(0xFF3B3226);
    final h = size.height * 0.46, w = h * 1.35;
    for (double x = 6; x < size.width - w; x += w * 2.4) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, (size.height - h) / 2, w, h), const Radius.circular(1.5)), hole);
    }
  }

  @override
  bool shouldRepaint(_SprocketPainter old) => old.color != color;
}

/// Masking tape piece (semi-transparent, torn ends drawn as zigzag).
class Tape extends StatelessWidget {
  final double width, angle;
  const Tape({super.key, this.width = 54, this.angle = -0.12});
  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: angle,
    child: CustomPaint(size: Size(width, 16), painter: const _TapePainter()),
  );
}

class _TapePainter extends CustomPainter {
  final Color color;
  const _TapePainter([this.color = const Color(0xB3EFE2B8)]);
  @override
  void paint(Canvas canvas, Size s) {
    final p = Path()..moveTo(0, 0);
    for (double y = 0; y <= s.height; y += 4) {
      p.lineTo(y % 8 == 0 ? 0 : 2, y);
    }
    p.lineTo(s.width, s.height);
    for (double y = s.height; y >= 0; y -= 4) {
      p.lineTo(s.width - (y % 8 == 0 ? 0 : 2), y);
    }
    p.close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_TapePainter old) => old.color != color;
}

/// Real-subtitle text: a 1.2px black outline drawn under the fill, plus a soft drop shadow
/// (spec 08 §2-1). Two Text layers, no shader.
class SubtitleText extends StatelessWidget {
  final String text;
  final double size;
  final FontWeight weight;
  final Color color;
  final int? maxLines;
  final double outline;

  /// Lines of about the same length, so that no single word is left on the last one.
  final bool balance;
  const SubtitleText(this.text, {super.key, this.balance = false, this.size = 17, this.weight = FontWeight.w800, this.color = Vintage.subYellow, this.maxLines, this.outline = 1.2});

  @override
  Widget build(BuildContext context) {
    TextStyle base() => TextStyle(fontFamily: Vintage.subtitleFont, fontFamilyFallback: Vintage.fallback, fontSize: size, fontWeight: weight, height: 1.32, letterSpacing: -0.1);
    final overflow = maxLines == null ? null : TextOverflow.ellipsis;
    final words = _words(base, overflow);
    if (!balance) return words;
    return LayoutBuilder(
      builder: (context, box) {
        if (!box.hasBoundedWidth) return words;
        final painter = TextPainter(
          text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(base())),
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: box.maxWidth);
        final lines = painter.computeLineMetrics().length;
        var low = box.maxWidth / 2, high = box.maxWidth;
        while (lines > 1 && high - low > 2) {
          final mid = (low + high) / 2;
          painter.layout(maxWidth: mid);
          painter.computeLineMetrics().length > lines ? low = mid : high = mid;
        }
        painter.dispose();
        return SizedBox(width: high, child: words);
      },
    );
  }

  Widget _words(TextStyle Function() base, TextOverflow? overflow) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Text(
          text,
          textAlign: TextAlign.center,
          maxLines: maxLines,
          overflow: overflow,
          style: base().copyWith(
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = outline * 2
              ..strokeJoin = StrokeJoin.round
              ..color = Colors.black,
            shadows: [Shadow(color: Colors.black.withValues(alpha: 0.8), offset: const Offset(0, 1), blurRadius: 2)],
          ),
        ),
        Text(
          text,
          textAlign: TextAlign.center,
          maxLines: maxLines,
          overflow: overflow,
          style: base().copyWith(color: color),
        ),
      ],
    );
  }
}

/// Masking tape with an optional label (mustard rack label = spec 08 §3-2).
class LabelTape extends StatelessWidget {
  final Widget? child;
  final Color color;
  final double angle;
  final EdgeInsets padding;
  const LabelTape({super.key, this.child, this.color = Vintage.mustard, this.angle = -0.02, this.padding = const EdgeInsets.fromLTRB(14, 6, 14, 6)});
  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: angle,
    child: CustomPaint(
      painter: _TapePainter(color.withValues(alpha: 0.92)),
      child: Padding(padding: padding, child: child),
    ),
  );
}
