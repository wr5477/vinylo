import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/llm.dart';
import 'package:lyrics_translator/core/models.dart';

void main() {
  // QA #143: an English line was explained in English for a Korean reader.
  test('explanations are asked for in the reader\'s language, and English ones for Korean readers are redone', () {
    expect(Prompts.explanationSystem(Language.korean), contains('an English lyric is still explained in Korean'));
    final line = LyricLine(songID: 's', index: 0, text: 'Take me for a joyride');
    expect(Prompts.explanationUser(line, [line], Language.korean), endsWith('Answer in Korean.'));

    Explanation e(String meaning, String structure) =>
        Explanation(expressions: [Expression(phrase: 'joyride', meaning: meaning)], structure: structure, usage: '', example: 'Let\'s go for a joyride.');
    expect(Prompts.explanationInOtherLanguage(e('a ride just for fun', 'Imperative sentence'), 'ko'), isTrue);
    expect(Prompts.explanationInOtherLanguage(e('재미로 하는 드라이브', '명령문'), 'ko'), isFalse);
    expect(Prompts.explanationInOtherLanguage(e('a ride just for fun', 'Imperative sentence'), 'en'), isFalse);
  });
}
