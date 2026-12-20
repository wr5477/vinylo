// Stage 4 design previews: study cards inside the quiz (QA #139). Design only, coding on hold.
//   flutter test test/design/stage4_study_test.dart
@Tags(['design'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/i18n.dart';
import 'package:lyrics_translator/app/theme.dart';
import 'package:lyrics_translator/ui/components.dart';
import 'package:lyrics_translator/ui/covers.dart';
import 'package:lyrics_translator/ui/quiz/study_widgets.dart';

import 'harness.dart';

const stage = 'stage4_study';

const stages = [
  StudyStage(level: 1, name: '익히기', range: '앞 절반 · 첫 후렴까지 (1~12줄)', from: 0, to: 0.5, cards: 2, questions: 6, done: true),
  StudyStage(level: 2, name: '채우기', range: '뒤 절반 (13~24줄) + 1단계 오답', from: 0.5, to: 1, cards: 4, questions: 8),
  StudyStage(level: 3, name: '외우기', range: '전체 가사 · 줄 조립 많이', from: 0, to: 1, cards: 1, questions: 10, locked: true),
];

class PathMock extends StatelessWidget {
  const PathMock({super.key});
  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Scaffold(
      appBar: AppBar(leading: Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: t.textPrimary), title: const Text('퀴즈')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 30), children: [
        Row(children: [
          const SizedBox(width: 64, height: 64, child: GeneratedCover(seed: 'demo-Porch Light', radius: 8)),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Porch Light', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: t.textPrimary)),
              Text('Vinylo Band · 24줄', style: TextStyle(fontSize: 13, color: t.textTertiary)),
            ]),
          ),
        ]),
        const SizedBox(height: 22),
        const StudyStagePath(stages: stages),
        const SizedBox(height: 6),
        Text('카드는 내가 저장한 문장 → 이미 본 세부 해설 → 낯선 단어 순서로 골라요. AI가 없어도 나와요.',
            style: TextStyle(fontSize: 12.5, height: 1.5, color: t.textTertiary)),
      ]),
    );
  }
}

class CardMock extends StatelessWidget {
  final int level;
  final int index, count;
  final Widget card;
  final String cta;
  final String? noSegment;
  const CardMock({super.key, required this.level, required this.index, required this.count, required this.card, required this.cta, this.noSegment});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Column(children: [
            StudyCardsHeader(level: level, stageName: stages[level - 1].name, index: index, count: count, onSkip: () {}, onClose: () {}),
            const SizedBox(height: 18),
            Expanded(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: SingleChildScrollView(child: card))),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
              child: Column(children: [
                SegmentListenBar(range: stages[level - 1].range, available: noSegment == null, unavailableReason: noSegment),
                const SizedBox(height: 12),
                PrimaryButton(cta, onPressed: () {}),
              ]),
            ),
          ]),
        ),
      );
}

const detailCard = StudyCard(
  expression: 'call it a day',
  meaning: '오늘은 여기까지 하다',
  note: '일을 끝낼 때 쓰는 관용 표현. 노래에선 call it ours로 뒤집어서 "우리 하루라 부를래"가 돼요.',
  line: "You can call it a day, I'll call it ours",
  lineTranslation: '넌 오늘은 여기까지라 해도, 난 우리 하루라 부를래',
  source: StudyCardSource.detail,
  songTitle: 'Porch Light',
);

const reviewCard = StudyCard(
  expression: 'porch light',
  meaning: '현관 불',
  note: '1단계 빈칸 문제에서 틀렸어요. leave the light on = 불을 켜 두다 (기다린다는 뜻으로 자주 써요).',
  line: 'I left the porch light on for you',
  lineTranslation: '널 위해 현관 불을 켜뒀어',
  source: StudyCardSource.review,
  songTitle: 'Porch Light',
);

const koCard = StudyCard(
  expression: '설레다',
  reading: 'seolle-da',
  meaning: 'to feel a flutter of excitement',
  note: 'The heart-racing feeling before something good, like a first date. No exact English word.',
  line: '너를 보면 아직도 설레',
  lineTranslation: 'Seeing you still makes my heart flutter',
  source: StudyCardSource.saved,
  songTitle: '별빛 산책',
  saved: true,
);

void main() {
  setUpAll(loadDesignFonts);

  testWidgets('study cards', (tester) async {
    for (final (t, n) in [(AppTheme.dark, 'dark'), (AppTheme.light, 'light')]) {
      await renderPhone(tester, t, const PathMock(), stage, '01_stage_path_$n');
      await renderPhone(tester, t, const CardMock(level: 1, index: 0, count: 2, card: detailCard, cta: '다음 카드'), stage, '02_card_stage1_$n');
    }
    final t = AppTheme.dark;
    await renderPhone(tester, t, const CardMock(level: 1, index: 1, count: 2, card: detailCard, cta: '문제 풀기', noSegment: 'iOS Spotify에선 구간 재생이 안 돼요 · 음악 앱에서 직접 틀어주세요'), stage, '05_segment_unavailable_dark');
    I18n.lang = 'en';
    await renderPhone(tester, t, const CardMock(level: 1, index: 0, count: 2, card: koCard, cta: '다음 카드'), stage, '06_korean_card_en_dark');
    I18n.lang = 'ko';
    await renderPhone(tester, t, const CardMock(level: 2, index: 3, count: 4, card: reviewCard, cta: '문제 풀기'), stage, '03_card_stage2_review_dark');
    await renderPhone(
        tester,
        t,
        const CardMock(
            level: 3,
            index: 0,
            count: 1,
            card: SavedLinesPreview(lines: [
              ("You can call it a day, I'll call it ours", '넌 오늘은 여기까지라 해도, 난 우리 하루라 부를래'),
              ('Humming our song on the way home', '집에 가는 길, 우리 노래를 흥얼거려'),
              ("Every street sounds like you're near", '어느 길에서든 네가 가까이 있는 것 같아'),
            ]),
            cta: '문제 풀기'),
        stage,
        '04_stage3_saved_preview_dark');
  });
}
