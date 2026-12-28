import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/speech.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/japanese.dart';
import 'package:lyrics_translator/core/models.dart';

/// Japanese word cards (QA #129). The lines are made up for the tests, none is a lyric.
void main() {
  late JaDict ja;
  late Map<String, dynamic> levels;

  setUpAll(() {
    Map<String, dynamic> read(String name) => decodeDictionary(File('assets/dict/$name.json.gz').readAsBytesSync());
    ja = JaDict.fromJson(read('ja_ko'), JaMorph.fromJson(read('ja_morph')));
    levels = read('ja_levels');
  });

  /// The card of [word] in [line].
  DictCard? card(String line, String word, {String? translation}) => ja.cardAt(line, line.indexOf(word), translation: translation);

  List<String> words(String line) => [for (final w in ja.line(line).words) w.surface];

  test('the splitter gives what tools/dict/ja/ja_analyze.py gives', () {
    final expected = jsonDecode(File('test/fixtures_ja_tokens.json').readAsStringSync()) as Map<String, dynamic>;
    for (final MapEntry(key: line, :value) in expected.entries) {
      expect([
        for (final t in ja.morph.tokens(line)) [t.surface, t.base]
      ], value, reason: line);
    }
  });

  test('an inflected word is one word to tap', () {
    expect(words('窓の外を見ていた'), ['窓', 'の', '外', 'を', '見ていた']);
    expect(words('食べさせられた'), ['食べさせられた']);
    expect(words('二人で笑わないで'), ['二人', 'で', '笑わないで']);
    expect(words('「ねえ、聞こえる？」'), ['ねえ', '聞こえる']);
    expect(words(''), isEmpty);
    expect(words('  ♪ '), isEmpty);
  });

  test('inflected words show their dictionary form and how they are inflected', () {
    for (final (line, word, head, form) in [
      ('昨日りんごを食べた', '食べた', '食べる', '과거'),
      ('遠くへ行きたい', '行きたい', '行く', '~하고 싶다'),
      ('まだ帰らない', '帰らない', '帰る', '부정'),
      ('ドアを開ければ', '開ければ', '開ける', '~하면'),
      ('泣かずに歩いた', '泣かずに', '泣く', '~하지 않고'),
      ('寒かった朝', '寒かった', '寒い', '과거'),
      ('立ち上がれ', '立ち上がれ', '立ち上がる', '명령'),
      ('全部忘れちゃった', '忘れちゃった', '忘れる', '~해 버리다 · 과거'),
      ('何もいらない', 'いらない', 'いる', '부정'),
    ]) {
      final c = card(line, word);
      expect(c?.headword, head, reason: line);
      expect(c?.form, form, reason: line);
    }
    expect(card('何もいらない', 'いらない')!.meanings.first, contains('필요'));
  });

  test('readings and meanings', () {
    for (final (line, word, head, reading, meaning) in [
      ('君が好き', '君', '君', 'きみ', '너'),
      ('きみが好き', 'きみ', '君', 'きみ', '너'),
      ('強い風が吹く', '風', '風', 'かぜ', '바람'),
      ('静かな海', '静か', '静か', 'しずか', '조용하다'),
      ('夢の中', '夢', '夢', 'ゆめ', '꿈'),
      ('雪が降り始めた', '降り', '降る', 'ふる', '내리다'),
    ]) {
      final c = card(line, word)!;
      expect((c.headword, c.reading), (head, reading), reason: line);
      expect(c.meanings.join(), contains(meaning), reason: line);
      expect(c.language, 'ja');
    }
  });

  test('a phrase: first when the translation shows it, else under more', () {
    const line = '答えが気になっている';
    final shown = card(line, '気', translation: '답이 신경 쓰이고 있어')!;
    expect(shown.headword, '気になる');
    expect(shown.own?.$1, '気');
    expect(shown.span, [0, 1, 2]);
    final word = card(line, '気')!;
    expect(word.headword, '気');
    expect(word.idiom?.$1, '気になる');
    // a particle has nothing of its own to say there
    expect(card(line, 'に')!.headword, '気になる');
    // そう of 壊れそうな is an ending, not the phrase そうだ
    expect(card('壊れそうな橋', '壊れ')!.idiom, isNull);
    expect(ja.card('気になる')!.meanings, isNotEmpty);
  });

  test('a phrase as songs have it: no particle, another one, an adverb inside, another spelling', () {
    for (final (line, word, phrase) in [
      ('そっと背中押してくれた', '背中', '背中を押す'),
      ('嘘ついて笑った', '嘘', '嘘をつく'),
      ('声も出ない夜', '声', null),
      ('もう一度手を繋ごう', '手', '手をつなぐ'),
      ('涙こらえて歩いた', '涙', '涙をこらえる'),
      ('私の目を見て話して', '目', '目を見る'),
      ('ずっと知りたいという気持ち', 'という', null), // not といい
      ('小さいなのに強い', 'な', null),
      ('そうさ、帰ろう', 'そう', null),
      ('わけもなく寂しい', 'わけ', 'わけもなく'),
    ]) {
      final l = ja.line(line), at = line.indexOf(word);
      final w = l.wordAt(at)!;
      final here = [for (final p in l.phrases) if (p.$2 <= w.last && p.$3 >= w.first) p.$1.text];
      if (phrase == null) {
        expect(here, isNot(anyOf(contains('といい'), contains('なの'), contains('そうする'), contains('声が出る'))), reason: line);
      } else {
        expect(here.map((p) => ja.phrases[p]!.meanings.first), contains(ja.phrases[phrase]!.meanings.first), reason: line);
      }
    }
  });

  test('adjectives in every form, words the splitter lacked, readings of songs', () {
    for (final (line, word, head) in [
      ('駅が遠すぎる', '遠', '遠い'),
      ('優しければいいのに', '優し', '優しい'),
      ('美しき朝', '美し', '美しい'),
      ('別れの怖さを知った', '怖', '怖い'),
      ('遅すぎたメール', '遅', '遅い'),
      ('丸暗記した歌', '丸', '丸'),
      ('デカい夢だね', 'デカ', 'デカい'),
      ('一人でニヤけている', 'ニヤ', 'ニヤける'),
      ('傘を抱え走った', '抱え', '抱える'),
      ('彼女が涙した日', '涙', '涙'),
      ('ドキッとした', 'した', 'する'),
      ('眩い朝日', '眩', '眩い'),
      ('推しに会える', '推し', '推し'),
      ('ひみつの箱', 'ひみつ', null),
    ]) {
      final c = card(line, word);
      expect(c, isNotNull, reason: line);
      if (head != null) expect(c!.headword, head, reason: line);
    }
    for (final (line, word, reading) in [('この街の夜', '街', 'まち'), ('あの頃の歌', '頃', 'ころ'), ('隣で笑う', '笑う', 'わらう'), ('君を抱くよ', '抱く', 'だく')]) {
      expect(card(line, word)!.reading, reading, reason: line);
    }
  });

  test('every entry, spelling and phrase can be opened', () {
    for (final MapEntry(:key, :value) in ja.entries.entries) {
      expect(value.meanings, isNot(contains('')), reason: key);
      expect(value.meanings.length, lessThanOrEqualTo(3), reason: key);
      expect(RegExp(r'[ぁ-んァ-ヶ]').hasMatch(value.meanings.join()), isFalse, reason: key);
    }
    for (final p in ja.phrases.values) {
      expect(ja.card(p.text)?.meanings, isNotEmpty, reason: p.text);
    }
  });

  test('words of songs', () {
    for (final w in ['木漏れ日', '今宵', '星屑', '未練', '終焉', '残響', '咲き誇る', 'ときめく', 'ひらひら', '切なさ', '儚い', 'エグい', 'バズる', '路地裏', '歩幅']) {
      expect(ja.card(w)?.headword, w, reason: w);
    }
    expect(card('儚く散った花びら', '儚')!.headword, '儚い');
    expect(card('あの動画がバズった', 'バズ')!.headword, 'バズる');
    // our own words in katakana; a sound stays a sound
    expect(card('アナタの声', 'アナタ')!.headword, 'あなた');
    expect(card('ココロが痛い', 'ココロ')!.headword, '心');
    expect(card('そんなもんじゃない', 'もん')?.headword, isNot('もんじゃ'));
    // に after anything but ず once threw
    expect(() => ja.line('そんなさに 食べさに 高いに'), returnsNormally);
  });

  test('levels 1 to 30, common words low', () {
    expect(levels.values.every((l) => l is int && l >= 1 && l <= 30), isTrue);
    expect(levels['行く'] as int, lessThan(levels['切ない'] as int));
    expect(levels['気になる'], isNotNull);
    expect(levels['手をつなぐ'], levels['手を繋ぐ']); // one phrase, two spellings
    // phrases are spread over all the levels, about as many on each
    final n = List.filled(31, 0);
    for (final p in ja.phrases.keys) {
      n[levels[p] as int]++;
    }
    expect(n.skip(1).every((x) => x > 80 && x < 200), isTrue, reason: '$n');
  });

  test('kanji only is Japanese in a song with kana, not in a Chinese one', () {
    expect(isJapaneseLine('永遠', ['永遠', 'ずっと歩いていく']), isTrue);
    expect(isJapaneseLine('永遠', ['永遠', '我們一直走在路上']), isFalse);
    expect(isJapaneseLine('永遠', ['永遠']), isFalse);
    expect(isJapaneseLine('さくら', const []), isTrue);
    expect(isJapaneseLine('我的の家在很遠的地方', ['我的の家在很遠的地方']), isFalse);
    expect(isJapaneseLine('Hello', ['Hello', 'さくら']), isFalse);
    expect(isJapaneseLine('사랑해', ['사랑해', 'さくら']), isFalse);
  });

  test('said in Japanese, by the reading', () {
    expect(Speech.languageOf('さくら'), 'ja-JP');
    expect(Speech.languageOf('永遠', 'ja'), 'ja-JP');
    expect(Speech.languageOf('永遠'), 'en-US');
    expect(Speech.languageOf('사랑'), 'ko-KR');
    expect(Speech.languageOf('love'), 'en-US');
    expect(JaDict.spoken(card('君が好き', '君')!), 'きみ');
    expect(JaDict.spoken(card('空は青い', 'は')!), 'わ');
  });

  test('a Japanese word has a key of its own in the word book', () {
    expect(SavedWord.keyOf('気になる'), '気になる');
    expect(SavedWord.keyOf('コーヒー'), isNot(SavedWord.keyOf('コヒ')));
  });
}
