import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../components.dart' show CoverArt;
import '../covers.dart';
import '../phrase/caption_widgets.dart' show monthName;
import '../vintage/vintage.dart';

// A conquered song as the gallery, My page and the conquered screen show it. The widgets take
// [GalleryEntry], not the model.

class GalleryEntry {
  final String songID, title, artist;
  final DateTime conqueredAt;

  /// 1 for the first song conquered.
  final int number;

  /// The stored cover; null draws the generated cover.
  final String? coverPath;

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
    this.coverPath,
    required this.tone,
    this.savedLines = 0,
    this.restedDays = 0,
  });

  /// Not reviewed for two weeks: it gathers dust until the next review.
  bool get dusty => restedDays >= 14;
}

const _gold = Color(0xFFE3B341);

String galleryDate(DateTime d) => I18n.lang == 'en'
    ? '${monthName(d.month).substring(0, 3)} ${d.day}, ${d.year}'
    : '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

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
          SizedBox(width: size, height: size, child: GoldDisc(entry)),
        ]),
      );
}

/// The record by itself, filling its box.
class GoldDisc extends StatelessWidget {
  final GalleryEntry entry;
  const GoldDisc(this.entry, {super.key});

  @override
  Widget build(BuildContext context) => entry.dusty ? ColorFiltered(colorFilter: Vintage.dusty, child: _disc()) : _disc();

  Widget _disc() => CustomPaint(
        painter: const _GoldRecord(),
        child: FractionallySizedBox(
          widthFactor: 0.36,
          heightFactor: 0.36,
          child: ClipOval(
            // A drawn cover's title would be cut by the circle.
            child: entry.coverPath == null ? GeneratedCover(seed: entry.songID, radius: 0) : CoverArt(path: entry.coverPath, radius: 0),
          ),
        ),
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
