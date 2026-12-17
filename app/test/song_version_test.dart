import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lyrics_translator/app/platform_services.dart';
import 'package:lyrics_translator/core/catalog_match.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/song_search.dart';
import 'package:lyrics_translator/core/versions.dart';

/// The recording the user added plays, not an acoustic, live, remix or inst. version of the same
/// name (하루하루 played the acoustic version on Apple Music).
void main() {
  group('VersionTags', () {
    test('reads the tags in brackets and after " - "', () {
      expect(VersionTags.ofTitle('하루하루 (Acoustic Ver.)'), {'acoustic', 'version'});
      expect(VersionTags.ofTitle('Haru Haru - Live'), {'live'});
      expect(VersionTags.ofTitle('Dynamite (Instrumental)'), {'inst'});
      expect(VersionTags.ofTitle('Next Level (Inst.)'), {'inst'});
      expect(VersionTags.ofTitle('Hype Boy (Sped Up)'), {'speed'});
      expect(VersionTags.ofTitle('Ditto (Remix)'), {'remix'});
      expect(VersionTags.ofTitle('Yesterday (Remastered 2009)'), {'remaster'});
      expect(VersionTags.ofTitle('Love Story (Taylor’s Version)'), {'version'});
      expect(VersionTags.ofTitle('Butter (Karaoke Version)'), {'karaoke', 'version'});
      expect(VersionTags.ofTitle('봄날 (라이브)'), {'live'});
    });

    test("the title's own words are not tags", () {
      expect(VersionTags.ofTitle("Live While We're Young"), isEmpty);
      expect(VersionTags.ofTitle('Mr. Simple'), isEmpty);
      expect(VersionTags.ofTitle('하루하루'), isEmpty);
      expect(VersionTags.ofTitle('Haru Haru (feat. X)'), isEmpty);
      expect(VersionTags.ofTitle('Through the Night (밤편지)'), isEmpty);
    });

    test('a best-of album is a compilation', () {
      expect(VersionTags.ofAlbum('BIGBANG BEST COLLECTION'), {'compilation'});
      expect(VersionTags.ofAlbum('Stand Up - EP'), isEmpty);
      expect(VersionTags.ofAlbum('Live at the Royal Albert Hall'), {'live'});
    });
  });

  group('CatalogMatch.pick', () {
    const original = CatalogSong(id: 'orig', title: '하루하루', artist: 'BIGBANG', album: 'Stand Up - EP', duration: 255, isrc: 'KRA340800027');
    const acoustic = CatalogSong(id: 'ac', title: '하루하루 (Acoustic Ver.)', artist: 'BIGBANG', album: 'Stand Up - EP', duration: 254, isrc: 'KRA340800099');

    test('하루하루: the original, though the search lists the acoustic version first', () {
      const want = TrackKey(title: '하루하루', artist: 'BIGBANG');
      expect(CatalogMatch.pick(want, [acoustic, original])?.id, 'orig');
      // Even when the acoustic one is nearer in length.
      expect(CatalogMatch.pick(const TrackKey(title: '하루하루', artist: 'BIGBANG', duration: 254), [acoustic, original])?.id, 'orig');
      // And in English.
      expect(CatalogMatch.pick(const TrackKey(title: 'Haru Haru', artist: 'BIGBANG'), [
        const CatalogSong(id: 'ac', title: 'Haru Haru (Acoustic Version)', artist: 'BIGBANG'),
        const CatalogSong(id: 'orig', title: 'Haru Haru', artist: 'BIGBANG'),
      ])?.id, 'orig');
    });

    test('the acoustic version when the song added is the acoustic one', () {
      expect(CatalogMatch.pick(const TrackKey(title: '하루하루 (Acoustic Ver.)', artist: 'BIGBANG'), [original, acoustic])?.id, 'ac');
      expect(CatalogMatch.pick(const TrackKey(title: '하루하루 (Acoustic)', artist: 'BIGBANG'), [original, acoustic])?.id, 'ac');
    });

    test('inst., remix, sped up, karaoke, remaster and "Ver." go behind the original', () {
      const want = TrackKey(title: 'Next Level', artist: 'aespa', duration: 221);
      for (final other in [
        'Next Level (Inst.)',
        'Next Level (Remix)',
        'Next Level (Sped Up)',
        'Next Level (Karaoke Version)',
        'Next Level (Japanese Ver.)',
        'Next Level - Live',
      ]) {
        final found = [CatalogSong(id: 'x', title: other, artist: 'aespa', duration: 221), const CatalogSong(id: 'orig', title: 'Next Level', artist: 'aespa', duration: 230)];
        expect(CatalogMatch.pick(want, found)?.id, 'orig', reason: other);
      }
    });

    test('a remaster is the same recording: it comes after the original only when both fit as well', () {
      const want = TrackKey(title: 'Next Level', artist: 'aespa', duration: 221);
      const remaster = CatalogSong(id: 'rm', title: 'Next Level (Remastered)', artist: 'aespa', duration: 221);
      const orig = CatalogSong(id: 'orig', title: 'Next Level', artist: 'aespa', duration: 221);
      expect(CatalogMatch.pick(want, [remaster, orig])?.id, 'orig');
    });

    test('a version is still played when the catalog has nothing else', () {
      expect(CatalogMatch.pick(const TrackKey(title: '하루하루', artist: 'BIGBANG'), [acoustic])?.id, 'ac');
    });

    test('the ISRC of the recording added comes first', () {
      const want = TrackKey(title: '하루하루', artist: 'BIGBANG');
      expect(CatalogMatch.pick(want, [acoustic, original], isrc: 'kra340800027')?.id, 'orig');
      const remaster = CatalogSong(id: 'rm', title: '하루하루 (Remastered)', artist: 'BIGBANG', isrc: 'KRA341500001');
      expect(CatalogMatch.pick(want, [original, remaster], isrc: 'KRA341500001')?.id, 'rm');
      // An ISRC of another song does not make it this one.
      const other = CatalogSong(id: 'other', title: 'Lies', artist: 'BIGBANG', duration: 100, isrc: 'X');
      expect(CatalogMatch.pick(const TrackKey(title: '하루하루', artist: 'BIGBANG', duration: 255), [other, original], isrc: 'X')?.id, 'orig');
    });

    test('the artist written exactly so, then the original album before a best-of', () {
      const want = TrackKey(title: 'Haru Haru', artist: 'BIGBANG');
      const tribute = CatalogSong(id: 'tr', title: 'Haru Haru', artist: 'BIGBANG Tribute Band');
      const real = CatalogSong(id: 'real', title: 'Haru Haru', artist: 'BIGBANG');
      expect(CatalogMatch.pick(want, [tribute, real])?.id, 'real');
      const best = CatalogSong(id: 'best', title: 'Haru Haru', artist: 'BIGBANG', album: 'BIGBANG BEST COLLECTION');
      const ep = CatalogSong(id: 'ep', title: 'Haru Haru', artist: 'BIGBANG', album: 'Stand Up - EP');
      expect(CatalogMatch.pick(want, [best, ep])?.id, 'ep');
      expect(CatalogMatch.pick(const TrackKey(title: 'Haru Haru', artist: 'BIGBANG', album: 'BIGBANG BEST COLLECTION'), [ep, best])?.id, 'best');
    });

    test('reads the ISRC from the iOS channel', () {
      expect(CatalogSong.fromMap({'id': '1', 'title': 'a', 'isrc': 'KRA340800027'})?.isrc, 'KRA340800027');
      expect(CatalogSong.fromMap({'id': '1', 'title': 'a', 'isrc': ''})?.isrc, isNull);
    });
  });

  group('song search', () {
    Map<String, Object?> am(String name, {String isrc = ''}) => {
          'attributes': {'name': name, 'artistName': 'BIGBANG', 'albumName': 'Stand Up - EP', 'durationInMillis': 255000, if (isrc.isNotEmpty) 'isrc': isrc},
        };
    SongSearch search(List<Map> catalog) => SongSearch(
          appleMusicToken: () async => 'tok',
          storefront: () => 'kr',
          client: MockClient((r) async {
            http.Response json(Object o) => http.Response.bytes(utf8.encode(jsonEncode(o)), 200);
            if (r.url.host == 'lrclib.net') return json([]);
            return json({'results': {'songs': {'data': catalog}}});
          }),
        );

    test('하루하루 (Acoustic Ver.) is its own row, after the original, which keeps its ISRC', () async {
      final r = await search([am('하루하루 (Acoustic Ver.)', isrc: 'AC'), am('하루하루', isrc: 'KRA340800027')]).search('하루하루');
      expect([for (final h in r.hits) h.title], ['하루하루', '하루하루 (Acoustic Ver.)']);
      expect(r.hits.first.isrc, 'KRA340800027');
    });

    test('the acoustic version first when it is asked for', () async {
      final r = await search([am('하루하루'), am('하루하루 (Acoustic Ver.)')]).search('하루하루 acoustic');
      expect(r.hits.first.title, '하루하루 (Acoustic Ver.)');
    });

    test("a tag word of the title does not ask for that version", () {
      const studio = SongHit(title: "Live While We're Young", artist: 'One Direction');
      const live = SongHit(title: "Live While We're Young (Live)", artist: 'One Direction');
      expect(SongSearch.versionsAsked("live while we're young", [live, studio]).first, studio);
    });
  });

  test('the song keeps its ISRC', () {
    final song = Song(title: '하루하루', artist: 'BIGBANG', isrc: 'KRA340800027', lyricsType: LyricsType.plain, sourceProvider: 'manual');
    expect(Song.fromJson(song.toJson(DateCodec.portable), DateCodec.portable).isrc, 'KRA340800027');
  });

  group('Android with Apple Music', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const methods = MethodChannel('vinylo/media_session');
    late List<MethodCall> calls;
    setUp(() {
      calls = [];
      MusicApp.debugPicksCatalogSong = false;
      messenger.setMockMethodCallHandler(methods, (call) async {
        calls.add(call);
        return 'session';
      });
    });
    tearDown(() {
      MusicApp.debugPicksCatalogSong = null;
      messenger.setMockMethodCallHandler(methods, null);
    });
    // The Korean storefront in English (l=en-US), as SongSearch.appleCatalog gives it: the
    // original's Korean names come with it. The song was added as "Haru Haru", 10 s longer (LRCLIB).
    const want = TrackKey(title: 'Haru Haru', artist: 'BIGBANG', duration: 266);
    MusicAppSource source() => MusicAppSource(
          catalog: (_) async => const [
            CatalogSong(id: '1333468530', title: '하루하루 (Acoustic Version)', artist: 'BIGBANG', album: 'Remember', duration: 264.6),
            CatalogSong(id: '1346470976', title: '하루하루', artist: 'BIGBANG', album: 'Stand Up - EP', duration: 256.4),
            CatalogSong(id: '1665744738', title: 'Haru Haru (Trance Remix) [Mixed]', artist: 'BIGBANG', album: 'Cakeshop (DJ Mix)', duration: 151.9),
            CatalogSong(id: '1333468530', title: 'Haru Haru (Acoustic Version)', artist: 'BIGBANG', album: 'Remember', duration: 264.6, localTitle: '하루하루 (Acoustic Version)'),
            CatalogSong(id: '1346470976', title: 'Haru Haru', artist: 'BIGBANG', album: 'Stand Up - EP', duration: 256.4, localTitle: '하루하루', localArtist: 'BIGBANG', localAlbum: 'Stand Up - EP'),
          ],
        );

    test("asks Apple Music for the original by its storefront names and album", () async {
      expect(await source().playFromSearch('BIGBANG Haru Haru', want: want, package: MusicAppSource.appleMusicPackage), isNull);
      final args = calls.single.arguments as Map;
      expect(calls.single.method, 'playFromSearch');
      expect((args['query'], args['title'], args['artist'], args['album']), ('BIGBANG 하루하루 Stand Up - EP', '하루하루', 'BIGBANG', 'Stand Up - EP'));
    });

    test('Apple Music followed (no app chosen) is asked the same way', () async {
      final s = source()..last = null;
      await s.playFromSearch('BIGBANG Haru Haru', want: want);
      expect((calls.single.arguments as Map)['album'], isNull, reason: 'not following Apple Music: the search as before');
    });

    test('another music app: the search as before', () async {
      await source().playFromSearch('BIGBANG Haru Haru', want: want, package: 'com.iloen.melon');
      final args = calls.single.arguments as Map;
      expect((args['query'], args['title'], args['album']), ('BIGBANG Haru Haru', 'Haru Haru', null));
    });
  });
}
