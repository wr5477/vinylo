import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/dictionaries.dart';
import 'package:lyrics_translator/core/dictionary.dart';

Map<String, dynamic> _read(String name) => decodeDictionary(File('assets/dict/$name').readAsBytesSync());

void main() {
  test('every word card word has a level from 1 to 30, names too', () {
    final en = _read('en_ko.json.gz');
    final enLv = _read('en_levels.json.gz');
    expect(en.keys.where((w) => !w.contains(' ') && enLv[w] == null), isEmpty); // a phrase (give up) has none
    final ko = _read('ko_en.json.gz')['e'] as Map<String, dynamic>;
    final koLv = _read('ko_levels.json.gz');
    expect(ko.keys.where((w) => koLv[w] == null), isEmpty);
    for (final v in [...enLv.values, ...koLv.values]) {
      expect(v, inInclusiveRange(1, 30));
    }
  });

  test('looking up a level: case, punctuation and sung -in\' forms; a phrase only by its exact key', () {
    const map = {'hold': 3, 'loving': 7, 'ain\'t': 9};
    expect(Dictionaries.levelIn(map, 'Hold,', korean: false), 3);
    expect(Dictionaries.levelIn(map, "lovin'", korean: false), 7);
    expect(Dictionaries.levelIn(map, "ain't", korean: false), 9);
    expect(Dictionaries.levelIn(map, 'hold on', korean: false), isNull);
    expect(Dictionaries.levelIn(const {'give up': 12, 'give': 2}, 'Give  up', korean: false), 12);
    expect(Dictionaries.levelIn(const {'기대를 걸다': 14}, '기대를 걸다', korean: true), 14);
    expect(Dictionaries.levelIn(const {'기대를 걸다': 14}, '기대 걸다', korean: true), isNull);
    expect(Dictionaries.levelIn(const {'사랑하다': 2}, '사랑하다', korean: true), 2);
  });
}
