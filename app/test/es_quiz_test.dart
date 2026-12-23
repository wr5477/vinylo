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

/// The quiz on a Spanish song (QA #129). The lines were written for the test.
const _es = [
  'Son las once y no llegas', 'camino sin ti por la calle', 'Te quiero y no sé por qué', 'dámelo todo esta noche', 'Sin embargo te espero',
  'I only want you to stay with me', 'y bailo solo en la cocina', 'No, no, no',
];
const _en = ['I was only here once before', 'and it was a sin to leave you', 'Now I bake a pie for the two of us', 'and the rain is on the window'];

void main() {
  Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
  final en = EnDict(read('en_ko'));
  final es = EsDict.fromJson(read('es_ko'));
  final guess = WordLanguage.fromJson(read('es_en_words'));
  final levels = read('es_levels').map((k, v) => MapEntry(k, (v as num).toInt()));
  List<LyricLine> lines(String id, List<String> text) => [for (final (i, t) in text.indexed) LyricLine(songID: id, index: i, text: t)];

  test('the quiz reads Spanish words from the Spanish dictionary, English ones as before', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    Dictionaries.instance.useForTests(en: en, es: es, guess: guess, esLevels: levels);
    final spanish = (await quizLookup(lines('es', _es), 'ko'))!;
    final once = spanish('once', null, 'Son las ', ' y no llegas')!;
    expect(once.meanings.first, contains('열하나'));
    final want = spanish('quiero', '너를 사랑해', 'Te ', ' y no sé por qué')!;
    expect((want.headword, want.content), ('querer', true));
    expect(spanish('stay', null, 'I only want you to ', ' with me')!.headword, 'stay');
    final english = (await quizLookup(lines('en', _en), 'ko'))!;
    expect(english('sin', null, 'and it was a ', ' to leave you')!.meanings, en.card('sin')!.meanings);
    expect(Dictionaries.instance.voiceNow(_es[0], song: _es), 'es');
    expect(Dictionaries.instance.voiceNow(_es[5], song: _es), isNull);
    expect(Dictionaries.instance.voiceNow(_en[0], song: _en), isNull);
  });

  test('a Spanish song: no small word or swear word asked, no English word among the choices', () async {
    Dictionaries.instance.useForTests(en: en, es: es, guess: guess, esLevels: levels);
    const text = [
      'Camino solo por la calle mojada', 'La luna mira desde el balcón', 'Tengo tu nombre en la piel', 'Dime que todavía me esperas',
      'Contigo bailo hasta la madrugada', 'Esta mierda de ciudad no duerme', 'Guardo tu carta en el bolsillo',
    ];
    const tr = [
      '젖은 거리를 혼자 걸어', '달이 발코니에서 바라봐', '네 이름이 내 피부에 있어', '아직 나를 기다린다고 말해 줘', '너와 새벽까지 춤을 춰', '이 빌어먹을 도시는 잠들지 않아', '네 편지를 주머니에 간직해',
    ];
    final ls = lines('q', text);
    final lookup = (await quizLookup(ls, 'ko'))!;
    const small = {'por', 'desde', 'tengo', 'que', 'hasta', 'esta', 'contigo', 'solo'};
    const english = {'heart', 'night', 'dream', 'light', 'time', 'love'};
    var fills = 0;
    for (final level in [1, 2, 3]) {
      for (var seed = 0; seed < 25; seed++) {
        final qs = QuizBuilder.build(lines: ls, translations: {for (final (i, t) in tr.indexed) i: t}, lookup: lookup, level: level, rng: Random(seed));
        for (final q in qs) {
          expect(q.chips.toSet().intersection(english), isEmpty, reason: '$level/$seed ${q.kind} ${q.chips}');
          if (q.kind == QuizKind.blank || q.kind == QuizKind.blanks) {
            fills++;
            for (final w in q.slotWords) {
              expect(small, isNot(contains(w.toLowerCase())), reason: q.line);
              expect(w.toLowerCase(), isNot('mierda'));
            }
          }
          expect(q.prompt.toLowerCase(), isNot('mierda'));
        }
      }
    }
    expect(fills, greaterThan(50));
  });

  test('swear words and ad-libs, Spanish ones too; English words that look like them stay', () {
    for (final w in ['puta', 'putas', 'mierda', 'coño', 'cabrón', 'chingada', 'pendejo', 'verga', 'jodido', 'bellaquera', 'culo']) {
      expect(QuizBuilder.rude(w), isTrue, reason: w);
    }
    for (final w in ['put', 'puts', 'fault', 'pinch', 'follow', 'folk', 'vergüenza', 'culpa', 'puerta', 'joder'.substring(0, 2), 'chico', 'perro']) {
      expect(QuizBuilder.rude(w), isFalse, reason: w);
    }
    for (final w in ['uoh', 'uooh', 'jaja', 'jajaja', 'ajá', 'prr', 'brr', 'rrra', 'epa', 'ey']) {
      expect(QuizBuilder.adLib(w), isTrue, reason: w);
    }
    for (final w in ['ya', 'dale', 'baja', 'ojo', 'arroz', 'ley']) {
      expect(QuizBuilder.adLib(w), w == 'ya' ? isA<bool>() : isFalse, reason: w);
    }
  });
}
