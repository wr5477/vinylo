import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/dictionary.dart';

/// Word card dictionaries (QA #124). The Korean analyzer must give the same answers as
/// tools/dict/ko/ko_analyze.py: fixtures_ko_dict_expected.json is that script's output for
/// tools/dict/ko/test_lines.txt (regenerate it with export_expected.py after changing either).
void main() {
  late KoDict ko;
  late EnDict en;

  setUpAll(() {
    ko = KoDict.fromJson(decodeDictionary(File('assets/dict/ko_en.json.gz').readAsBytesSync()));
    en = EnDict(decodeDictionary(File('assets/dict/en_ko.json.gz').readAsBytesSync()));
  });

  test('jamo round trip and mid-syllable splits', () {
    for (final w in ['들어', '갔어요', '써봤지만', '꿈이었으면', 'abc 가']) {
      expect(Jamo.compose(Jamo.decompose(w)), w);
    }
    expect(Jamo.decompose('간'), Jamo.decompose('가') + Jamo.decompose('ㄴ'));
  });

  test('Korean analyzer matches the Python build tools', () {
    final rows = jsonDecode(File('test/fixtures_ko_dict_expected.json').readAsStringSync()) as List;
    for (final r in rows) {
      final got = ko.read(r['word'] as String, translation: r['translation'] as String, before: r['before'] as String).take(3).toList();
      final want = r['readings'] as List;
      expect(got.length, want.length, reason: r['word'] as String);
      for (final (i, w) in want.indexed) {
        expect(got[i].lemma, w['lemma'], reason: '${r['word']} #$i');
        expect(got[i].parts, w['parts'], reason: '${r['word']} #$i');
        expect(got[i].senses.first.meanings.first, w['meaning'], reason: '${r['word']} #$i');
        expect(got[i].matched, w['matched'], reason: '${r['word']} #$i');
      }
      final ki = ko.idiom(r['word'] as String, before: r['before'] as String, after: r['after'] as String);
      expect(ki == null ? null : [ki.$1, ki.$2], r['idiom'], reason: '${r['word']} idiom');
    }
  });

  test('Korean cards: base forms, endings and the translation decide', () {
    final listen = ko.card('들어', translation: 'Listen to my song')!;
    expect(listen.headword, '듣다');
    expect(listen.parts, ['듣다', '어']);
    expect(listen.matchedTranslation, isTrue);
    expect(ko.card('가지고')!.headword, '가지다'); // not the eggplant
    expect(ko.card('주기도')!.headword, '주다'); // not "week"
    expect(ko.card('써봤지만')!.parts, ['쓰다', '보다', '었 + 지만']);
    expect(ko.card('내가')!.headword, '나');
    expect(ko.card('꿈이었어')!.headword, '꿈');
    expect(ko.card('hello'), isNull);
  });

  test('Korean cards: the word before tells verbs that share a form apart', () {
    String head(String word, String before, {String? translation}) => ko.card(word, before: before, translation: translation)!.headword;
    // 기대를 걸다 is an idiom: its own card from either word, the verb's own meaning under more
    final hope = ko.card('걸어봐도', before: '기대 ')!;
    expect(hope.headword, '기대를 걸다');
    expect(hope.meanings.first, 'put hope in');
    expect(hope.span, [-1, 0]);
    expect(hope.own?.$1, '걸다');
    expect(hope.others.map((o) => o.$1), contains('걷다'));
    final noun = ko.card('기대', after: '걸어봐도')!;
    expect(noun.headword, '기대를 걸다');
    expect(noun.span, [0, 1]);
    final call = ko.card('걸어', before: '전화를 ')!;
    expect(call.headword, '걸다');
    expect(call.meanings[call.lineIndex!], 'call');
    expect(call.meanings, isNot(contains('rich')));
    expect(ko.card('불러', before: '노래를 ')!.lineIndex, lessThan(4));
    expect(head('걸어봐도', '길을 '), '걷다');
    expect(head('걸어봐도', ''), '걷다');
    expect(head('걸어', '전화를 다시 '), '걸다'); // an adverb between
    expect(head('걸어', '내 모든 걸 '), '걸다');
    expect(head('걸어', '전화를 끊고 '), '걷다'); // another verb between
    expect(head('걸', '하지 말 '), '것');
    expect(head('들어', '고개를 '), '들다');
    expect(head('들어', '노래를 '), '듣다');
    expect(head('사는', '네가 '), '살다');
    expect(head('사는', '꽃을 '), '사다');
    expect(head('품에', '내 '), '품');
    expect(head('맘', '내 '), '맘');
    // "hopes up" is not "roll up"
    final up = ko.card('걸어봐도', translation: 'get my hopes up')!;
    expect(up.lineIndex == null ? null : up.meanings[up.lineIndex!], isNot('roll up'));
  });

  test('text before a word, only when it is there once', () {
    expect(textBefore('기대 걸어봐도', '걸어봐도'), '기대 ');
    expect(textBefore('걸어 또 걸어', '걸어'), isNull);
    expect(textBefore(null, '걸어'), isNull);
  });

  test('English cards: base form, contractions, sung -in\'', () {
    final held = en.card('held,')!;
    expect(held.headword, 'hold');
    expect(held.form, isNotNull);
    expect(en.card("fussin'")!.headword, 'fuss');
    expect(en.card("Don't")?.meanings, isNotEmpty);
    expect(en.card("girl's")!.headword, 'girl');
    final key = en.card('key', translation: '너는 내 삶의 열쇠야')!;
    expect(key.meanings.first, '열쇠');
    expect(key.matchedTranslation, isTrue);
  });

  test('Korean meanings found in a translation', () {
    expect(koreanMeaningIn('잡다', '손을 잡고 걸었어'), isTrue);
    expect(koreanMeaningIn('호들갑 떨다', '왜 그렇게 호들갑이야'), isTrue);
    expect(koreanMeaningIn('관', '공원에 갔어'), isFalse);
  });

  test('English stems meet', () {
    expect(stemEnglish('lifted'), stemEnglish('lift'));
    expect(stemEnglish('coming'), stemEnglish('come'));
    expect(stemEnglish('running'), stemEnglish('run'));
    expect(stemEnglish('cries'), stemEnglish('cry'));
  });
}
