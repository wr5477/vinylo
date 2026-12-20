import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../components.dart';
import '../my/my_page_widgets.dart' show GoldDisc;

// The ONE conquer screen (feedback: stages 2, 5 and 6 had three different ones).
// Order: gold LP → [랙에 꽂기] [자랑하기] (spec 08 §3-5; skipping still racks it) → next song (NextUpCard) or [계속하기].
// Used after any song's stage 3 (replaces HangInGalleryCard's full screen use), the onboarding
// demo (first: true, already hung) and before the next-up suggestion.
class ConquerCelebration extends StatelessWidget {
  final String title;
  final String? subtitle; // "3문제 중 3개 맞혔어요"
  final Widget cover;
  final bool first; // onboarding demo: hung automatically, + LP coin chip
  final bool hung;
  final VoidCallback? onHang, onShare, onContinue;

  /// NextUpCard when the queue (or "이 노래가 좋다면") has a song; null → [계속하기].
  final Widget? nextUp;
  const ConquerCelebration({super.key, required this.title, this.subtitle, required this.cover, this.first = false, this.hung = false, this.onHang, this.onShare, this.onContinue, this.nextUp});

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
            height: 48,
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
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(children: [
              const Spacer(flex: 2),
              Text(first ? tr('첫 곡 정복!') : tr('{0} 정복!', [title]),
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: t.gold)),
              if (subtitle != null) ...[
                const SizedBox(height: 6),
                Text(subtitle!, style: TextStyle(fontSize: 14, color: t.textSecondary)),
              ],
              const Spacer(),
              SizedBox(width: nextUp == null ? 220 : 180, height: nextUp == null ? 220 : 180, child: GoldDisc(cover: cover)),
              const Spacer(),
              if (isHung || first)
                Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
                  if (isHung) chip(Icons.album_outlined, tr('랙에 꽂았어요'), t.brandInk),
                  if (first) chip(Icons.album_rounded, tr('LP 코인 +1'), t.gold),
                ]),
              const SizedBox(height: 14),
              Row(children: [
                if (!isHung) ...[action(Icons.album_outlined, tr('랙에 꽂기'), onHang), const SizedBox(width: 10)],
                action(Icons.ios_share_rounded, tr('자랑하기'), onShare, filled: true),
              ]),
              const SizedBox(height: 16),
              if (nextUp != null) nextUp! else PrimaryButton('계속하기', onPressed: onContinue ?? () {}),
              if (nextUp != null) TextButton(onPressed: onContinue ?? () {}, child: Text(tr('나중에 할게요 · 랙에 자동으로 꽂아둘게요'), style: TextStyle(color: t.textTertiary, fontSize: 12.5))),
            ]),
          ),
        ]),
      ),
    );
  }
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
