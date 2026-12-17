/// Splits a line's 발음 into one piece per word, so each word can carry its own sound (Apple
/// Music style). The reading comes from the translation engine as one string for the whole line,
/// written with the same spaces as the line in almost every case (97% of lines in the test
/// library); when the counts don't match ("I want you" → "아이 원츄"), there is no safe pairing
/// and the caller shows the whole-line reading instead.
library;

/// One word of a lyric line and its reading ('' for a token that is only punctuation).
typedef WordReading = ({String word, String reading});

final _space = RegExp(r'\s+');
final _letter = RegExp(r'[\p{L}\p{N}]', unicode: true);

/// The words of [line] each paired with its part of [reading], or null when they don't line up.
List<WordReading>? splitReading(String line, String reading) {
  final words = line.trim().split(_space).where((w) => w.isNotEmpty).toList();
  final sounds = reading.trim().split(_space).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty || sounds.isEmpty) return null;
  if (words.length == sounds.length) {
    return [for (var i = 0; i < words.length; i++) (word: words[i], reading: sounds[i])];
  }
  // A stray dash or bracket on one side only: pair the real words, give the rest no reading.
  final spoken = sounds.where(_letter.hasMatch).toList();
  if (words.where(_letter.hasMatch).length != spoken.length) return null;
  var j = 0;
  return [for (final w in words) (word: w, reading: _letter.hasMatch(w) ? spoken[j++] : '')];
}

