import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/dictionaries.dart';
import 'package:lyrics_translator/app/quiz_words.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/es_dictionary.dart';
import 'package:lyrics_translator/core/models.dart';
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
}
