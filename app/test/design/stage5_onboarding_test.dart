// Stage 5 design previews: onboarding (QA 95, 97, 8).
//   flutter test test/design/stage5_onboarding_test.dart
@Tags(['design'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/i18n.dart';
import 'package:lyrics_translator/app/theme.dart';
import 'package:lyrics_translator/ui/components.dart';
import 'package:lyrics_translator/ui/covers.dart';
import 'package:lyrics_translator/ui/onboarding/onboarding_widgets.dart';

import 'harness.dart';

const stage = 'stage5_onboarding';
const total = 7; // 3 questions, demo, quiz, goal, notification (referral moved after conquer)

// The team-written demo song (assets/onboarding/): no licensing issue.
const demoTitle = 'Porch Light';
const demoArtist = 'Vinylo Band';
const demoLines = [
  DemoLine('I left the porch light on for you', '널 위해 현관 불을 켜뒀어'),
  DemoLine('Even when the night runs long', '밤이 길게 이어져도'),
  DemoLine("You can call it a day, I'll call it ours", '넌 오늘은 여기까지라 해도, 난 우리 하루라 부를래'),
  DemoLine('Humming our song on the way home', '집에 가는 길, 우리 노래를 흥얼거려'),
  DemoLine("Every street sounds like you're near", '어느 길에서든 네가 가까이 있는 것 같아'),
];
const demoNotes = [
  DemoNote('표현', "call it a day: '오늘은 여기까지 하자'는 관용 표현"),
  DemoNote('말장난', "call it ours: 같은 call it을 '우리 것이라 부르다'로 뒤집었어요"),
  DemoNote('발음', "call it a는 '콜리러'처럼 이어서 불러요"),
];

class Q extends StatelessWidget {
  final int step;
  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? footer;
  const Q(this.step, this.title, this.child, {super.key, this.subtitle, this.footer});
  @override
  Widget build(BuildContext context) =>
      OnboardingQuestion(step: step, total: total, title: tr(title), subtitle: subtitle == null ? null : tr(subtitle!), onBack: step > 1 ? () {} : null, onSkip: () {}, footer: footer, child: child);
}

/// Question 1 (+ old 3): direction cards and the reading level chips on one screen.
/// [foreign]: device language isn't Korean → K-pop first and preselected.
Widget directionQ({bool foreign = false}) {
  final en = ChoiceCard(leading: const DirectionBadge(from: 'EN', to: '한'), title: tr('영어 노래'), subtitle: tr('팝송 가사를 한국어로 해석해요'), selected: !foreign, onTap: () {});
  final ko = ChoiceCard(leading: const DirectionBadge(from: '한', to: 'EN'), title: tr('K-pop'), subtitle: tr('Korean lyrics, explained in English · 앱도 영어로 바뀌어요'), selected: foreign, onTap: () {});
  return Q(1, '어떤 노래로 공부할래요?', subtitle: '고른 방향에 맞춰 해석과 퀴즈를 준비할게요.',
      Column(children: [
        ...foreign ? [ko, en] : [en, ko],
        const SizedBox(height: 14),
        LevelChips(title: tr(foreign ? '한국어 가사, 얼마나 읽혀요?' : '영어 가사, 얼마나 읽혀요?'), selected: 1),
      ]),
      footer: PrimaryButton('다음', onPressed: () {}));
}

Widget referralQ() => Q(5, '어디서 Vinylo를 알게 됐어요?', subtitle: '정복 축하해요! 마지막으로 하나만 물어볼게요.', const ReferralGrid(selected: '인스타그램'));

const artists = [
  ArtistPick('a1', 'Lumen'),
  ArtistPick('a2', 'Mellow'),
  ArtistPick('a3', 'Team 9'),
  ArtistPick('a4', 'Nova Lane'),
  ArtistPick('a5', 'Harbor'),
  ArtistPick('a6', 'June Kite'),
  ArtistPick('a7', 'Oak & Ivy'),
  ArtistPick('a8', 'Slow Tide'),
  ArtistPick('a9', 'Paper Sun'),
  ArtistPick('b1', 'Ray Blue'),
  ArtistPick('b2', 'Mirae'),
  ArtistPick('b3', 'Velvet 7'),
];

Widget artistQ({int picked = 2}) => Q(2, '좋아하는 가수를 골라주세요', subtitle: '한 명만 골라도 돼요. 첫 추천곡을 여기서 골라요.',
    Column(children: [const ArtistSearchField(), Expanded(child: ArtistGrid(artists: artists, picked: {'a2', 'a5'}.take(picked).toSet()))]),
    footer: PickCountButton(count: picked, onNext: () {}));

Widget musicAppQ() => Q(3, '평소에 어떤 앱으로 음악 들어요?', subtitle: '듣던 노래를 바로 가져올 수 있게 연결해요.', const MusicAppList(selected: 'Spotify'));

class DemoMock extends StatelessWidget {
  final bool sheet;
  const DemoMock({super.key, this.sheet = false});
  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(children: [
          Column(children: [
            OnboardingHeader(step: 4, total: total, onBack: () {}, onSkip: () {}),
            const Expanded(child: DemoLyricsView(title: demoTitle, artist: demoArtist, lines: demoLines, spotlight: 2)),
          ]),
          if (sheet) ...[
            Positioned.fill(child: Container(color: Colors.black.withValues(alpha: t.isDark ? 0.55 : 0.35))),
            Positioned(left: 0, right: 0, bottom: 0, child: DemoDetailSheet(line: demoLines[2], notes: demoNotes)),
          ],
        ]),
      ),
    );
  }
}

Widget streakQ() => Q(6, '며칠 연속으로 해볼까요?', subtitle: '하루 한 곡, 한 줄이면 충분해요.', const StreakGoalPicker(selected: 7),
    footer: PrimaryButton('7일로 시작하기', onPressed: () {}));

Widget notifyQ() => Q(7, '하루 한 번,\n노래로 공부해요', subtitle: '연속 기록이 끊기기 전에 살짝 알려드릴게요.',
    const NotificationPrePrompt(sampleLine: "call it a day · '오늘은 여기까지'"));

void main() {
  setUpAll(loadDesignFonts);

  testWidgets('onboarding questions + demo', (tester) async {
    for (final (t, n) in [(AppTheme.dark, 'dark'), (AppTheme.light, 'light')]) {
      await renderPhone(tester, t, directionQ(), stage, '01_direction_$n');
      await renderPhone(tester, t, const DemoMock(), stage, '04_demo_coach_$n');
    }
    final t = AppTheme.dark;
    await renderPhone(tester, t, referralQ(), stage, '08b_referral_after_conquer_dark');
    await renderPhone(tester, t, artistQ(), stage, '02_artists_dark');
    await renderPhone(tester, t, musicAppQ(), stage, '03_music_app_dark');
    await renderPhone(tester, t, const DemoMock(sheet: true), stage, '05_demo_detail_dark');
    await renderPhone(tester, t, FirstConquerView(title: demoTitle, correct: 3, total: 3, cover: GeneratedCover(seed: 'demo-$demoTitle', radius: 0)), stage, '08_first_conquer');
    await renderPhone(tester, t, streakQ(), stage, '09_streak_goal_dark');
    await renderPhone(tester, t, notifyQ(), stage, '10_notification_dark');
    await renderPhone(tester, AppTheme.light, streakQ(), stage, '09_streak_goal_light');
  });

  testWidgets('gemini key flow A–E', (tester) async {
    for (final (t, n) in [(AppTheme.dark, 'dark'), (AppTheme.light, 'light')]) {
      await renderPhone(tester, t, const KeyFlowScaffold(step: 0, child: KeyWhyView(expanded: true)), stage, '11_key_a_why_$n');
      await renderPhone(tester, t, const KeyFlowScaffold(step: 1, child: KeyConsentView(age18: true, dataUse: true)), stage, '12_key_b_consent_$n');
    }
    await renderPhone(tester, AppTheme.dark, const KeyFlowScaffold(step: 0, child: KeyWhyView(trialEnded: true)), stage, '11_key_a_trial_ended_dark');
    await renderPhone(tester, AppTheme.dark, const KeyFlowScaffold(step: 1, child: Under18View()), stage, '12b_under18_dark');
    final t = AppTheme.dark;
    await renderPhone(tester, t, const KeyFlowScaffold(step: 0, child: KeyWhyView()), stage, '11_key_a_why_collapsed_dark');
    await renderPhone(tester, t, const KeyFlowScaffold(step: 2, child: KeyGuideSteps()), stage, '13_key_c_guide_dark');
    await renderPhone(tester, t, const KeyFlowScaffold(step: 3, child: KeyEntryView(clipboardKey: 'AIzaSy··········a1F')), stage, '14_key_d_clipboard_dark');
    await renderPhone(tester, t, const KeyFlowScaffold(step: 4, child: KeyResultView(result: KeyResult.ok, songTitle: 'Golden Hour')), stage, '15_key_e_ok_dark');
    for (final r in [KeyResult.format, KeyResult.invalid, KeyResult.region, KeyResult.network]) {
      await renderPhone(tester, t, KeyFlowScaffold(step: 4, child: KeyResultView(result: r)), stage, '16_key_e_fail_${r.name}_dark');
    }
    await renderPhone(tester, AppTheme.light, const KeyFlowScaffold(step: 4, child: KeyResultView(result: KeyResult.ok, songTitle: 'Golden Hour')), stage, '15_key_e_ok_light');
  });

  testWidgets('english app language', (tester) async {
    I18n.lang = 'en';
    addTearDown(() => I18n.lang = 'ko');
    await renderPhone(tester, AppTheme.dark, directionQ(foreign: true), stage, '17_en_direction');
    await renderPhone(tester, AppTheme.dark, const KeyFlowScaffold(step: 1, child: KeyConsentView(age18: true, dataUse: true, terms: true)), stage, '18_en_consent');
  });
}
