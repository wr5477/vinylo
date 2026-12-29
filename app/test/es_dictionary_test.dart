import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/es_dictionary.dart';

/// Spanish -> Korean word cards (QA #129). The sentences were written for the test.
void main() {
  late EsDict es;
  setUpAll(() => es = EsDict.fromJson(decodeDictionary(File('assets/dict/es_ko.json.gz').readAsBytesSync())));

  DictCard card(String w, {String? before, String? after, String? tr}) => es.card(w, before: before, after: after, translation: tr)!;

  test('forms lead to the word in the dictionary', () {
    const heads = {
      'quiero': 'querer', 'Tengo': 'tener', 'soy': 'ser', 'estás': 'estar', 'fui': 'ir', 'sé': 'saber', 'ven': 'venir', 'hizo': 'hacer', 'digo': 'decir',
      'vuelve': 'volver', 'siento': 'sentir', 'durmió': 'dormir', 'bailando': 'bailar', 'podría': 'poder', 'noches': 'noche', 'luces': 'luz',
      'hermosa': 'hermoso', 'olvidado': 'olvidar', 'visto': 'ver', 'hay': 'hay', 'he': 'haber', 'era': 'ser', 'llama': 'llamar', 'amo': 'amar',
      'besitos': 'beso', 'corazoncito': 'corazón', '¿Dónde': 'dónde', 'corazon': 'corazón', 'nooo': 'no',
    };
    heads.forEach((w, h) => expect(card(w).headword, h, reason: w));
    expect(card('quiero').form, '현재 · 나');
    expect(card('noches').form, '복수');
    expect(card('hay').meanings.first, '~가 있다'); // not haber's ~했다
    expect(card('noche').article, 'la');
    expect(card('agua').article, 'el (여성)');
  });

  test('pronouns on the end of a verb', () {
    List<String> split(String w) => [for (final p in card(w).parts) p.split('(').first];
    expect(split('dámelo'), ['dar', 'me', 'lo']);
    expect(split('quererte'), ['querer', 'te']);
    expect(split('bésame'), ['besar', 'me']);
    expect(split('dime'), ['decir', 'me']);
    expect(split('vámonos'), ['ir', 'nos']);
    expect(split('vete'), ['ir', 'te']);
    expect(split('mirándote'), ['mirar', 'te']);
    expect(split('cuéntamelo'), ['contar', 'me', 'lo']);
    // words that only look so
    for (final w in ['parte', 'suerte', 'muerte', 'noche', 'carne', 'arte', 'norte', 'hombre', 'perla']) {
      expect(card(w).parts, isEmpty, reason: w);
      expect(card(w).headword, w);
    }
  });

  test('sung spellings', () {
    const heads = {
      "pa'": 'para', 'pa': 'para', "to'": 'todo', "to'a": 'todo', "na'": 'nada', "'toy": 'estar', 'toy': 'estar', "vamo'": 'ir', "verda'": 'verdad',
      'enamorao': 'enamorado', 'cansao': 'cansado', "ere'": 'ser', "má'": 'más', "do'": 'dos',
    };
    heads.forEach((w, h) => expect(card(w).headword, h, reason: w));
  });

  test('words of Latin songs: slang, vos, pa’ written onto a word, -aíto', () {
    const heads = {
      'troca': 'troca', 'chabón': 'chabón', 'perreaste': 'perrear', 'janguear': 'janguear', 'jangueando': 'janguear', 'bebecita': 'bebecita', 'mulata': 'mulata',
      'sigue': 'seguir', 'siguió': 'seguir', 'sígueme': 'seguir', 'siguiéndote': 'seguir', 'detente': 'detener', 'inscrito': 'inscribir', 'ilusionaste': 'ilusionar',
      'tenés': 'tener', 'mirá': 'mirar', 'contame': 'contar', 'decime': 'decir', 'mentime': 'mentir', 'acordate': 'acordar',
      "pa'bajo": 'abajo', "pa'cá": 'acá', "pa'trás": 'atrás', "pa'mí": 'mí', "ciudá'": 'ciudad', "usté'": 'usted', "tamo'": 'estar', 'apretaíta': 'apretado',
      'estamo': 'estar', "quedarno'": 'quedar', 'di-dispara': 'disparar', 'má': 'más', "p'alla": 'allá', 'tití': 'tití',
    };
    heads.forEach((w, h) => expect(card(w).headword, h, reason: w));
    expect(card('sigue').form, '현재 · 그·당신 / 명령 · 너');
    expect(card('decime').form, '명령 · 너');
    expect(card('sentí').form, '과거 · 나');
    expect(card('modo', before: 'Ni', after: '').headword, 'ni modo');
    // word for word: de una | mujer
    expect(card('una', before: 'de', after: 'mujer').headword, 'una');
  });

  test('words English has too', () {
    expect(card('once').meanings.first, contains('열하나'));
    expect(card('pie').meanings.first, '발');
    expect(card('sin').meanings.first, contains('없이'));
    expect(card('con').meanings.first, contains('함께'));
  });

  test('the word before tells a verb from a noun; the other reading under more', () {
    expect(card('amo', before: 'te').headword, 'amar');
    expect(card('beso', before: 'un').headword, 'beso');
    expect(card('beso', before: 'te').headword, 'besar');
    expect(card('sueño', before: 'mi').headword, 'sueño');
    expect(card('fuiste', before: 'te').headword, 'ir');
    expect(card('fue', before: 'todo').headword, 'ser');
    expect(card('muy', before: 'de').headword, 'muy');
    expect(card('tu', before: 'sin').headword, 'tu');
    expect(card('hecho', before: 'me has').headword, 'hacer');
    expect(card('vino', tr: '그녀가 어젯밤에 왔다').headword, 'venir');
    expect(card('vino', tr: '포도주 한 잔').headword, 'vino');
    expect(card('ven').others.map((o) => o.$1), contains('ver'));
  });

  test('phrases, from any of their words', () {
    expect(card('embargo', before: 'Sin', after: 'te espero').headword, 'sin embargo');
    expect(card('menos', before: 'Te echo de', after: '').headword, 'echar de menos');
    expect(card('echo', before: 'Te', after: 'mucho de menos').headword, 'echar de menos');
    expect(card('cuenta', before: 'No me di', after: 'de nada').headword, 'darse cuenta');
    expect(card('echo', before: 'Te', after: 'de menos').own?.$1, 'echar');
    expect(card('poco', before: 'Nos vamos conociendo', after: 'a poco').headword, 'poco a poco');
    // word for word: voy a ver
    final ver = card('ver', before: 'Voy a', after: 'el mar');
    expect(ver.headword, 'ver');
    expect(ver.idiom?.$1, 'a ver');
    expect(card('sin embargo').headword, 'sin embargo'); // opened from "more"
    // a comma parts them
    expect(card('embargo', before: 'sin,', after: '').headword, 'embargo');
  });

  test('phrases as songs have them: letters sung away, whose heart, a word inside', () {
    for (final (words, at, phrase) in [
      ("No queda na' de na' aquí", 2, 'nada de nada'),
      ('Rompiste mi corazón ayer', 0, 'romper el corazón'),
      ('Tengo tantas ganas hoy', 0, 'tener ganas'),
      ('Vámonos pa siempre', 2, 'para siempre'),
      ('El Señor es dios', 3, null),
      ('Quiero ver tu cara', 1, null), // seeing it, not ver la cara
      ('Bailamos toa la noche', 1, 'toda la noche'),
    ]) {
      expect(es.phraseAt(words.split(' '), at)?.$1, phrase, reason: words);
    }
  });

  test('words as they are sung and typed', () {
    for (final (w, head) in [
      ('kiero', 'querer'),
      ('perdistes', 'perder'),
      ('nesesito', 'necesitar'),
      ("caja'e", 'caja'),
      ("'tera", 'entero'),
      ('fechas', 'fecha'),
      ('guarachear', 'guarachear'),
      ('asere', 'asere'),
    ]) {
      expect(card(w).headword, head, reason: w);
    }
  });

  test('every entry has meanings in Korean and every form an entry', () {
    es.entries.forEach((w, e) {
      final m = (e as Map)['m'] as List;
      expect(m, isNotEmpty, reason: w);
      expect(m.every((x) => RegExp('[가-힣]').hasMatch(x as String)), isTrue, reason: '$w $m');
    });
    for (final f in es.forms.values.expand((x) => x)) {
      expect(es.entries.containsKey(f.$1), isTrue, reason: f.$1);
    }
  });

  test('levels: every word 1 to 30, forms by their word', () {
    final lv = decodeDictionary(File('assets/dict/es_levels.json.gz').readAsBytesSync()).map((k, v) => MapEntry(k, (v as num).toInt()));
    for (final w in es.entries.keys) {
      expect(lv[w], inInclusiveRange(1, 30), reason: w);
    }
    expect(es.levelIn(lv, 'quiero'), lv['querer']);
    expect(es.levelIn(lv, 'querer')!, lessThan(es.levelIn(lv, 'acurrucar')!));
    expect(es.levelIn(lv, 'sin embargo'), isNotNull);
    expect(es.levelIn(lv, 'zzz'), isNull);
    // phrases are spread over all the levels, as many on each
    final n = List.filled(31, 0);
    for (final p in es.entries.keys.where((k) => k.contains(' '))) {
      n[lv[p]!]++;
    }
    expect(n.skip(1).every((x) => x > 100 && x < 250), isTrue, reason: '$n');
  });
}
