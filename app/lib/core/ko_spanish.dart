/// The Korean cards in Spanish (QA #129): the words, endings and idioms of ko_en.json.gz with the meanings of
/// ko_es.json.gz, which has a Spanish one for each English one, paired by place.
library;

import 'dictionary.dart';
import 'spanish_match.dart';

/// [english] is ko_en.json.gz, [spanish] ko_es.json.gz; see tools/dict/ko_es/build_ko_es_dict.py.
KoDict koDictInSpanish(Map<String, dynamic> english, Map<String, dynamic> spanish) =>
    koDictWithMeanings(english, spanish, phrase: 'expresión', meaningIn: _meaningIn);

/// The Korean cards with other meanings: [spanish], or those of another language in the same shape (ko_japanese.dart).
KoDict koDictWithMeanings(Map<String, dynamic> english, Map<String, dynamic> spanish,
    {required String phrase, required bool Function(String meaning, String translation) meaningIn}) {
  /// "2amar|=//hora" -> [[amar, amar], [hora]]: "=" repeats the meaning before it.
  List<List<String>> read(String s) => [
        for (final g in s.substring(1).split('//'))
          g.split('|').fold(<String>[], (out, m) => out..add(m == '=' ? out.last : m)),
      ];
  final words = spanish['e'] as Map<String, dynamic>, idioms = spanish['i'] as Map<String, dynamic>, extra = spanish['x'] as Map<String, dynamic>;
  final entries = <String, dynamic>{};
  // (걸다, risk) -> arriesgar, for the pairs below, which name a verb's sense by its meaning
  final sense = <(String, String), String>{for (final MapEntry(:key, :value) in extra.entries) (key.split('#').first, key.substring(key.indexOf('#') + 1)): read(value as String).first.first};
  final paired = {
    for (final rows in (english['co'] as Map<String, dynamic>).values)
      for (final r in rows as List) r[1] as String,
  };
  for (final MapEntry(key: w, value: hs) in (english['e'] as Map<String, dynamic>).entries) {
    final s = words[w];
    if (s is! String) continue;
    final groups = read(s);
    entries[w] = [
      for (final (i, h) in (hs as List).indexed) [h[0], h[1], groups[i].toSet().toList()],
    ];
    if (!paired.contains(w)) continue;
    for (final (i, h) in hs.indexed) {
      for (final (j, m) in (h[2] as List).indexed) {
        sense.putIfAbsent((w, m as String), () => groups[i][j]);
      }
    }
  }
  return KoDict.fromJson(
    {
      ...english,
      'e': entries,
      'ki': {
        for (final k in (english['ki'] as Map<String, dynamic>).keys)
          if (idioms[k] case final String s) k: read(s).first.toSet().toList(),
      },
      'co': {
        for (final MapEntry(key: noun, value: rows) in (english['co'] as Map<String, dynamic>).entries)
          noun: [
            for (final r in rows as List) [r[0], r[1], sense[(r[1] as String, r[2] as String)] ?? '', '', r[4]],
          ],
      },
    },
    phrase: phrase,
    meaningIn: meaningIn,
  );
}

/// [spanishMeaningIn], but not by a small word alone: "yo" or "en" in the line says nothing of which word was sung.
bool _meaningIn(String meaning, String translation) => meaning
    .replaceAll(RegExp(r'\([^)]*\)'), ' ')
    .split(',')
    .any((p) => p.toLowerCase().split(RegExp(r'[^\p{L}]+', unicode: true)).any((w) => w.isNotEmpty && !_small.contains(w)) && spanishMeaningIn(p, translation));

const _small = {
  'a', 'al', 'de', 'del', 'en', 'con', 'por', 'para', 'y', 'e', 'o', 'u', 'que', 'el', 'la', 'los', 'las', 'lo', 'un', 'una', 'uno', 'unos', 'unas', //
  'yo', 'tú', 'él', 'ella', 'nosotros', 'ustedes', 'ellos', 'ellas', 'usted', 'me', 'te', 'se', 'nos', 'le', 'les', 'mi', 'tu', 'su', 'mis', 'tus', 'sus',
  'mío', 'tuyo', 'suyo', 'ser', 'estar', 'haber', 'ir', 'no', 'sí', 'si', 'como', 'algo', 'alguien',
};
