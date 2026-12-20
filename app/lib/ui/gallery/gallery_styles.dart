import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../covers.dart';

// Gallery redesign (QA #140, factory stage 2): four looks over the same data (conquered songs in
// the order they were conquered). A = the current route map (gallery.dart), B = LP shelf,
// C = picture wall, D = stage map. Each look has its own fixed palette (like the paper route), so
// it reads as a place, not as a themed list. Widgets take [GalleryEntry] lists, not AppModel.

class GalleryEntry {
  final String songID;
  final String title;
  final String artist;
  final DateTime conqueredAt;

  /// Stored cover; null draws the generated cover.
  final Widget? cover;

  /// The cover's colour (spines, frames); see phrase_share_card.dart coverTone / seedTone.
  final Color tone;
  final int savedLines;

  /// Not reviewed for 14+ days: the LP gathers dust until it is reviewed again (#140 "진짜 공부").
  final bool dusty;

  const GalleryEntry({
    required this.songID,
    required this.title,
    required this.artist,
    required this.conqueredAt,
    this.cover,
    required this.tone,
    this.savedLines = 0,
    this.dusty = false,
  });

  Widget coverWidget({double radius = 2}) => cover ?? GeneratedCover(seed: songID, label: title, radius: radius);
}

enum GalleryStyle {
  route('루트맵', Icons.route_rounded),
  shelf('LP 선반', Icons.shelves),
  wall('액자 벽', Icons.photo_library_outlined),
  stage('스테이지', Icons.flag_rounded);

  final String label;
  final IconData icon;
  const GalleryStyle(this.label, this.icon);
}

/// Small style switcher under the app bar: four round chips, the chosen one labelled.
/// Feedback round 1: shelf is the default, the stage map the one alternative, the picture wall
/// a locked skin for later (paid or unlocked). The route map stays in code but is not offered.
class GalleryStylePicker extends StatelessWidget {
  final GalleryStyle value;
  final ValueChanged<GalleryStyle> onChanged;
  final Color ink;
  final Color paper;
  final List<GalleryStyle> offered;
  final List<GalleryStyle> locked;
  final VoidCallback? onLocked;
  const GalleryStylePicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.ink = const Color(0xFF26231F),
    this.paper = const Color(0xFFF6F3EC),
    this.offered = const [GalleryStyle.shelf, GalleryStyle.stage],
    this.locked = const [GalleryStyle.wall],
    this.onLocked,
  });

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (final s in locked)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: GestureDetector(
              onTap: onLocked,
              child: Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(99), border: Border.all(color: ink.withValues(alpha: 0.18))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.lock_rounded, size: 13, color: ink.withValues(alpha: 0.45)),
                  const SizedBox(width: 4),
                  Text(tr(s.label), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: ink.withValues(alpha: 0.45))),
                ]),
              ),
            ),
          ),
      ].reversed.toList()..insertAll(0, [
        for (final s in offered)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: GestureDetector(
              onTap: () => onChanged(s),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: s == value ? ink : ink.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(s.icon, size: 16, color: s == value ? paper : ink.withValues(alpha: 0.7)),
                  const SizedBox(width: 5),
                  Text(tr(s.label), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: s == value ? paper : ink.withValues(alpha: 0.7))),
                ]),
              ),
            ),
          ),
      ]));
}

// ═════════════════════════ B. LP shelf ═════════════════════════

/// Palette of the shelf room.
abstract final class ShelfPalette {
  static const wall = Color(0xFFEFE8DC);
  static const wallLine = Color(0xFFE4DBCB);
  static const wood = Color(0xFF8A5A3B);
  static const woodLight = Color(0xFFB07A52);
  static const woodDark = Color(0xFF5E3B26);
  static const ink = Color(0xFF2B231C);
  static const inkSoft = Color(0xFF85796B);
}

/// Shelves of 10 LPs each (생각중 B안: LP 10장 = 보관함 1개). Spines show the cover colour; the
/// newest LP on each shelf faces out. The last shelf ends with a locked "선반 늘리기" slot.
class ShelfGallery extends StatelessWidget {
  final List<GalleryEntry> entries;
  final int shelves;
  final void Function(GalleryEntry)? onTap;
  final VoidCallback? onAddShelf;
  static const perShelf = 10;

  const ShelfGallery({super.key, required this.entries, this.shelves = 2, this.onTap, this.onAddShelf});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var s = 0; s < shelves; s++) {
      final slice = entries.skip(s * perShelf).take(perShelf).toList();
      rows.add(_ShelfRow(index: s, entries: slice, onTap: onTap, newest: entries.isEmpty ? null : entries.last.songID));
      rows.add(const SizedBox(height: 26));
    }
    // Offer more room only when the last shelf is nearly full, so it never reads as a paywall.
    final last = entries.length - (shelves - 1) * perShelf;
    if (last >= 8) rows.add(_LockedShelf(onTap: onAddShelf));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

class _ShelfRow extends StatelessWidget {
  final int index;
  final List<GalleryEntry> entries;
  final void Function(GalleryEntry)? onTap;
  final String? newest;
  const _ShelfRow({required this.index, required this.entries, this.onTap, this.newest});

  @override
  Widget build(BuildContext context) {
    final faceOut = entries.isEmpty ? null : entries.last;
    final spines = entries.isEmpty ? <GalleryEntry>[] : entries.sublist(0, entries.length - 1);
    final empty = ShelfGallery.perShelf - entries.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Row(children: [
          Text(tr('선반 {0}', [index + 1]), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 0.6, color: ShelfPalette.ink)),
          const SizedBox(width: 8),
          Text('${entries.length}/${ShelfGallery.perShelf}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ShelfPalette.inkSoft)),
          const Spacer(),
          if (entries.length == ShelfGallery.perShelf) Text(tr('가득 찼어요'), style: const TextStyle(fontSize: 11.5, color: ShelfPalette.inkSoft)),
        ]),
      ),
      SizedBox(
        height: 150,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          const SizedBox(width: 8),
          for (final e in spines) _Spine(entry: e, onTap: onTap == null ? null : () => onTap!(e)),
          for (var i = 0; i < empty; i++) const _EmptySpine(),
          const Spacer(),
          if (faceOut != null)
            GestureDetector(
              onTap: onTap == null ? null : () => onTap!(faceOut),
              child: Transform(
                alignment: Alignment.bottomCenter,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0012)
                  ..rotateZ(0.03),
                child: Container(
                  width: 128,
                  height: 128,
                  margin: const EdgeInsets.only(right: 10),
                  decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 10, offset: Offset(4, 6))]),
                  child: Stack(clipBehavior: Clip.none, children: [
                    // The record peeking out of the sleeve.
                    Positioned(
                      right: -14,
                      top: 6,
                      width: 116,
                      height: 116,
                      child: CustomPaint(painter: _MiniRecord(gold: true)),
                    ),
                    Positioned.fill(child: faceOut.coverWidget(radius: 1)),
                    if (faceOut.songID == newest) const Positioned(left: 6, top: 6, child: _NewTag()),
                    if (faceOut.dusty) const Positioned.fill(child: _Dust()),
                  ]),
                ),
              ),
            ),
        ]),
      ),
      // The plank.
      Container(
        height: 14,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(2),
          gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [ShelfPalette.woodLight, ShelfPalette.wood, ShelfPalette.woodDark]),
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 6))],
        ),
      ),
    ]);
  }
}

class _NewTag extends StatelessWidget {
  const _NewTag();
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: const Color(0xFFE3B341), borderRadius: BorderRadius.circular(3)),
        child: const Text('NEW', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, letterSpacing: 0.8, color: Color(0xFF2B231C))),
      );
}

class _Spine extends StatelessWidget {
  final GalleryEntry entry;
  final VoidCallback? onTap;
  const _Spine({required this.entry, this.onTap});

  @override
  Widget build(BuildContext context) {
    final tone = entry.tone;
    final fg = tone.computeLuminance() > 0.5 ? const Color(0xFF2B231C) : Colors.white;
    final h = 120.0 + (entry.songID.hashCode % 5) * 5;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 17,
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
          // Gold band: every LP here is conquered.
          Container(height: 2, color: const Color(0xFFE3B341)),
          Expanded(
            // Hangul stacks upright (세로쓰기); Latin runs sideways like a real spine.
            child: RegExp(r'[가-힣]').hasMatch(entry.title)
                ? Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Column(children: [
                      for (final ch in entry.title.replaceAll(' ', '').characters.take(7))
                        Text(ch, style: TextStyle(fontSize: 9, height: 1.15, fontWeight: FontWeight.w800, color: fg)),
                    ]),
                  )
                : RotatedBox(
                    quarterTurns: 1,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(entry.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w700, letterSpacing: 0.4, color: fg)),
                    ),
                  ),
          ),
        ]),
        foregroundDecoration: entry.dusty
            ? BoxDecoration(
                borderRadius: BorderRadius.circular(1.5),
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [const Color(0xFFD9D2C3).withValues(alpha: 0.85), const Color(0xFFD9D2C3).withValues(alpha: 0.45)]),
              )
            : null,
      ),
    );
  }
}

/// Dust over an LP not reviewed for a while; reviewing it makes it shine again.
class _Dust extends StatelessWidget {
  const _Dust();
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          color: const Color(0xFFD9D2C3).withValues(alpha: 0.55),
          alignment: Alignment.bottomRight,
          padding: const EdgeInsets.all(6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(color: const Color(0xFF2B231C).withValues(alpha: 0.75), borderRadius: BorderRadius.circular(4)),
            child: Text(tr('복습할 때예요'), style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: Colors.white)),
          ),
        ),
      );
}

class _EmptySpine extends StatelessWidget {
  const _EmptySpine();
  @override
  Widget build(BuildContext context) => Container(
        width: 17,
        height: 118,
        margin: const EdgeInsets.only(right: 2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(1.5),
          border: Border.all(color: ShelfPalette.inkSoft.withValues(alpha: 0.35)),
          color: ShelfPalette.wallLine.withValues(alpha: 0.5),
        ),
      );
}

class _LockedShelf extends StatelessWidget {
  final VoidCallback? onTap;
  const _LockedShelf({this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          height: 84,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: ShelfPalette.inkSoft.withValues(alpha: 0.4), width: 1.2),
            color: ShelfPalette.wallLine.withValues(alpha: 0.45),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.add_rounded, color: ShelfPalette.ink, size: 22),
            const SizedBox(width: 8),
            Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('선반 늘리기'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: ShelfPalette.ink)),
              Text(tr('LP 10장을 더 꽂을 수 있어요'), style: const TextStyle(fontSize: 12, color: ShelfPalette.inkSoft)),
            ]),
          ]),
        ),
      );
}

class _MiniRecord extends CustomPainter {
  final bool gold;
  _MiniRecord({this.gold = false});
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
    canvas.drawCircle(c, r * 0.32, Paint()..color = gold ? const Color(0xFFE3B341) : const Color(0xFF555555));
    canvas.drawCircle(c, r * 0.04, Paint()..color = const Color(0xFF111111));
  }

  @override
  bool shouldRepaint(_MiniRecord old) => old.gold != gold;
}

// ═════════════════════════ C. Picture wall (미니홈피) ═════════════════════════

abstract final class WallPalette {
  static const wall = Color(0xFFE8E2D6);
  static const stripe = Color(0xFFE1DACB);
  static const ink = Color(0xFF2A2622);
  static const inkSoft = Color(0xFF7D7569);
}

enum FrameKind { white, black, wood, gold }

/// Frames hung on a striped wallpaper, in a fixed collage (sizes and tilts from the index so
/// they never jump). Later: drag to rearrange and stickers (P1).
class WallGallery extends StatelessWidget {
  final List<GalleryEntry> entries;
  final void Function(GalleryEntry)? onTap;
  const WallGallery({super.key, required this.entries, this.onTap});

  static const _pattern = [
    // (column span of 6, size, frame, tilt)
    (0, 3, FrameKind.gold, -0.02),
    (3, 2, FrameKind.white, 0.03),
    (3, 2, FrameKind.black, -0.015),
    (0, 2, FrameKind.wood, 0.02),
    (2, 2, FrameKind.white, -0.03),
    (4, 2, FrameKind.black, 0.01),
  ];

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final unit = c.maxWidth / 6;
      final children = <Widget>[];
      var top = 0.0;
      double rowBottom = 0;
      for (final (i, e) in entries.indexed) {
        final p = _pattern[i % _pattern.length];
        final block = (i ~/ _pattern.length) * (unit * 9.0);
        final (x, span, kind, tilt) = p;
        final size = unit * span - 14;
        // Layout of one block: big gold top-left, two stacked right, then a row of three.
        final local = switch (i % _pattern.length) {
          0 => const Offset(0, 0),
          1 => Offset(unit * 3.5, unit * 0.1),
          2 => Offset(unit * 3.9, unit * 3.0),
          3 => Offset(unit * 0.1, unit * 4.0),
          4 => Offset(unit * 2.1, unit * 6.1),
          _ => Offset(unit * 4.15, unit * 6.4),
        };
        final pos = Offset(local.dx + (x == 0 ? 0 : 0), block + local.dy + top);
        rowBottom = max(rowBottom, pos.dy + size + 40);
        children.add(Positioned(
          left: pos.dx + 7,
          top: pos.dy + 18,
          child: GestureDetector(
            onTap: onTap == null ? null : () => onTap!(e),
            child: Transform.rotate(angle: tilt, child: _Frame(entry: e, size: size, kind: kind, number: i + 1)),
          ),
        ));
      }
      return SizedBox(
        height: rowBottom + 10,
        child: Stack(clipBehavior: Clip.none, children: children),
      );
    });
  }
}

class _Frame extends StatelessWidget {
  final GalleryEntry entry;
  final double size;
  final FrameKind kind;
  final int number;
  const _Frame({required this.entry, required this.size, required this.kind, required this.number});

  @override
  Widget build(BuildContext context) {
    final (border, mat) = switch (kind) {
      FrameKind.white => (const Color(0xFFFAFAF7), const Color(0xFFFFFFFF)),
      FrameKind.black => (const Color(0xFF1E1D1B), const Color(0xFFF4F1EA)),
      FrameKind.wood => (const Color(0xFF9A6B45), const Color(0xFFF4EEE2)),
      FrameKind.gold => (const Color(0xFFD4A53A), const Color(0xFFFBF6E8)),
    };
    final edge = kind == FrameKind.gold ? 9.0 : 6.0;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      // The nail and string.
      CustomPaint(size: Size(size * 0.5, 14), painter: _StringPainter()),
      Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(edge),
        decoration: BoxDecoration(
          color: border,
          gradient: kind == FrameKind.gold
              ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF3D27A), Color(0xFFC8962E), Color(0xFFEBC567), Color(0xFFB07F22)])
              : null,
          boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 12, offset: Offset(3, 7))],
        ),
        child: Container(
          color: mat,
          padding: EdgeInsets.all(size * 0.07),
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(child: entry.coverWidget(radius: 0)),
            if (kind == FrameKind.gold) const Positioned(right: -14, top: -16, child: Icon(Icons.workspace_premium_rounded, size: 26, color: Color(0xFFD4A53A))),
          ]),
        ),
      ),
      const SizedBox(height: 6),
      // Museum label.
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        color: const Color(0xFFFBF9F4),
        constraints: BoxConstraints(maxWidth: size),
        child: Text('No.$number  ${entry.title}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: WallPalette.ink)),
      ),
    ]);
  }
}

class _StringPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = const Color(0xFF8C8273)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    final top = Offset(s.width / 2, 2);
    canvas.drawLine(top, Offset(0, s.height), p);
    canvas.drawLine(top, Offset(s.width, s.height), p);
    canvas.drawCircle(top, 2.4, Paint()..color = const Color(0xFF6B6255));
  }

  @override
  bool shouldRepaint(_StringPainter old) => false;
}

/// Wallpaper background with soft vertical stripes.
class WallpaperBackground extends StatelessWidget {
  final Widget child;
  const WallpaperBackground({super.key, required this.child});
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _StripePainter(), child: child);
}

class _StripePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = WallPalette.wall);
    final p = Paint()..color = WallPalette.stripe;
    for (var x = 0.0; x < s.width; x += 28) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 10, s.height), p);
    }
  }

  @override
  bool shouldRepaint(_StripePainter old) => false;
}

// ═════════════════════════ D. Stage map ═════════════════════════

/// A zone per 10 songs (생각중: "슈퍼마리오처럼 하나씩 깨가는 느낌", UI/UX g: "노래 개수마다 다음
/// 디자인 단계가 열리게").
class StageZone {
  final String name;
  final IconData icon;
  final Color sky;
  final Color ground;
  final Color path;
  const StageZone(this.name, this.icon, this.sky, this.ground, this.path);
}

const stageZones = [
  StageZone('동네', Icons.home_rounded, Color(0xFFDDF0E4), Color(0xFFBFE3C8), Color(0xFFF7F1E1)),
  StageZone('도시', Icons.location_city_rounded, Color(0xFFDCE6F5), Color(0xFFC3D3EC), Color(0xFFF3F4F7)),
  StageZone('바다', Icons.waves_rounded, Color(0xFFD5EEF2), Color(0xFFAFDCE4), Color(0xFFFFF6E0)),
  StageZone('우주', Icons.public_rounded, Color(0xFF2B2A4A), Color(0xFF3B3963), Color(0xFF5B5890)),
];

class StageMapGallery extends StatelessWidget {
  final List<GalleryEntry> entries;
  final void Function(GalleryEntry)? onTap;
  static const perZone = 10;
  const StageMapGallery({super.key, required this.entries, this.onTap});

  @override
  Widget build(BuildContext context) {
    final zonesShown = min(stageZones.length, entries.length ~/ perZone + 2);
    return Column(children: [
      for (var z = 0; z < zonesShown; z++)
        _Zone(
          zone: stageZones[z],
          index: z,
          entries: entries.skip(z * perZone).take(perZone).toList(),
          locked: entries.length < z * perZone,
          remaining: z * perZone - entries.length,
          onTap: onTap,
        ),
    ]);
  }
}

class _Zone extends StatelessWidget {
  final StageZone zone;
  final int index;
  final List<GalleryEntry> entries;
  final bool locked;
  final int remaining;
  final void Function(GalleryEntry)? onTap;
  const _Zone({required this.zone, required this.index, required this.entries, required this.locked, required this.remaining, this.onTap});

  @override
  Widget build(BuildContext context) {
    final night = zone.sky.computeLuminance() < 0.2;
    final fg = night ? Colors.white : const Color(0xFF23302A);
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      const nodes = StageMapGallery.perZone;
      const step = 88.0;
      final h = nodes * step + 120;
      // Snake path: x oscillates across the width.
      Offset at(int i) => Offset(w / 2 + sin(i * 0.9 + index + 1.2) * (w * 0.3), 110 + i * step);
      final pts = [for (var i = 0; i < nodes; i++) at(i)];
      return ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Container(
          height: h,
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [zone.sky, zone.ground]),
          ),
          child: Stack(children: [
            Positioned.fill(child: CustomPaint(painter: _PathPainter(pts, entries.length, zone.path, locked))),
            // Zone title.
            Positioned(
              left: 18,
              top: 16,
              child: Row(children: [
                Icon(zone.icon, size: 22, color: fg),
                const SizedBox(width: 8),
                Text(tr('{0}구역 · {1}', [index + 1, tr(zone.name)]), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: fg)),
                const SizedBox(width: 8),
                Text('${entries.length}/$nodes', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg.withValues(alpha: 0.6))),
              ]),
            ),
            for (var i = 0; i < nodes; i++)
              Positioned(
                left: pts[i].dx - 30,
                top: pts[i].dy - 30,
                child: i < entries.length
                    ? GestureDetector(onTap: onTap == null ? null : () => onTap!(entries[i]), child: _Node(entry: entries[i], n: index * nodes + i + 1, flag: i == nodes - 1))
                    : _EmptyNode(n: index * nodes + i + 1, next: i == entries.length && !locked, night: night),
              ),
            if (locked)
              Positioned.fill(
                child: Container(
                  color: Colors.black.withValues(alpha: 0.35),
                  alignment: Alignment.center,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.lock_rounded, size: 18, color: Color(0xFF26231F)),
                      const SizedBox(width: 6),
                      Text(tr('{0}곡 더 정복하면 열려요', [remaining]), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF26231F))),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      );
    });
  }
}

class _Node extends StatelessWidget {
  final GalleryEntry entry;
  final int n;
  final bool flag;
  const _Node({required this.entry, required this.n, this.flag = false});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 60,
        height: 80,
        child: Stack(clipBehavior: Clip.none, children: [
          Container(
            width: 60,
            height: 60,
            padding: const EdgeInsets.all(3),
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(colors: [Color(0xFFF3D27A), Color(0xFFC8962E)]),
              boxShadow: [BoxShadow(color: Color(0x40000000), blurRadius: 8, offset: Offset(0, 4))],
            ),
            child: ClipOval(child: entry.coverWidget(radius: 0)),
          ),
          Positioned(
            left: 18,
            bottom: 0,
            child: Container(
              width: 24,
              height: 18,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: const Color(0xFF26231F), borderRadius: BorderRadius.circular(9)),
              child: Text('$n', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white)),
            ),
          ),
          if (flag) const Positioned(right: -8, top: -12, child: Icon(Icons.flag_rounded, size: 24, color: Color(0xFFE5484D))),
        ]),
      );
}

class _EmptyNode extends StatelessWidget {
  final int n;
  final bool next;
  final bool night;
  const _EmptyNode({required this.n, this.next = false, this.night = false});

  @override
  Widget build(BuildContext context) {
    final c = night ? Colors.white : const Color(0xFF26231F);
    return SizedBox(
      width: 60,
      height: 80,
      child: Column(children: [
        Container(
          width: 60,
          height: 60,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: next ? Colors.white : c.withValues(alpha: 0.08),
            border: Border.all(color: c.withValues(alpha: next ? 0.9 : 0.25), width: next ? 2.5 : 1.5),
          ),
          child: next
              ? const Icon(Icons.play_arrow_rounded, size: 28, color: Color(0xFF26231F))
              : Text('$n', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: c.withValues(alpha: 0.35))),
        ),
        if (next) ...[
          const SizedBox(height: 2),
          Text(tr('다음'), style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: c)),
        ],
      ]),
    );
  }
}

class _PathPainter extends CustomPainter {
  final List<Offset> pts;
  final int done;
  final Color color;
  final bool locked;
  _PathPainter(this.pts, this.done, this.color, this.locked);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 1; i < pts.length; i++) {
      final p = pts[i];
      final prev = pts[i - 1];
      final mid = Offset((prev.dx + p.dx) / 2, (prev.dy + p.dy) / 2);
      path.quadraticBezierTo(prev.dx, mid.dy, p.dx, p.dy);
    }
    path.lineTo(pts.last.dx, size.height + 10);
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 26
          ..strokeCap = StrokeCap.round);
    // Dots along the road.
    final dots = Paint()..color = Colors.black.withValues(alpha: 0.08);
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 16) {
        final t = m.getTangentForOffset(d);
        if (t != null) canvas.drawCircle(t.position, 2, dots);
      }
    }
  }

  @override
  bool shouldRepaint(_PathPainter old) => old.done != done || old.pts.length != pts.length;
}

// ═════════════════════════ LP sheet and the "hang it" moment ═════════════════════════

/// Bottom sheet when an LP in the gallery is tapped.
class GalleryLpSheet extends StatelessWidget {
  final GalleryEntry entry;
  final int number;
  final VoidCallback? onReview;
  final VoidCallback? onCertificate;
  final VoidCallback? onShare;
  final VoidCallback? onPlay;
  const GalleryLpSheet({super.key, required this.entry, required this.number, this.onReview, this.onCertificate, this.onShare, this.onPlay});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final d = entry.conqueredAt;
    Widget btn(IconData icon, String label, VoidCallback? onTap, {bool primary = false}) => Expanded(
          child: Material(
            color: primary ? t.accent : t.surfaceRaised,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Column(children: [
                  Icon(icon, size: 22, color: primary ? t.onAccent : t.textPrimary),
                  const SizedBox(height: 4),
                  Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: primary ? t.onAccent : t.textPrimary)),
                ]),
              ),
            ),
          ),
        );
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(
        height: 170,
        child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
          Positioned(left: 112, child: SizedBox(width: 150, height: 150, child: CustomPaint(painter: _MiniRecord(gold: true)))),
          Positioned(
            left: 52,
            child: Container(
              width: 156,
              height: 156,
              decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x55000000), blurRadius: 18, offset: Offset(0, 8))]),
              child: entry.coverWidget(radius: 4),
            ),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: t.gold.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(99)),
          child: Text(tr('No.{0} · 정복', [number]), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: t.gold)),
        ),
      ]),
      const SizedBox(height: 8),
      Text(entry.title, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: t.textPrimary)),
      const SizedBox(height: 2),
      Text(entry.artist, style: TextStyle(fontSize: 14, color: t.textSecondary)),
      const SizedBox(height: 14),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        _Fact(icon: Icons.emoji_events_outlined, text: '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}'),
        const SizedBox(width: 16),
        _Fact(icon: Icons.star_outline_rounded, text: tr('저장 문장 {0}', [entry.savedLines])),
      ]),
      const SizedBox(height: 20),
      Row(children: [
        btn(Icons.replay_rounded, tr('복습 퀴즈'), onReview, primary: true),
        const SizedBox(width: 8),
        btn(Icons.workspace_premium_outlined, tr('상장 보기'), onCertificate),
        const SizedBox(width: 8),
        btn(Icons.ios_share_rounded, tr('공유'), onShare),
      ]),
      const SizedBox(height: 10),
      TextButton.icon(
        onPressed: onPlay,
        icon: Icon(Icons.lyrics_outlined, size: 18, color: t.textSecondary),
        label: Text(tr('가사 보기'), style: TextStyle(fontSize: 13.5, color: t.textSecondary)),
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

/// The conquer celebration's new bottom half: gold LP, "갤러리에 걸기", and a preview of where it
/// goes (the next empty spot of the chosen look).
class HangInGalleryCard extends StatelessWidget {
  final GalleryEntry entry;
  final int number;
  final GalleryStyle style;
  final VoidCallback? onHang;
  final VoidCallback? onLater;
  final VoidCallback? onShare;
  const HangInGalleryCard({super.key, required this.entry, required this.number, required this.style, this.onHang, this.onLater, this.onShare});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final where = switch (style) {
      GalleryStyle.route => tr('루트맵 {0}번째 자리', [number]),
      GalleryStyle.shelf => tr('선반 {0} · {1}번째 칸', [(number - 1) ~/ 10 + 1, (number - 1) % 10 + 1]),
      GalleryStyle.wall => tr('액자 벽 No.{0}', [number]),
      GalleryStyle.stage => tr('{0}구역 {1}번 스테이지', [(number - 1) ~/ 10 + 1, number]),
    };
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(
        width: 220,
        height: 220,
        child: Stack(alignment: Alignment.center, children: [
          // Gold glow.
          Container(
            decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [t.gold.withValues(alpha: 0.45), t.gold.withValues(alpha: 0)])),
          ),
          SizedBox(width: 190, height: 190, child: CustomPaint(painter: _GoldRecord())),
          SizedBox(width: 66, height: 66, child: ClipOval(child: entry.coverWidget(radius: 0))),
          Positioned(top: -4, child: Icon(Icons.workspace_premium_rounded, size: 34, color: t.gold)),
        ]),
      ),
      const SizedBox(height: 18),
      Text(tr('정복 완료!'), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: t.textPrimary)),
      const SizedBox(height: 6),
      Text('${entry.title} · ${entry.artist}', style: TextStyle(fontSize: 15, color: t.textSecondary)),
      const SizedBox(height: 26),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: t.stroke)),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: t.gold.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(10)),
            child: Icon(style.icon, color: t.gold, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('갤러리에 걸 자리가 준비됐어요'), style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: t.textPrimary)),
              const SizedBox(height: 2),
              Text(where, style: TextStyle(fontSize: 12.5, color: t.textTertiary)),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 16),
      SizedBox(
        width: double.infinity,
        height: 54,
        child: FilledButton.icon(
          onPressed: onHang,
          style: FilledButton.styleFrom(
            backgroundColor: t.gold,
            foregroundColor: const Color(0xFF26231F),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: const Icon(Icons.push_pin_rounded, size: 20),
          label: Text(tr('갤러리에 걸기'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        ),
      ),
      const SizedBox(height: 8),
      SizedBox(
        width: double.infinity,
        height: 50,
        child: OutlinedButton.icon(
          onPressed: onShare,
          style: OutlinedButton.styleFrom(foregroundColor: t.textPrimary, side: BorderSide(color: t.stroke), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
          icon: const Icon(Icons.ios_share_rounded, size: 18),
          label: Text(tr('자랑하기'), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        ),
      ),
      TextButton(onPressed: onLater, child: Text(tr('나중에 걸게요'), style: TextStyle(color: t.textTertiary))),
      Text(tr('갤러리 맨 위 "걸 LP"에 보관돼요'), style: TextStyle(fontSize: 11.5, color: t.textTertiary.withValues(alpha: 0.8))),
    ]);
  }
}

class _GoldRecord extends CustomPainter {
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
