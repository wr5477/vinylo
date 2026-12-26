import 'dictionary.dart' show stemEnglish;

/// Finds an English meaning ("to miss", "to fall in love") in an English translation whatever form it
/// takes there: missed, missing, fell in love. For the cards of words whose meanings are English
/// (Spanish -> English, QA #129); Korean meanings have [koreanMeaningIn].

/// Whether [meaning] shows up in [translation]; a "," parts near-synonyms, any of which will do.
bool englishMeaningIn(String meaning, String translation) => englishMeaningSpan(meaning, translation) != null;

/// Where [translation] says [meaning], from its first word to its last, as (start, end).
(int, int)? englishMeaningSpan(String meaning, String translation) {
  final words = _words(translation);
  for (final part in meaning.replaceAll(_note, ' ').split(',')) {
    var want = _words(part);
    if (want.length > 1 && want.first.text == 'to') want = want.sublist(1);
    // "to be sorry" is "I'm so sorry", "one's way" is "my way"
    final telling = [for (final w in want) if (!_blank.contains(w.text)) w];
    if (telling.isNotEmpty) want = telling;
    if (want.isEmpty) continue;
    for (var i = 0; i < words.length; i++) {
      if (!want.first.meets(words[i])) continue;
      var at = i, ok = true;
      for (final w in want.skip(1)) {
        // give it up, take your jacket off
        final next = [for (var j = at + 1; j < words.length && j <= at + 1 + _gap; j++) if (w.meets(words[j])) j].firstOrNull;
        if (next == null) {
          ok = false;
          break;
        }
        at = next;
      }
      if (ok) return (words[i].start, words[at].end);
    }
  }
  return null;
}

/// Words that may stand between two of a meaning.
const _gap = 2;
final _note = RegExp(r'\([^)]*\)');

/// Words of a meaning that stand for others, or say nothing next to the rest of it.
const _blank = {'a', 'an', 'the', 'be', "one's", "someone's", 'someone', 'something', 'somebody', 'oneself', 'sb', 'sth'};

class _Word {
  final String text;
  final Set<String> stems;
  final int start, end;
  _Word(this.text, this.start, this.end) : stems = _stems(text);
  bool meets(_Word o) => stems.any(o.stems.contains);
}

final _token = RegExp(r"'?\p{L}+(?:'\p{L}+)*'?", unicode: true);

/// Written as one, said as two: I'm, don't, gonna.
const _whole = {
  "can't": ['can', 'not'], 'cannot': ['can', 'not'], "won't": ['will', 'not'], "ain't": ['be', 'not'], 'gonna': ['going', 'to'], 'wanna': ['want', 'to'],
  'gotta': ['have', 'to'], "'cause": ['because'], 'cause': ['because', 'cause'], "'til": ['until'], 'til': ['until'], 'till': ['until'], 'gimme': ['give', 'me'],
  'lemme': ['let', 'me'], "let's": ['let', 'us'], "y'all": ['you', 'all'], "'em": ['them'], 'ok': ['okay'],
};
const _tails = {"n't": 'not', "'m": 'am', "'re": 'are', "'ll": 'will', "'ve": 'have', "'d": 'would', "'s": "'s"};

List<_Word> _words(String s) {
  final out = <_Word>[];
  final text = s.toLowerCase().replaceAll('’', "'");
  for (final m in _token.allMatches(text)) {
    var t = m[0]!;
    void add(String w) => out.add(_Word(w, m.start, m.end));
    // someone's stays one word; so do lovin' and one's
    if (_whole[t] case final parts?) {
      parts.forEach(add);
      continue;
    }
    if (t.endsWith("in'") && t.length > 4) t = '${t.substring(0, t.length - 1)}g';
    if (!_tails.containsKey(t) && !_blank.contains(t)) t = t.replaceAll(RegExp(r"^'+|'+$"), '');
    final tail = _blank.contains(t) ? null : _tails.keys.where((x) => t.length > x.length && t.endsWith(x)).firstOrNull;
    if (tail == null) {
      add(t);
    } else {
      add(t.substring(0, t.length - tail.length));
      add(_tails[tail]!);
    }
  }
  return out;
}

Set<String> _stems(String w) => {
      stemEnglish(w),
      // cried, tried: stemEnglish knows cries
      if (w.length > 4 && w.endsWith('ied')) stemEnglish('${w.substring(0, w.length - 3)}y'),
      // dying, lying
      if (w.length > 4 && w.endsWith('ying')) stemEnglish('${w.substring(0, w.length - 4)}ie'),
      for (final b in _base[w] ?? const <String>[]) stemEnglish(b),
    };

/// Irregular forms -> their words; found is also a word of its own.
final Map<String, List<String>> _base = () {
  final out = <String, List<String>>{};
  for (final row in _irregular.trim().split(RegExp(r'\s*[;\n]\s*'))) {
    final [base, ...forms] = row.trim().split(' ');
    for (final f in forms) {
      (out[f] ??= []).add(base);
    }
  }
  return out;
}();

const _irregular = '''
be am is are was were been being 's; have has had having; do does did done; go went gone goes; can could; will would; may might; shall should
arise arose arisen; awake awoke awoken; bear bore borne born; beat beaten; become became; begin began begun; bend bent; bet bet; bind bound; bite bit bitten
bleed bled; blow blew blown; break broke broken; breed bred; bring brought; build built; burn burnt; buy bought; catch caught; choose chose chosen; cling clung
come came; creep crept; deal dealt; dig dug; draw drew drawn; dream dreamt; drink drank drunk; drive drove driven; eat ate eaten; fall fell fallen; feed fed; feel felt
fight fought; find found; flee fled; fly flew flown; forbid forbade forbidden; forget forgot forgotten; forgive forgave forgiven; freeze froze frozen; get got gotten
give gave given; grind ground; grow grew grown; hang hung; hear heard; hide hid hidden; hold held; keep kept; kneel knelt; know knew known; lay laid; lead led; lean leant
leave left; lend lent; lie lay lain; light lit; lose lost; make made; mean meant; meet met; mistake mistook mistaken; pay paid; prove proven; ride rode ridden; ring rang rung
rise rose risen; run ran; say said; see saw seen; seek sought; sell sold; send sent; sew sewn; shake shook shaken; shine shone; shoot shot; show shown; shrink shrank shrunk
sing sang sung; sink sank sunk; sit sat; sleep slept; slide slid; speak spoke spoken; spend spent; spill spilt; spin spun; spit spat; spring sprang sprung; stand stood
steal stole stolen; stick stuck; sting stung; stink stank stunk; strike struck; strive strove; swear swore sworn; sweep swept; swell swollen; swim swam swum; swing swung
take took taken; teach taught; tear tore torn; tell told; think thought; throw threw thrown; tread trod; understand understood; undo undid undone; wake woke woken
wear wore worn; weave wove woven; weep wept; win won; wind wound; withdraw withdrew withdrawn; write wrote written
man men; woman women; child children; foot feet; tooth teeth; mouse mice; life lives; wife wives; knife knives; wolf wolves; leaf leaves; thief thieves; half halves; person people
use used; tie tying; die dying; lie lying''';
