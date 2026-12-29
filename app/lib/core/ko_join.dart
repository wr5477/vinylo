/// Why a Korean word looks as it does (QA #129): 어긋나다 + 아 is 어긋나, for the two ㅏ merge. The forms an ending
/// can make on a stem are tried, and the one the word starts with is it, so irregular stems need no list.
/// tools/dict/ko/grammar/joins.py makes the examples of the cards; the test holds the two together.
library;

/// [stem] + [ending], as the ending is written there (아, not 어), gives [made]; [why] is a key of joins.txt.
typedef KoJoin = ({String stem, String ending, String made, String why});

const _v = 'ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ';
const _none = 0, _nieun = 4, _digeut = 7, _rieul = 8, _rieulMieum = 10, _mieum = 16, _bieup = 17, _siot = 19, _ssangSiot = 20, _hieut = 27;

(int, String, int) _split(String c) {
  final n = c.codeUnitAt(0) - 0xAC00;
  return (n ~/ 588, _v[n ~/ 28 % 21], n % 28);
}

String _make(int l, String v, [int t = 0]) => String.fromCharCode(0xAC00 + (l * 21 + _v.indexOf(v)) * 28 + t);
String _last(String s) => s[s.length - 1];
String _init(String s) => s.substring(0, s.length - 1);

/// 가 with the final consonant [t]: 간.
String _final(String s, int t) {
  final (l, v, _) = _split(_last(s));
  return _init(s) + _make(l, v, t);
}

bool _bright(String s) => 'ㅏㅑㅗ'.contains(_split(_last(s)).$2);

/// How the first [ending] (as the analyzer names it: 어, 으면) went onto [lemma] in [word]; null when no rule gives the word.
KoJoin? koJoin(String lemma, String ending, String word, {bool noun = false}) {
  if (!RegExp(r'^[가-힣]+$').hasMatch(lemma) || (!noun && (lemma.length < 2 || !lemma.endsWith('다')))) return null;
  final stem = noun ? lemma : _init(lemma);
  if (noun && ending == '이다') return _copula(stem, word);
  KoJoin? best;
  for (final (shown, made, why) in noun ? _onNoun(stem, ending) : _onStem(stem, ending)) {
    // the longest that fits: 내어 is 내 + 어 written out, not merged
    if (word.startsWith(made) && made.length > (best?.made.length ?? 0)) best = (stem: stem, ending: shown, made: made, why: why);
  }
  return best;
}

/// 사랑이야 keeps the 이 of 이다, 자유지만 drops it.
KoJoin? _copula(String noun, String word) {
  if (!word.startsWith(noun) || word.length == noun.length) return null;
  final (l, v, _) = _split(word[noun.length]);
  if (l == 11 && v == 'ㅣ') return (stem: noun, ending: '이다', made: '$noun이-', why: 'copula');
  return _split(_last(noun)).$3 == _none ? (stem: noun, ending: '이다', made: '$noun-', why: 'copula_drop') : null;
}

Iterable<(String, String, String)> _onNoun(String s, String ending) sync* {
  final t = _split(_last(s)).$3;
  if (ending == 'ㄴ' || ending == 'ㄹ') {
    if (t == _none) yield (ending, _final(s, ending == 'ㄴ' ? _nieun : _rieul), 'noun_short');
    return;
  }
  const pairs = {'은', '는', '이', '가', '을', '를', '과', '와', '아', '야', '이야', '이에요', '예요', '이랑', '랑', '으로', '로', '이라도', '라도', '이나', '나', '이나마', '나마', '이란', '란', '이라는', '라는', '이라면', '라면', '으로서', '로서', '으로써', '로써'};
  final why = !pairs.contains(ending)
      ? 'noun_add'
      : t == _none
          ? 'noun_vowel'
          : t == _rieul && ending.startsWith('로')
              ? 'noun_l'
              : 'noun_consonant';
  yield (ending, s + ending, why);
}

Iterable<(String, String, String)> _onStem(String s, String ending) sync* {
  if (ending.startsWith('어') || ending.startsWith('었')) {
    final past = ending.startsWith('었'), rest = ending.substring(1);
    for (final (vowel, open, why) in _withA(s)) {
      final shown = vowel == '아' ? (past ? '았' : '아') : vowel == '여' ? (past ? '였' : '여') : (past ? '었' : '어');
      yield (shown + rest, (past ? _final(open, _ssangSiot) : open) + rest, why);
    }
    return;
  }
  final (_, _, t) = _split(_last(s));
  final j = switch (ending[0]) { '은' => _nieun, '을' => _rieul, '음' => _mieum, '읍' => _bieup, _ => null };
  if (ending.startsWith('으')) {
    final rest = ending.substring(1);
    if (rest.isEmpty) return;
    if (t == _none) {
      yield (rest, s + rest, 'vowel');
    } else if (t == _rieul) {
      yield (rest, s + rest, 'l');
      yield (rest, _final(s, _none) + rest, 'l_drop');
    } else {
      yield (ending, s + ending, 'consonant');
    }
    if (t == _digeut) yield (ending, _final(s, _rieul) + ending, 'd');
    if (t == _bieup) yield (rest, '${_final(s, _none)}우$rest', 'b');
    if (t == _siot) yield (ending, _final(s, _none) + ending, 's');
    if (t == _hieut) yield (rest, _final(s, _none) + rest, 'h_drop');
    return;
  }
  if (j != null) {
    final rest = ending.substring(1);
    final short = {_nieun: 'ㄴ', _rieul: 'ㄹ', _mieum: 'ㅁ', _bieup: 'ㅂ'}[j]! + rest;
    if (t == _none) {
      yield (short, _final(s, j) + rest, 'vowel');
    } else if (t == _rieul) {
      yield (short, _final(s, j == _mieum ? _rieulMieum : j) + rest, j == _rieul || j == _mieum ? 'l' : 'l_drop');
    } else {
      yield (ending, s + ending, 'consonant');
    }
    if (t == _digeut) yield (ending, _final(s, _rieul) + ending, 'd');
    if (t == _bieup) yield (short, _final(s, _none) + _make(11, 'ㅜ', j) + rest, 'b');
    if (t == _siot) yield (ending, _final(s, _none) + ending, 's');
    if (t == _hieut) yield (short, _final(s, j) + rest, 'h_drop');
    return;
  }
  yield (ending, s + ending, 'add');
  if (t == _rieul) yield (ending, _final(s, _none) + ending, 'l_drop');
}

/// The stem with 아/어 on it, every way it could be, the likeliest first.
Iterable<(String, String, String)> _withA(String s) sync* {
  final (l, v, t) = _split(_last(s));
  final bright = _bright(s);
  final a = bright ? '아' : '어', why = bright ? 'bright' : 'dark';
  if (_last(s) == '하') {
    yield ('여', '${_init(s)}해', 'ha');
    return;
  }
  // the vowel before a dropped ㅡ, or before 르, decides
  final back = s.length > 1 && _bright(_init(s));
  if (t == _none) {
    if (v == 'ㅏ') yield ('아', s, 'same_a');
    if ('ㅓㅕㅐㅔ'.contains(v)) yield ('어', s, 'same_e');
    const fused = {'ㅗ': 'ㅘ', 'ㅜ': 'ㅝ', 'ㅣ': 'ㅕ', 'ㅚ': 'ㅙ'};
    if (fused[v] case final f?) yield (a, _init(s) + _make(l, f), 'fuse');
    if (_last(s) == '르' && s.length > 1 && _split(_last(_init(s))).$3 == _none) {
      yield (back ? '아' : '어', _final(_init(s), _rieul) + (back ? '라' : '러'), 'reu');
    }
    if (v == 'ㅡ') yield (back ? '아' : '어', _init(s) + _make(l, back ? 'ㅏ' : 'ㅓ'), 'eu_drop');
  }
  yield (a, s + a, why);
  if (t == _digeut) yield (a, _final(s, _rieul) + a, 'd');
  if (t == _bieup) {
    yield ('어', '${_final(s, _none)}워', 'b');
    yield ('아', '${_final(s, _none)}와', 'b');
  }
  if (t == _siot) yield (a, _final(s, _none) + a, 's');
  if (t == _hieut) {
    yield (a, _init(s) + _make(l, v == 'ㅑ' ? 'ㅒ' : 'ㅐ'), 'h');
    if (v == 'ㅗ') yield ('아', _init(s) + _make(l, 'ㅘ'), 'short');
  }
}
