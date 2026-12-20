import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../components.dart' show keepWords;
import '../vintage/graded_cover.dart';
import '../vintage/vintage.dart';
import 'caption_widgets.dart';

// The phrase box as a film with subtitles in two languages (QA #96, spec 08 §2). Every saved line is
// one cut: the song's cover as a sepia scene, letterboxed, and both lines in yellow with a black
// outline. Always the dark theatre, in the light theme too (the gallery is always paper).

/// "00:01:24", where a line sits in its song; null when the lyrics have no times.
String? lineTimecode(double? seconds) {
  // In the first second it would read 00:00:00, like a time that is missing.
  if (seconds == null || seconds < 1) return null;
  final s = seconds.floor();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(s ~/ 3600)}:${two(s ~/ 60 % 60)}:${two(s % 60)}';
}

/// One saved line as a film cut. In the list the cut is at least 132dp tall and grows with its
/// text (Korean song = 3 lines, long lyrics) instead of clipping; pass [aspect] for a fixed
/// still (오늘의 문장, share card). Letterbox bars are a fixed 10dp top and bottom.
class CinemaFrame extends StatelessWidget {
  final CaptionData data;
  final String? timecode;
  final bool showReading;
  final bool showTitle;
  final double? aspect;
  final double minHeight;

  /// Lyric size; the translation is 15/17 of it, the reading 12/17.
  final double size;
  final bool clampLines;

  /// Off: the subtitles on black.
  final bool showCover;
  final VoidCallback? onTap, onLongPress;
  const CinemaFrame({
    super.key,
    required this.data,
    this.timecode,
    this.showReading = true,
    this.showTitle = true,
    this.aspect,
    this.minHeight = 132,
    this.size = 17,
    this.clampLines = true,
    this.showCover = true,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (timecode != null) ...[
                Text(
                  timecode!,
                  style: const TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontSize: 11, color: Vintage.subYellowDim),
                ),
                const SizedBox(width: 10),
              ],
              if (showTitle)
                Expanded(
                  child: Text(
                    '${data.songTitle.toUpperCase()} · ${data.artist}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontSize: 11, color: Vintage.subYellowDim.withValues(alpha: 0.85)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SubtitleText(keepWords(data.text), size: size, balance: !clampLines, maxLines: clampLines ? 2 : null),
              if (showReading && data.reading != null)
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: SubtitleText(data.reading!, size: size * 12 / 17, weight: FontWeight.w400, color: Vintage.subYellowDim, maxLines: clampLines ? 2 : null, outline: 1),
                ),
              if (data.translation != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: SubtitleText(keepWords(data.translation!), size: size * 15 / 17, balance: !clampLines, weight: FontWeight.w400, maxLines: clampLines ? 3 : null),
                ),
            ],
          ),
        ],
      ),
    );
    final cut = Stack(
      children: [
        Positioned.fill(child: _Scene(data, cover: showCover)),
        if (aspect != null)
          // Long lines (or large text) make the subtitles smaller; a still does not grow.
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, box) => FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.bottomCenter,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: box.maxWidth, maxWidth: box.maxWidth, minHeight: box.maxHeight),
                  child: content,
                ),
              ),
            ),
          )
        else
          ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: content,
          ),
      ],
    );
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: aspect != null ? AspectRatio(aspectRatio: aspect!, child: cut) : cut,
    );
  }
}

/// The cover as a sepia scene, darkened, with grain; 10dp letterbox bars. No blur (low-end phones).
class _Scene extends StatelessWidget {
  final CaptionData data;
  final bool cover;
  const _Scene(this.data, {this.cover = true});
  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Vintage.filmBlack),
        if (cover)
          Positioned.fill(
            top: 10,
            bottom: 10,
            child: Stack(
              fit: StackFit.expand,
              children: [
                GradedCover(path: data.coverPath, seed: data.songID, grade: CoverGrade.sepia),
                const ColoredBox(color: Color(0x73000000)),
                const Vignette(strength: 0.6),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00000000), Color(0x8C000000)], stops: [0.4, 1]),
                  ),
                ),
              ],
            ),
          ),
        const Grain(opacity: 0.09, seed: 11),
      ],
    ),
  );
}

/// A saved word: the same film language, flatter. Where it was heard on top, then the word and its
/// meaning. Tap for the line it came from.
class WordCut extends StatelessWidget {
  final CaptionData source;
  final String word, meaning;
  final String? reading;
  final String? timecode;

  /// How hard the word is.
  final Widget? level;
  final VoidCallback? onTap, onUnsave;
  const WordCut({super.key, required this.source, required this.word, required this.meaning, this.reading, this.timecode, this.level, this.onTap, this.onUnsave});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Stack(
        children: [
          Positioned.fill(child: _Scene(source)),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 96),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 2, 17),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          [if (source.songTitle.isNotEmpty) 'FROM · ${source.songTitle.toUpperCase()}', ?timecode].join(' '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontSize: 10.5, color: Vintage.subYellowDim),
                        ),
                      ),
                      ?level,
                      _Tap(icon: Icons.star_rounded, color: Vintage.subYellow, onTap: onUnsave, label: tr('저장 취소')),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Column(
                      children: [
                        SubtitleText(keepWords(word), size: 20),
                        if (reading != null) SubtitleText(reading!, size: 12, weight: FontWeight.w400, color: Vintage.subYellowDim, outline: 1),
                        const SizedBox(height: 1),
                        if (meaning.isNotEmpty) SubtitleText(keepWords(meaning), size: 14, weight: FontWeight.w400),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// A cut plus its quiet caption row: date (Courier) · share · star.
class CinemaRow extends StatelessWidget {
  final CaptionData data;
  final String? timecode;
  final bool showTitle;
  final bool showReading;
  final String? meta;
  final VoidCallback? onTap, onUnsave, onShare, onLongPress;
  const CinemaRow({super.key, required this.data, this.timecode, this.showTitle = false, this.showReading = true, this.meta, this.onTap, this.onUnsave, this.onShare, this.onLongPress});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CinemaFrame(data: data, timecode: timecode, showTitle: showTitle, showReading: showReading, onTap: onTap, onLongPress: onLongPress),
          SizedBox(
            height: 44,
            child: Row(
              children: [
                const SizedBox(width: 2),
                if (meta != null)
                  Text(
                    meta!,
                    style: const TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontSize: 11, color: Vintage.subYellowDim),
                  ),
                const Spacer(),
                _Tap(icon: Icons.ios_share_rounded, color: Vintage.subYellowDim, onTap: onShare, size: 18, label: tr('이미지로 공유')),
                _Tap(icon: Icons.star_rounded, color: Vintage.subYellow, onTap: onUnsave, label: tr('저장 취소')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Tap extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final double size;
  const _Tap({required this.icon, required this.label, required this.color, this.onTap, this.size = 20});
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: label,
    onPressed: onTap,
    icon: Icon(icon, size: size, color: color),
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 44, height: 44),
  );
}

/// Song group header as a chapter card:  — CHAPTER 03 ———  /  DITTO · NewJeans   3 lines ▾
/// The chapter number is the order in which the song was first saved from.
class ChapterHeader extends StatelessWidget {
  final int chapter;
  final String title, artist;

  /// Korean song in the English UI: romanised title in Courier under the title row.
  final String? titleRomanized;
  final int count;

  /// Counts words, not lines.
  final bool words;
  final bool open;
  final VoidCallback? onTap, onMenu;
  const ChapterHeader({super.key, this.words = false, required this.chapter, required this.title, required this.artist, this.titleRomanized, required this.count, this.open = true, this.onTap, this.onMenu});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  '— CHAPTER ${chapter.toString().padLeft(2, '0')} ',
                  style: const TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontSize: 12, color: Vintage.subYellowDim),
                ),
                Expanded(child: Container(height: 0.8, color: Vintage.subYellowDim.withValues(alpha: 0.55))),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: title,
                          style: const TextStyle(fontFamily: Vintage.subtitleFont, fontFamilyFallback: Vintage.fallback, fontWeight: FontWeight.w800, fontSize: 15, color: Vintage.subYellow),
                        ),
                        TextSpan(
                          text: '  ·  $artist',
                          style: const TextStyle(fontFamily: Vintage.subtitleFont, fontFamilyFallback: Vintage.fallback, fontWeight: FontWeight.w400, fontSize: 13, color: Vintage.subYellowDim),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  words ? tr('{0}개', [count]) : (count == 1 ? tr('1줄') : tr('{0}줄', [count])),
                  style: const TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontSize: 12, color: Vintage.subYellowDim),
                ),
                Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20, color: Vintage.subYellowDim),
                if (onMenu != null) _Tap(icon: Icons.more_horiz_rounded, color: Vintage.subYellowDim, onTap: onMenu, label: tr('더보기')),
              ],
            ),
            if (titleRomanized != null)
              Text(
                titleRomanized!,
                style: const TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontSize: 11, color: Vintage.subYellowDim),
              ),
          ],
        ),
      ),
    );
  }
}

/// "— 2026.12.20 —" divider for the newest-first view.
class SceneDateDivider extends StatelessWidget {
  final DateTime date;
  const SceneDateDivider(this.date, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6, bottom: 12),
    child: Text(
      '— ${dotDate(date)} —',
      textAlign: TextAlign.center,
      style: const TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontSize: 12, letterSpacing: 1, color: Vintage.subYellowDim),
    ),
  );
}

enum PhraseSegment { lines, words }

/// Top of the 저장 tab: title, Courier "NOW SHOWING" line, [문장][단어·표현] chips, 곡별/최신순, search.
class CinemaMasthead extends StatelessWidget {
  final int lines, songs;
  final PhraseSegment segment;
  final bool bySong;
  final ValueChanged<PhraseSegment>? onSegment;
  final ValueChanged<bool>? onSort;
  final VoidCallback? onSearch;

  /// Nothing to sort yet hides the order.
  final bool showSort;
  const CinemaMasthead({super.key, required this.lines, required this.songs, this.segment = PhraseSegment.lines, this.bySong = true, this.onSegment, this.onSort, this.onSearch, this.showSort = true});

  @override
  Widget build(BuildContext context) {
    Widget chip(String label, PhraseSegment v) {
      final on = v == segment;
      return Semantics(button: true, selected: on, child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onSegment?.call(v),
        child: Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Container(
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: on ? Vintage.subYellow : Colors.transparent,
            border: Border.all(color: on ? Vintage.subYellow : Vintage.subYellowDim.withValues(alpha: 0.6)),
            borderRadius: BorderRadius.circular(2),
          ),
          child: Text(
            label,
            style: TextStyle(fontFamily: Vintage.subtitleFont, fontFamilyFallback: Vintage.fallback, fontWeight: FontWeight.w800, fontSize: 13, color: on ? Vintage.filmBlack : Vintage.subYellowDim),
          ),
        )),
      ));
    }

    Widget sort(String label, bool value) {
      final on = value == bySong;
      return Semantics(button: true, selected: on, child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onSort?.call(value),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 14, 0, 14),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: Vintage.subtitleFont, fontFamilyFallback: Vintage.fallback,
              fontWeight: on ? FontWeight.w800 : FontWeight.w400,
              fontSize: 13,
              color: on ? Vintage.subYellow : Vintage.subYellowDim.withValues(alpha: 0.75),
            ),
          ),
        ),
      ));
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  tr('문장 저장함'),
                  style: const TextStyle(fontFamily: Vintage.subtitleFont, fontFamilyFallback: Vintage.fallback, fontSize: 26, fontWeight: FontWeight.w800, color: Color(0xFFF1EADB)),
                ),
              ),
              if (onSearch != null) IconButton(
                onPressed: onSearch,
                tooltip: tr('검색'),
                icon: const Icon(Icons.search_rounded, color: Vintage.subYellowDim),
              ),
            ],
          ),
          Text(
            'NOW SHOWING · $lines ${lines == 1 ? 'line' : 'lines'} from $songs ${songs == 1 ? 'song' : 'songs'}',
            style: const TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontSize: 11.5, color: Vintage.subYellowDim),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 4,
              children: [
                Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: chip(tr('문장'), PhraseSegment.lines)), Flexible(child: chip(tr('단어·표현'), PhraseSegment.words))]),
                if (showSort) Row(mainAxisSize: MainAxisSize.min, children: [sort(tr('곡별'), true), sort(tr('최신순'), false), const SizedBox(width: 10)]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "오늘의 문장": a still of each of the day's lines between film perforations; swipe for the next.
class TodayScenes extends StatefulWidget {
  final List<CaptionData> lines;
  final String? Function(CaptionData) timecodeOf;
  final void Function(CaptionData) onTap, onShare;

  /// Null for a line that cannot be started from here (no timing, or an app Vinylo can't start).
  final VoidCallback? Function(CaptionData) playOf;
  const TodayScenes({super.key, required this.lines, required this.timecodeOf, required this.onTap, required this.onShare, required this.playOf});
  @override
  State<TodayScenes> createState() => _TodayScenesState();
}

class _TodayScenesState extends State<TodayScenes> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final at = _page.clamp(0, widget.lines.length - 1);
    final play = widget.playOf(widget.lines[at]);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('오늘의 문장'),
            style: const TextStyle(fontFamily: Vintage.subtitleFont, fontFamilyFallback: Vintage.fallback, fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFFF1EADB)),
          ),
          const SizedBox(height: 8),
          const _Perforations(),
          AspectRatio(
            aspectRatio: 16 / 9,
            child: PageView(
              onPageChanged: (i) => setState(() => _page = i),
              children: [
                for (final c in widget.lines)
                  CinemaFrame(key: ValueKey(c.id), data: c, aspect: 16 / 9, size: 19, timecode: widget.timecodeOf(c), onTap: () => widget.onTap(c)),
              ],
            ),
          ),
          const _Perforations(),
          Row(
            children: [
              const SizedBox(width: 2),
              Expanded(
                child: Text(
                  '${at + 1}/${widget.lines.length}',
                  style: const TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontSize: 12, color: Vintage.subYellowDim),
                ),
              ),
              if (play != null) _Tap(icon: Icons.play_arrow_rounded, label: tr('이 줄부터 듣기'), color: Vintage.subYellow, onTap: play, size: 22),
              _Tap(icon: Icons.ios_share_rounded, label: tr('이미지로 공유'), color: Vintage.subYellowDim, onTap: () => widget.onShare(widget.lines[at]), size: 18),
            ],
          ),
        ],
      ),
    );
  }
}

/// 8 perforation holes, left-aligned (spec 08 §2-4).
class _Perforations extends StatelessWidget {
  const _Perforations();
  @override
  Widget build(BuildContext context) => Container(
    height: 10,
    color: Vintage.filmEdge,
    child: LayoutBuilder(
      builder: (context, box) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (var i = 0; i < box.maxWidth ~/ 14; i++)
            Container(
              width: 7,
              height: 4.5,
              decoration: BoxDecoration(color: const Color(0xFF3A342B), borderRadius: BorderRadius.circular(1)),
            ),
        ],
      ),
    ),
  );
}

/// Empty 저장 tab: one yellow subtitle cut on the black screen.
class CinemaEmpty extends StatelessWidget {
  final VoidCallback? onStart;
  const CinemaEmpty({super.key, this.onStart});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: Vintage.filmBlack),
              const Grain(opacity: 0.12, seed: 4),
              Align(
                alignment: const Alignment(0, 0.72),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SubtitleText(keepWords(tr('아직 저장한 장면이 없어요')), size: 17),
                    const SizedBox(height: 2),
                    const SubtitleText('Save a line and it plays here.', size: 15, weight: FontWeight.w400),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 26),
        Center(
          child: OutlinedButton(
            onPressed: onStart,
            style: OutlinedButton.styleFrom(
              foregroundColor: Vintage.subYellow,
              side: const BorderSide(color: Vintage.subYellow),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(3)),
            ),
            child: Text(
              tr('노래 열고 ☆ 누르기'),
              style: TextStyle(fontFamily: AppTheme.fontFamilyOverride, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    ),
  );
}

/// The "자막 스틸" share picture (QA #76), laid out at 360×640: the cut in the middle, black above and
/// below. The logo stays above y=550, clear of the reply bar of a story.
class SubtitleStillCard extends StatelessWidget {
  final CaptionData data;
  final bool showCover;
  final String? timecode;
  const SubtitleStillCard({super.key, required this.data, this.timecode, this.showCover = true});

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Colors.black,
    child: Stack(
      children: [
        const Positioned.fill(child: Grain(opacity: 0.07, seed: 6)),
        Padding(
          padding: const EdgeInsets.only(top: 92, bottom: 100),
          child: Column(
            children: [
              const Text(
                'VINYLO · NOW PLAYING',
                style: TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontSize: 12, letterSpacing: 2, color: Vintage.subYellowDim),
              ),
              const Spacer(),
              CinemaFrame(data: data, aspect: 16 / 9, size: 21, timecode: timecode, showTitle: false, clampLines: false, showCover: showCover),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  data.songTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontFamily: Vintage.serif, fontFamilyFallback: Vintage.fallback, fontWeight: FontWeight.w700, fontSize: 22, color: Color(0xFFF1EADB)),
                ),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(
                  data.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontSize: 12, color: Vintage.subYellowDim),
                ),
              ),
              const SizedBox(height: 26),
              const Text(
                'vinylo',
                style: TextStyle(fontFamily: Vintage.serif, fontFamilyFallback: Vintage.fallback, fontWeight: FontWeight.w700, fontSize: 15, letterSpacing: 3, color: Vintage.subYellow),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
