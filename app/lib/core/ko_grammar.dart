/// The grammar of a Korean line, for readers of English (QA #129). Cards and rules are built by
/// tools/dict/ko/grammar/build_ko_grammar.py, which this mirrors; test/fixtures_ko_grammar.json is the shared check.
library;

import 'dictionary.dart';
import 'grammar.dart';

class KoGrammar implements GrammarFinder {
  final KoDict dict;
  final List<(GrammarCard, RegExp)> _rules;
  final Map<String, List<String>> _hide;

  /// By the kind of word an ending follows: what it says there, and the id of its card.
  final Map<String, Map<String, String>> _notes, _opens;
  late final _cards = {for (final (c, _) in _rules) c.id: c};
  KoGrammar._(this.dict, this._rules, this._hide, this._notes, this._opens);

  /// [j] is ko_grammar.json.gz; the words are read with [dict], the Korean-English one.
  factory KoGrammar.fromJson(Map<String, dynamic> j, KoDict dict) => KoGrammar._(
        dict,
        [for (final c in (j['cards'] as List).cast<Map<String, dynamic>>()) (GrammarCard.fromJson(c), RegExp(c['rx'] as String))],
        {for (final MapEntry(:key, :value) in (j['hide'] as Map).entries) key as String: [for (final v in value as List) v as String]},
        {for (final MapEntry(:key, :value) in (j['notes'] as Map).entries) key as String: (value as Map).cast<String, String>()},
        {for (final MapEntry(:key, :value) in (j['opens'] as Map).entries) key as String: (value as Map).cast<String, String>()},
      );

  @override
  String get language => 'ko';

  static final _word = RegExp(r'\S+'), _notHangul = RegExp('[^가-힣]');
  static const _verbs = {'v', 'adj', 'av', 'aa'};

  /// The line as the rules read it, 기다렸지만 안 와 -> V:기다리다+었+지만 X:안 V:오다+어, with each
  /// token's word in the line. U: a word the dictionary can't read.
  List<(String, int, int)> tokens(String line, {String? translation}) {
    final out = <(String, int, int)>[], before = <String>[];
    for (final m in _word.allMatches(line)) {
      final w = m[0]!, bare = w.replaceAll(_notHangul, '');
      if (bare.isNotEmpty) {
        final String token;
        if (bare == '안' || bare == '못') {
          token = 'X:$bare';
        } else {
          final c = dict.read(w, translation: translation, before: before.join(' ')).firstOrNull;
          if (c == null) {
            token = 'U:$bare';
          } else {
            final verb = c.lemma.endsWith('다') && _verbs.contains(c.senses.first.pos);
            token = '${verb ? 'V' : 'N'}:${c.parts.map((p) => p.replaceAll(' + ', '+').replaceAll(' ', '')).join('+')}';
          }
        }
        // the word without the marks around it: (알잖아,
        final s = w.indexOf(bare[0]), e = w.lastIndexOf(bare[bare.length - 1]) + 1;
        out.add((token, m.start + s, m.start + e));
      }
      before.add(w);
    }
    return out;
  }

  /// Every card of the line, also the quiet ones (level 0).
  List<GrammarHit> all(String line, {String? translation}) {
    final ts = tokens(line, translation: translation);
    if (ts.isEmpty) return const [];
    final text = ts.map((t) => t.$1).join(' ');
    final hits = <GrammarHit>[];
    for (final (card, rule) in _rules) {
      final m = rule.firstMatch(text);
      if (m == null) continue;
      int? start, end;
      var at = 0;
      for (final (t, s, e) in ts) {
        if (at < m.end && at + t.length > m.start) {
          start ??= s;
          end = e;
        }
        at += t.length + 1;
      }
      hits.add(GrammarHit(card, start: start, end: end));
    }
    final hidden = {for (final h in hits) ...?_hide[h.card.id]};
    return [for (final h in hits) if (!hidden.contains(h.card.id)) h];
  }

  @override
  List<GrammarCard> get allCards => [for (final (c, _) in _rules) c];

  @override
  List<GrammarHit> find(String line, {String? translation, String? before}) =>
      [for (final h in all(line, translation: translation)) if (h.card.level > 0) h];

  /// The word card with a piece for each ending and particle: 이다 (to be) and 네 (oh, ~!) of 오랜만이네.
  DictCard? withPieces(DictCard? c) {
    if (c == null || c.parts.length < 2) return c;
    var predicate = _verbs.contains(c.pos), first = true;
    // two nouns read as one word (입 + 꼬리): the second is no particle
    final compound = c.pos == 'n' && c.word.startsWith('${c.parts[0]}${c.parts[1]}');
    final pieces = <GrammarPiece>[];
    for (final (i, part) in c.parts.indexed.skip(1)) {
      if (compound && i == 1 && !_notes['N']!.containsKey(part)) continue;
      for (final p in part.split(' + ')) {
        final kind = (predicate ? [if (first && c.pos == 'adj') 'A', if (i == 1) 'H', 'V'] : const ['N', 'V']).where((k) => _notes[k]!.containsKey(p)).firstOrNull;
        if (kind != null) {
          if (_cards[_opens[kind]![p]] case final card?) pieces.add(GrammarPiece(card, _notes[kind]![p]!));
        }
        if (p == '이다') predicate = true;
        if (predicate) first = false;
      }
    }
    return c.withPieces(pieces);
  }
}
