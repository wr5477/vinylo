import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/main.dart';
import 'package:lyrics_translator/ui/conquer/conquer_celebration.dart';
import 'package:lyrics_translator/ui/gallery/gallery_styles.dart';
import 'package:lyrics_translator/ui/recommend/recommend_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  Future<AppModel> open(WidgetTester tester, {double text = 1}) async {
    SharedPreferences.setMockInitialValues({});
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final m = AppModel.test(
      collection: CollectionSnapshot(),
      settings: AppSettings()
        ..hasOnboarded = true
        ..favoriteArtists = ['Coldplay'],
      prefs: await SharedPreferences.getInstance(),
      baseDir: Directory.systemTemp.createTempSync(),
      shelves: [
        const CuratedShelf('artists-en', 'Pool', '', [ShelfEntry('Fix You', 'Coldplay', null), ShelfEntry('Yellow', 'Coldplay', null)]),
        CuratedShelf('popular', 'Popular', '', [for (var i = 0; i < 12; i++) ShelfEntry('Song $i', 'Band', null)]),
      ],
    );
    await tester.pumpWidget(LyricsTranslatorApp(model: m));
    await tester.pumpAndSettle();
    return m;
  }

  Finder bookmark(String label, [int i = 0]) => find.bySemanticsLabel(label).at(i);

  testWidgets('a favourite is put aside, undone, kept, and leaves once it is added', (tester) async {
    final m = await open(tester);
    expect(find.text('좋아하는 가수의 노래'), findsOneWidget);
    expect(find.text('Coldplay'), findsWidgets);
    await tester.ensureVisible(bookmark('다음에 배울 곡에 담기'));
    await tester.pumpAndSettle();
    await tester.tap(bookmark('다음에 배울 곡에 담기'));
    await tester.pumpAndSettle();
    expect(m.queue.single.title, 'Fix You');
    expect(find.text('다음에 배울 곡에 담았어요 (1/10)'), findsOneWidget);
    expect(find.byType(NextUpCard, skipOffstage: false), findsOneWidget);
    await tester.tap(find.text('되돌리기'));
    await tester.pumpAndSettle();
    expect(m.queue, isEmpty);

    m.toggleQueued(const ShelfEntry('Fix You', 'Coldplay', null));
    expect(AppSettings.fromJson(jsonDecode(jsonEncode(m.settings.toJson())) as Map).queue.single.title, 'Fix You');
    m.collection.songs.add(Song(title: 'Fix You (Live)', artist: 'Coldplay', lyricsType: LyricsType.plain, sourceProvider: 'manual'));
    m.collection.touch();
    expect(m.queue, isEmpty);
    expect([for (final s in m.suggestedShelves) ...s.songs.map((e) => e.title)], isNot(contains('Fix You')));
  });

  testWidgets('ten at most; the full notice opens the list, where one goes out', (tester) async {
    final m = await open(tester, text: 1.6);
    for (var i = 0; i < 10; i++) {
      expect(m.toggleQueued(ShelfEntry('Song $i', 'Band', null)), isTrue);
    }
    await tester.pumpAndSettle();
    final first = bookmark('다음에 배울 곡에 담기');
    await tester.ensureVisible(first);
    await tester.pumpAndSettle();
    await tester.tap(first);
    await tester.pumpAndSettle();
    expect(m.queue, hasLength(10));
    await tester.tap(find.text('정리하기'));
    await tester.pumpAndSettle();
    expect(find.text('다음에 배울 곡  10/10'), findsOneWidget);
    await tester.tap(find.byTooltip('다음에 배울 곡에서 빼기').first);
    await tester.pumpAndSettle();
    expect(m.queue, hasLength(9));
  });

  for (final (size, text) in [(const Size(390, 844), 1.0), (const Size(320, 568), 1.3)]) {
    testWidgets('a conquered song leads to the next one ($size)', (tester) async {
      final m = await open(tester, text: text);
      tester.view.physicalSize = size;
      final e = GalleryEntry(songID: 's', title: 'Yellow', artist: 'Coldplay', conqueredAt: DateTime(2026), number: 1, tone: Colors.amber);
      ShelfEntry? started;
      await tester.pumpWidget(AppScope(
        model: m,
        child: MaterialApp(
          home: ConquerCelebration(
            entry: e,
            subtitle: '첫 시도 정답 90% · 최고 연속 8개 · 2:10',
            nextUp: NextUpCard(songs: const [ShelfEntry('Fix You', 'Coldplay', null), ShelfEntry('Hello', 'Adele', null)], onStart: (e) => started = e),
            continueLabel: '닫기',
          ),
        ),
      ));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('갤러리에 걸기'), findsNothing);
      expect(find.text('자랑하기'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('이 곡 시작하기'));
      await tester.pump();
      await tester.tap(find.text('이 곡 시작하기'));
      expect(started?.title, 'Fix You');
    });
  }
}
