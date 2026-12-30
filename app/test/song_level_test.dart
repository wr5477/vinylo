import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/recommend.dart';
import 'package:lyrics_translator/core/song_level.dart';
import 'package:lyrics_translator/core/song_search.dart';
import 'package:lyrics_translator/main.dart';
import 'package:lyrics_translator/ui/recommend/recommend_widgets.dart';
import 'package:lyrics_translator/ui/word_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Lines written for this test, not lyrics.
const _easy = [
  'I see the sun and you', 'We go to the park today', 'My dog can run and play', 'You are my best friend',
  'The sky is blue and big', 'I want to eat an apple', 'Come home and sit with me', 'It is a good day for a walk',
  'I love the water and the trees', 'She has a red book in her hand', 'Yeah, yeah, oh oh oh',
];
const _hard = [
  'I see the treacherous labyrinth and you', 'We wander through the desolate cathedral', 'My solemn conscience can conspire', 'You are my relentless adversary',
  'The horizon is ominous and pallid', 'I want to relinquish the lavish banquet', 'Come linger in the opulent garden', 'It is a futile and tedious ritual',
  'I loathe the turbulent current', 'She has a tarnished amulet in her pocket', 'Yeah, yeah, oh oh oh',
];
const _korean = [
  '오늘은 날씨가 좋아서 너와 걷고 싶어', '우리 집 앞에 작은 나무가 있어', '친구를 만나서 밥을 먹었어', '학교에 가는 길에 노래를 들었어',
  '엄마가 주신 사과가 맛있어', '내일은 바다에 가고 싶어', '하늘을 보면 네 생각이 나', '밤에 책을 읽다가 잠이 들었어', '눈이 와서 길이 하얗게 변했어',
];

const _spanish = [
  'Quiero caminar contigo por la playa', 'El sol brilla sobre el mar', 'Mi hermana tiene un perro pequeño', 'Cuando llega la noche pienso en ti',
  'La casa está cerca del río', 'Yo canto porque estoy feliz', 'Los amigos comen pan y queso', 'Mañana vamos a la escuela',
];

ShelfEntry _s(String title, String artist, [int? level]) => ShelfEntry(title, artist, null, level: level);

void main() {
  SongLevels meter(String lang) => SongLevels.from(lang, (n) => File('assets/dict/$n.json.gz').readAsBytesSync());

  group('SongLevels', () {
    test('harder words make a harder song, and so do more of them', () {
      final en = meter('en');
      final easy = en.measure(_easy)!, hard = en.measure(_hard)!;
      expect(easy, lessThan(8));
      expect(hard, greaterThan(easy + 6));
      // a chorus sung again changes nothing
      expect(en.measure([..._easy, ..._easy, ..._easy]), easy);
      expect(SongLevels.of([for (var i = 0; i < 200; i++) i % 10 + 1], [], 'en'), greaterThan(SongLevels.of([for (var i = 0; i < 50; i++) i % 10 + 1], [], 'en')));
    });

    test('levels are drawn apart above the easy ones, and keep their order', () {
      for (final lang in ['en', 'ko']) {
        final spread = [for (var d = 0.0; d <= 40; d += .25) SongLevels.spread(d, lang)];
        for (var i = 1; i < spread.length; i++) {
          expect(spread[i], greaterThanOrEqualTo(spread[i - 1]));
        }
        expect(spread.last, 30);
      }
      expect([for (final d in [1, 4, 6]) SongLevels.spread(d.toDouble(), 'en')], [1, 4, 6]);
      expect([for (final d in [9, 13, 18, 23]) SongLevels.spread(d.toDouble(), 'en')], [11.5, 18.5, 25, 30]);
      expect([for (final d in [7, 11, 16, 25]) SongLevels.spread(d.toDouble(), 'ko')], [7, 13, 20, 30]);
    });

    test('Korean songs have one too; few words make it very low, none of a language Lv.0', () {
      expect(meter('ko').measure(_korean), inInclusiveRange(1, 12));
      expect(meter('en').measure(_hard.take(2)), lessThan(meter('en').measure(_hard)! ~/ 2 + 1));
      expect(SongLevels.of([20, 20, 20], [], 'en'), 1);
      expect(SongLevels.of([], [], 'en'), 0);
      expect(meter('en').measure(['the xqzt vbnk plorf wuggit', for (var i = 0; i < 40; i++) 'the zork${String.fromCharCode(97 + i % 26)}q blaf']), isNull);
    });

    test('Spanish and Japanese songs have one', () {
      expect(meter('es').measure(_spanish), inInclusiveRange(1, 15));
      expect(meter('ja').measure(['君のことが好き', '空を見て歩く', '明日は海へ行きたい', '夜に本を読んで眠った', '友達とご飯を食べた']), inInclusiveRange(1, 15));
    });

    test('the language of a song is the foreign one with the most words', () {
      expect(SongLevels.languageFor(_easy, 'ko'), 'en');
      expect(SongLevels.languageFor(_easy, 'en'), 'en'); // their own: Lv.0
      expect(SongLevels.languageFor(_easy, 'es'), 'en');
      expect(SongLevels.languageFor(_korean, 'en'), 'ko');
      expect(SongLevels.languageFor(_korean, 'ko'), 'ko');
      // K-pop: its English to a Korean, its Korean to others, however little there is
      expect(SongLevels.languageFor([..._korean, ..._easy], 'ko'), 'en');
      expect(SongLevels.languageFor([_korean.first, ..._easy], 'en'), 'ko');
      // Spanish with some English, and the other way round
      expect(SongLevels.languageFor([..._spanish, ..._easy.take(3)], 'ko'), 'es');
      expect(SongLevels.languageFor([..._easy, ..._spanish.take(3)], 'ko'), 'en');
      expect(SongLevels.languageFor([..._spanish, ..._easy.take(3)], 'es'), 'en');
      expect(SongLevels.languageFor(['きみのことが すき', 'そらをみて you and the sky'], 'ko'), 'ja');
      // Korean in Latin letters, and no lyrics
      expect(SongLevels.languageFor(['oneureun nalssiga joaseo', 'neowa geotgo sipeo', 'uri jip ape jageun namuga isseo'], 'en'), isNull);
      expect(SongLevels.languageFor(['', ' '], 'ko'), isNull);
    });

    test('next to the learner', () {
      expect([for (final s in [4, 5, 10, 11, 14, 15]) SongFit.of(s, 8)], [SongFit.light, SongFit.right, SongFit.right, SongFit.stretch, SongFit.stretch, SongFit.hard]);
    });
  });

  group('suggestions by level', () {
    final now = DateTime(2026, 12, 29);
    final all = [
      CuratedShelf('popular', 'Popular', '', [_s('Hard', 'A', 20), _s('Right', 'B', 9), _s('Light', 'C', 2), _s('Unknown', 'D')]),
      CuratedShelf('artists-en', 'Pool', '', [for (var i = 0; i < 40; i++) _s('Pool $i', 'Singer ${i ~/ 4}', i % 20 + 1)]),
    ];

    test('a shelf of the level, two songs a singer, others the next day', () {
      List<ShelfEntry> of(int mine, [DateTime? at]) => Recommender.shelvesFor(all, CollectionSnapshot(), mine: mine, now: at ?? now).firstWhere((s) => s.id == Recommender.fitting).songs;
      for (final mine in [4, 8, 14]) {
        expect(of(mine), isNotEmpty);
        expect(of(mine).map((e) => e.level), everyElement(inInclusiveRange(mine - 3, mine + 2)));
      }
      final singers = [for (final e in of(8)) e.artist];
      expect(singers.every((a) => singers.where((b) => b == a).length <= 2), isTrue);
      expect(of(30).first.level, 20); // none that hard: the nearest
      expect(Recommender.shelvesFor(all, CollectionSnapshot()).map((s) => s.id), isNot(contains(Recommender.fitting)));
    });

    test('first for a beginner, after their favourites for others; nothing is hidden', () {
      expect(Recommender.shelvesFor(all, CollectionSnapshot(), level: 1, mine: 4, now: now, likes: ['Singer 1']).first.id, Recommender.fitting);
      expect(Recommender.shelvesFor(all, CollectionSnapshot(), level: 2, mine: 8, now: now, likes: ['Singer 1']).first.id, Recommender.favorites);
      expect([for (final e in Recommender.byFit(all.first.songs, 8)) e.title], ['Right', 'Light', 'Unknown', 'Hard']);
    });
  });

  testWidgets('the level shows on suggestions, in the queue and on added songs', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final m = AppModel.test(
      collection: CollectionSnapshot(),
      settings: AppSettings()..hasOnboarded = true,
      prefs: await SharedPreferences.getInstance(),
      baseDir: Directory.systemTemp.createTempSync(),
      shelves: [CuratedShelf('popular', 'Popular', '', [_s('Hard', 'A', 20), _s('Right', 'B', 9), _s('Light', 'C', 2)])],
    );
    await tester.pumpWidget(LyricsTranslatorApp(model: m));
    await tester.pumpAndSettle();
    expect(m.myLevel, 8);
    expect(find.text('내 레벨에 딱 맞는 노래', skipOffstage: false), findsOneWidget);
    expect(find.text('Lv.9', skipOffstage: false), findsWidgets);

    // put aside before the songs had levels: found on the shelves
    for (final e in [_s('Hard', 'A'), _s('Right', 'B', 9), _s('Light', 'C', 2)]) {
      m.toggleQueued(e);
    }
    expect([for (final e in m.nextUp) e.title], ['Right', 'Hard', 'Light']);
    expect(AppSettings.fromJson(jsonDecode(jsonEncode(m.settings.toJson())) as Map).queue[1].level, 9);
    showQueue(tester.element(find.byType(HomeShelves, skipOffstage: false)));
    await tester.pumpAndSettle();
    expect(find.text('Lv.9 · 딱 맞아요'), findsWidgets);
    expect(find.text('Lv.20 · 아직 어려워요'), findsOneWidget);
    await tester.tap(find.text('쉬운 곡부터'));
    await tester.pumpAndSettle();
    expect([for (final e in m.queue) e.title], ['Light', 'Right', 'Hard']);
  });

  testWidgets('an added song gets its level on the phone, and keeps it', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    AppModel open() {
      final song = Song(id: 's', title: 'Easy', artist: 'Me', lyricsType: LyricsType.plain, sourceProvider: 'manual')..conqueredAt = DateTime(2026);
      return AppModel.test(
        collection: CollectionSnapshot(songs: [song], lines: [for (final (i, l) in _easy.indexed) LyricLine(songID: 's', index: i, text: l)]),
        settings: AppSettings()..readingLevel = 1,
        prefs: prefs,
        baseDir: Directory.systemTemp.createTempSync(),
      );
    }

    final m = open();
    await tester.pumpWidget(AppScope(model: m, child: const MaterialApp(home: Center(child: SongLevelChip('s')))));
    expect(find.textContaining('Lv.'), findsNothing);
    for (var i = 0; i < 100 && m.songLevel('s') == null; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 1));
    }
    await tester.pump();
    final level = m.songLevel('s');
    expect(level, isNotNull);
    expect(find.text('Lv.$level'), findsOneWidget);
    expect(m.myLevel, level! >= 1 ? 5 : 4); // not too easy for Lv.4
    expect(open().songLevel('s'), level); // at once the next time
    await tester.pump(const Duration(seconds: 1));
  });

  test('conquered songs raise the level: one a level, two from Lv.10, three from Lv.20; too easy ones do not', () {
    expect(SongFit.reached(8, []), 8);
    expect(SongFit.reached(8, [5]), 9);
    expect(SongFit.reached(8, [4]), 8); // 가벼워요
    expect(SongFit.reached(8, [8, 8, 8]), 10); // Lv.10 needs two
    expect(SongFit.reached(8, [8, 8, 8, 8]), 11);
    expect(SongFit.reached(8, List.filled(51, 30)), 29);
    expect(SongFit.reached(8, List.filled(52, 30)), 30);
    expect(SongFit.reached(8, List.filled(99, 30)), 30);
  });

  testWidgets('search results show their levels: suggested ones at once, others from their lyrics', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final asked = <String>[];
    http.Response json(Object o) => http.Response.bytes(utf8.encode(jsonEncode(o)), 200);
    Map<String, Object?> upload(int id, String title) => {
          'id': id, 'trackName': title, 'artistName': 'Me', 'albumName': 'A', 'duration': 200 + id, 'instrumental': false, 'hasPlainLyrics': true, 'hasSyncedLyrics': false};
    final m = AppModel.test(
      collection: CollectionSnapshot(),
      settings: AppSettings()..hasOnboarded = true,
      prefs: prefs,
      baseDir: Directory.systemTemp.createTempSync(),
      shelves: [CuratedShelf('popular', 'Popular', '', [_s('Moon One', 'Me', 17)], lang: 'en')],
    )..songSearch = SongSearch(client: MockClient((r) async {
        if (r.url.host == 'itunes.apple.com') return json({'results': []});
        if (r.url.path.startsWith('/api/get/')) {
          asked.add(r.url.pathSegments.last);
          return json({'id': 2, 'plainLyrics': (r.url.path.endsWith('/2') ? _easy : ['la la']).join('\n')});
        }
        return json([upload(1, 'Moon One'), upload(2, 'Moon Two'), upload(3, 'Moon Three')]);
      }));
    await tester.pumpWidget(LyricsTranslatorApp(model: m));
    await tester.pumpAndSettle();
    m.push(const SearchRoute('moon'));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Moon Three'), findsOneWidget);
    expect(find.text('Lv.17'), findsOneWidget);
    final easy = meter('en').measure(_easy);
    for (var i = 0; i < 100 && find.text('Lv.$easy').evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(find.text('Lv.$easy'), findsOneWidget);
    for (var i = 0; i < 100 && !prefs.getString('song.levels.v1')!.contains('lrclib:3'); i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(find.textContaining('Lv.'), findsNWidgets(2)); // nothing but la la: no level
    expect(asked.toSet(), {'2', '3'}); // the suggested one was known
    // The number is kept, not the lyrics; the next search asks for nothing.
    expect(prefs.getString('song.levels.v1'), isNot(contains('sun')));
    asked.clear();
    m.pop();
    await tester.pumpAndSettle();
    m.push(const SearchRoute('moon'));
    await tester.pump();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.textContaining('Lv.'), findsNWidgets(2));
    expect(asked, isEmpty);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}
