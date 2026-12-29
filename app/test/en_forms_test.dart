import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/en_forms.dart';

void main() {
  late EnDict en;
  setUpAll(() => en = EnDict(decodeDictionary(File('assets/dict/en_ko.json.gz').readAsBytesSync())));
  String forms(String w) => en.card(w)!.forms.map((f) => '${f.$1} ${f.$2}').join(' · ');

  test('a verb has its present, past and past participle, from any of its forms', () {
    expect(forms('go'), '현재 go · 과거 went · 과거분사 gone');
    expect(forms('gone'), '현재 go · 과거 went · 과거분사 gone');
    expect(forms('hold'), '현재 hold · 과거 held · 과거분사 held');
    expect(forms('be'), '현재 am, are, is · 과거 was, were · 과거분사 been');
    expect(forms('can'), '현재 can · 과거 could');
    expect(forms('lie'), contains('lay (눕다)'));
    expect(forms('overthrow'), contains('과거 overthrew · 과거분사 overthrown'));
    for (final (word, past) in [('cry', 'cried'), ('stop', 'stopped'), ('prefer', 'preferred'), ('open', 'opened'), ('travel', 'traveled, travelled'), //
        ('play', 'played'), ('mimic', 'mimicked'), ('embed', 'embedded'), ('withhold', 'withheld'), ('behave', 'behaved'), ('believe', 'believed'), ('babysit', 'babysat')]) {
      expect(forms(word), '현재 $word · 과거 $past · 과거분사 $past', reason: word);
    }
  });

  test('a noun has its plural only when it has to be learned by heart', () {
    for (final (word, plural) in [('child', 'children'), ('feet', 'feet'), ('knife', 'knives'), ('policewoman', 'policewomen'), ('sheep', 'sheep'), ('quiz', 'quizzes')]) {
      expect(forms(word), startsWith('복수 $plural'), reason: word);
    }
    for (final w in ['heart', 'city', 'bus', 'hero', 'music', 'human', 'go', 'beautiful', 'the', 'never']) {
      expect(forms(w), isNot(contains('복수')), reason: w);
    }
    expect(en.card('give', before: 'never gonna', after: 'you up')!.forms, isEmpty, reason: 'a phrase has none');
  });

  test('the tables agree with the dictionary: every form is there as a form of its word, or a word of its own', () {
    final wrong = <String>[];
    for (final table in [irregularVerbs, irregularPlurals]) {
      table.forEach((word, forms) {
        expect(forms.length, lessThan(3), reason: word);
        for (final f in forms.expand((f) => f.split('/'))) {
          final e = en.entries[f] as Map<String, dynamic>?;
          if (e != null && e['b'] != null && e['b'] != word && !const {'basis', 'axis', 'axe', 'christian', 'englishman', 'overlay'}.contains(word) /* bases is base too */) wrong.add('$word $f -> ${e['b']}');
        }
      });
    }
    expect(wrong, isEmpty);
  });
}
