import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import 'cinema_widgets.dart' show CinemaFrame;

// What the phrase box (QA #96) shows, as plain data, so the widgets need no model.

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

  /// The stored cover, the scene behind the subtitles; null draws one from [songID].
  final String? coverPath;
  final DateTime savedAt;

  const CaptionData({
    required this.id,
    required this.songID,
    required this.text,
    this.translation,
    this.reading,
    required this.songTitle,
    required this.artist,
    this.coverPath,
    required this.savedAt,
  });
}

const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];

String monthName(int month) => I18n.lang == 'en' ? _months[month - 1] : tr('{0}월', [month]);

/// "2026.12.20".
String dotDate(DateTime d) => '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';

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
      CinemaFrame(data: data),
      const SizedBox(height: 8),
      item(Icons.ios_share_rounded, tr('이미지로 공유'), onShare),
      item(Icons.menu_book_rounded, tr('해설 보기'), onExplain),
      if (onPlay != null) item(Icons.play_circle_outline_rounded, tr('이 줄부터 듣기'), onPlay),
      Divider(color: t.stroke, height: 8),
      item(Icons.star_outline_rounded, tr('저장 취소'), onRemove, color: const Color(0xFFE5484D)),
    ]);
  }
}
