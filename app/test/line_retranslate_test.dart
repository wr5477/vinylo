import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/app/theme.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/llm.dart';
import 'package:lyrics_translator/core/lyrics.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/quiz_check.dart';
import 'package:lyrics_translator/ui/line_detail.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Answers when the test says so, and keeps what it was asked.
class _Engine extends CloudChatEngine {
  _Engine() : super('k', 'm', null);
  final asked = <String>[];
  late Completer<String> next;
  @override
  String get id => 'test';
  @override
  EngineKind get kind => EngineKind.gemini;
  @override
  Future<String> complete({required String system, required String user, required int maxTokens}) {
    if (!user.contains('Translate only this line')) return Future.error(LLMError.refused);
    asked.add(user);
    return (next = Completer()).future;
  }

  void answer(String t) {
    next.complete(jsonEncode({'lines': [{'i': 1, 't': t}]}));
  }

  void fail(LLMError e) {
    next.completeError(e);
  }
}

// written here, for the test
const _lines = ['I said I was fine last night', 'My pillow is mascara', 'So do not ask me how I slept'];
const _ko = ['어젯밤엔 괜찮다고 했지', '내 베개는 마스카라야', '그러니 잘 잤냐고 묻지 마'];
const _shots = String.fromEnvironment('SHOTS');

Future<(AppModel, _Engine, String)> _model() async {
  SharedPreferences.setMockInitialValues({});
  final snap = CollectionSnapshot();
  final song = Song(title: 'Fine', artist: 'Team 9', duration: 52, lyricsType: LyricsType.plain, sourceProvider: 'test', status: SongStatus.done, addedAt: DateTime(2026));
  snap.addSong(song, LRCParser.parse(_lines.join('\n')));
  for (final (i, t) in _ko.indexed) {
    snap.commit(Translated(i, t, reading: '소리 $i'), songID: song.id, target: 'ko', engineID: 'old');
  }
  snap.cacheExplanation(ExplanationRecord(
      songID: song.id, index: 1, targetLanguage: 'ko', engineID: 'old', promptVersion: Prompts.explanationVersion,
      explanation: Explanation(
          expressions: const [],
          hidden: const HiddenMeaning(kind: HiddenKind.context, quote: 'My pillow is mascara', text: '밤새 울어서 번진 화장이 베개에 묻었다는 뜻이에요.'))));
  final engine = _Engine();
  final model = AppModel.test(collection: snap, settings: AppSettings()..hasOnboarded = true, prefs: await SharedPreferences.getInstance(), baseDir: Directory.systemTemp.createTempSync())
    ..engineForTest = engine;
  return (model, engine, song.id);
}

void main() {
  test('asks for the one line with the song around it, and keeps the rest of the song as it is', () async {
    final (model, engine, id) = await _model();
    String? now([int i = 1]) => model.collection.translationText(id, i, 'ko');
    model.quizChecks.carry(id, const QuizCheck({'x|y'}), model.collection.linesFor(id), model.translationsFor(id), 'ko');

    var done = model.retranslateLine(id, 1);
    expect(model.isRetranslatingLine(id, 1), isTrue);
    await model.retranslateLine(id, 1); // pressed twice: asked once
    expect(engine.asked, hasLength(1));
    expect(engine.asked.first, allOf(contains('> My pillow is mascara'), contains('${_lines[0]} = ${_ko[0]}'), contains('- ${_ko[1]}'), contains('Fine — Team 9')));
    engine.answer('베개가 온통 마스카라 자국이야');
    expect(await done, isTrue);
    expect([now(0), now(), now(2)], [_ko[0], '베개가 온통 마스카라 자국이야', _ko[2]]);
    expect(model.collection.readingText(id, 1, 'ko'), '소리 1');
    expect(model.songCheck(id)?.wrong, {'x|y'}, reason: 'the song is not asked about again');

    // the second time it knows both
    done = model.retranslateLine(id, 1);
    expect(engine.asked.last, allOf(contains('- ${_ko[1]}'), contains('- 베개가 온통 마스카라 자국이야')));
    engine.answer('베개가 온통 마스카라 자국이야');
    expect(await done, isFalse, reason: 'the same again');

    // no answer: what there was stays
    done = model.retranslateLine(id, 1);
    engine.fail(LLMError.network);
    await expectLater(done, throwsA(isA<LLMError>()));
    expect(now(), '베개가 온통 마스카라 자국이야');
    expect(model.isRetranslatingLine(id, 1), isFalse);

    // an answer without the line is asked for once more
    done = model.retranslateLine(id, 1);
    engine.next.complete('{"lines":[]}');
    await pumpEventQueue();
    engine.answer('베개에 마스카라가 묻었어');
    expect(await done, isTrue);
    model.undoLine(id, 1);

    model.writeLine(id, 1, '  울다 잠들었어 ');
    expect(now(), '울다 잠들었어');
    expect(model.translationsFor(id)[1], '울다 잠들었어');
    final kept = CollectionSnapshot.fromJson(model.collection.toJson(DateCodec.local), DateCodec.local);
    expect(kept.translationText(id, 1, 'ko'), '울다 잠들었어');
    // the whole song again leaves the reader's own line
    model.undoLine(id, 1);
    expect(now(), '베개가 온통 마스카라 자국이야');
    model.undoLine(id, 1);
    expect(now(), _ko[1]);
    expect(model.canUndoLine(id, 1), isFalse);
    // a word the same as the line's own is shown when the reader wrote it
    model.writeLine(id, 1, _lines[1]);
    expect(now(), _lines[1]);
  });

  testWidgets('the icons, the wait, back, and writing it oneself', (tester) async {
    final (model, engine, id) = (await tester.runAsync(_model))!;
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    if (_shots.isNotEmpty) {
      AppTheme.fontFamilyOverride = 'SUIT';
      addTearDown(() => AppTheme.fontFamilyOverride = null);
      await tester.runAsync(() async {
        final suit = FontLoader('SUIT');
        for (final f in Directory('assets/fonts').listSync().whereType<File>().where((f) => f.path.contains('SUIT'))) {
          suit.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
        }
        await suit.load();
        await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(File('/home/user/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').readAsBytesSync())))).load();
      });
    }
    Future<void> shot(String name) async {
      if (_shots.isEmpty) return;
      final ro = tester.firstRenderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
      await tester.runAsync(() async {
        final i = await ro.toImage(pixelRatio: 2);
        File('$_shots/$name.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync((await i.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }

    await tester.pumpWidget(RepaintBoundary(
      key: const ValueKey('shot'),
      child: AppScope(
        model: model,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: model.theme.material,
          home: Builder(builder: (c) => Scaffold(body: TextButton(onPressed: () => showLineDetail(c, songID: id, index: 1, canReplay: true), child: const Text('open')))),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await settle();
    final again = find.byTooltip('이 줄 다시 번역'), back = find.byTooltip('되돌리기'), write = find.byTooltip('번역 직접 수정'), flag = find.byTooltip('번역 신고');
    expect([again, write, flag].every((f) => f.evaluate().length == 1), isTrue);
    expect(back, findsNothing);
    await shot('1');

    await tester.tap(again);
    await settle();
    expect(find.text('번역하는 중'), findsOneWidget);
    expect(again, findsNothing);
    await shot('2');
    engine.answer('베개가 온통 마스카라 자국이야');
    await settle();
    expect(find.text('베개가 온통 마스카라 자국이야'), findsOneWidget);
    expect([back, again, write, flag].every((f) => f.evaluate().length == 1), isTrue);
    expect(tester.getCenter(back).dx < tester.getCenter(again).dx, isTrue);
    await shot('3');

    await tester.tap(again);
    await settle();
    engine.fail(LLMError.network);
    await settle();
    expect(find.text('인터넷에 연결되어 있지 않아요.'), findsOneWidget);
    await tester.tap(back);
    await settle();
    expect(find.text(_ko[1]), findsOneWidget);
    expect(find.text('인터넷에 연결되어 있지 않아요.'), findsNothing);
    expect(back, findsNothing);

    await tester.tap(write);
    tester.view.viewInsets = const FakeViewPadding(bottom: 336 * 3);
    await settle();
    final keyboard = 844.0 - 336;
    expect(tester.getBottomLeft(find.text('저장')).dy, lessThan(keyboard), reason: 'above the keyboard');
    await tester.enterText(find.byType(TextField), '베개에 마스카라가 다 번졌어');
    await settle();
    await shot('4');
    await tester.tap(find.text('취소'));
    await settle();
    expect(find.text(_ko[1]), findsOneWidget);
    await tester.tap(write);
    await settle();
    await tester.enterText(find.byType(TextField), '');
    await settle();
    await tester.tap(find.text('저장'));
    await settle();
    expect(find.byType(TextField), findsOneWidget, reason: 'nothing to keep');
    await tester.enterText(find.byType(TextField), '베개에 마스카라가 다 번졌어');
    await settle();
    await tester.tap(find.text('저장'));
    tester.view.viewInsets = FakeViewPadding.zero;
    await settle();
    expect(find.text('베개에 마스카라가 다 번졌어'), findsOneWidget);
    expect(model.collection.translationText(id, 1, 'ko'), '베개에 마스카라가 다 번졌어');
    expect(back, findsOneWidget);
    expect(flag, findsNothing, reason: "the reader's own is no AI translation to report");
    await shot('5');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
