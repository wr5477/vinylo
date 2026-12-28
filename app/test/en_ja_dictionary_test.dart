import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/en_japanese.dart';
import 'package:lyrics_translator/core/japanese.dart';
import 'package:lyrics_translator/core/japanese_meaning.dart';

/// English -> Japanese word cards (QA #129). The sentences were written for the test.
void main() {
  Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
  late EnDict ko, ja;
  late Map<String, dynamic> raw;
  setUpAll(() {
    ko = EnDict(read('en_ko'));
    raw = read('en_ja');
    ja = enDictInJapanese(read('en_ko'), raw);
    JapaneseMeaning.morph = JaMorph.fromJson(read('ja_morph'));
  });
  final hangul = RegExp('[ㄱ-ㅎ가-힣]');

  test('a card for every word the Korean one has a card for, with nothing Korean on it', () {
    var n = 0;
    for (final w in ko.entries.keys) {
      final phrase = w.contains(' ');
      final k = phrase ? ko.entries[w] : ko.card(w);
      if (k == null) continue;
      if (phrase) {
        final e = ja.entries[w] as Map;
        expect((e['m'] as List).isNotEmpty && !hangul.hasMatch('$e'), isTrue, reason: w);
      } else {
        final c = ja.card(w);
        expect(c, isNotNull, reason: w);
        expect(c!.headword, (k as DictCard).headword, reason: w);
        expect(hangul.hasMatch([c.pos, c.form ?? '', ...c.meanings].join(' ')), isFalse, reason: '$w ${c.pos} ${c.form} ${c.meanings}');
        expect(c.meanings.length, lessThanOrEqualTo(3), reason: w);
      }
      n++;
    }
    expect(n, greaterThan(125000));
  });

  test('common words, forms, sung spellings and slang', () {
    const first = {
      'love': '愛', 'heart': '心', 'night': '夜', 'dance': '踊る', 'know': '知っている', 'time': '時間', 'gonna': '〜するつもりだ', //
      'girl': '女の子', 'home': '家', 'rain': '雨', 'London': 'ロンドン', 'Monday': '月曜日', 'memory': '思い出', 'smart': '賢い',
    };
    first.forEach((w, m) => expect(ja.card(w)!.meanings.first, startsWith(m), reason: w));
    final held = ja.card('held')!;
    expect((held.headword, held.form, held.pos), ('hold', '過去形・過去分詞', '動詞'));
    expect(held.meanings, ja.card('hold')!.meanings);
    expect(ja.card("lovin'")!.headword, 'love');
    expect(ja.card('hearts')!.form, '複数形');
    expect(ja.card('rizz')!.meanings, isNotEmpty);
    expect(ja.card('zzqqx'), isNull);
  });

  test('phrases, with the word itself under more', () {
    final c = ja.card('give', before: 'I will never ', after: ' you up')!;
    expect((c.headword, c.pos), ('give up', '熟語'));
    expect(c.span, [0, 2]);
    expect(c.meanings.first, '諦める');
    expect(c.own!.$1, 'give');
    expect(c.own!.$2, contains('与える'));
    expect(ko.card('give', before: 'I will never ', after: ' you up')!.pos, '숙어');
  });

  test("the meaning the line's Japanese translation uses is marked", () {
    String? marked(String w, String translation, {String? before, String? after}) {
      final c = ja.card(w, translation: translation, before: before, after: after)!;
      return c.lineIndex == null ? null : c.meanings[c.lineIndex!];
    }

    expect(marked('miss', '毎晩君が恋しくて'), contains('恋しい'));
    expect(marked('dance', '夜明けまで踊った'), contains('踊る'));
    expect(marked('hold', 'ずっと君を抱きしめていたい'), contains('抱きしめる'));
    expect(marked('up', '僕は決して諦めない', before: 'I never give ', after: ''), '諦める');
    expect(marked('heart', '何も言えない'), isNull);
  });

  test('English next to Japanese letters is a word of its own', () {
    List<String> words(String s) => [for (final m in wordsBesideJapanese(s)) m[0]!];
    expect(words('Baby, 君にLoveを give you'), ['Baby,', '君に', 'Love', 'を', 'give', 'you']);
    expect(words("I'm on my way"), ["I'm", 'on', 'my', 'way']);
    expect(words('너와 dance all night'), ['너와', 'dance', 'all', 'night']);
  });

  test('the meanings written by AI are marked in the file', () {
    final m = raw['m'] as Map<String, dynamic>;
    expect((m['love'] as List).last, 2);
    expect(m.values.where((x) => (x as List).last == 2).length, greaterThan(80000));
    expect(m.values.where((x) => (x as List).last is String).length, greaterThan(15000));
  });
}
