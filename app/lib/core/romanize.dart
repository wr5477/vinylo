/// Hangul → Latin letters by table (Revised Romanization), with no AI and no network: to see that
/// 하루하루 is "Haru Haru" and 빅뱅 "BIGBANG" (docs/audio_matching.md §1).
class Romanize {
  static const _initials = ['g', 'kk', 'n', 'd', 'tt', 'r', 'm', 'b', 'pp', 's', 'ss', '', 'j', 'jj', 'ch', 'k', 't', 'p', 'h'];
  static const _vowels = [
    'a', 'ae', 'ya', 'yae', 'eo', 'e', 'yeo', 'ye', 'o', 'wa', 'wae', 'oe', 'yo', 'u', 'wo', 'we', 'wi', 'yu', 'eu', 'ui', 'i', //
  ];
  static const _finals = [
    '', 'k', 'k', 'k', 'n', 'n', 'n', 't', 'l', 'k', 'm', 'l', 'l', 'l', 'p', 'l', 'm', 'p', 'p', 't', 't', 'ng', 't', 't', 'k', 't', 'p', 't', //
  ];

  /// [s] with each Hangul syllable written in Latin letters; anything else is kept.
  static String hangul(String s) {
    final b = StringBuffer();
    for (final r in s.runes) {
      final i = r - 0xAC00;
      if (i < 0 || i >= 11172) {
        b.writeCharCode(r);
        continue;
      }
      b
        ..write(_initials[i ~/ 588])
        ..write(_vowels[(i % 588) ~/ 28])
        ..write(_finals[i % 28]);
    }
    return b.toString();
  }

  /// How [s] sounds, loosely: Latin letters only, vowels dropped and consonants that people write
  /// either way folded (g/k, d/t, b/p, r/l, j/ch), so "하루하루" and "Haru Haru" give "hrhr", and
  /// "빅뱅" and "BIGBANG" give "bgbng". Empty when too short to tell (fewer than 3 consonants).
  static String soundKey(String s) {
    var t = hangul(s.toLowerCase()).replaceAll(RegExp('[^a-z]'), '');
    t = t
        .replaceAll('ch', 'j')
        .replaceAll('ng', 'N')
        .replaceAll(RegExp('[aeiouwy]'), '')
        .replaceAll('k', 'g')
        .replaceAll('t', 'd')
        .replaceAll('p', 'b')
        .replaceAll('l', 'r')
        .replaceAll('f', 'b');
    // Doubled letters (kk, ss, a double final) count once.
    t = t.replaceAllMapped(RegExp(r'(.)\1+'), (m) => m[1]!);
    return t.length < 3 ? '' : t;
  }

  /// [a] and [b] sound the same ([soundKey]).
  static bool sameSound(String a, String b) {
    final x = soundKey(a);
    return x.isNotEmpty && x == soundKey(b);
  }
}
