import 'dart:async';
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

/// An engine whose explanation arrives only when the test says so.
class _SlowEngine implements TranslationEngine {
  final answer = Completer<Explanation>();
  @override
  String get id => 'slow';
  @override
  bool get isAvailable => true;
  @override
  EngineKind get kind => EngineKind.gemini;
  @override
  Stream<LineResult> translateSong(List<LyricLine> lines, Language target) => const Stream.empty();
  @override
  Future<Explanation> explain(LyricLine line, List<LyricLine> context, Language target) => answer.future;
}

void main() {
  testWidgets('explanation: an error and a retry after 15 s, and a late answer still shows', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final snap = CollectionSnapshot();
    final song = Song(title: 'T', artist: 'A', duration: 52, lyricsType: LyricsType.synced, sourceProvider: 'demo', status: SongStatus.done, addedAt: DateTime(2026));
    snap.addSong(song, LRCParser.parse(DemoContent.lrc));
    final model = AppModel.test(collection: snap, settings: AppSettings()..hasOnboarded = true, prefs: prefs, baseDir: Directory.systemTemp.createTempSync());
    final engine = _SlowEngine();
    final index = snap.linesFor(song.id).first.index;

    await tester.pumpWidget(AppScope(
      model: model,
      child: MaterialApp(home: Scaffold(body: LineDetailView(songID: song.id, index: index, canReplay: false, engine: engine))),
    ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 14));
    expect(find.text('다시 시도'), findsNothing);

    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('응답이 15초 넘게 오지 않았어요.'), findsOneWidget);
    expect(find.text('다시 시도'), findsOneWidget);

    engine.answer.complete(Explanation(expressions: const [Expression(phrase: 'late', meaning: '늦게 온 해설')], structure: '', usage: '', example: ''));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('늦게 온 해설'), findsOneWidget);
    expect(find.text('다시 시도'), findsNothing);
    expect(model.cachedExplanation(song.id, index), isNotNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
