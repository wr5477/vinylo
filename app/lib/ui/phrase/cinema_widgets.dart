import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../vintage/vintage.dart';
import 'caption_widgets.dart' show CaptionData;

// Phrase box v3 = "영화 이중자막" (spec 08 §2, Jun 12/20 "완전 그 영화 이중자막 같이, 노랑 빈티지").
// Every saved line is one film cut: the song's cover as a sepia scene (no blur), letterboxed,
// a Courier timecode top-left, and BOTH subtitle lines in yellow Nanum Gothic with a black
// outline (QA #96 ref tf_02: dark scene, yellow Korean + yellow English subtitles).
// The page is always the dark theatre, also in light theme (the gallery is always paper).
// Replaces CaptionLine / FilmStillCard / SongGroupHeader on the 저장 tab; data model unchanged.

/// "00:01:24": where the line sits in the song (index × ~4s). A cinema cue, not a real timestamp
/// unless the app has the line's sync time, which it should prefer.
String lineTimecode(int index, {int startSeconds = 12}) {
  final s = startSeconds + index * 4;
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
                  style: const TextStyle(fontFamily: Vintage.mono, fontSize: 11, color: Vintage.subYellowDim),
                ),
                const SizedBox(width: 10),
              ],
              if (showTitle)
                Expanded(
                  child: Text(
                    '${data.songTitle.toUpperCase()} · ${data.artist}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: const ['SUIT'], fontSize: 11, color: Vintage.subYellowDim.withValues(alpha: 0.85)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SubtitleText(data.text, size: size, maxLines: clampLines ? 2 : null),
              if (showReading && data.reading != null)
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: SubtitleText(data.reading!, size: size * 12 / 17, weight: FontWeight.w400, color: Vintage.subYellowDim, maxLines: clampLines ? 2 : null, outline: 1),
                ),
              if (data.translation != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: SubtitleText(data.translation!, size: size * 15 / 17, weight: FontWeight.w400, maxLines: clampLines ? 3 : null),
                ),
            ],
          ),
        ],
      ),
    );
    final cut = Stack(
      children: [
        Positioned.fill(child: _Scene(data: data)),
        if (aspect != null)
          Positioned.fill(child: content)
        else
          IntrinsicHeight(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHeight),
              child: content,
            ),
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

/// Cover → B/W → sepia, darkened, vignette, grain; 10dp letterbox bars. No blur (spec 08 §0).
class _Scene extends StatelessWidget {
  final CaptionData data;
  const _Scene({required this.data});
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const ColoredBox(color: Vintage.filmBlack),
      Positioned.fill(
        top: 10,
        bottom: 10,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColorFiltered(
              colorFilter: Vintage.sepia,
              child: FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(width: 200, height: 200, child: data.coverWidget(radius: 0)),
              ),
            ),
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
  );
}

/// 단어·표현 tab cut (spec 08 §2-1b): same film language, flatter (min 96dp). Word/expression in
/// yellow 20 ExtraBold, meaning in yellow 14 Regular, "FROM · DITTO 00:01:24" top-left.
/// Tap → the line cut it came from.
class WordCut extends StatelessWidget {
  final CaptionData source;
  final String word, meaning;
  final String? reading;
  final String timecode;
  final VoidCallback? onTap;
  const WordCut({super.key, required this.source, required this.word, required this.meaning, this.reading, required this.timecode, this.onTap});

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Stack(
        children: [
          Positioned.fill(child: _Scene(data: source)),
          IntrinsicHeight(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 96),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 15, 12, 17),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'FROM · ${source.songTitle.toUpperCase()} $timecode',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: ['SUIT'], fontSize: 10.5, color: Vintage.subYellowDim),
                    ),
                    const SizedBox(height: 8),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SubtitleText(word, size: 20),
                        if (reading != null) SubtitleText(reading!, size: 12, weight: FontWeight.w400, color: Vintage.subYellowDim, outline: 1),
                        const SizedBox(height: 1),
                        SubtitleText(meaning, size: 14, weight: FontWeight.w400, maxLines: 2),
                      ],
                    ),
                  ],
                ),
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
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CinemaFrame(data: data, timecode: timecode, showTitle: showTitle, showReading: showReading, onTap: onTap, onLongPress: onLongPress),
          SizedBox(
            height: 30,
            child: Row(
              children: [
                const SizedBox(width: 2),
                if (meta != null)
                  Text(
                    meta!,
                    style: const TextStyle(fontFamily: Vintage.mono, fontSize: 11, color: Vintage.subYellowDim),
                  ),
                const Spacer(),
                _Tap(icon: Icons.ios_share_rounded, color: Vintage.subYellowDim, onTap: onShare, size: 17),
                _Tap(icon: Icons.star_rounded, color: Vintage.subYellow, onTap: onUnsave),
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
  final Color color;
  final VoidCallback? onTap;
  final double size;
  const _Tap({required this.icon, required this.color, this.onTap, this.size = 20});
  @override
  Widget build(BuildContext context) => InkResponse(
    onTap: onTap ?? () {},
    radius: 18,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Icon(icon, size: size, color: color),
    ),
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
  final bool open;
  final VoidCallback? onTap, onMenu;
  const ChapterHeader({super.key, required this.chapter, required this.title, required this.artist, this.titleRomanized, required this.count, this.open = true, this.onTap, this.onMenu});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  '— CHAPTER ${chapter.toString().padLeft(2, '0')} ',
                  style: const TextStyle(fontFamily: Vintage.mono, fontSize: 12, color: Vintage.subYellowDim),
                ),
                Expanded(child: Container(height: 0.8, color: Vintage.subYellowDim.withValues(alpha: 0.55))),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Flexible(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: title,
                          style: const TextStyle(fontFamily: Vintage.subtitleFont, fontWeight: FontWeight.w800, fontSize: 15, color: Vintage.subYellow),
                        ),
                        TextSpan(
                          text: '  ·  $artist',
                          style: const TextStyle(fontFamily: Vintage.subtitleFont, fontWeight: FontWeight.w400, fontSize: 13, color: Vintage.subYellowDim),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  count == 1 ? tr('1줄') : tr('{0}줄', [count]),
                  style: const TextStyle(fontFamily: Vintage.mono, fontSize: 12, color: Vintage.subYellowDim),
                ),
                Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20, color: Vintage.subYellowDim),
                GestureDetector(
                  onTap: onMenu,
                  child: const Icon(Icons.more_horiz_rounded, size: 20, color: Vintage.subYellowDim),
                ),
              ],
            ),
            if (titleRomanized != null)
              Text(
                titleRomanized!,
                style: const TextStyle(fontFamily: Vintage.mono, fontSize: 11, color: Vintage.subYellowDim),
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
      '— ${date.year}.${date.month.toString().padLeft(2, '0')}.${date.day.toString().padLeft(2, '0')} —',
      textAlign: TextAlign.center,
      style: const TextStyle(fontFamily: Vintage.mono, fontSize: 12, letterSpacing: 1, color: Vintage.subYellowDim),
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
  const CinemaMasthead({super.key, required this.lines, required this.songs, this.segment = PhraseSegment.lines, this.bySong = true, this.onSegment, this.onSort, this.onSearch});

  @override
  Widget build(BuildContext context) {
    Widget chip(String label, PhraseSegment v) {
      final on = v == segment;
      return GestureDetector(
        onTap: () => onSegment?.call(v),
        child: Container(
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: on ? Vintage.subYellow : Colors.transparent,
            border: Border.all(color: on ? Vintage.subYellow : Vintage.subYellowDim.withValues(alpha: 0.6)),
            borderRadius: BorderRadius.circular(2),
          ),
          child: Text(
            tr(label),
            style: TextStyle(fontFamily: Vintage.subtitleFont, fontWeight: FontWeight.w800, fontSize: 13, color: on ? Vintage.filmBlack : Vintage.subYellowDim),
          ),
        ),
      );
    }

    Widget sort(String label, bool value) {
      final on = value == bySong;
      return GestureDetector(
        onTap: () => onSort?.call(value),
        child: Padding(
          padding: const EdgeInsets.only(left: 12),
          child: Text(
            tr(label),
            style: TextStyle(
              fontFamily: Vintage.subtitleFont,
              fontWeight: on ? FontWeight.w800 : FontWeight.w400,
              fontSize: 13,
              color: on ? Vintage.subYellow : Vintage.subYellowDim.withValues(alpha: 0.6),
            ),
          ),
        ),
      );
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
                  style: const TextStyle(fontFamily: Vintage.subtitleFont, fontSize: 26, fontWeight: FontWeight.w800, color: Color(0xFFF1EADB)),
                ),
              ),
              IconButton(
                onPressed: onSearch ?? () {},
                icon: const Icon(Icons.search_rounded, color: Vintage.subYellowDim),
              ),
            ],
          ),
          Text(
            'NOW SHOWING · $lines ${lines == 1 ? 'line' : 'lines'} from $songs ${songs == 1 ? 'song' : 'songs'}',
            style: const TextStyle(fontFamily: Vintage.mono, fontSize: 11.5, color: Vintage.subYellowDim),
          ),
          const SizedBox(height: 14),
          Row(children: [chip('문장', PhraseSegment.lines), chip('단어·표현', PhraseSegment.words), const Spacer(), sort('곡별', true), sort('최신순', false), const SizedBox(width: 10)]),
        ],
      ),
    );
  }
}

/// "오늘의 문장": one 16:9 full-width still with perforations; swipe for 5. "1/5" once, in Courier.
class TodayScene extends StatelessWidget {
  final CaptionData data;
  final int index, total;
  final String? timecode;
  final VoidCallback? onTap;
  const TodayScene({super.key, required this.data, required this.index, required this.total, this.timecode, this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('오늘의 문장'),
            style: const TextStyle(fontFamily: Vintage.subtitleFont, fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFFF1EADB)),
          ),
          const SizedBox(height: 8),
          const _Perforations(),
          CinemaFrame(data: data, aspect: 16 / 9, size: 19, timecode: timecode, onTap: onTap),
          const _Perforations(),
          const SizedBox(height: 6),
          Text(
            '${index + 1}/$total',
            textAlign: TextAlign.center,
            style: const TextStyle(fontFamily: Vintage.mono, fontSize: 11, color: Vintage.subYellowDim),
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
    padding: const EdgeInsets.only(left: 8),
    child: Row(
      children: [
        for (var i = 0; i < 8; i++)
          Container(
            width: 7,
            height: 4.5,
            margin: const EdgeInsets.only(right: 7),
            decoration: BoxDecoration(color: const Color(0xFF3A342B), borderRadius: BorderRadius.circular(1)),
          ),
      ],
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
                    SubtitleText(tr('아직 저장한 장면이 없어요'), size: 17),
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
            onPressed: onStart ?? () {},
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

/// #76 share, default style "자막 스틸" (spec 08 §2-5). Laid out at 360×640 (×3 = 1080×1920):
/// a 16:9 cut in the middle, black above and below, Courier header, title in Gowun Batang.
/// Keep the logo above y=550 (= 1650px) to clear the Stories reply bar.
class SubtitleStillCard extends StatelessWidget {
  final CaptionData data;
  final bool showTranslation, showReading, showCover;

  /// The line's real timecode (same as in the list); null hides it.
  final String? timecode;
  const SubtitleStillCard({super.key, required this.data, this.timecode, this.showTranslation = true, this.showReading = true, this.showCover = true});

  @override
  Widget build(BuildContext context) {
    final shown = CaptionData(
      id: data.id,
      songID: data.songID,
      text: data.text,
      translation: showTranslation ? data.translation : null,
      reading: showReading ? data.reading : null,
      songTitle: data.songTitle,
      artist: data.artist,
      cover: showCover ? data.cover : const ColoredBox(color: Colors.black),
      savedAt: data.savedAt,
    );
    return SizedBox(
      width: 360,
      height: 640,
      child: ColoredBox(
        color: Colors.black,
        child: Stack(
          children: [
            const Positioned.fill(child: Grain(opacity: 0.07, seed: 6)),
            Column(
              children: [
                const SizedBox(height: 120),
                const Text(
                  'VINYLO · NOW PLAYING',
                  style: TextStyle(fontFamily: Vintage.mono, fontSize: 12, letterSpacing: 2, color: Vintage.subYellowDim),
                ),
                const Spacer(),
                CinemaFrame(data: shown, aspect: 16 / 9, size: 21, timecode: timecode, showTitle: false, clampLines: false),
                const Spacer(),
                Text(
                  data.songTitle,
                  style: const TextStyle(fontFamily: Vintage.serif, fontWeight: FontWeight.w700, fontSize: 22, color: Color(0xFFF1EADB)),
                ),
                const SizedBox(height: 4),
                Text(
                  data.artist,
                  style: const TextStyle(fontFamily: Vintage.mono, fontSize: 12, color: Vintage.subYellowDim),
                ),
                const SizedBox(height: 34),
                const Text(
                  'vinylo',
                  style: TextStyle(fontFamily: Vintage.serif, fontWeight: FontWeight.w700, fontSize: 15, letterSpacing: 3, color: Vintage.subYellow),
                ),
                const SizedBox(height: 106),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
