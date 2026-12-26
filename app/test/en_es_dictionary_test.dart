import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/en_spanish.dart';

/// English -> Spanish word cards (QA #129, 5). The sentences were written for the test.
void main() {
  Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
  late EnDict ko, es;
  late Map<String, dynamic> raw;
  setUpAll(() {
    ko = EnDict(read('en_ko'));
    raw = read('en_es');
    es = enDictInSpanish(read('en_ko'), raw);
  });
  final hangul = RegExp('[ㄱ-ㅎ가-힣]');

  test('a card for every word the Korean one has a card for, with nothing Korean on it', () {
    var n = 0;
    for (final w in ko.entries.keys) {
      final phrase = w.contains(' ');
      final k = phrase ? ko.entries[w] : ko.card(w);
      if (k == null) continue;
      if (phrase) {
        final e = es.entries[w] as Map;
        expect((e['m'] as List).isNotEmpty && !hangul.hasMatch('$e'), isTrue, reason: w);
      } else {
        final c = es.card(w);
        expect(c, isNotNull, reason: w);
        expect(c!.headword, (k as DictCard).headword, reason: w);
        expect(hangul.hasMatch([c.pos, c.form ?? '', ...c.meanings].join(' ')), isFalse, reason: '$w ${c.pos} ${c.form} ${c.meanings}');
        expect(c.meanings.length, lessThanOrEqualTo(3), reason: w);
      }
      n++;
    }
    expect(n, greaterThan(125000));
  });

  test('common words, forms, sung spellings and slang', () {
    const first = {
      'love': 'amor', 'heart': 'corazón', 'night': 'noche', 'dance': 'bailar', 'know': 'saber', 'time': 'tiempo', 'gonna': 'ir a (hacer algo)', //
      'girl': 'chica', 'home': 'casa', 'rain': 'lluvia', 'London': 'Londres', 'Monday': 'lunes',
    };
    first.forEach((w, m) => expect(es.card(w)!.meanings.first, contains(m.split(' ').first), reason: w));
    final held = es.card('held')!;
    expect((held.headword, held.form, held.pos), ('hold', 'pasado · participio', 'verbo'));
    expect(held.meanings, es.card('hold')!.meanings);
    expect(es.card("lovin'")!.headword, 'love');
    expect(es.card('hearts')!.form, 'plural');
    expect(es.card('rizz')!.meanings, isNotEmpty);
    expect(es.card('zzqqx'), isNull);
  });

  test('phrases, with the word itself under more', () {
    final c = es.card('give', before: 'I will never ', after: ' you up')!;
    expect((c.headword, c.pos), ('give up', 'expresión'));
    expect(c.span, [0, 2]);
    expect(c.meanings.first, 'rendirse');
    expect(c.own!.$1, 'give');
    expect(c.own!.$2, contains('dar'));
    expect(ko.card('give', before: 'I will never ', after: ' you up')!.pos, '숙어');
  });

  test("the meaning the line's Spanish translation uses is marked", () {
    String? marked(String w, String translation, {String? before, String? after}) {
      final c = es.card(w, translation: translation, before: before, after: after)!;
      return c.lineIndex == null ? null : c.meanings[c.lineIndex!];
    }

    expect(marked('miss', 'Te extraño cada noche'), contains('extrañar'));
    expect(marked('dance', 'Bailamos hasta el amanecer'), contains('bailar'));
    expect(marked('fall', 'Las hojas caen despacio'), contains('caer'));
    expect(marked('up', 'Nunca me rindo', before: 'I never give ', after: ''), 'rendirse');
    expect(marked('heart', 'No sé qué decir'), isNull);
  });

  test('the meanings written by AI are marked in the file', () {
    final m = raw['m'] as Map<String, dynamic>;
    expect((m['love'] as List).last, 2);
    expect(m.values.where((x) => (x as List).last == 2).length, greaterThan(40000));
    expect(m.values.where((x) => (x as List).last is String).length, greaterThan(40000));
  });
}
