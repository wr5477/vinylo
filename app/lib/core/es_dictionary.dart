import 'dictionary.dart';
import 'english_match.dart';
import 'es_english.dart';

/// Word cards for Spanish songs: Spanish -> Korean (QA #129). The dictionary is built offline by
/// tools/dict/es and shipped as gzip JSON in assets/dict. Spanish bends its words a lot, so a sung
/// word is first led back to the one in the dictionary: quiero -> querer, dámelo -> dar + me + lo,
/// pa' -> para, enamorao -> enamorado -> enamorar.
/// For a reader of English the same dictionary has English meanings; see es_english.dart.

/// One way to read a sung word.
class EsReading {
  /// The word in the dictionary: querer for quiero.
  final String headword;

  /// The verb and the pronouns written onto it: [dar, me, lo] for dámelo.
  final List<String> parts;

  /// What form of the headword it is, in Korean: 현재 · 나 for quiero.
  final String form;
  const EsReading(this.headword, {this.parts = const [], this.form = ''});

  @override
  bool operator ==(Object other) => other is EsReading && other.headword == headword;
  @override
  int get hashCode => headword.hashCode;
}

class EsDict {
  /// word -> {p: part of speech in Korean, m: meanings, g: its article (el, la), s: who wrote the
  /// meanings (2: AI for this app, 1: AI in the source, none: Wiktionary)}; a phrase (sin embargo) is
  /// a key with a space.
  final Map<String, dynamic> entries;

  /// A form -> the words it belongs to, with what form it is.
  final Map<String, List<(String, String)>> forms;

  /// Forms two words share, the likelier first: ven is venir before ver.
  final Map<String, List<String>> _first;

  /// Words that are nouns of their own but in songs mostly a verb's form: amo (주인) is amar.
  final Set<String> _verb;

  /// Sung spellings: pa -> para, to -> todo.
  final Map<String, String> _sung;

  /// Phrases often sung word for word (voy a ver): their card comes first only when the line's
  /// translation shows the phrase's meaning.
  final Set<String> _weak;

  /// The meanings are English, and so are the cards.
  final bool english;

  EsDict._(this.entries, this.forms, this._first, this._verb, this._sung, this._weak, this.english);

  /// [english]: the meanings of es_en.json.gz, to go with the words of es_ko.json.gz ([d]).
  factory EsDict.fromJson(Map<String, dynamic> d, {Map<String, dynamic>? english}) {
    final labels = [for (final l in d['l'] as List) l as String];
    final forms = <String, List<(String, String)>>{};
    (d['f'] as Map<String, dynamic>).forEach((lemma, row) {
      for (final f in (row as String).split(',')) {
        final at = f.indexOf(' ');
        (forms[at < 0 ? f : f.substring(0, at)] ??= []).add((lemma, at < 0 ? '' : labels[int.parse(f.substring(at + 1))]));
      }
    });
    Set<String> strings(Object? l) => {for (final x in (l ?? const []) as List) x as String};
    return EsDict._(
      english == null ? d['e'] as Map<String, dynamic> : esEntriesInEnglish(d['e'] as Map<String, dynamic>, english),
      forms,
      {for (final MapEntry(:key, :value) in (d['first'] as Map<String, dynamic>).entries) key: [for (final x in value as List) x as String]},
      strings(d['verb']),
      (d['sung'] as Map<String, dynamic>).cast<String, String>(),
      strings(d['weak']),
      english != null,
    );
  }

  static final _outside = RegExp(r"[^a-záéíóúüñ']");
  static final _spaces = RegExp(r'\s+');

  /// The word as it is looked up: lowercase, its letters and apostrophes only.
  static String token(String w) => w.toLowerCase().replaceAll(RegExp("[’´`]"), "'").replaceAll(_outside, '');

  static const _plain = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u'};
  static String unaccent(String s) => s.replaceAllMapped(RegExp('[áéíóú]'), (m) => _plain[m[0]]!);

  /// Words by their letters without accents, for lyrics typed without them: corazon, asi.
  late final Map<String, String> _bare = () {
    final out = <String, String>{};
    for (final k in forms.keys.followedBy(entries.keys)) {
      if (k.contains(' ')) continue;
      final b = unaccent(k);
      if (b != k) out[b] = k;
    }
    return out;
  }();

  bool _known(String w) => entries.containsKey(w) || forms.containsKey(w);
  String _pos(String w) => (entries[w] as Map?)?['p'] as String? ?? '';

  /// A word's part of speech as the dictionary has it, in Korean whatever the cards' language.
  String kind(String headword) => _pos(headword);
  static final _infinitive = RegExp(r'(ar|er|ir|ír)$');
  bool _isVerb(String w) => _infinitive.hasMatch(w) && _pos(w).contains('동사');

  bool has(String word) => readings(word).isNotEmpty;

  /// Every way to read a lyric word on its own, the likeliest first.
  List<EsReading> readings(String word) {
    final out = _readings(word);
    if (out.isNotEmpty || !word.contains(_pieces)) return out;
    final longest = word.split(_pieces).reduce((a, b) => b.length > a.length ? b : a);
    return token(longest).length < 3 ? out : _readings(longest);
  }

  List<EsReading> _readings(String word) {
    final w = token(word);
    final bare = w.replaceAll("'", '');
    if (bare.isEmpty) return const [];
    // pa', to', 'toy: always the short form, never a rare word spelled the same
    final full = _sung[w] ?? _sung[bare];
    if (full != null && full != bare) {
      return [for (final r in _direct(full)) EsReading(r.headword, parts: r.parts, form: ['$full의 줄임', if (r.form.isNotEmpty) r.form].join(' · '))];
    }
    // pa'bajo, pa'cá, pa'mí: para and the word it is written onto
    if (RegExp(r"^pa'(?=.)").hasMatch(w)) {
      final rest = w.substring(3);
      // pa'bajo is abajo, not bajo
      for (final k in [if (const {'bajo', 'fuera', 'dentro'}.contains(rest)) 'a$rest', rest, 'a$rest', 'ade$rest']) {
        final out = k.length > 1 && _known(k) ? _direct(k) : const <EsReading>[];
        if (out.isNotEmpty) return [for (final r in out) EsReading(r.headword, parts: r.parts, form: 'para $k의 줄임')];
      }
    }
    for (final k in _spellings(w, bare)) {
      final out = _direct(k);
      if (out.isNotEmpty) return out;
    }
    return const [];
  }

  /// A word said in pieces: di-dispara, reggaetón-tón-tón, bai-bailar. Its longest piece is the word.
  static final _pieces = RegExp(r'[-‐–]+');

  /// The word and what it may stand for, in the order they are tried.
  Iterable<String> _spellings(String w, String bare) sync* {
    if (w.contains("'")) {
      // a letter sung away: vamo' -> vamos, verda' -> verdad, e'to -> esto
      final v = w.replaceAll(RegExp(r"^'+"), '');
      for (final c in const ['s', 'd', 'r', 'da']) {
        final t = v.replaceAll("'", c);
        if (_known(t)) yield t;
        if (_bare[t] case final b?) yield b;
        final plain = unaccent(t); // usté' -> usted, ciudá' -> ciudad
        if (plain != t && _known(plain)) yield plain;
        if (c == 's' && _pronouns(t) != null) yield t; // quedarno' -> quedarnos
      }
    }
    yield bare;
    // cansao -> cansado, perdío -> perdido
    final m = RegExp(r'^(.+)(ao|aos|ío|íos|ía)$').firstMatch(bare);
    if (m != null) yield '${m[1]}${const {'ao': 'ado', 'aos': 'ados', 'ío': 'ido', 'íos': 'idos', 'ía': 'ida'}[m[2]]}';
    // pegaíto -> pegadito -> pegado
    final small = RegExp(r'^(.+)a[ií]t([oa]s?)$').firstMatch(bare);
    if (small != null) yield '${small[1]}adit${small[2]}';
    if (_bare[bare] case final b?) yield b;
    // nooo -> no, bebééé -> bebé
    final short = bare.replaceAllMapped(RegExp(r'(.)\1{2,}'), (x) => x[1]!);
    if (short != bare) {
      yield short;
      if (_bare[short] case final b?) yield b;
    }
    // an accent where none is written: tí, mudarémos; an s not even marked: estamo, ustede, volvimo
    final plain = unaccent(bare);
    if (plain != bare && _known(plain)) yield plain;
    if (bare.length >= 5 && RegExp(r'[aeo]$').hasMatch(bare)) {
      if (_known('${bare}s')) yield '${bare}s';
      if (_bare['${bare}s'] case final b?) yield b;
    }
    // tú quitastes, as many say it
    if (bare.length > 6 && bare.endsWith('stes')) yield bare.substring(0, bare.length - 1);
    // caja'e pollo: caja de
    final of = RegExp(r"^(.{2,})'e$").firstMatch(w)?[1];
    if (of != null) yield of;
    // kiero, trankila; then one letter that sounds the same: nesesito, recoje
    if (bare.contains('k')) {
      final c = bare.replaceAllMapped(RegExp('k([ei])'), (x) => 'qu${x[1]}').replaceAll('k', 'c');
      yield c;
      if (_bare[c] case final b?) yield b;
    }
    if (bare.length >= 6) {
      for (var i = 0; i < bare.length; i++) {
        for (final o in _same[bare[i]] ?? const <String>[]) {
          final t = bare.replaceRange(i, i + 1, o);
          if (_known(t)) yield t;
          if (_bare[t] case final b?) yield b;
        }
      }
    }
  }

  static const _same = {'b': ['v'], 'v': ['b'], 's': ['c', 'z'], 'c': ['s'], 'z': ['s', 'c'], 'j': ['g'], 'g': ['j']};

  List<EsReading> _direct(String w) {
    final out = <EsReading>[];
    void add(EsReading r) {
      if (entries.containsKey(r.headword) && !out.contains(r)) out.add(r);
    }

    final own = entries.containsKey(w);
    final split = _pronouns(w);
    final belongs = forms[w] ?? const <(String, String)>[];
    final verbFirst = _verb.contains(w);
    if (own && !verbFirst) add(EsReading(w));
    if (split != null && (belongs.isEmpty || _first.containsKey(w))) add(split);
    for (final (lemma, form) in belongs) {
      if (verbFirst && !_isVerb(lemma)) continue;
      add(EsReading(lemma, form: form));
    }
    if (split != null) add(split);
    if (own) add(EsReading(w));
    for (final (lemma, form) in belongs) {
      add(EsReading(lemma, form: form));
    }
    if (out.isEmpty) {
      if (_small(w) case final r?) add(r);
    }
    if (_first[w] case final order?) {
      int at(EsReading r) => order.contains(r.headword) ? order.indexOf(r.headword) : 9;
      final list = out.indexed.toList()..sort((a, b) => at(a.$2) != at(b.$2) ? at(a.$2) - at(b.$2) : a.$1 - b.$1);
      return [for (final x in list) x.$2];
    }
    return out;
  }

  /// What the pronouns on a verb's end mean.
  static const _pronoun = {
    'me': '나를·나에게', 'te': '너를·너에게', 'se': '자신을·그에게', 'nos': '우리를·우리에게', 'os': '너희를·너희에게',
    'lo': '그것을', 'la': '그것을·그녀를', 'los': '그것들을', 'las': '그것들을', 'le': '그에게', 'les': '그들에게',
  };
  static final _ending = RegExp(r'^(.{2,}?)((?:me|te|se|nos|os)?)(me|te|se|nos|os|lo|la|los|las|le|les)$');

  /// A verb with pronouns on its end: dámelo, quererte, besándote, vámonos.
  EsReading? _pronouns(String w) {
    final m = _ending.firstMatch(w);
    if (m == null) return null;
    for (final (stem, tail) in [if (m[2]!.isNotEmpty) (m[1]!, [m[2]!, m[3]!]), ('${m[1]}${m[2]}', [m[3]!])]) {
      final b = unaccent(stem);
      String? verb, form;
      if (_isVerb(stem) || _isVerb(b)) {
        verb = _isVerb(stem) ? stem : b;
        form = '';
      } else {
        // a command, or -ndo; vámonos has lost the s of vamos
        // (detente: detén; contame: contá, as they say vos in Argentina)
        for (final k in {stem, b, if (tail.first == 'nos') '${b}s', ?_bare[b]}) {
          final order = _first[k];
          final hits = [
            for (final (lemma, f) in forms[k] ?? const <(String, String)>[])
              // decime, mentime: vos again, whose decí is spelled as the past's
              if (_isVerb(lemma) && k.endsWith('í') && k.length > 2 && RegExp(r'(er|ir|ír)$').hasMatch(lemma))
                (lemma, '명령 · 너')
              else if (_isVerb(lemma) && (f.contains('명령') || f.contains('~하면서') || f.contains('접속법'))) (lemma, f),
          ];
          if (hits.isEmpty) continue;
          final best = order == null ? hits.first : (hits.toList()..sort((x, y) => _rank(order, x.$1) - _rank(order, y.$1))).first;
          // vete is ir, though ve alone may be ver
          final pick = w == 'vete' || w == 'vámonos' ? hits.firstWhere((h) => h.$1 == 'ir', orElse: () => best) : best;
          verb = pick.$1;
          form = pick.$2.split(' / ').firstWhere((x) => x.contains('명령') || x.contains('~하면서'), orElse: () => pick.$2);
          break;
        }
      }
      if (verb != null) return EsReading(verb, parts: [verb, for (final p in tail) '$p(${_pronoun[p]})'], form: form!);
    }
    return null;
  }

  static int _rank(List<String> order, String w) => order.contains(w) ? order.indexOf(w) : 9;

  /// besitos -> beso, nochecita -> noche, buenísimo -> bueno.
  EsReading? _small(String w) {
    final m = RegExp(r'^(.{2,}?)(c?it|ísim)([oa])(s?)$').firstMatch(w);
    if (m == null) return null;
    final form = m[2] == 'ísim' ? '아주 ~한' : '작고 귀여운 말';
    final stems = {m[1]!, if (m[1]!.endsWith('qu')) '${m[1]!.substring(0, m[1]!.length - 2)}c', if (m[1]!.endsWith('gu')) m[1]!.substring(0, m[1]!.length - 1)};
    for (final s in stems) {
      for (final t in ['$s${m[3]}', '${s}o', '${s}a', '${s}e', s]) {
        for (final k in [t, ?_bare[t]]) {
          if (entries.containsKey(k)) return EsReading(k, form: form);
          if (k.endsWith('o') && forms[k]?.firstOrNull?.$2 == '과거분사') return EsReading(forms[k]!.first.$1, form: form); // mojadito -> mojar
        }
      }
    }
    return null;
  }

  // ── Which reading the line means ──

  static const _beforeVerb = {'me', 'te', 'se', 'nos', 'os', 'le', 'les', 'yo', 'tú', 'no', 'él', 'ella', 'usted', 'ya', 'que', 'si', 'quien'};
  static const _beforeNoun = {
    'el', 'un', 'una', 'unos', 'unas', 'mi', 'tu', 'su', 'mis', 'tus', 'sus', 'este', 'esta', 'ese', 'esa', 'del', 'al', 'cada', 'otro', 'otra',
    'algún', 'ningún', 'nuestro', 'nuestra', 'de', 'con', 'sin', 'mucho', 'mucha', 'tanto', 'tanta', 'gran', 'buen', 'los', 'las', 'la',
  };
  static const _have = {'he', 'has', 'ha', 'hemos', 'han', 'había', 'habías', 'habían', 'haber', 'habré', 'habría', 'haya', 'hayas', 'hubiera', 'hubieras'};

  /// [readings], with the one the line means first: te amo is amar, un beso is beso; then by the
  /// line's translation.
  List<EsReading> read(String word, {String? translation, String? before}) {
    final all = readings(word);
    if (all.length < 2) return all;
    int? pick;
    final words = (before ?? '').trim().isEmpty ? const <String>[] : before!.trim().split(_spaces);
    final prev = words.isEmpty ? '' : token(words.last);
    // a mark between the two breaks them apart: "no, amor"
    final joined = words.isNotEmpty && RegExp(r"[\p{L}'’]$", unicode: true).hasMatch(words.last);
    if (joined) {
      bool verbForm(EsReading r) => _isVerb(r.headword) && r.form.isNotEmpty && (r.form.contains(' · ') || r.form.contains('현재'));
      if (_have.contains(prev)) {
        pick = all.indexWhere((r) => _isVerb(r.headword) && r.form.contains('과거분사'));
      } else if (_beforeVerb.contains(prev)) {
        pick = all.indexWhere(verbForm);
        // te fuiste, se fue: irse, never ser
        if (const {'me', 'te', 'se', 'nos', 'os'}.contains(prev) && all.any((r) => r.headword == 'ir')) pick = all.indexWhere((r) => r.headword == 'ir');
        if (prev == 'que' || prev == 'si' || prev == 'no' || prev == 'ya') pick = _verb.contains(token(word)) ? pick : -1;
      } else if (_beforeNoun.contains(prev)) {
        // only against a verb: "sin tu" stays tu
        pick = !_isVerb(all.first.headword) ? 0 : all.indexWhere((r) => !_isVerb(r.headword) && RegExp('명사|형용사').hasMatch(_pos(r.headword)));
        // "la quema": as often "burns her" as a noun
        if (const {'la', 'los', 'las'}.contains(prev) && _verb.contains(token(word))) pick = -1;
      }
    }
    if ((pick == null || pick < 0) && translation != null && translation.isNotEmpty) {
      pick = all.indexWhere((r) => _meanings(r.headword).any((m) => _says(m, translation)));
    }
    if (pick == null || pick <= 0) return all;
    return [all[pick], for (final (i, r) in all.indexed) if (i != pick) r];
  }

  /// Whether the line's translation says the meaning.
  bool _says(String meaning, String translation) => english ? englishMeaningIn(meaning, translation) : koreanMeaningIn(meaning, translation);

  List<String> _meanings(String w) => [for (final m in ((entries[w] as Map?)?['m'] as List? ?? const [])) m as String];

  // ── Phrases ──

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

  /// Words that may stand inside a phrase after its verb: te echo tanto de menos.
  static const _gap = {
    'mucho', 'mucha', 'muchos', 'muchas', 'tanto', 'tanta', 'tantos', 'tantas', 'muy', 'ya', 'más', 'todo', 'toda', 'todos', 'siempre', 'nunca', //
    'también', 'todavía', 'ni', 'ningún', 'ninguna', 'solo', 'sólo', 'hoy', 'ahora', 'yo', 'tú', 'usted', 'demasiado',
  };

  /// Whose heart it is: romper el corazón is also rompiste mi corazón.
  static const _whose = {
    'el': {'mi', 'tu', 'su', 'nuestro'}, 'la': {'mi', 'tu', 'su', 'nuestra'}, //
    'los': {'mis', 'tus', 'sus', 'nuestros'}, 'las': {'mis', 'tus', 'sus', 'nuestras'},
  };

  /// The written word a sung one stands for: pa' -> para, gracia' -> gracias, corazon -> corazón.
  String _written(String tok) {
    if (_writtenOf.length > 2000) _writtenOf.clear();
    return _writtenOf[tok] ??= _writtenIn(tok);
  }

  final _writtenOf = <String, String>{};
  String _writtenIn(String tok) {
    final bare = tok.replaceAll("'", '');
    if (bare.isEmpty) return tok;
    // the card of toa is todo's, but the phrase has toda la noche
    if (const {'toa': 'toda', 'toas': 'todas', 'tos': 'todos', 'tós': 'todos'}[bare] case final all?) return all;
    if (_sung[tok] ?? _sung[bare] case final full?) return full;
    if (tok == bare && _known(tok)) return tok;
    return _spellings(tok, bare).firstWhere(_known, orElse: () => tok);
  }

  static final _reflexive = RegExp(r'(ar|er|ir|ír)se$');

  bool _wordOk(String want, String tok, String written, Set<String> bases) =>
      tok == want ||
      written == want ||
      (_infinitive.hasMatch(want) && bases.contains(want)) ||
      (_reflexive.hasMatch(want) && bases.contains(want.substring(0, want.length - 2)));

  /// The longest phrase of the line the word at [index] is part of, and the places of its words.
  (String, List<int>)? phraseAt(List<String> words, int index) {
    final toks = [for (final w in words) token(w)];
    final cache = <int, Set<String>>{};
    final plain = [for (final t in toks) t.isEmpty ? t : _written(t)];
    Set<String> bases(int i) => cache[i] ??= {if (toks[i] != 'dios') for (final r in readings(toks[i])) if (_isVerb(r.headword)) r.headword}; // not decir + os
    // a comma or a full stop ends a phrase
    bool open(int i) => !RegExp(r'[,.;:!?…]["”)]*$').hasMatch(words[i]);
    (String, List<int>)? best;
    var length = 0;
    for (var i = index < 8 ? 0 : index - 8; i <= index; i++) {
      if (toks[i].isEmpty) continue;
      // "me doy cuenta" is darse cuenta, "da cuenta de" is dar cuenta de
      final self = (i > 0 && const {'me', 'te', 'se', 'nos', 'os'}.contains(toks[i - 1])) ||
          readings(toks[i]).any((r) => r.parts.skip(1).any((p) => RegExp(r'^(me|te|se|nos|os)\(').hasMatch(p)));
      final heads = {toks[i], plain[i], ...bases(i), if (self) for (final b in bases(i)) '${b}se'};
      for (final h in heads) {
        for (final ws in _byFirst[h] ?? const <List<String>>[]) {
          final n = ws.length * 2 + (_reflexive.hasMatch(h) ? 3 : 0);
          if (n <= length) break;
          final idx = [i];
          final verb = _infinitive.hasMatch(ws.first.replaceAll(RegExp(r'se$'), ''));
          bool fits(String want, int j) =>
              _wordOk(want, toks[j], plain[j], bases(j)) ||
              // (ver la cara is a phrase, "ver tu cara" only seeing it)
              (verb && ws.length > 2 && want != ws.last && ws.first != 'ver' && (_whose[want]?.contains(toks[j]) ?? false));
          var at = i, ok = true;
          for (final want in ws.skip(1)) {
            var j = at + 1;
            if (j < toks.length && !fits(want, j) && idx.length == 1 && verb && open(j - 1) && _gap.contains(plain[j])) j++;
            if (j >= toks.length || !open(j - 1) || !fits(want, j)) {
              ok = false;
              break;
            }
            idx.add(at = j);
          }
          if (ok && idx.contains(index)) {
            best = (ws.join(' '), idx);
            length = n;
          }
        }
      }
    }
    return best;
  }

  // ── Cards ──

  /// The card for a tapped word, or null when the dictionary has no reading of it. With the line
  /// around it ([before], [after]), a phrase the word is part of (sin embargo) gets the phrase's
  /// card, the word's own meaning under "more".
  DictCard? card(String word, {String? translation, String? before, String? after}) {
    final whole = word.trim().toLowerCase().split(_spaces).join(' ');
    if (whole.contains(' ')) {
      return entries.containsKey(whole) ? _phrase(whole, whole, translation) : null;
    }
    final all = read(word, translation: translation, before: before);
    (String, String)? idiom;
    if (before != null || after != null) {
      List<String> split(String? s) => (s ?? '').trim().isEmpty ? const [] : s!.trim().split(_spaces);
      final pre = split(before);
      if (phraseAt([...pre, word.trim(), ...split(after)], pre.length) case (final k, final idx)) {
        final meanings = _meanings(k);
        final shown = translation != null && meanings.any((m) => _says(m, translation));
        if (shown || !_weak.contains(k)) {
          final own = all.isEmpty ? null : (all.first.headword, _meanings(all.first.headword).first);
          return _phrase(_shown(word), k, translation, own: own, span: [for (final i in idx) i - pre.length]);
        }
        idiom = (k, meanings.first);
      }
    }
    if (all.isEmpty) return null;
    final r = all.first;
    final meanings = _meanings(r.headword);
    return DictCard(
      word: _shown(word),
      headword: r.headword,
      parts: english ? [for (final p in r.parts) esPartInEnglish(p)] : r.parts,
      form: r.form.isEmpty ? null : (english ? esFormInEnglish(r.form) : r.form),
      pos: english ? esPosInEnglish(_pos(r.headword)) : _pos(r.headword),
      article: switch ((entries[r.headword] as Map)['g'] as String?) { final g? when english => esArticleInEnglish(g), final g => g },
      meanings: meanings,
      lineIndex: _lineIndex(meanings, translation),
      idiom: idiom,
      others: [for (final o in all.skip(1).take(2)) (o.headword, _meanings(o.headword).first)],
      language: 'es',
    );
  }

  DictCard _phrase(String word, String key, String? translation, {(String, String)? own, List<int> span = const []}) {
    final meanings = _meanings(key);
    return DictCard(
        word: word, headword: key, parts: const [], pos: english ? esPosInEnglish('숙어') : '숙어', meanings: meanings, lineIndex: _lineIndex(meanings, translation), own: own, span: span, language: 'es');
  }

  static String _shown(String word) => word.replaceAll(RegExp(r"[^\p{L}'’]", unicode: true), '');

  int? _lineIndex(List<String> meanings, String? translation) {
    if (translation == null || translation.isEmpty) return null;
    final i = meanings.indexWhere((m) => _says(m, translation));
    return i < 0 ? null : i;
  }

  /// A word's level in [map]: by its own spelling, else by the word it is a form of.
  int? levelIn(Map<String, int> map, String word) {
    final w = word.trim().toLowerCase().split(_spaces).join(' ');
    if (map[w] case final l?) return l;
    if (w.contains(' ')) return null;
    final r = readings(w);
    return r.isEmpty ? null : map[r.first.headword];
  }
}
