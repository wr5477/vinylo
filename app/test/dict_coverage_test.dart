import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/en_spanish.dart';
import 'package:lyrics_translator/core/es_dictionary.dart';
import 'package:lyrics_translator/core/japanese.dart';
import 'package:lyrics_translator/core/quiz.dart';
import 'package:lyrics_translator/core/word_language.dart';

/// How many of the words in lyrics each word-card dictionary finds, looked up as the app does. Skipped unless
/// told where the lyrics are (they stay out of the repository):
///
///   flutter test test/dict_coverage_test.dart --dart-define=LYRICS=`dir`
///
/// `dir` holds en, es, ko and ja (any of them) as .jsonl from tools/dict/lyrics_fetch.py or as .txt, a line of
/// lyrics each. Prints the share found and writes `dir`/`lang`_missing.tsv, the commonest first. A word with a
/// capital inside a line that otherwise is not all capitals counts as a name (^ in the file), apart. Sounds (oh-oh,
/// la la) are left out, and so are the English words of a Spanish song, as the app tells them.
const _dir = String.fromEnvironment('LYRICS');

void main() {
  test('coverage', () {
    Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
    List<List<String>>? songs(String lang) {
      final txt = File('$_dir/$lang.txt'), jsonl = File('$_dir/$lang.jsonl');
      if (txt.existsSync()) return [for (final l in txt.readAsLinesSync()) [l]];
      if (!jsonl.existsSync()) return null;
      final seen = <String>{};
      return [
        for (final row in jsonl.readAsLinesSync())
          if (jsonDecode(row) case {'lyrics': final String t} when t.isNotEmpty && seen.add(t.toLowerCase().replaceAll(RegExp(r'[^\p{L}]', unicode: true), ''))) t.split('\n'),
      ];
    }

    void measure(String lang, String dict, bool Function(String word) has, {Iterable<(String, bool)> Function(String line)? words, bool Function(String word, String line, List<String> song)? other}) {
      final all = songs(lang);
      if (all == null) return;
      final missing = <String, int>{};
      var found = 0, total = 0, names = 0;
      for (final (song, line) in [for (final s in all) for (final l in s) (s, l)]) {
        // English lines of a Korean or Japanese song belong to another dictionary
        final parts = words?.call(line) ??
            line.trim().split(RegExp(r'\s+')).indexed.map((x) {
              final w = lang == 'ko' ? x.$2.replaceAll(RegExp('[^가-힣]'), '') : x.$2.replaceAll(RegExp(r"^[^\p{L}'’]+|[^\p{L}'’]+$", unicode: true), '');
              final name = lang != 'ko' && x.$1 > 0 && w.isNotEmpty && w[0] != w[0].toLowerCase() && !RegExp(r"^I(['’]|$)").hasMatch(w) && line != line.toUpperCase();
              final ok = w.isEmpty || has(w);
              if (name && !ok) return ('^$w', false);
              return (w, ok);
            });
        for (final (w, ok) in parts) {
          if (!RegExp(r'\p{L}', unicode: true).hasMatch(w)) continue;
          if (!ok && (QuizBuilder.adLib(w) || (other?.call(w, line, song) ?? false))) continue;
          if (w.startsWith('^')) names++;
          if (!w.startsWith('^')) total++;
          if (ok) {
            found++;
          } else {
            missing[w.toLowerCase()] = (missing[w.toLowerCase()] ?? 0) + 1;
          }
        }
      }
      final list = missing.entries.toList()..sort((a, b) => b.value - a.value);
      File('$_dir/${dict}_missing.tsv').writeAsStringSync([for (final e in list) '${e.key}\t${e.value}'].join('\n'));
      // ignore: avoid_print
      print('$dict: ${(100 * found / total).toStringAsFixed(2)}% of $total words found (and $names names not counted)');
    }

    final en = EnDict(read('en_ko'));
    measure('en', 'en_ko', (w) => en.card(w) != null);
    final enSpanish = enDictInSpanish(read('en_ko'), read('en_es'));
    measure('en', 'en_es', (w) => enSpanish.card(w) != null);
    final guess = WordLanguage.fromJson(read('es_en_words'));
    bool english(String w, String line, List<String> song) => guess.word(w.replaceAll('^', ''), line: line, song: guess.song(song), around: song) == 'en';
    if (songs('es') case final all? when all.first.length > 1) {
      // ignore: avoid_print
      print('es: ${all.where((s) => guess.song(s) == 'es').length} of ${all.length} songs are read as Spanish');
    }
    final es = EsDict.fromJson(read('es_ko'));
    measure('es', 'es_ko', es.has, other: english);
    final esEnglish = EsDict.fromJson(read('es_ko'), english: read('es_en'));
    measure('es', 'es_en', esEnglish.has, other: english);
    final ko = KoDict.fromJson(read('ko_en'));
    measure('ko', 'ko_en', (w) => ko.card(w) != null);
    final ja = JaDict.fromJson(read('ja_ko'), JaMorph.fromJson(read('ja_morph')));
    measure('ja', 'ja_ko', (_) => true, words: (line) {
      final l = ja.line(line);
      return [for (final w in l.words) if (RegExp(r'[ぁ-ゖァ-ヺ㐀-鿿々]').hasMatch(w.surface)) (w.surface, ja.knows(w, l))];
    });
  }, skip: _dir.isEmpty ? 'no lyrics given' : null, timeout: const Timeout(Duration(minutes: 30)));
}
