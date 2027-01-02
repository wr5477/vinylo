import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/dictionaries.dart';
import 'package:lyrics_translator/app/quiz_words.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/en_spanish.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/quiz.dart';
import 'package:lyrics_translator/core/word_language.dart';

/// The quiz on an English song read in Spanish (QA #129, 5). The lines were written for the test.
const _en = [
  'I will never give up on this town', 'The rain is falling on my window', 'You held my hand until the morning', 'We were dancing under broken lights',
  'My heart remembers every summer', 'She keeps a letter in her pocket', 'Nobody knows the road back home', 'I miss the sound of your laughter',
];
const _tr = [
  'Nunca me rendiré con este pueblo', 'La lluvia cae en mi ventana', 'Me sostuviste la mano hasta la mañana', 'Bailábamos bajo luces rotas',
  'Mi corazón recuerda cada verano', 'Ella guarda una carta en su bolsillo', 'Nadie conoce el camino a casa', 'Extraño el sonido de tu risa',
];
const _koTr = ['이 도시를 절대 포기하지 않아', '비가 내 창문에 떨어져', '아침까지 내 손을 잡아 줬어', '부서진 불빛 아래에서 춤췄어', '내 마음은 모든 여름을 기억해', '그녀는 주머니에 편지를 간직해', '아무도 집으로 가는 길을 몰라', '네 웃음소리가 그리워'];

void main() {
  Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
  final en = EnDict(read('en_ko')), spanish = enDictInSpanish(read('en_ko'), read('en_es'));
  final guess = WordLanguage.fromJson(read('es_en_words'));
  List<LyricLine> lines(List<String> text) => [for (final (i, t) in text.indexed) LyricLine(songID: 's', index: i, text: t)];
  final hangul = RegExp('[가-힣]');

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    Dictionaries.instance.useForTests(en: en, enSpanish: spanish, guess: guess);
  });

  test('words and phrases are looked up with Spanish meanings and a level', () async {
    final find = (await quizLookup(lines(_en), 'es'))!;
    final held = find('held', _tr[2], 'You ', ' my hand until the morning')!;
    expect((held.headword, held.content), ('hold', true));
    expect(held.level, isNotNull);
    expect(hangul.hasMatch(held.meanings.join()), isFalse);
    final give = find('give', _tr[0], 'I will never ', ' up on this town')!;
    expect(give.idiom!.key, 'give up on'); // the longer phrase: give up on this town
    expect(find('the', null)!.content, isFalse);
  });

  test('every kind of question an English song has in Korean, it has in Spanish', () async {
    final ls = lines(_en);
    Future<Map<QuizKind, int>> kinds(String target, List<String> tr) async {
      final lookup = (await quizLookup(ls, target))!;
      final out = <QuizKind, int>{};
      final translations = {for (final (i, t) in tr.indexed) i: t};
      for (final level in [1, 2, 3]) {
        for (var seed = 0; seed < 25; seed++) {
          for (final q in QuizBuilder.build(lines: ls, translations: translations, lookup: lookup, target: target, canSpeak: true, level: level, rng: Random(seed))) {
            out[q.kind] = (out[q.kind] ?? 0) + 1;
            if (target == 'es') {
              final shown = [...q.options, q.answer, for (final p in q.pairs) ...[p.$1, p.$2], ...q.idiomMeanings, ...q.chips].join(' ');
              expect(hangul.hasMatch(shown), isFalse, reason: '${q.kind} $shown');
              if (q.kind == QuizKind.meaning) expect(q.options.toSet().length, 4);
            }
          }
        }
      }
      return out;
    }

    final ko = await kinds('ko', _koTr), es = await kinds('es', _tr);
    // 06 and 07 of an English song are for Korean readers only, for now (12/31 draft).
    expect(es.keys.toSet().difference(grammarKinds), ko.keys.toSet().difference(grammarKinds));
    expect(es.keys, containsAll([QuizKind.blank, QuizKind.blanks, QuizKind.build, QuizKind.half, QuizKind.pairs, QuizKind.meaning, QuizKind.listen, QuizKind.echo, QuizKind.next, QuizKind.idiom]));
    expect(QuizBuilder.bands(lines: ls, translations: {for (final (i, t) in _tr.indexed) i: t}, lookup: await quizLookup(ls, 'es'), target: 'es').keys, isNotEmpty);
  });

  test('the asked word is marked in the translation, in the form it has there', () async {
    final find = (await quizLookup(lines(_en), 'es'))!;
    String? marked(int line, String word) {
      final i = _en[line].indexOf(word);
      final w = find(word, _tr[line], _en[line].substring(0, i), _en[line].substring(i + word.length))!;
      final s = QuizBuilder.meaningSpan(_tr[line], w.meanings, target: 'es');
      return s == null ? null : _tr[line].substring(s.$1, s.$2);
    }

    expect(marked(2, 'held'), 'sostuviste');
    expect(marked(3, 'broken'), 'rotas');
    expect(marked(1, 'falling'), 'cae');
    expect(marked(7, 'miss'), 'Extraño');
    expect(marked(4, 'heart'), 'corazón');
    // Korean ones as before
    expect(QuizBuilder.meaningSpan('내 손을 잡았어', ['잡다']), isNotNull);
  });

  test('a song that is Spanish has no meanings; a mixed one asks its English', () async {
    expect(await quizLookup(lines(['Camino solo por la calle mojada', 'La luna mira desde el balcón', 'Tengo tu nombre en la piel', 'Dime que todavía me esperas', 'Contigo bailo hasta la madrugada', 'Guardo tu carta en el bolsillo']), 'es'), isNull);
    final mixed = (await quizLookup(lines(['I need you every night', 'La luna mira desde el balcón', 'Tell me what you want', 'Tengo tu nombre en la piel']), 'es'))!;
    expect(mixed('luna', null, 'La ', ' mira desde el balcón')!.content, isFalse);
    expect(mixed('night', null, 'I need you every ', '')!.meanings.first, 'noche');
  });
}
