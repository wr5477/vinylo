import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/platform_services.dart';
import '../../app/theme.dart';
import '../components.dart';
import '../covers.dart';
import '../gallery/gallery_styles.dart';

/// The one screen for a conquered song: its cover, the record pulled out of it, 자랑하기, then what is
/// next. Shown after a song's last quiz stage, and after onboarding's demo song. A conquered song is
/// in the gallery already, so there is no button for that (B안, QA #82, 2026-12-22).
class ConquerCelebration extends StatefulWidget {
  final GalleryEntry entry;
  final String? subtitle; // "3문제 중 3개 맞혔어요"
  final bool first; // onboarding's demo song
  final VoidCallback? onShare, onContinue;
  final String? continueLabel;

  /// NextUpCard when the queue (or "이 노래가 좋다면") has a song; null → [계속하기].
  final Widget? nextUp;
  const ConquerCelebration({super.key, required this.entry, this.subtitle, this.first = false, this.onShare, this.onContinue, this.continueLabel, this.nextUp});

  /// The whole show, once; then it stays as it ended.
  static const length = Duration(milliseconds: 3000);

  @override
  State<ConquerCelebration> createState() => _ConquerCelebrationState();
}

class _ConquerCelebrationState extends State<ConquerCelebration> with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(vsync: this, duration: ConquerCelebration.length);
  bool _begun = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_begun) return;
    _begun = true;
    if (MediaQuery.of(context).disableAnimations) {
      _clock.value = 1;
    } else {
      _clock.forward().then((_) {
        if (mounted) Haptics.light(); // the record settles
      });
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  /// A part of the show, from [from] to [to] seconds, eased.
  Animation<double> _part(double from, double to) {
    final all = ConquerCelebration.length.inMilliseconds / 1000;
    return CurvedAnimation(parent: _clock, curve: Interval(from / all, to / all, curve: _PullOut.ease));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final w = widget;
    final title = _part(0.28, 0.77);
    final below = _part(2.0, 2.5);
    Widget rise(Animation<double> a, Widget child) => AnimatedBuilder(
          animation: a,
          builder: (_, child) => Opacity(opacity: a.value, child: Transform.translate(offset: Offset(0, 10 * (1 - a.value)), child: child)),
          child: child,
        );
    return Scaffold(
      body: SafeArea(
        child: Stack(children: [
          const Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Sparkles()))),
          LayoutBuilder(builder: (context, box) {
            // With the next song under it, a small phone (or large text) has no room left for the
            // record: the page scrolls there instead.
            final short = w.nextUp != null && box.maxHeight < 400 + MediaQuery.textScalerOf(context).scale(240);
            Widget gap(int flex) => short ? const SizedBox(height: 14) : Spacer(flex: flex);
            final page = Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(children: [
                gap(2),
                FadeTransition(
                  opacity: title,
                  child: Column(children: [
                    Text(w.first ? tr('첫 곡 정복!') : tr('이 노래를 정복했어요!'),
                        textAlign: TextAlign.center, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: t.gold)),
                    if (w.subtitle != null) ...[
                      const SizedBox(height: 6),
                      Text(w.subtitle!, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: t.textSecondary)),
                    ],
                  ]),
                ),
                gap(1),
                _Record(height: short ? 150 : null, child: _PullOut(entry: w.entry, clock: _clock)),
                const SizedBox(height: 12),
                Text(w.entry.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: t.textPrimary)),
                Text(w.entry.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: t.textSecondary)),
                gap(1),
                rise(
                  below,
                  Column(children: [
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FilledButton.icon(
                        onPressed: w.onShare ?? () {},
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFE3B341),
                          foregroundColor: const Color(0xFF16171B),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.ios_share_rounded, size: 18),
                        label: Text(tr('자랑하기'), style: TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontWeight: FontWeight.w800)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (w.nextUp != null) w.nextUp! else PrimaryButton(w.continueLabel ?? tr('계속하기'), onPressed: w.onContinue ?? () {}),
                    if (w.nextUp != null)
                      TextButton(onPressed: w.onContinue ?? () {}, child: Text(w.continueLabel ?? tr('나중에 할게요'), style: TextStyle(color: t.textTertiary))),
                  ]),
                ),
              ]),
            );
            return short ? SingleChildScrollView(child: page) : page;
          }),
        ]),
      ),
    );
  }
}

/// B안: the cover comes first; the record slides out of it to the right, comes round in front and
/// rests half over it, the cover on its label facing up. It turns only while it moves, as far as
/// it rolls. Measures are the plan's, on a 380 wide stage: cover 180, record 164.
class _PullOut extends StatelessWidget {
  final GalleryEntry entry;
  final Animation<double> clock;
  const _PullOut({required this.entry, required this.clock});

  /// Slow away, soft stop: cubic-bezier(.45, 0, .25, 1).
  static const ease = Cubic(0.45, 0, 0.25, 1);

  static const _stage = 380.0, _cover = 180.0, _disc = 164.0;

  /// Seconds of the show (3 s in all, the plan's 4.3 s made shorter, 2026-12-22).
  static const _coverIn = (0.0, 0.49), _out = (0.70, 1.95), _back = (2.16, 3.0), _glow = (2.5, 3.0);

  // Left edges on the stage: the cover from the middle to the left and back a little; the record
  // from behind the cover out to its right, then half over it.
  static const _coverAt = (100.0, 15.0, 59.0), _discAt = (108.0, 201.0, 157.0);

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final k = min(box.maxWidth / _stage, (box.maxHeight.isFinite ? box.maxHeight : 1e9) / (_cover + 20));
        final cover = _cover * k, disc = _disc * k, r = disc / 2;
        final all = ConquerCelebration.length.inMilliseconds / 1000;
        double at((double, double) span) {
          final v = ((clock.value * all - span.$1) / (span.$2 - span.$1)).clamp(0.0, 1.0);
          return ease.transform(v);
        }

        // Rolling: the angle is the way gone over the radius. It starts turned back by as much as it
        // will turn on the whole, so it ends at 0, the label upright.
        final outTurn = (_discAt.$2 - _discAt.$1) / (_disc / 2), backTurn = (_discAt.$2 - _discAt.$3) / (_disc / 2);
        final left0 = (box.maxWidth - _stage * k) / 2;
        final top = (box.maxHeight.isFinite ? (box.maxHeight - cover) / 2 : 10 * k);
        return AnimatedBuilder(
          animation: clock,
          builder: (context, _) {
            final appear = at(_coverIn), out = at(_out), back = at(_back), glow = at(_glow);
            final coverLeft = _coverAt.$1 + (_coverAt.$2 - _coverAt.$1) * out + (_coverAt.$3 - _coverAt.$2) * back;
            final discLeft = _discAt.$1 + (_discAt.$2 - _discAt.$1) * out + (_discAt.$3 - _discAt.$2) * back;
            final angle = -(outTurn - backTurn) + outTurn * out - backTurn * back;
            final front = clock.value * all >= _out.$2; // out of the cover: it can come round in front
            final coverBox = Positioned(
              left: left0 + coverLeft * k,
              top: top,
              child: Opacity(
                opacity: appear,
                child: Transform.scale(
                  scale: 0.92 + 0.08 * appear,
                  child: Container(
                    width: cover,
                    height: cover,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3),
                      boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.45), blurRadius: 14 * k, offset: Offset(6 * k, 4 * k))],
                    ),
                    child: ClipRRect(borderRadius: BorderRadius.circular(3), child: entry.coverWidget(radius: 3, plain: true)),
                  ),
                ),
              ),
            );
            final discBox = Positioned(
              left: left0 + discLeft * k,
              top: top + (cover - disc) / 2,
              child: SizedBox.square(
                dimension: disc,
                child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                  if (glow > 0)
                    Positioned(
                      left: -r * 0.35,
                      top: -r * 0.35,
                      right: -r * 0.35,
                      bottom: -r * 0.35,
                      child: Opacity(
                        opacity: glow,
                        child: const DecoratedBox(
                          decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [Color(0x66E3B341), Color(0x00E3B341)])),
                        ),
                      ),
                    ),
                  Transform.rotate(
                    angle: angle,
                    child: Stack(alignment: Alignment.center, children: [
                      SizedBox.square(dimension: disc, child: const CustomPaint(painter: _GoldRimRecord())),
                      SizedBox.square(
                        dimension: disc * _GoldRimRecord.label,
                        child: ClipOval(child: entry.cover == null ? GeneratedCover(seed: entry.songID, radius: 0) : entry.coverWidget(radius: 0, plain: true)),
                      ),
                    ]),
                  ),
                ]),
              ),
            );
            return Stack(clipBehavior: Clip.none, children: front ? [coverBox, discBox] : [if (appear >= 1) discBox, coverBox]);
          },
        );
      });
}

/// The conquered record of the quiz tab: black, grooved, with a thin gold rim.
class _GoldRimRecord extends CustomPainter {
  const _GoldRimRecord();

  /// The label's part of the record's width.
  static const label = 0.52;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(c + Offset(0, r * 0.03), r, Paint()..color = const Color(0x40000000)..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.05));
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF0B0B0B));
    final ring = Paint()..style = PaintingStyle.stroke;
    for (final at in const [0.66, 0.74, 0.82, 0.90]) {
      canvas.drawCircle(c, r * at, ring..strokeWidth = max(0.5, r * 0.008)..color = const Color(0xFF1A1A1A));
    }
    canvas.drawCircle(c, r * (label + 0.07), Paint()..color = const Color(0xFF030303));
    // The rim, about 4% of the width, in gold.
    final rim = r * 0.08;
    canvas.drawCircle(
      c,
      r - rim / 2,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = rim
        ..shader = const SweepGradient(colors: [Color(0xFFB07F22), Color(0xFFF3D27A), Color(0xFFC8962E), Color(0xFFFFE9A8), Color(0xFFB07F22)])
            .createShader(Rect.fromCircle(center: c, radius: r)),
    );
  }

  @override
  bool shouldRepaint(_GoldRimRecord old) => false;
}

/// The record's place: what is left of the page, or a fixed [height] when the page scrolls.
class _Record extends StatelessWidget {
  final double? height;
  final Widget child;
  const _Record({this.height, required this.child});

  @override
  Widget build(BuildContext context) => height == null ? Expanded(flex: 12, child: child) : SizedBox(height: height, child: child);
}

class _Sparkles extends CustomPainter {
  const _Sparkles();
  @override
  void paint(Canvas canvas, Size size) {
    final r = Random(7);
    const colors = [Color(0xFFE3B341), Color(0xFFF3D27A), Color(0xFF08F0C4), Color(0xFFFFFFFF)];
    for (var i = 0; i < 46; i++) {
      final p = Offset(r.nextDouble() * size.width, r.nextDouble() * size.height * 0.5);
      final c = colors[i % colors.length].withValues(alpha: 0.35 + r.nextDouble() * 0.5);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(r.nextDouble() * pi);
      if (i.isEven) {
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-4, -1.5, 8, 3), const Radius.circular(1.5)), Paint()..color = c);
      } else {
        canvas.drawCircle(Offset.zero, 1.6 + r.nextDouble() * 1.4, Paint()..color = c);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Sparkles old) => false;
}
