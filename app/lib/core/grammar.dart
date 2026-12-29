/// Grammar cards (QA #129): what the grammar of a lyric line is, found by rules, never by an AI. What every
/// language shares: the card, what a finder gives, and which cards of a line are shown first.
/// Korean: ko_grammar.dart.
library;

/// One grammar point: -잖아 · you know. Its texts are in the reader's language, [title] and [example] in the song's.
class GrammarCard {
  /// Unique within its language: you_know.
  final String id;
  final String title;

  /// Lv.1 to 30, on the same scale as the words.
  final int level;

  /// Too common for a card under the line (은/는): only a row of the word card.
  final bool quiet;

  /// The meaning in a word or two.
  final String meaning;

  /// One or two short sentences.
  final String note;
  final String example;

  /// The [example] in the reader's language.
  final String translation;

  /// How it is put on a word: when, and examples: (other vowels: add 어, 먹다 → 먹어). May be empty.
  final List<(String, String)> forms;

  const GrammarCard({this.quiet = false, this.forms = const [], required this.id, required this.title, required this.level, required this.meaning, required this.note, required this.example, required this.translation});

  static GrammarCard fromJson(Map<String, dynamic> j) => GrammarCard(
        id: j['id'] as String,
        title: j['title'] as String,
        level: (j['level'] as num).toInt(),
        meaning: j['meaning'] as String,
        note: j['note'] as String,
        example: j['example'] as String,
        translation: j['translation'] as String,
        quiet: j['quiet'] == true,
        forms: [for (final f in (j['forms'] as List?) ?? const []) ('${(f as List)[0]}', '${f[1]}')],
      );

  Map<String, dynamic> toJson() =>
      {
        'id': id, 'title': title, 'level': level, 'meaning': meaning, 'note': note, 'example': example, 'translation': translation,
        if (quiet) 'quiet': true,
        if (forms.isNotEmpty) 'forms': [for (final (at, examples) in forms) [at, examples]],
      };
}

/// A card found in a line, and where: the line's text from [start] to [end], when the rule can tell.
class GrammarHit {
  final GrammarCard card;
  final int? start, end;
  const GrammarHit(this.card, {this.start, this.end});

  /// The words of [line] the card is about: 알잖아.
  String? words(String line) => start == null || end == null ? null : line.substring(start!, end!);
}

/// A part of a word with grammar of its own, a row of the word card: 네 of 오랜만이네. [meaning] is what
/// it says in the word, [card] what opens from it and is kept by its star.
class GrammarPiece {
  final GrammarCard card;
  final String meaning;

  /// How it went onto this very word, and why: (어긋나 + 아 → 어긋나, The two ㅏ merge into one.)
  final (String, String)? how;
  const GrammarPiece(this.card, this.meaning, {this.how});
}

abstract interface class GrammarFinder {
  /// The language of the lines, which with a card's id names the card: ko.
  String get language;

  /// The cards of a [line], one hit each, the quiet ones left out. Its [translation] and the line
  /// [before] it help to tell words apart; both may be missing.
  List<GrammarHit> find(String line, {String? translation, String? before});

  /// Every card it knows, for the wrong choices of a quiz question.
  List<GrammarCard> get allCards;
}

/// The hits in the order they are shown, the easiest first, and how many of them at first: [max]
/// at most, the rest come under "more".
({List<GrammarHit> hits, int first}) orderGrammar(List<GrammarHit> hits, {int max = 2}) {
  final at = {for (final (i, h) in hits.indexed) h: i};
  final sorted = [...hits]..sort((a, b) => a.card.level != b.card.level ? a.card.level - b.card.level : at[a]! - at[b]!);
  return (hits: sorted, first: sorted.length < max ? sorted.length : max);
}
