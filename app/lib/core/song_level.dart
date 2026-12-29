import 'dart:math';

import 'dictionary.dart';
import 'en_grammar.dart';
import 'grammar.dart';
import 'ko_grammar.dart';
import 'quiz.dart';

/// How hard a song is, Lv.1 (easy) to Lv.30 (레벨제도 구체화, Jun 2026-12-29). No AI: the levels of the
/// different words and grammar cards of its lyrics, and how many different words it has, spread over
/// the thirty levels ([_spread]). The same lyrics always give the same level.
///
/// The app and tools/song_levels (the levels of the suggested songs) both use this.
class SongLevels {
  /// Raise when the rules or the word levels change, so that kept levels are worked out again.
  static const version = 2;

  /// Part of the sorted levels the difficulty is the mean of: the hard end, without the very
  /// hardest, which are mostly odd spellings and rare forms (나라구, one-horse).
  static const _from = 0.80, _to = 0.95;

  /// How many different words a usual song has; twice as many is [_perDouble] levels more.
  static const _usual = {'en': 100, 'ko': 75};
  static const _perDouble = 3;

  /// From a song's difficulty on the scale of the word cards to its level. Most songs are close to
  /// each other there (65% of 661 English ones within Lv.7-12, none above 26), which leaves nothing
  /// to climb; from the easy end on, the levels are drawn apart, more where the songs crowd (Jun,
  /// 2026-12-30). The easy levels stay, and the order of the songs never changes. Fitted to 661
  /// English and 612 Korean songs.
  static const _spread = {
    'en': [(6, 6), (9, 11.5), (13, 18.5), (18, 25), (23, 30)],
    'ko': [(7, 7), (11, 13), (16, 20), (25, 30)],
  };

  /// [difficulty] drawn apart by [_spread], not yet rounded.
  static double spread(double difficulty, String language) {
    final points = _spread[language]!;
    if (difficulty <= points.first.$1) return difficulty;
    for (var i = 1; i < points.length; i++) {
      final (x0, y0) = points[i - 1];
      final (x1, y1) = points[i];
      if (difficulty <= x1) return y0 + (y1 - y0) * (difficulty - x0) / (x1 - x0);
    }
    return 30;
  }

  /// With fewer different words than this in the language learned, a song has no level.
  static const fewest = 25;

  /// The language of the song: 'en' or 'ko'.
  final String language;
  final DictCard? Function(String word, String before) card;
  final int? Function(String headword, String word) level;
  final GrammarFinder? grammar;
  const SongLevels({required this.language, required this.card, required this.level, this.grammar});

  /// The level for these word and grammar levels; null when the song has too few words.
  static int? of(List<int> words, List<int> grammar, String language) {
    if (words.length < fewest) return null;
    final all = [...words, ...grammar]..sort();
    final from = (_from * all.length).toInt(), to = max(from + 1, (_to * all.length).toInt());
    final hard = all.sublist(from, to);
    final base = hard.reduce((a, b) => a + b) / hard.length;
    return spread(base + _perDouble * log(words.length / _usual[language]!) / ln2, language).round().clamp(1, 30);
  }

  static final _edge = RegExp(r"^[^\p{L}'’]+|[^\p{L}'’]+$", unicode: true);
  static final _hangul = RegExp('[가-힣]'), _latin = RegExp('[A-Za-z]'), _kana = RegExp('[ぁ-ゖァ-ヺ]');
  static final _capital = RegExp('^[A-Z]'), _space = RegExp(r'\s+');

  /// The commonest English words: a Latin text with few of them is in another language.
  static const _common = {'the', 'you', 'and', 'i', 'to', 'my', "i'm", 'it', 'of', 'is', 'on', 'that', "it's", 'your'};

  /// With the app's own files, [read] by name (en_ko is assets/dict/en_ko.json.gz). Reads a lot: not on the
  /// main isolate.
  factory SongLevels.from(String language, List<int> Function(String name) read) {
    final levels = decodeDictionary(read('${language}_levels')).cast<String, num>();
    if (language == 'ko') {
      final d = KoDict.fromJson(decodeDictionary(read('ko_en')));
      return SongLevels(
        language: 'ko',
        card: (w, before) => d.card(w, before: before),
        level: (head, _) => levels[head]?.toInt(),
        grammar: KoGrammar.fromJson(decodeDictionary(read('ko_grammar')), d),
      );
    }
    final d = EnDict(decodeDictionary(read('en_ko')));
    return SongLevels(
      language: 'en',
      card: (w, _) => d.card(w),
      level: (head, w) => (levels[head.toLowerCase()] ?? levels[w.toLowerCase().replaceAll('’', "'").replaceAll(RegExp("[^a-z']"), '')])?.toInt(),
      grammar: EnGrammar.fromJson(decodeDictionary(read('en_grammar_ko')), d),
    );
  }

  /// The files [SongLevels.from] reads.
  static List<String> files(String language) => ['${language}_levels', if (language == 'ko') ...['ko_en', 'ko_grammar'] else ...['en_ko', 'en_grammar_ko']];

  /// Which language of a song its reader learns: Korean readers its English, others its Korean.
  /// Null for a song in neither, or with nothing of it to learn.
  static String? languageFor(List<String> lines, String target) {
    if (lines.where(_kana.hasMatch).length * 4 >= max(1, lines.length)) return null;
    if (target != 'ko') return lines.any(_hangul.hasMatch) ? 'ko' : null;
    final words = [
      for (final l in lines)
        for (final w in l.toLowerCase().replaceAll('’', "'").split(_space))
          if (w.replaceAll(_edge, '') case final b when _latin.hasMatch(b) && !_hangul.hasMatch(b) && !QuizBuilder.adLib(b)) b,
    ];
    return words.isNotEmpty && words.where(_common.contains).length / words.length > 0.06 ? 'en' : null;
  }

  /// The level of a song with these [lines].
  int? measure(Iterable<String> lines) {
    final korean = language == 'ko';
    final words = <String, int>{}, cards = <String, int>{};
    var read = 0, unknown = 0;
    for (final line in {for (final l in lines) if (l.trim().isNotEmpty) l.trim()}) {
      final pieces = line.split(_space);
      for (final (i, piece) in pieces.indexed) {
        final w = piece.replaceAll(_edge, '');
        if (w.isEmpty || QuizBuilder.adLib(w)) continue;
        if (_hangul.hasMatch(w) != korean || !korean && !_latin.hasMatch(w)) continue;
        read++;
        final c = card(w, pieces.take(i).join(' '));
        final lv = c == null ? null : level(c.headword, w);
        if (c == null || lv == null) {
          unknown++;
          continue;
        }
        // Names are not words to learn. The dictionary has only the well-known ones.
        if (c.pos.contains('고유명사') || !korean && i > 0 && lv >= 21 && _capital.hasMatch(w)) continue;
        words[c.headword.toLowerCase()] = lv;
      }
      if (grammar != null && (korean ? _hangul : _latin).hasMatch(line)) {
        for (final h in grammar!.find(line)) {
          cards[h.card.id] = h.card.level;
        }
      }
    }
    // Another language, or words run together: a level would only be a guess.
    if (read == 0 || unknown / read > 0.12) return null;
    return of([...words.values], [...cards.values], language);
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
