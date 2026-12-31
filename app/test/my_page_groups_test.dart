import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/main.dart';
import 'package:lyrics_translator/ui/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

// My page keeps what the user collected; the settings are behind its gear. Every group starts closed with its current setting beside it; one opens at a time.
void main() {
  Future<AppModel> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final m = AppModel.test(
      collection: CollectionSnapshot(),
      settings: AppSettings()..hasOnboarded = true,
      prefs: await SharedPreferences.getInstance(),
      baseDir: Directory.systemTemp.createTempSync(),
    );
    await tester.pumpWidget(LyricsTranslatorApp(model: m));
    await tester.pumpAndSettle();
    m.selectTab(AppTab.my);
    await tester.pumpAndSettle();
    return m;
  }

  testWidgets('My page has the calendar, the coupon and 실험중, and no settings or info', (tester) async {
    await open(tester);
    expect(find.text('내 컬렉션 달력'), findsOneWidget);
    expect(find.text('실험중'), findsOneWidget);
    for (final g in ['정복 진열장', '정보', '고객지원', 'LP 받는 방법', '테마', '계정 및 데이터', '버전']) {
      expect(find.text(g), findsNothing, reason: g);
    }
    // No gap under the last week: the tab bar's height isn't the grid's.
    final grid = tester.getRect(find.byType(GridView).last), last = tester.getRect(find.text('28').last);
    expect(grid.bottom - last.bottom, lessThan(110));
  });

  testWidgets('asking for the settings opens them at the translation engine', (tester) async {
    final m = await open(tester);
    m.selectTab(AppTab.library);
    m.openSettings();
    await tester.pumpAndSettle();
    expect(find.byType(SettingsView), findsOneWidget);
    expect(find.text('키 없음 · 눌러서 연결'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(SettingsView), findsNothing);
    expect(m.selectedTab, AppTab.my);
  });

  testWidgets('groups start closed and open one at a time', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('설정'));
    await tester.pumpAndSettle();
    for (final g in ['테마', '번역 엔진', '언어', '가사 기본 설정', '음악 앱', '계정 및 데이터']) {
      expect(find.text(g), findsOneWidget, reason: g);
    }
    expect(find.text('발음 표시'), findsNothing);
    expect(find.text('발음 끔'), findsOneWidget, reason: 'the closed row shows the setting');
    expect(find.text('Spotify 계정'), findsNothing);

    await tester.tap(find.text('가사 기본 설정'));
    await tester.pumpAndSettle();
    expect(find.text('발음 표시'), findsOneWidget);
    await tester.tap(find.text('테마'));
    await tester.pumpAndSettle();
    expect(find.text('배경'), findsOneWidget);
    expect(find.text('발음 표시'), findsNothing, reason: 'one group at a time');
    await tester.tap(find.text('테마'));
    await tester.pumpAndSettle();
    expect(find.text('배경'), findsNothing);
  });

  testWidgets('실험중: 유형별 보기 Off to begin with; 지금 풀 곡, 퀴즈 그림 and 단계 표시 are settled', (tester) async {
    final m = await open(tester);
    await tester.scrollUntilVisible(find.text('실험중'), 200, scrollable: find.byType(Scrollable).hitTestable().first);
    await tester.ensureVisible(find.text('실험중'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('실험중'));
    await tester.pumpAndSettle();
    (bool, bool, bool, bool) now(AppSettings s) => (s.quizTwoAcross, s.quizRecord, s.quizRing, s.quizByKind);
    expect(now(m.settings), (true, true, true, false));
    expect(find.text('LP 둘레'), findsNothing);
    expect(find.text('지금 풀 곡 한 줄에'), findsNothing);
    // 유형별 보기's On; the second On is the quiz mini player's (then 퀴즈 효과음's).
    await tester.tap(find.text('On').first);
    await tester.pumpAndSettle();
    expect(now(AppSettings.fromJson(m.settings.toJson())), (true, true, true, true));
    expect(m.settings.quizMiniPlayer, isFalse);
    await tester.ensureVisible(find.text('On').at(1));
    await tester.tap(find.text('On').at(1));
    await tester.pumpAndSettle();
    expect(AppSettings.fromJson(m.settings.toJson()).quizMiniPlayer, isTrue);

    // An older choice saved on the phone is not read.
    expect(now(AppSettings.fromJson({'quizTwoAcross': false, 'quizRecord': false, 'quizRing': false})), (true, true, true, false));
  });
}
