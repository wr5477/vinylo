import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/japanese.dart';
import 'package:lyrics_translator/core/japanese_meaning.dart';
import 'package:lyrics_translator/core/ko_endings_ja.dart';
import 'package:lyrics_translator/core/ko_japanese.dart';

/// Korean -> Japanese word cards (QA #129). The sentences were written for the test.
void main() {
  Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
  late KoDict en, ja;
  setUpAll(() {
    JapaneseMeaning.morph = JaMorph.fromJson(read('ja_morph'));
    en = KoDict.fromJson(read('ko_en'));
    ja = koDictInJapanese(read('ko_en'), read('ko_ja'));
  });

  test('every word and idiom of the English cards, with the same groups', () {
    expect(en.entries.keys.where((w) => !ja.entries.containsKey(w)), isEmpty);
    expect(ja.idioms.keys.toSet(), en.idioms.keys.toSet());
    en.entries.forEach((w, hs) {
      final s = ja.entries[w]!;
      expect([for (final h in s) h.pos], [for (final h in hs) h.pos], reason: w);
      for (final (i, h) in s.indexed) {
        expect(h.meanings, isNotEmpty, reason: w);
        expect(h.meanings.length, lessThanOrEqualTo(hs[i].meanings.length), reason: w);
        expect(h.meanings.any((m) => m.isEmpty || m == '=' || RegExp('[가-힣]').hasMatch(m)), isFalse, reason: '$w ${h.meanings}');
      }
    });
  });

  test('common words and their forms, in the Japanese that is said', () {
    const first = {
      '사랑해': '愛する', '밤': '夜', '너를': '君', '눈물이': '涙', '그리워': '恋しい', '예뻐': 'かわいい', '함께': '一緒に', '오빠': 'お兄さん', //
      '공부': '勉強', '편지를': '手紙', '친구': '友', '약속해': '約束する', '남편': '夫', '선물': 'プレゼント',
    };
    first.forEach((w, m) {
      final c = ja.card(w);
      expect(c, isNotNull, reason: w);
      expect(c!.meanings.join(' '), contains(m), reason: w);
      expect(c.headword, en.card(w)!.headword, reason: w);
      expect(c.parts, en.card(w)!.parts, reason: w);
    });
  });

  test('the line decides between verbs of one form: its Japanese, then the noun before', () {
    expect(ja.card('걸어', before: '이 길을 ', translation: 'この道を歩いている')!.headword, '걷다');
    expect(ja.card('들어', translation: '君の声を聞いて')!.headword, '듣다');
    expect(ja.card('들어', translation: '両手を高く持ち上げて')!.headword, '들다');
    final call = ja.card('걸어', before: '전화를 ', after: '')!;
    expect(call.headword, '걸다');
    expect(call.meanings[call.lineIndex!], contains('電話'));
    expect(ja.card('눈이', translation: '白い雪が降る')!.meanings[ja.card('눈이', translation: '白い雪が降る')!.lineIndex!], '雪');
    expect(ja.card('밤', translation: '長い夜が明ける')!.lineIndex, 0);
    // small words of the line decide nothing
    expect(ja.card('사랑', translation: 'それは私のもの')!.lineIndex, isNull);
  });

  test('a meaning in another form than its own', () {
    for (final (w, line, m) in [('사랑해', '君を愛してる', '愛する'), ('사랑했던', '愛した人よ', '愛する'), ('흘러', '涙が流れて', '流れる'), ('보고파', '会いたくて', '会'), ('아름다운', '美しかった日々', '美しい')]) {
      final c = ja.card(w, translation: line)!;
      expect(c.lineIndex, isNotNull, reason: '$w ${c.meanings}');
      expect(c.meanings[c.lineIndex!], contains(m), reason: w);
    }
  });

  test('idioms: first when the line says their meaning, else under more', () {
    final shown = ja.card('걸어', before: '너에게 기대를 ', after: '', translation: '君に期待をかけている');
    expect((shown!.headword, shown.pos), ('기대를 걸다', '熟語'));
    expect(shown.own!.$1, '걸다');
    final hidden = ja.card('걸어', before: '너에게 기대를 ', after: '', translation: '君を見つめる');
    expect(hidden!.headword, '걸다');
    expect(hidden.idiom!.$1, '기대를 걸다');
    expect(ja.card('보고', after: ' 싶어', translation: '君に会いたい')!.headword, '보고 싶다');
  });

  test('endings and particles say in Japanese what they do', () {
    List<String> parts(String w) => koEndingsInJapanese(ja.card(w))!.parts;
    expect(parts('사랑했지만'), ['사랑하다', '었（過去）', '지만（〜けど）']);
    expect(parts('밤에는'), ['밤', '에（〜に）', '는（〜は）']);
    expect(parts('기다리는'), ['기다리다', '는（現在連体形）']);
    expect(parts('예쁜').last, '은（現在連体形）');
    expect(parts('떠난').last, '은（過去連体形）');
    expect(parts('사랑이야').last, contains('〜だ'));
    expect(koEndingsInJapanese(ja.card('사랑'))!.parts, ja.card('사랑')!.parts);
    // every one the dictionary names has its note
    final left = <String>{};
    for (final MapEntry(key: cls, value: m) in ja.rests.entries) {
      for (final label in m.values) {
        var predicate = !{'n', 'k', 'kv', 'o'}.contains(cls);
        for (final p in label.split(' + ').where((p) => p.isNotEmpty)) {
          if ((predicate ? koEndingsJa[p] ?? koParticlesJa[p] : koParticlesJa[p] ?? koEndingsJa[p]) == null) left.add(p);
          if (p == '이다') predicate = true;
        }
      }
    }
    expect(left, isEmpty);
  });
}
