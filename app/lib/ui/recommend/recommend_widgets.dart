import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../components.dart';
import '../covers.dart';

// Recommendations redesign (factory stage 6, QA #89 #99 #100). Real album covers (iTunes artwork
// filled at build time), shelf tag chips, a bookmark for the "다음에 배울 곡" queue, and the
// shrink-and-fade when a song is added so owned songs never stay on a shelf. Model-free widgets.

class RecommendItem {
  final String id;
  final String title;
  final String artist;
  final String? tag; // 쉬움 · 슬랭 · 인기 #3 · 발라드
  final Color? tone; // dominant colour for the loading placeholder
  final Widget? cover; // Image.network(artworkUrl) in the app
  final bool bookmarked;
  const RecommendItem(this.id, this.title, this.artist, {this.tag, this.tone, this.cover, this.bookmarked = false});
}

enum CoverState { loaded, loading, failed }

/// 128px album cover card: cover (or tone placeholder / generated fallback), bookmark,
/// tag chip, title and artist.
class RecommendCard extends StatelessWidget {
  final RecommendItem item;
  final CoverState coverState;
  final double size;

  /// 0..1 while the card leaves the shelf after being added (scale + fade, 200ms).
  final double leaving;
  final VoidCallback? onTap, onBookmark;
  const RecommendCard({super.key, required this.item, this.coverState = CoverState.loaded, this.size = 128, this.leaving = 0, this.onTap, this.onBookmark});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final cover = switch (coverState) {
      CoverState.loaded => item.cover ?? GeneratedCover(seed: item.id, radius: 0),
      CoverState.loading => Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [(item.tone ?? t.surfaceRaised).withValues(alpha: 0.85), (item.tone ?? t.surfaceRaised).withValues(alpha: 0.45)],
            ),
          ),
        ),
      CoverState.failed => GeneratedCover(seed: item.id, label: item.title, radius: 0),
    };
    return Opacity(
      opacity: 1 - leaving,
      child: Transform.scale(
        scale: 1 - leaving * 0.25,
        child: GestureDetector(
          onTap: onTap,
          child: SizedBox(
            width: size,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: size,
                height: size,
                child: Stack(children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: cover,
                    ),
                  ),
                  if (leaving > 0)
                    Positioned.fill(
                      child: Container(
                        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(10)),
                        child: Icon(Icons.check_circle_rounded, size: 40, color: t.brand),
                      ),
                    ),
                  Positioned(
                    right: 6,
                    top: 6,
                    child: GestureDetector(
                      onTap: onBookmark,
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.black.withValues(alpha: 0.45)),
                        child: Icon(item.bookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded, size: 18, color: item.bookmarked ? t.brand : Colors.white),
                      ),
                    ),
                  ),
                  if (item.tag != null)
                    Positioned(
                      left: 6,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(6)),
                        child: Text(tr(item.tag!), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)),
                      ),
                    ),
                ]),
              ),
              const SizedBox(height: 8),
              Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: t.textPrimary)),
              Text(item.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: t.textTertiary)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A shelf: title, one-line "why" (e.g. "Mellow를 좋아해서"), horizontal cards.
class RecommendShelf extends StatelessWidget {
  final String title;
  final String? why;
  final IconData? icon;
  final List<RecommendItem> items;
  final Map<String, CoverState> coverStates;
  final Map<String, double> leaving;
  final VoidCallback? onMore;
  const RecommendShelf({super.key, required this.title, this.why, this.icon, required this.items, this.coverStates = const {}, this.leaving = const {}, this.onMore});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    if (items.isEmpty) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 12, 0),
          child: Row(children: [
            if (icon != null) ...[Icon(icon, size: 18, color: t.brandInk), const SizedBox(width: 6)],
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: t.textPrimary)),
                if (why != null) Text(why!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: t.textTertiary)),
              ]),
            ),
            if (onMore != null) IconButton(onPressed: onMore, icon: Icon(Icons.chevron_right_rounded, color: t.textTertiary)),
          ]),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 178,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) => RecommendCard(item: items[i], coverState: coverStates[items[i].id] ?? CoverState.loaded, leaving: leaving[items[i].id] ?? 0, onBookmark: () {}),
          ),
        ),
      ]),
    );
  }
}

/// Snackbar-like toast: bookmarked ("나중에 배울 곡에 담았어요 (3/10)" + 되돌리기), queue full,
/// or a song just added from a shelf (+ 되돌리기).
enum ToastKind { queued, full, added }

class QueueToast extends StatelessWidget {
  final String title;
  final int count, max;
  final ToastKind kind;
  final VoidCallback? onAction;
  const QueueToast({super.key, required this.title, required this.count, this.max = 10, this.kind = ToastKind.queued, this.onAction});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final ink = t.isDark ? const Color(0xFF16171B) : Colors.white;
    final accent = t.isDark ? const Color(0xFF00A284) : t.brand;
    final (IconData icon, String text, String action) = switch (kind) {
      ToastKind.queued => (Icons.bookmark_rounded, tr("'{0}' 나중에 배울 곡에 담았어요 ({1}/{2})", [title, count, max]), tr('되돌리기')),
      ToastKind.full => (Icons.inventory_2_outlined, tr('나중에 배울 곡이 꽉 찼어요 ({0}/{1}). 하나 빼고 담을까요?', [max, max]), tr('정리하기')),
      ToastKind.added => (Icons.check_circle_rounded, tr("'{0}' 라이브러리에 추가했어요", [title]), tr('되돌리기')),
    };
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(color: t.isDark ? const Color(0xFFF3F4F5) : const Color(0xFF1A1C20), borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Icon(icon, size: 18, color: kind == ToastKind.full ? const Color(0xFFF59F00) : accent),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: ink))),
        TextButton(onPressed: onAction ?? () {}, child: Text(action, style: TextStyle(fontWeight: FontWeight.w800, color: accent))),
      ]),
    );
  }
}

/// The "다음에 배울 곡" queue: used on My page, the conquer screen and an empty library.
class NextUpCard extends StatelessWidget {
  final List<RecommendItem> queue;
  final String? headline; // e.g. "정복 축하해요! 다음 곡은?"
  final VoidCallback? onStart, onAll;
  const NextUpCard({super.key, required this.queue, this.headline, this.onStart, this.onAll});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    if (queue.isEmpty) return const SizedBox();
    final first = queue.first;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.bookmark_rounded, size: 17, color: t.brandInk),
          const SizedBox(width: 6),
          Expanded(child: Text(headline ?? tr('다음에 배울 곡'), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: t.textPrimary))),
          GestureDetector(onTap: onAll, child: Text(tr('{0}곡 · 전체', [queue.length]), style: TextStyle(fontSize: 12.5, color: t.textTertiary))),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          SizedBox(width: 64, height: 64, child: ClipRRect(borderRadius: BorderRadius.circular(8), child: first.cover ?? GeneratedCover(seed: first.id, radius: 0))),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(first.title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: t.textPrimary)),
              Text(first.artist, style: TextStyle(fontSize: 13, color: t.textTertiary)),
              if (first.tag != null) ...[
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: t.marker, borderRadius: BorderRadius.circular(6)),
                  child: Text(tr(first.tag!), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: t.brandInk)),
                ),
              ],
            ]),
          ),
          // Small stack of the rest of the queue.
          SizedBox(
            width: 58,
            height: 40,
            child: Stack(children: [
              for (final (i, q) in queue.skip(1).take(3).indexed)
                Positioned(
                  left: i * 12.0,
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: t.surface, width: 2)),
                    child: ClipRRect(borderRadius: BorderRadius.circular(5), child: q.cover ?? GeneratedCover(seed: q.id, radius: 0)),
                  ),
                ),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        PrimaryButton('이 곡 시작하기', onPressed: onStart ?? () {}),
      ]),
    );
  }
}
