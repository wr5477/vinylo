import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/es_dictionary.dart';
import 'package:lyrics_translator/core/es_english.dart';

/// Spanish -> English word cards (QA #129, 6). The sentences were written for the test.
void main() {
  late EsDict ko, en;
  late Map<String, dynamic> raw;
  setUpAll(() {
    Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
    raw = read('es_ko');
    ko = EsDict.fromJson(raw);
    en = EsDict.fromJson(read('es_ko'), english: read('es_en'));
  });
  final hangul = RegExp('[가-힣]');
  DictCard card(String w, {String? before, String? after, String? tr}) => en.card(w, before: before, after: after, translation: tr)!;

  test('every Spanish entry has one to three English meanings, verbs with "to"', () {
    expect(en.entries.keys.toSet(), ko.entries.keys.toSet());
    var verbs = 0, to = 0;
    en.entries.forEach((w, e) {
      final m = ((e as Map)['m'] as List).cast<String>();
      expect(m.length, inInclusiveRange(1, 3), reason: w);
      expect(m.every((x) => x.trim() == x && x.isNotEmpty && !hangul.hasMatch(x) && !x.contains('|')), isTrue, reason: '$w $m');
      if (en.kind(w) == '동사') {
        verbs++;
        if (m.first.startsWith('to ')) to++;
      }
    });
    expect(verbs - to, lessThan(3));
    expect((ko.entries['querer'] as Map)['m'], contains(matches(hangul))); // the Korean one untouched
  });

  test('nothing in Korean on a card: part of speech, form, article, pronouns', () {
    for (final l in raw['l'] as List) {
      expect(esFormInEnglish(l as String), isNot(matches(hangul)), reason: l);
    }
    for (final e in en.entries.values) {
      expect(esPosInEnglish((e as Map)['p'] as String), isNot(matches(hangul)));
      if (e['g'] case final String g) expect(esArticleInEnglish(g), isNot(matches(hangul)));
    }
    for (final w in ['quiero', 'dámelo', 'quererte', 'vámonos', 'dile', "pa'", "to'a", "'toy", 'besitos', 'buenísimo', 'agua', 'noches', 'hay', 'bésanos', 'vete', 'cuéntaselo']) {
      final c = card(w);
      expect('${c.pos} ${c.form} ${c.article} ${c.parts} ${c.meanings} ${c.others}', isNot(matches(hangul)), reason: w);
    }
    expect(card('hay').meanings.first, 'there is, there are');
    expect(card('quiero').form, 'present · I');
    expect(card('quiero').pos, 'verb');
    expect(card('agua').article, 'el (feminine)');
    expect(card('dámelo').parts, ['dar', 'me(me)', 'lo(it, him)']);
    expect(card("pa'").form, 'short for para');
  });

  test('the same word, form and parts as the Korean card', () {
    for (final w in [
      'quiero', 'fui', 'ven', 'amo', 'siento', 'bailando', 'corazon', 'nooo', "pa'", "na'", 'enamorao', 'dámelo', 'dime', 'vete', 'besitos', 'once', 'pie', 'luces', 'hecho',
    ]) {
      final a = ko.card(w)!, b = card(w);
      expect('${b.headword} ${b.parts.length} ${b.others.map((o) => o.$1)}', '${a.headword} ${a.parts.length} ${a.others.map((o) => o.$1)}', reason: w);
    }
  });

  test('meanings songs use first', () {
    const first = {
      'querer': 'to want', 'extrañar': 'to miss', 'corazón': 'heart', 'once': 'eleven', 'pie': 'foot', 'sin': 'without', 'gata': 'female cat', 'chévere': 'cool, awesome (Latin American slang)',
      'echar de menos': 'to miss', 'sin embargo': 'however, nevertheless', 'poco a poco': 'little by little, bit by bit', 'enamorar': 'to fall in love (enamorarse)',
    };
    first.forEach((w, m) => expect((en.entries[w] as Map?)?['m']?[0] ?? card(w).meanings.first, m, reason: w));
  });

  test("the line's English translation picks the reading and the meaning, in any form", () {
    expect(card('vino', tr: 'She came last night').headword, 'venir');
    expect(card('vino', tr: 'a glass of wine').headword, 'vino');
    final want = card('quería', tr: 'I loved you so');
    expect(want.meanings[want.lineIndex!], 'to love');
    final miss = card('extrañé', tr: 'I missed the sea');
    expect(miss.lineIndex, 0);
    expect(card('extrañé', tr: 'nothing of the kind').lineIndex, isNull);
    // the word before still tells
    expect(card('amo', before: 'te').headword, 'amar');
    expect(card('beso', before: 'un').headword, 'beso');
  });

  test('phrases, from any of their words', () {
    final miss = card('echo', before: 'Te', after: 'mucho de menos', tr: "I'm missing you so much");
    expect((miss.headword, miss.pos, miss.lineIndex), ('echar de menos', 'phrase', 0));
    expect(miss.span, [0, 2, 3]);
    expect(miss.own?.$2, isNot(matches(hangul)));
    expect(card('embargo', before: 'Sin', after: 'te espero').headword, 'sin embargo');
    expect(card('cuenta', before: 'No me di', after: 'de nada').headword, 'darse cuenta');
    // word for word: under "more", unless the translation says the phrase
    final ver = card('ver', before: 'Voy a', after: 'el mar', tr: "I'm going to see the sea");
    expect((ver.headword, ver.idiom?.$1), ('ver', 'a ver'));
  });
}
