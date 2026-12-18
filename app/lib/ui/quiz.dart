import 'dart:math';

import 'package:flutter/material.dart' hide Route;

import '../app/app_model.dart';
import '../app/i18n.dart';
import '../app/platform_services.dart';
import '../app/screen_tracker.dart';
import '../app/theme.dart';
import '../core/models.dart';
import '../core/quiz.dart';
import 'components.dart';
import 'covers.dart';
import 'quiz_kinds.dart';
import 'quiz_session.dart';

/// Quiz tab (Notion b/d): questions from the user's own songs, in three stages. Finishing every
/// stage conquers the song. The three songs to go on with stand on top, the rest below.
class QuizHomeView extends StatelessWidget {
  const QuizHomeView({super.key});

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    if (model.settings.quizByKind) return const QuizKindsView();
    final t = context.theme;
    final across = model.settings.quizTwoAcross ? 2 : 3;
    final songs = model.collection.songsNewestFirst.where((s) => model.canQuiz(s.id)).toList();
    // Songs already begun first, then the newest; a conquered song waits below.
    final open = songs.where((s) => model.quiz.level(s.id) < QuizBuilder.levels).toList();
    final now = [...open.where((s) => model.quiz.level(s.id) > 0), ...open.where((s) => model.quiz.level(s.id) == 0)].take(across == 2 ? 4 : 3).toList();
    final rest = songs.where((s) => !now.contains(s)).toList();
    final conquered = model.collection.songs.where((s) => s.isConquered).length;
    return Scaffold(
      appBar: AppBar(title: Text(tr('퀴즈'))),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(12)),
            child: Row(
              children: [
                _stat(t, tr('{0}일', [model.streak]), tr('연속 학습')),
                _stat(t, tr('{0}곡', [conquered]), tr('정복한 노래')),
                _stat(t, tr('{0}곡', [songs.length]), tr('풀 수 있는 노래')),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (songs.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 32),
              child: Column(
                children: [
                  Icon(Icons.quiz_outlined, size: 40, color: t.textTertiary),
                  const SizedBox(height: 12),
                  Text(
                    tr('노래를 추가하면 그 가사로 퀴즈를 풀 수 있어요'),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 15, color: t.textSecondary),
                  ),
                  const SizedBox(height: 20),
                  SecondaryButton(
                    tr('노래 추가하기'),
                    icon: Icons.add,
                    onPressed: () {
                      model.selectTab(AppTab.library);
                      model.openAdd();
                    },
                  ),
                ],
              ),
            )
          else ...[
            if (now.isNotEmpty) ...[
              _heading(t, tr('지금 풀 곡')),
              for (var row = 0; row < now.length; row += across) ...[
                if (row > 0) const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = row; i < row + across; i++) ...[
                      if (i > row) const SizedBox(width: 10),
                      Expanded(child: i < now.length ? FadeIn(index: i, child: _SongQuizCard(song: now[i])) : const SizedBox()),
                    ],
                  ],
                ),
              ],
              const SizedBox(height: 24),
            ],
            if (rest.isNotEmpty) _heading(t, tr('다른 노래')),
            for (final (i, s) in rest.indexed)
              FadeIn(
                index: i + now.length,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _SongQuizRow(song: s),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _heading(AppTheme t, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: t.textPrimary),
    ),
  );

  Widget _stat(AppTheme t, String value, String label) => Expanded(
    child: Column(
      children: [
        Text(
          value,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: t.textPrimary),
        ),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 12, color: t.textTertiary)),
      ],
    ),
  );
}

/// The stages done, as three short bars.
class _Stages extends StatelessWidget {
  final int done;
  const _Stages(this.done);

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Row(
      children: [
        for (var i = 1; i <= QuizBuilder.levels; i++)
          Expanded(
            child: Container(
              height: 6,
              margin: EdgeInsets.only(right: i < QuizBuilder.levels ? 4 : 0),
              decoration: BoxDecoration(color: i <= done ? t.brand : t.surfaceRaised, borderRadius: BorderRadius.circular(3)),
            ),
          ),
      ],
    );
  }
}

/// A song on the quiz tab: its album cover, or a record with the cover in the middle (실험중), the
/// [stages] done around it when they are shown there.
class QuizCover extends StatelessWidget {
  final Song song;
  final int? stages;
  const QuizCover(this.song, {super.key, this.stages});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final s = context.model.settings;
    // The photo's file may be gone; as on the home, a drawn cover stands in then.
    final photo = song.coverPath != null && CoverStore.file(song.coverPath!).existsSync();
    final cover = photo ? CoverArt(path: song.coverPath, radius: 2) : GeneratedCover(seed: song.id, label: song.title);
    if (!s.quizRecord) return cover;
    final done = s.quizRing ? stages : null;
    return AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.maxWidth;
          final line = max(1.5, size * 0.0225);
          final disc = size - (done == null ? 0 : line * 5);
          final record = Stack(
            alignment: Alignment.center,
            children: [
              if (done != null) CustomPaint(size: Size.square(size), painter: _StageRing(done: done, width: line, rest: t.textTertiary.withValues(alpha: 0.45))),
              CustomPaint(size: Size.square(disc), painter: const _RecordPainter()),
              Container(
                width: disc * _RecordPainter.label,
                height: disc * _RecordPainter.label,
                padding: EdgeInsets.all(max(0.8, disc * 0.007)),
                decoration: const BoxDecoration(color: Color(0xFFF2F0EA), shape: BoxShape.circle),
                child: ClipOval(child: photo ? cover : _DrawnLabel(song.id)),
              ),
            ],
          );
          if (done == null) return record;
          return Semantics(label: tr('{0}단계 중 {1}단계 완료', [QuizBuilder.levels, done]), child: record);
        },
      ),
    );
  }
}

/// A drawn cover as a record's label: the middle two thirds of its disc fill the circle, without the
/// dark square around it and the title, which the circle would cut.
class _DrawnLabel extends StatelessWidget {
  final String seed;
  const _DrawnLabel(this.seed);

  static const _shown = 2 / 3;

  @override
  Widget build(BuildContext context) => FractionalTranslation(
    // The scale keeps the disc's middle where it is, a little above the cover's.
    translation: const Offset(0, 0.5 - CoverPainter.discAt),
    child: Transform.scale(
      scale: 0.5 / (CoverPainter.discRadius * _shown),
      alignment: const Alignment(0, CoverPainter.discAt * 2 - 1),
      child: GeneratedCover(seed: seed, radius: 0),
    ),
  );
}

/// A plain black record, as in the reference: no light streaks, only rings a shade apart, and a deeper
/// black around the photo in its middle.
class _RecordPainter extends CustomPainter {
  const _RecordPainter();

  /// The photo's part of the record's width.
  static const label = 0.52;

  static const _black = Color(0xFF0B0B0B);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(
      c + Offset(0, r * 0.03),
      r,
      Paint()
        ..color = const Color(0x40000000)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.05),
    );
    canvas.drawCircle(c, r, Paint()..color = _black);
    final ring = Paint()..style = PaintingStyle.stroke;
    // The rim, a little lighter so the record stands off a dark card.
    canvas.drawCircle(c, r - 0.5, ring..strokeWidth = 1..color = const Color(0xFF242424));
    // Between tracks the surface is smooth.
    for (final at in const [0.70, 0.80, 0.90]) {
      canvas.drawCircle(c, r * at, ring..strokeWidth = max(0.5, r * 0.008)..color = const Color(0xFF151515));
    }
    canvas.drawCircle(c, r * (label + 0.07), Paint()..color = const Color(0xFF030303));
  }

  @override
  bool shouldRepaint(_RecordPainter old) => false;
}

/// The stages around a record: clockwise from the top, a yellow stretch for each one done. All of
/// them done, it is one gold circle.
class _StageRing extends CustomPainter {
  final int done;
  final double width;
  final Color rest;
  const _StageRing({required this.done, required this.width, required this.rest});

  static const yellow = Color(0xFFFFD43B);
  static const _gold = [Color(0xFFF3D27A), Color(0xFFC9932E), Color(0xFFF7DE95), Color(0xFFB98222), Color(0xFFF3D27A)];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(width / 2);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = width;
    if (done >= QuizBuilder.levels) {
      canvas.drawOval(rect, line..shader = const SweepGradient(colors: _gold).createShader(rect));
      return;
    }
    const part = 2 * pi / QuizBuilder.levels;
    // The round ends reach over the stretch by half the line each.
    final gap = width * 3.4 / (rect.width / 2);
    for (var i = 0; i < QuizBuilder.levels; i++) {
      canvas.drawArc(rect, -pi / 2 + part * i + gap / 2, part - gap, false, line..color = i < done ? yellow : rest);
    }
  }

  @override
  bool shouldRepaint(_StageRing old) => old.done != done || old.width != width || old.rest != rest;
}

/// One of the three songs on top: its cover, and the stage a tap starts.
class _SongQuizCard extends StatelessWidget {
  final Song song;
  const _SongQuizCard({required this.song});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final level = context.model.quiz.level(song.id);
    return Material(
      color: t.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => openQuiz(context, song.id, level + 1),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(aspectRatio: 1, child: QuizCover(song, stages: level)),
              const SizedBox(height: 8),
              Text(
                song.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: t.textPrimary),
              ),
              Text(tr('{0}단계', [level + 1]), style: TextStyle(fontSize: 12, color: t.textTertiary)),
              if (!context.model.settings.quizRing) ...[const SizedBox(height: 8), _Stages(level)],
            ],
          ),
        ),
      ),
    );
  }
}

class _SongQuizRow extends StatelessWidget {
  final Song song;
  const _SongQuizRow({required this.song});

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final t = context.theme;
    final level = model.quiz.level(song.id);
    final done = level >= QuizBuilder.levels;
    final next = done ? QuizBuilder.levels : level + 1;
    return Material(
      color: t.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => openQuiz(context, song.id, next),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              SizedBox(
                width: 52,
                height: 52,
                child: QuizCover(song, stages: level),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      song.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.textPrimary),
                    ),
                    Text(
                      song.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: t.textTertiary),
                    ),
                    if (!model.settings.quizRing) ...[const SizedBox(height: 6), SizedBox(width: 92, child: _Stages(level))],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: done ? t.gold.withValues(alpha: 0.2) : t.accent, borderRadius: BorderRadius.circular(99)),
                child: Text(
                  done ? tr('정복 👑') : tr('{0}단계', [next]),
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: done ? t.gold : t.onAccent),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

void openQuiz(BuildContext context, String songID, int level) => Navigator.of(context).push(
  MaterialPageRoute(
    fullscreenDialog: true,
    settings: ScreenTracker.named('quiz_level_$level'),
    builder: (_) => QuizSessionView(songID: songID, level: level),
  ),
);
