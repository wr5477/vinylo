import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart' hide Route;
import 'package:flutter_svg/flutter_svg.dart';

import '../app/app_model.dart';
import '../app/i18n.dart';
import '../app/theme.dart';
import '../core/energy.dart';
import '../core/models.dart' show newUUID;

// LP coins (QA #108). The coin is a mini LP (design M4, assets/icons/lp_coin.svg); the sheet to get
// more follows Duolingo's big, chunky cards.

/// "+ 노래 추가": the song search when an LP is left, else the sheet with ways to get one.
void startAddSong(BuildContext context) {
  final model = context.readModel;
  if (model.wallet.canAddSong) {
    model.openAdd();
  } else {
    showCoinSheet(context);
  }
}

/// The LP coin: a mini black record with a cream label. Drawn in its own colors on any background
/// (a light rim keeps it visible on dark ones). Sizes: top bar 22, in a button 16, sheets 96.
/// [halo]: a soft light glow around it in dark mode, for big coins on dark cards and sheets.
class LpCoin extends StatelessWidget {
  final double size;
  final bool faded;
  final bool halo;
  const LpCoin({super.key, this.size = 24, this.faded = false, this.halo = false});

  @override
  Widget build(BuildContext context) {
    Widget coin = Opacity(
      opacity: faded ? 0.35 : 1,
      child: SvgPicture.asset('assets/icons/lp_coin.svg', width: size, height: size, excludeFromSemantics: true),
    );
    if (halo && context.theme.isDark) {
      coin = DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.white.withValues(alpha: faded ? 0.10 : 0.16),
              blurRadius: size * 0.18,
            ),
          ],
        ),
        child: coin,
      );
    }
    return coin;
  }
}

/// Premium: the LP with ∞ where the label is.
class PremiumCoin extends StatelessWidget {
  final double size;
  final bool halo;
  const PremiumCoin({super.key, this.size = 56, this.halo = false});

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Stack(
      alignment: Alignment.center,
      children: [
        LpCoin(size: size, halo: halo),
        Container(
          width: size * 0.46,
          height: size * 0.46,
          decoration: const BoxDecoration(color: Color(0xFFF2C14E), shape: BoxShape.circle),
        ),
        Icon(Icons.all_inclusive_rounded, size: size * 0.34, color: const Color(0xFF1A1405)),
      ],
    ),
  );
}

/// An LP not held: a dashed circle where the coin would be.
class _EmptySlot extends StatelessWidget {
  final double size;
  const _EmptySlot({required this.size});

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: _DashedCircle(context.theme.textTertiary.withValues(alpha: 0.7)));
}

class _DashedCircle extends CustomPainter {
  final Color color;
  _DashedCircle(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 * s
      ..color = color;
    const r = 10.0, dash = 3.0, gap = 2.5;
    final n = (2 * pi * r / (dash + gap)).floor();
    final step = 2 * pi / n;
    final sweep = step * dash / (dash + gap);
    final rect = Rect.fromCircle(center: Offset(12 * s, 12 * s), radius: r * s);
    for (var i = 0; i < n; i++) {
      canvas.drawArc(rect, -pi / 2 + i * step, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(_DashedCircle old) => old.color != color;
}

/// The top bar's LP chip (L0, 2026-12-23): one LP and the count, the same width whatever it is.
/// None left: a dashed circle with "+". Opens the LP sheet.
class CoinChip extends StatelessWidget {
  const CoinChip({super.key});

  @override
  Widget build(BuildContext context) {
    final w = context.model.wallet;
    final none = !w.unlimited && w.coins <= 0;
    return TopBarChip(
      label: w.unlimited ? tr('LP 무제한') : tr('LP {0}개', [w.coins]),
      icon: none ? const _EmptyPlus(size: 22) : const LpCoin(size: 22),
      value: w.unlimited ? '∞' : '${w.coins}',
      dim: none,
      onTap: () => showCoinSheet(context),
    );
  }
}

/// The top bar's energy chip: a charging ring (B7) or, on trial, a battery (B2). Opens the
/// energy sheet. It looks again each minute, as energy fills back.
class EnergyChip extends StatefulWidget {
  const EnergyChip({super.key});

  @override
  State<EnergyChip> createState() => _EnergyChipState();
}

class _EnergyChipState extends State<EnergyChip> {
  late final Timer _tick = Timer.periodic(const Duration(minutes: 1), (_) {
    if (mounted) setState(() {});
  });

  @override
  void initState() {
    super.initState();
    _tick;
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final v = model.energy;
    return TopBarChip(
      label: model.energyUnlimited ? tr('에너지 무제한') : tr('에너지 {0}개', [v]),
      icon: EnergyGlyph(value: v, ring: model.settings.energyRing, size: model.settings.energyRing ? 21 : 26),
      value: model.energyUnlimited ? '∞' : '$v',
      dim: v <= 0,
      onTap: () => showEnergySheet(context),
    );
  }
}

/// A top bar chip: an icon, then a number (the 🔥 chip's rhythm).
class TopBarChip extends StatelessWidget {
  final String label, value;
  final Widget icon;
  final bool dim;
  final VoidCallback onTap;
  const TopBarChip({super.key, required this.label, required this.icon, required this.value, this.dim = false, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      // No pill around it, as 🔥 beside it: icon and number only, apart (Duolingo's top bar).
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Container(
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            icon,
            const SizedBox(width: 5),
            Text(value,
                style: TextStyle(
                    fontSize: 17, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()], color: dim ? t.textTertiary : t.textPrimary)),
          ]),
        ),
      ),
    );
  }
}

/// No LP: a dashed circle with "+" in it.
class _EmptyPlus extends StatelessWidget {
  final double size;
  const _EmptyPlus({required this.size});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return SizedBox.square(
      dimension: size,
      child: Stack(alignment: Alignment.center, children: [
        _EmptySlot(size: size),
        Icon(Icons.add_rounded, size: size * 0.42, color: t.textTertiary),
      ]),
    );
  }
}

const _yellow = Color(0xFFF5C542);
const _ink = Color(0xFF16171B);
const _sale = Color(0xFFE5484D);

/// The colours of the sheets, dark as designed, light from the theme.
({Color row, Color edge, Color track, Color sub, Color dim}) _pal(AppTheme t) => t.isDark
    ? (row: const Color(0xFF24272D), edge: const Color(0xFF2E3137), track: const Color(0xFF3A3D44), sub: const Color(0xFFB0B3BA), dim: const Color(0xFF6B6F78))
    : (row: t.surface, edge: t.stroke, track: const Color(0xFFDDDFE3), sub: t.textSecondary, dim: t.textTertiary);

/// Energy's fill: grey rather than yellow, so the chip does not stand out (Jun, 2026-12-23).
Color _energy(AppTheme t) => t.isDark ? const Color(0xFFC9CCD2) : const Color(0xFF5A5E66);

/// The bolt or number over [_energy].
Color _onEnergy(AppTheme t) => t.isDark ? _ink : Colors.white;

/// Energy as a ring (B7) or a battery (B2), [value] of [Energy.max]. [inside] replaces the bolt
/// (a number, ∞). [size] is the ring's width, or the battery's.
class EnergyGlyph extends StatelessWidget {
  final int value;
  final bool ring;
  final double size;
  final String? inside;
  const EnergyGlyph({super.key, required this.value, required this.ring, required this.size, this.inside});

  @override
  Widget build(BuildContext context) {
    final p = _pal(context.theme);
    final part = (value / Energy.max).clamp(0.0, 1.0);
    if (ring) {
      final bolt = inside == null
          ? Icon(Icons.bolt_rounded, size: size * 0.5, color: value > 0 ? _energy(context.theme) : p.dim)
          : Text(inside!, style: TextStyle(fontSize: size * 0.3, fontWeight: FontWeight.w800, color: context.theme.textPrimary));
      return SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _RingPainter(part, p.track, size * 2.6 / 21, _energy(context.theme)), child: Center(child: bolt)),
      );
    }
    final h = size * 14 / 24;
    final ink = inside != null ? (part > 0.5 ? _onEnergy(context.theme) : context.theme.textPrimary) : (value > 12 ? _onEnergy(context.theme) : value > 0 ? context.theme.textPrimary : p.dim);
    return SizedBox(
      width: size + size * 0.13,
      height: h,
      child: Row(children: [
        SizedBox(
          width: size,
          height: h,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(h * 0.29),
            child: Stack(children: [
              Positioned.fill(child: ColoredBox(color: p.track)),
              Positioned(left: 0, top: 0, bottom: 0, width: size * part, child: ColoredBox(color: _energy(context.theme))),
              Center(
                child: inside == null
                    ? Icon(Icons.bolt_rounded, size: h * 0.72, color: ink)
                    : Text(inside!, style: TextStyle(fontSize: h * 0.55, fontWeight: FontWeight.w800, height: 1, color: ink)),
              ),
            ]),
          ),
        ),
        SizedBox(width: size * 0.03),
        Container(width: size * 0.1, height: h * 0.43, decoration: BoxDecoration(color: part >= 1 ? _energy(context.theme) : p.track, borderRadius: BorderRadius.circular(1.5))),
      ]),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double part, stroke;
  final Color track, fill;
  _RingPainter(this.part, this.track, this.stroke, this.fill);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: (size.width - stroke) / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * pi, false, paint..color = track);
    if (part > 0) canvas.drawArc(rect, -pi / 2, 2 * pi * part, false, paint..color = fill);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.part != part || old.track != track || old.fill != fill;
}

/// [n] LPs, one over another from the left, [gap] apart.
class _LpStack extends StatelessWidget {
  final int n;
  final double size, gap;
  const _LpStack({required this.n, required this.size, required this.gap});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size + gap * (n - 1),
        height: size,
        child: Stack(children: [for (var i = n - 1; i >= 0; i--) Positioned(left: gap * (n - 1 - i), child: LpCoin(size: size, halo: true))]),
      );
}

/// Ways to get LP (the LP chip, or a song added with none left): Premium, 5 LP, energy. Prices
/// only: a tap is a fake door until payments open (QA #108). No sentences (Jun, 2026-12-23).
Future<void> showCoinSheet(BuildContext context) {
  final model = context.readModel;
  final source = model.wallet.canAddSong ? 'coin_chip' : 'out_of_lp';
  model.track('coin_sheet_open', {'source': source});
  return _sheet(context, (c) => _ShopSheet(lp: true, source: source));
}

/// Ways to get energy (the energy chip, or a quiz with none left): Premium, a full charge, +5 for
/// an ad, 5 LP.
Future<void> showEnergySheet(BuildContext context, {String source = 'energy_chip'}) {
  final model = context.readModel;
  model.track('energy_sheet_open', {'source': source});
  return _sheet(context, (c) => _ShopSheet(lp: false, source: source));
}

class _ShopSheet extends StatelessWidget {
  final bool lp;
  final String source;
  const _ShopSheet({required this.lp, required this.source});

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final t = context.theme;
    final p = _pal(t);
    final ring = model.settings.energyRing;
    void open(String item) => showFakeDoor(context, item: item, source: source);
    final energy = model.energy;
    final title = TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: t.textPrimary);

    final lpRow = _Row(icon: const _LpStack(n: 5, size: 34, gap: 4.5), title: tr('LP +5장'), value: '3,000원', onTap: () => open('coins_5'));
    final chargeRow = _Row(
      icon: EnergyGlyph(value: Energy.max, ring: ring, size: ring ? 40 : 38, inside: '${Energy.max}'),
      title: lp ? tr('에너지 충전하기') : tr('충전하기'),
      value: '1,000원',
      onTap: () => open('energy_full'),
    );

    final Widget top;
    if (lp) {
      final w = model.wallet;
      final none = !w.unlimited && w.coins <= 0;
      top = Center(
        child: SizedBox.square(
          dimension: 128,
          child: Stack(clipBehavior: Clip.none, children: [
            Center(child: none ? const _EmptyPlus(size: 120) : const LpCoin(size: 120, halo: true)),
            Positioned(
              right: -2,
              bottom: 0,
              child: Container(
                constraints: const BoxConstraints(minWidth: 30),
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: none ? p.row : (t.isDark ? t.textPrimary : t.surfaceRaised),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(color: t.background, width: 2),
                ),
                child: Text(w.unlimited ? '∞' : '${w.coins}',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: none ? p.dim : (t.isDark ? t.background : t.textPrimary))),
              ),
            ),
          ]),
        ),
      );
    } else {
      final left = model.energyUntilFull;
      top = Column(children: [
        ring
            ? SizedBox.square(
                dimension: 130,
                child: CustomPaint(
                  painter: _RingPainter(energy / Energy.max, p.track, 11, _energy(t)),
                  child: Center(child: Icon(Icons.bolt_rounded, size: 44, color: energy > 0 ? _energy(t) : p.dim)),
                ),
              )
            : _BigBattery(value: energy),
        const SizedBox(height: 12),
        Text.rich(
          TextSpan(children: [
            TextSpan(text: model.energyUnlimited ? '∞' : '$energy'),
            TextSpan(text: ' / ${Energy.max}', style: TextStyle(color: p.dim)),
          ]),
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: t.textPrimary),
        ),
        const SizedBox(height: 4),
        Text(
          left == Duration.zero ? tr('가득 찼어요') : '⚡ ${_hoursMinutes(left)}',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.sub),
        ),
      ]);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _grabber(t),
      const SizedBox(height: 14),
      Text(lp ? 'LP' : tr('에너지'), textAlign: TextAlign.center, style: title),
      const SizedBox(height: 16),
      top,
      const SizedBox(height: 18),
      _PremiumCard(lp: lp, ring: ring, onTap: () => open('premium')),
      const SizedBox(height: 14),
      if (lp) ...[
        lpRow,
        const SizedBox(height: 14),
        chargeRow,
      ] else ...[
        chargeRow,
        const SizedBox(height: 14),
        _Row(
          icon: EnergyGlyph(value: Energy.adGift, ring: ring, size: ring ? 40 : 38, inside: '+${Energy.adGift}'),
          title: tr('에너지 +{0}', [Energy.adGift]),
          value: '▶ ${tr('광고 보기')}',
          onTap: () => open('energy_ad'),
        ),
        const SizedBox(height: 14),
        lpRow,
      ],
      const SizedBox(height: 10),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(tr('다음에 할게요'), style: TextStyle(fontSize: 14, color: p.sub)),
      ),
    ]);
  }
}

/// "6시간 30분 후 가득".
String _hoursMinutes(Duration d) {
  final m = (d.inSeconds / 60).ceil();
  final h = m ~/ 60, r = m % 60;
  final time = h == 0 ? tr('{0}분', [r]) : (r == 0 ? tr('{0}시간', [h]) : tr('{0}시간 {1}분', [h, r]));
  return tr('{0} 후 가득', [time]);
}

class _BigBattery extends StatelessWidget {
  final int value;
  const _BigBattery({required this.value});

  @override
  Widget build(BuildContext context) {
    final p = _pal(context.theme);
    final part = (value / Energy.max).clamp(0.0, 1.0);
    return Row(children: [
      Expanded(
        child: SizedBox(
          height: 44,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: LayoutBuilder(
              builder: (_, box) => Stack(children: [
                Positioned.fill(child: ColoredBox(color: p.track)),
                Positioned(left: 0, top: 0, bottom: 0, width: box.maxWidth * part, child: ColoredBox(color: _energy(context.theme))),
                Positioned(left: 10, top: 0, bottom: 0, child: Icon(Icons.bolt_rounded, size: 26, color: value > 0 ? _onEnergy(context.theme) : p.dim)),
              ]),
            ),
          ),
        ),
      ),
      const SizedBox(width: 3),
      Container(width: 5, height: 16, decoration: BoxDecoration(color: part >= 1 ? _energy(context.theme) : p.track, borderRadius: BorderRadius.circular(2))),
    ]);
  }
}

/// The card that stands out most: Premium, with its price cut in half.
class _PremiumCard extends StatelessWidget {
  final bool lp, ring;
  final VoidCallback onTap;
  const _PremiumCard({required this.lp, required this.ring, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final p = _pal(t);
    final infinite = EnergyGlyph(value: Energy.max, ring: ring, size: ring ? 34 : 32, inside: '∞');
    const lps = _LpStack(n: 3, size: 30, gap: 7);
    final plus = Text('+', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.sub));
    final line = TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: t.textPrimary);
    final lines = lp ? [tr('매주 +LP 3장'), tr('& 에너지 무제한')] : [tr('에너지 무제한'), tr('+LP 3장/주')];
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            gradient: t.isDark
                ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3A3221), Color(0xFF24272D)], stops: [0, 0.6])
                : LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [const Color(0xFFFFF4D6), t.surface], stops: const [0, 0.6]),
            border: Border.all(color: _yellow, width: 1.5),
            boxShadow: [BoxShadow(color: _yellow.withValues(alpha: 0.18), blurRadius: 24, offset: const Offset(0, 8))],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 5),
              color: _yellow,
              child: const Text('VINYLO PREMIUM',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.6, color: _ink)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
              child: Row(children: [
                if (lp) ...[lps, const SizedBox(width: 6), plus, const SizedBox(width: 6), infinite] else ...[infinite, const SizedBox(width: 6), plus, const SizedBox(width: 6), lps],
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final l in lines) Text(l, maxLines: 1, softWrap: false, overflow: TextOverflow.fade, style: line),
                  ]),
                ),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(tr('월 {0}원', ['7,900']), style: TextStyle(fontSize: 11, color: p.dim, decoration: TextDecoration.lineThrough, decorationColor: p.dim)),
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(color: _sale, borderRadius: BorderRadius.circular(4)),
                      child: const Text('-50%', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white)),
                    ),
                  ]),
                  // A darker gold on light, where the yellow would fade into the card.
                  Text(tr('월 {0}원', ['3,900']), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: t.isDark ? _yellow : const Color(0xFFB07F12))),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// One thing to get: its icon, its name, and its price (or "▶ 광고 보기", as quiet as a price).
class _Row extends StatelessWidget {
  final Widget icon;
  final String title, value;
  final VoidCallback onTap;
  const _Row({required this.icon, required this.title, required this.value, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final p = _pal(t);
    return Material(
      color: p.row,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: p.edge)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            SizedBox(width: 56, height: 44, child: Align(alignment: Alignment.centerLeft, child: FittedBox(fit: BoxFit.scaleDown, child: icon))),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.textPrimary))),
            Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: t.textPrimary)),
          ]),
        ),
      ),
    );
  }
}

Future<void> _sheet(BuildContext context, Widget Function(BuildContext) body) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: context.theme.background,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
  builder: (c) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
    child: SafeArea(top: false, child: body(c)),
  ),
);

Widget _grabber(AppTheme t) => Center(
  child: Container(
    width: 40,
    height: 5,
    decoration: BoxDecoration(color: t.stroke, borderRadius: BorderRadius.circular(3)),
  ),
);

/// Something not on sale yet (fake door test): the sheet shows it as ready; a tap tells the user
/// it is still being made, thanks them, takes feedback ("보내기") and asks whether to tell them
/// when it opens. Feedback and "알려주세요" are each a record; a tap with neither is one too.
/// Notifications are asked for here once more if not allowed (see AppModel.notifyWhenOpen).
Future<void> showFakeDoor(BuildContext context, {required String item, required String source}) async {
  final model = context.readModel;
  final tapId = newUUID();
  model.track('fake_door_tap', {'item': item, 'source': source});
  var sent = false;
  final notify = await showDialog<bool>(
    context: context,
    builder: (_) => _FakeDoorDialog(
      onFeedback: (text) {
        sent = true;
        model.track('fake_door_feedback', {'item': item, 'source': source});
        return model.noteInterest(item, source: source, tapId: tapId, comment: text);
      },
    ),
  );
  if (notify == true) {
    final viaPush = await model.notifyWhenOpen(item, source: source, tapId: tapId);
    model.showBanner(AppBanner(viaPush ? tr('준비되면 알림으로 알려드릴게요.') : tr('준비되면 앱에서 알려드릴게요.')));
  } else if (!sent) {
    await model.noteInterest(item, source: source, tapId: tapId);
  }
}

class _FakeDoorDialog extends StatefulWidget {
  final Future<void> Function(String) onFeedback;
  const _FakeDoorDialog({required this.onFeedback});
  @override
  State<_FakeDoorDialog> createState() => _FakeDoorDialogState();
}

class _FakeDoorDialogState extends State<_FakeDoorDialog> {
  final _text = TextEditingController();
  bool _busy = false, _sent = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    await widget.onFeedback(_text.text.trim());
    if (mounted) {
      setState(() {
        _busy = false;
        _sent = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return AlertDialog(
      title: Text(tr('아직 준비 중이에요')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('Vinylo를 좋아해 주셔서 고마워요!\n더 좋은 모습으로 곧 열게요.'), style: TextStyle(fontSize: 14, height: 1.5, color: t.textSecondary)),
            const SizedBox(height: 14),
            if (_sent)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: t.surfaceRaised, borderRadius: BorderRadius.circular(12)),
                child: Row(
                  children: [
                    Icon(Icons.check_circle_rounded, size: 20, color: t.brandInk),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(tr('의견 고마워요! 꼭 읽어볼게요.'), style: TextStyle(fontSize: 14, color: t.textPrimary)),
                    ),
                  ],
                ),
              )
            else ...[
              TextField(
                controller: _text,
                minLines: 2,
                maxLines: 4,
                maxLength: 500,
                decoration: InputDecoration(hintText: tr('바라는 점이 있다면 들려주세요'), border: const OutlineInputBorder(), counterText: ''),
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(onPressed: _busy || _text.text.trim().isEmpty ? null : _send, child: Text(tr('피드백 보내기'))),
              ),
            ],
            const SizedBox(height: 16),
            Text(
              tr('준비되면 알려드릴까요?'),
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.textPrimary),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('괜찮아요'))),
        TextButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('알려주세요'))),
      ],
    );
  }
}

/// A coupon from a friend: its LP go straight into the wallet.
Future<void> showCouponDialog(BuildContext context) => showDialog<void>(context: context, builder: (_) => const _CouponDialog());

class _CouponDialog extends StatefulWidget {
  const _CouponDialog();
  @override
  State<_CouponDialog> createState() => _CouponDialogState();
}

class _CouponDialogState extends State<_CouponDialog> {
  final _code = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _use() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await context.readModel.redeemCoupon(_code.text);
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context);
    } else {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(tr('쿠폰 입력')),
      content: TextField(
        controller: _code,
        autofocus: true,
        textCapitalization: TextCapitalization.characters,
        decoration: InputDecoration(hintText: tr('쿠폰 번호'), errorText: _error, errorMaxLines: 3),
        onSubmitted: (_) => _busy ? null : _use(),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('취소'))),
        TextButton(onPressed: _busy ? null : _use, child: Text(tr('사용하기'))),
      ],
    );
  }
}
