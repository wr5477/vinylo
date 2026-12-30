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

  /// How it is put on a word: when, examples, and what each means: (other vowels: add 어, "먹다 → 먹어 · …", ["eat → I eat", …]).
  /// May be empty, and so may the meanings, in a card saved before there were any.
  final List<(String, String, List<String>)> forms;

  /// Cards of the same meaning in another form, by [id]: gotta of have to. May be empty.
  final List<String> related;

  /// The [note] with places for the line's own words; see [GrammarHit.fill]. Null for most cards.
  final String? fill;

  const GrammarCard({this.quiet = false, this.forms = const [], this.related = const [], this.fill, required this.id, required this.title, required this.level, required this.meaning, required this.note, required this.example, required this.translation});

  static GrammarCard fromJson(Map<String, dynamic> j) => GrammarCard(
        id: j['id'] as String,
        title: j['title'] as String,
        level: (j['level'] as num).toInt(),
        meaning: j['meaning'] as String,
        note: j['note'] as String,
        example: j['example'] as String,
        translation: j['translation'] as String,
        quiet: j['quiet'] == true,
        forms: [for (final f in (j['forms'] as List?) ?? const []) ('${(f as List)[0]}', '${f[1]}', [for (final m in f.length > 2 ? f[2] as List : const []) '$m'])],
        related: [for (final r in (j['related'] as List?) ?? const []) '$r'],
        fill: j['fill'] as String?,
      );

  /// The card with a [note] about one line.
  GrammarCard about(String note) => GrammarCard(
      id: id, title: title, level: level, meaning: meaning, note: note, example: example, translation: translation, quiet: quiet, forms: forms, related: related);

  /// This card, saved some time ago, with what [now], the app's card of the same id, has gained since; its note stays, for it is about the line.
  GrammarCard refreshed(GrammarCard now) => GrammarCard(
      id: id, title: title, level: level, meaning: meaning, note: note, example: example, translation: translation, quiet: quiet, forms: now.forms, related: now.related);

  Map<String, dynamic> toJson() =>
      {
        'id': id, 'title': title, 'level': level, 'meaning': meaning, 'note': note, 'example': example, 'translation': translation,
        if (quiet) 'quiet': true,
        if (forms.isNotEmpty) 'forms': [for (final (at, examples, means) in forms) [at, examples, if (means.isNotEmpty) means]],
        if (related.isNotEmpty) 'related': related,
      };
}

/// A card found in a line, and where: the line's text from [start] to [end], when the rule can tell.
class GrammarHit {
  final GrammarCard card;
  final int? start, end;
  const GrammarHit(this.card, {this.start, this.end});

  /// The words of [line] the card is about: 알잖아.
  String? words(String line) => start == null || end == null ? null : line.substring(start!, end!);

  static final _mark = RegExp(r'[,.?!;:()"“”…]');

  /// The [words] with some of the line around them, so that they are seen in use: "I " "feel like" " we all
  /// victims". Two words before at most and seven after, never past a mark. Null without [words].
  ({String before, String words, String after})? excerpt(String line) {
    final w = words(line);
    if (w == null || w.trim().isEmpty) return null;
    var pre = line.substring(0, start!), post = line.substring(end!);
    final cut = pre.lastIndexOf(_mark), stop = post.indexOf(_mark);
    if (cut >= 0) pre = pre.substring(cut + 1);
    if (stop >= 0) post = post.substring(0, stop);
    final p = RegExp(r'\S+').allMatches(pre).toList(), q = RegExp(r'\S+').allMatches(post).toList();
    if (p.length > 2) pre = '… ${pre.substring(p[p.length - 2].start)}';
    if (q.length > 7) post = '${post.substring(0, q[6].end)} …';
    return (before: pre.trimLeft(), words: w, after: post.trimRight());
  }

  /// The card's note with the [line]'s own words in it: {rest} of "that God'll hand me" is "God'll hand me", {before}
  /// the word it follows. The places:
  ///   {hit} the words, {first} {last} {mid} {rest} {front} parts of them, {before} the word before them,
  ///   {clause} what follows them, {onward} that with the {rest} before it, {to} from their last "to" on, {long} them written out (God will).
  /// [을/를] after one is the particle for how the English word sounds. Null when a place has nothing to go in it.
  String? fill(String line) {
    final w = words(line), template = card.fill;
    if (w == null || template == null) return null;
    List<String> split(String s) => [for (final x in s.split(RegExp(r'\s+'))) if (x.replaceAll(_mark, '') case final y when y.isNotEmpty) y];
    final ws = split(w);
    if (ws.isEmpty) return null;
    final (:after, before: _, words: _) = excerpt(line)!;
    String? some(Iterable<String> x) => x.isEmpty ? null : x.join(' ');
    final follows = after.endsWith('…') ? null : some(split(after));
    final to = ws.lastIndexOf('to');
    final parts = <String, String?>{
      'hit': some(ws),
      'first': ws.first,
      'last': ws.length < 2 ? null : ws.last,
      'mid': ws.length < 3 ? null : some(ws.sublist(1, ws.length - 1)),
      'rest': some(ws.skip(1)),
      'front': some(ws.take(ws.length - 1)),
      'before': split(line.substring(0, start!)).lastOrNull,
      'clause': follows,
      'onward': after.endsWith('…') ? null : some([...ws.skip(1), ?follows]),
      'to': to < 0 || after.endsWith('…') ? null : some([...ws.sublist(to), ?follows]),
      'long': _long(some(ws)!),
    };
    var said = '';
    final out = StringBuffer();
    var at = 0;
    for (final m in RegExp(r'\{(\w+)\}|\[([가-힣]+)/([가-힣]+)\]').allMatches(template)) {
      out.write(template.substring(at, m.start));
      at = m.end;
      if (m[1] case final name?) {
        final v = parts[name];
        if (v == null) return null;
        out.write(said = v);
      } else {
        out.write(endsInConsonant(said) ? m[2] : m[3]);
      }
    }
    out.write(template.substring(at));
    return out.toString();
  }

  /// textin' → texting, God'll → God will; null for a word that is not shortened.
  static String? _long(String w) {
    final s = w.replaceAll('’', "'");
    final long = s.replaceFirst(RegExp(r"in'$"), 'ing').replaceFirst(RegExp(r"'ll$"), ' will').replaceFirst(RegExp(r"'d$"), ' would');
    return long == s ? null : long;
  }
}

/// Whether the Korean particle after an English word is the one after a consonant (을, not 를), by how the word
/// is written in Hangul: dream 드림을, night 나이트를. A rule of thumb from its letters.
bool endsInConsonant(String text) {
  var w = (RegExp(r"[A-Za-z']+$").firstMatch(text.replaceAll('’', "'"))?[0] ?? '').toLowerCase();
  if (RegExp(r"'(ll|m)$").hasMatch(w)) return true; // I'll 아일
  if (RegExp(r"'(d|ve|re|s)$").hasMatch(w)) return false;
  w = w.replaceAll("'", '');
  if (w.isEmpty) {
    final last = text.isEmpty ? 0 : text.runes.last;
    return last >= 0xAC00 && last <= 0xD7A3 && (last - 0xAC00) % 28 > 0;
  }
  if (RegExp(r'(m|n|l|ng)$').hasMatch(w)) return true;
  if (RegExp(r'[^aeiou]le$|[aeiou](m|n|l)e$').hasMatch(w)) return true; // people 피플, time 타임
  // a short vowel and p, t, k, b, g: book 북, cat 캣; but heart 하트, night 나이트, light, street 스트리트
  return RegExp(r'(^|[^aeiou])[aeiou](p|t|k|ck|b|g)$|oo[kd]$').hasMatch(w);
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
