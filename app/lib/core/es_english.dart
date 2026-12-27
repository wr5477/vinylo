/// The Spanish cards in English (QA #129, 6): the same words, forms and phrases as the Korean ones
/// (es_ko.json.gz) with the meanings of es_en.json.gz. What the Korean dictionary says in Korean about
/// a word, its part of speech and its form, is put into English here.
library;

/// es_ko's entries with the meanings of es_en ({m: {word: "0to want|to love"}}, the first letter being who
/// wrote them; see tools/dict/es/build_es_en_dict.py).
Map<String, dynamic> esEntriesInEnglish(Map<String, dynamic> korean, Map<String, dynamic> english) {
  final meanings = english['m'] as Map<String, dynamic>;
  return {
    for (final MapEntry(key: w, value: e) in korean.entries)
      if (meanings[w] case final String m) w: {...e as Map<String, dynamic>, 'm': m.substring(1).split('|'), 's': int.parse(m[0])},
  };
}

const _pos = {
  '명사': 'noun', '동사': 'verb', '형용사': 'adjective', '부사': 'adverb', '대명사': 'pronoun', '전치사': 'preposition', '접속사': 'conjunction', //
  '한정사': 'determiner', '수사': 'number', '감탄사': 'interjection', '고유명사': 'name', '숙어': 'phrase',
};

/// 명사/형용사 -> noun/adjective.
String esPosInEnglish(String pos) => pos.split('/').map((p) => _pos[p] ?? p).join('/');

/// el (여성) -> el (feminine).
String esArticleInEnglish(String article) => article.replaceAll('여성', 'feminine');

const _forms = {
  '현재': 'present', '과거': 'past', '과거(~하곤 했다)': 'past (used to)', '미래': 'future', '~할 텐데': 'would', '접속법': 'subjunctive', //
  '접속법 과거': 'past subjunctive', '명령': 'command', '과거분사': 'past participle', '~하면서, ~하는 중': '-ing form', '복수': 'plural', '여성': 'feminine',
  '여성 복수': 'feminine plural', '작고 귀여운 말': 'little, cute form', '아주 ~한': 'very ~', '있다 (현재)': 'there is, there are',
  '나': 'I', '너': 'you', '그·당신': 'he/she/usted', '나·그·당신': 'I/he/she/usted', '우리': 'we', '너희': 'you all', '그들·여러분': 'they/ustedes',
};

/// 현재 · 나 -> present · I; para의 줄임 -> short for para.
String esFormInEnglish(String form) => form
    .split(' / ')
    .map((f) => f.split(' · ').map((x) => _forms[x] ?? (x.endsWith('의 줄임') ? 'short for ${x.substring(0, x.length - 4)}' : x)).join(' · '))
    .join(' / ');

const _pronoun = {
  'me': 'me', 'te': 'you', 'se': 'oneself, him, her', 'nos': 'us', 'os': 'you all', 'lo': 'it, him', 'la': 'it, her', 'los': 'them', 'las': 'them', 'le': 'him, her', 'les': 'them', //
};

/// me(나를·나에게) -> me(me); the verb itself stays.
String esPartInEnglish(String part) {
  final p = part.split('(').first;
  return part.contains('(') && _pronoun[p] != null ? '$p(${_pronoun[p]})' : part;
}
