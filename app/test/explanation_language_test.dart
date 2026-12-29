import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/llm.dart';
import 'package:lyrics_translator/core/models.dart';

void main() {
  // QA #143: an English line was explained in English for a Korean reader.
  test('explanations are asked for in the reader\'s language, and English ones for Korean readers are redone', () {
    expect(Prompts.explanationSystem(Language.korean), contains('an English lyric is still explained in Korean'));
    final line = LyricLine(songID: 's', index: 0, text: 'Take me for a joyride');
    expect(Prompts.explanationUser(line, [line], Language.korean), endsWith('Answer in Korean.'));
    final ja = LyricLine(songID: 's', index: 0, text: '頭から離れない');
    expect(Prompts.explanationUser(ja, [ja], Language.korean), contains('a sentence in Japanese, not in Korean'));

    Explanation e(String meaning, String note) =>
        Explanation(expressions: [Expression(phrase: 'joyride', meaning: meaning, note: note)]);
    expect(Prompts.explanationInOtherLanguage(e('a ride just for fun', 'Imperative sentence'), 'ko'), isTrue);
    expect(Prompts.explanationInOtherLanguage(e('재미로 하는 드라이브', '명령문'), 'ko'), isFalse);
    expect(Prompts.explanationInOtherLanguage(e('a ride just for fun', 'Imperative sentence'), 'en'), isFalse);

    // A K-pop line with English words, for an English reader learning Korean: Korean words only.
    expect(Prompts.explanationSystem(Language('en', 'English', 'English')), contains('never pick an expression that is already in English'));
    const mixed = '미쳐 난 flipping 마치 fried eggs, pancakes';
    Explanation picks(String phrase) => Explanation(expressions: [Expression(phrase: phrase, meaning: 'x')]);
    expect(Prompts.explanationInOtherLanguage(picks('flipping'), 'en', line: mixed), isTrue);
    expect(Prompts.explanationInOtherLanguage(picks('미쳐'), 'en', line: mixed), isFalse);
  });
}
