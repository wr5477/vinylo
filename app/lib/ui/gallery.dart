import 'package:flutter/material.dart' hide Route;
import 'package:flutter/services.dart';

import '../app/app_model.dart';
import '../app/i18n.dart';
import '../app/platform_services.dart';
import '../app/theme.dart';
import '../core/models.dart';
import '../core/quiz.dart';
import 'components.dart';
import 'covers.dart';
import 'gallery/gallery_styles.dart';
import 'phrase/phrase_share_card.dart' show coverTone, seedTone;
import 'quiz.dart';
import 'settings.dart' show showCertificate;
import 'share_image.dart';
import 'song_actions.dart';

/// Debug preview: --dart-define=VINYLO_GALLERY_DEMO=true shows every song as if conquered (one
/// every three days, oldest first). Display only; nothing is saved.
const _demo = bool.fromEnvironment('VINYLO_GALLERY_DEMO');

/// The conquered songs as the gallery shows them, in the order they were conquered.
List<GalleryEntry> galleryEntries(AppModel model) {
  final now = DateTime.now();
  var songs = [for (final s in model.collection.songs) if (s.conqueredAt case final at?) (s, at)]..sort((a, b) => a.$2.compareTo(b.$2));
  if (_demo) {
    final all = model.collection.songsNewestFirst.reversed.toList();
    songs = [for (final (i, s) in all.indexed) (s, now.subtract(Duration(days: (all.length - 1 - i) * 3)))];
  }
  return [for (final (i, (song, at)) in songs.indexed) _entry(model, song, at, i + 1, now)];
}

GalleryEntry _entry(AppModel model, Song song, DateTime at, int number, DateTime now) {
  final reviewed = model.quiz.reviewedAt(song.id);
  final last = reviewed != null && reviewed.isAfter(at) ? reviewed : at;
  return GalleryEntry(
    songID: song.id,
    title: song.title,
    artist: song.artist,
    conqueredAt: at.toLocal(),
    number: number,
    cover: song.coverPath == null ? null : CoverArt(path: song.coverPath, radius: 2),
    tone: _tones[song.coverPath] ?? seedTone(song.id),
    savedLines: model.collection.phrases.where((p) => p.songID == song.id).length,
    restedDays: now.difference(last).inDays,
  );
}

/// The colour of each stored cover, read once while the app is open.
final _tones = <String, Color>{};

/// The gallery tab (QA #78, #140): the LPs conquered, on shelves or as a stage map.
class GalleryView extends StatefulWidget {
  const GalleryView({super.key});
  @override
  State<GalleryView> createState() => _GalleryViewState();
}

class _GalleryViewState extends State<GalleryView> {
  final _next = GlobalKey();
  bool _reading = false;

  /// The map opened, or an LP arrived on it: the next stage is scrolled into view once.
  bool _toNext = true;

  Future<void> _readTones(AppModel model) async {
    if (_reading) return;
    final paths = {for (final s in model.collection.songs) if (s.isConquered || _demo) ?s.coverPath}..removeAll(_tones.keys);
    if (paths.isEmpty) return;
    _reading = true;
    for (final p in paths) {
      try {
        _tones[p] = await coverTone(await CoverStore.file(p).readAsBytes());
      } catch (_) {
        _tones[p] = const Color(0xFF6B645A); // not asked for again
      }
    }
    _reading = false;
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final p = ShelfPalette.of(context);
    final entries = galleryEntries(model);
    _readTones(model);
    final map = model.settings.galleryMap;
    final arrival = model.selectedTab == AppTab.gallery ? model.galleryArrival : null;
    if (arrival != null) _toNext = true;
    if (map && _toNext && model.selectedTab == AppTab.gallery) {
      _toNext = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final at = _next.currentContext;
        if (at != null && at.mounted) Scrollable.ensureVisible(at, alignment: 0.6, duration: const Duration(milliseconds: 400), curve: Curves.easeOutCubic);
      });
    }
    void arrived() => model.galleryArrival = null;
    final rested = entries.where((e) => e.faded).length;
    return Scaffold(
      backgroundColor: p.wall,
      appBar: AppBar(
        backgroundColor: p.wall,
        foregroundColor: p.ink,
        surfaceTintColor: Colors.transparent,
        systemOverlayStyle: context.theme.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        title: Text(tr('갤러리'), style: TextStyle(color: p.ink)),
        actions: [
          if (entries.isNotEmpty)
            IconButton(tooltip: tr('자랑하기'), icon: const Icon(Icons.ios_share_rounded, size: 22), onPressed: () => showStoryShare(context, ShelfPoster(entries))),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 32 + MediaQuery.paddingOf(context).bottom),
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              _styles(model, p, map),
              Text(
                map && entries.isNotEmpty
                    ? tr('다음 구역까지 {0}곡', [StageMapGallery.perZone - entries.length % StageMapGallery.perZone])
                    : tr('LP {0}장', [entries.length]),
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: p.inkSoft),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (rested > 0) ...[
            // To the one left alone the longest.
            Material(
              color: p.line,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _review(model, entries),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  child: Row(children: [
                    Icon(Icons.history_rounded, size: 18, color: p.ink),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(keepWords(tr('색이 바랜 LP {0}장, 복습하면 다시 반짝여요', [rested])), style: TextStyle(letterSpacing: 0, fontSize: 13, height: 1.4, color: p.ink)),
                    ),
                    Icon(Icons.chevron_right_rounded, size: 20, color: p.inkSoft),
                  ]),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (map)
            StageMapGallery(
              entries: entries,
              onTap: (e) => _open(model, e),
              onNext: () => _continue(model),
              arrival: arrival,
              onArrived: arrived,
              nextKey: _next,
            )
          else
            Opacity(
              opacity: entries.isEmpty ? 0.55 : 1,
              child: ShelfGallery(entries: entries, palette: p, onTap: (e) => _open(model, e), arrival: arrival, onArrived: arrived),
            ),
          // A shelf with little on it goes on with the next song.
          if (entries.isEmpty || (!map && entries.length <= 3)) ..._nextSong(model, p, first: entries.isEmpty),
        ],
      ),
    );
  }

  Widget _styles(AppModel model, ShelfPalette p, bool map) {
    Widget seg(IconData icon, String label, bool value) {
      final on = map == value;
      final color = on ? p.wall : p.ink.withValues(alpha: 0.7);
      return Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            _toNext = value;
            model.updateSettings((s) => s.galleryMap = value);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            decoration: BoxDecoration(color: on ? p.ink : p.ink.withValues(alpha: 0), borderRadius: BorderRadius.circular(99)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 5),
              Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: color))),
            ]),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(color: p.ink.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: seg(Icons.shelves, tr('선반'), false)), Flexible(child: seg(Icons.flag_rounded, tr('스테이지'), true))]),
    );
  }

  /// The song nearest to being conquered: the furthest stage, then the newest.
  Song? _nearest(AppModel model) {
    Song? best;
    for (final s in model.collection.songsNewestFirst) {
      if (s.isConquered || !model.canQuiz(s.id)) continue;
      if (best == null || model.quiz.level(s.id) > model.quiz.level(best.id)) best = s;
    }
    return best;
  }

  void _continue(AppModel model) {
    final song = _nearest(model);
    song == null ? model.selectTab(AppTab.quiz) : openSongQuiz(context, song);
  }

  void _review(AppModel model, List<GalleryEntry> entries) {
    final faded = entries.where((e) => e.faded && model.canQuiz(e.songID)).toList()..sort((a, b) => b.restedDays.compareTo(a.restedDays));
    if (faded.isNotEmpty) openReview(context, faded.first.songID);
  }

  List<Widget> _nextSong(AppModel model, ShelfPalette p, {required bool first}) {
    final song = _nearest(model);
    if (!first && song == null) return const [];
    final level = song == null ? 0 : model.quiz.level(song.id);
    return [
      const SizedBox(height: 8),
      Text(keepWords(first ? tr('첫 LP를 정복하면 여기에 꽂혀요') : tr('다음 LP는 이 노래 어때요?')),
          textAlign: first ? TextAlign.center : TextAlign.start, style: TextStyle(letterSpacing: 0, fontSize: 16, fontWeight: FontWeight.w700, color: p.ink)),
      SizedBox(height: first ? 20 : 12),
      if (song != null)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            SizedBox(
              width: 52,
              height: 52,
              child: song.coverPath != null ? CoverArt(path: song.coverPath, radius: 6) : GeneratedCover(seed: song.id, radius: 6),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(song.title,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: p.ink)),
                Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: p.inkSoft)),
                const SizedBox(height: 8),
                Row(children: [
                  for (var i = 0; i < QuizBuilder.levels; i++)
                    Expanded(
                      child: Container(
                        height: 5,
                        margin: const EdgeInsets.only(right: 4),
                        decoration: BoxDecoration(
                            color: i < level ? const Color(0xFFD4A53A) : p.inkSoft.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(3)),
                      ),
                    ),
                ]),
              ]),
            ),
          ]),
        ),
      const SizedBox(height: 14),
      FilledButton(
        style: FilledButton.styleFrom(backgroundColor: p.ink, foregroundColor: p.wall, minimumSize: const Size.fromHeight(50)),
        onPressed: () => _continue(model),
        child: Text(song == null ? tr('퀴즈 하러 가기') : (level > 0 ? tr('이어서 정복하기') : tr('이 노래 퀴즈 풀기')),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      ),
    ];
  }

  Future<void> _open(AppModel model, GalleryEntry entry) => showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        backgroundColor: context.theme.background,
        showDragHandle: true,
        builder: (sheet) {
          VoidCallback then(VoidCallback run) => () {
                Navigator.pop(sheet);
                run();
              };
          return SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: GalleryLpSheet(
                entry: entry,
                onReview: model.canQuiz(entry.songID) ? then(() => openReview(context, entry.songID)) : null,
                onLyrics: then(() {
                  model.selectTab(AppTab.library);
                  model.push(PlayerRoute(entry.songID));
                }),
                onShare: then(() => showStoryShare(context, ConqueredPoster(entry))),
                onCertificate: then(() => showCertificate(context, entry)),
              ),
            ),
          );
        },
      );
}
