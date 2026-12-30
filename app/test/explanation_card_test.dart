import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/llm.dart';
import 'package:lyrics_translator/core/lyrics.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/ui/line_detail.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The line sheet's explanation: meaning and note at first sight, the example under "더보기".
void main() {
  Future<void> open(WidgetTester tester, Explanation e) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final snap = CollectionSnapshot();
    final song = Song(title: 'T', artist: 'A', duration: 52, lyricsType: LyricsType.synced, sourceProvider: 'demo', status: SongStatus.done, addedAt: DateTime(2026));
    snap.addSong(song, LRCParser.parse(DemoContent.lrc));
    final index = snap.linesFor(song.id).first.index;
    snap.cacheExplanation(ExplanationRecord(
        songID: song.id, index: index, targetLanguage: 'ko', engineID: 'x', promptVersion: Prompts.explanationVersion, explanation: e));
    final model = AppModel.test(collection: snap, settings: AppSettings()..hasOnboarded = true, prefs: prefs, baseDir: Directory.systemTemp.createTempSync());
    await tester.pumpWidget(AppScope(
      model: model,
      child: MaterialApp(home: Scaffold(body: LineDetailView(songID: song.id, index: index, canReplay: false))),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('the example and its translation open under 더보기', (tester) async {
    await open(tester, Explanation(expressions: const [
      Expression(phrase: 'take it easy', meaning: '편하게 해', note: '다독일 때 써요.', markedExample: 'Just [take it easy].', exampleTranslation: '그냥 편하게 해.'),
      Expression(phrase: 'let it go', meaning: '예전 해설'),
    ]));
    expect(find.text('편하게 해'), findsOneWidget);
    expect(find.text('다독일 때 써요.'), findsOneWidget);
    expect(find.text('그냥 편하게 해.'), findsNothing);
    expect(find.text('더보기'), findsOneWidget); // none for one kept from before, without an example

    await tester.tap(find.text('더보기'));
    await tester.pump();
    expect(find.textContaining('Just take it easy.', findRichText: true), findsWidgets);
    expect(find.text('그냥 편하게 해.'), findsOneWidget);

    await tester.tap(find.text('접기'));
    await tester.pump();
    expect(find.text('그냥 편하게 해.'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a hidden meaning has its own box, only when there is one', (tester) async {
    const x = Expression(phrase: 'take it easy', meaning: '편하게 해');
    await open(tester, Explanation(expressions: const [x]));
    expect(find.text('펀치라인'), findsNothing);
    expect(find.text('숨은 맥락'), findsNothing);
    await tester.pumpWidget(const SizedBox());

    await open(tester, Explanation(expressions: const [x], hidden: const HiddenMeaning(kind: HiddenKind.punchline, quote: 'low', text: '두 가지 뜻이에요.')));
    expect(find.text('펀치라인'), findsOneWidget);
    expect(find.text('두 가지 뜻이에요.'), findsOneWidget);
    expect(find.text('AI 해설이라 틀릴 수 있어요.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    // Without an expression it stands alone, not under "nothing to learn".
    await open(tester, Explanation(expressions: const [], hidden: const HiddenMeaning(kind: HiddenKind.context, quote: 'low', text: '영화 이야기예요.')));
    expect(find.text('숨은 맥락'), findsOneWidget);
    expect(find.text('더 알아둘 슬랭이나 숨은 맥락은 없어요.'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('an answer with nothing in it says so', (tester) async {
    await open(tester, Explanation(expressions: const []));
    expect(find.text('더 알아둘 슬랭이나 숨은 맥락은 없어요.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
