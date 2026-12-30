import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/app/platform_services.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/lyrics.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/music_service.dart';
import 'package:lyrics_translator/main.dart';
import 'package:lyrics_translator/ui/line_detail.dart';
import 'package:lyrics_translator/ui/player_controls.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// QA #104: on iOS with another music app chosen, Vinylo never starts Apple Music; the user plays
/// the song in their app and the lyrics run on the phone's clock from 0 s.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const methods = MethodChannel('vinylo/media_session');

  late AppModel model;
  late Song song;
  late List<MethodCall> calls;

  Future<AppModel> make(MusicService? chosen) async {
    SharedPreferences.setMockInitialValues({});
    final snap = CollectionSnapshot();
    snap.addSong(song, LRCParser.parse('[00:05.00]Morning light\n[00:10.00]Falls on the window\n[00:15.00]We walk along'));
    return AppModel.test(
      collection: snap,
      settings: AppSettings()
        ..hasOnboarded = true
        ..musicService = chosen?.id,
      prefs: await SharedPreferences.getInstance(),
      baseDir: Directory.systemTemp.createTempSync(),
    );
  }

  setUp(() async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    MusicApp.debugSupported = true;
    OtherAudio.debugSupported = false;
    calls = [];
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call);
      return switch (call.method) { 'hasAccess' => true, _ => null };
    });
    song = Song(id: 'song-a', title: 'Morning', artist: 'Team', duration: 120, lyricsType: LyricsType.synced, sourceProvider: 'manual', status: SongStatus.done);
    model = await make(MusicService.spotify);
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(methods, null);
    MusicApp.debugSupported = null;
    OtherAudio.debugSupported = null;
    debugDefaultTargetPlatformOverride = null;
  });

  test('play asks for the dialog and never searches in Apple Music', () async {
    expect(model.playsElsewhere, isTrue);
    expect(model.togglePlaySong(song), isTrue);
    expect(model.seekSong(song, 30), isTrue);
    await model.playSong(song);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(calls.where((c) => c.method == 'playFromSearch'), isEmpty);
    expect(model.isPlayingSong(song), isFalse);
  });

  test('back from the music app, the lyrics run from 1 s, playing', () {
    model.startOnReturn(song);
    model.handleLifecycle(AppLifecycleState.resumed);
    expect(model.tapSynced(song), isTrue);
    expect(model.isPlayingSong(song), isTrue);
    expect(model.positionOf(song), closeTo(AppModel.returnStart, 0.3));
  });

  test('"이미 듣고 있어요" starts the lyrics from 0 s at once', () {
    model.startElsewhere(song);
    expect(model.isPlayingSong(song), isTrue);
    expect(model.positionOf(song), closeTo(0, 0.3));
  });

  test('seeking on the clock moves only the lyrics and says once per song screen that the app is not moved', () {
    model.songScreenOpened();
    model.startElsewhere(song);
    expect(model.seekSong(song, 30), isFalse);
    expect(model.positionOf(song), closeTo(30, 0.5));
    final first = model.banner;
    expect(first, isNotNull);
    expect(first!.message, 'Vinylo에서는 Apple Music 외의 앱은 재생과 멈춤만 지원하고 있어요. 더 많은 기능을 꼭 지원할 수 있도록 준비할게요.');
    model.showBanner(null); // the note was closed
    model.seekSong(song, 40);
    expect(model.banner, isNull);
    // Opening the song screen again: the note shows once more.
    model.songScreenOpened();
    model.seekSong(song, 50);
    expect(model.banner, isNotNull);
  });

  test('−0.5 s / +0.5 s move the clock only, keep it paused or playing, and never go below 0', () {
    model.nudgeSync(song, 0.5); // nothing runs yet
    expect(model.positionOf(song), isNull);
    model.startElsewhere(song, at: 1);
    model.nudgeSync(song, 0.5);
    expect(model.positionOf(song), closeTo(1.5, 0.2));
    expect(model.isPlayingSong(song), isTrue);
    model.togglePlaySong(song);
    model.nudgeSync(song, -0.5);
    expect(model.positionOf(song), closeTo(1, 0.2));
    expect(model.isPlayingSong(song), isFalse);
    model.nudgeSync(song, -5);
    expect(model.positionOf(song), 0);
    expect(model.collection.song(song.id)!.offset, 0, reason: 'the lyrics keep their own times');
  });

  test('a paused song stays paused when the lyrics are moved', () {
    model.startElsewhere(song);
    model.togglePlaySong(song);
    model.seekSong(song, 30);
    expect(model.isPlayingSong(song), isFalse);
    expect(model.positionOf(song), 30);
    model.syncElsewhere(song, 10);
    expect(model.isPlayingSong(song), isFalse);
    expect(model.positionOf(song), 10);
  });

  test('pausing waits for the music app to fall silent, as long as that app takes', () async {
    const other = MethodChannel('vinylo/other_audio');
    OtherAudio.debugSupported = true;
    final silent = Completer<void>();
    messenger.setMockMethodCallHandler(other, (call) async {
      if (call.method == 'pauseOthers') await silent.future;
      return call.method == 'isOtherAudioPlaying' ? true : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(other, null));
    model.startElsewhere(song, at: 10);
    model.togglePlaySong(song);
    expect(model.isPlayingSong(song), isFalse, reason: 'the button changes at once');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    silent.complete();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final stopped = model.positionOf(song)!;
    expect(stopped, inInclusiveRange(10.28, 10.6));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(model.positionOf(song), stopped);
  });

  test('▶ that has to be pressed in the music app: the lyrics wait and go on 0.5 s later', () async {
    const other = MethodChannel('vinylo/other_audio');
    OtherAudio.debugSupported = true;
    var sounds = false;
    messenger.setMockMethodCallHandler(other, (call) async => call.method == 'isOtherAudioPlaying' ? sounds : null);
    addTearDown(() => messenger.setMockMethodCallHandler(other, null));
    model.startElsewhere(song, at: 10);
    model.togglePlaySong(song);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final paused = model.positionOf(song)!;
    model.togglePlaySong(song); // the signal does nothing
    await Future<void>.delayed(const Duration(milliseconds: 2200));
    expect(model.isPlayingSong(song), isFalse);
    expect(model.positionOf(song), closeTo(paused, 0.01));
    model.handleLifecycle(AppLifecycleState.resumed); // back without playing it
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(model.isPlayingSong(song), isFalse);
    sounds = true;
    model.handleLifecycle(AppLifecycleState.resumed);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(model.isPlayingSong(song), isTrue);
    expect(model.positionOf(song), closeTo(paused + AppModel.resumeReturn, 0.3));
  });

  group('song screen', () {
    Future<void> open(WidgetTester tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(LyricsTranslatorApp(model: model));
      model.push(PlayerRoute(song.id));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
      debugDefaultTargetPlatformOverride = null;
    }

    Future<void> tapBar(WidgetTester tester, double seconds) async {
      final bar = tester.getRect(find.descendant(of: find.byType(PlaybackControls), matching: find.byType(LayoutBuilder)).first);
      await tester.tapAt(Offset(bar.left + bar.width * seconds / 120, bar.center.dy));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    testWidgets('paused, the bar only looks around; the sync is kept until the user moves it', (tester) async {
      model.startElsewhere(song, at: 5.5);
      model.togglePlaySong(song);
      final kept = model.positionOf(song)!;
      await open(tester);
      expect(find.text('현재 줄로 이동'), findsNothing);
      await tapBar(tester, 15);
      expect(model.isPlayingSong(song), isFalse);
      expect(model.positionOf(song), kept);
      await tester.pump(const Duration(seconds: 5)); // it stays there
      expect(find.text('현재 줄로 이동'), findsOneWidget);
      await tester.tap(find.text('현재 줄로 이동'));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('현재 줄로 이동'), findsNothing);
      expect(model.positionOf(song), kept);

      await tapBar(tester, 15);
      await tester.tap(find.text('싱크 맞추기 · 0:15'));
      await tester.pump(const Duration(milliseconds: 600));
      expect(model.positionOf(song), 15);
      expect(model.isPlayingSong(song), isFalse);
      expect(find.text('현재 줄로 이동'), findsNothing);
      await tester.tap(find.byTooltip('싱크 0.5초 앞으로'));
      await tester.pump();
      expect(model.positionOf(song), 15.5);
      // The tap shows: how far the sync moved, then the word again.
      expect(find.text('+0.5초'), findsOneWidget);
      await tester.tap(find.byTooltip('싱크 0.5초 앞으로'));
      await tester.pump();
      expect(find.text('+1.0초'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1300));
      expect(find.text('+1.0초'), findsNothing);
      expect(find.text('싱크'), findsNWidgets(2));
      await close(tester);
    });

    testWidgets('playing, the music keeps its place while the bar looks around', (tester) async {
      model.startElsewhere(song, at: 5.5);
      await open(tester);
      await tapBar(tester, 100);
      expect(model.isPlayingSong(song), isTrue);
      expect(model.positionOf(song), lessThan(10));
      expect(find.text('현재 줄로 이동'), findsOneWidget);
      await close(tester);
    });

    testWidgets('a tap on another line opens its explanation and keeps the sync', (tester) async {
      model.startElsewhere(song, at: 5.5);
      model.togglePlaySong(song);
      final kept = model.positionOf(song)!;
      await open(tester);
      await tester.tap(find.text('We walk along'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.byType(LineDetailView), findsOneWidget);
      expect(model.positionOf(song), kept);
      expect(find.text('이 줄 다시 듣기'), findsNothing, reason: 'the music app can\'t be moved to the line');
      await close(tester);
    });

    testWidgets('next song opens its lyrics and asks for it in the music app, on a small phone too', (tester) async {
      final next = Song(id: 'song-b', title: 'Evening', artist: 'Team', duration: 90, lyricsType: LyricsType.synced, sourceProvider: 'manual', status: SongStatus.done);
      model.collection.addSong(next, LRCParser.parse('[00:05.00]Night falls'));
      model.startElsewhere(song, at: 5.5);
      await open(tester);
      tester.view.physicalSize = const Size(640, 1136);
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
      expect(find.byTooltip('이전 곡'), findsOneWidget);
      await tester.tap(find.byTooltip('다음 곡'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect((model.libraryPath.last as PlayerRoute).songID, next.id);
      expect(find.text('이미 듣고 있어요'), findsOneWidget);
      await tester.tap(find.text('이미 듣고 있어요'));
      await tester.pump(const Duration(milliseconds: 600));
      expect(model.isPlayingSong(next), isTrue);
      expect(model.positionOf(song), isNull);
      await close(tester);
    });

    testWidgets('before the music is started, the bar looks around without asking for the app', (tester) async {
      await open(tester);
      await tapBar(tester, 15);
      expect(find.text('이미 듣고 있어요'), findsNothing);
      expect(model.positionOf(song), isNull);
      await close(tester);
    });
  });

  test('with Apple Music chosen, play still starts it in Vinylo', () async {
    model = await make(MusicService.appleMusic);
    expect(model.playsElsewhere, isFalse);
    expect(model.togglePlaySong(song), isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(calls.where((c) => c.method == 'playFromSearch'), hasLength(1));
  });
}
