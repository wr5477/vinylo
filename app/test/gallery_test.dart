import 'dart:io';

import 'package:flutter/material.dart' hide Route;
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/app/i18n.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/lyrics.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/racks.dart';
import 'package:lyrics_translator/main.dart';
import 'package:lyrics_translator/ui/components.dart';
import 'package:lyrics_translator/ui/gallery.dart';
import 'package:lyrics_translator/ui/gallery/crate_gallery.dart';
import 'package:lyrics_translator/ui/gallery/crate_sheets.dart';
import 'package:lyrics_translator/ui/quiz_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The conquered songs in a record shop's racks (QA #140).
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

  String front(WidgetTester tester) => tester.widget<RecordCaption>(find.byType(RecordCaption)).record.entry.title;

  Future<void> dig(WidgetTester tester, double dx) async {
    await tester.drag(find.byType(RackStage), Offset(dx, 0));
    await settle(tester);
  }

  testWidgets('empty: goes on with a quiz, and offers nothing to buy or share', (tester) async {
    await open(tester, []);
    expect(find.byTooltip('자랑하기'), findsNothing);
    expect(find.text('NEW'), findsNothing);
    expect(find.textContaining('새 랙'), findsNothing);
    await tester.tap(find.text('이어서 공부하기'));
    await settle(tester);
    expect(find.byType(QuizSessionView), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('swiping digs through the rack and goes round', (tester) async {
    await open(tester, [3, 2, 1]);
    expect(front(tester), '별빛 산책 2');
    expect(find.text('03 / 03'), findsOneWidget);
    await dig(tester, -200);
    expect(front(tester), 'Morning Train 1');
    expect(find.text('02 / 03'), findsOneWidget);
    await dig(tester, 200);
    expect(front(tester), '별빛 산책 2');
    await dig(tester, 200);
    expect(front(tester), '별빛 산책 0');
    await dig(tester, -200);
    expect(front(tester), '별빛 산책 2');
  });

  testWidgets('tapping an edge brings that record to the front', (tester) async {
    await open(tester, [4, 3, 2, 1]);
    final rack = tester.getRect(find.byType(RackStage));
    // The second edge, at the height of the rail, where it has not leaned yet.
    await tester.tapAt(Offset(rack.left + 22 + 240 + 4 + 10 + 4, rack.bottom - 18));
    await settle(tester);
    expect(front(tester), 'Morning Train 1');
  });

  testWidgets('the swipe hint shows on the first visit only', (tester) async {
    final m = await open(tester, [2, 1]);
    expect(find.byType(SwipeHint), findsOneWidget);
    expect(front(tester), 'Morning Train 1');
    await tester.pump(const Duration(seconds: 4));
    await settle(tester);
    expect(find.byType(SwipeHint), findsNothing);
    expect(front(tester), 'Morning Train 1');
    m.selectTab(AppTab.quiz);
    await settle(tester);
    m.selectTab(AppTab.gallery);
    await settle(tester);
    expect(find.byType(SwipeHint), findsNothing);
  });

  testWidgets('ten to a rack; the eleventh opens the next, and the index finds any', (tester) async {
    await open(tester, [for (var i = 12; i > 0; i--) i]);
    expect(find.text('est. 2026 · 12 records · 2 crates'), findsOneWidget);
    expect(find.text('  2/10'), findsOneWidget);
    expect(find.byType(PlatinumFrame), findsOneWidget);
    await tester.tap(find.byType(RackTape));
    await settle(tester);
    await tester.tap(find.text('MY FIRST CRATE'));
    await settle(tester);
    expect(find.text('10 / 10'), findsOneWidget);
    await tester.tap(find.byTooltip('전체 보기'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), 'train 11');
    await settle(tester);
    await tester.tap(find.text('Morning Train 11').last);
    await settle(tester);
    expect(front(tester), 'Morning Train 11');
    expect(find.text('02 / 02'), findsOneWidget);
  });

  testWidgets('a record goes to storage and back, still conquered', (tester) async {
    final m = await open(tester, [3, 2, 1]);
    await tester.tap(find.byType(StickyNote).last);
    await settle(tester);
    await tester.tap(find.text(keepWords('보관 상자로')));
    await settle(tester);
    expect(front(tester), 'Morning Train 1');
    expect(find.text('est. 2026 · 3 records · 1 crate'), findsOneWidget);
    expect(m.settings.racks.placed.values, contains(Racks.storage));
    expect(find.text('실행 취소'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await settle(tester);
    expect(find.text('실행 취소'), findsNothing);
    await tester.tap(find.byType(RackTape));
    await settle(tester);
    await tester.tap(find.text('STORAGE'));
    await settle(tester);
    await tester.tap(find.text('별빛 산책 2').last); // the first is on its drawn cover
    await settle(tester);
    await tester.tap(find.text(keepWords('랙에 다시 꽂기')));
    await settle(tester);
    expect(front(tester), '별빛 산책 2');
    expect(find.text('03 / 03'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('a new rack is offered once the newest is nearly full', (tester) async {
    final m = await open(tester, [for (var i = 8; i > 0; i--) i]);
    await tester.tap(find.text('+ 새 랙'));
    await settle(tester);
    expect(find.text('  0/10'), findsOneWidget);
    expect(find.text('+ 새 랙'), findsNothing);
    expect(find.text(keepWords('다음 LP가 여기 꽂혀요')), findsOneWidget);
    expect(m.settings.racks.names, hasLength(2));
    await tester.tap(find.byType(RackTape));
    await settle(tester);
    await tester.tap(find.byTooltip('삭제'));
    await settle(tester);
    expect(m.settings.racks.names, hasLength(1));
    expect(find.text('  8/10'), findsOneWidget);
  });

  testWidgets('an LP gets dusty after two weeks without a review, and shines again after one', (tester) async {
    final m = await open(tester, [20, 1]);
    expect(galleryEntries(m).map((e) => e.dusty), [true, false]);
    await dig(tester, -200);
    expect(tester.widget<ShopButton>(find.widgetWithText(ShopButton, '복습하고 닦기')).filled, isTrue);
    m.quiz.recordReview(galleryEntries(m).first.songID);
    expect(galleryEntries(m).map((e) => e.dusty), [false, false]);
  });

  testWidgets('an LP racked from the quiz drops in once', (tester) async {
    final m = await open(tester, [3, 0]);
    m.selectTab(AppTab.quiz);
    await settle(tester);
    m.hangInGallery(galleryEntries(m).last.songID);
    await tester.pump();
    await tester.pump();
    expect(find.byType(DropIn), findsOneWidget);
    await settle(tester);
    expect(m.selectedTab, AppTab.gallery);
    expect(m.galleryArrival, isNull);
    expect(find.byType(DropIn), findsNothing);
  });

  // An overflow fails the test by itself.
  testWidgets('fits a narrow phone in English with large text, and so do its sheets and pictures', (tester) async {
    await open(tester, [for (var i = 18; i > 0; i--) i], lang: 'en', text: 1.5, width: 320);
    await dig(tester, -200);
    expect(find.text('Byeolbit sanchaek 16'), findsOneWidget);
    await tester.tap(find.byTooltip('See all'));
    await settle(tester);
    await tester.tap(find.text('By rack'));
    await settle(tester);
    await tester.tap(find.byTooltip('Back'));
    await settle(tester);
    await tester.tap(find.byType(RackTape));
    await settle(tester);
    await tester.tapAt(const Offset(10, 10));
    await settle(tester);
    await tester.tap(find.byTooltip('Show off'));
    await settle(tester);
    expect(find.byType(CratePoster), findsOneWidget);
    await tester.tap(find.text('Front LP only'));
    await settle(tester);
    await tester.tapAt(const Offset(10, 10));
    await settle(tester);
    await tester.tap(find.byType(PlatinumFrame));
    await settle(tester);
    expect(find.byType(PlatinumPoster), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await settle(tester);
    await tester.tap(find.byType(StickyNote).last);
    await settle(tester);
    expect(find.byType(RecordDetail), findsOneWidget);
  });
}
