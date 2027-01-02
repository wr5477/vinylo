/// The English cards in Spanish (QA #129, 5): the same words, forms and phrases as the Korean ones
/// (en_ko.json.gz) with the meanings of en_es.json.gz. What the Korean dictionary says in Korean about a
/// word, its part of speech and its form, is Spanish here.
library;

import 'dictionary.dart';
import 'spanish_match.dart';

/// [korean] is en_ko.json.gz, [spanish] en_es.json.gz ({m: {word: [meaning, …, who wrote them]}, f: {과거형:
/// pasado}}; see tools/dict/en_es/build_en_es_dict.py).
EnDict enDictInSpanish(Map<String, dynamic> korean, Map<String, dynamic> spanish) {
  final meanings = spanish['m'] as Map<String, dynamic>, forms = spanish['f'] as Map<String, dynamic>;
  return EnDict(
    {
      for (final MapEntry(key: w, value: e as Map<String, dynamic>) in korean.entries)
        w: <String, dynamic>{
          'b': ?e['b'],
          'h': ?e['h'],
          for (final f in const ['x', 'g', 'a', 'v', 'n', 'c'])
            if (e[f] != null) f: e[f],
          'f': ?forms[e['f']],
          'p': ?enPosInSpanish(e['p'] as String?),
          // a form without meanings of its own (held) shows its base's
          if (meanings[w] case final List m) 'm': [for (final x in m) if (x is String) x],
        },
    },
    phrase: 'expresión',
    meaningIn: spanishMeaningIn,
  );
}

const _pos = {
  '명사': 'sustantivo', '동사': 'verbo', '형용사': 'adjetivo', '부사': 'adverbio', '대명사': 'pronombre', '전치사': 'preposición', //
  '접속사': 'conjunción', '한정사': 'determinante', '수사': 'numeral', '감탄사': 'interjección', '조동사': 'verbo auxiliar',
  '고유명사': 'nombre propio', '약어': 'abreviatura', '접두사': 'prefijo', '접미사': 'sufijo', '구어': 'coloquial', '기호': 'símbolo',
  '숙어': 'expresión', '표현': 'expresión', '구': 'expresión', '관용구': 'expresión',
};

/// 명사/동사 -> sustantivo/verbo; null for what is only 'other' (기타).
String? enPosInSpanish(String? pos) {
  final out = [for (final p in (pos ?? '').split('/')) ?_pos[p]];
  return out.isEmpty ? null : out.join('/');
}
