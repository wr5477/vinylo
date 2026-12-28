/// The Korean cards in Japanese (QA #129): the words, endings and idioms of ko_en.json.gz with the meanings of
/// ko_ja.json.gz, which has a Japanese one for each English one, paired by place, and a Japanese note by each ending.
library;

import 'dictionary.dart';
import 'japanese_meaning.dart';
import 'ko_endings_ja.dart';
import 'ko_spanish.dart';

/// [english] is ko_en.json.gz, [japanese] ko_ja.json.gz; see tools/dict/ko_ja/build_ko_ja_dict.py. The meanings are
/// found in a translation once [JapaneseMeaning.morph] is there.
KoDict koDictInJapanese(Map<String, dynamic> english, Map<String, dynamic> japanese) =>
    koDictWithMeanings(english, japanese, phrase: '熟語', meaningIn: _meaningIn);

/// [japaneseMeaningIn], but not by a small word alone: 私 or こと in the line says nothing of which word was sung.
bool _meaningIn(String meaning, String translation) =>
    JapaneseMeaning.parts(meaning).any((p) => !_small.contains(p) && japaneseMeaningIn(p, translation));

const _small = {
  '私', '僕', '俺', '君', 'あなた', 'お前', '彼', '彼女', '自分', '私たち', '僕たち', 'この', 'その', 'あの', 'これ', 'それ', 'あれ', 'ここ', 'そこ', 'どこ', //
  'する', 'やる', 'ある', 'いる', 'なる', 'いない', 'ない', '言う', '思う', 'こと', 'もの', 'の', 'ところ', 'とき', '時', 'よう', '人', '方', '何', '一つ', '一', '一つの',
  'から', 'まで', 'だけ', 'ても', 'でも', 'ので', 'のに', 'という', 'として', 'ような', 'ように', 'みたいだ', 'そう', 'こう', 'また', 'もう', 'はい', 'いいえ',
};

/// The card with a Japanese note by each ending and particle: 사랑하다 + 었（過去） + 지만（〜けど）.
DictCard? koEndingsInJapanese(DictCard? c) {
  if (c == null || c.parts.length < 2) return c;
  var predicate = const {'v', 'adj', 'av', 'aa'}.contains(c.pos), first = true;
  // two nouns read as one word (입 + 꼬리): the second is no particle
  final compound = c.pos == 'n' && c.word.startsWith('${c.parts[0]}${c.parts[1]}');
  final parts = [c.parts.first];
  for (final (i, part) in c.parts.indexed.skip(1)) {
    if (compound && i == 1 && !koParticlesJa.containsKey(part)) {
      parts.add(part);
      continue;
    }
    for (final p in part.split(' + ')) {
      final note = predicate
          ? (first && p == '은' ? (c.pos == 'v' ? '過去連体形' : '現在連体形') : (i == 1 ? koHelpersJa[p] : null) ?? koEndingsJa[p] ?? koParticlesJa[p])
          : koParticlesJa[p] ?? koEndingsJa[p];
      parts.add(note == null ? p : '$p（$note）');
      if (p == '이다') predicate = true;
      if (predicate) first = false;
    }
  }
  return DictCard(
    word: c.word,
    headword: c.headword,
    parts: parts,
    form: c.form,
    pos: c.pos,
    meanings: c.meanings,
    lineIndex: c.lineIndex,
    own: c.own,
    idiom: c.idiom,
    others: c.others,
    span: c.span,
    reading: c.reading,
    article: c.article,
    language: c.language,
  );
}
