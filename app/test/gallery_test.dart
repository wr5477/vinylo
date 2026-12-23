import 'dart:io';

import 'package:flutter/material.dart' hide Route;
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/app/i18n.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/lyrics.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The gallery tab: the conquered songs as a route on a paper spread (QA #78).
void main() {
  // The gold rims of conquered songs never stop turning, so pumpAndSettle would not return.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  tearDown(() => I18n.lang = 'ko');

  /// [rested]: for each conquered song, how many days ago that was. One more song is not conquered.
  Future<AppModel> open(WidgetTester tester, List<int> rested, {String lang = 'ko', double text = 1, double width = 360}) async {
    tester.view.physicalSize = Size(width, 1400);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({});
    final snap = CollectionSnapshot();
    for (var i = 0; i <= rested.length; i++) {
      final song = Song(
          title: i.isEven ? '별빛 산책 $i' : 'Morning Train $i', artist: 'Team 9', lyricsType: LyricsType.synced, sourceProvider: 'demo', status: SongStatus.done,
          conqueredAt: i < rested.length ? DateTime.now().subtract(Duration(days: rested[i])) : null);
      snap.addSong(song, LRCParser.parse(DemoContent.lrc));
    }
    final m = AppModel.test(
      collection: snap,
      settings: AppSettings()
        ..hasOnboarded = true
        ..uiLanguage = lang,
      prefs: await SharedPreferences.getInstance(),
      baseDir: Directory.systemTemp.createTempSync(),
    );
    m.selectTab(AppTab.gallery);
    await tester.pumpWidget(LyricsTranslatorApp(model: m));
    await settle(tester);
    return m;
  }

  testWidgets('empty: goes on with a quiz', (tester) async {
    final m = await open(tester, []);
    await tester.tap(find.text('퀴즈 하러 가기'));
    await settle(tester);
    expect(m.selectedTab, AppTab.quiz);
  });

  testWidgets('the conquered songs, in the order they were conquered, and the next to come', (tester) async {
    await open(tester, [3, 1, 2]);
    expect(find.text('LP 3장'), findsOneWidget);
    expect(find.bySemanticsLabel('1번째 LP, 별빛 산책 0 · Team 9'), findsOneWidget);
    expect(find.bySemanticsLabel('3번째 LP, Morning Train 1 · Team 9'), findsOneWidget);
    expect(find.text('다음 LP'), findsWidgets);
  });

  testWidgets('a song conquered from the quiz opens the gallery', (tester) async {
    final m = await open(tester, [1]);
    m.hangInGallery(m.collection.songs.first.id);
    await settle(tester);
    expect(m.selectedTab, AppTab.gallery);
    expect(m.galleryArrival, isNull);
  });

  testWidgets('fits a narrow phone in English with large text', (tester) async {
    await open(tester, [5, 4, 3, 2, 1], lang: 'en', text: 1.3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fits a narrow phone in Spanish with large text', (tester) async {
    await open(tester, [5, 4, 3, 2, 1], lang: 'es', text: 1.3);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fits a narrow phone in Turkish with large text', (tester) async {
    await open(tester, [5, 4, 3, 2, 1], lang: 'tr', text: 1.3);
    expect(tester.takeException(), isNull);
  });
}
