import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/app/platform_services.dart';
import 'package:lyrics_translator/app/theme.dart';
import 'package:lyrics_translator/app/web_artwork.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/lyrics.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/quiz.dart';
import 'package:lyrics_translator/core/recommend.dart';
import 'package:lyrics_translator/ui/library.dart' show carouselOffset;
import 'package:shared_preferences/shared_preferences.dart';

// Original sample lines written for these tests.
const _lines = [
  'Morning light is falling on the window',
  'I keep walking slowly down the river',
  'Morning light is falling on the window',
  'Every little dream becomes a story',
  'Hold the silver moon above the city',
  'Paper boats are sailing through the rain',
  'Oh oh oh',
];

List<LyricLine> _sample() => [for (var i = 0; i < _lines.length; i++) LyricLine(songID: 's', index: i, text: _lines[i])];

Song _song(String title, String artist, {String? shelf}) =>
    Song(title: title, artist: artist, lyricsType: LyricsType.plain, sourceProvider: 'manual', curatedShelfID: shelf);

const _shelves = [
  CuratedShelf('party', 'Easy', 'Easy', [ShelfEntry('Yellow', 'Coldplay', 269), ShelfEntry('Perfect', 'Ed Sheeran', 263)]),
  CuratedShelf('popular', 'Popular', 'Popular', [ShelfEntry('Shape of You', 'Ed Sheeran', 234), ShelfEntry('Happy', 'Pharrell Williams', 233)]),
];

void main() {
  group('Recommender', () {
    test('interleaves shelves and skips songs already in the collection', () {
      final c = CollectionSnapshot()..songs.add(_song('Yellow', 'Coldplay'));
      final picks = Recommender.pick(_shelves, c).map((e) => e.title).toList();
      expect(picks, ['Shape of You', 'Perfect', 'Happy']);
    });

    test('after a song: same artist first, never the song itself', () {
      final added = _song('Perfect', 'Ed Sheeran', shelf: 'party');
      final c = CollectionSnapshot()..songs.add(added);
      final picks = Recommender.pick(_shelves, c, after: added).map((e) => e.title).toList();
      expect(picks.first, 'Shape of You');
      expect(picks, isNot(contains('Perfect')));
    });

    test('owned, however it is written (QA #89)', () {
      bool owned(ShelfEntry e, String title, String artist, [double? length]) =>
          Recommender.owned(e, [Song(title: title, artist: artist, duration: length, lyricsType: LyricsType.plain, sourceProvider: 'manual')]);
      const apt = ShelfEntry('APT.', 'ROSÉ & Bruno Mars', 170);
      expect(owned(apt, 'APT', 'ROSÉ'), isTrue);
      expect(owned(apt, 'A.P.T', 'Bruno Mars, ROSÉ'), isTrue);
      expect(owned(const ShelfEntry('Shape of You', 'Ed Sheeran', 234), 'Shape of You (Official Video)', 'Ed Sheeran'), isTrue);
      expect(owned(const ShelfEntry('Love Yourself', 'Justin Bieber', 233), 'Love Yourself', 'Ed Sheeran, Justin Bieber'), isTrue);
      expect(owned(const ShelfEntry('Perfect', 'Ed Sheeran', 263), 'Perfect (Acoustic) [feat. X]', 'Ed Sheeran'), isTrue);
      expect(owned(const ShelfEntry('봄날', 'BTS', 274, aka: 'Spring Day'), 'Spring Day', 'BTS'), isTrue);
      expect(owned(const ShelfEntry('밤편지', 'IU', 253), '밤편지', '아이유', 254), isTrue);
      // Another song of the same name, and another song of the artist, stay.
      expect(owned(const ShelfEntry('Hello', 'Adele', 295), 'Hello', 'Lionel Richie', 251), isFalse);
      expect(owned(const ShelfEntry('Hello', 'Adele', 295), 'Someone Like You', 'Adele'), isFalse);
    });

    test('shelves: by language, favourites first, no song twice', () {
      const all = [
        CuratedShelf('party', 'Easy', '', [ShelfEntry('Yellow', 'Coldplay', null), ShelfEntry('Perfect', 'Ed Sheeran', null)]),
        CuratedShelf('popular', 'Popular', '', [ShelfEntry('Happy', 'Pharrell Williams', null)]),
        CuratedShelf('chart-en', 'Chart', '', [ShelfEntry('Happy', 'Pharrell Williams', null, rank: 4)]),
        CuratedShelf('artists-en', 'Pool', '', [ShelfEntry('Fix You', 'Coldplay', null), ShelfEntry('Hello', 'Adele', null)]),
        CuratedShelf('popular-ko', 'Easy', '', [ShelfEntry('밤편지', 'IU', null)], lang: 'ko'),
      ];
      final c = CollectionSnapshot();
      Map<String, List<String>> show(List<CuratedShelf> l) => {for (final s in l) s.id: [for (final e in s.songs) e.title]};
      expect(show(Recommender.shelvesFor(all, c, likes: ['Coldplay'])), {
        'favorites': ['Yellow', 'Fix You'],
        'chart-en': ['Happy'],
        'party': ['Perfect'],
      });
      expect(show(Recommender.shelvesFor(all, c, korean: true, likes: ['Nobody'])), {'popular-ko': ['밤편지']});
      c.songs.add(_song('Hello', 'Adele'));
      c.songs.add(_song('Happy', 'Pharrell Williams'));
      expect(show(Recommender.shelvesFor(all, c, last: _song('Trouble', 'Coldplay'))), {
        'similar': ['Yellow', 'Fix You'],
        'party': ['Perfect'],
      });
    });

    test('a chart leaves after two weeks', () {
      final chart = CuratedShelf('chart-en', 'Chart', '', const [], asOf: DateTime(2026, 12, 20));
      const easy = CuratedShelf('party', 'Easy', '', []);
      expect(Recommender.fresh([chart, easy], DateTime(2027, 1, 2)), hasLength(2));
      expect(Recommender.fresh([chart, easy], DateTime(2027, 1, 3)), [easy]);
    });

    test('a singer is not repeated from shelf to shelf when others are left', () {
      const all = [
        CuratedShelf('party', 'Easy', '', [ShelfEntry('Perfect', 'Ed Sheeran', null)]),
        CuratedShelf('popular', 'Popular', '', [ShelfEntry('Shape of You', 'Ed Sheeran', null), ShelfEntry('Happy', 'Pharrell Williams', null), ShelfEntry('Flowers', 'Miley Cyrus', null), ShelfEntry('Hello', 'Adele', null)]),
      ];
      expect([for (final e in Recommender.shelvesFor(all, CollectionSnapshot()).last.songs) e.title], ['Happy', 'Flowers', 'Hello']);
    });

    test('a Korean title has an English one, or how it sounds', () {
      expect(const ShelfEntry('봄날', 'BTS', null, aka: 'Spring Day').latinTitle, 'Spring Day');
      expect(const ShelfEntry('하루하루', 'BIGBANG', null).latinTitle, 'Haruharu');
      expect(const ShelfEntry('Ditto', 'NewJeans', null).latinTitle, isNull);
    });

    test('the bundled shelves: both languages, every song with a cover and a level', () {
      final shelves = CuratedShelf.parseFile(File('assets/curated_shelves.json').readAsStringSync());
      for (final lang in ['en', 'ko']) {
        final ids = [for (final s in shelves) if (s.lang == lang) s.id];
        expect(ids, containsAll([startsWith('chart-'), startsWith('artists-')]));
        // Enough of every level for the shelf of the user's own.
        final levels = {for (final s in shelves) if (s.lang == lang) for (final e in s.songs) e.id: e.level};
        expect(levels.length, greaterThan(250));
        for (final (lo, hi) in [(1, 6), (7, 10), (11, 14), (15, 18), (19, 22), (23, 30)]) {
          expect(levels.values.where((l) => l != null && l >= lo && l <= hi).length, greaterThanOrEqualTo(20), reason: '$lang Lv.$lo-$hi');
        }
      }
      for (final s in shelves) {
        expect(s.songs.length, greaterThan(2), reason: s.id);
        for (final e in s.songs) {
          expect(e.artworkUrl, startsWith('https://'), reason: e.title);
          expect(e.level, isNotNull, reason: e.title);
        }
      }
    });
  });

  test('search results: one row per song, synced lyrics preferred, capped', () {
    final found = [
      const LyricsCandidate(id: 1, trackName: 'Yellow', artistName: 'Coldplay', plainLyrics: 'a'),
      const LyricsCandidate(id: 2, trackName: 'Yellow (Remastered)', artistName: 'Coldplay', syncedLyrics: '[00:01.00]a'),
      const LyricsCandidate(id: 3, trackName: 'Yellow', artistName: 'Coldplay feat. X', plainLyrics: 'a'),
      const LyricsCandidate(id: 4, trackName: 'Trouble', artistName: 'Coldplay', plainLyrics: 'b'),
      for (var i = 0; i < 30; i++) LyricsCandidate(id: 100 + i, trackName: 'Song $i', artistName: 'Band', plainLyrics: 'x'),
    ];
    final r = SearchResults.dedupe(found);
    expect(r.length, SearchResults.maxResults);
    expect(r.first.id, 2);
    expect(r[1].id, 4);
  });

  group('QuizBuilder', () {
    test('repeated lines count once and filler lines are skipped', () {
      final eligible = QuizBuilder.eligibleLines(_sample()).map((l) => l.index).toList();
      expect(eligible, isNot(contains(2)));
      expect(eligible, isNot(contains(6)));
      expect(QuizBuilder.canQuiz(_sample()), isTrue);
    });
  });

  group('QuizProgress', () {
    test('keeps the highest level, counts a streak, forgets deleted songs', () async {
      SharedPreferences.setMockInitialValues({});
      final p = QuizProgress(await SharedPreferences.getInstance());
      p.pass('a', 2);
      p.pass('a', 1);
      expect(p.level('a'), 2);
      p.markToday();
      expect(p.streak, 1);
      p.recordRun('a', 1, combo: 4, seconds: 90);
      p.recordRun('a', 1, combo: 2, seconds: 60);
      expect(p.runs['a'], {'1': {'combo': 4, 'seconds': 60}});
      p.forget('a');
      expect(p.runs, isEmpty);
      expect(p.level('a'), 0);
    });
  });

  test('theme settings round-trip and default to the Figma light theme (0.14.0)', () {
    expect(AppSettings().themeBase, ThemeBase.light);
    expect(AppSettings.fromJson(const {}).themeBase, ThemeBase.light);
    final dark = AppSettings.fromJson((AppSettings()..themeBase = ThemeBase.dark).toJson());
    expect(dark.themeBase, ThemeBase.dark); // a saved choice is kept
    final s = AppSettings()
      ..themeBase = ThemeBase.light
      ..accent = AccentColor.blue;
    final back = AppSettings.fromJson(s.toJson());
    expect(back.themeBase, ThemeBase.light);
    expect(back.accent, AccentColor.blue);
    final t = AppTheme.of(back.themeBase, back.accent);
    expect(identical(t, AppTheme.of(ThemeBase.light, AccentColor.blue)), isTrue);
    expect(t.brand, AccentColor.blue.color);
    expect(t.isDark, isFalse);
  });

  test('album slide loops: neighbours on both sides of the first and last album', () {
    expect(carouselOffset(0, 0, 5), 0);
    expect(carouselOffset(4, 0, 5), -1); // left of the first album is the last one
    expect(carouselOffset(1, 0, 5), 1);
    expect(carouselOffset(0, 4, 5), 1); // right of the last album is the first one
    expect(carouselOffset(2, -1, 5), -2); // after swiping right past the start
    expect(carouselOffset(0, 0.4, 1), -0.4);
  });

  test('titles lose (feat.), [Live] and - Remastered for searching', () {
    expect(TrackNormalizer.cleanTitle('Yesterday - Remastered 2009'), 'Yesterday');
    expect(TrackNormalizer.cleanTitle('The Ocean (feat. Shy Martin)'), 'The Ocean');
  });

  test('web lyrics search: primary artist, title and "lyrics"; blanks dropped', () {
    final u = LyricsWebSearch.url(title: ' 晴天 ', artist: 'Jay Chou & Someone');
    expect(u.host, 'www.google.com');
    expect(u.queryParameters['q'], 'Jay Chou 晴天 lyrics');
    expect(LyricsWebSearch.url(title: 'Yellow').queryParameters['q'], 'Yellow lyrics');
    expect(LyricsWebSearch.query(title: 'Yellow', artist: 'Coldplay'), 'Coldplay Yellow lyrics');
  });

  test('the shipped app has no lyrics source to search', () async {
    expect(await const StaticLyricsProvider([]).search('Yellow Coldplay'), isEmpty);
  });

  test('iTunes cover search: same title preferred, art asked at 600 px', () async {
    Uri? asked;
    final art = WebArtwork(client: MockClient((r) async {
      asked = r.url;
      return http.Response(
          '{"results":[{"trackName":"Yellow (Live)","artworkUrl100":"https://a/x/100x100bb.jpg"},'
          '{"trackName":"Yellow","artworkUrl100":"https://a/y/100x100bb.jpg"}]}',
          200);
    }));
    expect(await art.find('Yellow - Remastered 2021', 'Coldplay, Someone'), 'https://a/y/600x600bb.jpg');
    expect(asked?.queryParameters['term'], 'Coldplay Yellow');
  });

  test('cover search: no song with that title, no cover (not the first album found)', () async {
    final art = WebArtwork(client: MockClient((r) async => http.Response.bytes(
        utf8.encode('{"results":[{"trackName":"고등래퍼 3 Final","artworkUrl100":"https://a/x/100x100bb.jpg"}]}'), 200)));
    expect(await art.find('한강 gang megamix', 'The Quiett'), isNull);
  });
}
