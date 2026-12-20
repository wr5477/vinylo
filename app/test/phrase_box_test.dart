import 'dart:io';

import 'package:flutter/material.dart' hide Route;
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/app/i18n.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/llm.dart';
import 'package:lyrics_translator/core/lyrics.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/main.dart';
import 'package:lyrics_translator/ui/player.dart';
import 'package:lyrics_translator/ui/components.dart';
import 'package:lyrics_translator/ui/phrase/caption_widgets.dart';
import 'package:lyrics_translator/ui/phrase/cinema_widgets.dart';
import 'package:lyrics_translator/ui/phrase/phrase_share_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The phrase box reads like film subtitles (QA #96) and shares a line as a picture (QA #76).
void main() {
  tearDown(() => I18n.lang = 'ko');

  Future<AppModel> open(WidgetTester tester, {List<int> saved = const [], String lang = 'ko', double text = 1, double width = 360}) async {
    tester.view.physicalSize = Size(width, 2400);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({});
    final snap = CollectionSnapshot();
    final song = Song(title: 'Day-Off', artist: 'Team 9', duration: 52, lyricsType: LyricsType.synced, sourceProvider: 'demo', status: SongStatus.done);
    snap.addSong(song, LRCParser.parse(DemoContent.lrc));
    for (final l in snap.linesFor(song.id)) {
      snap.commit(Translated(l.index, '해석 ${l.index}'), songID: song.id, target: 'ko', engineID: 'demo');
    }
    for (final i in saved) {
      snap.toggleSaved(song.id, i);
    }
    final m = AppModel.test(
      collection: snap,
      settings: AppSettings()
        ..hasOnboarded = true
        ..uiLanguage = lang,
      prefs: await SharedPreferences.getInstance(),
      baseDir: Directory.systemTemp.createTempSync(),
    );
    m.selectTab(AppTab.phrases); // before the first frame: the home is not what is tested
    await tester.pumpWidget(LyricsTranslatorApp(model: m));
    await tester.pumpAndSettle();
    return m;
  }

  Finder cut(String text) => find.descendant(of: find.byType(CinemaRow), matching: find.text(keepWords(text)));

  testWidgets('empty: one subtitle on black, and the button opens a song', (tester) async {
    final m = await open(tester);
    expect(find.text('NOW SHOWING · 0 lines from 0 songs'), findsOneWidget);
    expect(find.byTooltip('검색'), findsNothing);
    await tester.tap(find.text('노래 열고 ☆ 누르기'));
    await tester.pump(const Duration(seconds: 1));
    expect(m.selectedTab, AppTab.library);
    expect(find.byType(PlayerView), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('lines fold under their chapter, and a search finds them by translation', (tester) async {
    await open(tester, saved: [1, 2, 3, 4]);
    expect(find.byType(TodayScenes), findsOneWidget);
    expect(find.text('NOW SHOWING · 4 lines from 1 song'), findsOneWidget);
    expect(find.byType(CinemaRow), findsNWidgets(4));
    await tester.tap(find.byType(ChapterHeader));
    await tester.pumpAndSettle();
    expect(find.byType(CinemaRow), findsNothing);
    await tester.tap(find.byTooltip('검색'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '해석 3');
    await tester.pumpAndSettle();
    expect(find.byType(CinemaRow), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text(keepWords('찾는 내용이 없어요')), findsWidgets);
  });

  testWidgets('a cut says when its line is sung, and the star takes it away until undone', (tester) async {
    final m = await open(tester, saved: [1]);
    final p = m.collection.phrases.single;
    final at = lineTimecode(m.collection.line(p.songID, p.index)!.start)!;
    expect(find.descendant(of: find.byType(CinemaRow), matching: find.text(at)), findsOneWidget);
    await tester.tap(find.byTooltip('저장 취소'));
    await tester.pumpAndSettle();
    expect(find.byType(CinemaRow), findsNothing);
    await tester.tap(find.text('실행 취소'));
    await tester.pumpAndSettle();
    expect(find.byType(CinemaRow), findsOneWidget);
  });

  test('the timecode is the real one, or none', () {
    expect(lineTimecode(84.7), '00:01:24');
    expect(lineTimecode(3725), '01:02:05');
    expect(lineTimecode(null), isNull);
    expect(lineTimecode(0.92), isNull);
  });

  testWidgets('holding a line opens its menu, and from there the picture', (tester) async {
    await open(tester, saved: [1]);
    await tester.longPress(cut('해석 1').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('이미지로 공유'));
    await tester.pumpAndSettle();
    final card = find.byType(PhraseShareCard);
    expect(card, findsOneWidget);
    expect(tester.widget<PhraseShareCard>(card).style, ShareCardStyle.caption);
    for (final s in ShareCardStyle.values) {
      await tester.tap(find.text(s.label));
      await tester.pumpAndSettle();
      expect(tester.widget<PhraseShareCard>(card).style, s);
      expect(find.descendant(of: card, matching: find.text(keepWords('해석 1'))), findsWidgets);
    }
    await tester.tap(find.text('해석'));
    await tester.pumpAndSettle();
    expect(find.descendant(of: card, matching: find.text(keepWords('해석 1'))), findsNothing);
  });

  testWidgets('a saved word goes to the line it came from, and can be taken away', (tester) async {
    final m = await open(tester, saved: [1]);
    final p = m.collection.phrases.single;
    m.toggleWord('train', '기차', kind: WordKind.word, songID: p.songID, index: p.index);
    await tester.pumpAndSettle();
    await tester.tap(find.text('단어·표현'));
    await tester.pumpAndSettle();
    expect(find.byType(WordCut), findsOneWidget);
    expect(find.textContaining('FROM · DAY-OFF 00:00:'), findsOneWidget);
    await tester.tap(find.byTooltip('저장 취소'));
    await tester.pumpAndSettle();
    expect(m.collection.words, isEmpty);
  });

  // An overflow fails the test by itself.
  testWidgets('fits a narrow phone in English with large text', (tester) async {
    await open(tester, saved: [1, 2, 3], lang: 'en', text: 1.5, width: 320);
    expect(find.text('Today\'s lines'), findsOneWidget);
    await tester.tap(find.text('Newest'));
    await tester.pumpAndSettle();
    expect(find.byType(SceneDateDivider), findsOneWidget);
    await tester.tap(find.byTooltip('Share as image').first);
    await tester.pumpAndSettle();
    expect(find.byType(SubtitleStillCard), findsOneWidget);
  });

  test('the lines of the day stay the same all day, and need three to choose from', () {
    final all = [
      for (var i = 0; i < 12; i++)
        CaptionData(id: 'S#$i', songID: 'S', text: '$i', songTitle: 'S', artist: 'A', savedAt: DateTime(2026)),
    ];
    final ids = [for (final c in pickTodayLines(all, DateTime(2026, 12, 20, 8))) c.id];
    expect(ids, hasLength(5));
    expect([for (final c in pickTodayLines(all.reversed.toList(), DateTime(2026, 12, 20, 23))) c.id], ids);
    expect([for (final c in pickTodayLines(all, DateTime(2026, 12, 21))) c.id], isNot(ids));
    expect(pickTodayLines(all.take(2).toList(), DateTime(2026, 12, 20)), isEmpty);
  });
}
