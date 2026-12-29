/// Grammar cards (QA #129): what the grammar of a lyric line is, found by rules, never by an AI. What every
/// language shares: the card, what a finder gives, and which cards of a line are shown first.
/// Korean: ko_grammar.dart.
library;

/// One grammar point: -잖아 · you know. Its texts are in the reader's language, [title] and [example] in the song's.
class GrammarCard {
  /// Unique within its language: you_know.
  final String id;
  final String title;

  /// Lv.1 to 30, on the same scale as the words. 0: too common for a card of its own (은/는).
  final int level;

  /// The meaning in a word or two.
  final String meaning;

  /// One or two short sentences.
  final String note;
  final String example;

  /// The [example] in the reader's language.
  final String translation;

  const GrammarCard({required this.id, required this.title, required this.level, required this.meaning, required this.note, required this.example, required this.translation});

  static GrammarCard fromJson(Map<String, dynamic> j) => GrammarCard(
        id: j['id'] as String,
        title: j['title'] as String,
        level: (j['level'] as num).toInt(),
        meaning: j['meaning'] as String,
        note: j['note'] as String,
        example: j['example'] as String,
        translation: j['translation'] as String,
      );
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
  const GrammarPiece(this.card, this.meaning);
}

abstract interface class GrammarFinder {
  /// The language of the lines, which with a card's id names the card: ko.
  String get language;

  /// The cards of a [line], one hit each, those of level 0 left out. Its [translation] and the line
  /// [before] it help to tell words apart; both may be missing.
  List<GrammarHit> find(String line, {String? translation, String? before});
}

/// How a card is kept among those the reader knows ([AppSettings.knownGrammar]): ko:you_know.
String grammarKey(String language, GrammarCard card) => '$language:${card.id}';

/// The hits in the order they are shown, and how many of them at first: the easiest the reader has
/// not marked as known, [max] at most; the rest and the known ones come under "more". As the easy
/// ones get known, the harder ones move up.
({List<GrammarHit> hits, int first}) orderGrammar(List<GrammarHit> hits, String language, Set<String> known, {int max = 2}) {
  bool isKnown(GrammarHit h) => known.contains(grammarKey(language, h.card));
  final at = {for (final (i, h) in hits.indexed) h: i};
  final sorted = [...hits]..sort((a, b) {
      final ka = isKnown(a) ? 1 : 0, kb = isKnown(b) ? 1 : 0;
      if (ka != kb) return ka - kb;
      return a.card.level != b.card.level ? a.card.level - b.card.level : at[a]! - at[b]!;
    });
  final fresh = sorted.where((h) => !isKnown(h)).length;
  return (hits: sorted, first: fresh < max ? fresh : max);
}
