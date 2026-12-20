import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../components.dart' show keepWords;
import '../covers.dart';

// Phrase box redesign (QA #96, factory stage 1). Saved lines read like film subtitles: the line in
// semi-bold, the translation under it in grey, a thin accent bar on the left instead of a card box.
// These widgets take plain data ([CaptionData]) so the screen can wire them to AppModel and the
// design previews (test/design) can render them without a model.

/// One saved line as the phrase box shows it.
class CaptionData {
  final String id;
  final String songID;
  final String text;
  final String? translation;

  /// Pronunciation (독음/romanisation), when the line has one.
  final String? reading;
  final String songTitle;
  final String artist;

  /// A stored cover (CoverStore path); null draws the generated cover from [songID].
  final Widget? cover;

  /// The soft-focus picture behind a [FilmStillCard]; null draws one from the tone.
  final Widget? scene;
  final DateTime savedAt;

  const CaptionData({
    required this.id,
    required this.songID,
    required this.text,
    this.translation,
    this.reading,
    required this.songTitle,
    required this.artist,
    this.cover,
    this.scene,
    required this.savedAt,
  });

  Widget coverWidget({double radius = 4}) => cover ?? GeneratedCover(seed: songID, label: songTitle, radius: radius);
}

/// Design tokens for the phrase box, in one place so the screen and the previews agree.
abstract final class CaptionTokens {
  static const barWidth = 2.0;
  static const barGap = 12.0;
  static const lineSize = 17.0;
  static const readingSize = 12.5;
  static const translationSize = 14.0;
  static const rowVertical = 12.0;
  static const groupCover = 44.0;

  /// Subtitle yellow of the film-caption cards (TestFlight 12/06 reference).
  static const subtitleYellow = Color(0xFFFFE066);
}

/// A saved line as a subtitle: accent bar · line · (reading) · translation · star.
class CaptionLine extends StatelessWidget {
  final CaptionData data;
  final bool showReading;

  /// Shows "Song · Artist" under the translation (newest-first view, where rows are not grouped).
  final bool showSong;
  final bool showStar;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onUnsave;
  final VoidCallback? onShare;

  const CaptionLine({
    super.key,
    required this.data,
    this.showReading = true,
    this.showSong = false,
    this.showStar = true,
    this.onTap,
    this.onLongPress,
    this.onUnsave,
    this.onShare,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: CaptionTokens.rowVertical, horizontal: 4),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              width: CaptionTokens.barWidth,
              margin: const EdgeInsets.symmetric(vertical: 3),
              decoration: BoxDecoration(color: t.brand, borderRadius: BorderRadius.circular(1)),
            ),
            const SizedBox(width: CaptionTokens.barGap),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(data.text,
                    style: TextStyle(fontSize: CaptionTokens.lineSize, height: 1.35, fontWeight: FontWeight.w600, letterSpacing: -0.26, color: t.textPrimary)),
                if (showReading && data.reading != null) ...[
                  const SizedBox(height: 2),
                  Text(data.reading!, style: TextStyle(fontSize: CaptionTokens.readingSize, height: 1.35, color: t.textTertiary)),
                ],
                if (data.translation != null) ...[
                  const SizedBox(height: 4),
                  Text(data.translation!,
                      style: TextStyle(fontSize: CaptionTokens.translationSize, height: 1.4, letterSpacing: -0.21, color: t.textSecondary)),
                ],
                if (showSong) ...[
                  const SizedBox(height: 8),
                  Row(children: [
                    SizedBox(width: 16, height: 16, child: data.coverWidget(radius: 3)),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text('${data.songTitle} · ${data.artist}',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: t.textTertiary)),
                    ),
                  ]),
                ],
              ]),
            ),
            const SizedBox(width: 4),
            Column(mainAxisAlignment: MainAxisAlignment.start, children: [
              if (showStar) _IconTap(icon: Icons.star_rounded, color: t.brand, tooltip: tr('저장 취소'), onTap: onUnsave),
              if (onShare != null) _IconTap(icon: Icons.ios_share_rounded, color: t.textTertiary, tooltip: tr('공유'), onTap: onShare, size: 18),
            ]),
          ]),
        ),
      ),
    );
  }
}

class _IconTap extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback? onTap;
  final double size;
  const _IconTap({required this.icon, required this.color, required this.tooltip, this.onTap, this.size = 20});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 44,
        height: 40,
        child: IconButton(padding: EdgeInsets.zero, tooltip: tooltip, iconSize: size, icon: Icon(icon, color: color), onPressed: onTap),
      );
}

/// Header of one song's group in the by-song view: cover · title · artist · count · chevron.
class SongGroupHeader extends StatelessWidget {
  final String songID;
  final String title;
  final String artist;
  final int count;

  /// Instead of "N문장" (the word book counts words).
  final String? countLabel;
  final Widget? cover;
  final bool expanded;
  final bool conquered;
  final VoidCallback? onTap;

  const SongGroupHeader({
    super.key,
    required this.songID,
    required this.title,
    required this.artist,
    required this.count,
    this.countLabel,
    this.cover,
    this.expanded = true,
    this.conquered = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    const s = CaptionTokens.groupCover;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Container(
            width: s,
            height: s,
            padding: conquered ? const EdgeInsets.all(1.5) : EdgeInsets.zero,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(7), color: conquered ? t.gold : null),
            child: cover ?? GeneratedCover(seed: songID, label: title, radius: 6),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -0.24, color: t.textPrimary)),
              const SizedBox(height: 2),
              Text(artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: t.textTertiary)),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: t.surfaceRaised, borderRadius: BorderRadius.circular(99)),
            child: Text(countLabel ?? (count == 1 ? tr('1문장') : tr('{0}문장', [count])), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: t.textSecondary)),
          ),
          const SizedBox(width: 4),
          AnimatedRotation(
            turns: expanded ? 0.25 : 0,
            duration: const Duration(milliseconds: 180),
            child: Icon(Icons.chevron_right_rounded, size: 22, color: t.textTertiary),
          ),
        ]),
      ),
    );
  }
}

/// "오늘", "이번 주", "12월" between rows of the newest-first view.
class DateDivider extends StatelessWidget {
  final String label;
  const DateDivider(this.label, {super.key});

  static const _english = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
  static String monthName(int month) => I18n.lang == 'en' ? _english[month - 1] : tr('{0}월', [month]);

  /// The bucket a saved date falls in, relative to [now].
  static String labelFor(DateTime saved, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(saved.year, saved.month, saved.day);
    final diff = today.difference(day).inDays;
    if (diff <= 0) return tr('오늘');
    if (diff == 1) return tr('어제');
    if (diff < 7) return tr('이번 주');
    if (saved.year == now.year) return monthName(saved.month);
    return '${saved.year}.${saved.month.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 4),
      child: Row(children: [
        Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, letterSpacing: 0.2, color: t.textTertiary)),
        const SizedBox(width: 10),
        Expanded(child: Divider(color: t.stroke, height: 1)),
      ]),
    );
  }
}

/// "곡별 | 최신순" as a small two-way toggle, right-aligned above the list.
class ViewToggle extends StatelessWidget {
  final bool bySong;
  final ValueChanged<bool> onChanged;
  const ViewToggle({super.key, required this.bySong, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    Widget seg(String label, bool value) {
      final on = bySong == value;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(color: on ? t.accent : Colors.transparent, borderRadius: BorderRadius.circular(99)),
          child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: on ? t.onAccent : t.textSecondary)),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(border: Border.all(color: t.stroke), borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [seg(tr('곡별'), true), seg(tr('최신순'), false)]),
    );
  }
}

// ─────────────── 오늘의 문장 (Readwise-style daily review) ───────────────

/// The five lines of the day: the same all day and after a restart, another five tomorrow. A line
/// saved or removed meanwhile leaves the others where they are.
List<CaptionData> pickTodayLines(List<CaptionData> all, DateTime now, {int count = 5}) {
  if (all.length < 3) return const [];
  final day = '${now.year}-${now.month}-${now.day}';
  // Random mixes the sum: without it, ids that differ in the last digit keep the same order every day.
  int rank(CaptionData c) => Random('$day${c.id}'.codeUnits.fold<int>(7, (h, x) => (h * 31 + x) & 0x3fffffff)).nextInt(1 << 30);
  final ranked = [for (final c in all) (c, rank(c))]..sort((a, b) => a.$2.compareTo(b.$2));
  return [for (final r in ranked.take(count)) r.$1];
}

/// Horizontal strip of film-still cards. Shown above the list when there are 3+ saved lines.
class TodayLinesStrip extends StatelessWidget {
  final List<CaptionData> lines;
  final Color Function(CaptionData) toneOf;
  final void Function(CaptionData)? onTap;

  /// Null for a line that cannot be started from here (no timing, or an app Vinylo can't start).
  final VoidCallback? Function(CaptionData)? playOf;
  final void Function(CaptionData)? onShare;

  const TodayLinesStrip({super.key, required this.lines, required this.toneOf, this.onTap, this.playOf, this.onShare});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    if (lines.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Text(tr('오늘의 문장'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: -0.24, color: t.textPrimary)),
      ),
      const SizedBox(height: 10),
      SizedBox(
        height: 188,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          itemCount: lines.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (_, i) => SizedBox(
            width: 300,
            child: FilmStillCard(
              data: lines[i],
              tone: toneOf(lines[i]),
              index: i + 1,
              total: lines.length,
              onTap: onTap == null ? null : () => onTap!(lines[i]),
              onPlay: playOf?.call(lines[i]),
              onShare: onShare == null ? null : () => onShare!(lines[i]),
            ),
          ),
        ),
      ),
    ]);
  }
}

/// A film still: the cover blurred into a dark frame, letterbox bars, and the line as a
/// two-language subtitle at the bottom (white line, yellow translation). Always dark.
class FilmStillCard extends StatelessWidget {
  final CaptionData data;
  final Color tone;
  final int index;
  final int total;
  final VoidCallback? onTap;
  final VoidCallback? onPlay;
  final VoidCallback? onShare;

  const FilmStillCard({super.key, required this.data, required this.tone, this.index = 1, this.total = 1, this.onTap, this.onPlay, this.onShare});

  @override
  Widget build(BuildContext context) {
    final dark = Color.alphaBlend(Colors.black.withValues(alpha: 0.62), tone);
    final card = ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(fit: StackFit.expand, children: [
        // The "scene": the cover out of focus and darkened.
        data.scene ?? DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(center: const Alignment(-0.4, -0.6), radius: 1.3, colors: [Color.alphaBlend(Colors.black.withValues(alpha: 0.25), tone), dark, Colors.black]),
          ),
        ),
        // Letterbox bars.
        const Positioned(left: 0, right: 0, top: 0, height: 14, child: ColoredBox(color: Colors.black)),
        const Positioned(left: 0, right: 0, bottom: 0, height: 14, child: ColoredBox(color: Colors.black)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 10, 22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              SizedBox(width: 22, height: 22, child: data.coverWidget(radius: 3)),
              const SizedBox(width: 8),
              Expanded(
                child: Text([data.songTitle, if (data.artist.isNotEmpty) data.artist].join(' · '),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: Colors.white.withValues(alpha: 0.7))),
              ),
              if (onPlay != null) _RoundIcon(icon: Icons.play_arrow_rounded, tooltip: tr('이 줄부터 듣기'), onTap: onPlay),
              if (onShare != null) _RoundIcon(icon: Icons.ios_share_rounded, tooltip: tr('공유'), onTap: onShare, size: 16),
            ]),
            const Spacer(),
            Text(keepWords(data.text),
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(letterSpacing: 0, fontSize: 16, height: 1.35, fontWeight: FontWeight.w600, color: Colors.white, shadows: _subShadow)),
            if (data.translation != null) ...[
              const SizedBox(height: 4),
              Text(keepWords(data.translation!),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(letterSpacing: 0, fontSize: 13, height: 1.35, fontWeight: FontWeight.w500, color: CaptionTokens.subtitleYellow, shadows: _subShadow)),
            ],
          ]),
        ),
        if (total > 1) Positioned(
          left: 16,
          bottom: 1,
          child: Text('$index / $total', style: TextStyle(fontSize: 9.5, letterSpacing: 1, color: Colors.white.withValues(alpha: 0.6))),
        ),
      ]),
    );
    // The card has one height, so very large text stops growing here; the list below shows it all.
    return GestureDetector(onTap: onTap, child: MediaQuery.withClampedTextScaling(maxScaleFactor: 1.2, child: card));
  }
}

const _subShadow = [Shadow(color: Color(0x99000000), blurRadius: 6, offset: Offset(0, 1))];

class _RoundIcon extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final double size;
  const _RoundIcon({required this.icon, required this.tooltip, this.onTap, this.size = 18});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 6),
        child: Material(
          color: Colors.white.withValues(alpha: 0.14),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(width: 36, height: 36, child: Tooltip(message: tooltip, child: Icon(icon, size: size, color: Colors.white))),
          ),
        ),
      );
}

/// Long-press menu of a saved line: the line on top, then share · explanation · play · remove.
class PhraseActionSheet extends StatelessWidget {
  final CaptionData data;
  final VoidCallback? onShare;
  final VoidCallback? onExplain;
  final VoidCallback? onPlay;
  final VoidCallback? onRemove;
  const PhraseActionSheet({super.key, required this.data, this.onShare, this.onExplain, this.onPlay, this.onRemove});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    Widget item(IconData icon, String label, VoidCallback? onTap, {Color? color}) => InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
            child: Row(children: [
              Icon(icon, size: 22, color: color ?? t.textPrimary),
              const SizedBox(width: 14),
              Text(label, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500, color: color ?? t.textPrimary)),
            ]),
          ),
        );
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(12)),
        child: CaptionLine(data: data, showSong: true, showStar: false),
      ),
      const SizedBox(height: 8),
      item(Icons.ios_share_rounded, tr('이미지로 공유'), onShare),
      item(Icons.menu_book_rounded, tr('해설 보기'), onExplain),
      if (onPlay != null) item(Icons.play_circle_outline_rounded, tr('이 줄부터 듣기'), onPlay),
      Divider(color: t.stroke, height: 8),
      item(Icons.star_outline_rounded, tr('저장 취소'), onRemove, color: const Color(0xFFE5484D)),
    ]);
  }
}
