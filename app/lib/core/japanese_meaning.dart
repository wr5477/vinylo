/// Finds a Japanese meaning (愛する, 会いたい, きれいだ) in a Japanese translation, whatever form it takes there:
/// 愛してる, 会いたくて, きれいな. For the cards of words whose meanings are Japanese (Korean -> Japanese, English ->
/// Japanese, QA #129); [koreanMeaningIn] and spanish_match.dart do the same for theirs.
///
/// Japanese is written without spaces, so both are split into words with [JaMorph] (assets/dict/ja_morph.json.gz) and
/// their dictionary forms compared. Give the splitter once, before the first look: `JapaneseMeaning.morph = …`
/// (Dictionaries.japaneseMeanings does). Without it only a meaning written the same is found.
library;

import 'japanese.dart';

/// Whether [meaning] shows up in [translation]; "、" parts near-synonyms, any of which will do.
bool japaneseMeaningIn(String meaning, String translation) => japaneseMeaningSpan(meaning, translation) != null;

/// Where [translation] says [meaning], with the endings of its last word (会いたくて), as (start, end).
(int, int)? japaneseMeaningSpan(String meaning, String translation) => JapaneseMeaning._find(meaning, translation);

/// Whether two meanings are too near to be choices of one question: 愛 and 愛する, 夢を見る and 見る.
bool japaneseMeaningsAlike(String a, String b) => JapaneseMeaning._alike(a, b);

abstract final class JapaneseMeaning {
  static JaMorph? _morph;
  static JaMorph? get morph => _morph;
  static set morph(JaMorph? m) {
    if (identical(m, _morph)) return;
    _morph = m;
    _wants.clear();
    _lines.clear();
  }

  static final _note = RegExp(r'[（(][^）)]*[）)]|[〜～~]');
  static final _comma = RegExp(r'[、，,;；/／・]|\.{3}|…');
  static final _edge = RegExp(r'^[^\p{L}\p{N}々ー]+|[^\p{L}\p{N}々ー]+$', unicode: true);
  static final _kanji = RegExp(r'[㐀-鿿豈-﫿々]');
  static final _kanaOnly = RegExp(r'^[ぁ-ゖァ-ヺー]+$');

  /// The near-synonyms of a meaning, without notes: "（雨が）降る、落ちる" -> 降る, 落ちる.
  static List<String> parts(String meaning) => [
        for (final p in meaning.replaceAll(_note, ' ').split(_comma))
          if (p.trim().replaceAll(_edge, '') case final s when s.isNotEmpty) s,
      ];

  // Tokens are asked for again and again, for each meaning of a word and each word of a line.
  static final _wants = <String, List<JaToken>>{};
  static final _lines = <String, List<JaToken>>{};
  static List<JaToken> _cut(Map<String, List<JaToken>> kept, String s, int most) {
    if (kept[s] case final t?) return t;
    if (kept.length >= most) kept.clear();
    return kept[s] = _morph!.tokens(s);
  }

  static (int, int)? _find(String meaning, String translation) {
    if (translation.isEmpty) return null;
    for (final part in parts(meaning)) {
      final span = _morph == null ? _plain(part, translation) : _findPart(part, translation);
      if (span != null) return span;
    }
    return null;
  }

  /// Written the same: for words long enough not to be a piece of another by chance.
  static (int, int)? _plain(String part, String translation) {
    if (part.length < 2 || !_kanji.hasMatch(part) && part.length < 3) return null;
    final at = translation.indexOf(part);
    return at < 0 ? null : (at, at + part.length);
  }

  /// Words that say little next to the rest of a meaning: 夢を見ること is 夢 and 見る.
  static const _light = {
    'する', 'いる', 'ある', 'なる', 'おる', 'くる', 'いく', 'しまう', 'くれる', 'もらう', 'あげる', 'られる', 'れる', 'せる', 'させる', //
    'こと', 'もの', 'の', 'ん', 'よう', 'そう', 'とき', 'ところ', 'ため', 'さ', 'お', 'ご', '人', 'さん', 'ちゃん',
  };

  /// Endings that change what is said: 会いたい is not 会う, いらない is not 要る.
  static String? _ending(JaToken t) => switch (t.base) {
        'たい' => 'たい',
        'ない' || 'ぬ' || 'ん' || 'ず' || '無い' when t.pos != '名詞' && t.pos != '助詞' => 'ない',
        _ => null,
      };

  static bool _function(JaToken t) => t.pos == '助詞' || t.pos == '助動詞' || t.pos == '記号';

  /// The words that tell a meaning.
  static List<JaToken> _content(List<JaToken> t) {
    final words = [for (final x in t) if (x.pos != '記号' && (_ending(x) != null || !_function(x))) x];
    final telling = [for (final x in words) if (!_light.contains(x.base) && x.detail != '非自立' && x.detail != '接尾' || _ending(x) != null) x];
    // ない or たい alone tells nothing, unless it is the whole meaning
    return telling.any((x) => _ending(x) == null) || words.length == telling.length ? telling : words;
  }

  static (int, int)? _findPart(String part, String translation) {
    final all = _cut(_wants, part, 4000), line = _cut(_lines, translation, 40);
    if (all.isEmpty || line.isEmpty) return null;
    final want = _content(all);
    if (want.isEmpty) return _asWritten(all, line); // まで, だけ
    for (var i = 0; i < line.length; i++) {
      if (!_same(want.first, line[i])) continue;
      var at = i, ok = true;
      for (final w in want.skip(1)) {
        var j = at + 1;
        while (j < line.length && j <= at + 1 + _gap && !_same(w, line[j])) {
          j++;
        }
        if (j >= line.length || j > at + 1 + _gap) {
          ok = false;
          break;
        }
        at = j;
      }
      if (ok) return (line[i].start, _end(line, at));
    }
    // A set piece the splitter cuts another way there: written the same, in whole words. 思い出 is not in 思い出した.
    if (part.length >= 3 && _kanji.hasMatch(part) || part.length >= 4) {
      final ends = {for (final t in line) t.end};
      for (final t in line) {
        if (translation.startsWith(part, t.start) && ends.contains(t.start + part.length)) return (t.start, t.start + part.length);
      }
    }
    return null;
  }

  /// Words that may stand between two of a meaning: 夢をもう一度見る.
  static const _gap = 4;

  /// Particles and endings: found as they are written, and only from two letters, as が and に are in every line.
  static (int, int)? _asWritten(List<JaToken> want, List<JaToken> line) {
    final text = [for (final t in want) t.surface].join();
    if (text.length < 2) return null;
    for (var i = 0; i < line.length; i++) {
      final s = StringBuffer();
      for (var j = i; j < line.length && s.length < text.length; j++) {
        if (j > i && line[j].start != line[j - 1].end) break;
        s.write(line[j].surface);
        if ('$s' == text) return (line[i].start, line[j].end);
      }
    }
    return null;
  }

  /// The end of the word at [i] with what bends it: 会い+たく+て, 愛し+てる, 綺麗+な.
  static int _end(List<JaToken> t, int i) {
    var last = i;
    if (t[i].detail == 'サ変接続' && i + 1 < t.length && t[i + 1].base == 'する' && t[i + 1].start == t[i].end) last++;
    while (last + 1 < t.length && (JaDict.attaches(t[last], t[last + 1]) || last == i && _na(t[i], t[last + 1]))) {
      last++;
    }
    return t[last].end;
  }

  static bool _na(JaToken a, JaToken b) => a.detail == '形容動詞語幹' && b.start == a.end && (b.surface == 'な' || b.surface == 'に') && b.pos != '名詞';

  // ── One word and another ──

  /// The splitter reads 愛して as 愛す.
  static const _su = {'愛す', '恋す', '託す', '訳す', '略す', '属す', '介す', '化す', '欲す'};

  /// 愛する -> 愛, 会える -> 会える and 会う.
  static Set<String> _keys(JaToken t) {
    final b = t.base;
    return {
      if (b.length > 2 && b.endsWith('する')) b.substring(0, b.length - 2) else if (_su.contains(b)) b[0] else b,
      if (t.pos == '動詞' && b.length > 2 && b.endsWith('る'))
        if (_potential[b[b.length - 2]] case final u?) '${b.substring(0, b.length - 2)}$u',
    };
  }

  static const _potential = {'え': 'う', 'け': 'く', 'げ': 'ぐ', 'せ': 'す', 'て': 'つ', 'ね': 'ぬ', 'べ': 'ぶ', 'め': 'む', 'れ': 'る'};
  static const _iRow = {'い': 'う', 'き': 'く', 'ぎ': 'ぐ', 'し': 'す', 'ち': 'つ', 'に': 'ぬ', 'び': 'ぶ', 'み': 'む', 'り': 'る'};

  /// 輝き the noun -> 輝く; 終わり -> 終わる.
  static String? _verbOf(JaToken t) {
    final b = t.base;
    if (t.pos != '名詞' || b.length < 2 || !_kanji.hasMatch(b)) return null;
    final u = _iRow[b[b.length - 1]];
    return u == null ? null : '${b.substring(0, b.length - 1)}$u';
  }

  /// Whether [said], a word of the translation, is [want], a word of a meaning, in any form or spelling.
  static bool _same(JaToken want, JaToken said) {
    if (_ending(want) case final e?) return _ending(said) == e;
    if (_function(said)) return false;
    final a = _keys(want), b = _keys(said);
    // 会える as a meaning is not any 会う: only the line's word may be the "can" of the other
    if (b.contains(a.first)) return true;
    if (_verbOf(want) == said.base || _verbOf(said) == want.base) return true;
    // きみ and 君, きれい and 綺麗: the same sound, one of them in kana. 橋 and 箸 are two words.
    final x = katakanaToHiragana(want.reading), y = katakanaToHiragana(said.reading);
    if (x.length < 2 || x != y || (want.pos == '動詞') != (said.pos == '動詞')) return false;
    return _kanaOnly.hasMatch(want.surface) || _kanaOnly.hasMatch(said.surface);
  }

  static bool _alike(String a, String b) {
    final x = parts(a), y = parts(b);
    if (x.any((p) => y.contains(p))) return true;
    if (_morph == null) return a.contains(b) || b.contains(a);
    List<JaToken> words(List<String> l) => [for (final p in l) ..._content(_cut(_wants, p, 4000)).where((t) => _ending(t) == null)];
    final u = words(x), v = words(y);
    return u.any((s) => v.any((t) => _same(s, t) || _same(t, s)));
  }
}
