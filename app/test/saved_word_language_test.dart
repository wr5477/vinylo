import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/models.dart';

/// The word book tells English once from Spanish once (QA #129), and opens what was saved before
/// entries had a language.
void main() {
  SavedWord word(String text, {String? lang, WordKind kind = WordKind.word}) => SavedWord(text: text, meaning: '뜻', lang: lang, kind: kind);

  test('once in English and in Spanish are two entries, each with its own star', () {
    final c = CollectionSnapshot();
    expect(c.toggleWord(word('once', lang: 'en')), isTrue);
    expect(c.isWordSaved('once', lang: 'en'), isTrue);
    expect(c.isWordSaved('once', lang: 'es'), isFalse);
    expect(c.toggleWord(word('once', lang: 'es')), isTrue);
    expect(c.words, hasLength(2));
    expect(c.isWordSaved('Once!', lang: 'es'), isTrue);
    // taking one out leaves the other
    expect(c.toggleWord(word('once', lang: 'es')), isFalse);
    expect(c.words.single.lang, 'en');
    expect(c.isWordSaved('once', lang: 'es'), isFalse);
  });

  test('entries saved before: read as they were, their language told by the letters', () {
    final old = SavedWord.fromJson({'id': 'x', 'text': 'once', 'meaning': '한 번', 'kind': 'word', 'savedAt': DateCodec.local.encode(DateTime(2026, 12, 18))}, DateCodec.local);
    expect((old.text, old.meaning, old.lang, old.language), ('once', '한 번', null, 'en'));
    expect(old.toJson(DateCodec.local).containsKey('lang'), isFalse);
    expect(word('기대를 걸다').language, 'ko');
    expect(word('きみ').language, 'ja');
    expect(word('te echo de menos', kind: WordKind.expression).language, isNull);

    final c = CollectionSnapshot(words: [old]);
    expect(c.isWordSaved('once', lang: 'en'), isTrue);
    expect(c.isWordSaved('once', lang: 'es'), isFalse);
    expect(c.toggleWord(word('once', lang: 'en')), isFalse); // its star takes the old entry out
    expect(c.words, isEmpty);
  });

  test('an old expression of an unknown language keeps its star in any', () {
    final c = CollectionSnapshot(words: [word('te echo de menos', kind: WordKind.expression)]);
    expect(c.isWordSaved('te echo de menos', lang: 'es'), isTrue);
    expect(c.toggleWord(word('te echo de menos', lang: 'es')), isFalse);
    expect(c.words, isEmpty);
  });

  test('the language survives saving and reading', () {
    final w = SavedWord.fromJson(word('pie', lang: 'es').toJson(DateCodec.local), DateCodec.local);
    expect((w.lang, w.language), ('es', 'es'));
  });
}
