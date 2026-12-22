import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../covers.dart';
import '../phrase/caption_widgets.dart' show DateDivider;

// The gallery's two looks over the same data (QA #140): the conquered songs in the order they were
// conquered, as records on a shelf or as stages on a map. The widgets take [GalleryEntry] lists,
// not the model.

class GalleryEntry {
  final String songID, title, artist;
  final DateTime conqueredAt;

  /// 1 for the first song conquered.
  final int number;

  /// Stored cover; null draws the generated cover.
  final Widget? cover;

  /// The cover's colour, on the spine.
  final Color tone;
  final int savedLines;

  /// Days since it was conquered or last reviewed.
  final int restedDays;

  const GalleryEntry({
    required this.songID,
    required this.title,
    required this.artist,
    required this.conqueredAt,
    required this.number,
    this.cover,
    required this.tone,
    this.savedLines = 0,
    this.restedDays = 0,
  });

  /// Not reviewed for two weeks: it fades until the next review.
  bool get faded => restedDays >= 14;

  Widget coverWidget({double radius = 2, bool plain = false}) {
    final c = cover ?? GeneratedCover(seed: songID, label: title, radius: radius);
    return faded && !plain ? ColorFiltered(colorFilter: _dusty, child: c) : c;
  }
}

/// Most of the colour gone and a little lighter, like a sleeve left in the sun.
const _dusty = ColorFilter.matrix([
  0.20, 0.47, 0.05, 0, 58, //
  0.16, 0.50, 0.05, 0, 54, //
  0.15, 0.46, 0.06, 0, 46, //
  0, 0, 0, 1, 0,
]);

const _gold = Color(0xFFE3B341);
const _ink = Color(0xFF26231F);

String galleryDate(DateTime d) => I18n.lang == 'en'
    ? '${DateDivider.monthName(d.month).substring(0, 3)} ${d.day}, ${d.year}'
    : '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

/// A record just hung: it drops into its place once.
class HangIn extends StatelessWidget {
  final bool on;
  final VoidCallback? onEnd;
  final Widget child;
  const HangIn({super.key, required this.on, this.onEnd, required this.child});

  @override
  Widget build(BuildContext context) {
    if (!on || MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 900),
      onEnd: onEnd,
      builder: (_, v, child) => Opacity(
        opacity: (v * 4).clamp(0, 1),
        child: Transform.translate(offset: Offset(0, -90 * (1 - Curves.bounceOut.transform(v))), child: child),
      ),
      child: child,
    );
  }
}

// ═════════════════════════ LP shelf ═════════════════════════

/// The colours of the room with the shelves, by day and by night.
class ShelfPalette {
  final Color wall, line, woodLight, wood, woodDark, ink, inkSoft;
  const ShelfPalette._(this.wall, this.line, this.woodLight, this.wood, this.woodDark, this.ink, this.inkSoft);

  static const day = ShelfPalette._(
      Color(0xFFEFE8DC), Color(0xFFE4DBCB), Color(0xFFB07A52), Color(0xFF8A5A3B), Color(0xFF5E3B26), Color(0xFF2B231C), Color(0xFF756A5D));
  static const night = ShelfPalette._(
      Color(0xFF241E19), Color(0xFF332A23), Color(0xFF7E5639), Color(0xFF5F3E29), Color(0xFF3B2619), Color(0xFFF1E8DA), Color(0xFFA99C8C));

  static ShelfPalette of(BuildContext context) => context.theme.isDark ? night : day;
}

/// Shelves of ten records, the one being filled on top. The spines show the covers' colours; the
/// newest record of each shelf faces out.
class ShelfGallery extends StatelessWidget {
  final List<GalleryEntry> entries;
  final void Function(GalleryEntry)? onTap;
  final ShelfPalette palette;

  /// The song that has just been hung.
  final String? arrival;
  final VoidCallback? onArrived;

  /// How many shelves at most, from the newest; null for all.
  final int? limit;
  static const perShelf = 10;

  const ShelfGallery({super.key, required this.entries, required this.palette, this.onTap, this.arrival, this.onArrived, this.limit});

  static int shelves(int lps) => max(1, (lps / perShelf).ceil());

  @override
  Widget build(BuildContext context) {
    final n = shelves(entries.length);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var s = n - 1; s >= max(0, n - (limit ?? n)); s--) ...[
        _ShelfRow(
          index: s,
          entries: entries.skip(s * perShelf).take(perShelf).toList(),
          newest: entries.lastOrNull,
          palette: palette,
          onTap: onTap,
          arrival: arrival,
          onArrived: onArrived,
        ),
        const SizedBox(height: 28),
      ],
    ]);
  }
}

class _ShelfRow extends StatelessWidget {
  final int index;
  final List<GalleryEntry> entries;
  final GalleryEntry? newest;
  final ShelfPalette palette;
  final void Function(GalleryEntry)? onTap;
  final String? arrival;
  final VoidCallback? onArrived;
  const _ShelfRow({required this.index, required this.entries, required this.newest, required this.palette, this.onTap, this.arrival, this.onArrived});

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final faceOut = entries.lastOrNull;
    final small = TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.inkSoft);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Row(children: [
          Text(tr('선반 {0}', [index + 1]), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: p.ink)),
          const SizedBox(width: 8),
          Text('${entries.length}/${ShelfGallery.perShelf}', style: small),
          const SizedBox(width: 12),
          // What happens after the tenth, said only when it is near.
          Expanded(
            child: Text(
              entries.length == ShelfGallery.perShelf
                  ? tr('가득 찼어요')
                  : entries.length >= 8
                      ? tr('다 차면 새 선반이 생겨요')
                      : '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: small,
            ),
          ),
        ]),
      ),
      SizedBox(
        height: 150,
        child: LayoutBuilder(builder: (context, c) {
          final face = faceOut == null ? 0.0 : min(128.0, c.maxWidth * 0.4);
          final room = c.maxWidth - 8 - (faceOut == null ? 8 : face + 22);
          final slot = min(22.0, room / (ShelfGallery.perShelf - (faceOut == null ? 0 : 1)));
          return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            const SizedBox(width: 8),
            for (final e in entries.take(max(0, entries.length - 1))) _Spine(entry: e, width: slot - 2, onTap: onTap == null ? null : () => onTap!(e)),
            for (var i = entries.length; i < ShelfGallery.perShelf; i++) _emptySlot(slot - 2),
            const Spacer(),
            if (faceOut != null) ...[
              HangIn(
                key: ValueKey('face-${faceOut.songID}'),
                on: faceOut.songID == arrival,
                onEnd: onArrived,
                child: _FaceOut(entry: faceOut, size: face, isNew: faceOut == newest, onTap: onTap == null ? null : () => onTap!(faceOut)),
              ),
              const SizedBox(width: 18),
            ],
          ]);
        }),
      ),
      // The plank.
      Container(
        height: 14,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(2),
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [p.woodLight, p.wood, p.woodDark]),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 6))],
        ),
      ),
    ]);
  }

  Widget _emptySlot(double width) => Container(
        width: width,
        height: 118,
        margin: const EdgeInsets.only(right: 2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(1.5),
          border: Border.all(color: palette.inkSoft.withValues(alpha: 0.35)),
          color: palette.line.withValues(alpha: 0.5),
        ),
      );
}

/// The record facing out of its shelf, half out of the sleeve.
class _FaceOut extends StatelessWidget {
  final GalleryEntry entry;
  final double size;
  final bool isNew;
  final VoidCallback? onTap;
  const _FaceOut({required this.entry, required this.size, required this.isNew, this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: _label(entry),
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onTap,
          child: Transform.rotate(
            angle: 0.03,
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: size,
              height: size,
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned(right: -14, top: size * 0.05, width: size * 0.9, height: size * 0.9, child: const CustomPaint(painter: MiniRecord())),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 10, offset: Offset(4, 6))]),
                    child: entry.coverWidget(radius: 1),
                  ),
                ),
                if (entry.faded)
                  Positioned(left: 6, top: 6, child: _Tag(tr('복습할 때'), const Color(0xE6FFFFFF)))
                else if (isNew)
                  const Positioned(left: 6, top: 6, child: _Tag('NEW', _gold)),
              ]),
            ),
          ),
        ),
      );
}

String _label(GalleryEntry e) => tr('{0}번째 LP, {1} · {2}', [e.number, e.title, e.artist]);

class _Tag extends StatelessWidget {
  final String text;
  final Color color;
  const _Tag(this.text, this.color);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        child: Text(text,
            textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 0.4, color: _ink)),
      );
}

class _Spine extends StatelessWidget {
  final GalleryEntry entry;
  final double width;
  final VoidCallback? onTap;
  const _Spine({required this.entry, required this.width, this.onTap});

  static final _hangul = RegExp(r'[\u1100-\u11FF\u3130-\u318F\uAC00-\uD7AF]');

  @override
  Widget build(BuildContext context) {
    final faded = entry.faded;
    final tone = faded ? Color.lerp(HSLColor.fromColor(entry.tone).withSaturation(0.08).toColor(), const Color(0xFFC9C1B4), 0.75)! : entry.tone;
    final style = TextStyle(
        fontSize: 9, height: 1.12, fontWeight: FontWeight.w700, letterSpacing: 0.2, color: tone.computeLuminance() > 0.4 ? _ink : Colors.white);
    final h = 120.0 + (entry.number * 7 % 5) * 5;
    return Semantics(
      button: true,
      label: _label(entry),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: width,
          height: h,
          margin: const EdgeInsets.only(right: 2),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(1.5),
            gradient: LinearGradient(colors: [
              Color.alphaBlend(Colors.black.withValues(alpha: 0.18), tone),
              tone,
              Color.alphaBlend(Colors.white.withValues(alpha: 0.12), tone),
              Color.alphaBlend(Colors.black.withValues(alpha: 0.12), tone),
            ], stops: const [0, 0.25, 0.5, 1]),
          ),
          child: Column(children: [
            const SizedBox(height: 6),
            // Gold band: conquered. A faded one has a clock in its place.
            if (faded) Icon(Icons.history_rounded, size: min(13, width), color: _ink) else Container(height: 2, color: _gold),
            const SizedBox(height: 5),
            Expanded(
              child: _hangul.hasMatch(entry.title)
                  // Hangul stands upright, one letter under another; Latin lies on its side.
                  ? ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.topCenter,
                        maxHeight: double.infinity,
                        child: Text(entry.title.characters.where((c) => c.trim().isNotEmpty).join('\n'),
                            textAlign: TextAlign.center, textScaler: TextScaler.noScaling, style: style),
                      ),
                    )
                  : RotatedBox(
                      quarterTurns: 1,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(entry.title, maxLines: 1, overflow: TextOverflow.ellipsis, textScaler: TextScaler.noScaling, style: style),
                      ),
                    ),
            ),
            const SizedBox(height: 5),
          ]),
        ),
      ),
    );
  }
}

/// A black record with a gold label.
class MiniRecord extends CustomPainter {
  const MiniRecord();
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF111111));
    final g = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = Colors.white.withValues(alpha: 0.12);
    for (var i = 1; i < 5; i++) {
      canvas.drawCircle(c, r * (1 - i * 0.12), g);
    }
    canvas.drawCircle(c, r * 0.32, Paint()..color = _gold);
    canvas.drawCircle(c, r * 0.04, Paint()..color = const Color(0xFF111111));
  }

  @override
  bool shouldRepaint(MiniRecord old) => false;
}

// ═════════════════════════ Stage map ═════════════════════════

/// A zone per ten songs (Notion 생각중: "슈퍼마리오처럼 하나씩 깨가는 느낌").
class StageZone {
  final String name;
  final IconData icon;
  final Color sky, ground, path;
  const StageZone(this.name, this.icon, this.sky, this.ground, this.path);

  /// The last one goes on for as long as there are songs.
  static StageZone at(int index) => _all[min(index, _all.length - 1)];
  String get label => switch (name) { '동네' => tr('동네'), '도시' => tr('도시'), '바다' => tr('바다'), _ => tr('우주') };

  static const _all = [
    StageZone('동네', Icons.home_rounded, Color(0xFFDDF0E4), Color(0xFFBFE3C8), Color(0xFFF7F1E1)),
    StageZone('도시', Icons.location_city_rounded, Color(0xFFDCE6F5), Color(0xFFC3D3EC), Color(0xFFF3F4F7)),
    StageZone('바다', Icons.waves_rounded, Color(0xFFD5EEF2), Color(0xFFAFDCE4), Color(0xFFFFF6E0)),
    StageZone('우주', Icons.public_rounded, Color(0xFF2B2A4A), Color(0xFF3B3963), Color(0xFF5B5890)),
  ];
}

class StageMapGallery extends StatelessWidget {
  final List<GalleryEntry> entries;
  final void Function(GalleryEntry)? onTap;

  /// The next stage: go on with a quiz.
  final VoidCallback? onNext;
  final String? arrival;
  final VoidCallback? onArrived;

  /// On the next stage, so the screen can scroll to it.
  final Key? nextKey;
  static const perZone = 10;
  const StageMapGallery({super.key, required this.entries, this.onTap, this.onNext, this.arrival, this.onArrived, this.nextKey});

  @override
  Widget build(BuildContext context) => Column(children: [
        for (var z = 0; z < entries.length ~/ perZone + 2; z++)
          if (entries.length < z * perZone)
            _LockedZone(index: z, remaining: z * perZone - entries.length)
          else
            _zone(z, entries.skip(z * perZone).take(perZone).toList()),
      ]);

  Widget _zone(int index, List<GalleryEntry> here) {
    final zone = StageZone.at(index);
    final night = zone.sky.computeLuminance() < 0.2;
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      // Further apart than a stage with its number is high, so none covers another.
      const step = 92.0;
      final pts = [for (var i = 0; i < perZone; i++) Offset(w / 2 + sin(i * 0.9 + index + 1.2) * (w * 0.3), 100 + i * step)];
      return Container(
        height: perZone * step + 90,
        margin: const EdgeInsets.only(bottom: 14),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [zone.sky, zone.ground]),
        ),
        child: Stack(children: [
          Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _PathPainter(pts, zone.path)))),
          Positioned(left: 18, right: 18, top: 16, child: _ZoneTitle(index: index, count: '${here.length}/$perZone', color: night ? Colors.white : _ink)),
          for (final (i, p) in pts.indexed)
            Positioned(
              left: p.dx - 30,
              top: p.dy - 30,
              child: i < here.length
                  ? HangIn(
                      key: ValueKey('stage-${here[i].songID}'),
                      on: here[i].songID == arrival,
                      onEnd: onArrived,
                      child: _Node(entry: here[i], flag: i == perZone - 1, onTap: onTap == null ? null : () => onTap!(here[i])),
                    )
                  : _EmptyNode(
                      key: i == here.length ? nextKey : null,
                      n: index * perZone + i + 1,
                      next: i == here.length,
                      night: night,
                      onTap: i == here.length ? onNext : null),
            ),
        ]),
      );
    });
  }
}

class _ZoneTitle extends StatelessWidget {
  final int index;
  final String? count;
  final Color color;
  const _ZoneTitle({required this.index, this.count, required this.color});
  @override
  Widget build(BuildContext context) {
    final zone = StageZone.at(index);
    return Row(children: [
      Icon(zone.icon, size: 22, color: color),
      const SizedBox(width: 8),
      Flexible(
        child: Text(tr('{0}구역 · {1}', [index + 1, zone.label]),
            maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: color)),
      ),
      if (count != null) ...[
        const SizedBox(width: 8),
        Text(count!, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color.withValues(alpha: 0.65))),
      ],
    ]);
  }
}

class _LockedZone extends StatelessWidget {
  final int index, remaining;
  const _LockedZone({required this.index, required this.remaining});

  @override
  Widget build(BuildContext context) {
    final zone = StageZone.at(index);
    final color = zone.sky.computeLuminance() < 0.2 ? Colors.white : _ink;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(colors: [zone.sky, zone.ground]),
      ),
      child: Opacity(
        opacity: 0.75,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _ZoneTitle(index: index, color: color),
          const SizedBox(height: 12),
          Row(children: [
            Icon(Icons.lock_rounded, size: 18, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(tr('{0}곡 더 정복하면 열려요', [remaining]), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color)),
            ),
          ]),
        ]),
      ),
    );
  }
}

class _Node extends StatelessWidget {
  final GalleryEntry entry;
  final bool flag;
  final VoidCallback? onTap;
  const _Node({required this.entry, this.flag = false, this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: _label(entry),
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onTap,
          child: SizedBox(
            width: 60,
            height: 72,
            child: Stack(clipBehavior: Clip.none, children: [
              Container(
                width: 60,
                height: 60,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                      colors: entry.faded ? const [Color(0xFFC9C0B0), Color(0xFF9C9384)] : const [Color(0xFFF3D27A), Color(0xFFC8962E)]),
                  boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 8, offset: Offset(0, 4))],
                ),
                child: ClipOval(child: entry.coverWidget(radius: 0)),
              ),
              Positioned(
                left: 16,
                bottom: 0,
                child: Container(
                  width: 28,
                  height: 18,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: _ink, borderRadius: BorderRadius.circular(9)),
                  child: Text('${entry.number}',
                      textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white)),
                ),
              ),
              if (entry.faded)
                Positioned(
                  left: -4,
                  top: -4,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
                    child: const Icon(Icons.history_rounded, size: 15, color: _ink),
                  ),
                ),
              if (flag) const Positioned(right: -8, top: -12, child: Icon(Icons.flag_rounded, size: 24, color: Color(0xFFE5484D))),
            ]),
          ),
        ),
      );
}

class _EmptyNode extends StatelessWidget {
  final int n;
  final bool next, night;
  final VoidCallback? onTap;
  const _EmptyNode({super.key, required this.n, required this.next, required this.night, this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = night ? Colors.white : _ink;
    final node = Container(
      width: 60,
      height: 60,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: next ? Colors.white : c.withValues(alpha: 0.08),
        border: Border.all(color: c.withValues(alpha: next ? 0.9 : 0.25), width: next ? 2.5 : 1.5),
      ),
      child: next
          ? const Icon(Icons.play_arrow_rounded, size: 28, color: _ink)
          : Text('$n', textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: c.withValues(alpha: 0.4))),
    );
    return next
        ? Semantics(
            button: true,
            label: tr('다음 LP'),
            excludeSemantics: true,
            child: GestureDetector(
              onTap: onTap,
              child: SizedBox(
                width: 60,
                height: 72,
                child: Stack(children: [
                  node,
                  Positioned(
                    left: 16,
                    bottom: 0,
                    child: Container(
                      width: 28,
                      height: 18,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: _ink, borderRadius: BorderRadius.circular(9)),
                      child: Text('$n',
                          textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white)),
                    ),
                  ),
                ]),
              ),
            ))
        : ExcludeSemantics(child: node);
  }
}

class _PathPainter extends CustomPainter {
  final List<Offset> pts;
  final Color color;
  _PathPainter(this.pts, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i], mid = (a.dy + b.dy) / 2;
      path.cubicTo(a.dx, mid, b.dx, mid, b.dx, b.dy);
    }
    path.lineTo(pts.last.dx, size.height + 10);
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 26
          ..strokeCap = StrokeCap.round);
    final dots = Paint()..color = Colors.black.withValues(alpha: 0.08);
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 16) {
        if (m.getTangentForOffset(d) case final t?) canvas.drawCircle(t.position, 2, dots);
      }
    }
  }

  @override
  bool shouldRepaint(_PathPainter old) => old.color != color || old.pts.first != pts.first;
}

// ═════════════════════════ One LP ═════════════════════════

/// The sheet of a record in the gallery: what it is, and reviewing it as the main thing to do.
class GalleryLpSheet extends StatelessWidget {
  final GalleryEntry entry;
  final VoidCallback? onReview, onShare, onLyrics, onCertificate;
  const GalleryLpSheet({super.key, required this.entry, this.onReview, this.onShare, this.onLyrics, this.onCertificate});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    Widget btn(IconData icon, String label, VoidCallback? onTap, {bool primary = false}) => Expanded(
          child: Material(
            color: primary ? t.accent : t.surfaceRaised,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                child: Column(children: [
                  Icon(icon, size: 22, color: primary ? t.onAccent : t.textPrimary),
                  const SizedBox(height: 4),
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: primary ? t.onAccent : t.textPrimary)),
                ]),
              ),
            ),
          ),
        );
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(
        width: 230,
        height: 160,
        child: Stack(children: [
          const Positioned(right: 0, top: 6, width: 148, height: 148, child: CustomPaint(painter: MiniRecord())),
          Positioned(
            left: 8,
            top: 2,
            width: 156,
            height: 156,
            child: DecoratedBox(
              decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x55000000), blurRadius: 18, offset: Offset(0, 8))]),
              child: entry.coverWidget(radius: 4),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: t.gold.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(99)),
        child: Text(tr('No.{0} · 정복', [entry.number]), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: t.gold)),
      ),
      const SizedBox(height: 8),
      Text(entry.title,
          textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: t.textPrimary)),
      const SizedBox(height: 2),
      Text(entry.artist, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: t.textSecondary)),
      const SizedBox(height: 14),
      Wrap(alignment: WrapAlignment.center, spacing: 16, runSpacing: 4, children: [
        _Fact(icon: Icons.emoji_events_outlined, text: galleryDate(entry.conqueredAt)),
        _Fact(icon: Icons.star_outline_rounded, text: tr('저장 문장 {0}', [entry.savedLines])),
      ]),
      if (entry.faded) ...[
        const SizedBox(height: 12),
        Text(tr('{0}일 동안 쉬어서 색이 바랬어요. 복습하면 다시 반짝여요.', [entry.restedDays]),
            textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, height: 1.4, color: t.brandInk)),
      ],
      const SizedBox(height: 20),
      Row(children: [
        if (onReview != null) ...[btn(Icons.replay_rounded, tr('복습 퀴즈'), onReview, primary: true), const SizedBox(width: 8)],
        btn(Icons.lyrics_outlined, tr('가사 보기'), onLyrics),
        const SizedBox(width: 8),
        btn(Icons.ios_share_rounded, tr('자랑하기'), onShare),
      ]),
      const SizedBox(height: 4),
      TextButton.icon(
        onPressed: onCertificate,
        icon: const Icon(Icons.workspace_premium_outlined, size: 18),
        label: Text(tr('정복 증서 보기')),
        style: TextButton.styleFrom(foregroundColor: t.textSecondary),
      ),
    ]);
  }
}

class _Fact extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Fact({required this.icon, required this.text});
  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 15, color: t.textTertiary),
      const SizedBox(width: 4),
      Text(text, style: TextStyle(fontSize: 12.5, color: t.textTertiary)),
    ]);
  }
}

/// The gold record of a song just conquered, its cover as the label.
class GoldLp extends StatelessWidget {
  final GalleryEntry entry;
  final double size;
  const GoldLp({super.key, required this.entry, this.size = 190});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size * 1.16,
        height: size * 1.16,
        child: Stack(alignment: Alignment.center, children: [
          const Positioned.fill(
            child: DecoratedBox(
                decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0x73E3B341), Color(0x00E3B341)]))),
          ),
          SizedBox(width: size, height: size, child: const CustomPaint(painter: _GoldRecord())),
          SizedBox(width: size * 0.36, height: size * 0.36, child: ClipOval(
              // A drawn cover's title would be cut by the circle.
              child: entry.cover == null ? GeneratedCover(seed: entry.songID, radius: 0) : entry.coverWidget(radius: 0, plain: true),
            )),
        ]),
      );
}

class _GoldRecord extends CustomPainter {
  const _GoldRecord();
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = const SweepGradient(colors: [Color(0xFFB07F22), Color(0xFFF3D27A), Color(0xFFC8962E), Color(0xFFFFE9A8), Color(0xFFB07F22)])
              .createShader(Rect.fromCircle(center: c, radius: r)));
    final g = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = const Color(0x55704F10);
    for (var i = 1; i < 9; i++) {
      canvas.drawCircle(c, r * (1 - i * 0.065), g);
    }
  }

  @override
  bool shouldRepaint(_GoldRecord old) => false;
}

// ═════════════════════════ Pictures to share (9:16) ═════════════════════════

/// Clear of the bars a story app draws over the top and bottom.
const _storyPadding = EdgeInsets.fromLTRB(24, 84, 24, 92);

/// One conquered song, as a story.
class ConqueredPoster extends StatelessWidget {
  final GalleryEntry entry;
  const ConqueredPoster(this.entry, {super.key});

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2E2513), Color(0xFF0F0D0A)])),
        child: Padding(
          padding: _storyPadding,
          child: Column(children: [
            Text(tr('{0}번째 LP', [entry.number]), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: _gold)),
            const Spacer(),
            GoldLp(entry: entry, size: 230),
            const SizedBox(height: 24),
            Text(tr('정복 완료!'), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: Colors.white)),
            const SizedBox(height: 10),
            Text(entry.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white)),
            const SizedBox(height: 4),
            Text(entry.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: Color(0xB3FFFFFF))),
            const Spacer(),
            Text('Vinylo · ${galleryDate(entry.conqueredAt)}',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xB3FFFFFF))),
          ]),
        ),
      );
}

/// The newest shelves, as a story.
class ShelfPoster extends StatelessWidget {
  final List<GalleryEntry> entries;
  const ShelfPoster(this.entries, {super.key});

  @override
  Widget build(BuildContext context) {
    const p = ShelfPalette.day;
    return ColoredBox(
      color: p.wall,
      child: Padding(
        padding: _storyPadding,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('내 LP 선반'), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: p.ink)),
          const SizedBox(height: 4),
          Text(tr('가사로 정복한 노래 {0}곡', [entries.length]), style: TextStyle(fontSize: 14, color: p.inkSoft)),
          const SizedBox(height: 20),
          // The two newest shelves, made smaller when both don't fit as they are.
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SizedBox(width: 360 - 48, child: ShelfGallery(entries: entries, palette: p, limit: 2)),
            ),
          ),
          Text('Vinylo', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: p.ink)),
        ]),
      ),
    );
  }
}
