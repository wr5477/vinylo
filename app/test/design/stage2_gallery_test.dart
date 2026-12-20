// Stage 2 design previews: gallery looks (QA #140) and the conquer → gallery flow.
//   flutter test test/design/stage2_gallery_test.dart
@Tags(['design'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/theme.dart';
import 'package:lyrics_translator/ui/gallery/gallery_styles.dart';
import 'package:lyrics_translator/ui/phrase/phrase_share_card.dart';

import 'harness.dart';

const stage = 'stage2_gallery';

const _titles = [
  ('Paper Planes', 'Team 9'), ('별빛 산책', '한결'), ('Morning Train', 'Lumen'), ('Quiet Room', 'Team 9'), ('여름의 끝', '모아'),
  ('Neon Rain', 'Sora'), ('Golden Hour', 'Mellow'), ('바람의 노래', '해온'), ('Late Night Bus', 'Lumen'), ('Daydream', 'Pastel'),
  ('첫눈', '한결'), ('Satellite', 'Orbit'), ('Blue Hour', 'Mellow'), ('Ocean Eyes', 'Wave'), ('봄날의 편지', '모아'),
  ('Midnight Drive', 'Sora'), ('Sugar Cloud', 'Pastel'), ('Starlight', 'Orbit'), ('Hometown', 'Team 9'), ('Polaroid', 'Lumen'),
  ('달빛 정류장', '해온'), ('Cherry Soda', 'Pastel'), ('Afterglow', 'Mellow'), ('Paper Moon', 'Team 9'), ('우리의 계절', '한결'),
];

List<GalleryEntry> entries(int n) => [
      for (var i = 0; i < n; i++)
        GalleryEntry(
          songID: 'song-$i-${_titles[i].$1}',
          title: _titles[i].$1,
          artist: _titles[i].$2,
          conqueredAt: DateTime(2026, 11, 20).add(Duration(days: i * 2)),
          tone: seedTone('song-$i-${_titles[i].$1}'),
          savedLines: (i * 3) % 7,
          dusty: i == 1 || i == 4,
        ),
    ];

const _paper = Color(0xFFF6F3EC);
const _ink = Color(0xFF26231F);

class GalleryMock extends StatelessWidget {
  final GalleryStyle style;
  final int count;
  const GalleryMock({super.key, required this.style, required this.count});

  @override
  Widget build(BuildContext context) {
    final list = entries(count);
    final (bg, ink) = switch (style) {
      GalleryStyle.shelf => (ShelfPalette.wall, ShelfPalette.ink),
      GalleryStyle.wall => (WallPalette.wall, WallPalette.ink),
      GalleryStyle.stage => (const Color(0xFFF4F1E8), _ink),
      GalleryStyle.route => (_paper, _ink),
    };
    final head = switch (style) {
      GalleryStyle.shelf => 'Vinylo · LP shelf',
      GalleryStyle.wall => 'Vinylo · my wall',
      GalleryStyle.stage => 'Vinylo · stage map',
      GalleryStyle.route => 'Vinylo · LP route',
    };
    final goal = switch (style) {
      GalleryStyle.shelf => '선반 ${(count - 1) ~/ 10 + 1} · ${(count - 1) % 10 + 1}/10',
      GalleryStyle.stage => '다음 구역까지 ${10 - count % 10}곡',
      _ => 'LP $count장',
    };
    Widget body = switch (style) {
      GalleryStyle.shelf => ShelfGallery(entries: list, shelves: (count ~/ 10) + 1),
      GalleryStyle.wall => WallGallery(entries: list),
      GalleryStyle.stage => StageMapGallery(entries: list),
      GalleryStyle.route => const SizedBox(),
    };
    final content = ListView(padding: EdgeInsets.fromLTRB(20, 4, 20, MediaQuery.paddingOf(context).bottom + 100), children: [
      Row(children: [
        Text(head, style: TextStyle(fontSize: 11.5, letterSpacing: 0.3, color: ink.withValues(alpha: 0.6))),
        const Spacer(),
        Text(goal, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: ink.withValues(alpha: 0.75))),
      ]),
      const SizedBox(height: 12),
      Align(alignment: Alignment.centerLeft, child: GalleryStylePicker(value: style, onChanged: (_) {}, ink: ink, paper: bg)),
      const SizedBox(height: 20),
      body,
    ]);
    return Scaffold(
      backgroundColor: bg,
      extendBody: true,
      appBar: AppBar(
        backgroundColor: bg,
        foregroundColor: ink,
        title: Text('갤러리', style: TextStyle(color: ink)),
        actions: [IconButton(onPressed: () {}, tooltip: '자랑하기', icon: Icon(Icons.ios_share_rounded, color: ink, size: 22))],
      ),
      body: style == GalleryStyle.wall ? WallpaperBackground(child: content) : content,
      bottomNavigationBar: const AppThemeScope(theme: AppTheme.light, child: MockTabBar(selected: 3)),
    );
  }
}

class EmptyGalleryMock extends StatelessWidget {
  const EmptyGalleryMock({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: ShelfPalette.wall,
        appBar: AppBar(backgroundColor: ShelfPalette.wall, title: const Text('갤러리', style: TextStyle(color: ShelfPalette.ink))),
        extendBody: true,
        body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 120), children: [
          Align(alignment: Alignment.centerLeft, child: GalleryStylePicker(value: GalleryStyle.shelf, onChanged: (_) {}, ink: ShelfPalette.ink, paper: ShelfPalette.wall)),
          const SizedBox(height: 24),
          Opacity(opacity: 0.55, child: ShelfGallery(entries: const [], shelves: 1)),
          const SizedBox(height: 28),
          const Text('첫 LP를 정복하면 여기 꽂혀요', textAlign: TextAlign.center, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ShelfPalette.ink)),
          const SizedBox(height: 6),
          const Text('퀴즈 3단계를 다 깨면 금빛 LP가 돼요', textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, color: ShelfPalette.inkSoft)),
          const SizedBox(height: 20),
          // Continue the song closest to conquered.
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              SizedBox(width: 52, height: 52, child: entries(1).first.coverWidget(radius: 6)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Paper Planes', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: ShelfPalette.ink)),
                  const SizedBox(height: 6),
                  Row(children: [
                    for (var i = 0; i < 3; i++)
                      Expanded(child: Container(height: 5, margin: const EdgeInsets.only(right: 3), decoration: BoxDecoration(color: i < 2 ? const Color(0xFFE3B341) : ShelfPalette.wallLine, borderRadius: BorderRadius.circular(3)))),
                  ]),
                  const SizedBox(height: 4),
                  const Text('2/3단계 · 한 단계만 더!', style: TextStyle(fontSize: 12, color: ShelfPalette.inkSoft)),
                ]),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: () {},
                style: FilledButton.styleFrom(backgroundColor: ShelfPalette.ink, foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                child: const Text('이어하기', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
        ]),
        bottomNavigationBar: const AppThemeScope(theme: AppTheme.light, child: MockTabBar(selected: 3)),
      );
}

class SheetOver extends StatelessWidget {
  final Widget under;
  final Widget sheet;
  const SheetOver({super.key, required this.under, required this.sheet});
  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Stack(children: [
      under,
      const Positioned.fill(child: ColoredBox(color: Color(0x88000000))),
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: Material(
          color: t.background,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 36, height: 4, decoration: BoxDecoration(color: t.stroke, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 18),
              sheet,
            ]),
          ),
        ),
      ),
    ]);
  }
}

class ConquerMock extends StatelessWidget {
  final GalleryStyle style;
  const ConquerMock({super.key, required this.style});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 30, 20, 10),
            child: Column(children: [
              const Spacer(),
              HangInGalleryCard(entry: entries(11).last, number: 11, style: style, onHang: () {}, onLater: () {}, onShare: () {}),
              const Spacer(),
            ]),
          ),
        ),
      );
}

void main() {
  setUpAll(loadDesignFonts);

  testWidgets('gallery looks', (tester) async {
    for (final s in [GalleryStyle.shelf, GalleryStyle.wall, GalleryStyle.stage]) {
      for (final n in [7, 18]) {
        await renderPhone(tester, AppTheme.light, GalleryMock(style: s, count: n), stage, '0${s.index}_${s.name}_$n');
      }
    }
    await renderPhone(tester, AppTheme.light, const EmptyGalleryMock(), stage, '05_empty_shelf');
  });

  testWidgets('flow', (tester) async {
    await renderPhone(tester, AppTheme.dark, const ConquerMock(style: GalleryStyle.shelf), stage, '10_conquer_hang_dark');
    await renderPhone(tester, AppTheme.light, const ConquerMock(style: GalleryStyle.stage), stage, '11_conquer_hang_light');
    final e = entries(5)[4];
    await renderPhone(tester, AppTheme.dark, SheetOver(under: const GalleryMock(style: GalleryStyle.shelf, count: 7), sheet: GalleryLpSheet(entry: e, number: 5)), stage, '12_lp_sheet_dark');
    await renderPhone(tester, AppTheme.light, SheetOver(under: const GalleryMock(style: GalleryStyle.wall, count: 7), sheet: GalleryLpSheet(entry: e, number: 5)), stage, '13_lp_sheet_light');
  });
}
