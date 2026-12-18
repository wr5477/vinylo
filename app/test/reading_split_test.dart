import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/quiz.dart';
import 'package:lyrics_translator/core/reading.dart';

void main() {
  group('splitReading', () {
    test('pairs each word with its sound when the spaces line up', () {
      final p = splitReading('Now in the morning, I sleep alone', '나우 인 더 모닝, 아이 슬립 어론')!;
      expect(p.map((w) => w.word), ['Now', 'in', 'the', 'morning,', 'I', 'sleep', 'alone']);
      expect(p.map((w) => w.reading), ['나우', '인', '더', '모닝,', '아이', '슬립', '어론']);
    });

    test('works for a Korean line read in Latin letters', () {
      expect(splitReading('정말 모르겠어 널', 'jeongmal moreugesseo neol')!.last.reading, 'neol');
    });

    test('a Korean reading spelled one syllable at a time goes back to its words', () {
      final p = splitReading('풀 수 없는 숙제 같아 넌', 'pul su eop neun suk je ga ta neon')!;
      expect(p.map((w) => w.reading), ['pul', 'su', 'eopneun', 'sukje', 'gata', 'neon']);
      final mixed = splitReading("(난 너를 사랑해) let's go", "(nan neo reul sa rang hae) let's go")!;
      expect(mixed.map((w) => w.reading), ['(nan', 'neoreul', 'saranghae)', "let's", 'go']);
      expect(splitReading('꼭 이렇게 날', 'kkok il ke ha ra meul'), isNull, reason: 'the sounds do not add up');
    });

    test('gives up when the reading merges words', () {
      expect(splitReading('I want you to stay', '아이 원츄 투 스테이'), isNull);
    });

    test('a dash on one side only gets no sound, the words still pair', () {
      final p = splitReading('Oh - I know', '오 아이 노우')!;
      expect(p.map((w) => w.reading), ['오', '', '아이', '노우']);
    });

    test('empty input pairs nothing', () {
      expect(splitReading('', '아이'), isNull);
      expect(splitReading('I', '  '), isNull);
    });

  });

  test('the quiz leaves out a line whose reading would say the missing word', () {
    LyricLine line(int i, String text) => LyricLine(songID: 's', index: i, text: text);
    final lines = [
      line(0, 'I want you to stay forever tonight'),
      line(1, 'Seas would rise when I gave the word'),
      line(2, 'Now in the morning I sleep alone'),
      line(3, 'Sweep the streets I used to own'),
    ];
    final readings = {
      0: '아이 원츄 투 스테이 포에버 투나잇', // "want you" read as one sound
      1: '씨즈 우드 라이즈 웬 아이 게이브 더 워드',
      2: '나우 인 더 모닝 아이 슬립 어론',
      3: '스윕 더 스트리츠 아이 유즈드 투 오운',
    };
    Iterable<int> blanked(Map<int, String> readings, int level, int seed) => QuizBuilder.build(
          lines: lines, translations: const {}, readings: readings, level: level, rng: Random(seed))
        .where((q) => const {QuizKind.blank, QuizKind.blanks, QuizKind.half}.contains(q.kind))
        .map((q) => q.lineIndex);
    for (var seed = 0; seed < 10; seed++) {
      for (var level = 1; level <= 3; level++) {
        expect(blanked(readings, level, seed), allOf(isNotEmpty, isNot(contains(0))));
      }
    }
    // Without readings every line can have a blank.
    expect({for (var seed = 0; seed < 10; seed++) ...blanked(const {}, 1, seed)}, {0, 1, 2, 3});
  });
}
