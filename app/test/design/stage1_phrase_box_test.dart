// Stage 1 design previews: phrase box (QA #96) and line share card (QA #76).
//   flutter test test/design/stage1_phrase_box_test.dart
@Tags(['design'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/theme.dart';
import 'package:lyrics_translator/ui/phrase/caption_widgets.dart';
import 'package:lyrics_translator/ui/phrase/phrase_share_card.dart';

import 'harness.dart';

const stage = 'stage1_phrase_box';

// Sample data: invented songs and lines (no real lyrics).
final _now = DateTime(2026, 12, 20, 15);
final samples = [
  CaptionData(id: 'a', songID: 'paper-planes', text: 'Fold my worries into paper planes', translation: '걱정들을 종이비행기로 접어', songTitle: 'Paper Planes', artist: 'Team 9', savedAt: _now.subtract(const Duration(hours: 2))),
  CaptionData(id: 'b', songID: 'paper-planes', text: "Let it fly, don't look back", translation: '날려 보내, 뒤돌아보지 마', songTitle: 'Paper Planes', artist: 'Team 9', savedAt: _now.subtract(const Duration(hours: 3))),
  CaptionData(id: 'c', songID: 'paper-planes', text: 'We were young and the night was ours', translation: '우린 어렸고 밤은 우리 거였지', songTitle: 'Paper Planes', artist: 'Team 9', savedAt: _now.subtract(const Duration(days: 3))),
  CaptionData(id: 'd', songID: 'byeolbit', text: '너와 걷던 그 길 위에', reading: 'neowa geotdeon geu gil wie', translation: 'On the road I used to walk with you', songTitle: '별빛 산책', artist: '한결', savedAt: _now.subtract(const Duration(days: 1))),
  CaptionData(id: 'e', songID: 'byeolbit', text: '괜찮아, 천천히 와도 돼', reading: 'gwaenchana, cheoncheonhi wado dwae', translation: "It's okay, take your time", songTitle: '별빛 산책', artist: '한결', savedAt: _now.subtract(const Duration(days: 5))),
  CaptionData(id: 'f', songID: 'morning-train', text: "I'm running late but I'm feeling fine", translation: '늦었지만 기분은 괜찮아', songTitle: 'Morning Train', artist: 'Lumen', savedAt: _now.subtract(const Duration(days: 12))),
  CaptionData(id: 'g', songID: 'morning-train', text: 'Take it easy, the sun is on my side', translation: '천천히 해, 햇살이 내 편이야', songTitle: 'Morning Train', artist: 'Lumen', savedAt: _now.subtract(const Duration(days: 20))),
  CaptionData(id: 'h', songID: 'quiet-room', text: 'Say it once, say it slow', translation: '한 번만, 천천히 말해줘', songTitle: 'Quiet Room', artist: 'Team 9', savedAt: _now.subtract(const Duration(days: 40))),
];

class PhraseBoxMock extends StatelessWidget {
  final bool bySong;
  final Set<String> collapsed;
  final bool empty;
  final bool coach;
  const PhraseBoxMock({super.key, this.bySong = true, this.collapsed = const {}, this.empty = false, this.coach = false});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final lines = empty ? <CaptionData>[] : samples;
    final today = pickTodayLines(lines, _now);
    final bottom = MediaQuery.paddingOf(context).bottom + 96;

    final rows = <Widget>[];
    if (empty) {
      rows.add(Padding(
        padding: const EdgeInsets.only(top: 72),
        child: Column(children: [
          SizedBox(
            width: 260,
            height: 150,
            child: FilmStillCard(
              data: CaptionData(id: '-', songID: 'empty', text: '마음에 드는 가사 한 줄', translation: '여기에 자막처럼 모여요', songTitle: 'Vinylo', artist: '', savedAt: _now),
              tone: t.brand,
              showSong: false,
            ),
          ),
          const SizedBox(height: 20),
          Text('가사 옆의 ☆를 눌러\n마음에 드는 문장을 모아보세요.', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.45, color: t.textSecondary)),
          const SizedBox(height: 20),
          SizedBox(
            width: 200,
            height: 46,
            child: FilledButton(
              onPressed: () {},
              style: FilledButton.styleFrom(backgroundColor: t.accent, foregroundColor: t.onAccent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
              child: const Text('노래 열고 ☆ 눌러보기', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ]),
      ));
    } else if (bySong) {
      final groups = <String, List<CaptionData>>{};
      for (final c in lines) {
        (groups[c.songID] ??= []).add(c);
      }
      for (final g in groups.values) {
        final open = !collapsed.contains(g.first.songID);
        rows.add(SongGroupHeader(
          songID: g.first.songID,
          title: g.first.songTitle,
          artist: g.first.artist,
          count: g.length,
          expanded: open,
          conquered: g.first.songID == 'morning-train',
        ));
        if (open) {
          for (final c in g) {
            rows.add(Padding(padding: const EdgeInsets.only(left: 22), child: CaptionLine(data: c, onUnsave: () {})));
            if (coach && c == lines.first) rows.add(const Padding(padding: EdgeInsets.only(left: 22, bottom: 6), child: CoachBubble(text: '길게 누르면 이미지로 공유할 수 있어요')));
          }
        }
        rows.add(Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Divider(color: t.stroke, height: 1)));
      }
    } else {
      String? last;
      for (final c in [...lines]..sort((a, b) => b.savedAt.compareTo(a.savedAt))) {
        final label = DateDivider.labelFor(c.savedAt, _now);
        if (label != last) rows.add(DateDivider(label));
        last = label;
        rows.add(CaptionLine(data: c, showSong: true, onUnsave: () {}));
      }
    }

    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        title: const Text('저장함'),
        actions: [IconButton(onPressed: () {}, tooltip: '문장 검색', icon: Icon(Icons.search_rounded, color: t.textPrimary, size: 24))],
      ),
      body: ListView(padding: EdgeInsets.only(top: 8, bottom: bottom), children: [
        if (today.isNotEmpty) ...[TodayLinesStrip(lines: today, toneOf: (c) => seedTone(c.songID), seen: 1, onPlay: (_) {}, onShare: (_) {}, onQuiz: () {}), const SizedBox(height: 22)],
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              _segment(t, '문장', lines.length, true),
              const SizedBox(width: 16),
              _segment(t, '단어·표현', empty ? 0 : 18, false),
              const Spacer(),
              if (!empty) ViewToggle(bySong: bySong, onChanged: (_) {}),
            ]),
            const SizedBox(height: 8),
            ...rows,
          ]),
        ),
      ]),
      bottomNavigationBar: const MockTabBar(selected: 1),
    );
  }

  /// Text tabs with an underline (lighter than the old filled segment; the list is the content).
  Widget _segment(AppTheme t, String label, int n, bool on) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: label, style: TextStyle(fontSize: 16, fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: on ? t.textPrimary : t.textTertiary)),
          TextSpan(text: ' $n', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: on ? t.brandInk : t.textTertiary)),
        ])),
        const SizedBox(height: 6),
        Container(height: 2, width: on ? 28 : 0, color: t.textPrimary),
      ]);
}

ShareCardContent _content(List<CaptionData> lines) => ShareCardContent(
      lines: [for (final l in lines) l.text],
      translations: [for (final l in lines) if (l.translation != null) l.translation!],
      readings: [for (final l in lines) l.reading ?? ''],
      songTitle: lines.first.songTitle,
      artist: lines.first.artist,
      songID: lines.first.songID,
      tone: seedTone(lines.first.songID),
    );

class ActionSheetMock extends StatelessWidget {
  const ActionSheetMock({super.key});
  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Stack(children: [
      const PhraseBoxMock(),
      const Positioned.fill(child: ColoredBox(color: Color(0x88000000))),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: Material(
          color: t.background,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 34),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 36, height: 4, decoration: BoxDecoration(color: t.stroke, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 14),
              PhraseActionSheet(data: samples[3]),
            ]),
          ),
        ),
      ),
    ]);
  }
}

class ShareSheetMock extends StatelessWidget {
  final ShareCardStyle style;
  final List<CaptionData> lines;
  final bool reading;
  const ShareSheetMock({super.key, required this.style, required this.lines, this.reading = false});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Stack(children: [
      const PhraseBoxMock(),
      const Positioned.fill(child: ColoredBox(color: Color(0x88000000))),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: Material(
          color: t.background,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 34),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 36, height: 4, decoration: BoxDecoration(color: t.stroke, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 14),
            PhraseShareSheet(
              content: _content(lines),
              style: style,
              showReading: reading,
              hasReading: lines.any((l) => l.reading != null),
              onStyle: (_) {},
              onTranslation: (_) {},
              onReading: (_) {},
            ),
          ]),
        ),
        ),
      ),
    ]);
  }
}

void main() {
  setUpAll(loadDesignFonts);

  testWidgets('phrase box screens', (tester) async {
    for (final (t, name) in [(AppTheme.dark, 'dark'), (AppTheme.light, 'light')]) {
      await renderPhone(tester, t, PhraseBoxMock(coach: name == 'dark'), stage, '01_by_song_$name');
      await renderPhone(tester, t, const PhraseBoxMock(bySong: false), stage, '02_newest_$name');
    }
    await renderPhone(tester, AppTheme.dark, const PhraseBoxMock(collapsed: {'paper-planes', 'byeolbit'}), stage, '03_by_song_collapsed_dark');
    await renderPhone(tester, AppTheme.light, const PhraseBoxMock(empty: true), stage, '04_empty_light');
    await renderPhone(tester, AppTheme.dark, const ActionSheetMock(), stage, '06_long_press_actions_dark');
    await renderPhone(tester, AppTheme.of(ThemeBase.dark, AccentColor.yellow), const PhraseBoxMock(), stage, '05_by_song_dark_yellow_accent');
  });

  testWidgets('share sheet', (tester) async {
    await renderPhone(tester, AppTheme.dark, ShareSheetMock(style: ShareCardStyle.album, lines: [samples[0]]), stage, '10_share_sheet_album_dark');
    await renderPhone(tester, AppTheme.light, ShareSheetMock(style: ShareCardStyle.caption, lines: [samples[3]], reading: true), stage, '11_share_sheet_caption_light');
    await renderPhone(tester, AppTheme.dark, ShareSheetMock(style: ShareCardStyle.paper, lines: [samples[5], samples[6]]), stage, '12_share_sheet_paper_dark');
  });

  testWidgets('share cards 1080x1920', (tester) async {
    final sets = {'1line': [samples[0]], '2lines': [samples[5], samples[6]], 'jp_reading': [samples[3]]};
    for (final s in ShareCardStyle.values) {
      for (final e in sets.entries) {
        await renderAt(tester, AppTheme.dark, shareCardSize,
            PhraseShareCard(content: _content(e.value), style: s, showReading: e.key == 'jp_reading'), stage, '20_card_${s.name}_${e.key}');
      }
    }
  });
}
