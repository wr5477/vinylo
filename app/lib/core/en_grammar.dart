/// The grammar of an English line, for readers of Korean (QA #129), found by rules and never by an AI.
/// The cards are built by tools/dict/en_grammar/build_en_grammar.py. The rules here mirror cards.py, cards2.py and
/// cards3.py there: change the two together (test/fixtures_en_grammar.json is the shared check).
library;

import 'dictionary.dart';
import 'grammar.dart';

/// Words written in one string, as the rules below read best: _is(w, 'love like need').
final _sets = <String, Set<String>>{};
bool _is(String w, String words) => (_sets[words] ??= words.split(' ').toSet()).contains(w);

bool _punct(String w) => w.length == 1 && ',.?!;:()"'.contains(w);

/// A mark, or outside the line.
bool _stop(String w) => w.isEmpty || _punct(w);

/// A word of the line as the rules read it (can't is can + n't), and where its written word is.
typedef EnToken = ({String text, int start, int end});

class EnGrammar implements GrammarFinder {
  final EnDict dict;
  final Map<String, GrammarCard> cards;

  @override
  List<GrammarCard> get allCards => cards.values.toList();

  /// Cards found by a written pattern: alternatives, each a list of slots (see [_Line.match]).
  final Map<String, List<List<String>>> _patterns;

  /// A card that is there -> the cards it takes the place of.
  final Map<String, List<String>> _hide;

  /// A card -> the ones that take its place where the words found fit: as_if -> like_cl at "like I".
  final Map<String, List<(String, RegExp)>> _split;

  /// A word or idiom that is a grammar of its own -> its card: should, feel like. With a ? at the end of the id only
  /// where the line uses it so (may, not May).
  final Map<String, String> _words;

  /// Whether a line is Spanish; those have no cards.
  final bool Function(String line)? spanish;
  EnGrammar._(this.dict, this.cards, this._patterns, this._hide, this._split, this._words, this.spanish);

  /// [j] is en_grammar_ko.json.gz; word forms are read from [dict], the English-Korean one.
  factory EnGrammar.fromJson(Map<String, dynamic> j, EnDict dict, {bool Function(String line)? spanish}) => EnGrammar._(
        dict,
        {for (final c in (j['cards'] as List).cast<Map<String, dynamic>>()) c['id'] as String: GrammarCard.fromJson(c)},
        {
          for (final MapEntry(:key, :value) in (j['patterns'] as Map).entries)
            key as String: [for (final a in (value as String).split(' | ')) a.split(' ')],
        },
        {for (final MapEntry(:key, :value) in (j['hide'] as Map).entries) key as String: (value as String).split(' ')},
        {
          for (final MapEntry(:key, :value) in ((j['split'] as Map?) ?? const {}).entries)
            key as String: [for (final v in value as List) ((v as List)[0] as String, RegExp(v[1] as String))],
        },
        {for (final MapEntry(:key, :value) in ((j['words'] as Map?) ?? const {}).entries) key as String: value as String},
        spanish,
      );

  /// One that knows no grammar.
  factory EnGrammar.empty(EnDict dict) => EnGrammar._(dict, const {}, const {}, const {}, const {}, const {}, null);

  static String _plain(String w) => w.toLowerCase().replaceAll(_quotes, "'").replaceAll(RegExp(r"^[^a-z']+|[^a-z']+$"), '');

  String? _wordCard(String w) {
    final k = _plain(w);
    return _words[k] ?? _words[k.replaceAll(RegExp(r"^'+|'+$"), '')];
  }

  /// The level of a word that is always a grammar of its own, which is its card's: should is Lv.7 wherever it shows.
  int? levelOf(String word) => cards[_wordCard(word)]?.level;

  /// Words with meanings of their own that a grammar is often seen by. Their dictionary card stays, and the
  /// grammar this line makes of them comes below it: if + 현재.
  static const _many =
      "if when while before after since once as like that what who which whose where why how whatever whoever wherever whenever "
      "however so such than too enough only even except provided for won't don't let used supposed there else";

  /// The card of a tapped word with the line's grammar on it: the grammar card itself for a word that is one ([_words]),
  /// else the cards of the line it is part of below its own. [card] is the dictionary's; [after] is null outside a line.
  DictCard? of(DictCard? card, String word, {String? translation, String? before, String? after}) {
    // "Let's go" is not let someone go
    final idiom = card?.own != null && _plain(word) != "let's";
    final id = _wordCard(idiom ? card!.headword : word), many = !idiom && _is(_plain(word), _many);
    if (id == null && !many) return card;
    final over = <GrammarHit>[];
    var said = false; // somewhere in the line, the word is the grammar
    if (after != null) {
      final pre = '${before ?? ''} ', start = pre.length, end = start + word.length;
      bool on(GrammarHit h, int from, int to) =>
          h.start != null && h.start! < to && h.end! > from && (!_is(h.card.id, '$_noun $_adjective') || h.start! >= from);
      final line = '$pre$word $after', hits = find(line, translation: translation);
      over.addAll(hits.where((h) => on(h, start, end)));
      said = over.isNotEmpty || hits.any((h) => h.card.id == id);
      // a card is found once in a line: for the second if, the line from there
      if (over.isEmpty && _is(_plain(word), 'if when while before after since once as like') && pre.toLowerCase().split(_space).contains(_plain(word))) {
        over.addAll(find('$word $after', translation: translation).where((h) => on(h, 0, word.length)));
      }
    }
    // a can of beer, the cause
    if (_is(_plain((before ?? '').split(_space).lastWhere((w) => w.isNotEmpty, orElse: () => '')), 'a an the my your his her our their')) said = false;
    final own = id == null || id.endsWith('?') && !said ? null : cards[id.replaceAll('?', '')];
    if (own == null && !many) return card;
    final pieces = [for (final h in orderGrammar(over).hits) if (h.card.id != own?.id) GrammarPiece(h.card, h.card.meaning)];
    if (own == null && pieces.isEmpty) return card;
    final base = (idiom || card?.own == null ? card : null) ?? DictCard(word: word, headword: _plain(word), parts: const [], pos: '', meanings: const []);
    // told with this line's words where the finder did so
    return base.withPieces(pieces, grammar: over.where((h) => h.card.id == own?.id).firstOrNull?.card ?? own);
  }

  static final _space = RegExp(r'\s+');

  @override
  String get language => 'en';

  static const _bare = {
    'im': "i'm", 'ive': "i've", 'dont': "don't", 'cant': "can't", 'wont': "won't", 'didnt': "didn't", 'doesnt': "doesn't",
    'havent': "haven't", 'isnt': "isn't", 'youre': "you're", 'youve': "you've", 'thats': "that's", 'aint': "ain't",
    'couldnt': "couldn't", 'wouldnt': "wouldn't", 'theres': "there's",
  };
  static final _raw = RegExp(r"""'?[a-z]+(?:'[a-z]+)*'?|[,.?!;:()"]""");
  static final _ingDropped = RegExp(r"^[a-z]+in'$");
  static final _not = RegExp(r"^([a-z]+)n't('ve)?$"), _dve = RegExp(r"^([a-z]+)('d)('ve)$");
  static final _clitic = RegExp(r"^([a-z]+)('m|'re|'ve|'ll|'d|'s)$"), _startClitic = RegExp(r"^'(m|re|ve|ll|d|s)");
  static final _quotes = RegExp('[’‘`]'), _capital = RegExp('[A-Z]');

  static List<EnToken> tokens(String line) {
    // letter by letter, so that places in the line stay what they are
    final s = line.replaceAll(_quotes, "'").replaceAllMapped(_capital, (m) => m[0]!.toLowerCase());
    final out = <EnToken>[];
    for (final m in _raw.allMatches(s)) {
      var start = m.start, end = m.end;
      var r = _bare[m[0]!] ?? m[0]!;
      void add(String text) => out.add((text: text, start: start, end: end));
      if (_ingDropped.hasMatch(r) || _is(r, "gon' i'ma 'em 'cause 'til 'bout y'all ain't o' let's ma'am")) {
        add(r);
        continue;
      }
      if (!_startClitic.hasMatch(r)) {
        while (r.startsWith("'")) {
          r = r.substring(1);
          start++;
        }
        while (r.endsWith("'")) {
          r = r.substring(0, r.length - 1);
          end--;
        }
      }
      if (r.isEmpty) continue;
      if (r == 'cannot' || r == "can't") {
        add('can');
        add("n't");
      } else if (r == "won't") {
        add('will');
        add("n't");
      } else if (_not.firstMatch(r) case final k?) {
        add(k[1]!);
        add("n't");
        if (k[2] != null) add("'ve");
      } else if (_dve.firstMatch(r) case final k?) {
        add(k[1]!);
        add(k[2]!);
        add(k[3]!);
      } else if (_clitic.firstMatch(r) case final k?) {
        add(k[1]!);
        add(k[2]!);
      } else {
        add(r);
      }
    }
    return out;
  }

  /// Whether at least half of the words are in the dictionary: a line in German or French has no cards.
  bool _english(List<EnToken> ts) {
    final words = [for (final t in ts) if (!_punct(t.text)) t.text];
    final known = words.where((w) => w.contains("'") || dict.entries.containsKey(w)).length;
    return words.isNotEmpty && known * 2 >= words.length;
  }

  @override
  List<GrammarHit> find(String line, {String? translation, String? before}) {
    final ts = tokens(line);
    if (!_english(ts) || (spanish?.call(line) ?? false)) return const [];
    final found = _Line(dict, [for (final t in ts) t.text]).find(before == null ? const [] : [for (final t in tokens(before)) t.text], before ?? '');
    _patterns.forEach((id, alternatives) {
      final l = _Line(dict, [for (final t in ts) t.text]);
      for (var i = 0; i < l.n; i++) {
        final e = alternatives.map((p) => l.match(p, i)).where((e) => e != null).firstOrNull;
        if (e != null) {
          found[id] = (i, e);
          break;
        }
      }
    });
    for (final id in found.keys.toList()) {
      if (found.containsKey(id)) _hide[id]?.forEach(found.remove);
    }
    final l = _Line(dict, [for (final t in ts) t.text]);
    return [
      for (final MapEntry(:key, value: (a, b)) in found.entries)
        if (cards[_form(key, l, a, b)] case final c?) _hit(c, l, ts, a, b.clamp(a, ts.length - 1), line),
    ];
  }

  /// The card for the words found. A word before them tells where they lack it: could never have.
  String _form(String id, _Line l, int a, int b) {
    for (final from in [a, a < 2 ? 0 : a - 2]) {
      final text = [for (var k = from; k <= b && k < l.n; k++) l.t[k]].join(' ');
      for (final (other, words) in _split[id] ?? const <(String, RegExp)>[]) {
        if (words.hasMatch(text)) return other;
      }
      if (!_is(id, 'should_have must_have') || RegExp('^(should|must)').hasMatch(l.t[a])) break;
    }
    return id;
  }

  static const _noun = 'that_noun that_drop what_obj what_be what_cl indir_q if_whether';
  static const _adjective = 'rel_obj rel_subj rel_omit rel_where rel_when rel_which rel_whose rel_why the_way n_pp';

  /// The hit, a clause only as far as it goes, and the note told with the line's words where that is safe.
  GrammarHit _hit(GrammarCard c, _Line l, List<EnToken> ts, int a, int b, String line) {
    GrammarHit at(int e) => GrammarHit(c, start: ts[a].start, end: ts[e].end);
    var e = b;
    var safe = c.fill != null;
    if (_is(c.id, _noun) || _is(c.id, _adjective)) {
      final (end, sure) = l.clause(a, b, noun: _is(c.id, _noun));
      e = end;
      safe = safe && sure && e > a;
    }
    if (_is(c.id, 'make_do let_do help_do see_do')) safe = safe && l.verb(l.at(b));
    if (c.id == 'make_adj') safe = safe && l.adj(l.at(b));
    if (c.id == 'that_drop') safe = safe && !_is(l.at(a), 'tell told');
    if (c.id == 'the_way') safe = safe && l.at(a) == 'way';
    if (c.id == 'ger_subj') safe = safe && !l.at(b).startsWith("'");
    if (c.id == 'indir_q') safe = safe && l.subjAt(a + 1) != null;
    if (_is(c.id, 'what_obj what_be what_cl')) safe = safe && !_is(l.at(e), "is was 's");
    if (_is(c.id, 'rel_why') && _is(l.at(a + 1), 'why that')) safe = false;
    final hit = at(e);
    final note = safe ? hit.fill(line) : null;
    return note == null ? hit : GrammarHit(c.about(note), start: hit.start, end: hit.end);
  }
}

const _subj = 'i you he she it we they';
const _obj = "me you him her it us them 'em myself yourself himself herself someone somebody everybody everyone nobody anybody";
const _now = "am is are 'm 're", _then = 'was were', _whs = 'who what where when why how';
const _det = 'the a an my your his her its our their this that these those some every each no any another';
const _aux = "am is are was were 'm 're 's have has had 've 'd 'll will would can could should may might must do does did ai wo ca ain't shall";
const _irregular =
    'been done gone seen taken given broken chosen fallen forgotten frozen hidden driven written spoken stolen torn worn sworn known shown grown thrown flown drawn blown eaten beaten bitten ridden risen shaken woken awoken gotten forgiven drunk sung rung sunk swum begun';
const _same =
    'put cut hit let hurt come become run shut set bet quit cost burst split spread read beat got felt left lost made said told thought bought brought caught taught held kept slept met paid sent spent built heard found had stood understood won led fed bled sold meant dealt';
const _notPp = 'need indeed speed hundred naked wicked sacred';
const _notIng =
    'thing nothing something anything everything king ring sing bring string spring wing sling swing sting ping during morning evening ceiling darling wedding feeling building meaning beginning';
const _notVerb =
    'the a an i you he she it we they me him her us them my your his its our their to of in on at for with from by and or but not no so too very as if that this these those there here what who when where why how all one can will would could should may might must am is are was were';
const _verbs =
    'love dance dream kiss need want walk talk look feel touch turn try hope cry call stay play work rain fight smile sleep drink drive show live lie hold hurt light answer promise change start stop help hate laugh fall run ride break rest wait watch care move know go get be have do say see make take come give find think tell leave let put keep sing die believe breathe forget remember lose win please trust worry mind stand sit bring burn hide listen wake open close shine';
const _adverbs =
    "not never always just already ever still really all only also even so been' now gonna' actually truly finally probably definitely nearly almost barely hardly ain't both simply slowly";
const _adjIng =
    'amazing outstanding interesting boring exciting annoying disgusting charming stunning willing missing depressing confusing surprising disappointing refreshing lightning convincing challenging tempting';
const _adjPp =
    'embarrassed perverted privileged involved ashamed disappointed satisfied frustrated exhausted concerned relaxed prepared addicted limited talented crowded aged tired scared married excited bored worried interested supposed used pleased surprised confused lost gone done';
const _state = 'know need want care like love mean wanna think believe see feel understand remember have matter';
const _getPp =
    'lost caught hurt married stuck broken burned burnt drunk stoned dressed paid played fooled involved tired bored scared excited carried started shot killed hit wasted';
const _think =
    "think thinks thought know knows knew say says said tell heard hear hears believe believed swear swore hope hoped guess guessed feel felt see saw wish mean means meant bet pray prayed promise promised realize realized realise realised understand understood remember remembered forget forgot show showed prove proved proven learn learned found find figure figured dream dreamed dreamt pretend pretended wonder imagine admit noticed notice seen shown thinking saying hoping praying knowing pretending believing thinkin' sayin' hopin' knowin' prayin' explain decided suppose fear feared agree confirm confirmed suggest suggested claim claims claimed ensure assume assumed told indicate indicated argue argued report reports reported announce announced state stated note noted explained add added charge charging realizing telling sayin wishing request requested asking demand insist thinks bet complain";
const _tell = 'tell told show showed promise promised remind reminded teach taught convince convinced assure assured';
const _adjThat =
    'glad sure happy sad sorry afraid scared proud lucky certain aware so grateful thankful amazed surprised convinced mad angry worried positive confident';
const _itAdj =
    'true clear funny strange crazy important unfortunate obvious sad weird amazing possible impossible unfair shame pity good bad okay ok alright likely great time nice hard easy';
const _toAdj =
    'ready glad happy sorry afraid scared sure free proud lucky dying willing nice born bound quick slow tired easy hard likely sad made meant desperate set eager ashamed';
const _toNoun =
    'time reason way ways something nothing anything everything someone somebody anyone nobody no-one place chance right things thing words song lot much more somewhere nowhere heart love power one need ability strength courage night day plan world people friends hand shoulder story dream money room moment life reasons places';
const _gerund =
    'stop stops stopped love loves loved like likes liked hate hates hated enjoy miss missed mind start starts started finish finished quit imagine imagining remember remembered regret avoid consider tried';
const _prep = 'without by for of about from after before in at on instead with than like while when through into';
const _link =
    "feel feels felt look looks looked sound sounds sounded seem seems seemed get gets got getting become becomes became turn turned taste tastes smell stay stayed feeling feelin' lookin' looking gettin' go goes went gone going goin'";
const _sense = "see saw seen seeing seein' hear heard hearing hearin' feel felt feeling feelin' watch watched watching watchin'";
const _notAdj = 'like all no so just one my that this what back out up down over on off in enough home to away through more some any';
const _adjs =
    'alone alive lonely crazy free good bad right wrong happy sad sorry better blue high low cold hot warm sick tired scared weak strong young old lost beautiful real safe closer complete whole numb proud sure insane mad afraid ashamed';
const _people =
    'else one ones girl boy man woman someone somebody anyone anybody everyone everybody people girls boys guy guys friend friends thing things something nothing anything everything all those love heart way place';
const _oneWho = 'everybody everyone somebody someone nobody people y\'all this there everything nothing love life god';
const _erNot = 'ever never over other after together another forever under water number whether river';
const _neg = 'no nothing nobody none nowhere';

/// One line's words, and the rules read over them. Places are indexes into [t]; a place outside is ''.
class _Line {
  final EnDict dict;
  final List<String> t;
  _Line(this.dict, this.t);

  int get n => t.length;
  String at(int k) => k >= 0 && k < n ? t[k] : '';

  bool any(int from, int to, bool Function(String w) test) {
    for (var k = from < 0 ? 0 : from; k < to && k < n; k++) {
      if (test(t[k])) return true;
    }
    return false;
  }

  bool has(int from, int to, String words) => any(from, to, (w) => _is(w, words));

  // ── what a word can be, by the dictionary ──
  Map<String, dynamic>? _entry(String w) => dict.entries[w] as Map<String, dynamic>?;
  String form(String w) => (_entry(w)?['f'] as String?) ?? '';
  String pos(String w) => (_entry(w)?['p'] as String?) ?? '';
  String base(String w) => (_entry(w)?['b'] as String?) ?? w;

  bool _ed(String w) => w.endsWith('ed') && w.length > 4 && !_is(w, _notPp);
  bool ppOnly(String w) => _is(w, _irregular);
  bool pp(String w) => ppOnly(w) || _is(w, _same) || form(w).contains('과거분사') || _ed(w);
  bool past(String w) {
    final f = form(w);
    return _is(w, 'was were had did could would') || (f.contains('과거') && f != '과거분사' && !ppOnly(w)) || _ed(w);
  }

  static final _dropped = RegExp(r"^[a-z]{2,}in'$");
  bool ing(String w) {
    if (_is(w, _notIng)) return false;
    if (_dropped.hasMatch(w)) {
      final full = '${w.substring(0, w.length - 1)}g';
      return _entry(full) != null && !_is(full, _notIng);
    }
    return w.endsWith('ing') && w.length > 4 && _entry(w) != null;
  }

  bool verb(String w) {
    if (_is(w, _notVerb)) return false;
    final p = pos(w);
    return _is(w, _verbs) || (base(w) == w && p.contains('동사') && p != '조동사' && form(w).isEmpty);
  }

  bool third(String w) => form(w).contains('3인칭');
  bool adj(String w) => (pos(w).contains('형용사') && !_is(w, _notAdj)) || _is(w, _adjs);
  bool noun(String w) => (pos(w).contains('명사') && !pos(w).contains('대명사')) || form(w).contains('복수형');
  bool er(String w) => form(w) == '비교급' || _is(w, 'better more less worse later');
  bool subj(String w) => _is(w, _subj);
  bool obj(String w) => _is(w, _obj);
  bool det(String w) => _is(w, _det);

  /// Can follow a subject as its verb.
  bool fin(String w) =>
      _is(w, _aux) ||
      w == "n't" ||
      verb(w) ||
      past(w) ||
      third(w) ||
      _is(w, 'gonna gotta wanna ever never always really just still used only been both once') ||
      _is(w, _adverbs);

  /// The last word of the clause that starts at [i].
  int end(int i) {
    var j = i;
    while (j + 1 < n && !_punct(t[j + 1])) {
      j++;
    }
    return j;
  }

  /// Where the clause from [a] ends, by [b] at the latest, and whether that is sure: "the song that you sang | and I
  /// heard" ends before "and I", while in "the song that you sang is mine" the second verb may not be part of it.
  /// A [noun] clause has all up to the end: I know that the song you sang is mine.
  (int, bool) clause(int a, int b, {required bool noun}) {
    final v = subjAt(a + 1) ?? a + 1;
    for (var k = v + 1; k <= b; k++) {
      final w = at(k), p = at(k - 1);
      if (_is(w, "and but or so 'cause cause because when while if until 'til till before after as since though") && subjAt(k + 1) != null) return (k - 1, true);
      final whose = _is(p, _subj) ? !(p == 'you' && _is(w, 'is was') || p == 'it' && _is(w, 'are were')) : _is(p, 'everybody everyone somebody someone nobody');
      if (noun || whose || _is(p, _aux) || p == "n't" || _is(p, _adverbs)) continue;
      if (_is(w, "am is are was were 'm 're will 'll would can could should must ain't has had") ||
          (w == "'s" && !this.noun(at(k + 1))) ||
          (past(w) && !form(w).contains('과거분사') && !adj(w)) ||
          (third(w) && !this.noun(w))) {
        return (b, false);
      }
    }
    return (b, true);
  }

  /// A subject and its verb start at [i]: where the verb is, else null.
  int? subjAt(int i) {
    final w = at(i);
    if (subj(w) || (_is(w, _oneWho) && !_is(w, 'this there love life'))) {
      if (fin(at(i + 1))) return i + 1;
      return at(i + 1) == 'and' && _is(at(i + 2), '$_subj me') && fin(at(i + 3)) ? i + 3 : null;
    }
    if (_is(w, 'this there love life that') && _is(at(i + 1), _aux)) return i + 1;
    if (det(w) && w != 'that') {
      for (final k in [i + 2, i + 3]) {
        final v = at(k), s = at(k - 1);
        if (noun(s) && (_is(v, _aux) || third(v) || (past(v) && k > i + 1) || (s.endsWith('s') && verb(v)))) return k;
      }
    }
    return null;
  }

  /// What the "that" at [i] does: noun, adj, fact, cleft, rel_subj, rel_obj, so, so2, now, it_that, dem (this one), or ?.
  String thatUse(int i) {
    final p = at(i - 1), x = at(i + 1), pp2 = at(i - 2);
    if (_is(x, "'s 'll 'd") && !(_is(p, _people) || noun(p))) return 'dem';
    if (_stop(x) && x != '(' && x != '"') return 'dem';
    if (p == 'so') return _is(x, _aux) ? 'dem' : 'so2';
    if (p == 'now') return has(i - 4, i, _think) ? 'noun' : 'now';
    final knows = _is(p, _think);
    if ((at(i - 2) == 'so' || at(i - 3) == 'so' || at(i - 4) == 'so') && !_is(p, _people) && !knows && subjAt(i + 1) != null) return 'so';
    var v = subjAt(i + 1);
    var long = false;
    if (v == null && !_is(x, _aux) && !_punct(x)) {
      // a longer subject: that the whole world is ...
      final e = end(i);
      for (var k = i + 2; k <= e; k++) {
        final w = at(k);
        if ((_is(w, _aux) && w != "'s") ||
            (third(w) && !noun(w)) ||
            (past(w) && !det(at(k - 1)) && k > i + 2 && !form(w).contains('과거분사')) ||
            (w == "'s" && k > i + 2 && (det(at(k + 1)) || _is(at(k + 1), 'not so all') || adj(at(k + 1)) || ing(at(k + 1))))) {
          v = k;
          break;
        }
      }
      if (v != null && (_is(x, _prep) || (fin(x) && !noun(x) && !adj(x)))) v = null;
      long = v != null;
    }
    if (_is(p, 'fact idea feeling sense thought chance news proof doubt sign belief hope truth promise') &&
        v != null &&
        (det(pp2) || _is(pp2, 'no any good bad funny strange'))) {
      final e = end(i);
      return !_is(at(e), 'to for with about see know need want have hide tell had made gave said told feel') &&
              !(_is(at(v), "'ve had have") && e - v <= 1)
          ? 'fact'
          : 'rel_obj';
    }
    if (_is(p, _adjThat) && v != null) return 'adj';
    if (_is(p, _itAdj) && v != null && has(i - 5, i, 'it')) return 'it_that';
    if (v != null && (knows || ((obj(p) || subj(p)) && has(i - 3, i - 1, _tell)) || (_is(p, 'me you myself him her them us') && _is(pp2, _tell)))) return 'noun';
    int? cleft;
    for (var k = i - 6 < 0 ? 0 : i - 6; k < i && cleft == null; k++) {
      if (at(k) == 'it' && _is(at(k + 1), "'s is was ai ain't")) cleft = k;
    }
    if (cleft != null && _is(p, 'you me him her us them only love here there then today tonight yesterday') && i - cleft <= 5) return 'cleft';
    if (long && (_stop(p) && p != ')' || _is(p, "and but or cause 'cause because if when so") || _is(p, _prep))) return 'dem';
    if (long && (_is(x, _people) || _is(x, 'time day night')) && knows) return '?';
    if (_is(p, 'mind care matter') && has(i - 4, i, "n't not never") && v != null) return 'noun';
    if (_is(p, _people) || (noun(p) && !knows) || p == 'only' || (noun(p) && det(pp2))) {
      if (v != null && !(long && !noun(p))) return 'rel_obj';
      if ((v == null && _is(x, _aux)) || past(x) || third(x) || (verb(x) && x != 'way') || _is(x, "n't never always just really still only ever gonna keep")) return 'rel_subj';
    }
    if (_stop(p) && p != ')' && v == null) return 'dem';
    if (v == null) {
      if (_is(x, _aux) ||
          (noun(x) && (i + 2 >= n || _punct(at(i + 2)) || !fin(at(i + 2)))) ||
          verb(p) ||
          _is(p, _prep) ||
          _is(p, _aux) ||
          _is(p, "and but or cause 'cause because if when all like not n't just")) {
        return 'dem';
      }
      return '?';
    }
    if (_is(p, "and but or if when because 'cause")) return long || _is(x, _aux) ? 'dem' : '?';
    if (_is(p, "is 's was")) return 'noun';
    if (_is(p, 'mind care matter') && has(i - 4, i, "n't not never")) return 'noun';
    return '?';
  }

  /// What the "what" at [i] does: ex (What a night), to (what to do), what_if, subj, obj, be, frag, q (asks), or -.
  String whatUse(int i) {
    final p = at(i - 1), x = at(i + 1), y = at(i + 2), z = at(i + 3);
    if (x == 'if') return 'what_if';
    if ((x == 'a' || x == 'an') && !((!subj(z) && (third(z) || (verb(z) && i + 3 == end(i)) || _is(z, _aux))) || _is(p, 'do of'))) {
      return y.isNotEmpty && !t.contains('?') ? 'ex' : '-';
    }
    if (x == 'to' && verb(y)) return 'to';
    final inv = _is(x, _aux) && (subj(y) || _is(y, "n't the my your this that it") || obj(y));
    final v = subjAt(i + 1);
    final s = _stop(p) && p != ')' || _is(p, 'and but so oh or baby');
    if (s && has(i, n, '?')) return 'q';
    if (s) {
      final e = end(i);
      if (v != null && !_is(at(v), "'s is")) {
        final to = at(e + 1) == ',' && _is(at(e + 2), "is 's has was") ? n : e + 1;
        return has(v + 1, to, "is 's was are ai ain't makes hurts matters keeps means") ? 'subj' : 'frag';
      }
      return _is(x, 'matters happens happened hurts makes goes comes') && has(i + 3, e + 1, "is 's in comes stays") ? 'subj' : 'q';
    }
    if (v == null && !inv && !_stop(x) && !_is(x, 'about else for') && (_is(p, _think) || _is(p, _prep) || _is(p, 'see do')) && end(i) - i >= 2) return 'obj';
    if (inv && v == null) return _is(x, "'s is was") ? 'obj' : 'q';
    if (_is(p, "'s is was ain't are 're be") || (_is(p, "n't not just exactly really all") && _is(at(i - 2), "'s is was are"))) {
      return v != null || fin(x) || third(x) ? 'be' : '-';
    }
    return v != null || _is(x, _aux) || past(x) || third(x) ? 'obj' : '-';
  }

  static const _byThat = {
    'noun': 'that_noun', 'adj': 'that_adj', 'fact': 'that_fact', 'cleft': 'it_cleft', 'rel_subj': 'rel_subj', 'rel_obj': 'rel_obj', //
    'so2': 'so_that2', 'so': 'so_that', 'now': 'now_that', 'it_that': 'it_that',
  };
  static const _byWhat = {'ex': 'what_ex', 'to': 'wh_to', 'what_if': 'what_if', 'subj': 'what_subj', 'be': 'what_be', 'obj': 'what_obj', 'frag': 'what_cl'};
  static const _goesOn = {
    'noun': 'that_noun', 'adj': 'that_adj', 'fact': 'that_fact', 'rel_subj': 'rel_subj', 'rel_obj': 'rel_obj', 'obj': 'what_obj', 'be': 'what_be', //
  };
  static final _closed = RegExp(r'[.?!]\s*$');

  final Map<String, (int, int)> hit = {};
  void add(String id, int a, int b) {
    if (a < 0) a = 0;
    hit.putIfAbsent(id, () => (a, b < a ? a : (b > n - 1 ? n - 1 : b)));
  }

  void drop(String ids) => ids.split(' ').forEach(hit.remove);

  /// The cards of the line. A line that opens with "that" or "what" often goes on from the one [before].
  Map<String, (int, int)> find(List<String> before, String beforeText) {
    _basic();
    _clauses();
    _tidy();
    if (before.isNotEmpty && n > 2 && _is(t[0], 'that what') && !_closed.hasMatch(beforeText)) {
      final q = before.sublist(before.length < 6 ? 0 : before.length - 6);
      while (q.isNotEmpty && _is(q.last, ', ; :')) {
        q.removeLast();
      }
      final both = _Line(dict, [...q, ...t]);
      final id = _goesOn[t[0] == 'that' ? both.thatUse(q.length) : both.whatUse(q.length)];
      if (id != null && (t[0] == 'what' || (_is(thatUse(0), '? dem') && !_is(t[1], "'s is"))) && q.length > 1) {
        drop('what_cl');
        hit[id] = (0, end(0));
      }
    }
    return hit;
  }

  /// Past adverbs, n't and, in a question, the subject.
  int past3(int i, [bool withSubject = false]) {
    for (var k = 0; i < n && k < 3; k++, i++) {
      final w = at(i);
      if (!(_is(w, _adverbs) || w == "n't" || (withSubject && subj(w)) || (w.endsWith('ly') && w.length > 4 && pos(w).contains('부사')))) break;
    }
    return i;
  }

  // ── tenses, modals, single words ── (cards.py)
  void _basic() {
    for (var i = 0; i < n; i++) {
      final w = t[i], p = at(i - 1), x = at(i + 1), y = at(i + 2);
      final start = i == 0 || (_punct(p) && p != ')') || _is(p, 'and but so baby please oh just');
      final q = subj(x) || (x == "n't" && subj(y));
      if (_is(w, "gonna gon' gon imma i'ma finna") || (_is(w, "going goin'") && x == 'to' && verb(y))) add('gonna', i, i + 1);
      if (w == 'wanna' || (_is(w, 'want wants wanted') && x == 'to')) add('want_to', i, i + 1);
      if (w == 'gotta' || (_is(w, 'have has had') && x == 'to' && verb(y)) || (w == 'got' && x == 'to' && _is(p, "'ve 's have has"))) add('have_to', i, i + 1);
      if (_is(w, 'gimme lemme')) add('gimme', i, i);
      if (w == 'tryna' || (_is(w, "try tries tried trying tryin'") && x == 'to')) add('tryna', i, i + 1);
      if (w == "ain't") add('aint', i, i);
      if (_dropped.hasMatch(w) && ing(w)) add('ing_drop', i, i);
      if (_is(w, "'cause because cuz coz") || (w == 'cause' && (start || subj(x)))) add('because', i, i);
      if (_is(w, "'til until till til")) add('until', i, i);
      if (w == "let's" || (w == 'lets' && start && !obj(x))) add('lets', i, i);
      if (_is(w, 'should can could must')) add(w, i, i);
      if (w == 'might' || (w == 'may' && !(q && !t.contains('?')) && (subj(p) || q || verb(at(past3(i + 1)))))) add('might', i, i);
      if (w == "'ll" || (w == 'will' && !_is(p, 'the my your his her a free of our their good') && (q || subj(p) || verb(at(past3(i + 1)))))) add('will', i, i);
      if (w == 'even' && _is(x, 'if though')) add('even_if', i, i + 1);
      if (w == 'no' && x == 'matter' && _is(y, _whs)) add('no_matter', i, i + 2);
      if (w == 'as' && x == 'long' && y == 'as') {
        add('as_long', i, i + 2);
      } else if (w == 'as' && x.isNotEmpty && y == 'as' && !_is(x, 'well soon far') && pos(x).contains('사')) {
        add('as_as', i, i + 2);
      }
      if (_is(w, 'whatever wherever whenever whoever')) add('wh_ever', i, i);
      if (w == 'supposed' && x == 'to') add('supposed', i, i + 1);
      if (_is(w, 'used use') && x == 'to') {
        if (_is(p, "$_now $_then be get got getting gettin' been 's") || _is(at(past3(i - 1)), _now)) {
          add('be_used_to', i - 1, i + 1);
        } else if (w == 'used' && (verb(y) || y.isEmpty)) {
          add('used_to', i, i + 1);
        }
      }
      if (_is(w, "keep keeps kept keeping keepin'") && (ing(x) || (x == 'on' && ing(y)))) add('keep_ing', i, i + 1);
      if (_is(w, 'stop help') && p == "n't" && _is(at(i - 2), 'can could') && (ing(x) || x == 'but')) add('cant_stop', i - 2, i + 1);
      if (_is(w, "feel feels felt feeling feelin'") && x == 'like') add('feel_like', i, i + 1);
      if (_is(w, 'he she it') && x == 'do' && y == "n't" && p != 'and' && !_is(at(i - 2), 'do does did') && !_is(p, 'make let makes lets')) add('she_dont', i, i + 2);
      if (w == 'rather' && (_is(p, "'d would") || _is(at(i - 2), "would 'd"))) add('rather', i - 1, i);
      if (w == 'better' && _is(p, "'d had you we i") && verb(at(past3(i + 1))) && x != 'than') add('better', i - 1, i);
      if (w == 'there' &&
          (_is(x, "$_now $_then 's ain't") || (_is(x, "will 'll must might could") && has(i + 2, i + 4, 'be'))) &&
          !(_is(y, 'for , .') || y.isEmpty) &&
          !_is(p, 'from out over up down right been')) {
        add('there_is', i, i + 1);
      }
      if (_is(w, 'is are was were') &&
          x == 'there' &&
          _is(y, 'a an any anyone anybody anything something someone some no more') &&
          (i == 0 || _is(p, '$_whs , and but .'))) {
        add('there_is', i, i + 1);
      }
      if (w == 'there' && _is(x, "has have 've") && y == 'been') add('there_is', i, i + 2);
      if (start && !has(i, n, '?')) {
        final v = at(past3(i + 2));
        if ((w == 'do' && x == "n't" && verb(v) && !subj(y) && ((i > 0 && _is(p, 'please baby')) || !_is(v, _state))) || (w == 'never' && verb(x) && form(x).isEmpty)) {
          add('dont_cmd', i, i + 2);
        }
      }
      _haveAndBe(i, w, p, x, q);
      if (w == 'would' ||
          (w == "'d" && verb(at(past3(i + 1))) && !_is(x, 'better rather') && !ppOnly(at(past3(i + 1))))) {
        add('would', i, i);
      }
      if (_is(w, "get gets got getting gettin'") && _is(x, _getPp)) add('get_pp', i, i + 1);
      if (_is(w, "make makes made making makin' let lets") && obj(x) && p != "let's") {
        final v = at(past3(i + 2));
        if (verb(v) && pos(v) != '형용사' && !_is(v, 'right mine last better clear real sure alright')) add('make_do', i, i + 2);
      }
      if (_is(w, 'want wants wanted need needs needed tell told ask asked') &&
          obj(x) &&
          !(RegExp('^(some|any|every|no)').hasMatch(x) && (w.startsWith('need') || w.startsWith('want'))) &&
          y == 'to' &&
          verb(at(i + 3))) {
        add('want_you_to', i, i + 2);
      }
      if (_is(w, 'do does did') && (subj(p) || p == 'really') && verb(x) && !_is(x, 'it do') && !has(i - 3, i, _whs)) add('emph_do', i, i + 1);
      if (_is(w, "n't ain't not never")) {
        for (var k = i + 1; k < i + 5; k++) {
          if (!_is(at(k), _neg)) continue;
          if (!has(i, k, 'but and if or') && !any(i, k, (z) => _punct(z) && z != '(' && z != ')' && z != '"') && !_is(at(k + 1), ', matter one')) add('dbl_neg', i, k);
          break;
        }
      }
      if ((form(w) == '비교급' && !_is(w, 'better later rather latter former over number lower inner outer upper other cover')) ||
          (w == 'more' && (pos(x).contains('형용사') || x == 'than') && p != 'no' && !_is(x, 'love time')) ||
          (_is(w, 'better later lower') && x == 'than') ||
          (w == 'better' && _is(p, "get feel feels much even getting no any a something is 's"))) {
        add('compar', i, i);
      }
      if ((form(w) == '최상급' || (w == 'most' && pos(x).contains('형용사'))) &&
          !_is(w, 'least interest last first rest west east test almost') &&
          !(w == 'most' && x == 'of')) {
        add('superl', i, i);
      }
      if (w == 'the' && _more(x)) {
        for (var k = i + 2; k < n; k++) {
          if (at(k) == 'the' && _more(at(k + 1))) {
            add('the_the', i, i + 1);
            break;
          }
        }
      }
      if (w == 'too' && x.isNotEmpty && !_is(x, 'much , many') && y == 'to' && verb(at(i + 3))) add('too_to', i, i + 2);
      if (w == 'too' && x == 'much' && y == 'to' && verb(at(i + 3))) add('too_to', i, i + 3);
      if (w == 'so' &&
          x.isNotEmpty &&
          ((at(i + 2) == 'that' && subj(at(i + 3))) || (at(i + 3) == 'that' && subj(at(i + 4)))) &&
          (pos(x).contains('형용사') || _is(x, 'much hard bad'))) {
        add('so_that', i, i + 2);
      }
      if (w == 'when' && x.isNotEmpty && !_is(x, "$_now $_then 's do did does will can 'll would")) add('when_cl', i, i);
      if (w == 'if' && !_is(p, 'as even only what')) {
        var e = i + 1;
        while (e < n && e < i + 5 && !_is(t[e], ', . ? ! ; :')) {
          e++;
        }
        final j = past3(i + 2), v = at(j);
        bool unreal(String z) => _is(z, "would could 'd might");
        if (hit.containsKey('if_had') || (has(i + 1, e, 'had') && pp(at(past3(t.indexOf('had', i) + 1))))) {
          add('if_had', i, i + 2);
        } else if ((_is(x, 'i he she it') && v == 'were') || ((any(0, i, unreal) || any(i + 3, n, unreal)) && past(v))) {
          add('if_past', i, j);
        } else if (subj(x) && !past(v) && v != "'d") {
          add('if_real', i, i);
        }
      }
      if (_is(w, 'wish wishing') && (p.isEmpty || _is(p, "i just 'm really and you we")) && (subj(x) || _is(x, 'that my the this your there'))) {
        if (!(x == 'you' && !_is(y, "were was could would had 'd knew did") && !past(y))) add('wish', i, i + 1);
      }
      if (w == 'as' && _is(x, 'if though')) add('as_if', i, i + 1);
      if (w == 'like' &&
          subj(x) &&
          y.isNotEmpty &&
          !_is(p, "i you we they would 'd n't do really") &&
          !_is(y, 'and , . ? !') &&
          (!_is(x, 'you it') || _is(y, "'re are 's is do was were never did"))) {
        add('as_if', i, i + 1);
      }
      if (w == ',' &&
          i >= 2 &&
          _is(x, "do does did is are was were have has can will would wo ca ain't") &&
          y == "n't" &&
          subj(at(i + 3)) &&
          (at(i + 4) == '?' || at(i + 4).isEmpty)) {
        add('ask_tag', i + 1, i + 3);
      }
    }
    if (hit.containsKey('must_have')) drop('must might');
    if (hit.containsKey('should_have')) drop('should could would might must');
    if (hit.containsKey('supposed')) drop('passive');
    if (hit.containsKey('better')) drop('past_perf');
    if (hit.containsKey('if_past') || hit.containsKey('if_had')) drop('would past_perf');
    if (hit.containsKey('even_if')) drop('if_real if_past');
    if (hit.containsKey('rather') || hit.containsKey('better')) drop('would');
    if (hit.containsKey('the_the')) drop('compar');
    if (hit.containsKey('cant_stop')) drop('can');
  }

  bool _more(String w) => form(w) == '비교급' || _is(w, 'more less better');

  void _haveAndBe(int i, String w, String p, String x, bool q) {
    const notPassive = 'had come run read set quit put let left lost';
    final modalNear = has(i - 3, i, 'must might may');
    if (_is(w, "$_now $_then") ||
        (w == "'s" && _is(p, '$_subj $_whs that there here everybody everything nobody nothing someone somebody love heart world baby'))) {
      final j = past3(i + 1, q), v = at(j);
      if (v == 'being' && pp(at(j + 1))) {
        add('passive', i, j + 1);
      } else if (ing(v) && !_is(v, _adjIng) && !(_is(v, "going goin'") && at(j + 1) == 'to' && verb(at(j + 2))) && p != 'what') {
        add(_is(w, _then) ? 'was_ing' : 'be_ing', i, j);
      } else if (w == "'s" && v == 'been') {
        if (p == 'it' && _is(at(j + 1), 'a so too years days hours months forever weeks')) {
          add('been_a_while', i, j + 1);
        } else if (ing(at(past3(j + 1)))) {
          add('perf_ing', i, j + 1);
        } else {
          add('perf', i, j);
        }
      } else if (w == "'s" && v == 'got') {
        // she's got
      } else if (pp(v) && p != 'there' && !_is(v, notPassive) && !(w == "'s" && _is(v, 'gone done finished born')) && !_is(v, _adjPp)) {
        add('passive', i, j);
      }
    }
    if (_is(w, 'been be being') && pp(x) && !_is(x, _adjPp) && !_is(x, '$notPassive got')) add('passive', i, i + 1);
    if (_is(w, "have has 've")) {
      final j = past3(i + 1, q), v = at(j);
      const modals = "should could would might must may 'd";
      final modal = has(i - 3, i, modals) && (_is(p, "$modals n't not never") || subj(p) || _is(p, _adverbs));
      if (modal && pp(v)) {
        add(modalNear ? 'must_have' : 'should_have', i - 1, j);
      } else if (v == 'been' && ing(at(past3(j + 1)))) {
        add('perf_ing', i, j + 1);
      } else if (v == 'got') {
        // I've got
      } else if (pp(v) && !_is(p, "to will 'll") && !(_is(v, 'hurt read set cut run hit') && w != "'ve")) {
        add('perf', i, j);
      }
    }
    if (_is(w, 'should could would might must')) {
      final k = past3(i + 1);
      if (_is(at(k), 'of a') && pp(at(k + 1))) add(_is(w, 'might must') ? 'must_have' : 'should_have', i, i + 2);
    }
    if (_is(w, 'shoulda coulda woulda musta mighta') && pp(at(past3(i + 1)))) add(w.startsWith('m') ? 'must_have' : 'should_have', i, i + 1);
    if (w == 'had' || (w == "'d" && x != 'better')) {
      final j = past3(i + 1, q && w == 'had'), v = at(j);
      if (w == "'d" ? ppOnly(v) : pp(v) && !_is(v, 'hurt read set cut run hit let to')) add(has(i - 4, i, 'if') ? 'if_had' : 'past_perf', i, j);
    }
  }

  // ── clauses and sentence patterns ── (cards2.py)
  void _clauses() {
    for (var i = 0; i < n; i++) {
      final w = t[i], p = at(i - 1), x = at(i + 1), y = at(i + 2), z = at(i + 3), o = at(i - 2);
      final s = _stop(p), e = end(i), v1 = subjAt(i + 1);
      final s2 = s || _is(p, "and but so oh baby yeah 'cause because");
      final asks = has(i, n, '?');
      if (w == 'that') {
        final u = thatUse(i);
        final id = u == 'rel_obj' && p == 'way' ? 'the_way' : _byThat[u];
        if (id != null && !(_is(id, 'so_that2 now_that') && v1 == null)) add(id, i, e);
      }
      if (w == 'what') {
        if (_byWhat[whatUse(i)] case final id?) add(id, i, e);
      }
      // that left out: I think (that) you're beautiful
      if (_is(w, _think) &&
          !_is(w, 'tell show find found remember explain see saw seen hear wish forget forgot told') &&
          v1 != null &&
          v1 < n &&
          !_is(p, "to 's") &&
          !(_is(w, 'thought dream hope promise') && _is(p, 'the a my your no')) &&
          !_is(x, 'that this your') &&
          !(x == 'you' && _is(w, 'feel felt show')) &&
          at(v1) != "n't") {
        add('that_drop', i, e);
      }
      if (_is(w, 'tell told') && obj(x) && subj(y) && subjAt(i + 2) != null && !s2) add('that_drop', i, e);
      if (_is(w, _adjThat) && w != 'so' && subj(x) && v1 != null && (_is(p, "$_now $_then 's") || _is(p, _adverbs))) add('that_adj', i, e);
      _relatives(i, w, p, x, y, o, e, v1);
      _questions(i, w, p, x, y, o, e, v1, s);
      _inversions(i, w, p, x, y, e, s, s2, asks);
      _it(i, w, p, x, y, e, s);
      _to(i, w, p, x, y, o, e);
      _ings(i, w, p, x, y, z, o, e, s, s2);
      _objects(i, w, p, x, y, z);
      _tenses(i, w, p, x, y);
      _lists(i, w, p, x, y, z, o, e, s2, v1);
      if (s && verb(w) && (_is(w, _verbs) || w == 'pick') && !_is(w, 'love baby dream do fight need want know')) {
        for (var k = i; k < n; k++) {
          if (!_is(t[k], 'and or')) continue;
          if (subj(at(k + 1)) && _is(at(k + 2), "'ll will might can")) add('imp_and', i, k + 2);
          break;
        }
      }
    }
  }

  void _relatives(int i, String w, String p, String x, String y, String o, int e, int? v1) {
    if (w == 'who' && !_stop(p) && (_is(p, _people) || noun(p)) && !_is(p, _think) && !_is(p, 'oh baby god')) add(v1 != null && subj(x) ? 'rel_obj' : 'rel_subj', i, e);
    if (w == 'which' && !_stop(p) && noun(p)) add('rel_which', i, e);
    if (w == 'whose' && p.isNotEmpty && (noun(p) || _is(p, _people) || p == ',')) add('rel_whose', i, e);
    if (_is(w, 'whom which') && _is(p, 'with to for in on of from by at') && i > 1) {
      add('rel_prep', i - 1, e);
      drop('rel_which');
    }
    if (w == 'where' && v1 != null && _is(p, 'place places world land room house home town city point street part somewhere there here sky dream')) add('rel_where', i, e);
    if (w == 'when' && v1 != null && _is(p, 'time times day days night nights moment year summer')) add('rel_when', i, e);
    if (_is(w, 'reason reasons') && (x == 'why' || (v1 != null && subj(x)))) add('rel_why', i, e);
    if (w == 'way' && _is(p, 'the that this') && v1 != null && (subj(x) || _is(x, _oneWho) || _is(x, 'my your'))) add('the_way', i, e);
    // everything (that) I need
    if (subj(x) &&
        v1 != null &&
        i + 2 < n &&
        !hit.containsKey('time_cl') &&
        (_is(w, 'everything all anything nothing something one only things thing somebody someone words place promises man girl woman boy song person friend part love life night') ||
            (noun(w) && det(p) && !_is(p, 'that no') && !_is(w, 'time way moment reason day night fact more') && !_is(w, _think)))) {
      var ok = p.isEmpty ||
          det(p) ||
          _is(p, "only of to is 's many other good best little not for than got have do about one these those bad first last") ||
          _is(w, 'everything anything something nothing someone somebody');
      if (w == 'all' && !(p.isEmpty || _is(p, "is 's , of that not for and 'cause"))) ok = false;
      if ((w == 'only' && p != 'the') || (w == 'one' && !_is(p, 'the only no'))) ok = false;
      // "in my heart I know": a phrase, then a sentence of its own
      if (noun(w) &&
          !_is(w, 'things thing girl man boy woman person words promises all one') &&
          has(i - 3, i - 1, 'in at on if when like by with for from to through all every into')) {
        ok = false;
      }
      if (ok) add('rel_omit', i, e);
    }
  }

  void _questions(int i, String w, String p, String x, String y, String o, int e, int? v1, bool s) {
    // I don't know why I love you
    if (_is(w, 'why how where who when') &&
        !_stop(p) &&
        (v1 != null ||
            (w == 'who' && fin(x) && !_is(x, 'do does did the')) ||
            (w == 'how' && y.isNotEmpty && (adj(x) || _is(x, 'much many long far hard deep')) && subjAt(i + 2) != null)) &&
        (_is(p, _think) || _is(p, "of about see ask asked 's is care learn me you wondering wonderin' understand")) &&
        !(w == 'when' && !_is(p, 'know knows tell say knew wonder ask')) &&
        !(_is(p, 'me you') && !_is(o, _tell) && !_is(o, 'ask asked asking'))) {
      add('indir_q', i, e);
    }
    if (_is(w, 'if whether') &&
        v1 != null &&
        (_is(p, "wonder wondering wonderin' know knows knew see ask asked sure tell care matter") || (obj(p) && _is(o, 'ask asked tell asking')))) {
      add('if_whether', i, e);
      drop('if_real');
    } else if (w == 'whether') {
      add('if_whether', i, e);
    }
    if (_is(w, 'how where who when') && x == 'to' && verb(y)) add('wh_to', i, i + 2);
    if (w == 'how' && s && (adj(x) || _is(x, 'much sweet')) && !t.contains('?') && (e == i + 1 || subj(y) || det(y))) add('how_ex', i, e);
    if (w == 'how' && x == 'come' && !_stop(y)) add('how_come', i, i + 1);
  }

  void _inversions(int i, String w, String p, String x, String y, int e, bool s, bool s2, bool asks) {
    if (s2 && _is(w, 'never seldom rarely hardly nowhere little not') && !asks) {
      for (var k = i + 1; k < i + 5 && k < n; k++) {
        if (_punct(at(k))) break;
        if (_is(at(k), 'have has had did do does was were will would could can should is am') &&
            _is(at(k + 1), '$_subj the my') &&
            (w != 'not' || _is(x, 'once a since until only one')) &&
            k - i <= (_is(w, 'not never') ? 4 : 1)) {
          add('inv_neg', i, k + 1);
          break;
        }
        if (subj(at(k))) break;
      }
    }
    if (s2 && w == 'only') {
      for (var k = i + 1; k < i + 7 && k < n - 1; k++) {
        if (_is(at(k), 'did do does can could will would was have') && subj(at(k + 1)) && _is(x, 'then when now after if by in once')) {
          add('inv_only', i, k + 1);
          break;
        }
      }
    }
    if (_is(w, 'so neither nor') && _is(x, _aux) && !_is(x, "'s 'm 're 'll 'd 've") && _is(y, '$_subj the my') && !asks && (w != 'so' || _stop(at(i + 3)))) add('inv_so', i, i + 2);
    if (s2 &&
        ((_is(w, 'here there') && _is(x, 'comes come goes go stands lies') && y.isNotEmpty && y != 'for') ||
            (_is(w, 'down up out in away along off') && _is(x, 'came comes goes went falls fell') && (det(y) || subj(y))))) {
      add('inv_here', i, i + 2);
    }
    if (s &&
        !asks &&
        subj(x) &&
        ((w == 'had' && pp(at(past3(i + 2)))) || (w == 'were' && n > 3 && _is(y, 'to a the not in')) || (w == 'should' && verb(y) && has(i, n, ',')))) {
      add('inv_if', i, i + 2);
    }
    if (s2 && w == 'may' && _is(x, '$_subj the your my god all') && !asks) {
      add('inv_may', i, e);
      drop('might');
    }
    if (s2 && (w == "ain't" || (w == 'do' && x == "n't"))) {
      final k = i + (w == "ain't" ? 1 : 2);
      if ((at(k) == 'no' && at(k + 1) == 'one') || (at(k) == 'nobody' && at(k + 1).isNotEmpty)) add('inv_aint', i, k);
    }
  }

  void _it(int i, String w, String p, String x, String y, int e, bool s) {
    if (w == 'it' && _is(x, "'s is was 'll ain't will would 'd gets feels seems be")) {
      var k = i + 2;
      while (_is(at(k), _adverbs) || _is(at(k), "be so too much pretty kinda very getting gettin' a such")) {
        k++;
      }
      final a = at(k), b = at(k + 1);
      if ((adj(a) || _is(a, _itAdj)) && !_is(a, 'about meant')) {
        if ((b == 'to' && verb(at(k + 2))) || (b == 'for' && at(k + 3) == 'to')) {
          if (!hit.containsKey('too_to')) add('it_to', i, k + 2);
        } else if (subj(b) && subjAt(k + 1) != null && _is(a, _itAdj) && a != 'time') {
          add('it_that', i, e);
        }
      }
    }
    if (_is(w, "make makes made making find found makin'") && x == 'it') {
      var k = past3(i + 2);
      while (_is(at(k), 'so too very real')) {
        k++;
      }
      if (adj(at(k)) && ((at(k + 1) == 'to' && verb(at(k + 2))) || at(k + 1) == 'for')) add('make_it_to', i, k + 2);
    }
    if (w == 'it' && (_is(x, 'takes took') || (_is(x, "'ll 'd will would ain't do") && (y == 'take' || at(i + 3) == 'take'))) && has(i + 2, e + 1, 'to')) add('it_takes', i, e);
    if ((w == 'it' && !_is(p, 'all what than as') && (_is(x, 'seems seemed') || (_is(x, 'looks sounds') && y == 'like'))) ||
        (s && _is(w, 'seems looks') && _is(x, 'like that'))) {
      add('it_seems', i, i + 2);
    }
  }

  void _to(int i, String w, String p, String x, String y, String o, int e) {
    if (w != 'to') return;
    if (p.isNotEmpty && verb(x) && pos(x) != '명사') {
      if (_is(p, _toAdj) && !hit.containsKey('it_to') && !hit.containsKey('too_to')) {
        add('to_adj', i - 1, i + 1);
      } else if (p == 'enough' || o == 'enough') {
        add('enough_to', i - 1, i + 1);
      } else if (p == 'about' && (_is(o, "$_now $_then 's") || _is(o, _adverbs))) {
        add('about_to', i - 1, i + 1);
      } else if (p == 'not') {
        add('not_to', i - 1, i + 1);
      } else if (_is(p, 'seem seems seemed appear') || (p == 'out' && _is(o, 'turned turns'))) {
        add('to_seem', i - 1, i + 1);
      } else if ((_is(p, _toNoun) || (noun(p) && det(o) && o != 'that' && !_is(p, _think))) &&
          !_is(p, 'need love like') &&
          !((obj(p) || p == 'one') && _is(o, 'want need tell ask get wants needs')) &&
          !hit.containsKey('it_takes')) {
        add('to_noun', i - 1, i + 1);
      } else if (!_is(p, 'try used') && (_goes(p) || _goes(o))) {
        add('to_purp', i, e);
      }
    }
    if (x == 'have' && pp(y) && y != 'hurt' && !_is(p, 'used going')) add('to_have', i, i + 2);
  }

  static bool _goes(String w) => _is(w, 'go went come came here stay live back fight run try');

  void _ings(int i, String w, String p, String x, String y, String z, String o, int e, bool s, bool s2) {
    if (ing(w)) {
      if (s2 && p != 'so') {
        int? vb;
        for (var k = i + 1; k <= e && vb == null; k++) {
          final v = at(k), b = at(k - 1);
          if (v == "'s" && !(obj(b) && k > i + 1)) continue;
          if (has(i, k, 'when if that who while where')) break;
          if (!_is(v, "is 's was makes feels ai ain't")) continue;
          final ownSubject = _is(b, 'that what who there where') || (subj(b) && !(_is(b, 'you it') && v != 'ai' && k == i + 2));
          if (!ownSubject) vb = k;
        }
        if (vb != null && vb - i <= 6) {
          add('ger_subj', i, vb);
        } else if (at(e + 1) == ',' && subjAt(e + 2) != null && x.isNotEmpty && !_is(w, "going goin'")) {
          drop('ger_subj');
          add('pc_ing', i, e);
        }
      } else if (p == 'like' ? subj(o) || _is(o, "n't really") : _is(p, _gerund)) {
        add('ger_obj', i - 1, i);
      } else if ((_is(p, _prep) && !_is(p, 'like when while in on at with')) || (_is(p, 'in at with') && (obj(x) || det(x)))) {
        add('ger_prep', i - 1, i);
      } else if (_is(p, 'while when')) {
        add('pc_ing', i - 1, i);
      }
      if (at(i - 3) == 'with' && det(o) && noun(p)) add('with_o', i - 3, i);
    }
    // a heart broken by love
    if (pp(w) &&
        !past(w) &&
        (ppOnly(w) || _is(w, 'made lost left built caught found held torn closed filled called covered painted wrapped locked buried written crossed tied')) &&
        noun(p) &&
        (det(o) || _is(o, 'of full')) &&
        _is(x, 'in by of from on with for to up down like inside') &&
        at(i - 3) != 'with') {
      add('n_pp', i - 1, e);
    }
    if (w == 'with' && det(x) && noun(y) && ((pp(z) && !_is(z, 'had said come put')) || _is(z, 'open down up on out off wide'))) add('with_o', i, i + 3);
    if (s &&
        pp(w) &&
        !(past(w) && !(w.endsWith('ed') || _is(w, 'lost caught left stuck made held torn'))) &&
        _is(x, 'in by on with from up between to like inside down out') &&
        !_is(w, 'come run put been gone cut let hit shut set got used') &&
        at(e + 1) == ',' &&
        subjAt(e + 2) != null) {
      add('pc_pp', i, e);
    }
    if (w == 'having' && x != 'a' && pp(at(past3(i + 1)))) add('having_pp', i, i + 1);
  }

  void _objects(int i, String w, String p, String x, String y, String z) {
    if (_is(w, _sense) && (obj(x) || (det(x) && x != 'that' && noun(y)))) {
      final k = obj(x) ? i + 2 : i + 3;
      if (ing(at(k))) {
        add('see_ing', i, k);
      } else if (verb(at(k)) && pos(at(k)) == '동사' && x != 'it') {
        add('see_do', i, k);
      }
    }
    if (_is(w, 'help helps helped') && obj(x) && (verb(y) || y == 'to')) add('help_do', i, i + 2);
    if (_is(w, 'get got gets') && obj(x) && !RegExp('^(some|any|every|no)').hasMatch(x) && y == 'to' && verb(z)) add('get_to', i, i + 3);
    if (_is(w, 'get got have had getting') && det(x) && !_is(x, 'that no') && noun(y) && pp(z) && !_is(z, 'left made put had')) add('have_pp', i, i + 3);
    if (_is(w, "make makes made making makin' keep keeps kept drive drives driving leave left turn set") &&
        obj(x) &&
        (adj(at(past3(i + 2))) || (y == 'so' && adj(z))) &&
        !hit.containsKey('make_do') &&
        !hit.containsKey('make_it_to') &&
        !_is(y, 'my one back')) {
      add('make_adj', i, i + 2);
    }
    if (_is(w, "give gave gives show showed tell told bring brought buy bought send sent giving givin' teach lend") &&
        obj(x) &&
        x != 'it' &&
        ((det(y) && y != 'that') || _is(y, 'something everything love one all more nothing anything time') || (noun(y) && !verb(y)))) {
      add('give_oo', i, i + 2);
    }
    if (_is(w, _link) &&
        p.isNotEmpty &&
        !_is(p, 'the a') &&
        (adj(x) || (_is(x, 'so too') && adj(y))) &&
        !hit.containsKey('get_pp') &&
        !_is(x, 'back right one like down') &&
        !(_is(w, "go goes going goin' went turn turned gone") && !_is(x, 'crazy insane mad wrong cold blind blue red wild')) &&
        !(w == 'got' && noun(y))) {
      add('link_adj', i, i + 1);
    }
  }

  void _tenses(int i, String w, String p, String x, String y) {
    if (_is(w, "will 'll would 'd could should might must may can gonna")) {
      var k = past3(i + 1);
      if (subj(at(k))) k++;
      k = past3(k);
      if (at(k) == 'be') {
        final j = past3(k + 1), v = at(j);
        if (ing(v) && _is(w, "will 'll gonna") && !_is(v, _adjIng)) {
          add('will_ing', i, j);
        } else if (pp(v) && !_is(v, _adjPp) && !_is(v, 'there come read set let')) {
          add('modal_pass', i, j);
          drop('passive');
        }
      }
      if (at(k) == 'have' && pp(at(past3(k + 1))) && _is(w, "will 'll")) add('will_have', i, k + 1);
      if (w == 'must' && at(k) == 'be' && !(pp(at(k + 1)) && !_is(at(k + 1), _adjPp))) {
        add('must_be', i, k);
        drop('must');
      }
    }
    final been = past3(i + 1);
    if (at(been) == 'been') {
      if (_is(w, "had 'd") && ing(at(been + 1))) {
        add('had_ing', i, been + 1);
        drop('past_perf');
      }
      if (_is(w, "have has 've")) {
        final j = past3(been + 1);
        if (pp(at(j)) && !_is(at(j), _adjPp)) {
          add('have_been_pp', i, j);
          drop('passive');
        }
      }
    }
    if (_is(w, "'ve have has 's") && x == 'got' && y != 'to' && !(w == "'s" && !subj(p))) add('have_got', i, i + 1);
  }

  void _lists(int i, String w, String p, String x, String y, String z, String o, int e, bool s2, int? v1) {
    if (_is(w, 'need needs needed') && x == 'to') add('need_to', i, i + 1);
    if (_is(w, 'do does did') && x == "n't" && y == 'have' && z == 'to') {
      add('not_have_to', i, i + 3);
      drop('have_to');
    }
    if (w == 'able' && x == 'to') add('able_to', i, i + 1);
    if (_is(w, "'d would") && _is(x, 'like love') && y == 'to') {
      add('would_like', i, i + 2);
      drop('would');
    }
    if (w == 'shall') add('shall', i, i);
    if (_is(w, 'ought oughta')) add('ought', i, i + 1);
    if (_is(w, 'may might') && x == 'as' && y == 'well') {
      add('as_well', i, i + 2);
      drop('might');
    }
    if (w == 'if' && x == 'only' && y.isNotEmpty && !_is(y, 'in for')) add('if_only', i, i + 1);
    if (w == 'unless') add('unless', i, e);
    if (w == 'if' && x == 'it' && _is(y, _then) && _is(z, "n't not") && at(i + 4) == 'for') add('if_werent', i, i + 4);
    if (w == 'while' && !_is(p, 'a little long the') && v1 != null) add('while_cl', i, e);
    if (w == 'since' && v1 != null) add('since_cl', i, e);
    if (_is(w, 'before after') && v1 != null && !_is(p, _now)) add('before_cl', i, e);
    if (((w == 'time' && _is(p, 'every each next last first')) || (_is(w, 'moment minute second day night') && _is(p, 'the every'))) &&
        subj(x) &&
        v1 != null &&
        !(p == 'the' && _is(o, 'for to of'))) {
      add('time_cl', i - 1, e);
      drop('rel_omit');
    }
    if (_is(w, 'though although') && !_is(p, 'even as') && !_stop(x)) add('though', i, i);
    if (w == 'as' &&
        !_is(p, 'long much soon far good well same such') &&
        (subj(x) || _is(x, _oneWho) || _is(x, 'the my your')) &&
        v1 != null &&
        !has(i - 4, i, 'as') &&
        !_is(at(e), 'be can') &&
        !adj(p)) {
      add('as_cl', i, e);
    }
    if (w == 'once' && v1 != null && !_is(p, 'at only more for was') && (s2 || (n > 5 && !subj(p) && !_is(p, _aux)))) add('once_cl', i, e);
    if (w == 'by' && x == 'the' && y == 'time') add('by_time', i, i + 2);
    if ((w == 'either' && has(i, e + 1, 'or')) || (w == 'neither' && has(i, n, 'nor'))) add('either', i, e);
    if (w == 'not' && _is(x, 'only just') && has(i, n, 'but')) add('not_only', i, n - 1);
    // comparison
    if (_is(w, 'much even far way') && er(x) && p != 'how') add('much_er', i, i + 1);
    if (er(w) && x == 'and' && y == w) add('er_er', i, i + 2);
    if ((form(w) == '최상급' || _is(w, 'best worst most first only')) && x != 'ever') {
      for (var k = i; k <= e; k++) {
        if (at(k) == 'ever' && has(k - 3 > i ? k - 3 : i, k, _subj)) {
          add('best_ever', i, e);
          break;
        }
      }
    }
    if (w == 'than' && x == 'ever') add('than_ever', i, i + 1);
    if (w == 'such' && _is(x, 'a an')) add('such_a', i, i + 1);
    // no and not
    if (w == 'anymore' ||
        (w == 'no' && x == 'longer') ||
        (w == 'any' && x == 'more' && _stop(y)) ||
        (w == 'no' && x == 'more' && _stop(y) && has(0, i, "n't not ain't never $_subj"))) {
      add('no_longer', i, i + 1);
    }
    if (w == 'nothing' && x == 'but') add('nothing_but', i, i + 1);
    if (_is(w, 'hardly barely scarcely')) add('hardly', i, i);
    if (_is(w, "not n't") && _is(x, 'all every everybody everyone everything always')) add('not_all', i, i + 1);
    if (w == 'without') {
      for (var k = 0; k < i; k++) {
        if (_is(at(k), 'can could') && has(k, i, "n't")) add('cant_without', 0, e);
      }
    }
    if (w == 'nor') add('nor', i, i);
    // spoken
    if (w == 'been' && subj(p) && p != 'it' && !_is(o, _aux) && !t.contains('?')) add('been_drop', i - 1, i);
    if (w == 'at' && subj(p) && o == 'where') add('where_at', i - 2, i);
    if (w == 'was' && _is(p, 'you we they') && !_is(o, 'of between with for to and')) add('was_we', i - 1, i);
    if (w == 'got' && subj(p) && _is(x, 'a an no the my your this nothing something everything so you') && !_is(y, "feeling feelin'")) add('got_have', i, i);
  }

  /// Where two cards say the same, the closer one stays.
  void _tidy() {
    const over = {
      'best_ever': 'superl rel_omit rel_obj', 'rel_when': 'when_cl', 'much_er': 'compar', 'er_er': 'compar', 'have_been_pp': 'perf passive', //
      'what_if': 'if_real', 'even_if': 'though', 'inv_aint': 'dbl_neg aint', 'inv_may': 'might', 'cant_stop': 'ger_obj', 'if_only': 'if_real if_past', //
      'must_be': 'must', 'see_ing': 'see_do',
    };
    over.forEach((id, others) {
      if (hit.containsKey(id)) drop(others);
    });
  }

  // ── written patterns ── (cards3.py)

  /// The last word of [slots] read from [i], or null. A slot is words split by |; ^ a clause starts here, $ ends here,
  /// *3 up to three words between, !word not this one, ~V a word that can be a verb (see [_class]), ~S a subject.
  int? match(List<String> slots, int i, [int a = 0]) {
    if (a == slots.length) return i - 1;
    final s = slots[a];
    if (s == '^') return i == 0 || _punct(t[i - 1]) || _is(t[i - 1], "and but so oh cause 'cause") ? match(slots, i, a + 1) : null;
    if (s == r'$') return i >= n || _punct(t[i]) ? match(slots, i, a + 1) : null;
    if (s.startsWith('!')) return i < n && s.substring(1).split('|').contains(t[i]) ? null : match(slots, i, a + 1);
    if (s.startsWith('*')) {
      for (var m = 0; m <= int.parse(s.substring(1)); m++) {
        if (i + m > n || any(i, i + m, _punct)) return null;
        if (match(slots, i + m, a + 1) case final e?) return e;
      }
      return null;
    }
    if (i >= n) return null;
    for (final o in s.split('|')) {
      final int? next;
      if (o == '~S') {
        next = subjAt(i);
      } else {
        next = o.startsWith('~') ? (_class(o.substring(1), i) ? i + 1 : null) : (o == t[i] ? i + 1 : null);
      }
      if (next == null) continue;
      if (match(slots, next, a + 1) case final e?) return e;
    }
    return null;
  }

  /// Plurals made by a rule: the end of the word, and the end of its base.
  static final _plurals = {
    'ES': (RegExp(r'(s|x|z|ch|sh)es$'), RegExp(r'(s|x|z|ch|sh)$')),
    'IES': (RegExp(r'ies$'), RegExp(r'[^aeiou]y$')),
    'VES': (RegExp(r'ves$'), RegExp(r'fe?$')),
    'OES': (RegExp(r'oes$'), RegExp(r'o$')),
  };
  static const _both = 'kisses wishes leaves lives matches dresses touches bosses stitches lashes watches';
  bool _plural(String c, int i) {
    final w = t[i], before = at(i - 1);
    final (end, start) = _plurals[c]!;
    if (!end.hasMatch(w) || !start.hasMatch(base(w)) || _is(before, 'he she it who')) return false;
    // a verb as well: kisses, he leaves
    if (_is(w, _both)) {
      if (_takesObject(i)) return false;
      return _is(before,
              'the a an my your his her its our their these those some any no of all both two three four five six seven many few more other thousand million hundred and with like in autumn') ||
          adj(before) ||
          ing(before);
    }
    return form(w).contains('복수형');
  }

  static const _nounsPlace = 'the a an my your his her its our their these those some any no of two three four five six seven many few thousand million hundred with autumn';

  /// my baby leaves me: a word that is a noun as well, with somebody after it.
  bool _takesObject(int i) {
    final before = at(i - 1);
    return _is(t[i], _both) && _is(at(i + 1), 'me you him her us them') && !_is(before, _nounsPlace) && !adj(before) && !ing(before);
  }

  /// he leaves: a word in -s right after its subject, or one that is only a verb and has no noun's place.
  bool _third(int i) {
    final w = t[i], b = base(w), f = form(w), before = at(i - 1);
    if (!w.endsWith('s') || b == w || _is(w, "does has is was 's")) return false;
    if (_is(before, 'he she it who everybody everyone somebody someone nobody everything nothing something') ||
        (i > 1 && _is(before, 'never always just really still only') && _is(at(i - 2), 'he she it who'))) {
      return f.contains('3인칭') || f.contains('복수형');
    }
    if (_takesObject(i)) return true;
    return f.startsWith('3인칭') &&
        !_is(before, _nounsPlace) &&
        !adj(before) &&
        !ing(before) &&
        !(pp(before) || (verb(before) && !pos(before).contains('명사'))) &&
        !_is(w, _both) &&
        !_is(w, 'ties signs rides moves cues rounds promises amends thanks waves lies cuddles counters trades bows kicks compliments smiles waters upsets hopes dreams cares winds sounds senses honors keeps') &&
        !_is(before, 'me us them him you ya for up to at by on from make makes made say said') &&
        at(i + 1) != 'of';
  }

  bool _class(String c, int i) {
    final w = t[i];
    return !_punct(w) &&
      switch (c) {
        'V' => verb(w),
        'ING' => ing(w),
        'PP' => pp(w) && !_is(w, _adjPp),
        'PPA' => pp(w),
        'ADJ' => adj(w),
        'PAST' => past(w),
        'SUP' => form(w) == '최상급' || _is(w, 'best worst most'),
        'ER' => (form(w) == '비교급' && !_is(w, _erNot)) || _is(w, 'better worse more less later'),
        'NOUN' => noun(w) && !_is(w, 'one more matter way good doubt'),
        'ES' || 'IES' || 'VES' || 'OES' => _plural(c, i),
        'THIRD' => _third(i),
        'ANY' => true,
        _ => throw ArgumentError(c),
      };
  }
}
