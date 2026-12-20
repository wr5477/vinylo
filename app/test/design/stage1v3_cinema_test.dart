// Phrase box v3 previews: movie dual subtitles, yellow vintage (Jun 12/20).
//   flutter test test/design/stage1v3_cinema_test.dart
@Tags(['design'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/i18n.dart';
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

/// Korean UI = Korean learner = English songs only (app scope). Line no. → stable timecode.
List<CaptionData> _samples() => samples;

final samples = [
  line('a', 'golden', 3, 'Hold the light before it fades', '빛이 바래기 전에 붙잡아', 'Golden Hour', 'Mellow', 0),
  line('b', 'golden', 3, "We don't need a reason to stay", '머무는 데 이유는 필요 없어', 'Golden Hour', 'Mellow', 0),
  line('g', 'blue', 1, 'Blue is just the light before the night', '파란 건 그저 밤이 오기 전의 빛일 뿐', 'Blue Hour', 'Mellow', 1),
  line('e', 'paper', 2, 'Fold my worries into paper planes', '걱정들을 종이비행기로 접어', 'Paper Planes', 'Team 9', 2),
  line('h', 'train', 2, 'Catch me at the morning train', '아침 기차에서 날 붙잡아줘', 'Morning Train', 'Lumen', 3),
  line('f', 'room', 4, 'Say it once, say it slow', '한 번만, 천천히 말해줘', 'Quiet Room', 'Lumen', 6),
];

/// English UI = foreign K-pop learner = Korean songs, with romanisation.
final koSamples = [
  line('c', 'byeolbit', 1, '너와 걷던 그 길 위에', 'On the road I used to walk with you', '별빛 산책', 'Hangyeol', 0, reading: 'neowa geotdeon geu gil wie'),
  line('d', 'byeolbit', 1, '괜찮아, 천천히 와도 돼', "It's okay, take your time", '별빛 산책', 'Hangyeol', 0, reading: 'gwaenchana, cheoncheonhi wado dwae'),
  line('i', 'snow', 2, '첫눈이 오면 만나자', "Let's meet when the first snow falls", '첫눈', 'Moa', 1, reading: 'cheonnuni omyeon mannaja'),
  line('j', 'letter', 3, '봄이 오면 다시 너를 부를게', "When spring comes I'll call you again", '봄날의 편지', 'Haeon', 2, reading: 'bomi omyeon dasi neoreul bureulge'),
];

const _roman = {'byeolbit': 'Byeolbit Sanchaek', 'snow': 'Cheonnun', 'letter': 'Bomnarui Pyeonji'};

const _lineNo = {'a': 12, 'b': 19, 'g': 7, 'e': 3, 'h': 15, 'f': 21, 'c': 9, 'd': 21, 'i': 5, 'j': 14};

/// Same line → same timecode everywhere (list, 오늘의 문장, share).
String tc(CaptionData c) => lineTimecode(_lineNo[c.id] ?? 0);

class CinemaMock extends StatelessWidget {
  final bool bySong;
  final List<CaptionData> data;
  const CinemaMock({super.key, this.bySong = true, this.data = const []});

  @override
  Widget build(BuildContext context) {
    final samples = data.isEmpty ? _samples() : data;
    final rows = <Widget>[];
    if (bySong) {
      final groups = <String, List<CaptionData>>{};
      for (final c in samples) {
        (groups[c.songID] ??= []).add(c);
      }
      var ch = 1;
      for (final g in groups.values) {
        rows.add(ChapterHeader(chapter: ch++, title: g.first.songTitle, artist: g.first.artist, titleRomanized: _roman[g.first.songID], count: g.length));
        for (final (i, c) in g.indexed) {
          rows.add(CinemaRow(data: c, timecode: tc(c), meta: '${c.savedAt.year}.${c.savedAt.month}.${c.savedAt.day}'));
        }
      }
    } else {
      DateTime? last;
      for (final c in samples) {
        if (last == null || last.day != c.savedAt.day) rows.add(SceneDateDivider(c.savedAt));
        last = c.savedAt;
        rows.add(CinemaRow(data: c, showTitle: true, timecode: tc(c)));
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
                CinemaMasthead(lines: samples.length, songs: samples.map((c) => c.songID).toSet().length, bySong: bySong),
                if (bySong) TodayScene(data: samples[2], index: 0, total: 5, timecode: tc(samples[2])),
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
      child: ListView(
        padding: const EdgeInsets.only(bottom: 120),
        children: [
          CinemaMasthead(lines: samples.length, songs: 4, segment: PhraseSegment.words),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                WordCut(source: samples[0], word: 'before it fades', meaning: '바래기 전에', timecode: tc(samples[0])),
                WordCut(source: samples[3], word: 'paper planes', meaning: '종이비행기', timecode: tc(samples[3])),
                WordCut(source: samples[3], word: 'fold A into B', meaning: 'A를 접어서 B로 만들다', timecode: tc(samples[3])),
                WordCut(source: samples[2], word: 'just the light', meaning: '그저 빛일 뿐', timecode: tc(samples[2])),
                WordCut(source: samples[5], word: 'say it slow', meaning: '천천히 말하다', timecode: tc(samples[5])),
              ],
            ),
          ),
        ],
      ),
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
        child: CinemaFrame(data: koSamples[1], timecode: tc(koSamples[1])),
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
        child: CinemaFrame(data: samples[0], timecode: tc(samples[0])),
      ),
      stage,
      '06_cut_english',
    );
    await renderAt(tester, AppTheme.dark, const Size(360, 640), SubtitleStillCard(data: koSamples[1], timecode: tc(koSamples[1])), stage, '07_share_subtitle_still');
    I18n.lang = 'en';
    await renderPhone(tester, AppTheme.dark, CinemaMock(data: koSamples), stage, '09_english_ui_korean_songs');
    I18n.lang = 'ko';
  });
}
