import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/dictionaries.dart';
import 'package:lyrics_translator/app/quiz_words.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/es_dictionary.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/quiz.dart';
import 'package:lyrics_translator/core/word_language.dart';

/// The quiz on a Spanish song read in English (QA #129, 6). The lines were written for the test.
const _text = [
  'Camino solo por la calle mojada', 'La luna mira desde el balcón', 'Tengo tu nombre en la piel', 'Dime que todavía me esperas',
  'Contigo bailo hasta la madrugada', 'Baby, stay with me tonight', 'Guardo tu carta en el bolsillo', 'Te echo de menos cada noche',
  'Llegaste tarde a la cocina fría', 'Quiero volver a tu ventana, baby',
];
const _tr = [
  'I walk alone down the wet street', 'The moon is looking from the balcony', 'I have your name on my skin', "Tell me you're still waiting for me",
  'I danced with you until dawn', 'Baby, stay with me tonight', 'I kept your letter in my pocket', 'I missed you every night',
  'You came late to the cold kitchen', 'I want to go back to your window, baby',
];

void main() {
  Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
  final hangul = RegExp('[가-힣]');
  final lines = [for (final (i, t) in _text.indexed) LyricLine(songID: 'q', index: i, text: t)];
  final translations = {for (final (i, t) in _tr.indexed) i: t};

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    Dictionaries.instance.useForTests(
      en: EnDict(read('en_ko')),
      es: EsDict.fromJson(read('es_ko')),
      esEnglish: EsDict.fromJson(read('es_ko'), english: read('es_en')),
      guess: WordLanguage.fromJson(read('es_en_words')),
      esLevels: read('es_levels').map((k, v) => MapEntry(k, (v as num).toInt())),
    );
  });

  test('Spanish words in English; the English ones are known, not looked up', () async {
    final look = (await quizLookup(lines, 'en'))!;
    final wait = look('esperas', _tr[3], 'Dime que todavía me ', '')!;
    expect((wait.headword, wait.meanings.first, wait.language, wait.content), ('esperar', 'to wait', 'es', true));
    final miss = look('echo', _tr[7], 'Te ', ' de menos cada noche')!;
    expect((miss.idiom?.key, miss.idiom?.meanings.first), ('echar de menos', 'to miss'));
    final stay = look('stay', _tr[5], 'Baby, ', ' with me tonight')!;
    expect((stay.language, stay.content, stay.meanings.isEmpty), ('en', false, true));
    // read in Korean the English words are asked as before
    final ko = (await quizLookup(lines, 'ko'))!;
    expect(ko('stay', null, 'Baby, ', ' with me tonight')!.meanings.first, matches(hangul));
    expect(ko('esperas', null, 'me ', '')!.meanings.first, matches(hangul));
  });

  test('every kind of question: Spanish words asked, never the English ones, nothing in Korean', () async {
    final lookup = (await quizLookup(lines, 'en'))!;
    const english = {'baby', 'stay', 'tonight', 'with'};
    final kinds = <QuizKind>{};
    void check(QuizQuestion q) {
      kinds.add(q.kind);
      final why = '${q.kind} ${q.line} ${q.options} ${q.pairs} ${q.chips}';
      expect('${q.options} ${q.pairs} ${q.idiomMeanings} ${q.answer} ${q.chips}', isNot(matches(hangul)), reason: why);
      expect(english, isNot(contains(q.prompt.toLowerCase())), reason: why);
      if (q.kind == QuizKind.blank || q.kind == QuizKind.blanks) {
        for (final w in q.slotWords) {
          expect(english, isNot(contains(w.toLowerCase())), reason: why);
        }
      }
      for (final (w, _) in q.pairs) {
        expect(english, isNot(contains(w.toLowerCase())), reason: why);
      }
      expect(q.lineIndex, isNot(5), reason: why); // the all-English line
    }

    for (var seed = 0; seed < 25; seed++) {
      for (final level in [1, 2, 3]) {
        final qs = QuizBuilder.build(lines: lines, translations: translations, lookup: lookup, target: 'en', canSpeak: true, level: level, rng: Random(seed));
        expect(qs.length, greaterThan(6));
        qs.forEach(check);
      }
      for (final k in QuizKind.values) {
        for (final band in [0, 1, 2]) {
          QuizBuilder.practice(lines: lines, translations: translations, lookup: lookup, target: 'en', kind: k, band: band, rng: Random(seed)).forEach(check);
        }
      }
    }
    // the same kinds as the Korean reader gets
    expect(kinds, containsAll(QuizKind.values));
  });

  test('the meaning is found in the translation in its form there', () async {
    final lookup = (await quizLookup(lines, 'en'))!;
    String? marked(int line, String word) {
      final at = _text[line].indexOf(word);
      final w = lookup(word, _tr[line], _text[line].substring(0, at), _text[line].substring(at + word.length))!;
      final s = QuizBuilder.meaningSpan(_tr[line], w.idiom?.meanings ?? w.meanings, language: w.language);
      return s == null ? null : _tr[line].substring(s.$1, s.$2);
    }

    expect(marked(1, 'mira'), 'looking');
    expect(marked(3, 'esperas'), 'waiting');
    expect(marked(4, 'bailo'), 'danced');
    expect(marked(6, 'Guardo'), 'kept');
    expect(marked(7, 'menos'), 'missed');
  });
}
