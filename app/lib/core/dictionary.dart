import 'dart:convert';
import 'dart:io' show gzip;

import 'en_forms.dart';
import 'grammar.dart';

/// Word cards for lyric words (QA #124): English -> Korean and Korean -> English.
///
/// Both dictionaries are built offline by tools/dict and shipped as gzip JSON in
/// assets/dict. The Korean analyzer mirrors tools/dict/ko/ko_analyze.py; change the
/// two together (tools/dict/ko/test_lines.txt is the shared check).

/// What a word card shows.
class DictCard {
  /// The word as tapped, without punctuation.
  final String word;

  /// Dictionary form: 듣다 for 들어, hold for held.
  final String headword;

  /// How a Korean word is built: [듣다, 어] for 들어; empty for English.
  final List<String> parts;

  /// English inflection of the tapped word, in Korean: 과거·과거분사 for held.
  final String? form;

  /// Part of speech code (Korean dictionary) or label (English dictionary; 숙어 for a phrase).
  final String pos;

  /// The meanings, commonest first. Their order is the dictionary's: the line's own is marked
  /// ([lineIndex]), not moved.
  final List<String> meanings;

  /// The index in [meanings] of the one this line uses, when the line's translation or the word
  /// before tells; null when it cannot be told.
  final int? lineIndex;

  /// For an idiom's card (give up, 기대를 걸다), the tapped word's own entry: (give, 주다).
  final (String, String)? own;

  /// For a word in an idiom whose meaning the line's translation does not show (기대 걸어 with no
  /// "hope" in it): the idiom and its first meaning, under "more", opening the idiom's card.
  final (String, String)? idiom;

  /// Words the tapped one could be mistaken for: (headword, first meaning). A Korean form two
  /// verbs share (걸어: 걷다 · walk), or another part of speech of it (부르다 · full).
  final List<(String, String)> others;

  /// For a phrase (give up), the tapped word's place among the line's words and the places of
  /// all the phrase's words, counted in the text split at spaces.
  final List<int> span;

  /// How a Japanese word is read, in kana: きみ for 君.
  final String? reading;

  /// A Spanish noun's article, which tells its gender: el, la.
  final String? article;

  /// The language the word was read as, when the letters alone don't tell: 'es', 'ja'; else null.
  final String? language;

  /// The forms of an English word, for readers of Korean: (현재, go), (과거, went), (과거분사, gone); see [englishForms].
  final List<EnForm> forms;

  /// The endings and particles of the word, each with a grammar card (이다 and 네 of 오랜만이네); empty
  /// where there are no cards in the reader's language.
  final List<GrammarPiece> pieces;

  /// The grammar card shown in place of the meanings, for a word that is a grammar of its own (should); see [EnGrammar.of].
  final GrammarCard? grammar;

  const DictCard({
    required this.word,
    required this.headword,
    required this.parts,
    this.form,
    required this.pos,
    required this.meanings,
    bool matchedTranslation = false,
    int? lineIndex,
    this.own,
    this.idiom,
    this.others = const [],
    this.span = const [],
    this.reading,
    this.article,
    this.language,
    this.forms = const [],
    this.pieces = const [],
    this.grammar,
  }) : lineIndex = lineIndex ?? (matchedTranslation ? 0 : null);

  /// This card with the grammar of its [parts].
  DictCard withPieces(List<GrammarPiece> pieces, {List<String>? parts, GrammarCard? grammar}) => DictCard(
      word: word, headword: headword, parts: parts ?? this.parts, form: form, pos: pos, meanings: meanings, lineIndex: lineIndex, own: own,
      idiom: idiom, others: others, span: span, reading: reading, article: article, language: language, forms: forms, pieces: pieces, grammar: grammar);

  /// Whether the card knows the meaning this line uses.
  bool get matchedTranslation => lineIndex != null;

  /// The meanings the card lists, as indexes into [meanings]: the first [max], with the line's
  /// own in the last place when it is further down (5th → 4th place).
  List<int> shown({int max = 4}) {
    final n = meanings.length < max ? meanings.length : max;
    final out = [for (var i = 0; i < n; i++) i];
    final l = lineIndex;
    if (l != null && l >= n && n > 0) out[n - 1] = l;
    return out;
  }

  /// The meanings left for "more", in order.
  List<String> more({int max = 4}) {
    final s = shown(max: max).toSet();
    return [for (final (i, m) in meanings.indexed) if (!s.contains(i)) m];
  }
}

/// Decodes a gzip JSON dictionary asset. Run it off the main isolate: the files are a few MB.
Map<String, dynamic> decodeDictionary(List<int> gz) => jsonDecode(utf8.decode(gzip.decode(gz))) as Map<String, dynamic>;

// ───────────────────────────── Hangul jamo ─────────────────────────────

/// Words are compared as conjoining jamo so they can be split mid-syllable: 간 = 가 + ᆫ.
class Jamo {
  static const _sBase = 0xAC00, _lBase = 0x1100, _vBase = 0x1161, _tBase = 0x11A7;
  static const _nV = 21, _nT = 28;
  static const _compatFinal = {
    'ㄱ': 1, 'ㄲ': 2, 'ㄳ': 3, 'ㄴ': 4, 'ㄵ': 5, 'ㄶ': 6, 'ㄷ': 7, 'ㄹ': 8, 'ㄺ': 9, 'ㄻ': 10, 'ㄼ': 11, 'ㄽ': 12,
    'ㄾ': 13, 'ㄿ': 14, 'ㅀ': 15, 'ㅁ': 16, 'ㅂ': 17, 'ㅄ': 18, 'ㅅ': 19, 'ㅆ': 20, 'ㅇ': 21, 'ㅈ': 22, 'ㅊ': 23,
    'ㅋ': 24, 'ㅌ': 25, 'ㅍ': 26, 'ㅎ': 27,
  };
  static final _finalCompat = {for (final e in _compatFinal.entries) e.value: e.key};

  static bool isSyllable(int c) => c >= 0xAC00 && c <= 0xD7A3;
  static bool isVowel(int c) => c >= 0x1161 && c <= 0x1175;
  static bool isFinal(int c) => c >= 0x11A8 && c <= 0x11C2;

  static String decompose(String s) {
    final out = StringBuffer();
    for (final r in s.runes) {
      if (isSyllable(r)) {
        final i = r - _sBase;
        out.writeCharCode(_lBase + i ~/ (_nV * _nT));
        out.writeCharCode(_vBase + (i % (_nV * _nT)) ~/ _nT);
        final t = i % _nT;
        if (t != 0) out.writeCharCode(_tBase + t);
      } else if (_compatFinal[String.fromCharCode(r)] case final t?) {
        out.writeCharCode(_tBase + t);
      } else {
        out.writeCharCode(r);
      }
    }
    return out.toString();
  }

  static String compose(String j) {
    final c = j.runes.toList();
    final out = StringBuffer();
    var i = 0;
    while (i < c.length) {
      if (c[i] >= 0x1100 && c[i] <= 0x1112 && i + 1 < c.length && isVowel(c[i + 1])) {
        final l = c[i] - _lBase, v = c[i + 1] - _vBase;
        var t = 0;
        if (i + 2 < c.length && isFinal(c[i + 2])) {
          t = c[i + 2] - _tBase;
          i++;
        }
        out.writeCharCode(_sBase + (l * _nV + v) * _nT + t);
        i += 2;
      } else if (isFinal(c[i])) {
        out.write(_finalCompat[c[i] - _tBase]);
        i++;
      } else {
        out.writeCharCode(c[i]);
        i++;
      }
    }
    return out.toString();
  }
}

// ───────────────────────────── Korean -> English ─────────────────────────────

/// One homonym: part of speech code, level (1 easy .. 3 hard, 0 none) and English meanings.
typedef KoSense = ({String pos, int level, List<String> meanings});

/// A reading of a lyric word: the headword, how the word is built, and its senses.
class KoCandidate {
  final String lemma;
  final List<String> parts;
  final List<KoSense> senses;
  final int score;
  final bool matched;

  /// The index, in the first sense group, of the meaning the line uses (see [DictCard.lineIndex]).
  final int? line;
  const KoCandidate(this.lemma, this.parts, this.senses, this.score, {this.matched = false, this.line});
}

/// A noun + verb pair that decides a verb's sense (collocations.py, ko_pairs.py): the sense by its
/// meaning, the pair's own English ('' when the same), whether it is an idiom with a card of its
/// own (show: 기대를 걸다).
typedef KoPair = ({String role, String lemma, String meaning, String english, bool show});

class KoDict {
  static const _nounish = {'n', 'pn', 'nu', 'bn'};
  static const _pred = {'v', 'adj', 'av', 'aa'};
  static const _other = {'adv', 'det', 'int', 'pt', ''}; // pt: a particle written apart (조차)
  static const _posRank = {'pn': 0, 'n': 1, 'v': 1, 'adj': 1, 'adv': 2, 'nu': 2, 'bn': 4, 'av': 5, 'aa': 5, 'det': 3, 'int': 3, '': 6};
  static final _links = [for (final l in ['고', '게', '지']) Jamo.decompose(l)];

  final Map<String, List<KoSense>> entries;
  final Map<String, List<(String, String)>> bases;
  final Map<String, Map<String, String>> rests;
  final Set<String> aux;
  final Map<String, (String, String)> special;

  /// Verbs the word before decides: 기대 -> 걸다 'put one's hopes on'. A role lists the particles
  /// the noun may carry. Written by tools/dict/ko/collocations.py.
  final Map<String, List<KoPair>> collocations;
  final Map<String, Set<String>> _roles;

  /// Words that may stand between the two: 전화를 다시 걸어.
  final Set<String> _skip;

  /// Of verbs that share a form and tie, the ones lyrics mean: 사는 is 살다, seldom 사다.
  final Set<String> _prefer;

  /// A word that gives way to a commoner one of the same form: 가늘다 (thin) to 가다 in 가는.
  final Map<String, String> _yields;

  /// Idioms, each a card of its own: 기대를 걸다 -> [put hope in].
  final Map<String, List<String>> idioms;

  /// Idioms found by their text as written (그래 봤자, 낮이나 밤이나), not as a noun and verb; see
  /// [literalIdiom]. From tools/dict/add_literal_idioms.py.
  final Set<String> _literal;

  /// The same ready to be looked for: the idiom, its text without spaces, and apart from that its last word when
  /// it is a verb (보고 싶다: 보고, 싶다).
  late final List<(String, String, String?)> _texts = [
    for (final key in _literal)
      if (key.endsWith('다') && key.contains(' '))
        (key, key.substring(0, key.lastIndexOf(' ')).replaceAll(_nonHangul, ''), key.substring(key.lastIndexOf(' ') + 1))
      else
        (key, key.replaceAll(_nonHangul, ''), null),
  ];

  /// The part of speech an idiom's card names, and how a meaning is found in the line's translation when the
  /// meanings are not English (ko_spanish.dart).
  final String phrase;
  final bool Function(String meaning, String translation)? meaningIn;

  KoDict._(this.entries, this.bases, this.rests, this.aux, this.special, this.collocations, this._roles, this._skip, this._prefer, this._yields, this.idioms,
      this._literal, this.phrase, this.meaningIn);

  factory KoDict.fromJson(Map<String, dynamic> d, {String phrase = '숙어', bool Function(String meaning, String translation)? meaningIn}) {
    final e = <String, List<KoSense>>{};
    (d['e'] as Map<String, dynamic>).forEach((k, v) {
      e[k] = [
        for (final h in v as List)
          (pos: h[0] as String, level: h[1] as int, meanings: [for (final m in h[2] as List) m as String])
      ];
    });
    final b = <String, List<(String, String)>>{};
    (d['b'] as Map<String, dynamic>).forEach((k, v) {
      b[k] = [for (final x in v as List) (x[0] as String, x[1] as String)];
    });
    final r = <String, Map<String, String>>{};
    (d['r'] as Map<String, dynamic>).forEach((k, v) => r[k] = (v as Map<String, dynamic>).cast<String, String>());
    final sp = <String, (String, String)>{};
    ((d['sp'] ?? {}) as Map<String, dynamic>).forEach((k, v) => sp[k] = ((v as List)[0] as String, v[1] as String));
    Set<String> strings(Object? l) => {for (final x in (l ?? const []) as List) x as String};
    final co = {
      for (final MapEntry(:key, :value) in ((d['co'] ?? const <String, dynamic>{}) as Map<String, dynamic>).entries)
        key: [
          for (final x in value as List)
            (role: x[0] as String, lemma: x[1] as String, meaning: x[2] as String, english: x[3] as String, show: x[4] as bool)
        ],
    };
    final roles = {
      for (final MapEntry(:key, :value) in ((d['cr'] ?? const <String, dynamic>{}) as Map<String, dynamic>).entries) key: strings(value),
    };
    final ki = {
      for (final MapEntry(:key, :value) in ((d['ki'] ?? const <String, dynamic>{}) as Map<String, dynamic>).entries)
        key: [for (final m in value as List) m as String],
    };
    return KoDict._(e, b, r, strings(d['aux']), sp, co, roles, strings(d['cs']), strings(d['pf']), ((d['yd'] ?? const {}) as Map).cast<String, String>(), ki, strings(d['kl']), phrase, meaningIn);
  }

  static final _nonHangul = RegExp(r'[^가-힣]');

  /// Every way `j` is a predicate base + ending: (lemma, base length, label).
  List<(String, int, String)> _predicates(String j, {bool auxOnly = false}) {
    final out = <(String, int, String)>[];
    for (var k = 1; k <= j.length; k++) {
      for (final (lemma, cls) in bases[j.substring(0, k)] ?? const <(String, String)>[]) {
        if (auxOnly && !aux.contains(lemma)) continue;
        final lab = rests[cls]?[j.substring(k)];
        if (lab != null) out.add((lemma, k, lab));
      }
    }
    return out;
  }

  static final _hangulWord = RegExp(r'[가-힣]+');

  static final _spaces = RegExp(r'\s+');

  /// What the words [before] say the next verb is: 기대 -> {걸다: (the pair, 기대, 1)}, the last
  /// being how many words of the line (split at spaces) the noun is before the verb.
  Map<String, (KoPair, String, int)> _context(String? before) {
    if (before == null || collocations.isEmpty) return const {};
    final ms = _hangulWord.allMatches(before).toList();
    final ws = [for (final m in ms) m[0]!];
    for (var i = ws.length - 1; i >= 0 && i >= ws.length - 3; i--) {
      var at = i;
      var out = _nounContext(ws[i]);
      if (out.isEmpty && i > 0) {
        out = _nounContext(ws[i - 1] + ws[i]); // 모든 걸 = 모든걸
        at = i - 1;
      }
      if (out.isNotEmpty) {
        final back = before.substring(ms[at].start).trim().split(_spaces).length;
        return {for (final MapEntry(:key, :value) in out.entries) key: (value.$1, value.$2, back)};
      }
      if (!_skip.contains(ws[i])) break;
    }
    return const {};
  }

  Map<String, (KoPair, String)> _nounContext(String w) {
    if (w.isEmpty) return const {};
    final j = Jamo.decompose(w);
    for (var k = j.length; k > 0; k--) {
      final last = j.codeUnitAt(k - 1);
      if (!(Jamo.isVowel(last) || Jamo.isFinal(last)) || (k < j.length && Jamo.isVowel(j.codeUnitAt(k)))) continue;
      final out = <String, (KoPair, String)>{};
      final noun = Jamo.compose(j.substring(0, k));
      for (final p in collocations[noun] ?? const <KoPair>[]) {
        if (_roles[p.role]?.contains(j.substring(k)) ?? false) out.putIfAbsent(p.lemma, () => (p, noun));
      }
      if (out.isNotEmpty) return out;
    }
    return const {};
  }

  /// Readings of a word in its line, best first: the form, then the line's [translation], then the
  /// words [before] it. 걸어 is both 걷다 and 걸다, and only 길을 or 기대 before it can tell.
  /// The meanings keep their order; the one the line uses is marked ([KoCandidate.line]).
  List<KoCandidate> read(String word, {String? translation, String? before}) {
    final cands = pick(analyze(word), translation);
    final ctx = _context(before);
    if (ctx.isEmpty) return cands;
    for (final (i, c) in cands.indexed) {
      final found = ctx[c.lemma];
      if (found == null) continue;
      final (p, _, _) = found;
      // 하지 말 걸 is 것, 말 걸어 is 걸다
      if (p.role == 'b' && (cands.first.lemma == '것' || cands.first.lemma == '거')) continue;
      // a longer verb fits better: 고개를 들어올려
      if (cands.any((x) => x.lemma.length > c.lemma.length && x.score > c.score)) continue;
      // an idiom that names no sense of its verb: the verb it is, its meaning as the translation told
      if (p.meaning.isEmpty) return [c, for (final (k, x) in cands.indexed) if (k != i) x];
      final hs = [...c.senses];
      var hi = hs.indexWhere((h) => h.meanings.contains(p.meaning));
      if (hi < 0) {
        hi = hs.indexWhere((h) => h.pos == 'v');
        if (hi < 0) hi = 0;
        // a sense the card leaves out (정이 들다 'grow fond'): on this line only, at the end,
        // which the card shows in the fourth place
        if (p.meaning.isNotEmpty && !p.show && hs.isNotEmpty) {
          final o = hs[hi];
          hs[hi] = (pos: o.pos, level: o.level, meanings: [...o.meanings, p.meaning]);
        }
      }
      final h = hs.isEmpty ? null : hs.removeAt(hi);
      final at = h?.meanings.indexOf(p.meaning) ?? -1;
      return [
        KoCandidate(c.lemma, c.parts, [?h, ...hs], c.score, matched: at >= 0, line: at >= 0 ? at : null),
        for (final (k, x) in cands.indexed) if (k != i) x,
      ];
    }
    return cands;
  }

  /// How a pair is written: 기대를 걸다, 잠이 들다, 맘에 들다.
  static String pairText(String noun, String role, String verb) {
    final c = noun.runes.last - 0xAC00;
    final batchim = c >= 0 && c < 11172 && c % 28 != 0;
    final josa = switch (role) { 's' => batchim ? '이' : '가', 'e' => '에', _ => batchim ? '을' : '를' };
    return '$noun$josa $verb';
  }

  /// Readings of a lyric word on its own, best first.
  List<KoCandidate> analyze(String word) {
    final w = word.replaceAll(_nonHangul, '');
    if (w.isEmpty) return const [];
    final j = Jamo.decompose(w);
    final found = <String, KoCandidate>{};

    void add(String lemma, int score, List<String> parts, Set<String> kinds) {
      var hs = [for (final h in entries[lemma] ?? const <KoSense>[]) if (kinds.contains(h.pos)) h];
      if (identical(kinds, _pred)) {
        // the main verb, not its auxiliary use
        final main = [for (final h in hs) if (h.pos == 'v' || h.pos == 'adj') h];
        if (main.isNotEmpty) hs = main;
      }
      if (parts.length == 2 && parts[1] == '다') parts = parts.sublist(0, 1);
      if (hs.isEmpty) return;
      final level = hs.map((h) => h.level == 0 ? 4 : h.level).reduce((a, b) => a < b ? a : b);
      score -= 3 * (level - 1);
      if (hs.any((h) => h.pos == 'pn')) score += 2;
      final cur = found[lemma];
      if (cur == null) {
        found[lemma] = KoCandidate(lemma, parts, hs, score);
      } else {
        // one headword read two ways (참 the noun and 참 the adverb): keep every sense, in the dictionary's order
        final order = entries[lemma]!;
        final merged = [...cur.senses, for (final h in hs) if (!cur.senses.any((x) => identical(x.meanings, h.meanings))) h]
          ..sort((x, y) => order.indexWhere((o) => identical(o.meanings, x.meanings)).compareTo(order.indexWhere((o) => identical(o.meanings, y.meanings))));
        found[lemma] = score > cur.score ? KoCandidate(lemma, parts, merged, score) : KoCandidate(cur.lemma, cur.parts, merged, cur.score);
      }
    }

    if (special[w] case (final noun, final part)) add(noun, 100, [noun, if (part.isNotEmpty) part], _nounish);
    // verbs and adjectives, with an auxiliary chain such as 써 + 봤지만
    for (final (lemma, k, lab) in _predicates(j)) {
      // 음 makes a noun of the verb (참 = 차 + ㅁ, 품에 = 풀 + ㅁ에): a real noun goes first
      add(lemma, k * 2 + (lab.startsWith('음') ? -5 : lab.isNotEmpty ? 2 : 0), [lemma, if (lab.isNotEmpty) lab], _pred);
    }
    for (var k = 1; k < j.length; k++) {
      for (final (lemma, cls) in bases[j.substring(0, k)] ?? const <(String, String)>[]) {
        String? tail;
        if (cls == 'a') {
          tail = j.substring(k);
        } else if (cls == 'c') {
          for (final link in _links) {
            if (j.startsWith(link, k)) {
              tail = j.substring(k + link.length);
              break;
            }
          }
        }
        if (tail == null || tail.isEmpty) continue;
        for (final (a, k2, lab) in _predicates(tail, auxOnly: true)) {
          if (a == lemma) continue;
          add(lemma, k * 2 + k2 - 1, [lemma, a, if (lab.isNotEmpty) lab], _pred);
        }
      }
    }
    // nouns with particles or the copula, and other words
    final cs = j.runes.toList();
    for (var k = 1; k <= cs.length; k++) {
      final last = cs[k - 1];
      if (!(Jamo.isVowel(last) || Jamo.isFinal(last))) continue;
      if (k < cs.length && Jamo.isVowel(cs[k])) continue;
      final head = Jamo.compose(String.fromCharCodes(cs, 0, k));
      if (!entries.containsKey(head)) continue;
      final rest = String.fromCharCodes(cs, k);
      if (rests['n']![rest] case final lab?) add(head, k * 2 + (rest.isNotEmpty ? 1 : 0), [head, if (lab.isNotEmpty) lab], _nounish);
      if (rests['k']![rest] case final lab?) add(head, k * 2 - 1, [head, lab], _nounish);
      if (Jamo.isVowel(last)) {
        if (rests['kv']![rest] case final lab?) add(head, k * 2 - 2, [head, lab], _nounish);
      }
      if (rests['o']![rest] case final lab?) add(head, k * 2, [head, if (rest.isNotEmpty) lab], _other);
    }

    if (found.isEmpty) {
      // a compound noun the dictionary lacks, read as two nouns, maybe with particles:
      // 가죽바지 = 가죽 + 바지, 입꼬린 = 입 + 꼬리 + ㄴ
      search:
      for (var k = cs.length; k > 0; k--) {
        final last = cs[k - 1];
        if (!(Jamo.isVowel(last) || Jamo.isFinal(last))) continue;
        if (k < cs.length && Jamo.isVowel(cs[k])) continue;
        final lab = rests['n']![String.fromCharCodes(cs, k)];
        final head = Jamo.compose(String.fromCharCodes(cs, 0, k));
        if (lab == null || head.length < 3 || entries.containsKey(head)) continue;
        for (var i = head.length - 2; i > 0; i--) {
          final a = head.substring(0, i), b = head.substring(i);
          final ma = [for (final h in entries[a] ?? const <KoSense>[]) if (h.pos == 'n') h];
          final mb = [for (final h in entries[b] ?? const <KoSense>[]) if (h.pos == 'n') h];
          if (ma.isEmpty || mb.isEmpty) continue;
          found[head] = KoCandidate(head, [a, b, if (lab.isNotEmpty) lab],
              [(pos: 'n', level: 0, meanings: ['${ma.first.meanings.first} + ${mb.first.meanings.first}'])], 0 - 3 * 3);
          break search;
        }
      }
    }

    (int, int) best(KoCandidate c) {
      var b = c.senses.first;
      for (final h in c.senses) {
        final x = (h.level == 0 ? 9 : h.level, _posRank[h.pos] ?? 6), y = (b.level == 0 ? 9 : b.level, _posRank[b.pos] ?? 6);
        if (x.$1 < y.$1 || (x.$1 == y.$1 && x.$2 < y.$2)) b = h;
      }
      return (b.level == 0 ? 9 : b.level, _posRank[b.pos] ?? 6);
    }

    final list = found.values.toList();
    list.sort((a, b) {
      if (a.score != b.score) return b.score.compareTo(a.score);
      if (a.parts.length != b.parts.length) return a.parts.length.compareTo(b.parts.length);
      final x = best(a), y = best(b);
      if (x.$1 != y.$1) return x.$1.compareTo(y.$1);
      if (x.$2 != y.$2) return x.$2.compareTo(y.$2);
      return (_prefer.contains(a.lemma) ? 0 : 1).compareTo(_prefer.contains(b.lemma) ? 0 : 1);
    });
    for (final MapEntry(key: low, value: high) in _yields.entries) {
      if (!found.containsKey(low) || !found.containsKey(high)) continue;
      final a = list.indexWhere((c) => c.lemma == low), b = list.indexWhere((c) => c.lemma == high);
      if (a < b) list.insert(b, list.removeAt(a));
    }
    return list;
  }

  /// Whether an English meaning shares a word with [translation].
  bool Function(String) _hitter(String translation) {
    if (meaningIn case final found?) return (m) => found(m, translation);
    final words = {for (final t in englishTokens(translation)) stemEnglish(t)};
    return (m) {
      // a long definition, not a gloss: its words match by chance
      if (_enToken.allMatches(m.toLowerCase()).length > 4) return false;
      final ts = englishTokens(m).toList();
      // "hopes up" is not "roll up"
      final own = [for (final t in ts) if (!_enParticles.contains(t)) t];
      return (own.isEmpty ? ts : own).any((t) => words.contains(stemEnglish(t)));
    };
  }

  /// Puts the reading that the line's English translation uses first, its sense group first, and
  /// marks the meaning (the meanings keep their order).
  List<KoCandidate> pick(List<KoCandidate> cands, String? translation) {
    if (translation == null || translation.isEmpty) return cands;
    final hits = _hitter(translation);
    final scored = <(int, int, KoCandidate)>[];
    for (final (i, c) in cands.indexed) {
      KoCandidate out = c;
      var hit = false;
      search:
      for (final (hi, h) in c.senses.indexed) {
        for (final (mi, m) in h.meanings.indexed) {
          if (!hits(m)) continue;
          final hs = [...c.senses]..removeAt(hi);
          out = KoCandidate(c.lemma, c.parts, [h, ...hs], c.score, matched: true, line: mi);
          hit = true;
          break search;
        }
      }
      // 걸 = 것 + 을, 내 = 나 + 의: fixed readings a chance match does not move
      scored.add((hit || c.score > 50 ? 0 : 1, i, out));
    }
    scored.sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
    return [for (final s in scored) s.$3];
  }

  /// The card for a tapped word, or null when the dictionary has no reading of it. [before] is the
  /// line's text up to the word.
  /// The idiom the tapped word is part of, from either of its words: (기대를 걸다, the word places
  /// counted from the tapped one, as the line splits at spaces), or null. The verb is told by the
  /// noun before it; the noun by the verb after it, with at most two words between.
  /// (tools/dict/ko/ko_analyze.py, KoDict.idiom: keep the two in step.)
  (String, List<int>)? idiom(String word, {String? before, String? after}) {
    if (idioms.isEmpty) return null;
    final ctx = _context(before);
    final cands = read(word, before: before);
    final r = cands.isEmpty ? null : ctx[cands.first.lemma];
    if (r != null && r.$1.show) {
      final key = pairText(r.$2, r.$1.role, cands.first.lemma);
      if (idioms.containsKey(key)) return (key, [-r.$3, 0]);
    }
    final rows = _nounContext(word.replaceAll(_nonHangul, ''));
    if (rows.isEmpty) return null;
    final toks = (after ?? '').trim().isEmpty ? const <String>[] : after!.trim().split(_spaces);
    for (final (t, tok) in toks.take(3).indexed) {
      final next = tok.replaceAll(_nonHangul, '');
      for (final c in analyze(next).take(3)) {
        final found = rows[c.lemma];
        if (found == null || !found.$1.show) continue;
        if (found.$1.role == 'b' && (c.lemma == '것' || c.lemma == '거')) continue;
        final key = pairText(found.$2, found.$1.role, c.lemma);
        if (idioms.containsKey(key)) return (key, [0, t + 1]);
      }
      if (!_skip.contains(next)) break;
    }
    return null;
  }

  /// The idiom of either kind the tapped word is part of. One found by its text wins unless the pair reaches
  /// further: 말도 안 돼 is 말도 안 되다, not 말이 되다.
  (String, List<int>)? idiomIn(String word, {String? before, String? after}) {
    final pair = idiom(word, before: before, after: after), text = literalIdiom(word, before: before, after: after);
    if (pair == null || text == null) return pair ?? text;
    int reach(List<int> span) => span.reduce((a, b) => a > b ? a : b) - span.reduce((a, b) => a < b ? a : b);
    return reach(text.$2) >= reach(pair.$2) ? text : pair;
  }

  /// An idiom that keeps its form (낮이나 밤이나) the tapped word is part of: the line has its text
  /// as written from the start of a word, spaces aside, a verb at its end in any form (그저 그렇던). Its key and word
  /// places as [idiom] gives them, or null.
  (String, List<int>)? literalIdiom(String word, {String? before, String? after}) {
    if (_literal.isEmpty) return null;
    final w = word.replaceAll(_nonHangul, '');
    if (w.isEmpty) return null;
    final bWords = (before ?? '').trim().isEmpty ? const <String>[] : before!.trim().split(_spaces);
    final aWords = (after ?? '').trim().isEmpty ? const <String>[] : after!.trim().split(_spaces);
    // the line's words around the tapped one, as Hangul only, and the word each letter is in
    final words = [for (final x in bWords) x.replaceAll(_nonHangul, ''), w, for (final x in aWords) x.replaceAll(_nonHangul, '')];
    final at = bWords.length;
    final text = StringBuffer();
    final place = <int>[];
    for (final (i, x) in words.indexed) {
      text.write(x);
      place.addAll(List.filled(x.length, i - at));
    }
    final line = text.toString();
    (String, List<int>)? best;
    void take(String key, int from, int to) {
      final span = place.sublist(from, to).toSet().toList();
      if (span.contains(0) && (best == null || span.length > best!.$2.length)) best = (key, span);
    }

    for (final (key, k, verb) in _texts) {
      if (verb == null && k.length < 3 || !line.contains(k)) continue;
      final stem = verb?.substring(0, verb.length - 1);
      final plain = stem != null && (stem.length > 1 || const {'싶', '없', '같', '않'}.contains(stem));
      for (var i = line.indexOf(k); i >= 0; i = line.indexOf(k, i + 1)) {
        // 보고 싶다 is not in 해보고 싶어
        if (i > 0 && place[i] == place[i - 1]) continue;
        final end = i + k.length;
        if (verb == null) {
          take(key, i, end);
          continue;
        }
        // the verb in any form, on its own or written together: 말도 안 돼, 말도 안되는
        if (end >= line.length) continue;
        final to = place.lastIndexOf(place[end]) + 1;
        final said = line.substring(end, to);
        if (plain && said.startsWith(stem) || analyze(said).any((c) => c.lemma == verb)) take(key, i, to);
      }
    }
    return best;
  }

  /// The card for a tapped word. An idiom it is part of (기대 걸어봐도) gets the idiom's card, with
  /// the word's own entry under "more".
  /// The idiom's card comes first only when the line's translation shows the idiom's meaning;
  /// else the word's card does, with the idiom under "more" ([DictCard.idiom]). An idiom itself
  /// (기대를 걸다, as opened from there) gets its card.
  DictCard? card(String word, {String? translation, String? before, String? after}) {
    final asIdiom = word.trim().split(_spaces).join(' ');
    final whole = asIdiom.contains(' ') ? idioms[asIdiom] : null;
    if (whole case final meanings?) {
      return DictCard(word: asIdiom, headword: asIdiom, parts: const [], pos: phrase, meanings: meanings, lineIndex: lineIndex(meanings, translation));
    }
    final cands = read(word, translation: translation, before: before);
    final ki = idiomIn(word, before: before, after: after);
    if (ki != null && cands.isNotEmpty && !_shows(idioms[ki.$1]!, translation)) {
      final c = cands.first;
      return DictCard(
        word: word.replaceAll(_nonHangul, ''),
        headword: c.lemma,
        parts: c.parts,
        pos: c.senses.first.pos,
        meanings: c.senses.first.meanings,
        lineIndex: c.line,
        idiom: (ki.$1, idioms[ki.$1]!.first),
        others: _others(c, cands),
      );
    }
    if (ki != null) {
      final (key, span) = ki;
      final meanings = idioms[key]!;
      final c = cands.isEmpty ? null : cands.first;
      return DictCard(
        word: word.replaceAll(_nonHangul, ''),
        headword: key,
        parts: const [],
        pos: phrase,
        meanings: meanings,
        lineIndex: lineIndex(meanings, translation),
        own: c == null ? null : (c.lemma, c.senses.first.meanings[c.line ?? 0]),
        others: c == null ? const [] : _others(c, cands),
        span: span,
      );
    }
    if (cands.isEmpty) return null;
    final c = cands.first;
    return DictCard(
      word: word.replaceAll(_nonHangul, ''),
      headword: c.lemma,
      parts: c.parts,
      pos: c.senses.first.pos,
      meanings: c.senses.first.meanings,
      lineIndex: c.line,
      others: _others(c, cands),
    );
  }

  /// Another part of speech of the word (부르다 · full), then other words of its form (걷다 · walk).
  static List<(String, String)> _others(KoCandidate c, List<KoCandidate> cands) => [
        for (final h in c.senses.skip(1).take(1)) (c.lemma, h.meanings.first),
        for (final o in cands.skip(1).take(2)) (o.lemma, o.senses.first.meanings.first),
      ];

  /// Whether the line's English translation shows one of the idiom's meanings: the meaning as
  /// written, or each of its longer words at the start of a word of the translation (put hope in:
  /// "putting my hope in you"). A meaning of small words only (be it) has to be there as written.
  bool _shows(List<String> meanings, String? translation) {
    if (translation == null || translation.isEmpty) return false;
    if (lineIndex(meanings, translation) != null) return true;
    if (meaningIn != null) return false;
    final words = RegExp(r"[a-z']+").allMatches(translation.toLowerCase()).map((m) => m[0]!).toList();
    for (final m in meanings) {
      final keys = [for (final w in RegExp(r"[a-z']+").allMatches(m.toLowerCase())) if (w[0]!.length >= 3 && !_enStop.contains(w[0]) && !_enBlank.contains(w[0])) w[0]!];
      if (keys.isEmpty) continue;
      if (keys.every((k) => words.any((w) => w.startsWith(k.length > 4 ? k.substring(0, k.length - 1) : k)))) return true;
    }
    return false;
  }

  /// Words of an idiom's English that stand for others: "miss someone" is "I miss you".
  static const _enBlank = {'someone', "someone's", 'something', "one's", 'oneself'};

  /// The idiom meaning the line's translation uses, if any.
  /// The place in [meanings] of the one the [translation] says.
  int? lineIndex(List<String> meanings, String? translation) {
    if (translation == null || translation.isEmpty) return null;
    if (meaningIn case final found?) {
      final i = meanings.indexWhere((m) => found(m, translation));
      return i < 0 ? null : i;
    }
    final t = translation.toLowerCase();
    final i = meanings.indexWhere((m) => t.contains(m.toLowerCase()));
    if (i >= 0) return i;
    final b = meanings.indexWhere((m) => m.toLowerCase().split(' ').any(_enBlank.contains) && _shows([m.toLowerCase().split(' ').where((w) => !_enBlank.contains(w)).join(' ')], translation));
    return b < 0 ? null : b;
  }
}

const _enStop = {
  'the', 'a', 'an', 'to', 'of', 'and', 'or', 'be', 'is', 'are', 'was', 'were', 'it', 'i', 'you', 'he', 'she', 'we',
  'they', 'my', 'your', 'me', 'him', 'her', 'us', 'them', 'in', 'on', 'at', 'for', 'with', 'as', 'by',
};
/// The small word of a phrasal verb.
const _enParticles = {'up', 'down', 'out', 'off', 'away', 'back', 'over'};
final _enToken = RegExp(r"[a-z']+");

/// The text of [line] before [word], when the word is in it exactly once; else null.
String? textBefore(String? line, String word) {
  final w = word.trim();
  if (line == null || w.isEmpty) return null;
  final at = line.indexOf(w);
  return at < 0 || line.indexOf(w, at + 1) >= 0 ? null : line.substring(0, at);
}

Iterable<String> englishTokens(String s) => _enToken.allMatches(s.toLowerCase()).map((m) => m[0]!).where((t) => !_enStop.contains(t));

/// Crude English stem so "lifted" meets "lift" and "coming" meets "come".
String stemEnglish(String t) {
  if (const {'goes', 'going', 'gone', 'went'}.contains(t)) return 'go'; // too short for the rules below
  for (final (suf, rep) in const [('ies', 'y'), ('ing', ''), ('ed', ''), ('es', ''), ('s', '')]) {
    if (t.endsWith(suf) && t.length - suf.length >= (suf == 'ies' ? 2 : 3) && !(suf == 's' && t.endsWith('ss'))) {
      t = t.substring(0, t.length - suf.length) + rep;
      if (rep.isEmpty && (suf == 'ing' || suf == 'ed') && t.length >= 3 && t[t.length - 1] == t[t.length - 2] && !'aeiouls'.contains(t[t.length - 1])) {
        t = t.substring(0, t.length - 1);
      }
      break;
    }
  }
  return t.length > 3 && t.endsWith('e') ? t.substring(0, t.length - 1) : t;
}

// ───────────────────────────── English -> Korean ─────────────────────────────

class EnDict {
  /// word -> {b: base form, f: inflection name, p: part of speech, m: meanings}; a phrase (give up)
  /// is a key with a space: {p: 숙어, m: meanings, h: how it is written when not as the key
  /// (used to), x: words that may not follow it (look up | at), g: words of which one has to stand inside it
  /// (do me wrong, not do wrong), a: words of which one has to stand right before it (what | on earth), v: words that
  /// may not (what | kind of), n: forms of its words that don't count (got to), c: it opens (s) or ends (e) a
  /// clause (see you)}.
  final Map<String, dynamic> entries;

  /// The part of speech a phrase's card names, and how a meaning is found in the line's translation:
  /// Korean, unless the meanings are in another language (en_spanish.dart).
  final String phrase;
  final bool Function(String meaning, String translation) meaningIn;
  EnDict(this.entries, {this.phrase = '숙어', this.meaningIn = koreanMeaningIn});

  static final _letters = RegExp(r"[^a-z']");
  static const _clitics = ["n't", "'re", "'ll", "'ve", "'d", "'m", "'s"];

  /// The dictionary key a lyric word is found under: fussin' -> fussing, girl's -> girl.
  String? key(String word) {
    var w = word.toLowerCase().replaceAll('’', "'").replaceAll(_letters, '');
    w = w.replaceAll(RegExp(r"^'+"), '');
    if (w.isEmpty) return null;
    bool has(String k) => entries.containsKey(k);
    // sung spellings the word list reads as other words: wit' you is with you, not 재치
    if (_sung[w] case final k? when has(k)) return k;
    if (has(w)) return w;
    if (w.endsWith("in'") && has('${w.substring(0, w.length - 1)}g')) return '${w.substring(0, w.length - 1)}g';
    final bare = w.replaceAll(RegExp(r"'+$"), '');
    if (has(bare)) return bare;
    for (final c in _clitics) {
      if (w.endsWith(c) && has(w.substring(0, w.length - c.length))) return w.substring(0, w.length - c.length);
    }
    return null;
  }

  static const _sung = {'wit': 'with', "wit'": 'with'};

  // ── Phrases ── (tools/dict/en_phrases.py, Matcher: keep the two in step)

  /// Short words that may stand inside a phrase: give it up, let me go.
  static const _gap = {
    'it', 'you', 'me', 'him', 'her', 'them', 'us', 'this', 'that', 'em', "'em", 'yourself', 'myself', 'himself', 'herself',
    'ourselves', 'themselves', 'one', 'everything', 'something', 'nothing', 'all', 'ya', 'u', "y'all", 'somebody', 'someone',
    'anybody', 'anyone', 'everybody',
  };
  static const _maxGap = 2;
  static const _possessive = {'my', 'your', 'his', 'her', 'our', 'their', 'its', 'ya'};
  static const _reflexive = {'myself', 'yourself', 'himself', 'herself', 'ourselves', 'themselves', 'itself', 'yourselves'};

  /// A word of the line as phrases are matched: lowercased letters and apostrophes, no quotes around.
  static String token(String w) => w.toLowerCase().replaceAll('’', "'").replaceAll(_letters, '').replaceAll(RegExp(r"^'+|'+$"), '');

  late final Map<String, List<List<String>>> _byFirst = () {
    final out = <String, List<List<String>>>{};
    for (final k in entries.keys) {
      if (!k.contains(' ')) continue;
      final ws = k.split(' ');
      (out[ws.first] ??= []).add(ws);
    }
    for (final v in out.values) {
      v.sort((a, b) => b.length.compareTo(a.length));
    }
    return out;
  }();

  String _base(String t) {
    // foldin' up is fold up, also where the list has folding alone
    final e = entries[t] ?? (t.length > 4 && t.endsWith('in') ? entries['${t}g'] : null);
    return e is Map && !t.contains(' ') ? (e['b'] as String? ?? t) : t;
  }

  bool _wordOk(String want, String tok, String base) => switch (want) {
        "one's" || "someone's" => _possessive.contains(tok),
        'oneself' => _reflexive.contains(tok),
        _ => tok == want || base == want,
      };

  /// Phrasal verbs whose object may be a noun in the middle: turn the music up.
  static const _parts = {
    'turn up', 'turn down', 'turn on', 'turn off', 'take off', 'put on', 'put down', 'pick up', 'throw away', 'shut down',
    'let down', 'give away', 'bring back', 'burn down', 'tear down', 'light up', 'call off', 'cut off', 'lock up',
  };
  static const _determiner = {'the', 'my', 'your', 'his', 'her', 'our', 'their', 'this', 'that', 'these', 'those'};

  /// Where the small word [want] of a phrasal verb at [i] stands after its object, a determiner and a
  /// noun or two. Only where a clause [ends] with it: "turn the lights down low" says something else.
  static int? _pastObject(List<String> toks, List<bool> ends, int i, String want) {
    if (i + 1 >= toks.length || ends[i] || !_determiner.contains(toks[i + 1])) return null;
    for (var j = i + 2; j < toks.length && j <= i + 4; j++) {
      if (ends[j - 1]) return null;
      if (toks[j] == want) return j > i + 2 && ends[j] ? j : null;
    }
    return null;
  }

  /// Words before which a clause may be said to open: oh see you, and that's all.
  static const _opening = {'oh', 'well', 'and', 'but', 'so', 'yeah', 'okay', 'ok', 'no', 'hey', 'now', 'baby'};

  (String, List<int>)? _matchAt(List<String> toks, List<String> bases, List<bool> ends, int i) {
    var cands = _byFirst[bases[i]] ?? const <List<String>>[];
    if (toks[i] != bases[i] && _byFirst.containsKey(toks[i])) {
      cands = [...cands, ..._byFirst[toks[i]]!]..sort((a, b) => b.length.compareTo(a.length));
    }
    (String, List<int>)? best;
    for (final ws in cands) {
      if (best != null && ws.length <= best.$1.split(' ').length) break;
      var at = i;
      final idx = [i];
      var ok = true;
      for (final want in ws.skip(1)) {
        int? found = at == i && ws.length == 2 && _parts.contains('${ws[0]} $want') ? _pastObject(toks, ends, i, want) : null;
        for (var j = at + 1; found == null && j < toks.length && j <= at + 1 + _maxGap; j++) {
          if (_wordOk(want, toks[j], bases[j])) {
            found = j;
            break;
          }
          if (!_gap.contains(toks[j])) break;
        }
        if (found == null) {
          ok = false;
          break;
        }
        idx.add(found);
        at = found;
      }
      if (!ok) continue;
      final entry = entries[ws.join(' ')] as Map?;
      // it means something else with nobody inside: they do me wrong, but "do wrong"
      if (entry?['g'] case final List inside when !toks.sublist(i, at).any(inside.contains)) continue;
      // a phrase read literally: look up | at the sky
      final notBefore = entry?['x'] as List?;
      if (notBefore != null && at + 1 < toks.length && !ends[at] && notBefore.contains(toks[at + 1])) continue;
      final before = i == 0 ? '' : toks[i - 1];
      if (entry?['a'] case final List need when !need.contains(before)) continue;
      if (entry?['v'] case final List not when not.contains(before)) continue;
      if (entry?['n'] case final List not when idx.any((j) => not.contains(toks[j]))) continue;
      if (entry?['c'] case final String clause) {
        if (clause.contains('s') && before.isNotEmpty && !ends[i - 1] && !_opening.contains(before)) continue;
        if (clause.contains('e') && at + 1 < toks.length && !ends[at]) continue;
      }
      best = (ws.join(' '), idx);
    }
    return best;
  }

  /// The phrases of a line split at spaces, not overlapping, the longer first: (key, word places).
  List<(String, List<int>)> phrases(List<String> words) {
    final toks = [for (final w in words) token(w)];
    final bases = [for (final t in toks) _base(t)];
    final ends = [for (final (i, w) in words.indexed) i == words.length - 1 || RegExp(r'[,.!?;:)]["”’]*$').hasMatch(w)];
    final cands = <(String, List<int>)>[];
    for (var i = 0; i < toks.length; i++) {
      if (toks[i].isEmpty) continue;
      if (_matchAt(toks, bases, ends, i) case final m?) cands.add(m);
    }
    cands.sort((a, b) => a.$2.length != b.$2.length ? b.$2.length.compareTo(a.$2.length) : a.$2.first.compareTo(b.$2.first));
    final used = <int>{};
    final out = <(String, List<int>)>[];
    for (final m in cands) {
      final range = {for (var k = m.$2.first; k <= m.$2.last; k++) k};
      if (range.any(used.contains)) continue;
      used.addAll(range);
      out.add(m);
    }
    return out..sort((a, b) => a.$2.first.compareTo(b.$2.first));
  }

  /// The phrase the word at [index] of [words] is part of.
  (String, List<int>)? phraseAt(List<String> words, int index) {
    for (final m in phrases(words)) {
      if (m.$2.contains(index)) return m;
    }
    return null;
  }

  static final _spaces = RegExp(r'\s+');

  /// The card for a tapped word. With the line around it ([before], [after]), a phrase the word
  /// is part of (give you up) gets the phrase's card. The meaning the line's Korean translation
  /// uses is marked, not moved. An idiom that is [literal] in the line, its words meaning just what they say
  /// (left on the table), gives way to the word's card.
  DictCard? card(String word, {String? translation, String? before, String? after, bool Function(String idiom)? literal}) {
    if (before != null || after != null) {
      final pre = (before ?? '').trim().isEmpty ? <String>[] : (before ?? '').trim().split(_spaces);
      final post = (after ?? '').trim().isEmpty ? <String>[] : (after ?? '').trim().split(_spaces);
      final words = [...pre, word.trim(), ...post];
      if (phraseAt(words, pre.length) case (final k, final idx)) {
        final e = entries[k] as Map<String, dynamic>;
        final meanings = [for (final m in (e['m'] as List? ?? const [])) m as String];
        final at = _lineIndex(meanings, translation);
        // one of several meanings that the translation shows stays: the AI may have been asked about another
        final out = (literal?.call((e['h'] as String?) ?? k) ?? false) && !(at != null && meanings.length > 1);
        if (meanings.isNotEmpty && !out) {
          final own = card(word, translation: translation);
          return DictCard(
            word: word.replaceAll(RegExp(r"[^\p{L}'’]", unicode: true), ''),
            headword: (e['h'] as String?) ?? k,
            parts: const [],
            pos: (e['p'] as String?) ?? phrase,
            meanings: meanings,
            lineIndex: at,
            // the tapped word's own meaning, under "more": give · 주다
            own: own == null ? null : (own.headword, own.meanings.first),
            span: [for (final i in idx) i - pre.length],
          );
        }
      }
    }
    final k = key(word);
    if (k == null) return null;
    final e = entries[k] as Map<String, dynamic>;
    var meanings = [for (final m in (e['m'] as List? ?? const [])) m as String];
    if (meanings.isEmpty) {
      final base = e['b'] as String?;
      final be = base == null ? null : entries[base] as Map<String, dynamic>?;
      meanings = [for (final m in (be?['m'] as List? ?? const [])) m as String];
    }
    if (meanings.isEmpty) return null;
    final base = e['b'] as String?;
    return DictCard(
      word: word.replaceAll(RegExp(r"[^\p{L}'’]", unicode: true), ''),
      headword: base ?? k,
      parts: const [],
      form: base == null ? null : e['f'] as String?,
      pos: (e['p'] as String?) ?? '',
      meanings: meanings,
      lineIndex: _lineIndex(meanings, translation),
      forms: phrase == '숙어' ? _forms(base ?? k) : const [],
    );
  }

  List<EnForm> _forms(String head) {
    final e = entries[head] as Map<String, dynamic>?;
    if (e == null) return const [];
    return englishForms(head, (e['p'] as String?) ?? '', [for (final m in (e['m'] as List? ?? const [])) m as String],
        (form) => (entries[form] as Map<String, dynamic>?)?['b'] as String?);
  }

  int? _lineIndex(List<String> meanings, String? translation) {
    if (translation == null || translation.isEmpty) return null;
    final i = meanings.indexWhere((m) => meaningIn(m, translation));
    return i < 0 ? null : i;
  }
}

/// Whether a Korean meaning ("잡다", "호들갑 떨다") shows up in a Korean translation line, in any of its
/// forms (올리다: 올려, 올린) or as a word that says the same (기르다: 키우는).
/// A one-syllable verb stem (잡) counts only at the start of a word, and not the commonest ones.
bool koreanMeaningIn(String meaning, String translation) {
  const tooCommon = {'가', '하', '되', '보', '오', '이', '주', '나', '자', '서', '사', '내', '두', '지', '있', '없', '말', '알'};
  bool starts(String t) => RegExp('(^|\\s)${RegExp.escape(t)}').hasMatch(translation);
  bool noun(String t) =>
      RegExp('(^|\\s)${RegExp.escape(t)}(과|와|을|를|이|가|은|는|의|도|만|에|로|으로|처럼|이야|이지)?(\\s|[,.!?]|\$)').hasMatch(translation);
  for (final same in [meaning, ...?_sameKorean[meaning]]) {
    for (var t in same.replaceAll(RegExp(r'[~()\[\]·]'), ' ').split(RegExp(r'\s+'))) {
      if (t.isEmpty) continue;
      var verb = false;
      // 덕분에: 덕분이었지
      if (const {'덕분에', '때문에', '대신에'}.contains(t)) t = t.substring(0, t.length - 1);
      if (t.endsWith('하다') && t.length > 3) {
        t = t.substring(0, t.length - 2);
      } else if (t.endsWith('다') && t.length >= 2) {
        t = t.substring(0, t.length - 1);
        verb = true;
      }
      if (t.length >= 2) {
        if (translation.contains(t)) return true;
        if (verb && koreanStemForms(t).any(starts)) return true;
        // 뻔한: 뻔해졌어. 잘못된: 잘못돼
        final stem = t.substring(0, t.length - 1);
        if (!verb && t.endsWith('한') && const ['하', '해', '했', '할', '함'].any((e) => starts('$stem$e'))) return true;
        if (!verb && t.endsWith('된') && const ['되', '돼', '됐', '될'].any((e) => starts('$stem$e'))) return true;
        if (!verb && t.endsWith('스러운') && starts(t.substring(0, t.length - 1))) return true;
      } else if (t.length == 1 && verb && !tooCommon.contains(t)) {
        // 켰, 썼: the past alone, as the other forms are the start of other words too (친구, 커피)
        if (starts(t) || koreanStemForms(t, pastOnly: true).any(starts)) return true;
      } else if (t.length == 1 && !verb && t == same.trim() && noun(t)) {
        return true; // 살: 살과 피
      }
    }
  }
  return false;
}

/// Verbs and words a translation uses for one another. 키다 is how 켜다 is often written.
const _sameGroups = [
  ['기르다', '키우다'],
  ['켜다', '키다', '틀다'],
  ['소리를 키우다', '볼륨을 높이다', '음악을 틀다'],
  ['예쁘다', '이쁘다', '아름답다'],
  ['무섭다', '두렵다'],
  ['원하다', '바라다'],
  ['말하다', '얘기하다', '이야기하다'],
  ['바라보다', '쳐다보다'],
  ['숨기다', '감추다'],
  ['그리워하다', '그립다'],
  ['혼자', '홀로'],
  ['항상', '언제나', '늘'],
  ['진짜', '정말'],
  ['마음', '맘'],
];
final Map<String, List<String>> _sameKorean = {
  for (final g in _sameGroups)
    for (final w in g) w: [for (final o in g) if (o != w) o],
};

/// How the stem of a Korean verb starts its other forms: 올리 → 올린, 올릴, 올려, 올렸; 부르 → 불러; 아름답 → 아름다운.
Set<String> koreanStemForms(String stem, {bool pastOnly = false}) {
  const a = 0, eo = 4, yeo = 6, o = 8, wa = 9, wae = 10, oe = 11, u = 13, wo = 14, eu = 18, i = 20;
  const noFinal = 0, n = 4, l = 8, m = 16, b = 17, ss = 20;
  final c = stem.runes.last - 0xAC00;
  if (c < 0 || c >= 11172) return const {};
  final head = stem.substring(0, stem.length - 1);
  final lead = c ~/ 588, vowel = c % 588 ~/ 28, last = c % 28;
  String syl(int lead, int vowel, int last) => String.fromCharCode(0xAC00 + lead * 588 + vowel * 28 + last);
  // 아 after ㅏ or ㅗ, else 어: 바빠, 예뻐
  final before = head.isEmpty ? -1 : head.runes.last - 0xAC00;
  final bright = before >= 0 && const {a, o}.contains(before % 588 ~/ 28);
  final out = <String>{};
  void past(String head, int lead, int vowel) => out.addAll([if (!pastOnly) head + syl(lead, vowel, noFinal), head + syl(lead, vowel, ss)]);
  if (last == noFinal) {
    if (!pastOnly) out.addAll([for (final f in const [n, l, m, b]) head + syl(lead, vowel, f)]);
    if (vowel == eu && lead == 5 && before >= 0 && before % 28 == 0) {
      past(head.substring(0, head.length - 1) + String.fromCharCode(head.runes.last + l), 5, bright ? a : eo); // 부르 → 불러
    } else {
      past(head, lead, switch (vowel) { i => yeo, o => wa, u => wo, oe => wae, eu => bright ? a : eo, _ => vowel });
    }
  } else if (!pastOnly) {
    if (last == l) out.addAll([for (final f in const [noFinal, n, b]) head + syl(lead, vowel, f)]); // 만들 → 만드는, 만든
    if (last == b) out.addAll([for (final x in const ['우', '운', '울', '워', '웠', '와', '왔']) head + syl(lead, vowel, noFinal) + x]); // 아름다운
    if (last == 7) out.add(head + syl(lead, vowel, l)); // 깨닫 → 깨달아
  }
  return out;
}
