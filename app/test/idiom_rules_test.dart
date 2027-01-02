import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/en_japanese.dart';
import 'package:lyrics_translator/core/en_spanish.dart';

/// Common idioms whose words often mean just what they say: tools/dict/en_idioms/rules.tsv. The lines were written here.
void main() {
  dynamic read(String name) => jsonDecode(utf8.decode(gzip.decode(File('assets/dict/$name.json.gz').readAsBytesSync())));
  final ko = (read('en_ko') as Map).cast<String, dynamic>();
  final en = EnDict(ko);
  List<String> found(String line, [EnDict? d]) => [for (final (k, _) in (d ?? en).phrases(line.split(' '))) k];

  test('an idiom is one only where its words stand as one', () {
    const yes = {
      'What on earth is that': 'on earth',
      'Oh see you, goodbye': 'see you',
      "That's all": "that's all",
      'I am kind of shy': 'kind of',
      "I'm down to dance": 'down to',
      'You keep on dancing': 'keep on',
      'This time I know': 'this time',
      'So what? I like it': 'so what',
      'By the way, you left': 'by the way',
      'I get to stay here': 'get to',
      'I never let you go': 'let go',
    };
    for (final MapEntry(key: line, value: k) in yes.entries) {
      expect(found(line), contains(k), reason: line);
    }
    const no = {
      'Heaven is here on earth': 'on earth',
      'I want to see you tonight': 'see you',
      "And that's all going to end": "that's all",
      'What kind of song is this': 'kind of',
      'From the roof down to the floor': 'down to',
      'Keep on your winter shoes': 'keep on',
      'All this time I waited': 'this time',
      'The way I feel by the way you smile': 'by the way',
      'We got to leave here': 'get to',
      'Lets go home': 'let go',
      'It has been so long': 'so long',
      'Some days are cold': 'some day',
    };
    for (final MapEntry(key: line, value: k) in no.entries) {
      expect(found(line), isNot(contains(k)), reason: line);
    }
  });

  test('the Spanish and Japanese cards go by the same rules', () {
    for (final d in [enDictInSpanish(ko, read('en_es')), enDictInJapanese(ko, read('en_ja'))]) {
      expect(found('Heaven is here on earth', d), isNot(contains('on earth')));
      expect(found('What on earth is that', d), contains('on earth'));
    }
  });
}
