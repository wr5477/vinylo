import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/quiz_words.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/llm.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/quiz.dart';

/// The quiz asks a word only by the meaning it has in its line (Jun 1/2). The lines were written for this test.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => rootBundle.clear());

  const text = [
    "I'm tryna raise a son tonight",
    'She came to turn the music up, yeah',
    'We read the Reddit subs all night',
    "The old man got 'em foldin' up",
    'That song was courtesy of summer',
    'I raise my glass to you',
    'You better not forget it was me',
    'You know the kid is here',
    'Who will pick up when you call',
  ];
  const korean = ['난 오늘 밤 아들을 키우려 애써', '그녀가 와서 음악을 키고 있어', '우린 밤새 레딧 글을 읽었어', '그 노인이 그들을 무릎 꿇게 했지', '그 노래는 여름 덕분이었어', '너를 위해 잔을 올려', '그게 나였단 걸 잊지 마', '그 애가 여기 있는 거 알잖아', '네가 전화하면 누가 받지'];
  final lines = [for (final (i, s) in text.indexed) LyricLine(songID: 's', index: i, text: s)];
  QuizWord? at(QuizLookup l, int line, String word) {
    final ts = QuizToken.split(text[line]);
    final i = ts.indexWhere((t) => t.word == word);
    return l(word, korean[line], QuizQuestion.textUpTo(ts, i), QuizQuestion.textAfter(ts, i));
  }

  test('the meaning the translation says comes first, and an unseen one is unsure', () async {
    final l = (await quizLookup(lines, 'ko'))!;
    expect((at(l, 0, 'raise')!.meanings.first, at(l, 0, 'raise')!.sure), ('기르다', true)); // 키우려
    expect((at(l, 5, 'raise')!.meanings.first, at(l, 5, 'raise')!.sure), ('올리다', true)); // 올려
    expect(at(l, 1, 'turn')!.idiom!.key, 'turn up');
    expect(at(l, 2, 'subs')!.sure, isFalse);
    expect((at(l, 1, 'turn')!.idiom!.meanings.first, at(l, 1, 'turn')!.idiom!.sure), ('소리를 키우다', true)); // 음악을 키고
    expect((at(l, 4, 'courtesy')!.idiom!.key, at(l, 4, 'courtesy')!.idiom!.sure), ('courtesy of', true)); // 덕분이었어
    expect((at(l, 3, "foldin'")!.idiom!.key, at(l, 3, "foldin'")!.idiom!.sure), ('fold up', false)); // 무릎 꿇게
    expect((at(l, 6, 'forget')!.idiom, at(l, 6, 'forget')!.meanings.first), (null, '잊다')); // not "forget it"
    expect(at(l, 7, 'You')!.idiom!.meanings.first, '알잖아');
    expect(at(l, 8, 'pick')!.idiom!.meanings.first, '전화를 받다');
  });

  test("the AI's meanings and expressions go before the dictionary's", () async {
    final base = (await quizLookup(lines, 'ko'))!;
    final l = withExplanations(base, [
      (text[3], Explanation(expressions: const [Expression(phrase: "foldin' up", meaning: '굴복하다', level: 17)])),
      (text[2], Explanation(expressions: const [Expression(phrase: 'subs', meaning: '게시판', level: 16)])),
      (text[5], Explanation(expressions: const [Expression(phrase: 'ass', meaning: 'x')])), // only inside "glass"
    ]);
    final fold = at(l, 3, "foldin'")!.idiom!;
    expect((fold.key, fold.meanings.first, fold.sure), ("foldin' up", '굴복하다', true));
    expect(fold.span, [0, 1]);
    expect((at(l, 2, 'subs')!.meanings.first, at(l, 2, 'subs')!.sure), ('게시판', true));
    expect(at(l, 5, 'glass')!.meanings, isNot(contains('x')));
  });

  test('an unsure word is never asked by its meaning, nor an idiom by one of its words', () async {
    final l = (await quizLookup(lines, 'ko'))!;
    final asked = {
      for (var band = 0; band < 3; band++)
        for (final k in [QuizKind.meaning, QuizKind.pairs, QuizKind.idiom])
          for (final q in QuizBuilder.practice(lines: lines, translations: {for (final (i, t) in korean.indexed) i: t}, lookup: l, kind: k, band: band)) ...[
            q.prompt,
            for (final p in q.pairs) p.$1,
          ],
    };
    expect(asked, isNotEmpty);
    expect(asked.intersection({'subs', 'turn', 'courtesy', "foldin'"}), isEmpty);
  });

  test('Korean meanings are found in their forms', () {
    expect(koreanMeaningIn('올리다', '손을 올려 봐'), isTrue);
    expect(koreanMeaningIn('부르다', '노래를 불러'), isTrue);
    expect(koreanMeaningIn('아름다운', '아름다운 밤'), isTrue);
    expect(koreanMeaningIn('뻔한', '다 뻔해졌어'), isTrue);
    expect(koreanMeaningIn('살', '살과 피'), isTrue);
    expect(koreanMeaningIn('살', '살아가는 날'), isFalse);
    expect(koreanMeaningIn('돌다', '음악을 키고'), isFalse);
  });

  test('a phrasal verb around its object, where the clause ends', () {
    final en = EnDict({
      'turn': {'p': '동사', 'm': ['돌다']},
      'turn up': {'p': '숙어', 'm': ['소리를 키우다']},
    });
    List<int>? span(String s) => en.phraseAt(s.split(' '), 0)?.$2;
    expect(span('turn the music up'), [0, 3]);
    expect(span('turn my radio up, baby'), [0, 3]);
    expect(span('turn the corner up ahead'), isNull);
    expect(span('turn the page, up we go'), isNull);
  });

  test("the AI's reasons are read, and an empty answer is an error", () {
    final w = QuizWhy.parse('```json\n{"right":"a","wrong":"b"}\n```');
    expect((w.right, w.wrong), ('a', 'b'));
    expect(() => QuizWhy.parse('{}'), throwsA(isA<LLMError>()));
  });
}
