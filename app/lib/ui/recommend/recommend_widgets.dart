import 'package:flutter/material.dart' hide Route;

import '../../app/app_model.dart';
import '../../app/i18n.dart';
import '../../app/platform_services.dart';
import '../../app/theme.dart';
import '../../core/collection.dart';
import '../../core/recommend.dart';
import '../../core/song_level.dart';
import '../components.dart';
import '../covers.dart';
import '../phrase/phrase_share_card.dart' show seedTone;

// Song suggestions (QA #89, #99, #100): real album covers, why each shelf is there, and a bookmark
// for the songs to learn next. Songs already in the collection never reach these widgets
// (Recommender).

/// A suggested song's album cover: its tone while it loads, the generated cover when it cannot.
class SuggestedCover extends StatelessWidget {
  final ShelfEntry entry;
  final double radius;

  /// The song's name on the generated cover; not when it is small.
  final bool label;
  const SuggestedCover(this.entry, {super.key, this.radius = 10, this.label = true});

  @override
  Widget build(BuildContext context) {
    final drawn = GeneratedCover(seed: entry.id, label: label ? entry.title : null, radius: 0);
    final tone = seedTone(entry.id);
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: entry.artworkUrl == null
          ? drawn
          : Image.network(
              entry.artworkUrl!,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              frameBuilder: (_, child, frame, sync) => sync || frame != null
                  ? SizedBox.expand(child: child)
                  : DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [tone.withValues(alpha: 0.85), tone.withValues(alpha: 0.45)]),
                      ),
                      child: const SizedBox.expand(),
                    ),
              errorBuilder: (_, _, _) => drawn,
            ),
    );
  }
}

/// The second title for people who do not read Korean.
String? _latin(ShelfEntry e) => I18n.lang == 'ko' ? null : e.latinTitle;

/// "Spring Day · BTS", or only the artist.
String _under(ShelfEntry e) => [?_latin(e), e.artist].join(' · ');

/// A row of suggestions with why it is there.
class RecommendShelf extends StatelessWidget {
  final CuratedShelf shelf;
  final void Function(ShelfEntry)? onSelect;

  /// Smaller, for 둘러보기 (E2): covers of 86, a title of 13 and no line under it.
  final bool compact;
  const RecommendShelf(this.shelf, {super.key, this.onSelect, this.compact = false});

  double get _size => compact ? 86.0 : 128.0;

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    if (shelf.songs.isEmpty) return const SizedBox();
    final icon = switch (shelf.id) {
      Recommender.favorites => Icons.favorite_rounded,
      Recommender.similar => Icons.auto_awesome_rounded,
      'queue' => Icons.bookmark_rounded,
      'slang-heavy' => Icons.chat_bubble_rounded,
      _ when shelf.id.startsWith('chart-') => Icons.trending_up_rounded,
      Recommender.fitting => Icons.school_rounded,
      _ => Icons.album_rounded,
    };
    final why = tr(shelf.subtitle, shelf.about);
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(icon, size: 18, color: t.brandInk),
              const SizedBox(width: 6),
              Expanded(child: Text(tr(shelf.title), style: TextStyle(fontSize: compact ? 13 : 17, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: t.textPrimary))),
            ]),
            if (why.isNotEmpty && !compact) ...[
              const SizedBox(height: 2),
              Text(why, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: t.textTertiary)),
            ],
          ]),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: _size + 14 + MediaQuery.textScalerOf(context).scale(shelf.songs.any((e) => _latin(e) != null) ? 56 : 38),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: shelf.songs.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, i) {
              final e = shelf.songs[i];
              return _Card(e, size: _size, tag: _tag(context, e), onTap: () => onSelect != null ? onSelect!(e) : context.readModel.openAdd(e.trackKey));
            },
          ),
        ),
      ]),
    );
  }

  String? _tag(BuildContext context, ShelfEntry e) {
    final parts = [
      if (shelf.id == 'slang-heavy') tr('슬랭'),
      if (shelf.id.startsWith('chart-') && e.rank != null) tr('인기 #{0}', [e.rank!]),
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }
}

class _Card extends StatelessWidget {
  final ShelfEntry entry;
  final double size;
  final String? tag;
  final VoidCallback onTap;
  const _Card(this.entry, {required this.size, this.tag, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final queued = context.model.isQueued(entry), level = context.model.suggestedLevel(entry);
    return SizedBox(
      width: size,
      child: Stack(children: [
        Positioned.fill(
          child: Semantics(
            button: true,
            label: [entry.title, ?_latin(entry), entry.artist, ?tag, if (level != null) 'Lv.$level'].join(', '),
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox.square(
                  dimension: size,
                  child: Stack(fit: StackFit.expand, children: [
                    SuggestedCover(entry),
                    if (tag != null)
                      Positioned(
                        left: 6,
                        bottom: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(6)),
                          child: Text(tag!, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)),
                        ),
                      ),
                  ]),
                ),
                const SizedBox(height: 8),
                Text(entry.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, letterSpacing: -0.21, color: t.textPrimary)),
                if (_latin(entry) case final latin?)
                  Text(latin, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: t.textSecondary)),
                // A long name is cut, not the level.
                Row(children: [
                  Flexible(child: Text(entry.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: t.textTertiary))),
                  if (level != null) ...[
                    const SizedBox(width: 6),
                    Text('Lv.$level', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: t.textSecondary)),
                  ],
                ]),
              ]),
            ),
          ),
        ),
        Positioned(
          right: 0,
          top: 0,
          child: Semantics(
            button: true,
            label: tr(queued ? '다음에 배울 곡에서 빼기' : '다음에 배울 곡에 담기'),
            excludeSemantics: true,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => toggleQueued(context, entry),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 6, 10),
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withValues(alpha: 0.5)),
                  child: Icon(queued ? Icons.bookmark_rounded : Icons.bookmark_border_rounded, size: 18, color: queued ? const Color(0xFF08F0C4) : Colors.white),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// "Lv.11 · 도전": a suggested song's level, and how it is next to the learner's.
Widget? _levelLine(BuildContext context, ShelfEntry e) {
  final model = context.model, level = model.suggestedLevel(e);
  if (level == null) return null;
  final t = context.theme, fit = SongFit.of(level, model.myLevel);
  return Text('Lv.$level · ${tr(fit.label)}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: t.textSecondary));
}

/// Puts [e] in the songs to learn next, or takes it out, and says so with a way back.
void toggleQueued(BuildContext context, ShelfEntry e) {
  final model = context.readModel;
  final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
  final had = model.isQueued(e);
  if (!model.toggleQueued(e)) {
    Haptics.wrong();
    messenger.showSnackBar(SnackBar(
      duration: const Duration(seconds: 5),
      persist: false,
      content: Text(tr('다음에 배울 곡이 꽉 찼어요 ({0}/{0}). 하나 빼고 담아주세요.', [AppModel.queueMax])),
      action: SnackBarAction(label: tr('정리하기'), onPressed: () => showQueue(context)),
    ));
    return;
  }
  Haptics.light();
  messenger.showSnackBar(SnackBar(
    duration: const Duration(seconds: 4),
    persist: false,
    content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
      Text(had ? tr('다음에 배울 곡에서 뺐어요') : tr('다음에 배울 곡에 담았어요 ({0}/{1})', [model.queue.length, AppModel.queueMax])),
    ]),
    action: SnackBarAction(label: tr('되돌리기'), onPressed: () => model.toggleQueued(e)),
  ));
}

/// Every song to learn next: start one, or take it out.
Future<void> showQueue(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: context.theme.background,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
      builder: (c) {
        final t = c.theme;
        final model = c.model;
        return SafeArea(
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 16), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Row(children: [
                Expanded(child: Text('${tr('다음에 배울 곡')}  ${model.queue.length}/${AppModel.queueMax}', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: t.textPrimary))),
                if (model.queue.length > 1) TextButton(onPressed: model.sortQueue, child: Text(tr('쉬운 곡부터'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.brandInk))),
              ]),
            ),
            if (model.queue.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(tr('추천곡의 책갈피를 누르면 여기에 담겨요'), style: TextStyle(fontSize: 14, color: t.textTertiary)),
              ),
            for (final e in model.queue)
              ListTile(
                contentPadding: const EdgeInsets.fromLTRB(20, 2, 8, 2),
                leading: SizedBox.square(dimension: 48, child: SuggestedCover(e, radius: 8, label: false)),
                title: Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.textPrimary)),
                subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_under(e), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: t.textTertiary)),
                  ?_levelLine(c, e),
                ]),
                trailing: IconButton(
                  tooltip: tr('다음에 배울 곡에서 빼기'),
                  icon: Icon(Icons.close_rounded, size: 20, color: t.textTertiary),
                  onPressed: () => model.toggleQueued(e),
                ),
                onTap: () {
                  Navigator.pop(c);
                  model.startNext(e);
                },
              ),
          ]),
        );
      },
    );

/// The first song to learn next, with the others behind it (home, a song just conquered).
class NextUpCard extends StatelessWidget {
  final List<ShelfEntry> songs;

  /// "다음에 배울 곡", or why this song when nothing is queued.
  final String? headline;
  final void Function(ShelfEntry) onStart;
  const NextUpCard({super.key, required this.songs, this.headline, required this.onStart});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final first = songs.first;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(headline == null ? Icons.bookmark_rounded : Icons.auto_awesome_rounded, size: 17, color: t.brandInk),
          const SizedBox(width: 6),
          Expanded(child: Text(headline ?? tr('다음에 배울 곡'), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: t.textPrimary))),
          if (headline == null)
            InkWell(
              onTap: () => showQueue(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Text(tr('전체 {0}곡', [songs.length]), style: TextStyle(fontSize: 12.5, color: t.textTertiary)),
              ),
            ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          SizedBox.square(dimension: 56, child: SuggestedCover(first, radius: 8, label: false)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(first.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: t.textPrimary)),
              Text(_under(first), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: t.textTertiary)),
              ?_levelLine(context, first),
            ]),
          ),
        ]),
        if (headline == null && songs.length > 1) ...[
          const SizedBox(height: 10),
          Row(children: [
            SizedBox.square(dimension: 24, child: SuggestedCover(songs[1], radius: 5, label: false)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(tr('그다음: {0}', [songs[1].title]), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: t.textSecondary)),
            ),
          ]),
        ],
        const SizedBox(height: 12),
        PrimaryButton(tr('이 곡 시작하기'), onPressed: () => onStart(first)),
      ]),
    );
  }
}

/// Everything suggested under the library: the shelves for the user, and the songs to learn next.
class HomeShelves extends StatefulWidget {
  const HomeShelves({super.key});

  @override
  State<HomeShelves> createState() => _HomeShelvesState();
}

class _HomeShelvesState extends State<HomeShelves> {
  /// The songs to learn next come first from the next visit on. Bookmarking the first one now must
  /// not push the shelves away from under the finger, so until then they are at the end.
  late final bool _first = context.readModel.queue.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final next = model.queue.isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            child: NextUpCard(songs: model.nextUp, onStart: model.startNext),
          );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_first) ?next,
      for (final s in model.suggestedShelves) RecommendShelf(s),
      if (!_first) ?next,
    ]);
  }
}
