import 'collection.dart';
import 'lyrics.dart';
import 'models.dart';

/// Song suggestions from the curated shelves (Notion/meeting notes: "추천하는 곡들이 쉽게 뜨게끔",
/// "노래 추가했다고 추천", "검색 전에 추천창 — 쉬운 곡, 인기있는 곡").
class Recommender {
  /// The ids of the two shelves made for the user.
  static const favorites = 'favorites', similar = 'similar';

  /// The songs by the artists of the onboarding: only shown through [favorites] and [similar].
  static const _pool = 'artists-';

  /// Without charts older than two weeks: they are bundled with the app, and Christmas songs in
  /// January look abandoned.
  static List<CuratedShelf> fresh(List<CuratedShelf> shelves, DateTime now) =>
      [for (final s in shelves) if (s.asOf == null || now.difference(s.asOf!).inDays < 14) s];

  static Set<String> _artists(String s) =>
      {for (final a in s.split(RegExp(r'\s*(?:[/,&;]|\b(?:feat|ft|featuring|with|x)\b\.?)\s*', caseSensitive: false))) TrackNormalizer.normalize(a).replaceAll(' ', '')}..remove('');

  static String _title(String s) => TrackNormalizer.normalize(s).replaceAll(' ', '');

  /// A Korean title for people who cannot read Hangul: the official English one where the shelves
  /// know the song, else how it sounds. Null for a title without Hangul.
  static String? latinTitle(String title, String artist, Iterable<CuratedShelf> shelves) {
    final sounds = ShelfEntry.romanizedTitle(title);
    if (sounds == null) return null;
    final name = _title(title), artists = _artists(artist);
    for (final s in shelves) {
      for (final e in s.songs) {
        if (e.aka != null && _title(e.title) == name && _artists(e.artist).any(artists.contains)) return e.aka;
      }
    }
    return sounds;
  }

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
  /// more like the last song they added, what is popular, then the curated ones. For someone who
  /// hardly reads the language yet, the easy songs come first.
  static List<CuratedShelf> shelvesFor(
    List<CuratedShelf> all,
    CollectionSnapshot collection, {
    bool korean = false,
    int? level,
    List<String> likes = const [],
    Song? last,
  }) {
    final mine = [for (final s in all) if (s.lang == (korean ? 'ko' : 'en')) s];
    final songs = [for (final s in mine) ...s.songs];
    final liked = {for (final a in likes) ..._artists(a)};
    final lastArtists = last == null ? const <String>{} : _artists(last.artist);
    List<ShelfEntry> by(Set<String> artists) => [for (final e in songs) if (_artists(e.artist).any(artists.contains)) e];
    final likedSongs = by(liked);
    final shown = {for (final e in likedSongs) ..._artists(e.artist)};
    int order(CuratedShelf s) => s.id.startsWith('easy-') ? (level == 1 ? 0 : 4) : (s.id.startsWith('chart-') ? 3 : 5);
    final shelves = [
      (1, CuratedShelf(favorites, '좋아하는 가수의 노래', '{0}', likedSongs, about: [likes.where((a) => _artists(a).any(shown.contains)).take(3).join(', ')])),
      if (last != null) (2, CuratedShelf(similar, '이 노래가 좋다면', '최근 추가한 곡 · {0}', by(lastArtists), about: [last.title])),
      for (final s in mine) if (!s.id.startsWith(_pool)) (order(s), s),
    ];
    final at = [for (final (i, (n, _)) in shelves.indexed) (n, i)]..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
    final seen = <String>{}, artists = <String>{};
    final out = <CuratedShelf>[];
    for (final (_, i) in at) {
      final s = shelves[i].$2;
      var left = [for (final e in s.songs) if (!owned(e, collection.songs) && seen.add(_title(e.title) + _artists(e.artist).first)) e];
      // The same singer again and again is dull: those already shown go, if enough is left.
      if (s.id != favorites && s.id != similar) {
        final others = [for (final e in left) if (!_artists(e.artist).any(artists.contains)) e];
        if (others.length >= 3) left = others;
      }
      for (final e in left) {
        artists.addAll(_artists(e.artist));
      }
      if (left.isNotEmpty) out.add(CuratedShelf(s.id, s.title, s.subtitle, left, lang: s.lang, about: s.about));
    }
    return out;
  }

  /// Shelf songs not yet in the collection. With [after], songs from the same shelf and by the same
  /// artist come first; otherwise the shelves are interleaved so every kind shows up early.
  static List<ShelfEntry> pick(List<CuratedShelf> shelves, CollectionSnapshot collection, {Song? after, int limit = 10}) {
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
    final longest = shelves.fold(0, (m, s) => s.songs.length > m ? s.songs.length : m);
    for (var i = 0; i < longest; i++) {
      for (final s in shelves) {
        if (i < s.songs.length) ordered.add(s.songs[i]);
      }
    }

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
