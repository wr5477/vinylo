// Phrase box v3 previews: movie dual subtitles, yellow vintage (Jun 12/20).
//   flutter test test/design/stage1v3_cinema_test.dart
@Tags(['design'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/theme.dart';
import 'package:lyrics_translator/ui/phrase/caption_widgets.dart' show CaptionData;
import 'package:lyrics_translator/ui/phrase/cinema_widgets.dart';
import 'package:lyrics_translator/ui/vintage/vintage.dart';

import 'harness.dart';

const stage = 'stage1v3_cinema';
final _now = DateTime(2026, 12, 20, 15);

CaptionData line(String id, String song, int photo, String text, String tr, String title, String artist, int daysAgo, {String? reading}) => CaptionData(
  id: id,
  songID: song,
  text: text,
  translation: tr,
  reading: reading,
  songTitle: title,
  artist: artist,
  cover: StandInPhoto(photo, seed: photo + 3),
  savedAt: _now.subtract(Duration(days: daysAgo, hours: id.codeUnitAt(0) % 5)),
);

final samples = [
  line('a', 'golden', 0, 'Hold the light before it fades', '빛이 바래기 전에 붙잡아', 'Golden Hour', 'Mellow', 0),
  line('b', 'golden', 0, "We don't need a reason to stay", '머무는 데 이유는 필요 없어', 'Golden Hour', 'Mellow', 0),
  line('c', 'byeolbit', 1, '너와 걷던 그 길 위에', 'On the road I used to walk with you', '별빛 산책', '한결', 1, reading: 'neowa geotdeon geu gil wie'),
  line('d', 'byeolbit', 1, '괜찮아, 천천히 와도 돼', "It's okay, take your time", '별빛 산책', '한결', 2, reading: 'gwaenchana, cheoncheonhi wado dwae'),
  line('e', 'paper', 2, 'Fold my worries into paper planes', '걱정들을 종이비행기로 접어', 'Paper Planes', 'Team 9', 3),
  line('f', 'room', 3, 'Say it once, say it slow', '한 번만, 천천히 말해줘', 'Quiet Room', 'Lumen', 6),
];

class CinemaMock extends StatelessWidget {
  final bool bySong;
  final bool englishUi;
  const CinemaMock({super.key, this.bySong = true, this.englishUi = false});

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    if (bySong) {
      final groups = <String, List<CaptionData>>{};
      for (final c in samples) {
        (groups[c.songID] ??= []).add(c);
      }
      var ch = 1;
      for (final g in groups.values) {
        rows.add(ChapterHeader(chapter: ch++, title: g.first.songTitle, artist: g.first.artist, count: g.length));
        for (final (i, c) in g.indexed) {
          rows.add(CinemaRow(data: c, timecode: lineTimecode(i * 7 + 5), meta: '${c.savedAt.year}.${c.savedAt.month}.${c.savedAt.day}'));
        }
      }
    } else {
      DateTime? last;
      for (final c in samples) {
        if (last == null || last.day != c.savedAt.day) rows.add(SceneDateDivider(c.savedAt));
        last = c.savedAt;
        rows.add(CinemaRow(data: c, showTitle: true, timecode: lineTimecode(c.id.codeUnitAt(0) % 9 * 6)));
      }
    }
    return Scaffold(
      backgroundColor: Vintage.filmBlack,
      extendBody: true,
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: ListView(
              padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 100),
              children: [
                CinemaMasthead(lines: samples.length, songs: 4, bySong: bySong),
                if (bySong) TodayScene(data: samples[2], index: 0, total: 5),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: const MockTabBar(selected: 1),
    );
  }
}

class EmptyMock extends StatelessWidget {
  const EmptyMock({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Vintage.filmBlack,
    body: SafeArea(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: const [CinemaMasthead(lines: 0, songs: 0), Spacer(), CinemaEmpty(), Spacer(flex: 2)]),
    ),
    bottomNavigationBar: const MockTabBar(selected: 1),
  );
}

class WordsMock extends StatelessWidget {
  const WordsMock({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Vintage.filmBlack,
        extendBody: true,
        body: SafeArea(
          bottom: false,
          child: ListView(padding: const EdgeInsets.only(bottom: 120), children: [
            CinemaMasthead(lines: samples.length, songs: 4, segment: PhraseSegment.words),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                WordCut(source: samples[0], word: 'before it fades', meaning: '바래기 전에', timecode: '00:00:48'),
                WordCut(source: samples[3], word: '천천히', reading: 'cheoncheonhi', meaning: 'slowly, take your time', timecode: '00:01:24'),
                WordCut(source: samples[4], word: 'fold A into B', meaning: 'A를 접어서 B로 만들다', timecode: '00:00:36'),
                WordCut(source: samples[2], word: '걷던 길', reading: 'geotdeon gil', meaning: 'the road (we) used to walk', timecode: '00:00:20'),
                WordCut(source: samples[5], word: 'say it slow', meaning: '천천히 말하다', timecode: '00:01:02'),
              ]),
            ),
          ]),
        ),
        bottomNavigationBar: const MockTabBar(selected: 1),
      );
}

void main() {
  setUpAll(loadDesignFonts);

  testWidgets('cinema phrase box', (tester) async {
    await renderPhone(tester, AppTheme.dark, const CinemaMock(), stage, '01_by_song');
    await renderPhone(tester, AppTheme.dark, const CinemaMock(bySong: false), stage, '02_newest');
    await renderPhone(tester, AppTheme.light, const CinemaMock(), stage, '03_light_theme_still_dark');
    await renderPhone(tester, AppTheme.dark, const EmptyMock(), stage, '04_empty');
    await renderPhone(tester, AppTheme.dark, const WordsMock(), stage, '08_words_tab');
    // 360dp, Korean song for an English-UI learner: 한글 / romanisation / English must not clip.
    await renderAt(
      tester,
      AppTheme.dark,
      const Size(360, 190),
      Container(
        color: Vintage.filmBlack,
        padding: const EdgeInsets.all(16),
        child: CinemaFrame(data: samples[3], timecode: '00:01:24'),
      ),
      stage,
      '05_cut_korean_360dp',
    );
    await renderAt(
      tester,
      AppTheme.dark,
      const Size(360, 190),
      Container(
        color: Vintage.filmBlack,
        padding: const EdgeInsets.all(16),
        child: CinemaFrame(data: samples[0], timecode: '00:00:48'),
      ),
      stage,
      '06_cut_english',
    );
    await renderAt(tester, AppTheme.dark, const Size(360, 640), SubtitleStillCard(data: samples[3]), stage, '07_share_subtitle_still');
  });
}
