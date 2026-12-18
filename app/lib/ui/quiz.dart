import 'package:flutter/material.dart' hide Route;

import '../app/app_model.dart';
import '../app/i18n.dart';
import '../app/screen_tracker.dart';
import '../app/theme.dart';
import '../core/models.dart';
import '../core/quiz.dart';
import 'components.dart';
import 'covers.dart';
import 'quiz_session.dart';

/// Quiz tab (Notion b/d): questions from the user's own songs, in three stages. Finishing every
/// stage conquers the song. The three songs to go on with stand on top, the rest below.
class QuizHomeView extends StatelessWidget {
  const QuizHomeView({super.key});

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final t = context.theme;
    final songs = model.collection.songsNewestFirst.where((s) => model.canQuiz(s.id)).toList();
    // Songs already begun first, then the newest; a conquered song waits below.
    final open = songs.where((s) => model.quiz.level(s.id) < QuizBuilder.levels).toList();
    final now = [...open.where((s) => model.quiz.level(s.id) > 0), ...open.where((s) => model.quiz.level(s.id) == 0)].take(3).toList();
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
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < 3; i++) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(child: i < now.length ? FadeIn(index: i, child: _SongQuizCard(song: now[i])) : const SizedBox()),
                  ],
                ],
              ),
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

Widget _cover(Song song) => song.coverPath != null ? CoverArt(path: song.coverPath, radius: 2) : GeneratedCover(seed: song.id, label: song.title);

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
              AspectRatio(aspectRatio: 1, child: _cover(song)),
              const SizedBox(height: 8),
              Text(
                song.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: t.textPrimary),
              ),
              Text(tr('{0}단계', [level + 1]), style: TextStyle(fontSize: 12, color: t.textTertiary)),
              const SizedBox(height: 8),
              _Stages(level),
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
                child: _cover(song),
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
                    const SizedBox(height: 6),
                    SizedBox(width: 92, child: _Stages(level)),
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
