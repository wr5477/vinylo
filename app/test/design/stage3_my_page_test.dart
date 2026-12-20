// Stage 3 design previews: My page (QA 82, 40, 120, 37, 131).
//   flutter test test/design/stage3_my_page_test.dart
@Tags(['design'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/i18n.dart';
import 'package:lyrics_translator/app/theme.dart';
import 'package:lyrics_translator/ui/my/my_page_widgets.dart';

import 'harness.dart';

const stage = 'stage3_my_page';
final today = DateTime(2026, 12, 20);

final showcase = [
  for (final (i, (t, a)) in [('Morning Train', 'Lumen'), ('별빛 산책', '한결'), ('Paper Planes', 'Team 9'), ('Golden Hour', 'Mellow'), ('첫눈', '한결')].indexed)
    ShowcaseItem(songID: 'sc-$i-$t', title: t, artist: a, conqueredAt: DateTime(2026, 12, 2 + i * 4), savedLines: 3 + i),
];

Map<int, CalendarDay> calendarDays() => {
      2: const CalendarDay(songIDs: ['a1'], covers: [null], quiz: true),
      3: const CalendarDay(songIDs: ['a2', 'a3'], covers: [null, null]),
      5: const CalendarDay(songIDs: ['a4'], covers: [null], conquered: true, quiz: true),
      6: const CalendarDay(quiz: true),
      8: const CalendarDay(songIDs: ['a5'], covers: [null]),
      9: const CalendarDay(songIDs: ['a6'], covers: [null], quiz: true),
      12: const CalendarDay(songIDs: ['a7', 'a8', 'a9'], covers: [null, null, null], conquered: true),
      14: const CalendarDay(songIDs: ['b1'], covers: [null], quiz: true),
      15: const CalendarDay(songIDs: ['b2'], covers: [null]),
      17: const CalendarDay(songIDs: ['b3'], covers: [null], conquered: true, quiz: true),
      18: const CalendarDay(quiz: true),
      19: const CalendarDay(songIDs: ['b4'], covers: [null]),
      20: const CalendarDay(songIDs: ['b5'], covers: [null], quiz: true),
    };

class MyPageMock extends StatelessWidget {
  final bool signedIn;
  const MyPageMock({super.key, this.signedIn = true});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        title: const Text('마이페이지'),
        actions: [IconButton(onPressed: () {}, icon: Icon(Icons.settings_outlined, color: t.textPrimary)), const SizedBox(width: 4)],
      ),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 4, 16, MediaQuery.paddingOf(context).bottom + 100), children: [
        ProfileHeaderCard(name: signedIn ? 'Jun' : null, provider: SignInProvider.google, streakDays: 12, showApple: false, localSongs: 24),
        const SizedBox(height: 14),
        MyStatTiles(songs: 24, conquered: 5, phrases: 32, words: 18, onSongs: () {}, onConquered: () {}, onPhrases: () {}, onWords: () {}),
        const SizedBox(height: 10),
        StudyPulseCard(accuracy: 0.82, reviewDue: 3, onReview: () {}),
        const SizedBox(height: 26),
        const MySectionTitle('내 컬렉션 달력'),
        CoverCalendar(month: DateTime(2026, 12), today: today, days: calendarDays()),
        const SizedBox(height: 26),
        const MySectionTitle('정복 진열장', action: '전체 보기'),
        ConquerShowcase(items: showcase),
        const SizedBox(height: 22),
        const MySectionTitle('정보'),
        InfoSection(links: defaultInfoLinks('0.18.20')),
      ]),
      bottomNavigationBar: const MockTabBar(selected: 4),
    );
  }
}

enum EngineState { geminiOk, noKey, needsDownload, downloading }

class EngineMock extends StatelessWidget {
  final EngineState state;
  const EngineMock({super.key, this.state = EngineState.geminiOk});
  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final picking = state == EngineState.needsDownload || state == EngineState.downloading;
    return Scaffold(
      appBar: AppBar(title: const Text('번역 엔진')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
          child: Text('가사를 번역하고 해설할 AI를 골라요. 언제든 바꿀 수 있어요.', style: TextStyle(fontSize: 13.5, height: 1.45, color: t.textSecondary)),
        ),
        // The engine in use stays Gemini until the on-device model is downloaded (feedback P0).
        EngineOptionTile(
          option: EngineOption(
            title: 'Gemini API',
            subtitle: '내 Gemini 키로 빠르고 정확하게. 해설·퀴즈까지 가장 좋아요.',
            icon: Icons.auto_awesome_rounded,
            selected: true,
            status: state == EngineState.noKey ? '키 없음 · 눌러서 연결' : '키 연결됨 ···a1F',
            statusOk: state != EngineState.noKey,
          ),
          onDetail: () {},
        ),
        EngineOptionTile(
          option: EngineOption(
            title: '온디바이스',
            subtitle: '폰 안에서 번역해요. 인터넷·키 없이 무료. 대신 느리고 해설·퀴즈가 짧아요.',
            icon: Icons.phone_android_rounded,
            needs: picking ? '받으면 바로 바뀌어요 · 0.98GB · Wi-Fi 권장' : null,
            needsAction: picking ? '받기' : null,
            progress: state == EngineState.downloading ? 0.42 : null,
          ),
          onNeedsAction: () {},
        ),
        const AdvancedSection(children: [
          EngineOptionTile(option: EngineOption(title: 'LLM 게이트웨이', subtitle: 'OpenAI 호환 서버 주소를 직접 넣어요.', icon: Icons.dns_outlined)),
        ]),
      ]),
    );
  }
}

class DaySheetMock extends StatelessWidget {
  const DaySheetMock({super.key});
  @override
  Widget build(BuildContext context) => Stack(children: [
        const MyPageMock(),
        Positioned.fill(child: Container(color: Colors.black54)),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: DaySongsSheet(date: DateTime(2026, 12, 12), quiz: false, songs: const [
            DaySong('a7', 'Golden Hour', 'Mellow', conquered: true, savedLines: 5),
            DaySong('a8', '별빛 산책', '한결', savedLines: 2),
            DaySong('a9', 'Paper Planes', 'Team 9'),
          ]),
        ),
      ]);
}

class CertificateMock extends StatelessWidget {
  const CertificateMock({super.key});
  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Scaffold(
      backgroundColor: Colors.black.withValues(alpha: 0.9),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(32, 70, 32, 40),
        child: Column(children: [
          Expanded(child: Center(child: CertificateCard(item: showcase[1], number: 2, holder: 'Jun', romanized: 'Byeolbit Sanchaek'))),
          const SizedBox(height: 24),
          Row(children: [
            Expanded(
              child: SizedBox(
                height: 50,
                child: OutlinedButton(
                  onPressed: () {},
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white38), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  child: const Text('닫기', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 50,
                child: FilledButton.icon(
                  onPressed: () {},
                  style: FilledButton.styleFrom(backgroundColor: t.gold, foregroundColor: const Color(0xFF26231F), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
                  icon: const Icon(Icons.ios_share_rounded, size: 18),
                  label: const Text('증서 공유', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

void main() {
  setUpAll(loadDesignFonts);

  testWidgets('my page', (tester) async {
    for (final (t, n) in [(AppTheme.dark, 'dark'), (AppTheme.light, 'light')]) {
      await renderPhone(tester, t, const MyPageMock(), stage, '01_my_signed_in_$n');
      await renderPhone(tester, t, const MyPageMock(signedIn: false), stage, '02_my_signed_out_$n');
      await renderPhone(tester, t, const EngineMock(), stage, '03_engine_$n');
    }
    await renderPhone(tester, AppTheme.dark, const EngineMock(state: EngineState.needsDownload), stage, '04_engine_needs_download_dark');
    await renderPhone(tester, AppTheme.dark, const EngineMock(state: EngineState.downloading), stage, '04b_engine_downloading_dark');
    await renderPhone(tester, AppTheme.light, const EngineMock(state: EngineState.noKey), stage, '04c_engine_no_key_light');
    await renderPhone(tester, AppTheme.dark, const CertificateMock(), stage, '05_certificate');
    await renderPhone(tester, AppTheme.dark, const DaySheetMock(), stage, '07_calendar_day_sheet_dark');
    I18n.lang = 'en';
    await renderPhone(tester, AppTheme.dark, const CertificateMock(), stage, '05b_certificate_en');
    I18n.lang = 'ko';
    // The page scrolled to the bottom: showcase + info.
    tester.view.physicalSize = phone * 3;
    await tester.pumpWidget(designFrame(AppTheme.light, const MyPageMock()));
    await tester.drag(find.byType(ListView).first, const Offset(0, -900));
    await shot(tester, stage, '06_my_bottom_light');
  });
}
