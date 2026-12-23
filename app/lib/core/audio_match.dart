import 'dart:math';

import 'lyrics.dart';
import 'models.dart';
import 'romanize.dart';
import 'versions.dart';

/// Whether a recording is the song of the collection (docs/audio_matching.md §1).
enum AudioVerdict {
  /// 확실: same artist, title, version and length: it plays without a question.
  match,

  /// 애매: probably the song (the search's first, in another language; a similar title or artist
  /// with a similar length; the lyrics' length unknown): it plays and the user is asked.
  unsure,

  /// 제외: not played (Vinylo picks among a catalog's songs); after playing nothing is called
  /// wrong: it is asked about.
  wrong,
}

/// How far a recording's length is from the lyrics' length.
enum LengthFit { same, near, far, unknown }

/// Compares a song of the collection with a recording a music app has or plays (§1).
class AudioMatch {
  /// Same length: within 3 s or 1.5 % (the same recording differs by its silences).
  static const sameSeconds = 3.0, sameShare = 0.015;

  /// Near: within 10 s or 5 %. Further is far, shorter or longer alike.
  static const nearSeconds = 10.0, nearShare = 0.05;

  /// A kept length this much shorter than the lyrics' last line is not theirs.
  static const endSlack = 2.0;

  static LengthFit length(double? lyrics, double? audio) {
    if (lyrics == null || audio == null || lyrics <= 0 || audio <= 0) return LengthFit.unknown;
    final d = (lyrics - audio).abs(), longer = max(lyrics, audio);
    if (d <= max(sameSeconds, longer * sameShare)) return LengthFit.same;
    if (d <= max(nearSeconds, longer * nearShare)) return LengthFit.near;
    return LengthFit.far;
  }

  static final _asian = RegExp('[぀-ヿ㐀-鿿가-힣]');
  static bool _otherScript(String a, String b) => a.isNotEmpty && b.isNotEmpty && _asian.hasMatch(a) != _asian.hasMatch(b);

  static String _artist(String a) => TrackNormalizer.normalize(TrackNormalizer.primaryArtist(a));

  /// The tags that make another recording; a remaster is the same one.
  static Set<String> versionOf(String title) => {...VersionTags.ofTitle(title)}..remove('remaster');

  static bool _sameVersion(String a, String b) {
    final v = versionOf(a), w = versionOf(b);
    return v.length == w.length && v.containsAll(w);
  }

  /// The same name: equal once cleaned, or sounding the same (하루하루 / Haru Haru).
  static bool sameName(String a, String b) => a.isNotEmpty && (a == b || Romanize.sameSound(a, b));

  /// A similar name: the same, or one holding the other (in letters or in sound).
  static bool similarName(String a, String b) {
    if (a.isEmpty || b.isEmpty) return false;
    if (sameName(a, b) || (a.length >= 2 && b.length >= 2 && (a.contains(b) || b.contains(a)))) return true;
    final x = Romanize.soundKey(a), y = Romanize.soundKey(b);
    return x.isNotEmpty && y.isNotEmpty && (x.contains(y) || y.contains(x));
  }

  /// [song] (with the lyrics' length [lyricsLength], else its own) against [audio]. [top]: [audio]
  /// is the first song of the music app's search by the title alone.
  static AudioVerdict judge(TrackKey song, TrackKey audio, {double? lyricsLength, bool top = false}) {
    final fit = length(lyricsLength ?? song.duration, audio.duration);
    final ta = TrackNormalizer.normalize(song.title), tb = TrackNormalizer.normalize(audio.title);
    if (fit == LengthFit.far) {
      // ③ the search's first by the title alone, with the same title and version: plays and is
      // asked about. LRCLIB can keep a length well off its own lyrics (CORTIS "JoyRide": 172 s
      // for a 158 s song, QA #143).
      return top && ta.isNotEmpty && ta == tb && _sameVersion(song.title, audio.title) ? AudioVerdict.unsure : AudioVerdict.wrong;
    }
    final aa = _artist(song.artist), ab = _artist(audio.artist);
    final sameTitle = sameName(ta, tb), sameArtist = sameName(aa, ab);
    final title = similarName(ta, tb), artist = similarName(aa, ab);
    if (!_sameVersion(song.title, audio.title)) {
      // Another recording of the same song (only an acoustic one in the catalog): asked about;
      // another song's live version (붉은 노을 (Live) by someone else) is not.
      return title && artist ? AudioVerdict.unsure : AudioVerdict.wrong;
    }
    if (sameTitle && sameArtist && fit == LengthFit.same) return AudioVerdict.match;
    // ① the search's first, the title or the artist in another language.
    if (top && (_otherScript(ta, tb) || _otherScript(aa, ab))) return AudioVerdict.unsure;
    // ② a similar title or artist and a similar length; the length unknown, both.
    if (fit == LengthFit.unknown) return title && artist ? AudioVerdict.unsure : AudioVerdict.wrong;
    return title || artist ? AudioVerdict.unsure : AudioVerdict.wrong;
  }

  /// The recording asked for ([asked]) is what plays ([played]): the same artist, album and length
  /// (names are not compared: Apple Music calls 하루하루 "Haru Haru" in one place and "하루하루" in
  /// another).
  static bool sameRecording(TrackKey asked, TrackKey played) {
    if (!sameName(_artist(asked.artist), _artist(played.artist))) return false;
    final x = TrackNormalizer.normalize(asked.album ?? ''), y = TrackNormalizer.normalize(played.album ?? '');
    if (x.isNotEmpty && y.isNotEmpty && !sameName(x, y)) return false;
    final fit = length(asked.duration, played.duration);
    if (fit == LengthFit.same) return true;
    // No length on one side: the name tells.
    return fit == LengthFit.unknown && sameName(TrackNormalizer.normalize(asked.title), TrackNormalizer.normalize(played.title));
  }

  /// The lyrics' length to judge by: [kept] (LRCLIB's, or the song's) unless the lyrics run past
  /// it (a music app's length kept by mistake): then it is not known.
  static double? lyricsLengthOf(double? kept, double? lyricsEnd) =>
      kept != null && lyricsEnd != null && kept < lyricsEnd - endSlack ? null : kept;

  /// The same recording as one confirmed before ([known]): names and length within [sameSeconds].
  static bool sameAsKnown(TrackKey known, TrackKey audio) {
    if (!_sameVersion(known.title, audio.title)) return false;
    if (_artist(known.artist) != _artist(audio.artist) && !sameName(_artist(known.artist), _artist(audio.artist))) return false;
    final fit = length(known.duration, audio.duration);
    final names = sameName(TrackNormalizer.normalize(known.title), TrackNormalizer.normalize(audio.title));
    return (names && (fit == LengthFit.same || fit == LengthFit.unknown)) || sameRecording(known, audio);
  }

  /// "4:16"
  static String clock(double? seconds) {
    if (seconds == null || seconds <= 0) return '—';
    final s = seconds.round();
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }
}
