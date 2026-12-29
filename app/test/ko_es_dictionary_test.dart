import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/ko_spanish.dart';

/// Korean -> Spanish word cards (QA #129). The sentences were written for the test.
void main() {
  Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
  late KoDict en, es;
  setUpAll(() {
    en = KoDict.fromJson(read('ko_en'));
    es = koDictInSpanish(read('ko_en'), read('ko_es'));
  });

  test('every word and idiom of the English cards, with the same groups', () {
    expect(es.entries.length, en.entries.length);
    expect(es.idioms.keys.toSet(), en.idioms.keys.toSet());
    en.entries.forEach((w, hs) {
      final s = es.entries[w]!;
      expect([for (final h in s) h.pos], [for (final h in hs) h.pos], reason: w);
      for (final (i, h) in s.indexed) {
        expect(h.meanings, isNotEmpty, reason: w);
        expect(h.meanings.length, lessThanOrEqualTo(hs[i].meanings.length), reason: w);
        expect(h.meanings.any((m) => m.isEmpty || m == '=' || RegExp('[가-힣]').hasMatch(m)), isFalse, reason: '$w ${h.meanings}');
      }
    });
  });

  test('방전 is a dead battery, not a rice paddy', () {
    expect(en.card('방전')!.meanings.first, 'dead battery');
    expect(es.card('방전')!.meanings.first, 'batería agotada');
  });

  test('common words and their forms', () {
    const first = {'사랑해': 'amar', '밤': 'noche', '너를': 'tú', '눈물이': 'lágrima', '그리워': 'extrañ', '예뻐': 'bonito', '함께': 'junto', '오빠': 'oppa'};
    first.forEach((w, m) {
      final c = es.card(w);
      expect(c, isNotNull, reason: w);
      expect(c!.meanings.join(' ').toLowerCase(), contains(m), reason: w);
      expect(c.headword, en.card(w)!.headword, reason: w);
      expect(c.parts, en.card(w)!.parts, reason: w);
    });
  });

  test('the line decides between verbs of one form: its Spanish, then the noun before', () {
    expect(es.card('걸어', before: '이 길을 ', translation: 'Camino por esta calle')!.headword, '걷다');
    expect(es.card('들어', translation: 'Escucho tu voz')!.headword, '듣다');
    expect(es.card('들어', translation: 'Levanta la mano')!.headword, '들다');
    final call = es.card('걸어', before: '전화를 ', after: '')!;
    expect(call.headword, '걸다');
    expect(call.meanings[call.lineIndex!], contains('llamar'));
    expect(es.card('눈이', translation: 'Cae la nieve')!.lineIndex, isNotNull);
    // small words of the line decide nothing
    expect(es.card('사랑', translation: 'yo en la de mi')!.lineIndex, isNull);
  });

  test('idioms: first when the line says their meaning, else under more', () {
    final shown = es.card('걸어', before: '너에게 기대를 ', after: '', translation: 'Pongo mis esperanzas en ti');
    expect((shown!.headword, shown.pos), ('기대를 걸다', 'expresión'));
    expect(shown.own!.$1, '걸다');
    final hidden = es.card('걸어', before: '너에게 기대를 ', after: '', translation: 'Te miro');
    expect(hidden!.headword, '걸다');
    expect(hidden.idiom!.$1, '기대를 걸다');
    expect(es.card('기대를 걸다')!.pos, 'expresión');
    expect(en.card('기대를 걸다')!.pos, '숙어');
  });
}
