import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../core/racks.dart';
import '../components.dart' show keepWords;
import '../vintage/graded_cover.dart';
import '../vintage/vintage.dart';
import 'gallery_styles.dart';

// The gallery as a record shop's digging rack (QA #140, spec 08 §3): one record leans at the front,
// facing you, the rest stand behind it as thin edges. These widgets take plain data, not the model.

/// A conquered song in a rack.
class RackRecord {
  final GalleryEntry entry;

  /// The saved line on the sticky note, and what it means for someone who cannot read it yet.
  final String? quote, quoteTranslation;

  /// How a Korean title sounds, where the app is not in Korean.
  final String? titleRomanized;

  /// The newest record of all.
  final bool isNew;
  const RackRecord(this.entry, {this.quote, this.quoteTranslation, this.titleRomanized, this.isNew = false});

  String get no => entry.number.toString().padLeft(2, '0');
}

class RackInfo {
  final String name;
  final int used;
  const RackInfo(this.name, this.used);
}

/// Paper by day, the shop at night in the dark theme.
class ShopTone {
  final Color page, card, text, soft;
  final bool night;
  const ShopTone._(this.page, this.card, this.text, this.soft, this.night);
  static const day = ShopTone._(Vintage.paper, Color(0xFFF6EDD6), Vintage.ink, Vintage.inkSoft, false);
  static const nightShop = ShopTone._(Vintage.nightPaper, Vintage.nightCard, Color(0xFFE9DFC6), Color(0xFFA99C80), true);
  static ShopTone of(BuildContext context) => context.theme.isDark ? nightShop : day;
}

/// Page background: paper + grain; at night a warm lamp glow from the top.
class ShopPage extends StatelessWidget {
  final ShopTone tone;
  final Widget child;
  const ShopPage({super.key, required this.tone, required this.child});
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: tone.page,
    child: Stack(
      children: [
        Positioned.fill(
          child: Grain(opacity: tone.night ? 0.06 : 0.14, light: tone.night, seed: 21),
        ),
        if (tone.night)
          const Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(center: Alignment(0, -1.1), radius: 1.2, colors: [Color(0x26F3D04A), Color(0x00F3D04A)]),
                ),
              ),
            ),
          ),
        child,
      ],
    ),
  );
}

/// "VINYLO RECORDS" on the wall, how much there is, and the ways to look at and show all of it.
class RecordsSign extends StatelessWidget {
  final ShopTone tone;
  final int records, racks;

  /// 10, 25 or 50 records: a platinum disc hangs next to the sign.
  final int? milestone;

  /// Null leaves the button out.
  final VoidCallback? onShare, onMilestone, onIndex;
  const RecordsSign({super.key, required this.tone, required this.records, required this.racks, this.milestone, this.onShare, this.onMilestone, this.onIndex});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(child: FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: ShopName(color: tone.night ? Vintage.subYellow : Vintage.burgundy))),
                  if (milestone != null)
                    Semantics(
                      container: true,
                      button: true,
                      label: tr('LP {0}장 달성', [milestone!]),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: onMilestone,
                        child: Padding(padding: const EdgeInsets.fromLTRB(10, 2, 8, 6), child: PlatinumFrame(count: milestone!)),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'est. 2026 · $records ${records == 1 ? 'record' : 'records'} · $racks ${racks == 1 ? 'crate' : 'crates'}',
                style: TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontSize: 11, color: tone.soft),
              ),
            ],
          ),
        ),
        if (onIndex != null)
          IconButton(
            onPressed: onIndex,
            tooltip: tr('전체 보기'),
            icon: Icon(Icons.grid_view_rounded, size: 21, color: tone.text),
          ),
        if (onShare != null)
          IconButton(
            onPressed: onShare,
            tooltip: tr('자랑하기'),
            icon: Icon(Icons.ios_share_rounded, size: 21, color: tone.text),
          ),
      ],
    ),
  );
}

/// The shop's name, underlined.
class ShopName extends StatelessWidget {
  final Color color;
  final double size;
  const ShopName({super.key, this.color = Vintage.burgundy, this.size = 22});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.only(bottom: 2),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: color, width: 2)),
    ),
    child: Text(
      'VINYLO RECORDS',
      style: TextStyle(fontFamily: Vintage.serif, fontFamilyFallback: Vintage.fallback, fontWeight: FontWeight.w700, fontSize: size, letterSpacing: 1.5, color: color),
    ),
  );
}

/// A small platinum disc in a frame, like a sales award on a shop wall.
class PlatinumFrame extends StatelessWidget {
  final int count;
  const PlatinumFrame({super.key, required this.count});
  @override
  Widget build(BuildContext context) => Container(
    width: 28,
    height: 34,
    padding: const EdgeInsets.fromLTRB(3, 3, 3, 2),
    decoration: BoxDecoration(
      color: const Color(0xFF2A2621),
      borderRadius: BorderRadius.circular(1.5),
      boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 2, offset: Offset(0, 1))],
    ),
    child: MediaQuery.withNoTextScaling(
      child: Column(
        children: [
          const PlatinumDisc(),
          const Spacer(),
          Text(
            '$count',
            style: const TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontSize: 7, height: 1, color: Color(0xFFE6E6E6)),
          ),
        ],
      ),
    ),
  );
}

class PlatinumDisc extends StatelessWidget {
  const PlatinumDisc({super.key});
  @override
  Widget build(BuildContext context) => Container(
    width: 20,
    height: 20,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      gradient: SweepGradient(colors: [Color(0xFF9DA3A8), Color(0xFFF2F4F5), Color(0xFFB4BABF), Color(0xFFFFFFFF), Color(0xFF9DA3A8)]),
    ),
    child: Container(
      width: 6,
      height: 6,
      alignment: Alignment.center,
      decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF6F767C)),
      child: Container(
        width: 1,
        height: 1,
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF2A2621)),
      ),
    ),
  );
}

/// The rack: an iron X-frame the records lean in. The front one faces you, its gold disc a third out
/// of the sleeve; the others show only their edges, in their covers' colours.
///
/// [turn] is where the digging is: at 1.0 the second record is at the front, at 0.5 the first is
/// falling forward while the second opens up behind it. It goes round, like a bin.
class RackStage extends StatelessWidget {
  final List<RackRecord> records;
  final Animation<double> turn;
  final ShopTone tone;
  final double coverSize;

  /// The front record's disc slides further out.
  final bool discOut;

  /// The front record falls into the rack, once.
  final bool dropping;
  final VoidCallback? onDropped, onCover;

  /// An edge was tapped: how many records further it is.
  final ValueChanged<int>? onEdge;

  /// On an empty rack.
  final Widget? note;
  const RackStage({
    super.key,
    required this.records,
    this.turn = const AlwaysStoppedAnimation(0),
    required this.tone,
    this.coverSize = 240,
    this.discOut = false,
    this.dropping = false,
    this.onDropped,
    this.onCover,
    this.onEdge,
    this.note,
  });

  static const _base = 14.0, _left = 22.0, _pitch = 10.0, _lean = 18 * pi / 180;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final n = records.length;
      final w = box.maxWidth;
      final s = min(coverSize, w * 0.74);
      final height = s * 1.36 + _base, baseY = height - _base;
      final firstEdge = _left + s + 4;
      final edges = min(max(n - 1, 0), max(0, ((w - 30 - firstEdge) / _pitch).floor() + 1));
      final rightX = min(w - 12, firstEdge + max(edges - 1, 0) * _pitch + 34);
      // Built once for this layout: a flip only moves them.
      final faces = [
        for (final r in records)
          RepaintBoundary(
            key: ValueKey(r.entry.songID),
            child: _RecordFace(record: r, size: s, left: _left, top: baseY - s, discOut: discOut, onCover: onCover),
          ),
      ];
      final colors = [for (final r in records) _edgeColor(r.entry)];
      return SizedBox(
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(child: CustomPaint(painter: _CradlePainter(baseY: baseY, rightX: rightX, night: tone.night))),
            if (n > 0)
              Positioned.fill(
                child: GestureDetector(
                  onTapUp: (d) {
                    // Which edge is at this height: they lean.
                    final x = d.localPosition.dx + (baseY - d.localPosition.dy) * tan(_lean);
                    final i = ((x - firstEdge) / _pitch).floor();
                    if (i >= 0 && i < edges) onEdge?.call(i + 1);
                  },
                  child: CustomPaint(
                    painter: _EdgesPainter(colors: colors, turn: turn, visible: edges, firstX: firstEdge, baseY: baseY, height: s * 0.9),
                  ),
                ),
              ),
            if (n > 0)
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: turn,
                  builder: (context, _) {
                    final base = turn.value.floor();
                    final f = turn.value - base;
                    Widget place(int i, Matrix4 m, {bool drops = false}) => Positioned.fill(
                      key: ValueKey(i),
                      child: Transform(transform: m, child: drops ? DropIn(onEnd: onDropped, child: faces[i]) : faces[i]),
                    );
                    // Turning about the corner the record stands on.
                    Matrix4 pose(double x, double angle, double sx, double sy) => Matrix4.translationValues(x, baseY, 0)
                      ..rotateZ(angle)
                      ..scaleByDouble(sx, sy, 1, 1)
                      ..translateByDouble(-_left, -baseY, 0, 1);
                    const rest = -4 * pi / 180;
                    final open = Curves.easeOut.transform(f);
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        if (f > 0.001 && n > 1)
                          place((base + 1) % n, pose(firstEdge + (_left - firstEdge) * open, -_lean + (rest + _lean) * open, 0.04 + 0.96 * open, 0.9 + 0.1 * open)),
                        place(base % n, pose(_left - f * (s * 1.35 + _left), rest - f * 0.9, 1, 1), drops: dropping),
                      ],
                    );
                  },
                ),
              ),
            // The rail, in front of everything.
            Positioned(left: 0, width: rightX + 12, top: baseY - 2, height: _base + 2, child: IgnorePointer(child: CustomPaint(painter: _RailPainter(tone.night)))),
            if (n == 0 && note != null) Positioned(left: _left + s * 0.35, top: baseY - s * 0.75, child: note!),
          ],
        ),
      );
    },
  );

  static Color _edgeColor(GalleryEntry e) {
    if (e.dusty) return const Color(0xFF8E8A82);
    final hsl = HSLColor.fromColor(e.tone);
    return hsl.withSaturation(min(hsl.saturation, 0.42)).withLightness(0.34).toColor();
  }
}

/// Falls into its place once, then calls [onEnd].
class DropIn extends StatelessWidget {
  final VoidCallback? onEnd;
  final Widget child;
  const DropIn({super.key, this.onEnd, required this.child});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 600),
    onEnd: onEnd,
    builder: (_, v, child) => Transform.translate(offset: Offset(0, -240 * (1 - Curves.bounceOut.transform(v))), child: child),
    child: child,
  );
}

/// A record facing you: the disc, the sleeve over it, and its sticky note.
class _RecordFace extends StatelessWidget {
  final RackRecord record;
  final double size, left, top;
  final bool discOut;
  final VoidCallback? onCover;
  const _RecordFace({required this.record, required this.size, required this.left, required this.top, required this.discOut, this.onCover});

  @override
  Widget build(BuildContext context) {
    final e = record.entry;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        AnimatedPositioned(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
          left: left + size * 0.08,
          top: top - size / 3 - (discOut ? size * 0.25 : 0),
          width: size * 0.84,
          height: size * 0.84,
          child: GoldDisc(e),
        ),
        Positioned(
          left: left,
          top: top,
          width: size,
          height: size,
          child: Semantics(
            button: true,
            label: '${e.title}, ${e.artist}',
            child: GestureDetector(
              onTap: onCover,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  boxShadow: [BoxShadow(color: const Color(0xFF2A1A05).withValues(alpha: 0.35), blurRadius: 8, offset: const Offset(3, 3))],
                ),
                child: Sleeve(e),
              ),
            ),
          ),
        ),
        Positioned(
          left: left + size * 0.62,
          top: top - size * 0.14,
          child: GestureDetector(
            onTap: onCover,
            child: StickyNote(record: record),
          ),
        ),
      ],
    );
  }
}

/// The printed sleeve: the cover a little faded, or grey and dusty when left alone for long.
class Sleeve extends StatelessWidget {
  final GalleryEntry entry;
  const Sleeve(this.entry, {super.key});
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      GradedCover(path: entry.coverPath, seed: entry.songID, label: entry.title, grade: entry.dusty ? CoverGrade.dusty : CoverGrade.print),
      const Grain(opacity: 0.07, seed: 5),
      if (entry.dusty) const Dust(),
      DecoratedBox(
        decoration: BoxDecoration(border: Border.all(color: Colors.black.withValues(alpha: 0.12))),
      ),
    ],
  );
}

/// The records behind the front one, leaning left on each other: a cover-coloured edge each, with the
/// lip of its paper sleeve. They move up as the front one leaves.
class _EdgesPainter extends CustomPainter {
  final List<Color> colors;
  final Animation<double> turn;
  final int visible;
  final double firstX, baseY, height;
  _EdgesPainter({required this.colors, required this.turn, required this.visible, required this.firstX, required this.baseY, required this.height}) : super(repaint: turn);

  @override
  void paint(Canvas canvas, Size size) {
    final n = colors.length;
    final base = turn.value.floor();
    final f = turn.value - base;
    const t = 9.0;
    // The furthest first, so that the nearer ones lie over those leaning on them. The first edge
    // turns into the next front record; the old front one joins at the end.
    for (var i = visible; i >= 0; i--) {
      if (i == visible && (f == 0 || n < 2)) continue;
      if (i == 0 && f > 0) continue;
      final b = firstX + (i - f) * RackStage._pitch;
      final h = i == visible ? height * f : height;
      final dx = sin(RackStage._lean) * h, dy = cos(RackStage._lean) * h;
      final path = Path()
        ..moveTo(b, baseY)
        ..lineTo(b + t, baseY)
        ..lineTo(b + t - dx, baseY - dy)
        ..lineTo(b - dx, baseY - dy)
        ..close();
      canvas.drawPath(path.shift(const Offset(-1.2, 0)), Paint()..color = const Color(0x59000000));
      canvas.drawPath(path, Paint()..color = colors[(base + 1 + i) % n]);
      canvas.drawLine(
        Offset(b + t - 1, baseY),
        Offset(b + t - 1 - dx, baseY - dy),
        Paint()
          ..color = const Color(0x8CEFE3C4)
          ..strokeWidth = 1.4,
      );
      canvas.drawLine(
        Offset(b - dx, baseY - dy),
        Offset(b + t - dx, baseY - dy),
        Paint()
          ..color = const Color(0x40FFFFFF)
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(_EdgesPainter old) => old.colors != colors || old.firstX != firstX || old.baseY != baseY || old.visible != visible || old.turn != turn;
}

/// Black iron X legs at both ends of the cradle + the back bar the records lean towards.
class _CradlePainter extends CustomPainter {
  final double baseY, rightX;
  final bool night;
  _CradlePainter({required this.baseY, required this.rightX, required this.night});
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      // At night the iron is lit: black sinks into the dark.
      ..color = night ? const Color(0xFF8C867B) : Vintage.rackBlack
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    final top = baseY - 120;
    void x(double cx) {
      canvas.drawLine(Offset(cx - 16, top), Offset(cx + 16, baseY + 12), p);
      canvas.drawLine(Offset(cx + 16, top), Offset(cx - 16, baseY + 12), p);
    }

    x(14);
    x(rightX - 16);
    canvas.drawLine(Offset(4, top + 6), Offset(rightX, top + 6), p..strokeWidth = 2.4);
  }

  @override
  bool shouldRepaint(_CradlePainter old) => old.baseY != baseY || old.rightX != rightX || old.night != night;
}

/// Under the rack: which record is at the front.
class RecordCaption extends StatelessWidget {
  final RackRecord record;
  final ShopTone tone;

  /// Its place in the rack, "08 / 08"; null hides it.
  final (int, int)? position;
  const RecordCaption({super.key, required this.record, required this.tone, this.position});

  @override
  Widget build(BuildContext context) {
    final e = record.entry;
    String two(int v) => v.toString().padLeft(2, '0');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                e.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontFamily: Vintage.serif, fontFamilyFallback: Vintage.fallback, fontWeight: FontWeight.w700, fontSize: 20, color: tone.text),
              ),
            ),
            if (position case (final at, final of)) ...[
              const SizedBox(width: 10),
              Text(
                '${two(at)} / ${two(of)}',
                style: TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontWeight: FontWeight.w700, fontSize: 12, color: tone.soft),
              ),
            ],
          ],
        ),
        if (record.titleRomanized != null)
          Text(
            record.titleRomanized!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontSize: 11.5, color: tone.soft),
          ),
        const SizedBox(height: 3),
        Text(
          '${e.artist} · No.${record.no} · ${e.dusty ? 'Dusty' : 'Mastered'}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontSize: 11, color: tone.soft),
        ),
      ],
    );
  }
}

class ShopButton extends StatelessWidget {
  final String label;
  final bool filled;
  final ShopTone tone;
  final VoidCallback? onTap;
  const ShopButton({super.key, required this.label, this.filled = false, required this.tone, this.onTap});
  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontWeight: FontWeight.w700, fontSize: 14);
    const shape = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(4)));
    const pad = EdgeInsets.symmetric(horizontal: 16, vertical: 11);
    return filled
        ? FilledButton(
            onPressed: onTap,
            style: FilledButton.styleFrom(
              backgroundColor: tone.night ? Vintage.subYellow : Vintage.burgundy,
              foregroundColor: tone.night ? Vintage.filmBlack : Vintage.paper,
              shape: shape,
              padding: pad,
              minimumSize: const Size(0, 44),
            ),
            child: Text(label, textAlign: TextAlign.center, style: style),
          )
        : OutlinedButton(
            onPressed: onTap,
            style: OutlinedButton.styleFrom(
              foregroundColor: tone.text,
              side: BorderSide(color: tone.text.withValues(alpha: 0.7)),
              shape: shape,
              padding: pad,
              minimumSize: const Size(0, 44),
            ),
            child: Text(label, textAlign: TextAlign.center, style: style),
          );
  }
}

/// Dust specks on a record left 14+ days without review.
class Dust extends StatelessWidget {
  const Dust({super.key});
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(painter: _DustPainter(), size: Size.infinite),
  );
}

class _DustPainter extends CustomPainter {
  static const _size = 240.0;
  static final _specks = bakePainting(const Size.square(_size), (canvas) {
    final r = Random(9);
    final p = Paint();
    canvas.drawColor(const Color(0x26E8DCC0), BlendMode.srcOver);
    for (var i = 0; i < 160; i++) {
      p.color = const Color(0xFFF1E9D6).withValues(alpha: 0.25 + r.nextDouble() * 0.5);
      canvas.drawCircle(Offset(r.nextDouble() * _size, r.nextDouble() * _size), 0.4 + r.nextDouble() * 1.3, p);
    }
    p
      ..color = const Color(0x66F1E9D6)
      ..strokeWidth = 0.7;
    for (var i = 0; i < 5; i++) {
      final o = Offset(r.nextDouble() * _size, r.nextDouble() * _size);
      canvas.drawLine(o, o + Offset(6 + r.nextDouble() * 10, r.nextDouble() * 3), p);
    }
  });

  @override
  void paint(Canvas canvas, Size s) => paintImage(canvas: canvas, rect: Offset.zero & s, image: _specks, fit: BoxFit.fill);

  @override
  bool shouldRepaint(_DustPainter old) => false;
}

/// The yellow note on a record: when it was conquered and the line picked for it, in handwriting.
class StickyNote extends StatelessWidget {
  final RackRecord record;
  const StickyNote({super.key, required this.record});

  @override
  Widget build(BuildContext context) {
    final e = record.entry;
    return StickyPaper(
      isNew: record.isNew,
      lines: e.dusty
          ? [(tr('먼지 쌓였어요'), 22, Vintage.burgundy, 2), (tr('복습하면 다시 반짝'), 18, Vintage.ink, 2)]
          : [
              (tr('{0} 정복!', ['${e.conqueredAt.month}.${e.conqueredAt.day}']), 23, Vintage.burgundy, 1),
              if (record.quote != null) (record.quote!, 18, Vintage.ink, record.quoteTranslation == null ? 3 : 2),
              if (record.quoteTranslation != null) (record.quoteTranslation!, 17, Vintage.inkSoft, 2),
            ],
    );
  }
}

/// A sticky note with handwritten lines: text, size, colour, the most lines it takes.
class StickyPaper extends StatelessWidget {
  final List<(String, double, Color, int)> lines;
  final double width;
  final bool isNew;
  const StickyPaper({super.key, required this.lines, this.width = 118, this.isNew = false});

  static Widget _line(String text, double size, Color color, int most) {
    final line = Text(
      keepWords(text),
      maxLines: most,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontFamily: Vintage.hand, fontFamilyFallback: Vintage.fallback, letterSpacing: 0, fontSize: size, height: 1.08, color: color),
    );
    // A line that must stay one line gets smaller rather than cut.
    return most == 1 ? FittedBox(fit: BoxFit.scaleDown, child: line) : line;
  }

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: -4 * pi / 180,
    // Handwriting on paper of a fixed size.
    child: MediaQuery.withNoTextScaling(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: width,
            constraints: BoxConstraints(minHeight: width * 0.8),
            padding: const EdgeInsets.fromLTRB(10, 11, 8, 12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFEBD16A), Vintage.stickyYellow],
                stops: [0.08, 0.1],
              ),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 5, offset: const Offset(1, 4))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (text, size, color, most) in lines)
                  _line(text, size, color, most),
              ],
            ),
          ),
          if (isNew)
            Positioned(
              right: -8,
              top: -10,
              child: Transform.rotate(
                angle: 0.25,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  color: Vintage.burgundy,
                  child: const Text(
                    'NEW',
                    style: TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontWeight: FontWeight.w700, fontSize: 11, color: Vintage.paper),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// The rack's name on tape (tap: the racks), a new rack when it is nearly full, and how far the next is.
class RackFooter extends StatelessWidget {
  final RackInfo rack;
  final ShopTone tone;
  final VoidCallback? onLabel, onNewRack;
  const RackFooter({super.key, required this.rack, required this.tone, this.onLabel, this.onNewRack});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 8,
        children: [
          Semantics(
            container: true,
            button: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onLabel,
              child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: RackTape(rack, more: onLabel != null)),
            ),
          ),
          if (onNewRack != null)
            OutlinedButton(
              onPressed: onNewRack,
              style: OutlinedButton.styleFrom(
                foregroundColor: tone.text,
                side: BorderSide(color: tone.text.withValues(alpha: 0.55)),
                shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(3))),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                minimumSize: const Size(0, 40),
              ),
              child: Text(tr('+ 새 랙'), style: TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontWeight: FontWeight.w700, fontSize: 12.5)),
            ),
        ],
      ),
      const SizedBox(height: 8),
      RackProgress(rack: rack, tone: tone),
    ],
  );
}

/// "STUDY MIX  8/10" on mustard tape.
class RackTape extends StatelessWidget {
  final RackInfo rack;
  final bool more;
  const RackTape(this.rack, {super.key, this.more = false});
  @override
  Widget build(BuildContext context) => LabelTape(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            rack.name.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontWeight: FontWeight.w700, fontSize: 13, color: Vintage.ink),
          ),
        ),
        Text(
          '  ${rack.used}/${Racks.size}',
          style: const TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontWeight: FontWeight.w700, fontSize: 13, color: Vintage.ink),
        ),
        if (more) const Icon(Icons.chevron_right_rounded, size: 18, color: Vintage.ink),
      ],
    ),
  );
}

class _RailPainter extends CustomPainter {
  final bool night;
  const _RailPainter(this.night);
  @override
  void paint(Canvas canvas, Size s) {
    final r = RRect.fromRectAndRadius(Rect.fromLTWH(2, 4, s.width - 4, s.height - 6), const Radius.circular(2));
    canvas.drawRRect(r.shift(const Offset(0, 2)), Paint()..color = Colors.black.withValues(alpha: 0.18));
    canvas.drawRRect(r, Paint()..color = night ? const Color(0xFF5A5348) : Vintage.rackBlack);
    canvas.drawLine(
      Offset(6, 6),
      Offset(s.width - 6, 6),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.12)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_RailPainter old) => old.night != night;
}

/// "▬▬▬▬▬▬▬▬░░  다음 랙까지 2장".
class RackProgress extends StatelessWidget {
  final RackInfo rack;
  final ShopTone tone;
  const RackProgress({super.key, required this.rack, required this.tone});
  @override
  Widget build(BuildContext context) {
    final left = Racks.size - rack.used;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 6,
      children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < Racks.size; i++)
            Container(width: 14, height: 6, margin: const EdgeInsets.only(right: 3), color: i < rack.used ? Vintage.mustard : tone.text.withValues(alpha: 0.14)),
        ]),
        Text(
          left > 0 ? tr('다음 랙까지 {0}장', [left]) : tr('랙이 꽉 찼어요'),
          style: TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontSize: 12, fontWeight: FontWeight.w600, color: tone.soft),
        ),
      ],
    );
  }
}

/// "‹ 넘겨서 디깅 ›", shown once while the front record sways.
class SwipeHint extends StatelessWidget {
  final ShopTone tone;
  const SwipeHint({super.key, required this.tone});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    decoration: BoxDecoration(color: tone.text.withValues(alpha: 0.82), borderRadius: BorderRadius.circular(20)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.chevron_left_rounded, size: 18, color: tone.page),
        Text(
          tr('넘겨서 디깅'),
          style: TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontWeight: FontWeight.w700, fontSize: 12.5, color: tone.page),
        ),
        Icon(Icons.chevron_right_rounded, size: 18, color: tone.page),
      ],
    ),
  );
}
