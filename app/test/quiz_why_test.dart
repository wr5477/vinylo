import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/app/dictionaries.dart';
import 'package:lyrics_translator/app/quiz_words.dart';
import 'package:lyrics_translator/app/theme.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/llm.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/quiz.dart';
import 'package:lyrics_translator/ui/quiz_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Under a wrong answer: the AI's reasons, and the word's full card (Jun 1/2). The lines were written for this test.
/// With --dart-define=SHOTS=`dir` it also writes pictures.
const shots = String.fromEnvironment('SHOTS');

class _Engine extends CloudChatEngine {
  var fails = false;
  Completer<void>? wait;
  var asked = <String>[];
  _Engine() : super('k', 'm', null);
  @override
  String get id => 'test';
  @override
  EngineKind get kind => EngineKind.gemini;
  @override
  Future<String> complete({required String system, required String user, required int maxTokens}) async {
    if (!user.contains('Picked: ')) throw LLMError.refused; // the check of the song's words
    asked.add(user);
    await wait?.future;
    if (fails) throw LLMError.refused;
    return '{"right":"river는 도시로 이어지는 물길이라 강이 맞아요.","wrong":"도시는 city예요. 이 줄에서는 강을 따라가서 닿는 곳이에요."}';
  }
}

void main() {
  const text = ['The glass is empty on the table', 'A yellow bird sings in the garden', 'Every window holds a quiet story', 'We follow the river to the city'];
  const korean = ['탁자 위의 잔은 비어 있어', '노란 새가 정원에서 노래해', '모든 창문은 조용한 이야기를 품고 있어', '우리는 강을 따라 도시로 가'];

  testWidgets('a wrong answer gets its reasons, a retry when they fail, and the full word card; no energy spent', (t) async {
    final key = GlobalKey();
    t.view.physicalSize = const Size(780, 1690);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final song = Song(title: 'Song', artist: 'Test', lyricsType: LyricsType.plain, sourceProvider: 'manual');
    final lines = [for (final (i, x) in text.indexed) LyricLine(songID: song.id, index: i, text: x)];
    final snap = CollectionSnapshot()
      ..songs.add(song)
      ..lines.addAll(lines);
    for (final (i, k) in korean.indexed) {
      snap.translations.add(Translation(songID: song.id, index: i, targetLanguage: 'ko', text: k, engineID: 'x', promptVersion: 'x', outcome: Outcome.translated));
    }
    late QuizLookup words;
    await t.runAsync(() async {
      words = (await quizLookup(lines, 'ko'))!;
      await Dictionaries.instance.cardMaker('glass', 'ko');
      if (shots.isEmpty) return;
      final suit = FontLoader('SUIT');
      for (final w in ['Regular', 'Bold']) {
        suit.addFont(Future.value(ByteData.sublistView(File('assets/fonts/SUIT-$w.ttf').readAsBytesSync())));
      }
      await suit.load();
      final flutter = File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.parent.path;
      await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(File('$flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').readAsBytesSync())))).load();
    });
    if (shots.isNotEmpty) AppTheme.fontFamilyOverride = 'SUIT';
    addTearDown(() => AppTheme.fontFamilyOverride = null);
    Future<void> shot(String name) async {
      if (shots.isEmpty) return;
      await t.runAsync(() async {
        final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        File('$shots/$name.png').writeAsBytesSync((await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }

    final engine = _Engine()..fails = true;
    final model = AppModel.test(collection: snap, settings: AppSettings()..hasOnboarded = true, prefs: await SharedPreferences.getInstance(), baseDir: Directory.systemTemp.createTempSync())
      ..engineForTest = engine;
    final before = model.energy;
    await t.pumpWidget(AppScope(
      model: model,
      child: RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(fontFamily: shots.isEmpty ? null : 'SUIT', brightness: Brightness.dark),
          home: QuizSessionView(songID: song.id, level: 1, kind: QuizKind.meaning, words: (_, _) async => words, rng: Random(3)),
        ),
      ),
    ));
    await t.pump();
    await t.pump();
    final dynamic state = t.state(find.byType(QuizSessionView));
    final q = state.q as QuizQuestion;
    final wrong = q.options.firstWhere((o) => o != q.answer);
    await t.tap(find.text(wrong).first);
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    // Nothing is asked before the button is tapped.
    expect(engine.asked, isEmpty);
    await shot('answer');
    await t.tap(find.text('AI 해설'));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('해설을 못 가져왔어요'), findsOneWidget);
    engine.fails = false;
    final wait = engine.wait = Completer();
    await t.tap(find.text('다시 시도'));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('왜 틀렸는지 찾는 중이에요'), findsOneWidget);
    await shot('loading');
    wait.complete();
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('왜 틀렸을까요?'), findsOneWidget);
    expect(find.text('도시는 city예요. 이 줄에서는 강을 따라가서 닿는 곳이에요.'), findsOneWidget);
    expect(engine.asked.last, allOf(contains('Correct answer: ${q.answer}'), contains('Picked: $wrong')));
    expect(model.energy, before);
    await shot('sheet');
    // Opened again, it isn't asked again.
    final asked = engine.asked.length;
    await t.tap(find.byTooltip('닫기').last);
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('왜 틀렸을까요?'), findsNothing);
    await t.tap(find.text('AI 해설'));
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('왜 틀렸을까요?'), findsOneWidget);
    expect(engine.asked.length, asked);
    await t.tap(find.byTooltip('닫기').last);
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    await t.tap(find.byTooltip('문장 저장'));
    await t.pump();
    expect(model.collection.isSaved(song.id, q.lineIndex), isTrue);
    await t.tap(find.byTooltip('저장한 문장에서 빼기'));
    await t.pump();

    await t.ensureVisible(find.byIcon(Icons.open_in_full_rounded).first);
    await t.tap(find.byIcon(Icons.open_in_full_rounded).first);
    for (var i = 0; i < 5; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('이 줄에서').evaluate().length + find.textContaining('1. ').evaluate().length + find.text('명사').evaluate().length + find.text('형용사').evaluate().length + find.text('동사').evaluate().length, greaterThan(0));
    await shot('quiz-big-card');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });
}
