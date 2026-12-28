import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/japanese.dart';
import 'package:lyrics_translator/core/japanese_meaning.dart';

/// Japanese meanings found in Japanese translations (QA #129). The sentences were written for the test.
void main() {
  setUpAll(() => JapaneseMeaning.morph = JaMorph.fromJson(decodeDictionary(File('assets/dict/ja_morph.json.gz').readAsBytesSync())));

  String? found(String meaning, String line) {
    final s = japaneseMeaningSpan(meaning, line);
    return s == null ? null : line.substring(s.$1, s.$2);
  }

  test('a word in any form', () {
    const cases = [
      ('愛する', '君だけを愛してる', '愛してる'),
      ('愛する', 'ずっと愛していた人', '愛していた'),
      ('愛', '君を愛した日々', '愛した'),
      ('会いたい', '今すぐ君に会いたくて', '会いたくて'),
      ('会う', 'もう会えない', '会えない'),
      ('美しい', '美しかった季節', '美しかった'),
      ('優しい', '優しく抱きしめて', '優しく'),
      ('抱きしめる', '優しく抱きしめて', '抱きしめて'),
      ('きれいだ', '君は綺麗だ', '綺麗'),
      ('きれいだ', 'きれいな夜空', 'きれいな'),
      ('好きだ', '君が好きだよ', '好き'),
      ('流れる', '涙が流れて止まらない', '流れて'),
      ('星', '夜空の星が降り注ぐ', '星'),
      ('輝く', '君の輝きを忘れない', '輝き'),
      ('勉強する', '夜遅くまで勉強した', '勉強した'),
      ('行く', '一緒に行こう', '行こう'),
      ('食べる', '何も食べられない', '食べられない'),
    ];
    for (final (m, line, want) in cases) {
      expect(found(m, line), want, reason: '$m in $line');
    }
  });

  test('kana or kanji', () {
    expect(found('君', 'きみの声が聞きたい'), 'きみ');
    expect(found('私', 'わたしを見て'), 'わたし');
    expect(found('一緒に', 'いっしょに歩こう'), startsWith('いっしょ'));
  });

  test('meanings of more than a word, notes and near-synonyms', () {
    expect(found('恋に落ちる', 'また恋に落ちてしまった'), startsWith('恋に落ちて'));
    expect(found('夢を見る', '同じ夢をもう一度見たい'), startsWith('夢をもう一度見'));
    expect(found('（電話を）かける', '君に電話をかけたよ'), 'かけた');
    expect(found('〜に期待する', '君に期待している'), startsWith('期待し'));
    expect(found('懐かしい、恋しい', '君が恋しくて'), '恋しくて');
    expect(found('仕方ない', '仕方ないよね'), startsWith('仕方'));
    expect(found('〜まで', '朝まで踊ろう'), 'まで');
  });

  test('what is not there', () {
    const cases = [
      ('会いたい', '昨日君に会った'), // no たい
      ('手', '手紙を書いた'),
      ('橋', '箸を持つ'),
      ('思い出', '君を思い出した'),
      ('が', '君が好き'), // in every line
      ('する', '君を待つ'),
      ('月', '月曜日の朝'),
      ('歩く', '電話をかける'),
      ('夢を見る', '夢の中で'),
    ];
    for (final (m, line) in cases) {
      expect(found(m, line), isNull, reason: '$m in $line');
    }
  });

  test('meanings too near to be choices together', () {
    expect(japaneseMeaningsAlike('愛', '愛する'), isTrue);
    expect(japaneseMeaningsAlike('夢を見る', '見る'), isTrue);
    expect(japaneseMeaningsAlike('手', '手紙'), isFalse);
    expect(japaneseMeaningsAlike('夜', '夜空'), isFalse);
  });

  test('without the splitter: only what is written the same', () {
    final m = JapaneseMeaning.morph;
    JapaneseMeaning.morph = null;
    expect(found('夜空', '夜空の星'), '夜空');
    expect(found('愛する', '愛してる'), isNull);
    JapaneseMeaning.morph = m;
  });
}
