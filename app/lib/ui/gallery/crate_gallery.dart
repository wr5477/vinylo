import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../my/my_page_widgets.dart' show GoldDisc;
import '../vintage/vintage.dart';
import 'gallery_styles.dart' show GalleryEntry;

// Gallery v3 = "Vinylo Records 디깅 랙" (spec 08 §3). One style only: replaces ShelfGallery,
// WallGallery, StageMapGallery and the style picker (delete those, keep GalleryEntry).
// Jun's Notion basis: 생각중 B안 "보관함 안 — 디깅" mockup (big cover, LP sliding out, crate,
// "STUDY MIX 8/10" label) + the two rack photos under it (records leaning in a black X-frame
// rack, only the front one facing you). Paper + mustard + burgundy, gold disc for conquered.
// Layout, top to bottom: [RecordsSign], [FrontRecord] (+ sticky note), [DiggingRack] with its tape
// label and progress. Always paper (the 저장 tab is always the dark theatre); dark theme = night shop.

class RackRecord {
  final GalleryEntry entry;

  /// No. in conquer order (1 = first ever).
  final int number;

  /// The line the user picked for the sticky note (null = none saved yet).
  final String? quote;

  /// The newest record of all (only one shows "NEW").
  final bool isNew;
  const RackRecord(this.entry, {required this.number, this.quote, this.isNew = false});
}

class RackInfo {
  final String name;
  final int used, capacity;
  const RackInfo(this.name, this.used, {this.capacity = 10});
}

/// Paper (day) or night-shop palette; two tokens swap (spec 08 §3-7).
class ShopTone {
  final Color page, card, text, soft;
  final bool night;
  const ShopTone._(this.page, this.card, this.text, this.soft, this.night);
  static const day = ShopTone._(Vintage.paper, Color(0xFFF6EDD6), Vintage.ink, Vintage.inkSoft, false);
  static const nightShop = ShopTone._(Vintage.nightPaper, Vintage.nightCard, Color(0xFFE9DFC6), Color(0xFFA99C80), true);
  static ShopTone of(BuildContext context) => context.theme.isDark ? nightShop : day;
}

String _md(DateTime d) => '${d.month}.${d.day}';
String _ymd(DateTime d) => '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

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

/// "VINYLO RECORDS" signage, Courier line, platinum frame (milestones), ⇪ 자랑하기.
class RecordsSign extends StatelessWidget {
  final ShopTone tone;
  final int records, racks;
  final int? milestone; // 10 / 25 / 50 reached → platinum frame
  final VoidCallback? onShare, onMilestone, onIndex;
  const RecordsSign({super.key, required this.tone, required this.records, required this.racks, this.milestone, this.onShare, this.onMilestone, this.onIndex});

  @override
  Widget build(BuildContext context) {
    final sign = tone.night ? Vintage.subYellow : Vintage.burgundy;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 12, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.only(bottom: 2),
                          decoration: BoxDecoration(
                            border: Border(bottom: BorderSide(color: sign, width: 2)),
                          ),
                          child: Text(
                            'VINYLO RECORDS',
                            style: TextStyle(fontFamily: Vintage.serif, fontWeight: FontWeight.w700, fontSize: 22, letterSpacing: 1.5, color: sign),
                          ),
                        ),
                      ),
                    ),
                    if (milestone != null) ...[
                      const SizedBox(width: 10),
                      GestureDetector(
                        onTap: onMilestone,
                        child: _PlatinumFrame(count: milestone!),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'est. 2026 · $records ${records == 1 ? 'record' : 'records'} · $racks ${racks == 1 ? 'crate' : 'crates'}',
                  style: TextStyle(fontFamily: Vintage.mono, fontSize: 11, color: tone.text.withValues(alpha: 0.6)),
                ),
              ],
            ),
          ),
          // ▦ 전체 보기: every record as a grid with search + filters (finding one past 50).
          IconButton(
            onPressed: onIndex ?? () {},
            tooltip: tr('전체 보기'),
            icon: Icon(Icons.grid_view_rounded, size: 21, color: tone.text),
          ),
          TextButton.icon(
            onPressed: onShare ?? () {},
            style: TextButton.styleFrom(foregroundColor: tone.text),
            icon: const Icon(Icons.ios_share_rounded, size: 17),
            label: Text(
              tr('자랑하기'),
              style: TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

/// A small platinum disc in a frame, like a sales award on a shop wall.
class _PlatinumFrame extends StatelessWidget {
  final int count;
  const _PlatinumFrame({required this.count});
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
    child: Column(
      children: [
        Container(
          width: 20,
          height: 20,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            gradient: SweepGradient(colors: [Color(0xFF9DA3A8), Color(0xFFF2F4F5), Color(0xFFB4BABF), Color(0xFFFFFFFF), Color(0xFF9DA3A8)]),
          ),
        ),
        const Spacer(),
        Text(
          '$count',
          style: const TextStyle(fontFamily: Vintage.mono, fontSize: 7, height: 1, color: Color(0xFFE6E6E6)),
        ),
      ],
    ),
  );
}

/// The record facing you: 240dp cover, gold disc sliding out 1/3 to the right, sticky note,
/// title / Courier meta, [가사 다시 보기] [복습 퀴즈].
/// [discOut] 0..1 slides the disc further out (tap animation, 300ms); [drop] 0..1 is the hang-in
/// animation (record falls from above into the rack front, 600ms; 1 = settled).
class FrontRecord extends StatelessWidget {
  final RackRecord record;
  final ShopTone tone;
  final double coverSize;
  final double discOut;
  final double drop;
  final bool showActions;
  final VoidCallback? onCover, onNote, onLyrics, onQuiz;
  const FrontRecord({
    super.key,
    required this.record,
    required this.tone,
    this.coverSize = 240,
    this.discOut = 0,
    this.drop = 1,
    this.showActions = true,
    this.onCover,
    this.onNote,
    this.onLyrics,
    this.onQuiz,
  });

  @override
  Widget build(BuildContext context) {
    final e = record.entry;
    final s = coverSize;
    final peek = s / 3 + discOut * s * 0.3;
    final art = Stack(
      clipBehavior: Clip.none,
      children: [
        // Disc behind the sleeve.
        Positioned(
          left: peek,
          top: 4,
          width: s - 8,
          height: s - 8,
          child: Transform.rotate(
            angle: discOut * 1.2,
            child: GoldDisc(cover: e.coverWidget(radius: 0)),
          ),
        ),
        // Sleeve.
        GestureDetector(
          onTap: onCover,
          child: Container(
            width: s,
            height: s,
            decoration: BoxDecoration(
              boxShadow: [BoxShadow(color: const Color(0xFF2A1A05).withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(2, 6))],
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColorFiltered(
                  colorFilter: e.dusty ? Vintage.dusty : Vintage.print,
                  child: FittedBox(
                    fit: BoxFit.cover,
                    clipBehavior: Clip.hardEdge,
                    child: SizedBox(width: 200, height: 200, child: e.coverWidget(radius: 0)),
                  ),
                ),
                const Grain(opacity: 0.07, seed: 5),
                if (e.dusty) const _Dust(),
                // Sleeve edge wear.
                DecoratedBox(
                  decoration: BoxDecoration(border: Border.all(color: Colors.black.withValues(alpha: 0.12), width: 1)),
                ),
              ],
            ),
          ),
        ),
        // Sticky note, over the disc.
        Positioned(
          left: s * 0.80,
          top: s * 0.42,
          child: GestureDetector(
            onTap: onNote,
            child: StickyNote(record: record),
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Transform.translate(
          offset: Offset(0, -(1 - drop) * 220),
          child: Transform.rotate(
            angle: (1 - drop) * -0.18,
            alignment: Alignment.bottomLeft,
            child: SizedBox(width: s + s / 3 + 60, height: s, child: art),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          e.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontFamily: Vintage.serif, fontWeight: FontWeight.w700, fontSize: 20, color: tone.text),
        ),
        const SizedBox(height: 3),
        Text(
          '${e.artist} · No.${record.number.toString().padLeft(2, '0')} · ${e.dusty ? 'Dusty' : 'Mastered'}',
          style: TextStyle(fontFamily: Vintage.mono, fontSize: 11, color: tone.soft),
        ),
        if (showActions) const SizedBox(height: 14),
        if (showActions)
          Row(
            children: [
              _ShopButton(label: '가사 다시 보기', filled: true, tone: tone, onTap: onLyrics),
              const SizedBox(width: 8),
              _ShopButton(label: e.dusty ? '복습하고 닦기' : '복습 퀴즈', tone: tone, onTap: onQuiz),
            ],
          ),
      ],
    );
  }
}

class _ShopButton extends StatelessWidget {
  final String label;
  final bool filled;
  final ShopTone tone;
  final VoidCallback? onTap;
  const _ShopButton({required this.label, this.filled = false, required this.tone, this.onTap});
  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontWeight: FontWeight.w700, fontSize: 14);
    const shape = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(4)));
    const pad = EdgeInsets.symmetric(horizontal: 16, vertical: 11);
    return filled
        ? FilledButton(
            onPressed: onTap ?? () {},
            style: FilledButton.styleFrom(
              backgroundColor: tone.night ? Vintage.subYellow : Vintage.burgundy,
              foregroundColor: tone.night ? Vintage.filmBlack : Vintage.paper,
              shape: shape,
              padding: pad,
              minimumSize: Size.zero,
            ),
            child: Text(tr(label), style: style),
          )
        : OutlinedButton(
            onPressed: onTap ?? () {},
            style: OutlinedButton.styleFrom(
              foregroundColor: tone.text,
              side: BorderSide(color: tone.text.withValues(alpha: 0.7)),
              shape: shape,
              padding: pad,
              minimumSize: Size.zero,
            ),
            child: Text(tr(label), style: style),
          );
  }
}

/// Dust specks on a record left 14+ days without review.
class _Dust extends StatelessWidget {
  const _Dust();
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(painter: _DustPainter(), size: Size.infinite),
  );
}

class _DustPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final r = Random(9);
    final p = Paint();
    canvas.drawRect(Offset.zero & s, Paint()..color = const Color(0x26E8DCC0));
    for (var i = 0; i < 160; i++) {
      p.color = const Color(0xFFF1E9D6).withValues(alpha: 0.25 + r.nextDouble() * 0.5);
      canvas.drawCircle(Offset(r.nextDouble() * s.width, r.nextDouble() * s.height), 0.4 + r.nextDouble() * 1.3, p);
    }
    p
      ..color = const Color(0x66F1E9D6)
      ..strokeWidth = 0.7;
    for (var i = 0; i < 5; i++) {
      final o = Offset(r.nextDouble() * s.width, r.nextDouble() * s.height);
      canvas.drawLine(o, o + Offset(6 + r.nextDouble() * 10, r.nextDouble() * 3), p);
    }
  }

  @override
  bool shouldRepaint(_DustPainter old) => false;
}

/// Yellow sticky note, -4°, handwritten: conquer date + the chosen line. Dusty records say so;
/// the newest record of all gets "NEW".
class StickyNote extends StatelessWidget {
  final RackRecord record;
  final double width;
  const StickyNote({super.key, required this.record, this.width = 118});

  @override
  Widget build(BuildContext context) {
    final e = record.entry;
    final lines = <Widget>[];
    if (e.dusty) {
      lines.add(
        Text(
          tr('먼지 쌓였어요'),
          style: const TextStyle(fontFamily: Vintage.hand, fontSize: 22, height: 1.05, color: Vintage.burgundy),
        ),
      );
      lines.add(
        Text(
          tr('복습하면 다시 반짝'),
          style: const TextStyle(fontFamily: Vintage.hand, fontSize: 18, height: 1.1, color: Vintage.ink),
        ),
      );
    } else {
      lines.add(
        Text(
          tr('{0} 정복!', [_md(e.conqueredAt)]),
          style: const TextStyle(fontFamily: Vintage.hand, fontSize: 23, height: 1.05, color: Vintage.burgundy),
        ),
      );
      if (record.quote != null)
        lines.add(
          Text(
            record.quote!,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontFamily: Vintage.hand, fontSize: 18, height: 1.1, color: Vintage.ink),
          ),
        );
    }
    return Transform.rotate(
      angle: -4 * pi / 180,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: width,
            constraints: BoxConstraints(minHeight: width * 0.8),
            padding: const EdgeInsets.fromLTRB(10, 10, 8, 12),
            decoration: BoxDecoration(
              color: Vintage.stickyYellow,
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 5, offset: const Offset(1, 4))],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: lines),
          ),
          // Adhesive strip shade at the top.
          Positioned(left: 0, right: 0, top: 0, height: 9, child: ColoredBox(color: Colors.black.withValues(alpha: 0.05))),
          if (record.isNew)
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
                    style: TextStyle(fontFamily: Vintage.mono, fontWeight: FontWeight.w700, fontSize: 11, color: Vintage.paper),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The black X-frame rack: the records behind the front one lean back in it, each showing only
/// its top band (24dp). Swipe left/right = flip one record (the front one tips forward and out).
/// Mustard tape label on the front rail, progress to the next rack under it.
class DiggingRack extends StatelessWidget {
  final List<RackRecord> behind;
  final RackInfo rack;
  final ShopTone tone;
  final VoidCallback? onLabel, onNewRack;
  final void Function(RackRecord)? onRecord;

  /// false = rack only (share card): no tape label / new-rack / progress.
  final bool showControls;
  final int maxVisible;
  const DiggingRack({super.key, required this.behind, required this.rack, required this.tone, this.onLabel, this.onNewRack, this.onRecord, this.showControls = true, this.maxVisible = defaultVisible});

  static const band = 24.0;
  static const _bodyVisible = 16.0;

  /// Bands shown; the rest are "behind" (Courier +N at the back rail). Keeps the tape label
  /// above the tab bar on a 844dp phone.
  static const defaultVisible = 5;

  @override
  Widget build(BuildContext context) {
    final n = min(behind.length, maxVisible);
    final hidden = behind.length - n;
    final stackH = n * band + _bodyVisible + 6;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: max(stackH, 70) + 22,
          child: LayoutBuilder(
            builder: (context, c) {
              final w = c.maxWidth;
              final sleeveW = w - 64;
              final children = <Widget>[];
              // Back to front: the last of [behind] is the backmost (highest).
              for (var i = n - 1; i >= 0; i--) {
                children.add(
                  Positioned(
                    left: 32 + (i.isOdd ? 3 : -2),
                    width: sleeveW,
                    top: 4 + (n - 1 - i) * band,
                    height: band + _bodyVisible + 40,
                    child: _LeaningSleeve(record: behind[i], onTap: () => onRecord?.call(behind[i])),
                  ),
                );
              }
              return Stack(
                clipBehavior: Clip.hardEdge,
                children: [
                  Positioned.fill(child: CustomPaint(painter: _RackFramePainter(tone.night))),
                  ...children,
                  if (hidden > 0)
                    Positioned(
                      right: 40,
                      top: 8,
                      child: Text(
                        '+$hidden',
                        style: TextStyle(fontFamily: Vintage.mono, fontWeight: FontWeight.w700, fontSize: 11, color: const Color(0xFFF3EAD3).withValues(alpha: 0.8)),
                      ),
                    ),
                  // Front rail hides the sleeves' lower bodies.
                  Positioned(left: 0, right: 0, bottom: 0, height: 22, child: CustomPaint(painter: _RailPainter())),
                ],
              );
            },
          ),
        ),
        if (showControls) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              GestureDetector(
                onTap: onLabel,
                child: LabelTape(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${rack.name.toUpperCase()}  ${rack.used}/${rack.capacity}',
                        style: const TextStyle(fontFamily: Vintage.mono, fontWeight: FontWeight.w700, fontSize: 13, color: Vintage.ink),
                      ),
                      const Icon(Icons.chevron_right_rounded, size: 18, color: Vintage.ink),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              // Only from 8/10 (feedback P1). Free in the launch version: the 11th record opens a new rack
              // by itself; a paid rack is Jun's later call (B안 payment sheet).
              if (rack.used >= 8)
                GestureDetector(
                  onTap: onNewRack,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      border: Border.all(color: tone.text.withValues(alpha: 0.55)),
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text(
                      tr('+ 새 랙'),
                      style: TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontWeight: FontWeight.w700, fontSize: 12.5, color: tone.text),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          RackProgress(rack: rack, tone: tone),
        ],
      ],
    );
  }
}

class _LeaningSleeve extends StatelessWidget {
  final RackRecord record;
  final VoidCallback? onTap;
  const _LeaningSleeve({required this.record, this.onTap});
  @override
  Widget build(BuildContext context) {
    final e = record.entry;
    final hsl = HSLColor.fromColor(e.tone);
    final bandColor = hsl.withSaturation(min(hsl.saturation, 0.38)).withLightness(0.30).toColor();
    // Leaning back ~18°: a slight perspective tilt around the bottom edge.
    return Transform(
      alignment: Alignment.bottomCenter,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.0018)
        ..rotateX(-18 * pi / 180),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFFF3E9D2),
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 3, offset: const Offset(0, -1))],
          ),
          clipBehavior: Clip.hardEdge,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: DiggingRack.band,
                color: bandColor,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    Text(
                      record.number.toString().padLeft(2, '0'),
                      style: const TextStyle(fontFamily: Vintage.mono, fontWeight: FontWeight.w700, fontSize: 11, color: Vintage.stickyYellow),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        e.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontFamily: Vintage.serif, fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFFF3EAD3)),
                      ),
                    ),
                    if (e.dusty) const Icon(Icons.schedule_rounded, size: 13, color: Color(0xFFD9CBA6)),
                  ],
                ),
              ),
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColorFiltered(
                      colorFilter: e.dusty ? Vintage.dusty : Vintage.print,
                      child: FittedBox(
                        fit: BoxFit.cover,
                        alignment: Alignment.topCenter,
                        clipBehavior: Clip.hardEdge,
                        child: SizedBox(width: 200, height: 200, child: e.coverWidget(radius: 0)),
                      ),
                    ),
                    if (e.dusty) const _Dust(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Two X legs (left and right ends) + a back rail, in black iron.
class _RackFramePainter extends CustomPainter {
  final bool night;
  _RackFramePainter(this.night);
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = night ? const Color(0xFF0E0C0A) : Vintage.rackBlack
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    void x(double cx) {
      canvas.drawLine(Offset(cx - 14, 6), Offset(cx + 14, s.height - 4), p);
      canvas.drawLine(Offset(cx + 14, 6), Offset(cx - 14, s.height - 4), p);
    }

    x(18);
    x(s.width - 18);
    // Back rail along the top.
    canvas.drawLine(Offset(4, 8), Offset(s.width - 4, 8), p..strokeWidth = 2.4);
  }

  @override
  bool shouldRepaint(_RackFramePainter old) => old.night != night;
}

class _RailPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final r = RRect.fromRectAndRadius(Rect.fromLTWH(2, 4, s.width - 4, s.height - 6), const Radius.circular(2));
    canvas.drawRRect(r.shift(const Offset(0, 2)), Paint()..color = Colors.black.withValues(alpha: 0.18));
    canvas.drawRRect(r, Paint()..color = Vintage.rackBlack);
    canvas.drawLine(
      Offset(6, 6),
      Offset(s.width - 6, 6),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.12)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_RailPainter old) => false;
}

/// "▬▬▬▬▬▬▬▬░░  다음 랙까지 2장" (info only; spec 08 §3-1 #6 Mario map, shrunk to a bar).
class RackProgress extends StatelessWidget {
  final RackInfo rack;
  final ShopTone tone;
  const RackProgress({super.key, required this.rack, required this.tone});
  @override
  Widget build(BuildContext context) {
    final left = rack.capacity - rack.used;
    return Row(
      children: [
        for (var i = 0; i < rack.capacity; i++) Container(width: 14, height: 6, margin: const EdgeInsets.only(right: 3), color: i < rack.used ? Vintage.mustard : tone.text.withValues(alpha: 0.14)),
        const SizedBox(width: 8),
        Text(
          left > 0 ? tr('다음 랙까지 {0}장', [left]) : tr('랙이 꽉 찼어요'),
          style: TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontSize: 12, fontWeight: FontWeight.w600, color: tone.soft),
        ),
      ],
    );
  }
}

/// The whole gallery tab body (no tab bar). [front] is the index into [records] facing you;
/// the records after it lean in the rack (wrapping around, like flipping through a bin).
class CrateGallery extends StatelessWidget {
  final List<RackRecord> records;
  final RackInfo rack;
  final int racks;
  final int front;
  final double drop;
  final VoidCallback? onShare, onIndex, onLabel, onNewRack, onCover, onNote, onLyrics, onQuiz;
  const CrateGallery({
    super.key,
    required this.records,
    required this.rack,
    this.racks = 1,
    this.front = 0,
    this.drop = 1,
    this.onShare,
    this.onIndex,
    this.onLabel,
    this.onNewRack,
    this.onCover,
    this.onNote,
    this.onLyrics,
    this.onQuiz,
  });

  @override
  Widget build(BuildContext context) {
    final tone = ShopTone.of(context);
    final behind = [for (var i = 1; i < records.length; i++) records[(front + i) % records.length]];
    final milestone = [50, 25, 10].firstWhere((m) => records.length >= m, orElse: () => 0);
    return ShopPage(
      tone: tone,
      child: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 100),
          children: [
            RecordsSign(tone: tone, records: records.length, racks: racks, milestone: milestone == 0 ? null : milestone, onShare: onShare, onIndex: onIndex),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 14, 16, 0),
              child: FrontRecord(record: records[front], tone: tone, drop: drop, onCover: onCover, onNote: onNote, onLyrics: onLyrics, onQuiz: onQuiz),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
              child: DiggingRack(behind: behind, rack: rack, tone: tone, onLabel: onLabel, onNewRack: onNewRack),
            ),
          ],
        ),
      ),
    );
  }
}

/// Empty gallery: empty X rack, "MY FIRST CRATE 0/10" tape, a sticky note, [이어서 공부하기].
/// No payment UI here.
class CrateEmpty extends StatelessWidget {
  final String? recentSong;
  final VoidCallback? onContinue;
  const CrateEmpty({super.key, this.recentSong, this.onContinue});
  @override
  Widget build(BuildContext context) {
    final tone = ShopTone.of(context);
    return ShopPage(
      tone: tone,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RecordsSign(tone: tone, records: 0, racks: 1),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  SizedBox(
                    height: 150,
                    child: Stack(
                      children: [
                        Positioned.fill(child: CustomPaint(painter: _RackFramePainter(tone.night))),
                        Positioned(left: 0, right: 0, bottom: 0, height: 22, child: CustomPaint(painter: _RailPainter())),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 70,
                    top: 6,
                    child: StickyNote(
                      record: RackRecord(GalleryEntry(songID: '-', title: '', artist: '', conqueredAt: DateTime(2026), tone: Vintage.mustard), number: 0),
                      width: 150,
                    )._emptyNote(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: LabelTape(
                child: const Text(
                  'MY FIRST CRATE  0/10',
                  style: TextStyle(fontFamily: Vintage.mono, fontWeight: FontWeight.w700, fontSize: 13, color: Vintage.ink),
                ),
              ),
            ),
            const SizedBox(height: 30),
            Center(
              child: _ShopButton(label: '이어서 공부하기', filled: true, tone: tone, onTap: onContinue),
            ),
            if (recentSong != null) ...[
              const SizedBox(height: 8),
              Text(
                recentSong!,
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: Vintage.mono, fontSize: 11, color: tone.soft),
              ),
            ],
            const Spacer(flex: 2),
          ],
        ),
      ),
    );
  }
}

extension on StickyNote {
  Widget _emptyNote(BuildContext context) => Transform.rotate(
    angle: -4 * pi / 180,
    child: Container(
      width: width,
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 14),
      decoration: BoxDecoration(
        color: Vintage.stickyYellow,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.22), blurRadius: 5, offset: const Offset(1, 4))],
      ),
      child: Text(
        tr('퀴즈를 다 맞히면\n여기 꽂혀요'),
        style: const TextStyle(fontFamily: Vintage.hand, fontSize: 22, height: 1.1, color: Vintage.ink),
      ),
    ),
  );
}

/// Rack label tap: list of racks (spec 08 §3-2). [+ 새 랙] only when the current one is ≥8/10.
class RackListSheet extends StatelessWidget {
  final List<RackInfo> racks;
  final int current;
  final int storage;
  final VoidCallback? onNewRack, onRename;
  const RackListSheet({super.key, required this.racks, this.current = 0, this.storage = 0, this.onNewRack, this.onRename});
  @override
  Widget build(BuildContext context) {
    final tone = ShopTone.of(context);
    return Material(
      color: tone.night ? const Color(0xFF26211A) : const Color(0xFFF6EDD6),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 10, 20, 16 + MediaQuery.paddingOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: tone.soft.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              tr('내 랙'),
              style: TextStyle(fontFamily: Vintage.serif, fontWeight: FontWeight.w700, fontSize: 19, color: tone.text),
            ),
            const SizedBox(height: 12),
            for (final (i, r) in racks.indexed)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
                decoration: BoxDecoration(
                  border: Border.all(color: i == current ? Vintage.burgundy : tone.text.withValues(alpha: 0.2), width: i == current ? 1.6 : 1),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  children: [
                    Text(
                      'No.${i + 1}',
                      style: TextStyle(fontFamily: Vintage.mono, fontSize: 11, color: tone.soft),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        r.name.toUpperCase(),
                        style: TextStyle(fontFamily: Vintage.mono, fontWeight: FontWeight.w700, fontSize: 14, color: tone.text),
                      ),
                    ),
                    Text(
                      '${r.used}/${r.capacity}',
                      style: TextStyle(fontFamily: Vintage.mono, fontSize: 13, color: r.used >= r.capacity ? Vintage.burgundy : tone.soft),
                    ),
                    IconButton(
                      onPressed: onRename ?? () {},
                      icon: Icon(Icons.edit_outlined, size: 18, color: tone.soft),
                    ),
                  ],
                ),
              ),
            // Records taken out of a rack wait here (not deleted; conquer record + certificate stay).
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
              decoration: BoxDecoration(
                color: tone.text.withValues(alpha: 0.05),
                border: Border.all(color: tone.text.withValues(alpha: 0.15)),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(
                children: [
                  Icon(Icons.inventory_2_outlined, size: 18, color: tone.soft),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'STORAGE',
                      style: TextStyle(fontFamily: Vintage.mono, fontWeight: FontWeight.w700, fontSize: 14, color: tone.soft),
                    ),
                  ),
                  Text(
                    tr('{0}장 · 언제든 다시 꽂기', [storage]),
                    style: TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontSize: 12, color: tone.soft),
                  ),
                ],
              ),
            ),
            if (racks[current].used >= 8)
              OutlinedButton.icon(
                onPressed: onNewRack ?? () {},
                style: OutlinedButton.styleFrom(
                  foregroundColor: tone.text,
                  side: BorderSide(color: tone.text.withValues(alpha: 0.6)),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(4))),
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(
                  tr('새 랙 (무료)'),
                  style: TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Front cover tap: the disc slides out (FrontRecord.discOut) and this sheet opens.
class RecordDetailSheet extends StatelessWidget {
  final RackRecord record;
  final List<String> savedLines;
  final int chosen;
  final ValueChanged<int>? onChoose;
  final VoidCallback? onLyrics, onQuiz, onShare, onRemove;
  const RecordDetailSheet({super.key, required this.record, this.savedLines = const [], this.chosen = 0, this.onChoose, this.onLyrics, this.onQuiz, this.onShare, this.onRemove});

  @override
  Widget build(BuildContext context) {
    final tone = ShopTone.of(context);
    final e = record.entry;
    Widget action(IconData icon, String label, VoidCallback? on, {Color? color}) => Expanded(
      child: InkWell(
        onTap: on ?? () {},
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            children: [
              Icon(icon, size: 21, color: color ?? tone.text),
              const SizedBox(height: 5),
              Text(
                tr(label),
                style: TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontSize: 11.5, fontWeight: FontWeight.w700, color: color ?? tone.text),
              ),
            ],
          ),
        ),
      ),
    );
    return Material(
      color: tone.night ? const Color(0xFF26211A) : const Color(0xFFF6EDD6),
      borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 10, 20, 10 + MediaQuery.paddingOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: tone.soft.withValues(alpha: 0.4), borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                SizedBox(
                  width: 150,
                  height: 92,
                  child: Stack(
                    children: [
                      Positioned(left: 50, top: 2, width: 88, height: 88, child: GoldDisc(cover: e.coverWidget(radius: 0))),
                      SizedBox(
                        width: 92,
                        height: 92,
                        child: ColorFiltered(colorFilter: Vintage.print, child: e.coverWidget(radius: 0)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: Vintage.serif, fontWeight: FontWeight.w700, fontSize: 19, color: tone.text),
                      ),
                      Text(
                        e.artist,
                        style: TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontSize: 13, color: tone.soft),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${_ymd(e.conqueredAt)} · No.${record.number.toString().padLeft(2, '0')}',
                        style: TextStyle(fontFamily: Vintage.mono, fontSize: 11, color: tone.soft),
                      ),
                      Text(
                        tr('저장한 문장 {0}줄', [savedLines.length]),
                        style: TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontSize: 12, color: tone.soft),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              tr('포스트잇에 붙일 문장'),
              style: TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontWeight: FontWeight.w700, fontSize: 13, color: tone.text),
            ),
            const SizedBox(height: 6),
            for (final (i, l) in savedLines.indexed)
              InkWell(
                onTap: () => onChoose?.call(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    children: [
                      Icon(i == chosen ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded, size: 18, color: i == chosen ? Vintage.burgundy : tone.soft),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          color: i == chosen ? Vintage.stickyYellow : Colors.transparent,
                          child: Text(
                            l,
                            style: TextStyle(fontFamily: Vintage.hand, fontSize: 20, height: 1.1, color: i == chosen ? Vintage.ink : tone.text),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 10),
            Container(height: 0.8, color: tone.text.withValues(alpha: 0.18)),
            Row(
              children: [
                action(Icons.lyrics_outlined, '가사 다시 보기', onLyrics),
                action(Icons.quiz_outlined, '복습 퀴즈', onQuiz),
                action(Icons.ios_share_rounded, '공유', onShare),
                action(Icons.inventory_2_outlined, '보관 상자로', onRemove, color: Vintage.burgundy),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// ⇪ 자랑하기: 9:16 card (360×640 logical = 1080×1920 at 3x). Default = the whole rack (sign, the
/// records leaning in it, rack name, "12 records" badge); option [single] = the front record only.
class CrateShareCard extends StatelessWidget {
  final List<RackRecord> records;
  final RackInfo rack;
  final bool single;
  const CrateShareCard({super.key, required this.records, required this.rack, this.single = false});
  @override
  Widget build(BuildContext context) {
    final front = records.first;
    return SizedBox(
      width: 360,
      height: 640,
      child: ShopPage(
        tone: ShopTone.day,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 84, 28, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.only(bottom: 2),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: Vintage.burgundy, width: 2)),
                ),
                child: const Text(
                  'VINYLO RECORDS',
                  style: TextStyle(fontFamily: Vintage.serif, fontWeight: FontWeight.w700, fontSize: 20, letterSpacing: 1.5, color: Vintage.burgundy),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                single ? 'NOW IN MY CRATE · ${_ymd(front.entry.conqueredAt)}' : 'MY CRATE · ${rack.name.toUpperCase()}',
                style: const TextStyle(fontFamily: Vintage.mono, fontSize: 10.5, color: Vintage.inkSoft),
              ),
              const SizedBox(height: 30),
              if (single)
                SizedBox(
                  width: 300,
                  child: FrontRecord(record: front, tone: ShopTone.day, coverSize: 196, showActions: false),
                )
              else ...[
                const Spacer(),
                DiggingRack(behind: records, rack: rack, tone: ShopTone.day, showControls: false, maxVisible: 10),
              ],
              const Spacer(),
              Center(
                child: LabelTape(
                  child: Text(
                    '${rack.used} records · Vinylo Records',
                    style: const TextStyle(fontFamily: Vintage.mono, fontWeight: FontWeight.w700, fontSize: 12.5, color: Vintage.ink),
                  ),
                ),
              ),
              const SizedBox(height: 110),
            ],
          ),
        ),
      ),
    );
  }
}

enum IndexFilter { all, dusty, byRack }

/// ▦ 전체 보기: 3-column cover grid + search (song · artist) + filters [전체/먼지/랙별].
/// Tap a cover → back to the digging screen with that record at the front.
class CrateIndex extends StatelessWidget {
  final List<RackRecord> records;
  final IndexFilter filter;
  final String query;
  final void Function(RackRecord)? onPick;
  final ValueChanged<IndexFilter>? onFilter;
  const CrateIndex({super.key, required this.records, this.filter = IndexFilter.all, this.query = '', this.onPick, this.onFilter});

  @override
  Widget build(BuildContext context) {
    final tone = ShopTone.of(context);
    final shown = records.where((r) => filter != IndexFilter.dusty || r.entry.dusty).toList();
    Widget chip(String label, IndexFilter f) {
      final on = f == filter;
      return GestureDetector(
        onTap: () => onFilter?.call(f),
        child: Container(
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: on ? Vintage.burgundy : Colors.transparent,
            border: Border.all(color: on ? Vintage.burgundy : tone.text.withValues(alpha: 0.35)),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Text(
            tr(label),
            style: TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontWeight: FontWeight.w700, fontSize: 12.5, color: on ? Vintage.paper : tone.text),
          ),
        ),
      );
    }

    return ShopPage(
      tone: tone,
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () {},
                    icon: Icon(Icons.arrow_back_rounded, color: tone.text),
                  ),
                  Text(
                    tr('전체 보기'),
                    style: TextStyle(fontFamily: Vintage.serif, fontWeight: FontWeight.w700, fontSize: 19, color: tone.text),
                  ),
                  const Spacer(),
                  Text(
                    '${records.length} records',
                    style: TextStyle(fontFamily: Vintage.mono, fontSize: 11, color: tone.soft),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: tone.night ? const Color(0xFF26211A) : const Color(0xFFF6EDD6),
                  border: Border.all(color: tone.text.withValues(alpha: 0.25)),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  children: [
                    Icon(Icons.search_rounded, size: 19, color: tone.soft),
                    const SizedBox(width: 8),
                    Text(
                      query.isEmpty ? tr('곡·가수 검색') : query,
                      style: TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontSize: 14, color: query.isEmpty ? tone.soft : tone.text),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [chip('전체', IndexFilter.all), chip('먼지', IndexFilter.dusty), chip('랙별', IndexFilter.byRack)]),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: GridView.builder(
                padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.paddingOf(context).bottom + 100),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 3, mainAxisSpacing: 14, crossAxisSpacing: 10, childAspectRatio: 0.72),
                itemCount: shown.length,
                itemBuilder: (context, i) {
                  final r = shown[i];
                  final e = r.entry;
                  return GestureDetector(
                    onTap: () => onPick?.call(r),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AspectRatio(
                          aspectRatio: 1,
                          child: Container(
                            decoration: BoxDecoration(
                              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 3, offset: const Offset(0, 2))],
                            ),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ColorFiltered(
                                  colorFilter: e.dusty ? Vintage.dusty : Vintage.print,
                                  child: FittedBox(
                                    fit: BoxFit.cover,
                                    clipBehavior: Clip.hardEdge,
                                    child: SizedBox(width: 200, height: 200, child: e.coverWidget(radius: 0)),
                                  ),
                                ),
                                if (e.dusty) const _Dust(),
                                Positioned(
                                  left: 4,
                                  top: 4,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                    color: Vintage.stickyYellow,
                                    child: Text(
                                      r.number.toString().padLeft(2, '0'),
                                      style: const TextStyle(fontFamily: Vintage.mono, fontWeight: FontWeight.w700, fontSize: 10, color: Vintage.ink),
                                    ),
                                  ),
                                ),
                                if (e.dusty) const Positioned(right: 4, top: 4, child: Icon(Icons.schedule_rounded, size: 14, color: Colors.white)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          e.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: Vintage.serif, fontWeight: FontWeight.w700, fontSize: 12.5, color: tone.text),
                        ),
                        Text(
                          e.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontSize: 11, color: tone.soft),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
