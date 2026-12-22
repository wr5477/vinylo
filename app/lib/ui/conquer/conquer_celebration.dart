import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../components.dart';
import '../gallery/gallery_styles.dart';

/// The one screen for a conquered song: its gold LP, 갤러리에 걸기 and 자랑하기, then what is next.
/// Shown after a song's last quiz stage, and after onboarding's demo song ([first]: already hung).
class ConquerCelebration extends StatelessWidget {
  final GalleryEntry entry;
  final String? subtitle; // "3문제 중 3개 맞혔어요"
  final bool first; // onboarding's demo song
  final bool hung;
  final VoidCallback? onHang, onShare, onContinue;
  final String? continueLabel;

  /// NextUpCard when the queue (or "이 노래가 좋다면") has a song; null → [계속하기].
  final Widget? nextUp;
  const ConquerCelebration({super.key, required this.entry, this.subtitle, this.first = false, this.hung = false, this.onHang, this.onShare, this.onContinue, this.continueLabel, this.nextUp});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final isHung = hung || first;
    Widget chip(IconData icon, String text, Color c) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(99)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: c),
            const SizedBox(width: 6),
            Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c)),
          ]),
        );
    Widget action(IconData icon, String label, VoidCallback? onTap, {bool filled = false}) => Expanded(
          child: SizedBox(
            height: 50,
            child: filled
                ? FilledButton.icon(
                    onPressed: onTap ?? () {},
                    style: FilledButton.styleFrom(backgroundColor: t.gold, foregroundColor: const Color(0xFF26231F), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    icon: Icon(icon, size: 18),
                    label: Text(label, style: TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontWeight: FontWeight.w800)),
                  )
                : OutlinedButton.icon(
                    onPressed: onTap ?? () {},
                    style: OutlinedButton.styleFrom(foregroundColor: t.textPrimary, side: BorderSide(color: t.stroke), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    icon: Icon(icon, size: 18),
                    label: Text(label, style: TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontWeight: FontWeight.w700)),
                  ),
          ),
        );
    return Scaffold(
      body: SafeArea(
        child: Stack(children: [
          const Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Sparkles()))),
          LayoutBuilder(builder: (context, box) {
            // With the next song under it, a small phone (or large text) has no room left for the
            // record: the page scrolls there instead.
            final short = nextUp != null && box.maxHeight < 400 + MediaQuery.textScalerOf(context).scale(240);
            Widget gap(int flex) => short ? const SizedBox(height: 14) : Spacer(flex: flex);
            final page = Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(children: [
              gap(2),
              Text(first ? tr('첫 곡 정복!') : tr('이 노래를 정복했어요!'),
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: t.gold)),
              if (subtitle != null) ...[
                const SizedBox(height: 6),
                Text(subtitle!, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: t.textSecondary)),
              ],
              gap(1),
              _Record(
                height: short ? 130 : null,
                child: Center(child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 700),
                    curve: Curves.elasticOut,
                    builder: (_, v, child) => Transform.scale(scale: v, child: child),
                    child: GoldLp(entry: entry, size: nextUp == null ? 220 : 160),
                  ),
                )),
              ),
              const SizedBox(height: 12),
              Text(entry.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: t.textPrimary)),
              Text(entry.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13.5, color: t.textSecondary)),
              gap(1),
              if (isHung || first)
                Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                  if (isHung) chip(Icons.photo_library_outlined, tr('갤러리에 걸었어요'), t.brandInk),
                ]),
              const SizedBox(height: 14),
              Row(children: [
                if (!isHung) ...[action(Icons.photo_library_outlined, tr('갤러리에 걸기'), onHang), const SizedBox(width: 10)],
                action(Icons.ios_share_rounded, tr('자랑하기'), onShare, filled: true),
              ]),
              const SizedBox(height: 16),
              if (nextUp != null) nextUp! else PrimaryButton(continueLabel ?? tr('계속하기'), onPressed: onContinue ?? () {}),
              if (nextUp != null) TextButton(onPressed: onContinue ?? () {}, child: Text(continueLabel ?? tr('나중에 할게요'), style: TextStyle(color: t.textTertiary))),
            ]),
          );
            return short ? SingleChildScrollView(child: page) : page;
          }),
        ]),
      ),
    );
  }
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
