import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import '../app/app_model.dart';
import '../app/i18n.dart';
import '../core/models.dart';
import 'components.dart';
import 'covers.dart';
import 'music_app_dialog.dart';
import 'player_controls.dart' show lineStepTarget;

/// 퀴즈 미니 플레이어 D안 (실험중, 2026-12-23): the quiz's song along the top. A record cut off
/// on the left turns (7 s a turn) while the song plays, with a tonearm on it; the title, the artist
/// and stage, and play with the previous and next lyric line beside it.
class QuizMiniPlayer extends StatefulWidget {
  final Song song;
  final String subtitle;
  const QuizMiniPlayer({super.key, required this.song, required this.subtitle});

  static const height = 64.0;

  @override
  State<QuizMiniPlayer> createState() => _QuizMiniPlayerState();
}

class _QuizMiniPlayerState extends State<QuizMiniPlayer> with TickerProviderStateMixin {
  late final _spin = AnimationController(vsync: this, duration: const Duration(seconds: 7));
  late final _arm = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));
  Timer? _tick;
  bool? _wasPlaying;

  @override
  void initState() {
    super.initState();
    // A play or pause asked for here can settle without a notice from the music app.
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _spin.dispose();
    _arm.dispose();
    super.dispose();
  }

  /// The record turns and the arm comes down only while the song plays; paused, the record stops
  /// where it is and the arm lifts off.
  void _follow(bool playing, bool still) {
    if (playing == _wasPlaying) return;
    _wasPlaying = playing;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (still) {
        _spin.stop();
        _arm.value = playing ? 1 : 0;
      } else if (playing) {
        _spin.repeat();
        _arm.animateTo(1, curve: Curves.easeOut);
      } else {
        _spin.stop();
        _arm.animateTo(0, duration: const Duration(milliseconds: 500), curve: Curves.easeOut);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final song = widget.song;
    final lines = model.collection.linesFor(song.id);
    final position = model.positionOf(song);
    final active = position != null;
    final playing = active && model.isPlayingSong(song);
    final still = MediaQuery.of(context).disableAnimations;
    _follow(playing, still);
    // Lines move only where Vinylo can move the music app (Android, iOS Apple Music).
    final byLine = !model.playsElsewhere && song.lyricsType == LyricsType.synced && lines.any((l) => l.start != null);

    void step(bool forward) {
      final target = lineStepTarget(song, lines, position ?? 0, forward);
      if (target == null) return;
      if (model.seekSong(song, target)) showMusicAppDialog(context, song);
    }

    return Semantics(
      container: true,
      child: Container(
        height: QuizMiniPlayer.height,
        decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF1B1D21), Color(0xFF24272D)])),
        child: ClipRect(
          child: Stack(children: [
            Positioned(
              left: -62,
              top: -28,
              width: 120,
              height: 120,
              child: ExcludeSemantics(
                child: Stack(children: [
                  Positioned.fill(child: RotationTransition(turns: _spin, child: _Record(song: song))),
                  // The light stays where it is while the record turns.
                  const Positioned.fill(child: CustomPaint(painter: _ShinePainter())),
                ]),
              ),
            ),
            Positioned(
              left: 0,
              top: 0,
              width: 86,
              height: QuizMiniPlayer.height,
              child: ExcludeSemantics(
                child: ClipRect(child: AnimatedBuilder(animation: _arm, builder: (_, _) => CustomPaint(painter: _ArmPainter(_arm.value)))),
              ),
            ),
            Positioned.fill(
              left: 86,
              right: 12,
              child: Row(children: [
                Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, height: 18 / 14, fontWeight: FontWeight.w800, color: Color(0xFFF3F4F5))),
                    const SizedBox(height: 2),
                    Text(widget.subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, height: 14 / 11, color: Color(0xFF9A9EA6))),
                  ]),
                ),
                const SizedBox(width: 8),
                if (byLine) ...[
                  _Round(label: tr('이전 줄'), onTap: active ? () => step(false) : null, child: const CustomPaint(size: Size(16, 12), painter: _LineStepPainter(false))),
                  const SizedBox(width: 6),
                ],
                _Round(
                  label: playing ? tr('일시정지') : tr('재생'),
                  light: true,
                  onTap: () {
                    if (model.togglePlaySong(song)) showMusicAppDialog(context, song);
                  },
                  child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 18, color: const Color(0xFF16171B)),
                ),
                if (byLine) ...[
                  const SizedBox(width: 6),
                  _Round(label: tr('다음 줄'), onTap: active ? () => step(true) : null, child: const CustomPaint(size: Size(16, 12), painter: _LineStepPainter(true))),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// A round button of the player, 28 across.
class _Round extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool light;
  final Widget child;
  const _Round({required this.label, required this.onTap, required this.child, this.light = false});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        enabled: onTap != null,
        label: label,
        excludeSemantics: true,
        child: Opacity(
          opacity: onTap == null ? 0.4 : 1,
          child: Material(
            color: light ? const Color(0xFFF3F4F5) : const Color(0xFF2A2D33),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(width: 28, height: 28, child: Center(child: child)),
            ),
          ),
        ),
      );
}

/// A nearly pure black record with a few very thin rings, and the album cover as its label with a
/// light rim and a small hole.
class _Record extends StatelessWidget {
  final Song song;
  const _Record({required this.song});

  @override
  Widget build(BuildContext context) => Stack(alignment: Alignment.center, children: [
        const Positioned.fill(child: CustomPaint(painter: _BlackRecordPainter())),
        Container(
          width: 120 * 0.36 + 2,
          height: 120 * 0.36 + 2,
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: const Color(0xBFECF0EC), width: 1)),
          child: ClipOval(child: song.coverPath != null ? CoverArt(path: song.coverPath, radius: 0) : GeneratedCover(seed: song.id, radius: 0)),
        ),
        Container(width: 4, height: 4, decoration: const BoxDecoration(color: Color(0xFF070708), shape: BoxShape.circle)),
      ]);
}

class _BlackRecordPainter extends CustomPainter {
  const _BlackRecordPainter();

  /// The thin rings, as fractions of the radius, with their white's opacity.
  static const _rings = [(0.97, 0.06), (0.86, 0.05), (0.74, 0.07), (0.60, 0.05), (0.50, 0.04)];

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFF070708));
    // The dead wax around the label (with its 3 px black band), and its thin edge.
    canvas.drawCircle(c, r * 0.46, Paint()..color = const Color(0xFF050506));
    canvas.drawCircle(c, r * 0.46, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6
      ..color = const Color(0xFF111113));
    for (final (f, a) in _rings) {
      canvas.drawCircle(c, r * f, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.5
        ..color = Colors.white.withValues(alpha: a));
    }
  }

  @override
  bool shouldRepaint(_BlackRecordPainter old) => false;
}

/// The light on the record, fixed while the record turns: very soft, white 10% top right and 5% on
/// the other side, not on the label.
class _ShinePainter extends CustomPainter {
  const _ShinePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = size.shortestSide / 2;
    final ring = Path()
      ..fillType = PathFillType.evenOdd
      ..addOval(Rect.fromCircle(center: rect.center, radius: r))
      ..addOval(Rect.fromCircle(center: rect.center, radius: r * 0.46));
    canvas.drawPath(
      ring,
      Paint()
        ..shader = SweepGradient(
          colors: [
            Colors.transparent,
            Colors.white.withValues(alpha: 0.05),
            Colors.transparent,
            Colors.transparent,
            Colors.white.withValues(alpha: 0.10),
            Colors.transparent,
          ],
          stops: const [0.25, 0.375, 0.5, 0.75, 0.875, 1.0],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_ShinePainter old) => false;
}

/// The tonearm, an ordinary long one of which only the end shows: its pivot is above the player,
/// off screen, and the silver arm comes straight down just right of the record, to a black
/// headshell turned toward it whose needle rests on the outer grooves. [down] 0 is off the record
/// (turned out to the right around the pivot, still beside it), 1 on it.
class _ArmPainter extends CustomPainter {
  final double down;
  const _ArmPainter(this.down);

  static const _x = 60.0; // the arm, just right of the record's edge
  static const _end = 30.0; // where the arm ends and the joint begins
  static const _pivot = Offset(_x, -60);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(_pivot.dx, _pivot.dy);
    canvas.rotate(-14 * pi / 180 * (1 - down));
    canvas.translate(-_pivot.dx, -_pivot.dy);
    // A soft shadow down and to the right, then the arm.
    canvas.drawLine(const Offset(_x + 1.5, -2), const Offset(_x + 1.5, _end + 2), Paint()
      ..strokeWidth = 3
      ..color = Colors.black.withValues(alpha: 0.35)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5));
    canvas.drawLine(
      const Offset(_x, -2),
      const Offset(_x, _end),
      Paint()
        ..strokeWidth = 2.6
        ..shader = const LinearGradient(colors: [Color(0xFF7D8189), Color(0xFFEEF0F3), Color(0xFF8A8E96)])
            .createShader(const Rect.fromLTWH(_x - 1.3, 0, 2.6, 1)),
    );
    // The joint.
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(_x - 2, _end - 1, 4, 6), const Radius.circular(1.2)), Paint()..color = const Color(0xFF1E2024));
    // The headshell, turned 30° toward the record, and its needle on the outer grooves.
    canvas.save();
    canvas.translate(_x - 5, _end + 7);
    canvas.rotate(30 * pi / 180);
    final shell = Rect.fromCenter(center: Offset.zero, width: 10, height: 13);
    canvas.drawRRect(
      RRect.fromRectAndRadius(shell, const Radius.circular(2)),
      Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF3A3C42), Color(0xFF16171B)]).createShader(shell),
    );
    canvas.drawLine(const Offset(0, 6.5), const Offset(0, 9), Paint()
      ..strokeWidth = 1.2
      ..color = const Color(0xFFC9CCD2));
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ArmPainter old) => old.down != down;
}

/// "이전 가사" / "다음 가사": a chevron with three lyric lines beside it.
class _LineStepPainter extends CustomPainter {
  final bool forward;
  const _LineStepPainter(this.forward);

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFFF3F4F5)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.save();
    if (forward) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final h = size.height;
    canvas.drawPath(Path()
      ..moveTo(4.5, h * 0.2)
      ..lineTo(1, h / 2)
      ..lineTo(4.5, h * 0.8), p);
    for (final (y, w) in [(h * 0.2, 9.0), (h / 2, 7.0), (h * 0.8, 9.0)]) {
      canvas.drawLine(Offset(7, y), Offset(7 + w, y), p);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LineStepPainter old) => old.forward != forward;
}
