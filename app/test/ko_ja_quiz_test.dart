import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/dictionaries.dart';
import 'package:lyrics_translator/app/quiz_words.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/en_japanese.dart';
import 'package:lyrics_translator/core/japanese.dart';
import 'package:lyrics_translator/core/japanese_meaning.dart';
import 'package:lyrics_translator/core/ko_japanese.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/quiz.dart';
import 'package:lyrics_translator/core/word_language.dart';

/// The quiz on a Korean song read in Japanese (QA #129). The lines were written for the test.
const _ko = [
  '밤하늘에 별이 쏟아지네', '너에게 다시 기대를 걸어', '차가운 바람이 창문을 두드려', '우리 함께 바다로 떠나자',
  '눈물이 마르면 웃을 수 있어', '오래된 편지를 천천히 읽어', 'Baby 오늘은 춤을 추고 싶어', '너의 목소리가 그리워',
];
const _ja = [
  '夜空から星が降り注ぐよ', '君にもう一度期待をかけてみる', '冷たい風が窓を叩いている', '僕たち一緒に海へ行こう',
  '涙が乾いたら笑えるはず', '古い手紙をゆっくり読んだ', 'Baby 今日は踊りたい', '君の声が恋しくて',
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
    JapaneseMeaning.morph = JaMorph.fromJson(read('ja_morph'));
    TestWidgetsFlutterBinding.ensureInitialized();
    Dictionaries.instance.useForTests(
      ko: KoDict.fromJson(read('ko_en')),
      koJapanese: koDictInJapanese(read('ko_en'), read('ko_ja')),
      enJapanese: enDictInJapanese(read('en_ko'), read('en_ja')),
      guess: WordLanguage.fromJson(read('es_en_words')),
      koLevels: levels,
    );
  });

  test('Korean words with Japanese meanings, a level and their idiom; the English among them has its own', () async {
    final find = (await quizLookup(lines(_ko), 'ja'))!;
    final wind = find('바람이', _ja[2], '차가운 ', ' 창문을 두드려')!;
    expect((wind.headword, wind.content, wind.level), ('바람', true, levels['바람']));
    expect(wind.meanings.first, '風');
    expect(find('걸어', _ja[1], '너에게 다시 기대를 ', '')!.idiom!.key, '기대를 걸다');
    final baby = find('Baby', null, '', ' 오늘은 춤을 추고 싶어')!;
    expect((baby.content, baby.pos), (true, '名詞'));
    expect(RegExp('[가-힣]').hasMatch(baby.meanings.join()), isFalse);
  });

  test('every kind of question the song has in English, it has in Japanese', () async {
    final ls = lines(_ko);
    Future<Set<QuizKind>> kinds(String target, List<String> tr) async {
      final lookup = (await quizLookup(ls, target))!;
      final out = <QuizKind>{};
      for (final level in [1, 2, 3]) {
        for (var seed = 0; seed < 30; seed++) {
          for (final q in QuizBuilder.build(lines: ls, translations: {for (final (i, t) in tr.indexed) i: t}, lookup: lookup, target: target, canSpeak: true, level: level, rng: Random(seed))) {
            out.add(q.kind);
            if (target != 'ja') continue;
            final meanings = [if (q.kind == QuizKind.meaning) ...q.options, for (final p in q.pairs) p.$2, ...q.idiomMeanings];
            for (final m in meanings) {
              expect(RegExp('[가-힣]').hasMatch(m), isFalse, reason: m);
              expect(RegExp('[ぁ-ヿ一-鿿]').hasMatch(m), isTrue, reason: m);
            }
            if (q.kind == QuizKind.meaning) {
              expect(q.options.toSet().length, 4);
              for (final o in q.options) {
                if (o != q.answer) expect(japaneseMeaningsAlike(o, q.answer), isFalse, reason: '$o ${q.answer}');
              }
            }
          }
        }
      }
      return out;
    }

    final ja = await kinds('ja', _ja);
    expect(ja, containsAll(await kinds('en', _en)));
    expect(ja, containsAll([QuizKind.blank, QuizKind.meaning, QuizKind.pairs, QuizKind.idiom, QuizKind.build, QuizKind.listen, QuizKind.next]));
  });

  test('a song that is half English keeps its Korean meanings', () async {
    final ls = lines(['너의 목소리가 들려', 'I keep running through the midnight city', '차가운 바람이 불어와', 'Never gonna let this feeling slip away tonight', '눈물이 흘러내려', 'Every single heartbeat calling out your name', '우리 함께 걸어가자']);
    final lookup = (await quizLookup(ls, 'ja'))!;
    final kinds = {for (var seed = 0; seed < 20; seed++) for (final q in QuizBuilder.build(lines: ls, translations: const {}, lookup: lookup, target: 'ja', canSpeak: false, level: 1, rng: Random(seed))) q.kind};
    expect(kinds, contains(QuizKind.meaning));
  });

  test('the asked word is marked in the translation, with its endings', () async {
    final find = (await quizLookup(lines(_ko), 'ja'))!;
    String? marked(int i, String w) {
      final s = QuizBuilder.meaningSpan(_ja[i], find(w, _ja[i])!.meanings, target: 'ja');
      return s == null ? null : _ja[i].substring(s.$1, s.$2);
    }

    expect(marked(0, '별이'), '星');
    expect(marked(3, '함께'), startsWith('一緒'));
    expect(marked(4, '눈물이'), '涙');
    expect(marked(5, '읽어'), '読んだ');
    expect(marked(6, '추고'), startsWith('踊り'));
    expect(marked(7, '그리워'), '恋しくて');
  });

  test('a Japanese song has no meanings for its reader', () async {
    expect(await quizLookup(lines(['君の名前を呼んだ', '夜空に星が光る', '涙がこぼれた']), 'ja'), isNull);
  });
}
