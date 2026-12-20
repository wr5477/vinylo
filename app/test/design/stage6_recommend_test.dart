// Stage 6 design previews: recommendations (QA 89, 99, 100).
//   flutter test test/design/stage6_recommend_test.dart
@Tags(['design'])
library;

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/theme.dart';
import 'package:lyrics_translator/ui/conquer/conquer_celebration.dart';
import 'package:lyrics_translator/ui/covers.dart';
import 'package:lyrics_translator/ui/recommend/recommend_widgets.dart';

import 'harness.dart';

const stage = 'stage6_recommend';

/// Stand-in for an iTunes artwork photo (no network in tests): gradient + soft shapes + type.
class FakeArtwork extends StatelessWidget {
  final int seed;
  final String text;
  const FakeArtwork(this.seed, this.text, {super.key});
  @override
  Widget build(BuildContext context) {
    final r = Random(seed);
    final hue = r.nextDouble() * 360;
    final a = HSLColor.fromAHSL(1, hue, 0.45, 0.32).toColor();
    final b = HSLColor.fromAHSL(1, (hue + 40) % 360, 0.55, 0.62).toColor();
    return Container(
      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a, b])),
      child: Stack(children: [
        Positioned(right: -20 + r.nextDouble() * 20, top: 10 + r.nextDouble() * 30, child: Container(width: 70, height: 70, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.18)))),
        Positioned(left: 10, bottom: 34, right: 10, child: Text(text.toUpperCase(), maxLines: 1, overflow: TextOverflow.clip, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 1.5, color: Colors.white.withValues(alpha: 0.85)))),
      ]),
    );
  }
}

RecommendItem item(int i, String title, String artist, {String? tag, bool bookmarked = false}) =>
    RecommendItem('r$i', title, artist, tag: tag, bookmarked: bookmarked, tone: HSLColor.fromAHSL(1, Random(i).nextDouble() * 360, 0.45, 0.4).toColor(), cover: FakeArtwork(i, title));

final taste = [item(1, 'Golden Hour', 'Mellow', tag: '쉬움'), item(2, 'Low Tide', 'Harbor', tag: '발라드'), item(3, 'Neon Rain', 'Mellow'), item(4, 'Late Bus', 'Harbor', tag: '쉬움')];
final likeThis = [item(5, 'Paper Planes', 'Team 9', tag: '슬랭'), item(6, 'Northbound', 'Nova Lane'), item(7, 'Kite Season', 'June Kite', bookmarked: true), item(8, 'Ember', 'Ray Blue')];
final chart = [item(9, 'Overdrive', 'Velvet 7', tag: '인기 #1'), item(10, 'Sundial', 'Paper Sun', tag: '인기 #2'), item(11, 'Static', 'Slow Tide', tag: '인기 #3'), item(12, 'Halo', 'Oak & Ivy', tag: '인기 #4')];
final kpopChart = [item(21, '첫눈', '한결', tag: '인기 #1'), item(22, '별빛 산책', '한결', tag: '인기 #2'), item(23, '여름밤', 'Mirae', tag: '인기 #3'), item(24, '파도', 'Velvet 7', tag: '인기 #4')];
final starter = [item(13, 'Porch Light', 'Vinylo Band', tag: '쉬움'), item(14, 'Morning Train', 'Lumen', tag: '쉬움'), item(15, 'Blue Hour', 'Mirae', tag: '쉬움')];

enum ToastShown { none, added, full }

class HomeMock extends StatelessWidget {
  final bool states;
  final bool kpop;
  final ToastShown toast;
  const HomeMock({super.key, this.states = false, this.kpop = false, this.toast = ToastShown.none});
  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Scaffold(
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: Stack(children: [
          ListView(padding: const EdgeInsets.only(bottom: 120), children: [
            Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 0), child: Text('추천', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: t.textPrimary))),
            RecommendShelf(
              title: '내 취향',
              why: kpop ? '좋아하는 가수 · 한결, Mirae' : '좋아하는 가수 · Mellow, Harbor',
              icon: Icons.favorite_rounded,
              items: taste,
              coverStates: states ? {'r2': CoverState.loading, 'r3': CoverState.failed} : const {},
              leaving: states ? {'r1': 0.55} : const {},
              onMore: () {},
            ),
            RecommendShelf(title: '이 노래가 좋다면', why: "최근 추가한 'Golden Hour'와 비슷해요", icon: Icons.auto_awesome_rounded, items: likeThis, onMore: () {}),
            RecommendShelf(
                title: '이번 주 인기',
                why: kpop ? 'Apple Music 한국 차트 · K-pop만' : 'Apple Music 한국 차트 속 영어 노래',
                icon: Icons.trending_up_rounded,
                items: kpop ? kpopChart : chart,
                onMore: () {}),
            RecommendShelf(title: '처음 공부하기 좋은', why: '느리고 가사가 또렷한 곡', icon: Icons.school_outlined, items: starter),
          ]),
          if (toast != ToastShown.none)
            Positioned(
              left: 0,
              right: 0,
              bottom: 110,
              child: QueueToast(title: 'Golden Hour', count: 10, kind: toast == ToastShown.full ? ToastKind.full : ToastKind.added),
            ),
        ]),
      ),
      bottomNavigationBar: const MockTabBar(selected: 0),
    );
  }
}

class NextUpMock extends StatelessWidget {
  const NextUpMock({super.key});
  @override
  Widget build(BuildContext context) => ConquerCelebration(
        title: 'Porch Light',
        subtitle: '3단계까지 모두 통과했어요',
        cover: const GeneratedCover(seed: 'demo-Porch Light', radius: 0),
        nextUp: NextUpCard(headline: '다음 곡은 이거 어때요?', queue: [likeThis[2], taste[0], chart[1], starter[1]]),
      );
}

void main() {
  setUpAll(loadDesignFonts);

  testWidgets('recommend', (tester) async {
    for (final (t, n) in [(AppTheme.dark, 'dark'), (AppTheme.light, 'light')]) {
      await renderPhone(tester, t, const HomeMock(), stage, '01_home_shelves_$n');
    }
    await renderPhone(tester, AppTheme.dark, const HomeMock(states: true, toast: ToastShown.added), stage, '02_states_added_loading_failed_toast_dark');
    await renderPhone(tester, AppTheme.dark, const HomeMock(kpop: true, toast: ToastShown.full), stage, '04_kpop_direction_queue_full_dark');
    await renderPhone(tester, AppTheme.dark, const NextUpMock(), stage, '03_next_up_after_conquer_dark');
  });
}
