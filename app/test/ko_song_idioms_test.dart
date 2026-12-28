import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/ko_spanish.dart';

/// The idioms of tools/dict/ko/song_idioms.tsv (QA #129). The sentences were written for the test.
void main() {
  Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
  final en = KoDict.fromJson(read('ko_en')), es = koDictInSpanish(read('ko_en'), read('ko_es'));

  /// The card of the [n]th word of [line].
  DictCard? at(KoDict d, String line, int n, String translation) {
    final w = line.split(' ');
    return d.card(w[n], translation: translation, before: w.take(n).join(' '), after: w.skip(n + 1).join(' '));
  }

  test('every idiom is found from its own words', () {
    final lost = <String>[];
    for (final row in File('../tools/dict/ko/song_idioms.tsv').readAsLinesSync().where((l) => !l.startsWith('#') && l.isNotEmpty)) {
      final key = row.split('\t').first, w = key.split(' ');
      final found = [for (var i = 0; i < w.length; i++) en.idiomIn(w[i], before: w.take(i).join(' '), after: w.skip(i + 1).join(' '))?.$1];
      if (!found.contains(key)) lost.add('$key $found');
      expect(es.idioms[key], isNotNull, reason: key);
    }
    expect(lost, isEmpty, reason: lost.join('\n'));
  });

  test('보고 싶다: miss someone, extrañar; first when the line says so', () {
    for (final (line, n) in [('오늘 밤 네가 보고 싶어', 3), ('오늘 밤 네가 보고 싶어', 4), ('너무 보고싶은 사람', 1), ('보고 싶었던 얼굴', 0)]) {
      expect(at(en, line, n, 'I miss you so much')!.headword, '보고 싶다', reason: '$line $n');
      final c = at(es, line, n, 'Te extraño tanto')!;
      expect((c.headword, c.pos, c.lineIndex), ('보고 싶다', 'expresión', 0), reason: '$line $n');
    }
    // want to see the sea: the word first, the idiom under more
    final sea = at(en, '바다가 보고 싶어', 1, 'I want to look at the sea')!;
    expect((sea.headword, sea.idiom?.$1), ('보다', '보고 싶다'));
    // another verb: want to try
    final attempt = at(en, '한번 해보고 싶어', 2, 'I want to try it once')!;
    expect((attempt.headword == '보고 싶다', attempt.idiom), (false, null));
  });

  test('in any form of the verb', () {
    const lines = [
      ('정말 말도 안 돼', 1, '말도 안 되다'), ('이건 말도 안되는 얘기', 1, '말도 안 되다'), ('어쩔 수 없는 마음', 0, '어쩔 수 없다'), ('눈이 부셔 네 모습이', 0, '눈이 부시다'),
      ('그 말에 눈이 부신 날', 2, '눈이 부시다'), ('나도 모르게 웃었어', 0, '나도 모르게'), ('네게 푹 빠져 버렸어', 1, '푹 빠지다'), ('시간 가는 줄 몰랐어', 1, '시간 가는 줄 모르다'),
    ];
    for (final (line, n, key) in lines) {
      final c = at(en, line, n, '')!;
      expect(c.headword == key || c.idiom?.$1 == key, isTrue, reason: '$line: ${c.headword} ${c.idiom}');
    }
  });

  test('not where the words mean something else', () {
    for (final (line, n) in [('날 잡아 줘', 0), ('날 잡아 줘', 1), ('다시 말해 줘', 1), ('이 가는 길', 1), ('너의 꿈 속 보이는 별', 3)]) {
      final c = at(en, line, n, '');
      expect(c?.pos == '숙어' || c?.idiom != null, isFalse, reason: '$line: ${c?.headword} ${c?.idiom}');
    }
  });
}
