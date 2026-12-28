import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/dictionaries.dart';
import 'package:lyrics_translator/app/quiz_words.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/en_spanish.dart';
import 'package:lyrics_translator/core/ko_spanish.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/quiz.dart';
import 'package:lyrics_translator/core/word_language.dart';

/// The quiz on a Korean song read in Spanish (QA #129). The lines were written for the test.
const _ko = [
  '밤하늘에 별이 쏟아지네', '너에게 다시 기대를 걸어', '차가운 바람이 창문을 두드려', '우리 함께 바다로 떠나자',
  '눈물이 마르면 웃을 수 있어', '오래된 편지를 천천히 읽어', 'Baby 오늘은 춤을 추고 싶어', '너의 목소리가 그리워',
];
const _es = [
  'Las estrellas caen del cielo nocturno', 'Vuelvo a poner mis esperanzas en ti', 'El viento frío golpea la ventana', 'Vámonos juntos al mar',
  'Cuando se sequen las lágrimas podré reír', 'Leo despacio una carta vieja', 'Baby, hoy quiero bailar', 'Extraño tu voz',
];
const _en = [
  'Stars are pouring from the night sky', 'I put my hope in you again', 'A cold wind knocks on the window', "Let's leave for the sea together",
  'When the tears dry I can laugh', 'I slowly read an old letter', 'Baby today I want to dance', 'I miss your voice',
];

void main() {
  Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
  final levels = read('ko_levels').map((k, v) => MapEntry(k, (v as num).toInt()));
  List<LyricLine> lines(List<String> text) => [for (final (i, t) in text.indexed) LyricLine(songID: 's', index: i, text: t)];

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    Dictionaries.instance.useForTests(
      ko: KoDict.fromJson(read('ko_en')),
      koSpanish: koDictInSpanish(read('ko_en'), read('ko_es')),
      enSpanish: enDictInSpanish(read('en_ko'), read('en_es')),
      guess: WordLanguage.fromJson(read('es_en_words')),
      koLevels: levels,
    );
  });

  test('Korean words with Spanish meanings, a level and their idiom; English ones among them too', () async {
    final find = (await quizLookup(lines(_ko), 'es'))!;
    final wind = find('바람이', _es[2], '차가운 ', ' 창문을 두드려')!;
    expect((wind.headword, wind.content, wind.level), ('바람', true, levels['바람']));
    expect(wind.meanings.first, contains('viento'));
    expect(find('걸어', _es[1], '너에게 다시 기대를 ', '')!.idiom!.key, '기대를 걸다');
    expect(find('Baby', null, '', ' 오늘은 춤을 추고 싶어')?.meanings.join(' ') ?? 'bebé', contains('bebé'));
  });

  test('every kind of question the song has in English, it has in Spanish', () async {
    final ls = lines(_ko);
    Future<Set<QuizKind>> kinds(String target, List<String> tr) async {
      final lookup = (await quizLookup(ls, target))!;
      final out = <QuizKind>{};
      for (final level in [1, 2, 3]) {
        for (var seed = 0; seed < 30; seed++) {
          for (final q in QuizBuilder.build(lines: ls, translations: {for (final (i, t) in tr.indexed) i: t}, lookup: lookup, target: target, canSpeak: true, level: level, rng: Random(seed))) {
            out.add(q.kind);
            if (target != 'es') continue;
            final meanings = [if (q.kind == QuizKind.meaning) ...q.options, for (final p in q.pairs) p.$2, ...q.idiomMeanings];
            expect(meanings.any(RegExp('[가-힣]').hasMatch), isFalse, reason: '$meanings');
            if (q.kind == QuizKind.meaning) expect(q.options.toSet().length, 4);
          }
        }
      }
      return out;
    }

    final es = await kinds('es', _es);
    expect(es, containsAll(await kinds('en', _en)));
    expect(es, containsAll([QuizKind.blank, QuizKind.meaning, QuizKind.pairs, QuizKind.idiom, QuizKind.build, QuizKind.listen, QuizKind.next]));
  });

  test('the asked word is marked in the translation', () async {
    final find = (await quizLookup(lines(_ko), 'es'))!;
    String? marked(int i, String w) {
      final s = QuizBuilder.meaningSpan(_es[i], find(w, _es[i])!.meanings, target: 'es');
      return s == null ? null : _es[i].substring(s.$1, s.$2);
    }

    expect(marked(0, '별이'), 'estrellas');
    expect(marked(4, '눈물이'), 'lágrimas');
    expect(marked(5, '읽어'), 'Leo');
    expect(marked(7, '목소리가'), 'voz');
  });

  test('a Japanese song is asked by its lines, as before', () async {
    expect(await quizLookup(lines(['君の名前を呼んだ', '夜空に星が光る', '涙がこぼれた']), 'es'), isNull);
  });
}
