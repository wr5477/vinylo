import 'dart:convert';
import 'dart:io';

import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/es_dictionary.dart';
import 'package:lyrics_translator/core/japanese.dart';
import 'package:lyrics_translator/core/word_language.dart';

/// Writes down how the app reads every line of a lot of lyrics: its words, their cards and its phrases, for
/// tools/dict/lyrics_check.py to count and to pick lines from. The lyrics stay out of the
/// repository:
///
///   dart compile exe tool/dict_lines.dart -o /tmp/dict_lines && /tmp/dict_lines `dir`      (in app/)
///
/// `dir` holds es.jsonl and ja.jsonl as `lyrics_check.py songs` makes them; written beside them: es_read.jsonl
/// and ja_read.jsonl, a song a line: {"id", "lang", "lines": [[text, words, phrases], …]}. A word is
/// [as written, start, looked up as, headword or null, language (es) or kind (ja), its form], a phrase [text, first word, last word].
void main(List<String> args) {
  final dir = args.first;
  Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
  void songs(String lang, Map<String, dynamic> Function(List<String> lines) of) {
    final f = File('$dir/$lang.jsonl');
    if (!f.existsSync()) return;
    final out = File('$dir/${lang}_read.jsonl').openSync(mode: FileMode.write);
    for (final row in f.readAsLinesSync()) {
      final j = jsonDecode(row) as Map<String, dynamic>;
      out.writeStringSync('${jsonEncode({'id': j['id'], ...of((j['lyrics'] as String).split('\n'))})}\n');
    }
    out.closeSync();
  }

  final guess = WordLanguage.fromJson(read('es_en_words'));
  final es = EsDict.fromJson(read('es_ko'));
  final edge = RegExp(r"^[^\p{L}'’]+|[^\p{L}'’]+$", unicode: true), letter = RegExp(r'\p{L}', unicode: true), space = RegExp(r'\s+');
  songs('es', (song) {
    final whole = guess.song(song);
    final seen = <String>{};
    return {
      'lang': whole,
      'lines': [
        for (final line in song)
          if (line.trim().isNotEmpty && seen.add(line.trim().toLowerCase()))
            () {
              final words = line.trim().split(space);
              final phrases = <String, List<Object>>{};
              final cards = [
                for (final (i, w) in words.indexed)
                  () {
                    final bare = w.replaceAll(edge, '');
                    if (!letter.hasMatch(bare)) return [w, i, '', '', '', ''];
                    final lang = guess.word(bare, line: line, song: whole, around: song);
                    final r = es.read(bare, before: words.take(i).join(' ')).firstOrNull;
                    if (lang == 'es') {
                      if (es.phraseAt(words, i) case (final p, final at)) phrases['$p ${at.first}'] = [p, at.first, at.last];
                    }
                    return [bare, i, EsDict.token(bare), r?.headword, lang, r?.form ?? ''];
                  }(),
              ];
              return [line.trim(), cards, phrases.values.toList()];
            }(),
      ],
    };
  });

  final ja = JaDict.fromJson(read('ja_ko'), JaMorph.fromJson(read('ja_morph')));
  songs('ja', (song) {
    final seen = <String>{};
    return {
      'lang': 'ja',
      'lines': [
        for (final line in song)
          if (isJapaneseLine(line, song) && seen.add(line.trim()))
            () {
              final l = ja.line(line);
              return [
                line,
                [
                  for (final w in l.words)
                    () {
                      final c = ja.wordCard(line, w.start);
                      return [w.surface, w.start, w.base, c?.headword ?? (ja.knows(w, l) ? '' : null), w.kind, w.forms.join('·'), c?.reading ?? ''];
                    }(),
                ],
                [
                  for (final (p, first, last) in l.phrases)
                    [p.text, l.words.indexWhere((w) => w.last >= first), l.words.lastIndexWhere((w) => w.first <= last)],
                ],
                [
                  for (final t in l.tokens) [t.surface, t.base, t.pos, t.detail],
                ],
              ];
            }(),
      ],
    };
  });
}
