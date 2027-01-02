/// The English cards in Japanese (QA #129): the same words, forms and phrases as the Korean ones
/// (en_ko.json.gz) with the meanings of en_ja.json.gz. What the Korean dictionary says in Korean about a
/// word, its part of speech and its form, is Japanese here. en_spanish.dart does the same for Spanish.
library;

import 'dictionary.dart';
import 'japanese_meaning.dart';

/// [korean] is en_ko.json.gz, [japanese] en_ja.json.gz ({m: {word: [meaning, …, who wrote them]}, f: {과거형:
/// 過去形}}; see tools/dict/en_ja/build_en_ja_dict.py).
EnDict enDictInJapanese(Map<String, dynamic> korean, Map<String, dynamic> japanese) {
  final meanings = japanese['m'] as Map<String, dynamic>, forms = japanese['f'] as Map<String, dynamic>;
  return EnDict(
    {
      for (final MapEntry(key: w, value: e as Map<String, dynamic>) in korean.entries)
        w: <String, dynamic>{
          'b': ?e['b'],
          'h': ?e['h'],
          for (final f in const ['x', 'g', 'a', 'v', 'n', 'c'])
            if (e[f] != null) f: e[f],
          'f': ?forms[e['f']],
          'p': ?enPosInJapanese(e['p'] as String?),
          // a form without meanings of its own (held) shows its base's
          if (meanings[w] case final List m) 'm': [for (final x in m) if (x is String) x],
        },
    },
    phrase: '熟語',
    meaningIn: japaneseMeaningIn,
  );
}

const _pos = {
  '명사': '名詞', '동사': '動詞', '형용사': '形容詞', '부사': '副詞', '대명사': '代名詞', '전치사': '前置詞', //
  '접속사': '接続詞', '한정사': '限定詞', '수사': '数詞', '감탄사': '間投詞', '조동사': '助動詞',
  '고유명사': '固有名詞', '약어': '略語', '접두사': '接頭辞', '접미사': '接尾辞', '구어': '口語', '기호': '記号',
  '숙어': '熟語', '표현': '表現', '구': '熟語', '관용구': '慣用句',
};

/// 명사/동사 -> 名詞/動詞; null for what is only 'other' (기타).
String? enPosInJapanese(String? pos) {
  final out = [for (final p in (pos ?? '').split('/')) ?_pos[p]];
  return out.isEmpty ? null : out.join('/');
}

final _japanese = RegExp(r'[ぁ-ゖァ-ヺ一-鿿々]+');
final _piece = RegExp(r'[ぁ-ゖァ-ヺー一-鿿々]+|[^\sぁ-ゖァ-ヺー一-鿿々]+');
final _spaced = RegExp(r'\S+');

/// The words of a line read in Japanese: split at spaces, and where English stands right next to
/// Japanese (Loveを) the two apart, so that only the English is tapped.
List<RegExpMatch> wordsBesideJapanese(String line) => (_japanese.hasMatch(line) ? _piece : _spaced).allMatches(line).toList();
