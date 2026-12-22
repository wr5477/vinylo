import 'dart:io';

import 'package:flutter/material.dart' hide Route;
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/app/i18n.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/lyrics.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/main.dart';
import 'package:lyrics_translator/ui/gallery.dart';
import 'package:lyrics_translator/ui/gallery/gallery_styles.dart';
import 'package:lyrics_translator/ui/quiz_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The conquered songs as LP shelves or a stage map (QA #140).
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

  testWidgets('empty: goes on with a quiz, and offers nothing to buy or share', (tester) async {
    await open(tester, []);
    expect(find.byTooltip('자랑하기'), findsNothing);
    expect(find.text('NEW'), findsNothing);
    await tester.tap(find.text('이 노래 퀴즈 풀기'));
    await settle(tester);
    expect(find.byType(QuizSessionView), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('ten to a shelf, one NEW, and a map of the same songs', (tester) async {
    final m = await open(tester, [for (var i = 12; i > 0; i--) i]);
    expect(find.text('10/10'), findsOneWidget);
    expect(find.text('2/10'), findsOneWidget);
    expect(find.text('NEW'), findsOneWidget);
    await tester.tap(find.text('스테이지'));
    await settle(tester);
    expect(m.settings.galleryMap, isTrue);
    // No stage covers another, number and all.
    final nodes = [for (final e in find.byWidgetPredicate((w) => w is HangIn).evaluate()) tester.getRect(find.byWidget(e.widget))];
    expect(nodes, hasLength(12));
    for (final (i, a) in nodes.indexed) {
      for (final b in nodes.skip(i + 1)) {
        expect(a.overlaps(b), isFalse);
      }
    }
    // The map opened at the next stage; its top says how far the next zone is.
    await tester.drag(find.byType(StageMapGallery), const Offset(0, 3000));
    await settle(tester);
    expect(find.text('다음 구역까지 8곡'), findsOneWidget);
  });

  testWidgets('an LP fades after two weeks without a review, and shines again after one', (tester) async {
    final m = await open(tester, [20, 1]);
    expect(galleryEntries(m).map((e) => e.faded), [true, false]);
    m.quiz.recordReview(galleryEntries(m).first.songID);
    expect(galleryEntries(m).map((e) => e.faded), [false, false]);
  });

  testWidgets('an LP hung from the quiz drops in once', (tester) async {
    final m = await open(tester, [3, 0]);
    m.selectTab(AppTab.quiz);
    await settle(tester);
    m.hangInGallery(galleryEntries(m).last.songID);
    await settle(tester);
    expect(m.selectedTab, AppTab.gallery);
    expect(m.galleryArrival, isNull);
  });

  // An overflow fails the test by itself.
  testWidgets('fits a narrow phone in English with large text, and so do its sheet and pictures', (tester) async {
    await open(tester, [for (var i = 18; i > 0; i--) i], lang: 'en', text: 1.5, width: 320);
    await tester.tap(find.text('NEW'));
    await settle(tester);
    expect(find.byType(GalleryLpSheet), findsOneWidget);
    await tester.tap(find.text('Show off'));
    await settle(tester);
    expect(find.byType(ConqueredPoster), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await settle(tester);
    await tester.tap(find.byTooltip('Show off'));
    await settle(tester);
    expect(find.byType(ShelfPoster), findsOneWidget);
  });
}
