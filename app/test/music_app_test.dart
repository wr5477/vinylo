import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/app/platform_services.dart';
import 'package:lyrics_translator/core/audio_match.dart';
import 'package:lyrics_translator/core/catalog_match.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/lyrics.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/playback.dart';
import 'package:lyrics_translator/core/romanize.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Any music app, followed through Android's media sessions; the platform channels are simulated.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const methods = MethodChannel('vinylo/media_session');
  const events = EventChannel('vinylo/media_session/state');

  late AppModel model;
  late Song song;
  late List<MethodCall> calls;
  late StreamController<Object?> sessions;

  Map<String, Object?> report({String title = 'Morning', bool playing = true, int positionMs = 10000, int ageMs = 0, bool canSeek = true}) => {
        'package': 'com.google.android.apps.youtube.music',
        'app': 'YouTube Music',
        'title': title,
        'artist': 'Team',
        'durationMs': 120000,
        'positionMs': positionMs,
        'ageMs': ageMs,
        'speed': playing ? 1.0 : 0.0,
        'playing': playing,
        'canSeek': canSeek,
        'canSkip': true,
        'hasArt': false,
      };

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

  setUp(() async {
    MusicApp.debugSupported = true;
    calls = [];
    sessions = StreamController<Object?>.broadcast();
    messenger.setMockMethodCallHandler(methods, (call) async {
      calls.add(call);
      return switch (call.method) { 'hasAccess' => true, _ => null };
    });
    messenger.setMockStreamHandler(events, MockStreamHandler.inline(onListen: (_, sink) => sessions.stream.listen(sink.success)));
    song = Song(id: 'song-a', title: 'Morning', artist: 'Team', duration: 120, lyricsType: LyricsType.synced, sourceProvider: 'manual', status: SongStatus.done);
    SharedPreferences.setMockInitialValues({});
    final snap = CollectionSnapshot();
    snap.addSong(song, LRCParser.parse('[00:05.00]Morning light\n[00:10.00]Falls on the window\n[00:15.00]We walk along'));
    // No Spotify: the user never logged in.
    model = AppModel.test(collection: snap, settings: AppSettings()..hasOnboarded = true, prefs: await SharedPreferences.getInstance(), baseDir: Directory.systemTemp.createTempSync());
  });

  tearDown(() {
    sessions.close();
    messenger.setMockMethodCallHandler(methods, null);
    messenger.setMockStreamHandler(events, null);
    MusicApp.debugSupported = null;
  });

  test('a song playing in another app links to its lyrics, measured from when the app reported', () async {
    expect(await model.attachMusicApp(), isTrue);
    sessions.add(report(positionMs: 10000, ageMs: 2000));
    await settle();
    expect(model.activeSourceID, SourceID.musicApp);
    expect(model.nowPlaying?.appName, 'YouTube Music');
    expect(model.nowPlayingSong?.id, song.id);
    expect(model.positionOf(song), closeTo(12, 0.3)); // reported 2 s ago at 10 s
    sessions.add({'none': true});
    await settle();
    expect(model.nowPlaying, isNull);
  });

  test('without Spotify, play asks the music app to find the song, then seeks once it plays', () async {
    await model.playSong(song, at: 30);
    final search = calls.where((c) => c.method == 'playFromSearch').single;
    expect(search.arguments['query'], 'Team Morning');
    expect(model.isPlayingSong(song), isTrue); // the screens switch at once
    sessions.add(report(positionMs: 0));
    await settle();
    expect(calls.where((c) => c.method == 'seek').single.arguments, {'positionMs': 30000});
    // The music app's album art becomes the cover of a song that has none.
    expect(calls.any((c) => c.method == 'artwork'), isTrue);
  });

  group('iOS picks the Apple Music catalog song (#86, #105)', () {
    late List<Object?> catalog;
    setUp(() {
      MusicApp.debugPicksCatalogSong = true;
      messenger.setMockMethodCallHandler(methods, (call) async {
        calls.add(call);
        return switch (call.method) { 'hasAccess' => true, 'catalogSearch' => catalog, _ => null };
      });
    });
    tearDown(() => MusicApp.debugPicksCatalogSong = null);

    test('the studio recording plays, not the live one the search lists first', () async {
      catalog = [
        {'id': 'live', 'title': 'Morning (Live)', 'artist': 'Team', 'album': 'Live at Home', 'durationMs': 121000},
        {'id': 'studio', 'title': 'Morning', 'artist': 'Team', 'album': 'Days', 'durationMs': 125000},
      ];
      await model.playSong(song);
      expect(calls.where((c) => c.method == 'playFromSearch'), isEmpty);
      // The title alone first (docs/audio_matching.md §2).
      expect(calls.where((c) => c.method == 'catalogSearch').first.arguments['query'], 'Morning');
      expect(calls.where((c) => c.method == 'playCatalogSong').single.arguments, {'id': 'studio'});
      expect(model.banner, isNull);
    });

    test('no catalog song is this one: nothing plays and the user is told', () async {
      catalog = [
        {'id': 'x', 'title': 'Angel Pt. 1', 'artist': 'Kodak Black', 'durationMs': 120000},
      ];
      await model.playSong(song);
      expect(calls.where((c) => c.method == 'playCatalogSong'), isEmpty);
      expect(model.banner?.message, 'Apple Music에서 이 곡을 찾지 못했어요. 한 번만 직접 틀어 주시면 다음부터는 바로 재생해 드릴게요.');
      expect(model.banner?.actionTitle, '직접 찾기');
      expect(model.isPlayingSong(song), isFalse);
    });
  });

  test('a live song picks the live recording; another script is the same song by its length', () {
    const live = CatalogSong(id: 'l', title: 'Someone Like You (Live)', artist: 'Adele', album: 'Live at the Royal Albert Hall', duration: 290);
    const studio = CatalogSong(id: 's', title: 'Someone Like You', artist: 'Adele', album: '21', duration: 285);
    expect(CatalogMatch.pick(const TrackKey(title: 'Someone Like You', artist: 'Adele', duration: 290), [live, studio])?.id, 's');
    expect(CatalogMatch.pick(const TrackKey(title: 'Someone Like You (Live)', artist: 'Adele'), [studio, live])?.id, 'l');
    const iu = CatalogSong(id: 'iu', title: '밤편지', artist: 'IU', duration: 253);
    expect(CatalogMatch.pick(const TrackKey(title: '밤편지', artist: '아이유', duration: 254), [iu])?.id, 'iu');
    expect(CatalogMatch.pick(const TrackKey(title: '밤편지', artist: '아이유', duration: 200), [iu]), isNull);
    // The title in another language, the same artist and length (#105).
    expect(CatalogMatch.pick(const TrackKey(title: 'Through the Night', artist: 'IU', duration: 255), [iu])?.id, 'iu');
    expect(CatalogMatch.pick(const TrackKey(title: 'Through the Night', artist: 'IU', duration: 240), [iu]), isNull);
    expect(CatalogMatch.pick(const TrackKey(title: 'Through the Night', artist: 'Adele', duration: 253), [iu]), isNull);
  });

  test("the artist's other song closer in length does not beat the song with the title", () {
    // Both by CORTIS; GO! only matches by artist and length, JoyRide by its title.
    const go = CatalogSong(id: 'go', title: 'GO!', artist: 'CORTIS', duration: 170);
    const joyride = CatalogSong(id: 'jr', title: 'JoyRide', artist: 'CORTIS', duration: 174);
    const want = TrackKey(title: 'JOYRIDE', artist: 'CORTIS', duration: 171);
    expect(CatalogMatch.pick(want, [go, joyride])?.id, 'jr');
    expect(CatalogMatch.pick(want, [joyride, go])?.id, 'jr');
  });

  test('seeking is refused politely when the music app cannot seek', () async {
    await model.attachMusicApp();
    sessions.add(report(canSeek: false));
    await settle();
    model.seekSong(song, 40);
    expect(calls.where((c) => c.method == 'seek'), isEmpty);
    expect(model.banner?.message, isNotNull);
  });

  test('without notification access, play offers to connect instead of faking playback', () async {
    messenger.setMockMethodCallHandler(methods, (call) async => call.method == 'hasAccess' ? false : null);
    await model.playSong(song);
    expect(model.isPlayingSong(song), isFalse);
    expect(model.banner?.actionTitle, isNotNull);
  });

  group('which recording is the song (docs/audio_matching.md §1)', () {
    const haru = TrackKey(title: 'Haru Haru', artist: 'BIGBANG');
    TrackKey apple(String title, String artist, double seconds, {String? album}) => TrackKey(title: title, artist: artist, album: album, duration: seconds);

    test('lengths: 3 s is the same, 10 s similar, more is far, shorter or longer alike', () {
      expect(AudioMatch.length(256, 258), LengthFit.same);
      expect(AudioMatch.length(266, 256), LengthFit.near);
      expect(AudioMatch.length(250, 150), LengthFit.far);
      expect(AudioMatch.length(150, 250), LengthFit.far);
      expect(AudioMatch.length(null, 150), LengthFit.unknown);
      // A kept length the lyrics run past (a remix's 2:31 for lyrics to 4:08) is not theirs.
      expect(AudioMatch.lyricsLengthOf(151, 248.8), isNull);
      expect(AudioMatch.lyricsLengthOf(256, 248.8), 256);
    });

    test('Hangul is compared by sound, without AI', () {
      expect(Romanize.hangul('하루하루'), 'haruharu');
      expect(Romanize.sameSound('하루하루', 'Haru Haru'), isTrue);
      expect(Romanize.sameSound('빅뱅', 'BIGBANG'), isTrue);
      expect(Romanize.sameSound('붉은 노을', 'Red Sunset'), isFalse);
      expect(Romanize.soundKey('IU'), '', reason: 'too short to tell');
    });

    test('확실: same artist, title (by sound too), version and length', () {
      expect(AudioMatch.judge(haru, apple('하루하루', 'BIGBANG', 256.4), lyricsLength: 256), AudioVerdict.match);
      expect(AudioMatch.judge(haru, apple('Haru Haru', 'BIGBANG', 255), lyricsLength: 256), AudioVerdict.match);
    });

    test('애매 ①: the title search\'s first, in another language, length not far', () {
      expect(AudioMatch.judge(const TrackKey(title: 'Red Sunset', artist: 'BIGBANG'), apple('붉은 노을', 'BIGBANG', 205), top: true), AudioVerdict.unsure);
      expect(AudioMatch.judge(const TrackKey(title: 'Palette', artist: 'IU'), apple('팔레트', '아이유', 217), top: true), AudioVerdict.unsure);
      expect(AudioMatch.judge(const TrackKey(title: 'Palette', artist: 'IU'), apple('팔레트', '아이유', 217)), AudioVerdict.wrong, reason: 'not the first');
      expect(AudioMatch.judge(const TrackKey(title: 'Palette', artist: 'IU'), apple('팔레트', '아이유', 100), top: true, lyricsLength: 217), AudioVerdict.wrong);
    });

    test('애매 ②: a similar title or artist with a similar length; the length unknown, both', () {
      expect(AudioMatch.judge(haru, apple('하루하루', 'BIGBANG', 256), lyricsLength: 266), AudioVerdict.unsure);
      expect(AudioMatch.judge(haru, apple('하루하루', 'BIGBANG', 256)), AudioVerdict.unsure);
      expect(AudioMatch.judge(const TrackKey(title: 'Red Sunset', artist: 'BIGBANG'), apple('Monster', 'BIGBANG', 247), lyricsLength: 249), AudioVerdict.unsure);
      expect(AudioMatch.judge(const TrackKey(title: 'Red Sunset', artist: 'BIGBANG'), apple('Monster', 'BIGBANG', 247)), AudioVerdict.wrong);
      expect(AudioMatch.judge(haru, apple('Haru Haru', 'Vandebo & Anir', 235)), AudioVerdict.wrong);
    });

    test('애매 ③: the title search\'s first with the very same title, even when LRCLIB\'s length is far (QA #143)', () {
      // CORTIS "JoyRide": 157.7 s on Apple Music, 172 s kept on LRCLIB for the same lyrics.
      expect(AudioMatch.judge(const TrackKey(title: 'JOYRIDE', artist: 'CORTIS'), apple('JoyRide', '코르티스', 157.7), top: true, lyricsLength: 172), AudioVerdict.unsure);
      // Not the first, or another version: still out.
      expect(AudioMatch.judge(const TrackKey(title: 'JOYRIDE', artist: 'CORTIS'), apple('JoyRide', '코르티스', 157.7), lyricsLength: 172), AudioVerdict.wrong);
      expect(AudioMatch.judge(const TrackKey(title: 'JOYRIDE', artist: 'CORTIS'), apple('JoyRide (Remix)', '코르티스', 140), top: true, lyricsLength: 172), AudioVerdict.wrong);
    });

    test('제외: far lengths, another song\'s live version; the song\'s own acoustic one is asked about', () {
      expect(AudioMatch.judge(haru, apple('Haru Haru (Trance Remix) [Mixed]', 'BIGBANG', 152), lyricsLength: 256), AudioVerdict.wrong);
      expect(AudioMatch.judge(const TrackKey(title: 'Red Sunset', artist: 'BIGBANG'), apple('붉은 노을 (Live)', '엠씨 더 맥스', 336), top: true), AudioVerdict.wrong);
      expect(AudioMatch.judge(haru, apple('하루하루 (Acoustic Version)', 'BIGBANG', 264.6), lyricsLength: 266), AudioVerdict.unsure);
    });

    test('what plays is the song asked for by artist, album and length, whatever name the app shows', () {
      final asked = apple('하루하루', 'BIGBANG', 256.36, album: 'Stand Up - EP');
      expect(AudioMatch.sameRecording(asked, apple('Haru Haru', 'BIGBANG', 256, album: 'Stand Up - EP')), isTrue);
      expect(AudioMatch.sameRecording(asked, apple('하루하루 (Acoustic Version)', 'BIGBANG', 264.6, album: 'Remember')), isFalse);
    });

    test('Haru Haru on Apple Music: the original is picked from the title search, the acoustic one not', () {
      final found = [
        CatalogSong(id: 'o', title: '하루하루', artist: 'BIGBANG', album: 'Stand Up - EP', duration: 256.36),
        CatalogSong(id: 'a', title: '하루하루 (Acoustic Version)', artist: 'BIGBANG', album: 'Remember', duration: 264.64),
        CatalogSong(id: 'v', title: 'Haru Haru', artist: 'Vandebo & Anir', album: 'Haru Haru - Single', duration: 235),
        CatalogSong(id: 't', title: 'Haru Haru (Trance Remix) [Mixed]', artist: 'BIGBANG', album: 'Cakeshop', duration: 152),
      ];
      // Lyrics length unknown (pasted lyrics): asked about.
      final unknown = CatalogMatch.rank(haru, found, topId: 'o');
      expect((unknown.first.$1.id, unknown.first.$2), ('o', AudioVerdict.unsure));
      expect(unknown.map((r) => r.$1.id), isNot(contains('v')));
      // LRCLIB's 4:16: the original is certain, the remix far.
      expect(CatalogMatch.rank(haru, found, topId: 'o', lyricsLength: 256).map((r) => (r.$1.id, r.$2)), [('o', AudioVerdict.match), ('a', AudioVerdict.unsure)]);
    });
  });

  group('what plays is checked (docs/audio_matching.md §2-3)', () {
    Map<String, Object?> track(String title, int seconds, {bool playing = true}) =>
        {...report(title: title, playing: playing), 'durationMs': seconds * 1000, 'mediaId': title};

    String question(String track, String length) => '이 음원이 가사와 같은 곡인가요? ($track · Team · 음원 $length / 가사 2:00)';

    /// Something else plays first, so the song is asked for (not resumed).
    Future<void> start() async {
      expect(await model.attachMusicApp(), isTrue);
      sessions.add(track('Evening', 200));
      await settle();
      calls.clear();
      await model.playSong(song);
    }

    test('the same recording plays on without a question and is kept', () async {
      await start();
      sessions.add(track('Morning', 121));
      await settle();
      expect(model.banner, isNull);
      expect(model.nowPlayingSong?.id, song.id);
      expect(model.audioLink(song.id, 'youtube_music')?.title, 'Morning');
    });

    test('an acoustic version plays and is asked about; "네, 맞아요" keeps it for next time', () async {
      await start();
      sessions.add(track('Morning (Acoustic Version)', 122));
      await settle();
      expect(model.banner?.message, question('Morning (Acoustic Version)', '2:02'));
      expect((model.banner?.actionTitle, model.banner?.secondTitle), ('네, 맞아요', '아니요'));
      expect(model.nowPlayingSong?.id, song.id, reason: 'the lyrics follow it meanwhile');
      model.banner!.onAction!();
      expect(model.audioLink(song.id, 'youtube_music')?.title, 'Morning (Acoustic Version)');
      sessions.add(track('Evening', 200));
      await settle();
      calls.clear();
      await model.playSong(song);
      expect(calls.where((c) => c.method == 'playFromSearch').single.arguments['title'], 'Morning (Acoustic Version)');
      sessions.add(track('Morning (Acoustic Version)', 122));
      await settle();
      expect(model.banner, isNull);
    });

    test('another song is not called wrong: it is asked about; "아니요" leads to 직접 찾기, asked on the song\'s page', () async {
      await start();
      sessions.add(track('Monster', 150));
      await settle();
      expect(model.banner?.message, question('Monster', '2:30'));
      expect(calls.any((c) => c.method == 'pause'), isFalse);
      model.banner!.onSecond!();
      await settle();
      expect(calls.any((c) => c.method == 'pause'), isTrue);
      expect((model.banner?.message, model.banner?.actionTitle), ('한 번만 직접 골라 주시면 다음부터는 이 음원으로 바로 재생해 드릴게요.', '직접 찾기'));
      expect(model.nowPlayingSong?.id, isNot(song.id));
      messenger.setMockMethodCallHandler(SystemChannels.platform, (_) async => null);
      model.banner!.onAction!();
      await settle();
      // The app's search, else the app.
      expect(calls.where((c) => c.method == 'openSearch').single.arguments,
          {'package': 'com.google.android.apps.youtube.music', 'url': 'https://music.youtube.com/search?q=Morning'});
      expect(model.banner?.message, '곡 이름을 복사해 두었어요. 음악 앱을 열어 틀고 이 화면으로 돌아와 주세요.');
      // Away from the song's lyrics nothing is asked…
      sessions.add(track('Monster', 150, playing: false));
      sessions.add(track('Morning (Live)', 125));
      await settle();
      expect(model.banner?.message, isNot(startsWith('이 음원이')));
      // …on its page it is, the same question, and the track follows the lyrics meanwhile.
      model.libraryPath = [PlayerRoute(song.id)];
      model.notifyListeners();
      expect(model.banner?.message, question('Morning (Live)', '2:05'));
      expect(model.nowPlayingSong?.id, song.id);
      // "아니요" again: 직접 찾기 again, and that track is not asked about again.
      model.banner!.onSecond!();
      expect(model.banner?.actionTitle, '직접 찾기');
      expect(model.nowPlayingSong?.id, isNot(song.id));
      sessions.add(track('Morning', 120));
      await settle();
      // Plainly the song: kept without a question (QA 12/29).
      expect(model.banner?.message, isNot(startsWith('이 음원이')));
      expect(model.audioLink(song.id, 'youtube_music')?.title, 'Morning');
      expect(model.nowPlayingSong?.id, song.id);
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
  });
}
