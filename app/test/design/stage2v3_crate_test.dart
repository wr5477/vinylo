// Gallery v3 previews: "Vinylo Records 디깅 랙" (spec 08 §3, Jun 12/20 yellow vintage).
//   flutter test test/design/stage2v3_crate_test.dart
@Tags(['design'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/i18n.dart';
import 'package:lyrics_translator/app/theme.dart';
import 'package:lyrics_translator/ui/gallery/crate_gallery.dart';
import 'package:lyrics_translator/ui/gallery/gallery_styles.dart' show GalleryEntry;
import 'package:lyrics_translator/ui/phrase/phrase_share_card.dart' show seedTone;
import 'package:lyrics_translator/ui/conquer/conquer_celebration.dart';

import 'harness.dart';

const stage = 'stage2v3_crate';

/// Korean UI = English songs only (app scope); Korean songs only in the English-UI render.
const _songs = [
  ('Paper Planes', 'Team 9', 'Fold my worries into paper planes'),
  ('Late Night Bus', 'Lumen', 'Window seat, city lights'),
  ('Morning Train', 'Lumen', 'Catch me at the morning train'),
  ('Quiet Room', 'Team 9', 'Say it once, say it slow'),
  ('End of Summer', 'Moa', 'Even when summer ends'),
  ('Neon Rain', 'Sora', null),
  ('Golden Hour', 'Mellow', 'Hold the light before it fades'),
  ('First Snow', 'Pastel', "Let's meet at the first snow"),
  ('Satellite', 'Orbit', 'Orbit around your voice'),
  ('Blue Hour', 'Mellow', 'Blue is just the light'),
  ('Ocean Eyes', 'Wave', null),
  ('Spring Letter', 'Moa', "I'll write you in the spring"),
];

const _koRoman = {
  '별빛 산책': ('Byeolbit Sanchaek', 'On the road we used to walk'),
  '여름의 끝': ('Yeoreumui Kkeut', 'Even when summer ends, we'),
  '바람의 노래': ('Baramui Norae', 'When the wind blows, I think of you'),
  '첫눈': ('Cheonnun', "Let's meet at the first snow"),
  '달빛 정류장': ('Dalbit Jeongnyujang', null),
  '봄날의 편지': ('Bomnarui Pyeonji', 'When spring comes, again'),
};

const _koSongs = [
  ('별빛 산책', 'Hangyeol', '너와 걷던 그 길 위에'),
  ('여름의 끝', 'Moa', '여름이 끝나도 우린'),
  ('바람의 노래', 'Haeon', '바람이 불면 생각나'),
  ('첫눈', 'Hangyeol', '첫눈이 오면 만나자'),
  ('달빛 정류장', 'Haeon', null),
  ('봄날의 편지', 'Moa', '봄이 오면 다시'),
];

/// Newest first, as the rack shows them (front = most recently conquered).
List<RackRecord> rackRecords(int n, {bool dustyFront = false, bool korean = false}) {
  final out = <RackRecord>[];
  for (var i = n - 1; i >= 0; i--) {
    final (title, artist, quote) = (korean ? _koSongs : _songs)[i];
    final id = 'song-$i-$title';
    out.add(
      RackRecord(
        GalleryEntry(
          songID: id,
          title: title,
          artist: artist,
          conqueredAt: DateTime(2026, 11, 22).add(Duration(days: i * 3)),
          tone: seedTone(id),
          savedLines: i % 4,
          dusty: (i == n - 1 && dustyFront) || i == 1 || i == 4,
          cover: StandInPhoto(i, seed: i * 7 + 1),
        ),
        number: i + 1,
        quote: quote,
        isNew: i == n - 1 && !dustyFront,
        titleRomanized: korean ? _koRoman[title]?.$1 : null,
        quoteTranslation: korean ? _koRoman[title]?.$2 : null,
      ),
    );
  }
  return out;
}

class GalleryScreen extends StatelessWidget {
  final Widget body;
  const GalleryScreen(this.body, {super.key});
  @override
  Widget build(BuildContext context) => Scaffold(extendBody: true, body: body, bottomNavigationBar: const MockTabBar(selected: 3));
}

Widget withSheet(Widget behind, Widget sheet) => Stack(
  children: [
    behind,
    const Positioned.fill(child: ColoredBox(color: Color(0x66000000))),
    Positioned(left: 0, right: 0, bottom: 0, child: sheet),
  ],
);

void main() {
  setUpAll(loadDesignFonts);

  testWidgets('digging rack gallery', (tester) async {
    final eight = rackRecords(8);
    const studyMix = RackInfo('Study Mix', 8);
    await renderPhone(tester, AppTheme.light, GalleryScreen(CrateGallery(records: eight, rack: studyMix, racks: 1, firstVisit: true)), stage, '01_rack');
    await renderPhone(tester, AppTheme.light, GalleryScreen(CrateGallery(records: rackRecords(8, dustyFront: true), rack: studyMix)), stage, '02_front_dusty');
    await renderPhone(
      tester,
      AppTheme.dark,
      GalleryScreen(CrateGallery(records: rackRecords(12).take(2).toList(), totalRecords: 12, rack: const RackInfo('Daily Pop', 2), racks: 2)),
      stage,
      '03_night_shop',
    );
    await renderPhone(tester, AppTheme.light, GalleryScreen(CrateGallery(records: eight, rack: studyMix, drop: 0.45)), stage, '04_hang_in_dropping');
    await renderPhone(
      tester,
      AppTheme.light,
      withSheet(GalleryScreen(CrateGallery(records: eight, rack: studyMix)), RecordDetailSheet(record: eight.first, savedLines: const ['첫눈이 오면 만나자', '하얗게 덮인 길 위로', '네 이름을 불러'])),
      stage,
      '05_record_sheet',
    );
    await renderPhone(
      tester,
      AppTheme.light,
      withSheet(GalleryScreen(CrateGallery(records: eight, rack: studyMix)), const RackListSheet(racks: [RackInfo('Study Mix', 8), RackInfo('Daily Pop', 2)], storage: 3)),
      stage,
      '06_rack_list',
    );
    await renderPhone(tester, AppTheme.light, GalleryScreen(CrateIndex(records: rackRecords(12))), stage, '07_index_grid');
    await renderPhone(tester, AppTheme.light, const GalleryScreen(CrateEmpty(recentSong: 'Golden Hour · Mellow')), stage, '08_empty');
    await renderAt(tester, AppTheme.light, const Size(360, 640), CrateShareCard(records: eight, rack: studyMix), stage, '09_share_rack');
    await renderAt(tester, AppTheme.light, const Size(360, 640), CrateShareCard(records: eight, rack: studyMix, single: true), stage, '10_share_single');
    I18n.lang = 'en';
    await renderPhone(tester, AppTheme.light, GalleryScreen(CrateGallery(records: rackRecords(6, korean: true), rack: const RackInfo('K-Ballads', 6))), stage, '12_english_ui_korean_songs');
    I18n.lang = 'ko';
    await renderPhone(tester, AppTheme.dark, ConquerCelebration(title: 'Satellite', subtitle: '3단계까지 모두 통과했어요', cover: const StandInPhoto(3, seed: 9)), stage, '11_conquer_rack_it');
  });
}
