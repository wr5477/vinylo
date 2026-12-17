import 'lyrics.dart';
import 'models.dart';

/// The recording of a music app that is a song of the collection, confirmed by the user or matching
/// exactly (docs/audio_matching.md §4). Only names, length and ids: never lyrics or audio.
class AudioLink {
  /// The music app ([MusicService.id]: apple_music, spotify, melon …).
  final String service;

  /// The music app's id for the recording, when it has one the app can use (Apple Music catalog
  /// id, Spotify track id).
  final String? trackId;
  final String title, artist;
  final String? album;
  final double? duration;
  final String? isrc;

  const AudioLink({required this.service, this.trackId, required this.title, required this.artist, this.album, this.duration, this.isrc});

  TrackKey get trackKey => TrackKey(title: title, artist: artist, album: album, duration: duration);

  Map<String, Object?> toJson() => {
        'service': service,
        'trackId': ?trackId,
        'title': title,
        'artist': artist,
        'album': ?album,
        'duration': ?duration,
        'isrc': ?isrc,
      };

  static AudioLink? fromJson(Object? j) {
    if (j is! Map) return null;
    final service = j['service'], title = j['title'], artist = j['artist'];
    if (service is! String || title is! String || artist is! String || service.isEmpty || title.isEmpty) return null;
    return AudioLink(
      service: service,
      trackId: j['trackId'] is String && (j['trackId'] as String).isNotEmpty ? j['trackId'] as String : null,
      title: title,
      artist: artist,
      album: j['album'] as String?,
      duration: (j['duration'] as num?)?.toDouble(),
      isrc: j['isrc'] as String?,
    );
  }

  /// Which lyrics a link is for, on the server: the LRCLIB upload the lyrics came from, else the
  /// song's names ("lrclib:123" / "name:haru haru|bigbang").
  static String songKey(Song song) {
    final p = song.sourceProvider;
    if (p.startsWith('lrclib:') && int.tryParse(p.substring(7)) != null) return p;
    return 'name:${TrackNormalizer.normalize(song.title)}|${TrackNormalizer.normalize(TrackNormalizer.primaryArtist(song.artist))}';
  }
}
