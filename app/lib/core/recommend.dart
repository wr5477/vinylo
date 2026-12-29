import 'collection.dart';
import 'lyrics.dart';
import 'models.dart';
import 'song_level.dart';

/// Song suggestions from the curated shelves (Notion/meeting notes: "추천하는 곡들이 쉽게 뜨게끔",
/// "노래 추가했다고 추천", "검색 전에 추천창 — 쉬운 곡, 인기있는 곡").
class Recommender {
  /// The ids of the shelves made for the user.
  static const favorites = 'favorites', similar = 'similar', fitting = 'level';

  /// The most songs of [fitting], and of one singer in it.
  static const _fittingMax = 12, _perSinger = 2;

  /// The many songs to choose from: only shown through the shelves made for the user.
  static const _pool = 'artists-';

  /// Without charts older than two weeks: they are bundled with the app, and Christmas songs in
  /// January look abandoned.
  static List<CuratedShelf> fresh(List<CuratedShelf> shelves, DateTime now) =>
      [for (final s in shelves) if (s.asOf == null || now.difference(s.asOf!).inDays < 14) s];

  static Set<String> _artists(String s) =>
      {for (final a in s.split(RegExp(r'\s*(?:[/,&;]|\b(?:feat|ft|featuring|with|x)\b\.?)\s*', caseSensitive: false))) TrackNormalizer.normalize(a).replaceAll(' ', '')}..remove('');

  static String _title(String s) => TrackNormalizer.normalize(s).replaceAll(' ', '');

  /// In the collection already, however it is written there (QA #89): "APT." and "APT", another
  /// version, the Korean or the English title, any of the artists.
  static bool owned(ShelfEntry e, Iterable<Song> songs) {
    final titles = {_title(e.title), if (e.aka != null) _title(e.aka!)}, artists = _artists(e.artist);
    return songs.any((s) {
      if (!titles.contains(_title(s.title))) return false;
      final theirs = _artists(s.artist);
      if (theirs.any((a) => artists.any((b) => a == b || (a.length > 2 && b.length > 2 && (a.contains(b) || b.contains(a)))))) return true;
      // 아이유 / IU: the same title at the same length is the same song.
      return e.duration != null && s.duration != null && (e.duration! - s.duration!).abs() <= 4;
    });
  }

  /// The shelves for this user, without owned songs and without a song twice: the artists they like,
  /// more like the last song they added, those of their level ([mine], Lv.1 to 30), what is popular,
  /// then the curated ones. For someone who hardly reads the language yet ([level] 1), those of
  /// their level come first. Taste picks the songs, the level only orders them: nothing is hidden.
  static List<CuratedShelf> shelvesFor(
    List<CuratedShelf> all,
    CollectionSnapshot collection, {
    bool korean = false,
    int? level,
    int? mine,
    DateTime? now,
    List<String> likes = const [],
    Song? last,
  }) {
    final ours = [for (final s in all) if (s.lang == (korean ? 'ko' : 'en')) s];
    final songs = [for (final s in ours) ...s.songs];
    final liked = {for (final a in likes) ..._artists(a)};
    final lastArtists = last == null ? const <String>{} : _artists(last.artist);
    List<ShelfEntry> by(Set<String> artists) => [for (final e in songs) if (_artists(e.artist).any(artists.contains)) e];
    final likedSongs = by(liked);
    final shown = {for (final e in likedSongs) ..._artists(e.artist)};
    int order(CuratedShelf s) => s.id.startsWith('chart-') ? 4 : 5;
    final shelves = [
      (1, CuratedShelf(favorites, '좋아하는 가수의 노래', '{0}', likedSongs, about: [likes.where((a) => _artists(a).any(shown.contains)).take(3).join(', ')])),
      if (last != null) (2, CuratedShelf(similar, '이 노래가 좋다면', '최근 추가한 곡 · {0}', by(lastArtists), about: [last.title])),
      if (mine != null)
        (level == 1 ? 0 : 3, CuratedShelf(fitting, '내 레벨에 딱 맞는 노래', '아는 단어가 많고, 새로 배울 것도 있어요', _fitting([for (final e in songs) if (!owned(e, collection.songs)) e], mine, now ?? DateTime.now()))),
      for (final s in ours) if (!s.id.startsWith(_pool)) (order(s), s),
    ];
    final at = [for (final (i, (n, _)) in shelves.indexed) (n, i)]..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
    final seen = <String>{}, artists = <String>{};
    final out = <CuratedShelf>[];
    for (final (_, i) in at) {
      final s = shelves[i].$2;
      var left = [for (final e in s.songs) if (!owned(e, collection.songs) && seen.add(_title(e.title) + _artists(e.artist).first)) e];
      // The same singer again and again is dull: those already shown go, if enough is left.
      if (s.id != favorites && s.id != similar && s.id != fitting) {
        final others = [for (final e in left) if (!_artists(e.artist).any(artists.contains)) e];
        if (others.length >= 3) left = others;
      }
      for (final e in left) {
        artists.addAll(_artists(e.artist));
      }
      // A chart keeps its order.
      if (mine != null && !s.id.startsWith('chart-')) left = byFit(left, mine);
      if (left.isNotEmpty) out.add(CuratedShelf(s.id, s.title, s.subtitle, left, lang: s.lang, about: s.about));
    }
    return out;
  }

  /// [songs] in the same order, but those of the learner's level first and the hard ones last. A
  /// song without a level is taken for a stretch.
  static List<ShelfEntry> byFit(List<ShelfEntry> songs, int mine) {
    int order(ShelfEntry e) => e.level == null ? 1 : SongFit.of(e.level!, mine).order;
    return [for (var i = 0; i <= 2; i++) ...songs.where((e) => order(e) == i)];
  }

  /// Songs of the learner's level, others every day; the nearest ones when few are of it.
  static List<ShelfEntry> _fitting(List<ShelfEntry> songs, int mine, DateTime now) {
    final seen = <String>{};
    final levelled = [for (final e in songs) if (e.level != null && seen.add(e.id)) e];
    var fit = [for (final e in levelled) if (SongFit.of(e.level!, mine) == SongFit.right) e];
    if (fit.length >= _fittingMax) {
      final from = DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(2026)).inDays * _fittingMax % fit.length;
      fit = [...fit.skip(from), ...fit.take(from)];
    } else {
      final at = {for (final (i, e) in levelled.indexed) e: i};
      int far(ShelfEntry e) => (e.level! - mine).abs();
      fit = ([...levelled]..sort((a, b) => far(a) != far(b) ? far(a) - far(b) : at[a]! - at[b]!)).take(_fittingMax).toList();
    }
    final by = <String, int>{};
    return [for (final e in fit) if ((by[_artists(e.artist).first] = (by[_artists(e.artist).first] ?? 0) + 1) <= _perSinger) e].take(_fittingMax).toList();
  }

  /// Shelf songs not yet in the collection. With [after], songs from the same shelf and by the same
  /// artist come first; otherwise the shelves are interleaved so every kind shows up early.
  static List<ShelfEntry> pick(List<CuratedShelf> shelves, CollectionSnapshot collection, {Song? after, int? mine, int limit = 10}) {
    final ordered = <ShelfEntry>[];
    if (after != null) {
      final artist = TrackNormalizer.normalize(TrackNormalizer.primaryArtist(after.artist));
      for (final s in shelves) {
        ordered.addAll(s.songs.where((e) => TrackNormalizer.normalize(e.artist) == artist));
      }
      for (final s in shelves.where((s) => s.id == after.curatedShelfID)) {
        ordered.addAll(s.songs);
      }
    }
    // The same singer and shelf stay first; of the rest, the learner's level.
    final rest = <ShelfEntry>[];
    final longest = shelves.fold(0, (m, s) => s.songs.length > m ? s.songs.length : m);
    for (var i = 0; i < longest; i++) {
      for (final s in shelves) {
        if (i < s.songs.length) rest.add(s.songs[i]);
      }
    }
    ordered.addAll(mine == null ? rest : byFit(rest, mine));

    final seen = <String>{};
    final out = <ShelfEntry>[];
    for (final e in ordered) {
      if (out.length >= limit) break;
      if (!seen.add(e.id) || owned(e, collection.songs)) continue;
      if (after != null && TrackMatcher.matches(TrackKey(title: after.title, artist: after.artist), TrackKey(title: e.title, artist: e.artist))) {
        continue;
      }
      out.add(e);
    }
    return out;
  }
}

/// Search result clean-up (meeting notes: "같은 노래가사가 너무 많이 뜸", "가사가 너무 많이 뜸").
class SearchResults {
  static const maxResults = 20;

  /// Keeps one result per song (same normalised title and main artist), preferring synced lyrics,
  /// then plain lyrics. Results keep the order of each song's first appearance.
  static List<LyricsCandidate> dedupe(List<LyricsCandidate> found, {int limit = maxResults}) {
    int score(LyricsCandidate c) => c.hasSynced ? 2 : (c.hasPlain ? 1 : 0);
    final best = <String, LyricsCandidate>{};
    final order = <String>[];
    for (final c in found) {
      final key = '${TrackNormalizer.normalize(c.trackName)}|${TrackNormalizer.normalize(TrackNormalizer.primaryArtist(c.artistName))}';
      final prev = best[key];
      if (prev == null) {
        order.add(key);
        best[key] = c;
      } else if (score(c) > score(prev)) {
        best[key] = c;
      }
    }
    final list = [for (final k in order) best[k]!];
    // Instrumental results with no lyrics go last.
    return [
      ...list.where((c) => !c.instrumental || c.hasSynced || c.hasPlain),
      ...list.where((c) => c.instrumental && !c.hasSynced && !c.hasPlain),
    ].take(limit).toList();
  }
}
