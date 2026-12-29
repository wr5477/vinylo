/// The grammar of a Korean line, for readers of English (QA #129). Cards and rules are built by
/// tools/dict/ko/grammar/build_ko_grammar.py, which this mirrors; test/fixtures_ko_grammar.json is the shared check.
library;

import 'dictionary.dart';
import 'grammar.dart';
import 'ko_join.dart';

class KoGrammar implements GrammarFinder {
  final KoDict dict;
  final List<(GrammarCard, RegExp)> _rules;
  final Map<String, List<String>> _hide;

  /// By the kind of word an ending follows: what it says there, and the id of its card.
  final Map<String, Map<String, String>> _notes, _opens;
  late final _cards = {for (final (c, _) in _rules) c.id: c};

  /// Why a word looks as it does, by the keys of [koJoin].
  final Map<String, String> _why;

  /// By an ending and the word after it, the card the two make: 어긋나 버린 is -아/어 버리다.
  final Map<String, Map<String, String>> _next;
  KoGrammar._(this.dict, this._rules, this._hide, this._notes, this._opens, this._why, this._next);

  /// [j] is ko_grammar.json.gz; the words are read with [dict], the Korean-English one.
  factory KoGrammar.fromJson(Map<String, dynamic> j, KoDict dict) => KoGrammar._(
        dict,
        [for (final c in (j['cards'] as List).cast<Map<String, dynamic>>()) (GrammarCard.fromJson(c), RegExp(c['rx'] as String))],
        {for (final MapEntry(:key, :value) in (j['hide'] as Map).entries) key as String: [for (final v in value as List) v as String]},
        {for (final MapEntry(:key, :value) in (j['notes'] as Map).entries) key as String: (value as Map).cast<String, String>()},
        {for (final MapEntry(:key, :value) in (j['opens'] as Map).entries) key as String: (value as Map).cast<String, String>()},
        (j['why'] as Map).cast<String, String>(),
        {for (final MapEntry(:key, :value) in (j['next'] as Map).entries) key as String: (value as Map).cast<String, String>()},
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

  /// Every card of the line, also the quiet ones.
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
      [for (final h in all(line, translation: translation)) if (!h.card.quiet) h];

  /// The word card with a piece for each ending and particle: 이다 (to be) and 네 (oh, ~!) of 오랜만이네.
  /// [after] is the line after the word, which may make one grammar with its ending: 어긋나 버린.
  DictCard? withPieces(DictCard? c, {String? after}) {
    if (c == null || c.parts.length < 2) return c;
    var predicate = _verbs.contains(c.pos), first = true;
    // two nouns read as one word (입 + 꼬리): the second is no particle
    final compound = c.pos == 'n' && c.word.startsWith('${c.parts[0]}${c.parts[1]}');
    final word = c.word.replaceAll(_notHangul, '');
    final all = [for (final p in c.parts.skip(1)) p.split(' + ')], flat = all.expand((p) => p).toList();
    final pieces = <GrammarPiece>[], shown = [c.parts.first];
    var n = 0;
    for (final (i, part) in all.indexed) {
      final labels = <String>[];
      for (final p in part) {
        n++;
        labels.add(p);
        if (compound && i == 0 && !_notes['N']!.containsKey(p)) continue;
        final kind = (predicate ? [if (first && c.pos == 'adj') 'A', if (i == 0) 'H', 'V'] : const ['N', 'V']).where((k) => _notes[k]!.containsKey(p)).firstOrNull;
        if (kind != null) {
          // the first goes onto the word itself; 어 after 었 is the one other place with a rule of its own
          final join = n > 1
              ? null
              : kind == 'H'
                  ? _fused(c.parts.first, p, word)
                  : koJoin(c.parts.first, p, word, noun: kind == 'N' || !predicate);
          (String, String)? how;
          if (join != null) {
            if (kind != 'H') labels.last = join.ending;
            how = ('${join.stem} + ${join.ending} → ${join.made}', _why[join.why]!);
          } else if (n > 1 && p.startsWith('어') && const {'었', '겠'}.contains(flat[n - 2])) {
            how = ('${flat[n - 2]} + $p → ${flat[n - 2]}$p', _why['after_past']!);
          }
          final joined = n == flat.length && predicate ? _joined(p, after) : null;
          if (joined != null) {
            pieces.add(GrammarPiece(joined, joined.meaning, how: how));
          } else if (_cards[_opens[kind]![p]] case final card?) {
            pieces.add(GrammarPiece(card, _notes[kind]![p]!, how: how));
          }
        }
        if (p == '이다') predicate = true;
        if (predicate) first = false;
      }
      shown.add(labels.join(' + '));
    }
    return c.withPieces(pieces, parts: shown);
  }

  /// A verb written together with a helper, 떠나버린: how the 아/어 between them went on. 가고있어 has none.
  static KoJoin? _fused(String lemma, String helper, String word) {
    if (!const {'가다', '오다', '내다', '놓다', '두다', '대다', '드리다', '버리다', '보다', '주다', '지다', '있다'}.contains(helper)) return null;
    final j = koJoin(lemma, '어', word);
    return j == null || word.length == j.made.length || (helper == '있다' && word[j.made.length] == '고') ? null : j;
  }

  GrammarCard? _joined(String ending, String? after) {
    final next = _next[ending], word = after == null ? null : _word.firstMatch(after)?[0];
    // a mark between the two parts them: 가, 버려
    if (next == null || word == null || !after!.startsWith(RegExp(r'\s'))) return null;
    for (final r in dict.read(word)) {
      if (_cards[next[r.lemma]] case final card?) return card;
    }
    return null;
  }
}
