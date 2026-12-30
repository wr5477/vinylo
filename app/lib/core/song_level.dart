import 'dart:math';

import 'dictionary.dart';
import 'en_grammar.dart';
import 'es_dictionary.dart';
import 'grammar.dart';
import 'japanese.dart';
import 'ko_grammar.dart';
import 'quiz.dart';

/// How hard a song is, Lv.1 (easy) to Lv.30 (레벨제도 구체화, Jun 2026-12-29). No AI: the levels of the
/// different words and grammar cards of its lyrics, and how many different words it has, spread over
/// the thirty levels ([_spread]). The same lyrics always give the same level.
///
/// The app and tools/song_levels (the levels of the suggested songs) both use this.
class SongLevels {
  /// Raise when the rules or the word levels change, so that kept levels are worked out again.
  static const version = 3;

  /// Part of the sorted levels the difficulty is the mean of: the hard end, without the very
  /// hardest, which are mostly odd spellings and rare forms (나라구, one-horse).
  static const _from = 0.80, _to = 0.95;

  /// How many different words a usual song has; twice as many is [_perDouble] levels more.
  static const _usual = {'en': 100, 'ko': 75, 'es': 100, 'ja': 75};
  static const _perDouble = 3;

  /// From a song's difficulty on the scale of the word cards to its level. Most songs are close to
  /// each other there (65% of 661 English ones within Lv.7-12, none above 26), which leaves nothing
  /// to climb; from the easy end on, the levels are drawn apart, more where the songs crowd (Jun,
  /// 2026-12-30). The easy levels stay, and the order of the songs never changes. Fitted to 661
  /// English and 612 Korean songs; Spanish and Japanese (161 and 200 songs) so that they spread like those.
  static const _spread = {
    'en': [(6, 6), (9, 11.5), (13, 18.5), (18, 25), (23, 30)],
    'ko': [(7, 7), (11, 13), (16, 20), (25, 30)],
    'es': [(0, 4), (3, 10.5), (7, 15), (10, 19), (16, 23), (24, 30)],
    'ja': [(4, 6), (7, 10.5), (11, 14.5), (14, 18.5), (16.5, 22.5), (22, 27), (26, 30)],
  };

  /// [difficulty] drawn apart by [_spread], not yet rounded.
  static double spread(double difficulty, String language) {
    final points = _spread[language]!;
    if (difficulty <= points.first.$1) return difficulty - points.first.$1 + points.first.$2;
    for (var i = 1; i < points.length; i++) {
      final (x0, y0) = points[i - 1];
      final (x1, y1) = points[i];
      if (difficulty <= x1) return y0 + (y1 - y0) * (difficulty - x0) / (x1 - x0);
    }
    return 30;
  }

  /// With fewer different words than this the level goes down with them, to Lv.1: there is little to
  /// learn, whatever the words are (Jun, 2026-12-30).
  static const _few = 25;

  /// The language of the song: 'en', 'ko', 'es' or 'ja'.
  final String language;

  /// The words of a line: how each is found in the dictionary, and its level (null: not known).
  final Iterable<(String, int?)> Function(String line) words;
  final GrammarFinder? grammar;
  const SongLevels({required this.language, required this.words, this.grammar});

  /// How hard these word and grammar levels are together, before [spread].
  static double difficulty(List<int> words, List<int> grammar, String language) {
    final all = [...words, ...grammar]..sort();
    final from = (_from * all.length).toInt(), to = max(from + 1, (_to * all.length).toInt());
    final hard = all.sublist(from, to);
    return hard.reduce((a, b) => a + b) / hard.length + _perDouble * log(words.length / _usual[language]!) / ln2;
  }

  /// The level for these word and grammar levels. Lv.0: nothing to learn in it.
  static int of(List<int> words, List<int> grammar, String language) {
    if (words.isEmpty) return 0;
    final level = spread(difficulty(words, grammar, language), language);
    return (level * min(1, words.length / _few)).round().clamp(1, 30);
  }

  static final _edge = RegExp(r"^[^\p{L}'’]+|[^\p{L}'’]+$", unicode: true);
  static final _hangul = RegExp('[가-힣]'), _latin = RegExp('[A-Za-zÀ-ÿ]'), _kana = RegExp('[ぁ-ゖァ-ヺ]'), _han = RegExp('[一-鿿]');
  static final _capital = RegExp('^[A-ZÀ-Þ]'), _space = RegExp(r'\s+');

  /// The words of [line] in Hangul, or with [latin] in Latin letters, with the text before each.
  static Iterable<(String, String)> _split(String line, {required bool latin}) sync* {
    final pieces = line.split(_space);
    for (final (i, piece) in pieces.indexed) {
      final w = piece.replaceAll(_edge, '');
      if (w.isEmpty || QuizBuilder.adLib(w)) continue;
      if (_hangul.hasMatch(w) == latin || latin && !_latin.hasMatch(w)) continue;
      yield (w, pieces.take(i).join(' '));
    }
  }

  /// With the app's own files, [read] by name (en_ko is assets/dict/en_ko.json.gz). Reads a lot: not on the
  /// main isolate.
  factory SongLevels.from(String language, List<int> Function(String name) read) {
    final levels = decodeDictionary(read('${language}_levels')).cast<String, num>();
    // Names are not words to learn. The dictionaries have only the well-known ones.
    bool name(DictCard? c, String w, String before, int? level) =>
        c != null && c.pos.contains('고유명사') || level != null && level >= 21 && before.isNotEmpty && _capital.hasMatch(w);
    switch (language) {
      case 'ko':
        final d = KoDict.fromJson(decodeDictionary(read('ko_en')));
        return SongLevels(
          language: 'ko',
          words: (line) sync* {
            for (final (w, before) in _split(line, latin: false)) {
              final c = d.card(w, before: before);
              if (c == null) {
                yield (w, null);
              } else if (!name(c, w, before, null)) {
                yield (c.headword, levels[c.headword]?.toInt());
              }
            }
          },
          grammar: KoGrammar.fromJson(decodeDictionary(read('ko_grammar')), d),
        );
      case 'es':
        final d = EsDict.fromJson(decodeDictionary(read('es_ko')));
        final map = {for (final e in levels.entries) e.key: e.value.toInt()};
        return SongLevels(
          language: 'es',
          words: (line) sync* {
            for (final (w, before) in _split(line, latin: true)) {
              final c = d.card(w);
              final level = c == null ? null : d.levelIn(map, c.headword) ?? d.levelIn(map, w);
              if (!name(c, w, before, level)) yield ((c?.headword ?? w).toLowerCase(), level);
            }
          },
        );
      case 'ja':
        final d = JaDict.fromJson(decodeDictionary(read('ja_ko')), JaMorph.fromJson(decodeDictionary(read('ja_morph'))));
        return SongLevels(
          language: 'ja',
          words: (line) sync* {
            for (final w in d.line(line).words) {
              if (w.kind == 'p' || !_kana.hasMatch(w.surface) && !_han.hasMatch(w.surface) || QuizBuilder.adLib(w.surface)) continue;
              final c = d.wordCard(line, w.start);
              yield (c?.headword ?? w.surface, c == null ? null : levels[c.headword]?.toInt());
            }
          },
        );
      default:
        final d = EnDict(decodeDictionary(read('en_ko')));
        return SongLevels(
          language: 'en',
          words: (line) sync* {
            for (final (w, before) in _split(line, latin: true)) {
              final c = d.card(w);
              final level = c == null ? null : (levels[c.headword.toLowerCase()] ?? levels[w.toLowerCase().replaceAll('’', "'").replaceAll(RegExp("[^a-z']"), '')])?.toInt();
              if (!name(c, w, before, level)) yield ((c?.headword ?? w).toLowerCase(), level);
            }
          },
          grammar: EnGrammar.fromJson(decodeDictionary(read('en_grammar_ko')), d),
        );
    }
  }

  /// The files [SongLevels.from] reads.
  static List<String> files(String language) => ['${language}_levels', ...switch (language) {
        'ko' => ['ko_en', 'ko_grammar'],
        'es' => ['es_ko'],
        'ja' => ['ja_ko', 'ja_morph'],
        _ => ['en_ko', 'en_grammar_ko'],
      }];

  // ── Which language ──

  /// The commonest words of English and of Spanish that the other does not have: they tell the
  /// lines of a song that mixes the two, and a text with few of either is in another language.
  static const _english = {
    'the', 'you', 'and', 'i', 'to', 'my', "i'm", 'it', 'of', 'is', 'on', 'that', "it's", 'your', 'in', 'for', 'with', 'be', 'all', 'this', 'just', 'we',
    'so', 'as', 'not', "don't", 'do', 'what', 'when', 'love', 'like', 'up', 'out', 'got', 'get', 'know', 'can', "can't", 'are', "you're", 'was', 'but', 'if', 'now',
    'she', 'her', 'his', 'him', 'they', 'at', 'have', 'go', 'one', 'down', 'let', 'how', 'why', 'want', 'wanna', 'gonna', 'never', 'where', 'from', "i'll", "let's",
  };
  static const _spanish = {
    'que', 'el', 'los', 'las', 'y', 'es', 'yo', 'tú', 'tu', 'una', 'un', 'con', 'mi', 'por', 'para', 'pa', 'pero', 'como', 'te', 'se', 'lo', 'de', 'en', 'si', 'sí',
    'ya', 'más', 'muy', 'eres', 'está', 'estoy', 'soy', 'cuando', 'porque', 'todo', 'nada', 'esta', 'este', 'le', 'del', 'al', 'su', 'qué', 'hay', 'tengo', 'quiero', 'amor',
  };

  /// Of French, Italian, Portuguese and German, which share some with Spanish or English.
  static const _others = {
    'je', 'et', 'est', 'pas', 'les', 'des', 'une', 'moi', 'toi', 'vous', 'nous', 'dans', 'pour', 'avec', "c'est", "j'ai", 'che', 'non', 'il', 'sono', 'della', 'di', 'così', 'più',
    'mio', 'não', 'você', 'eu', 'meu', 'minha', 'uma', 'com', 'pra', 'ich', 'und', 'nicht', 'das', 'der', 'ist', 'wir', 'mich', 'dich', 'ein',
  };
  static final _spanishLetters = RegExp('[ñ¿¡áíóú]');

  /// The language of each line: 'ko', 'ja', 'en', 'es', or 'other'. A Latin line that does not tell goes
  /// with the last one that did.
  static List<String?> _lineLanguages(List<String> lines) {
    final found = <String?>[];
    var hits = 0, latin = 0;
    for (final line in lines) {
      final words = [for (final (w, _) in _split(line, latin: true)) w.toLowerCase().replaceAll('’', "'")];
      if (_kana.hasMatch(line)) {
        found.add('ja');
      } else if (_hangul.hasMatch(line)) {
        found.add('ko');
      } else if (words.isEmpty) {
        found.add(_han.hasMatch(line) ? 'han' : null);
      } else {
        final en = words.where((w) => _english.contains(w) || w.endsWith("in'") || w.endsWith("n't")).length;
        final es = words.where((w) => _spanish.contains(w)).length + (_spanishLetters.hasMatch(line.toLowerCase()) ? 1 : 0);
        final other = words.where(_others.contains).length;
        latin += words.length;
        final most = max(en, max(es, other));
        final tells = most * 5 >= words.length;
        hits += en + es;
        found.add(!tells ? 'latin' : other == most && other > en && other > es ? 'other' : es > en ? 'es' : en > es ? 'en' : 'latin');
      }
    }
    // a line of Chinese characters alone is Japanese next to Japanese ones
    final japanese = found.contains('ja');
    for (final (i, l) in found.indexed) {
      if (l == 'han') found[i] = japanese ? 'ja' : 'other';
    }
    // Korean or Japanese written in Latin letters, or a language not known here
    if (hits * 5 < latin && !found.contains('ko')) return [for (final l in found) l == 'en' || l == 'es' || l == 'latin' ? 'other' : l];
    var last = found.firstWhere((l) => l == 'en' || l == 'es' || l == 'other', orElse: () => 'en')!;
    for (final (i, l) in found.indexed) {
      if (l == 'en' || l == 'es' || l == 'other') last = l!;
      if (l == 'latin') found[i] = last;
    }
    return found;
  }

  static List<String> _different(Iterable<String> lines) => {for (final l in lines) if (l.trim().isNotEmpty) l.trim()}.toList();

  /// The language a song is learned for by a reader of [target]: of those that are not the reader's
  /// own, the one with the most words. A K-pop song is an English one to a Korean and a Korean one to
  /// an American, and Cayendo is a Spanish one with some English (Jun, 2026-12-30). [target] itself when all of the
  /// song is in it; null without lyrics, and for a language without levels.
  static String? languageFor(List<String> lines, String target) {
    final different = _different(lines), languages = _lineLanguages(different);
    final words = <String, double>{};
    void add(String l, num n) => words[l] = (words[l] ?? 0) + n;
    for (final (i, line) in different.indexed) {
      final l = languages[i];
      if (l == null) continue;
      if (l == 'ja' || _han.hasMatch(line)) {
        add(l, _letters.allMatches(line).length / 3);
        continue;
      }
      final hangul = _split(line, latin: false).length, latin = _split(line, latin: true).length;
      if (hangul > 0) add('ko', target == 'ko' ? hangul : hangul * 2); // to others K-pop is for its Korean
      // the English in a Korean line
      if (latin > 0) add(l == 'ko' ? 'en' : l, latin);
    }
    final all = words.values.fold(0.0, (a, b) => a + b);
    if (all == 0) return null;
    final own = words.remove(target) ?? 0;
    // a few words like Spanish or French in an English song
    words.removeWhere((l, n) => (l == 'es' || l == 'other') && n < all * 0.2);
    if (words.isEmpty) return target;
    final main = words.entries.reduce((a, b) => b.value > a.value ? b : a);
    if (main.key != 'other') return main.key;
    return own > all * 0.7 ? target : null;
  }

  static final _letters = RegExp('[ぁ-ゖァ-ヺー一-鿿]');

  /// The level of a song with these [lines] by its words in [language]; null when they cannot be read.
  int? measure(Iterable<String> lines) {
    final different = _different(lines), languages = _lineLanguages(different);
    final found = <String, int>{}, cards = <String, int>{};
    var read = 0, unknown = 0;
    for (final (i, line) in different.indexed) {
      final l = languages[i];
      if (l != language && !(l == 'ko' && language == 'en')) continue;
      for (final (word, level) in words(line)) {
        read++;
        if (level == null) {
          unknown++;
        } else {
          found[word] = level;
        }
      }
      if (grammar != null && (language == 'ko' ? _hangul : _latin).hasMatch(line)) {
        for (final h in grammar!.find(line)) {
          cards[h.card.id] = h.card.level;
        }
      }
    }
    // Another language, or words run together: a level would only be a guess.
    if (read > 0 && unknown / read > 0.35) return null;
    return of([...found.values], [...cards.values], language);
  }
}

/// A song's level next to the learner's (Jun, 2026-12-29).
enum SongFit {
  light('가벼워요'),
  right('딱 맞아요'),
  stretch('도전'),
  hard('아직 어려워요');

  final String label;
  const SongFit(this.label);

  static SongFit of(int song, int mine) => switch (song - mine) {
        <= -4 => light,
        <= 2 => right,
        <= 6 => stretch,
        _ => hard,
      };

  /// The learner's level after conquering songs of these levels, oldest first. Songs too easy for the
  /// level of the moment do not count; it takes one song a level, two from Lv.10, three from Lv.20.
  static int reached(int mine, Iterable<int> conquered) {
    var songs = 0;
    for (final song in conquered) {
      if (mine >= 30) break;
      if (of(song, mine) == light || ++songs < mine ~/ 10 + 1) continue;
      mine++;
      songs = 0;
    }
    return mine;
  }

  /// Where songs that fit like this come in a list, the first 0.
  int get order => switch (this) { right => 0, light || stretch => 1, hard => 2 };
}
