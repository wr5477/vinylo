import 'audio_match.dart';
import 'lyrics.dart';
import 'models.dart';
import 'versions.dart';

/// One song from the Apple Music catalog search on iOS (`catalogSearch` in AppleMusicBridge.swift).
class CatalogSong {
  final String id, title, artist;
  final String? album;
  final double? duration;

  /// The recording's ISRC: one code per recording, so the acoustic version has its own.
  final String? isrc;

  /// The names in the storefront's language when [title] etc. are another language's ("Haru
  /// Haru" in English, "하루하루" in Korea): Apple Music on the phone is asked by these.
  final String? localTitle, localArtist, localAlbum;
  const CatalogSong({required this.id, required this.title, required this.artist, this.album, this.duration, this.isrc, this.localTitle, this.localArtist, this.localAlbum});

  TrackKey get trackKey => TrackKey(title: title, artist: artist, album: album, duration: duration);

  /// From the channel's map; null when it has no id or title.
  static CatalogSong? fromMap(Object? m) {
    if (m is! Map) return null;
    final id = '${m['id'] ?? ''}', title = '${m['title'] ?? ''}';
    if (id.isEmpty || title.isEmpty) return null;
    final ms = m['durationMs'];
    return CatalogSong(
      id: id,
      title: title,
      artist: '${m['artist'] ?? ''}',
      album: m['album'] as String?,
      duration: ms is num && ms > 0 ? ms / 1000 : null,
      isrc: m['isrc'] is String && (m['isrc'] as String).isNotEmpty ? m['isrc'] as String : null,
    );
  }
}

/// Which catalog song plays a song of the collection (#86, #105; docs/audio_matching.md §2). The
/// search's first answer is often another recording (an acoustic or live one) or another song.
class CatalogMatch {
  /// The catalog songs that may be [want] ([AudioMatch.judge] not wrong), the best first:
  /// - the song with [isrc], the very recording the user added, when it is one of them;
  /// - a match before an unsure one;
  /// - the same kind of recording ([VersionTags]): no acoustic, live, remix, inst., "Ver.",
  ///   karaoke, remaster or sped-up recording when [want]'s title has no such tag, and that one when
  ///   it has (하루하루 played the acoustic version the search listed first);
  /// - [want]'s album, then an album of the same kind (not a live album, not a best-of);
  /// - the artist written exactly so (not a karaoke or tribute act whose name contains it);
  /// - the closest length; then the catalog's order.
  /// [topId]: the first song of the search by the title alone (§1 애매 ①).
  static List<(CatalogSong, AudioVerdict)> rank(TrackKey want, Iterable<CatalogSong> found, {String? isrc, double? lyricsLength, String? topId}) {
    final length = lyricsLength ?? want.duration;
    final code = isrc?.trim().toUpperCase();
    final titleTags = VersionTags.ofTitle(want.title), albumTags = VersionTags.ofAlbum(want.album);
    final wantAlbum = want.album == null ? '' : TrackNormalizer.normalize(want.album!);
    final wantArtist = TrackNormalizer.normalize(want.artist), wantPrimary = TrackNormalizer.normalize(TrackNormalizer.primaryArtist(want.artist));
    final keyed = <(int, CatalogSong, AudioVerdict, List<num>)>[];
    for (final (i, c) in found.indexed) {
      final verdict = AudioMatch.judge(want, c.trackKey, lyricsLength: length, top: topId != null && c.id == topId);
      if (verdict == AudioVerdict.wrong) continue;
      final artistOff = TrackNormalizer.normalize(c.artist) == wantArtist
          ? 0
          : TrackNormalizer.normalize(TrackNormalizer.primaryArtist(c.artist)) == wantPrimary
              ? 1
              : 2;
      final a = length, b = c.duration;
      keyed.add((i, c, verdict, [
        code != null && code.isNotEmpty && c.isrc?.toUpperCase() == code ? 0 : 1,
        verdict.index,
        VersionTags.distance(titleTags, VersionTags.ofTitle(c.title)),
        wantAlbum.isNotEmpty && TrackNormalizer.normalize(c.album ?? '') == wantAlbum ? 0 : 1,
        VersionTags.distance(albumTags, VersionTags.ofAlbum(c.album)),
        artistOff,
        a == null || b == null ? double.infinity : (a - b).abs(),
      ]));
    }
    // A stable order: the catalog's among equals.
    keyed.sort((x, y) {
      for (var k = 0; k < x.$4.length; k++) {
        final by = x.$4[k].compareTo(y.$4[k]);
        if (by != 0) return by;
      }
      return x.$1.compareTo(y.$1);
    });
    return [for (final k in keyed) (k.$2, k.$3)];
  }

  /// The best of [rank], or null when no catalog song is that song.
  static CatalogSong? pick(TrackKey want, Iterable<CatalogSong> found, {String? isrc, double? lyricsLength, String? topId}) =>
      rank(want, found, isrc: isrc, lyricsLength: lyricsLength, topId: topId).firstOrNull?.$1;
}
