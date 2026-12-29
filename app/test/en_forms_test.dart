import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/en_forms.dart';

void main() {
  late EnDict en;
  setUpAll(() => en = EnDict(decodeDictionary(File('assets/dict/en_ko.json.gz').readAsBytesSync())));
  String forms(String w) => en.card(w)!.forms.map((f) => '${f.$1} ${f.$2}').join(' · ');

  test('a verb has its past, past participle and future, from any of its forms', () {
    expect(forms('go'), '과거 went · 과거분사 gone · 미래 will go');
    expect(forms('gone'), '과거 went · 과거분사 gone · 미래 will go');
    expect(forms('hold'), '과거·과거분사 held · 미래 will hold');
    expect(forms('be'), '과거 was, were · 과거분사 been · 미래 will be');
    expect(forms('can'), '과거 could · 미래 will be able to');
    expect(forms('will'), isNot(contains('미래')));
    expect(forms('lie'), contains('lay (눕다)'));
    for (final (word, past) in [('cry', 'cried'), ('stop', 'stopped'), ('prefer', 'preferred'), ('open', 'opened'), ('travel', 'traveled, travelled'), //
        ('play', 'played'), ('mimic', 'mimicked'), ('embed', 'embedded'), ('withhold', 'withheld'), ('behave', 'behaved'), ('believe', 'believed'), ('babysit', 'babysat')]) {
      expect(forms(word), contains('과거·과거분사 $past · 미래 will $word'), reason: word);
    }
    expect(forms('overthrow'), contains('과거 overthrew · 과거분사 overthrown'));
  });

  test('a noun that is counted has its plural', () {
    for (final (word, plural) in [('child', 'children'), ('feet', 'feet'), ('knife', 'knives'), ('heart', 'hearts'), ('city', 'cities'), ('bus', 'buses'), //
        ('hero', 'heroes'), ('photo', 'photos'), ('boy', 'boys'), ('policewoman', 'policewomen'), ('stomach', 'stomachs'), ('quiz', 'quizzes'), ('human', 'humans'), ('organism', 'organisms')]) {
      expect(forms(word), startsWith('복수 $plural'), reason: word);
    }
    for (final w in ['music', 'information', 'water', 'homework', 'racism', 'go', 'beautiful', 'the', 'never']) {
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
