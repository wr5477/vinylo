import 'dart:convert';

import 'dictionary.dart';

/// Word cards for Japanese lyrics, Japanese -> Korean (QA #129).
///
/// Japanese is written without spaces, so a line is first split into words ([JaMorph], a small
/// MeCab with the costs of mecab-ipadic), then the pieces of one inflected word are put together
/// ([JaDict.words]: 食べ+て+い+た is 食べる). Both files are built offline by tools/dict/ja and
/// shipped in assets/dict; everything here runs on the phone.

final _kana = RegExp(r'[ぁ-ゖァ-ヺー]');
final _kanji = RegExp(r'[㐀-鿿豈-﫿々〇]');
final _hangul = RegExp(r'[가-힣]');

/// Whether [text] has a letter Japanese is written in: kana, or kanji (which Chinese has too).
bool hasJapaneseLetters(String text) => _kana.hasMatch(text) || _kanji.hasMatch(text);

/// Whether [line] of [song] is Japanese. Kana tells at once; a line of kanji only (永遠) is Japanese
/// when the song has kana elsewhere, else it may be Chinese. A stray の in a Chinese song is not enough.
bool isJapaneseLine(String line, Iterable<String> song) {
  if (!hasJapaneseLetters(line) || _hangul.hasMatch(line)) return false;
  var kana = 0, kanji = 0;
  for (final l in song.isEmpty ? [line] : song) {
    kana += _kana.allMatches(l).length;
    kanji += _kanji.allMatches(l).length;
  }
  return kana > 0 && kana >= 0.15 * (kana + kanji);
}

String katakanaToHiragana(String s) => String.fromCharCodes([for (final r in s.runes) r >= 0x30A1 && r <= 0x30F6 ? r - 0x60 : r]);

/// A piece of a line as mecab-ipadic cuts it.
class JaToken {
  /// As written, and where it starts in the line.
  final String surface;
  final int start;

  /// The dictionary form (会え -> 会える) and its reading; the reading is empty for an unknown word.
  final String base, reading;

  /// How it is said as it stands here (あえ for 会え); empty for an unknown word.
  final String sound;

  /// Part of speech, two more details of it, the kind of inflection, the form: 動詞, 自立, *, 一段, 連用形.
  final List<String> feature;
  const JaToken(this.surface, this.start, this.base, this.reading, this.sound, this.feature);

  int get end => start + surface.length;
  String get pos => feature[0];
  String get detail => feature[1];
  String get form => feature[4];
}

class _Node {
  final int cost, id;
  final _Node? before;
  final JaToken? token;
  const _Node(this.cost, this.id, this.before, this.token);
}

/// Splits Japanese text into words: the cheapest path through the lexicon. The same as
/// tools/dict/ja/ja_analyze.py; change the two together (test/fixtures_ja_tokens.json checks both).
class JaMorph {
  final List<List<String>> _ids;

  /// class -> endings: (as written, reading, id, cost added); the first is the dictionary form.
  final List<List<(String, String, int, int)>> _classes;
  final List<int> _steps;
  final List<int> _matrix;
  final Map<String, List<(int, int)>> _unknown;

  /// stem -> "reading TAB class cost class cost…", one per reading; read when looked up.
  final Map<String, List<String>> _words;
  final int _longest;

  JaMorph._(this._ids, this._classes, this._steps, this._matrix, this._unknown, this._words, this._longest);

  factory JaMorph.fromJson(Map<String, dynamic> d) {
    final words = <String, List<String>>{};
    var longest = 0;
    for (final line in (d['w'] as String).split('\n')) {
      final t = line.indexOf('\t');
      final stem = line.substring(0, t);
      (words[stem] ??= []).add(line.substring(t + 1));
      if (stem.length > longest) longest = stem.length;
    }
    return JaMorph._(
      [for (final f in d['ids'] as List) (f as String).split(',')],
      [
        for (final c in d['c'] as List) [for (final e in c as List) (e[0] as String, e[1] as String, e[2] as int, e[3] as int)]
      ],
      (d['t'] as List).cast<int>(),
      base64Decode(d['m'] as String),
      {
        for (final MapEntry(:key, :value) in (d['u'] as Map<String, dynamic>).entries) key: [for (final x in value as List) (x[0] as int, x[1] as int)]
      },
      words,
      longest,
    );
  }

  static final _letter = RegExp(r'\p{L}', unicode: true);

  static String _kind(int o) {
    if (o == 0x20 || o == 0x3000 || (o >= 9 && o <= 13) || o == 0xA0) return 'space';
    if (o >= 0x3041 && o <= 0x309F) return 'hira';
    if ((o >= 0x30A1 && o <= 0x30FA) || (o >= 0x30FC && o <= 0x30FF) || (o >= 0xFF66 && o <= 0xFF9F)) return 'kata';
    if ((o >= 0x3400 && o <= 0x9FFF) || (o >= 0xF900 && o <= 0xFAFF) || o == 0x3005 || o == 0x3007) return 'kanji';
    if ((o >= 0x30 && o <= 0x39) || (o >= 0xFF10 && o <= 0xFF19)) return 'num';
    return _letter.hasMatch(String.fromCharCode(o)) ? 'alpha' : 'sym';
  }

  List<JaToken> tokens(String text) {
    final n = text.length, width = _ids.length;
    final ends = List.generate(n + 1, (_) => <_Node>[]);
    ends[0].add(const _Node(0, 0, null, null));
    _Node best(List<_Node> from, int id) {
      _Node? b;
      var cost = 0;
      for (final p in from) {
        final c = p.cost + _steps[_matrix[p.id * width + id]];
        if (b == null || c < cost) {
          b = p;
          cost = c;
        }
      }
      return _Node(cost, id, b, null);
    }

    for (var i = 0; i < n; i++) {
      if (ends[i].isEmpty) continue;
      final kind = _kind(text.codeUnitAt(i));
      if (kind == 'space') {
        ends[i + 1].addAll(ends[i]);
        continue;
      }
      var found = false;
      void add(int end, int id, int cost, JaToken Function() token) {
        final b = best(ends[i], id);
        ends[end].add(_Node(b.cost + cost, id, b.before, token()));
      }

      for (var k = 0; k <= _longest && i + k <= n; k++) {
        final stem = text.substring(i, i + k);
        for (final line in _words[stem] ?? const <String>[]) {
          final t = line.indexOf('\t');
          final reading = t == 0 ? stem : (t == 1 && line[0] == '-' ? '' : line.substring(0, t));
          final nums = line.substring(t + 1).split(' ');
          for (var x = 0; x < nums.length; x += 2) {
            final forms = _classes[int.parse(nums[x])];
            final cost = int.parse(nums[x + 1]);
            for (final (end, sound, id, more) in forms) {
              if (k + end.length == 0 || !text.startsWith(end, i + k)) continue;
              found = true;
              add(i + k + end.length, id, cost + more, () => JaToken(stem + end, i, stem + forms[0].$1, reading + forms[0].$2, reading + sound, _ids[id]));
            }
          }
        }
      }
      if (!found || (kind != 'kanji' && kind != 'hira')) {
        var j = i + 1;
        while (j < n && _kind(text.codeUnitAt(j)) == kind) {
          j++;
        }
        final lengths = {if (kind != 'kanji') j, if (kind == 'kanji' || kind == 'hira' || kind == 'kata') ...[i + 1, if (i + 2 <= j) i + 2]};
        for (final e in lengths) {
          final s = text.substring(i, e);
          for (final (id, cost) in _unknown[kind]!) {
            add(e, id, cost, () => JaToken(s, i, s, '', '', _ids[id]));
          }
        }
      }
    }
    if (ends[n].isEmpty) return const [];
    final out = <JaToken>[];
    for (var p = best(ends[n], 0).before; p != null && p.token != null; p = p.before) {
      out.add(p.token!);
    }
    return out.reversed.toList();
  }
}

/// A word of a line to tap: 会えなかった in one piece, with what it is made of.
class JaWord {
  final String surface;
  final int start;

  /// What to look up: 会える, or two pieces the dictionary has as one (二人).
  final String base, reading;

  /// n noun, v verb, a adjective, d adverb and the like, p particle or auxiliary: as in the dictionary's kinds.
  final String kind;

  /// How it is inflected, in Korean: 부정, 과거.
  final List<String> forms;

  /// The first and last of the line's tokens it is made of.
  final int first, last;
  const JaWord(this.surface, this.start, this.base, this.reading, this.kind, this.forms, this.first, this.last);

  int get end => start + surface.length;
}

/// A line split once: its tokens, the words to tap and the phrases in it.
class JaLine {
  final List<JaToken> tokens;
  final List<JaWord> words;

  /// (phrase, first token, last token).
  final List<(JaPhrase, int, int)> phrases;
  const JaLine(this.tokens, this.words, this.phrases);

  /// The word that starts at [offset] of the line's text.
  JaWord? wordAt(int offset) {
    for (final w in words) {
      if (offset >= w.start && offset < w.end) return w;
    }
    return null;
  }
}

/// A set phrase: 気になる, かもしれない.
typedef JaPhrase = ({String text, String reading, String kind, List<String> meanings});

/// word -> (reading, part of speech, meanings, kinds, whether AI wrote the meanings).
typedef JaEntry = ({String reading, String pos, List<String> meanings, String kinds, bool ai});

class JaDict {
  final JaMorph morph;
  final Map<String, JaEntry> entries;
  final Map<String, String> _spellings;
  final Map<String, JaPhrase> phrases;

  /// first token -> the tokens after it, the last one in its base form (=as written), and the phrase.
  final Map<String, List<(List<String>, JaPhrase)>> _byFirst;

  JaDict._(this.morph, this.entries, this._spellings, this.phrases, this._byFirst);

  factory JaDict.fromJson(Map<String, dynamic> d, JaMorph morph) {
    final phrases = <String, JaPhrase>{};
    final byFirst = <String, List<(List<String>, JaPhrase)>>{};
    for (final x in d['i'] as List) {
      final JaPhrase p = (
        text: x[0] as String,
        reading: (x[1] as String).isEmpty ? x[0] as String : x[1] as String,
        kind: x[2] as String,
        meanings: (x[3] as String).split('/'),
      );
      phrases[p.text] = p;
      final t = (x[4] as String).split(' ');
      (byFirst[t.first] ??= []).add((t.sublist(1), p));
    }
    for (final l in byFirst.values) {
      l.sort((a, b) => b.$1.length.compareTo(a.$1.length));
    }
    return JaDict._(
      morph,
      {
        for (final MapEntry(:key, :value) in (d['e'] as Map<String, dynamic>).entries)
          key: (
            reading: (value[0] as String).isEmpty ? key : value[0] as String,
            pos: value[1] as String,
            meanings: (value[2] as String).split('/'),
            kinds: value[3] as String,
            ai: value[4] == 1,
          )
      },
      (d['s'] as Map<String, dynamic>).cast<String, String>(),
      phrases,
      byFirst,
    );
  }

  /// A word as shown: 君（くん） is told from 君 only in the file.
  static String shown(String key) {
    final i = key.indexOf('（');
    return i < 0 ? key : key.substring(0, i);
  }

  // ── Splitting a line ──

  final _lines = <String, JaLine>{};

  /// The words of [text]. The last few lines are kept, as a line is drawn again and again.
  JaLine line(String text) {
    final kept = _lines.remove(text);
    if (kept != null) return _lines[text] = kept;
    if (_lines.length > 60) _lines.remove(_lines.keys.first);
    final t = morph.tokens(text);
    final words = _join(t);
    return _lines[text] = JaLine(t, words, _phrasesOf(t, {for (final w in words) w.first}));
  }

  bool _has(String s) => entries.containsKey(s) || _spellings.containsKey(s);

  static bool _function(JaToken t) => t.pos == '助詞' || t.pos == '助動詞' || t.pos == '記号';
  static bool _inflects(JaToken t) => t.pos == '動詞' || t.pos == '形容詞' || t.pos == '助動詞';
  static final _katakana = RegExp(r'^[ァ-ヺー]+$');
  static final _anyLetter = RegExp(r'[\p{L}\p{N}]', unicode: true);

  /// Two or more pieces the dictionary has as one word (二 + 人, 立ち + 尽くす): how many, and the word.
  (int, String)? _compound(List<JaToken> t, int i) {
    if (t[i].pos == '助詞' && i + 1 < t.length && t[i + 1].pos == '助詞' && t[i].surface + t[i + 1].surface == 'かな') return (2, 'かな');
    if (_function(t[i])) return null;
    (int, String)? best;
    var written = '';
    for (var j = i; j < t.length && j < i + 5; j++) {
      if (t[j].pos == '記号' || (j > i && t[j].start != t[j - 1].end)) break;
      final base = written + t[j].base;
      written += t[j].surface;
      if (j == i) continue;
      // An ending is no part of a word unless the dictionary has it as written (本当に).
      final word = _function(t[j]) ? written : base;
      final direct = entries.containsKey(word);
      if (_kanji.hasMatch(word) || _katakana.hasMatch(word) ? _has(word) : direct && word.length >= 4) best = (j - i + 1, word);
    }
    return best;
  }

  /// What to look a single piece up as, where that is not its dictionary form.
  (String, String) _baseOf(List<JaToken> t, int i) {
    final x = t[i], next = i + 1 < t.length && t[i + 1].start == x.end ? t[i + 1] : null;
    switch (x.pos) {
      case '助動詞':
        if (x.base == 'だ' && x.form == '体言接続') return ('な（だ）', '');
        if (x.surface == 'なら') return ('なら', '');
      case '動詞':
        if (x.surface == 'っ') return ('って', ''); // 行かないでって
        if (x.base == 'す' && x.surface != 'す') return ('する', '');
        // 涙した: a verb made of a noun
        if (x.base.length > 1 && x.base.endsWith('す') && !_has(x.base) && _has(x.base.substring(0, x.base.length - 1))) return (x.base.substring(0, x.base.length - 1), '');
        // いらない is 要る; the splitter writes both いる, and いる itself is nearly always 있다
        if (x.base == 'いる' && x.surface != 'いる' && x.feature[3].startsWith('五段') && next?.base != 'れる') return ('要る', 'いる');
        // 雪が降り始めた: 降り is 降る or 降りる
        if (x.surface == '降り' && t.take(i).any((o) => o.surface == '雪' || o.surface == '雨')) return ('降る', 'ふる');
        // 夏の終わりの: the noun
        if (x.form == '連用形' && next != null && next.pos == '助詞' && const {'の', 'が', 'を', 'は', 'も'}.contains(next.surface) && _has(x.surface)) {
          return (x.surface, '');
        }
      case '形容詞':
        if (!_has(x.base) && _has('${x.surface}い')) return ('${x.surface}い', '');
        // 丸暗記: 丸, not 丸い; 遠すぎる, 怖さ, 儚げ are of the adjective
        if (x.form == 'ガル接続' && _has(x.surface) && !(next != null && RegExp('^(さ|げ|すぎ|過ぎ|がり|がる|がら|そう|み|め|っ|ぇ|え)').hasMatch(next.surface))) return (x.surface, '');
      case '名詞' when x.surface == 'した' && i > 0 && t[i - 1].end == x.start && t[i - 1].pos != '助詞':
        return ('する', ''); // 溢した, not under
      default:
        // 本当は, one adverb for the splitter
        final n = x.surface.length - 1;
        if (n > 1 && !_has(x.base) && const {'は', 'に', 'と', 'も', 'の', 'で'}.contains(x.surface[n]) && _has(x.surface.substring(0, n))) {
          return (x.surface.substring(0, n), '');
        }
    }
    return (x.base, x.reading);
  }

  /// Whether [t] continues the inflected word that [prev] is of; also for japanese_meaning.dart.
  static bool attaches(JaToken prev, JaToken t) => _attaches(prev, t);

  /// Whether [t] continues the inflected word before it, [head]… [prev].
  static bool _attaches(JaToken prev, JaToken t) {
    if (t.start != prev.end || !_inflects(prev) && !(prev.pos == '助詞' && prev.detail == '接続助詞')) return false;
    final te = prev.pos == '助詞';
    if (te && !const {'て', 'で', 'ちゃ', 'じゃ'}.contains(prev.surface)) return false;
    if (prev.surface == 'で' && t.surface == 'っ') return false; // 行かないで + って, not 行く
    switch (t.pos) {
      case '助動詞':
        if (te) return false;
        final kind = t.feature[3];
        // だ after ん is the past (飛んだ); after a noun it is a word of its own, as です and らしい are.
        return !(kind == '特殊・ダ' || kind == '特殊・デス' || kind == '特殊・ジャ' || t.base == 'らしい' || t.base == 'じゃん');
      case '動詞':
        return t.detail == '接尾' || t.detail == '非自立';
      case '形容詞':
        return t.detail == '非自立';
      case '名詞':
        return !te && t.detail == '接尾' && (t.feature[2] == '助動詞語幹' || t.surface == 'さ' || t.surface == 'げ' && prev.pos == '形容詞');
      case '助詞':
        return !te && const {'て', 'で', 'ちゃ', 'じゃ', 'ば', 'ながら', 'つつ', 'たり', 'だり'}.contains(t.surface) && t.detail != '格助詞' ||
            // 悲しさ: read as 悲し + さ
            prev.pos == '形容詞' && prev.form == '文語基本形' && t.surface == 'さ' ||
            // 泣かずに
            prev.surface == 'ず' && t.surface == 'に';
    }
    return false;
  }

  static String _kindOf(JaToken t) => switch (t.pos) {
        '動詞' => 'v',
        '形容詞' => 'a',
        '名詞' when t.surface == 'の' || t.surface == 'ん' => 'p',
        '名詞' => t.detail == '形容動詞語幹' ? 'a' : 'n',
        '接頭詞' => 'n',
        '助詞' || '助動詞' => 'p',
        _ => 'd',
      };

  List<JaWord> _join(List<JaToken> t) {
    final out = <JaWord>[];
    var i = 0;
    while (i < t.length) {
      final head = t[i];
      if (!_anyLetter.hasMatch(head.surface)) {
        i++;
        continue;
      }
      final whole = _compound(t, i);
      var last = i + (whole?.$1 ?? 1) - 1;
      final tail = t[last];
      final (base, reading) = whole == null ? _baseOf(t, i) : (whole.$2, '');
      final kind = whole == null
          ? (head.pos == '動詞' && base == head.surface && base != head.base ? 'n' : _kindOf(head)) // 終わり, a noun here
          : (t[i].pos == '助詞' ? 'p' : (_function(tail) ? 'd' : _kindOf(tail)));
      final from = last;
      if (!(whole != null && _function(tail)) && head.pos != '助詞') {
        while (last + 1 < t.length && _attaches(t[last], t[last + 1])) {
          last++;
        }
      }
      out.add(JaWord(
        [for (var k = i; k <= last; k++) t[k].surface].join(),
        head.start,
        base,
        reading,
        kind,
        base == 'って' ? const [] : _forms(t.sublist(from, last + 1)),
        i,
        last,
      ));
      i = last + 1;
    }
    return out;
  }

  static const _aux = {
    'たい': '~하고 싶다', 'ます': '정중', 'れる': '수동·가능', 'られる': '수동·가능', 'せる': '사역', 'させる': '사역',
    'てる': '~하고 있다', 'いる': '~하고 있다', 'おる': '~하고 있다', 'とる': '~하고 있다', 'ちゃう': '~해 버리다', 'じゃう': '~해 버리다',
    'しまう': '~해 버리다', 'くれる': '~해 주다', 'あげる': '~해 주다', 'もらう': '~해 받다', 'みる': '~해 보다', 'いく': '~해 가다',
    'く': '~해 가다', 'くる': '~해 오다', 'おく': '~해 두다', 'とく': '~해 두다', 'ほしい': '~해 주면 좋겠다', 'そう': '~할 것 같다',
    'すぎる': '너무 ~하다', '過ぎる': '너무 ~하다', '始める': '~하기 시작하다', 'はじめる': '~하기 시작하다', '出す': '~하기 시작하다',
    'だす': '~하기 시작하다', '続ける': '계속 ~하다', 'つづける': '계속 ~하다', '終わる': '다 ~하다', '合う': '서로 ~하다', 'やすい': '~하기 쉽다',
    'にくい': '~하기 어렵다', 'づらい': '~하기 힘들다', 'まい': '~하지 않겠다', 'さ': '~함', 'げ': '~한 듯', 'ある': '~되어 있다', 'なさる': '~하세요',
    'くださる': '~해 주세요', 'がる': '~해하다', 'きる': '끝까지 ~하다', '切る': '끝까지 ~하다', 'べし': '~해야 하다',
  };
  static const _endings = {'ば': '~하면', 'ながら': '~하면서', 'つつ': '~하면서', 'たり': '~하거나', 'だり': '~하거나', 'ちゃ': '~하면'};

  /// The inflection of a word, from its own piece ([t] first) on: 会え+なかっ+た -> 부정, 과거.
  static List<String> _forms(List<JaToken> t) {
    final out = <String>[];
    for (final (i, x) in t.indexed) {
      final last = i == t.length - 1;
      final form = x.form;
      if (i > 0) {
        if (x.pos == '助詞') {
          if (_endings[x.surface] case final e?) {
            out.add(e);
          } else if ((x.surface == 'て' || x.surface == 'で') && last) {
            out.add('~하고, ~해서');
          } else if (x.surface == 'に') {
            // ず + に; a に after anything else is no form
            if (out.isNotEmpty && out.last == '부정') out.last = '~하지 않고';
          } else if (x.surface == 'さ') {
            out.add('~함');
          }
        } else if (x.base == 'た' || x.base == 'だ') {
          out.add(form == '仮定形' ? '~하면' : '과거');
        } else if (const {'ない', 'ぬ', 'ん', 'へん'}.contains(x.base)) {
          out.add(form.startsWith('仮定縮約') && last ? '~하지 않으면' : '부정');
        } else if (x.base == 'う' || x.base == 'よう') {
          out.add('~하자, ~하겠지');
        } else if (_aux[x.base] case final a?) {
          out.add(a);
        }
      }
      if (last && _inflects(x)) {
        if (form.startsWith('命令') && x.base != 'なさる' && x.base != 'くださる') out.add('명령');
        if (form.startsWith('仮定縮約') && !const {'ない', 'ぬ'}.contains(x.base)) out.add('~하면');
        if (form == '連用テ接続' && x.pos == '形容詞') out.add('~하게');
      }
    }
    return out;
  }

  // ── Phrases ──

  /// The phrases of a line, the longer first. One starts where a word does ([starts]): the そう of
  /// 壊れそうな is an ending, not そうだ.
  List<(JaPhrase, int, int)> _phrasesOf(List<JaToken> t, Set<int> starts) {
    final found = <(JaPhrase, int, int)>[];
    for (var i = 0; i < t.length; i++) {
      // (諦め)なければならない may start inside one
      if (!starts.contains(i) && t[i].base != 'ない') continue;
      for (final (rest, p) in _byFirst[t[i].surface] ?? const <(List<String>, JaPhrase)>[]) {
        if (_ends(t, i, rest) case final end?) {
          found.add((p, i, end));
          break; // the longest from here
        }
      }
      // 背中押して, 声も聞こえない, 夢が今叶う: a phrase of a noun and a verb, sung a little otherwise
      if (found.isEmpty || found.last.$2 != i) {
        for (final (rest, p) in _byFirst[t[i].surface] ?? const <(List<String>, JaPhrase)>[]) {
          if (_loosely(t, i, rest) case final end?) {
            found.add((p, i, end));
            break;
          }
        }
      }
    }
    found.sort((a, b) => a.$3 - a.$2 != b.$3 - b.$2 ? (b.$3 - b.$2).compareTo(a.$3 - a.$2) : a.$2.compareTo(b.$2));
    final used = <int>{};
    return [
      for (final f in found)
        if (![for (var k = f.$2; k <= f.$3; k++) k].any(used.contains))
          () {
            used.addAll([for (var k = f.$2; k <= f.$3; k++) k]);
            return f;
          }()
    ];
  }

  /// Where the phrase of [rest] that begins at [i] ends, when it is written just as the dictionary has it.
  static int? _ends(List<JaToken> t, int i, List<String> rest) {
    final end = i + rest.length;
    if (end >= t.length) return null;
    for (var k = 0; k < rest.length; k++) {
      final x = t[i + 1 + k];
      final want = rest[k];
      if (k == rest.length - 1 && !want.startsWith('=') ? x.base != want || x.form.startsWith('仮定縮約') : x.surface != (want.startsWith('=') ? want.substring(1) : want)) return null;
    }
    // なの, 그래? ends what is said: not 小さいなのに, なのは
    if (t[i].surface == 'な' && rest.length == 1 && rest[0] == 'の' && end + 1 < t.length && t[end + 1].start == t[end].end && t[end + 1].pos != '記号' && !const {'ね', 'よ', 'さ'}.contains(t[end + 1].surface)) return null;
    // そうさ is no そうする
    if (t[end].base == 'する' && t[end].surface == 'さ' && (end + 1 >= t.length || !const {'せ', 'れ', 'せる', 'れる'}.contains(t[end + 1].surface))) return null;
    return end;
  }

  static const _insteadOf = {'が': {'は', 'も', 'の', 'を'}, 'を': {'は', 'も', 'が'}, 'に': <String>{}, 'と': <String>{}};

  /// The same for a noun, a particle and a verb or adjective (嘘 を つく) that the song has with another particle
  /// (嘘はつかない) or none (嘘ついて), with も after it (気にもしない), an adverb between, or the verb spelled otherwise.
  int? _loosely(List<JaToken> t, int i, List<String> rest) {
    if (rest.length != 2 || t[i].pos != '名詞' || t[i].detail == '非自立') return null;
    final others = _insteadOf[rest[0]];
    if (others == null) return null;
    bool next(int j) => j < t.length && t[j].start == t[j - 1].end;
    var j = i + 1;
    if (!next(j)) return null;
    final particle = t[j].surface;
    final same = particle == rest[0];
    if (same || others.contains(particle) && t[j].pos == '助詞') {
      j++;
      if (others.isEmpty && next(j) && const {'は', 'も'}.contains(t[j].surface)) j++;
    } else if (others.isEmpty || t[j].pos != '動詞' && t[j].pos != '形容詞') {
      return null;
    }
    if (j < t.length && t[j].pos == '副詞') j++;
    if (j >= t.length) return null;
    final x = t[j], want = rest[1];
    if (x.pos != '動詞' && x.pos != '形容詞' || x.form.startsWith('仮定縮約') || x.form == '文語基本形' || x.surface.startsWith('づ')) return null;
    final can = _has(x.base) ? null : _can(x.base); // 息が切れる is not 息を切る
    // 嘘がつけない is 嘘をつく; else が and を are two phrases (火がつく, 火をつける)
    if (!same && (particle == 'が' || rest[0] == 'が' && particle == 'を')) return rest[0] == 'を' && can == want ? j : null;
    return x.base == want || can == want || _sameWord(x.base, want) ? j : null;
  }

  /// 会える -> 会う.
  static String? _can(String base) {
    if (base.length < 2 || !base.endsWith('る')) return null;
    final u = _toGodan[base[base.length - 2]];
    return u == null ? null : base.substring(0, base.length - 2) + u;
  }

  /// Whether two spellings are of one word: つなぐ and 繋ぐ.
  bool _sameWord(String a, String b) {
    if (a.length < 2 || b.length < 2 || _kanji.hasMatch(a) && _kanji.hasMatch(b) && a[0] != b[0] && a.length != b.length) return false;
    Set<String> of(String s) => {if (entries.containsKey(s)) s, ...?_spellings[s]?.split(' ')};
    return of(a).intersection(of(b)).isNotEmpty;
  }

  // ── Looking up ──

  /// Entries for a word, best first: written the same, read the same and of the same kind win.
  List<String> find(String base, {String reading = '', String kind = ''}) {
    final keys = {if (entries.containsKey(base)) base, ...?_spellings[base]?.split(' ')};
    if (keys.isEmpty) return const [];
    final scored = [
      for (final (i, k) in keys.indexed)
        () {
          final e = entries[k]!;
          var s = -i;
          if (k == base) s += 10;
          if (shown(k) == base) s += 6;
          if (reading.isNotEmpty && katakanaToHiragana(e.reading) == reading) s += 4;
          if (kind.isNotEmpty && e.kinds.contains(kind)) s += 14;
          return (k, s, i);
        }()
    ]..sort((a, b) => a.$2 != b.$2 ? b.$2.compareTo(a.$2) : a.$3.compareTo(b.$3));
    return [for (final x in scored) x.$1];
  }

  static const _toGodan = {
    'え': 'う', 'け': 'く', 'げ': 'ぐ', 'せ': 'す', 'て': 'つ', 'ね': 'ぬ', 'べ': 'ぶ', 'め': 'む', 'れ': 'る',
  };

  static const _toU = {'い': 'う', 'き': 'く', 'ぎ': 'ぐ', 'し': 'す', 'ち': 'つ', 'に': 'ぬ', 'び': 'ぶ', 'み': 'む', 'り': 'る'};

  (List<String>, List<String>) _lookup(JaWord w) {
    var keys = find(w.base, reading: w.reading, kind: w.kind);
    // a lone か or い is a piece of a sound or a word cut short, not a mosquito or a rank
    if (w.surface.length == 1 && w.kind == 'n' && !_kanji.hasMatch(w.surface) && keys.isNotEmpty && shown(keys.first) != w.surface) keys = const [];
    // 会える is no entry of its own in most dictionaries: 会う, can.
    if (keys.isEmpty && w.kind == 'v' && w.base.length >= 3 && w.base.endsWith('る')) {
      final u = _toGodan[w.base[w.base.length - 2]];
      if (u != null) {
        final godan = find(w.base.substring(0, w.base.length - 2) + u, kind: 'v');
        if (godan.isNotEmpty) {
          // 走れ on its own is an order: run
          return (godan, w.forms.isEmpty && '${w.surface}る' == w.base ? const ['명령'] : ['~할 수 있다', ...w.forms]);
        }
      }
    }
    // 夢を抱え, 花が咲き: the splitter takes the verb for a noun; ヤメ, キレ
    if (keys.isEmpty && w.kind == 'n' && w.surface == w.base && w.surface.length > 1 && _kanji.hasMatch(w.surface)) {
      final end = w.surface[w.surface.length - 1], stem = w.surface.substring(0, w.surface.length - 1);
      for (final v in ['${w.surface}る', if (_toU[end] case final u?) '$stem$u']) {
        final verb = find(v, kind: 'v');
        if (verb.isNotEmpty && entries[verb.first]!.kinds.contains('v')) return (verb, const []);
      }
    }
    // アナタ, ココロ, セカイ: a word of our own written like a foreign one
    if (keys.isEmpty && w.surface.length >= (_plainKata.contains(w.surface) ? 2 : 3) && RegExp(r'^[ァ-ヺー]+$').hasMatch(w.surface)) {
      final own = find(_toHira(w.surface));
      if (own.isNotEmpty) return (own, const []);
    }
    return (keys, w.forms);
  }

  /// Two letters are mostly a sound or a piece of a word (ラク, スネ); these are words.
  static const _plainKata = {'コト', 'カゲ', 'ウソ', 'ヒト', 'モノ', 'トキ', 'キミ', 'ボク', 'オレ', 'ココ', 'ソレ', 'コレ', 'アレ', 'ドコ', 'ユメ', 'ソラ', 'ヤミ', 'ナゾ', 'ハデ', 'ナゼ', 'ムネ', 'カベ', //
    'イマ', 'クツ', 'オト', 'ウチ', 'ソコ', 'コノ', 'ソノ', 'アノ', 'ハナ', 'ツメ', 'ウタ', 'ヨル', 'アサ', 'コエ', 'カゼ', 'フリ', 'ダメ', 'ワケ', 'モウ', 'マダ', 'ホラ', 'コイ', 'アイ', 'スキ'};
  static String _toHira(String s) => String.fromCharCodes([for (final c in s.runes) c >= 0x30A1 && c <= 0x30F6 ? c - 0x60 : c]);

  /// Whether a tap on [w] finds something.
  bool knows(JaWord w, JaLine line) => _lookup(w).$1.isNotEmpty || _phraseAt(w, line) != null;

  static (JaPhrase, int, int)? _phraseAt(JaWord w, JaLine line) {
    for (final p in line.phrases) {
      if (p.$2 <= w.last && p.$3 >= w.first) return p;
    }
    return null;
  }

  static int? _lineIndex(List<String> meanings, String? translation) {
    if (translation == null || translation.isEmpty) return null;
    // "(비·눈이) 내리다", "그립다, 정겹다": what is in brackets isn't the meaning, and each part of it counts
    final i = meanings.indexWhere((m) => koreanMeaningIn(m.replaceAll(RegExp(r'\([^)]*\)|,'), ' '), translation));
    return i < 0 ? null : i;
  }

  DictCard _phraseCard(JaPhrase p, String word, {String? translation, (String, String)? own, List<int> span = const []}) => DictCard(
        word: word,
        headword: p.text,
        parts: const [],
        pos: p.kind,
        meanings: p.meanings,
        lineIndex: _lineIndex(p.meanings, translation),
        own: own,
        span: span,
        reading: p.reading,
        language: 'ja',
      );

  /// The card for the word at [offset] of [text]. A phrase it is part of (気になる) has its own card:
  /// first when the line's [translation] shows its meaning or the word is only a particle there, else
  /// under "more". The span of a phrase's card counts [JaLine.words] from the tapped one.
  DictCard? cardAt(String text, int offset, {String? translation}) {
    final l = line(text);
    final w = l.wordAt(offset);
    if (w == null) return null;
    final (keys, forms) = _lookup(w);
    final phrase = _phraseAt(w, l);
    final card = keys.isEmpty ? null : _entryCard(keys, w.surface, forms, translation);
    if (phrase == null || phrase.$1.text == card?.headword) return card;
    final (p, first, last) = phrase;
    final shows = _lineIndex(p.meanings, translation) != null;
    if (card != null && !shows && w.kind != 'p') {
      return DictCard(
        word: card.word,
        headword: card.headword,
        parts: const [],
        form: card.form,
        pos: card.pos,
        meanings: card.meanings,
        lineIndex: card.lineIndex,
        idiom: (p.text, p.meanings.first),
        others: card.others,
        reading: card.reading,
        language: 'ja',
      );
    }
    final at = l.words.indexOf(w);
    return _phraseCard(p, w.surface,
        translation: translation,
        own: card == null ? null : (card.headword, card.meanings.first),
        span: [
          for (final (i, x) in l.words.indexed)
            if (x.first <= last && x.last >= first) i - at
        ]);
  }

  // ── For the quiz ──

  /// The word a piece of [text] (from [start] to [end]: 君に) is about: the first that isn't a particle.
  JaWord? headIn(String text, int start, int end) {
    final here = line(text).words.where((w) => w.start < end && w.end > start);
    return here.where((w) => w.kind != 'p').firstOrNull ?? here.firstOrNull;
  }

  /// The card of the word at [offset] itself, whatever phrase it is in.
  DictCard? wordCard(String text, int offset, {String? translation}) {
    final w = line(text).wordAt(offset);
    if (w == null) return null;
    final (keys, forms) = _lookup(w);
    return keys.isEmpty ? null : _entryCard(keys, w.surface, forms, translation);
  }

  /// The phrase the word at [offset] is in, and where it is in [text].
  (JaPhrase, int, int)? phraseAt(String text, int offset) {
    final l = line(text), w = l.wordAt(offset);
    if (w == null) return null;
    final found = _phraseAt(w, l);
    return found == null ? null : (found.$1, l.tokens[found.$2].start, l.tokens[found.$3].end);
  }

  DictCard _entryCard(List<String> keys, String word, List<String> forms, String? translation) {
    final key = keys.first, e = entries[key]!;
    return DictCard(
      word: word,
      headword: shown(key),
      parts: const [],
      form: forms.isEmpty ? null : forms.join(' · '),
      pos: e.pos,
      meanings: e.meanings,
      lineIndex: _lineIndex(e.meanings, translation),
      others: [
        for (final k in keys.skip(1).take(2))
          if (shown(k) != shown(key)) (shown(k), entries[k]!.meanings.first)
      ],
      reading: e.reading,
      language: 'ja',
    );
  }

  /// The card for a word or phrase on its own: as opened from another card, or an expression of the
  /// line's explanation.
  DictCard? card(String word, {String? translation}) {
    final w = word.trim();
    if (phrases[w] case final p?) return _phraseCard(p, w, translation: translation);
    if (_has(w)) return _entryCard(find(w), w, const [], translation);
    final l = line(w);
    if (l.phrases.length == 1 && l.phrases.single.$2 == 0 && l.phrases.single.$3 >= l.words.last.first) {
      return _phraseCard(l.phrases.single.$1, w, translation: translation);
    }
    return l.words.length == 1 ? cardAt(w, l.words.single.start, translation: translation) : null;
  }

  /// How to say a card's headword: its reading where it has kanji, as 君 is きみ here and くん there.
  /// The three particles that are not said as written, too.
  static String spoken(DictCard card) => switch ((card.headword, card.pos)) {
        ('は', 'pt') => 'わ',
        ('へ', 'pt') => 'え',
        ('を', 'pt') => 'お',
        _ => _kanji.hasMatch(card.headword) && !_hangul.hasMatch(card.headword) ? card.reading ?? card.headword : card.headword,
      };
}
