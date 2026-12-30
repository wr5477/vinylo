// Asks Gemini to explain a set of sample lines with the app's real prompt, engine and checks, to see
// whether the model is good enough for it (QA #129's line explanations):
//   GEMINI_API_KEY=… dart run tool/explain_check.dart [ko|en|ja-ko] [model]
// Without a model, the app's own choice.
// The lines were written for this check; no real lyrics.
import 'dart:io';

import 'package:lyrics_translator/core/llm.dart';
import 'package:lyrics_translator/core/models.dart';

const samples = {
  'ko': [
    "But you said take it easy, let it go",
    "I'm so over you, don't hit me up",
    "Lowkey I've been down bad since June",
    "She ate and left no crumbs tonight",
    'I would have told you if you had asked',
    'Oh yeah, oh yeah, la la la',
    'We walked home in the rain',
    'You got me wrapped around your finger',
    // not used while the prompt was tuned
    "Don't ghost me when the lights go down",
    "I can't get you off my mind",
    "We're on the same page, no cap",
    "Your love hits different in the fall",
    'This damn song is stuck in my head',
    'Me tienes loco, no te hagas la dura',
    'Nobody picks up when I call you', // picks up
    'Turn off the light and hold me tight', // turn off
  ],
  'ja-ko': [
    '君のことが頭から離れない',
    'もう知らないふりはやめて',
    '空気を読んで黙ってた',
    '気のせいだと笑ってごまかした',
    '君に夢中でどうにかなりそう',
    'そんなの気にしないで',
  ],
  'en': [
    '괜히 눈치만 보다가 또 하루가 갔어',
    '너 땜에 속이 다 타들어 가',
    '비가 오는 거리를 걷고 있어',
    '밀당은 그만해 이제 좀 솔직해져',
    '미쳐 난 너만 보면 so crazy',
    '마음에 걸려 네가 한 그 말이',
    // not used while the prompt was tuned
    '애써 웃어 보지만 자꾸 눈물이 나',
    '너랑 있으면 시간 가는 줄 몰라',
    '이제 와서 왜 자꾸 딴소리만 해',
    '나 혼자 북 치고 장구 치고',
    '썸만 타다 끝나 버린 우리',
    '오늘따라 네가 더 보고 싶어',
    "따바라 한 모금에 잠이 깨, caffeine is kickin' in", // 따뜻한 바닐라 라떼; no English picks
    '자만추라더니 매일 소개팅',
  ],
};

Future<void> main(List<String> args) async {
  final code = args.isEmpty ? 'ko' : args[0];
  final target = code == 'en' ? Language('en', 'English', 'English') : Language.korean;
  final engine = GeminiEngine(Platform.environment['GEMINI_API_KEY'] ?? 'set-by-the-proxy', model: args.length > 1 ? args[1] : null);
  final lines = samples[code] ?? samples['ko']!;
  // Three at a time: quick, and within a free key's requests per minute.
  for (var at = 0; at < lines.length; at += 3) {
    final end = at + 3 < lines.length ? at + 3 : lines.length;
    final answers = await Future.wait([for (var i = at; i < end; i++) _explain(engine, target, i, lines[i])]);
    stdout.writeln(answers.join());
    if (end < lines.length) await Future<void>.delayed(const Duration(seconds: 7));
  }
  exit(0);
}

Future<String> _explain(TranslationEngine engine, Language target, int i, String text) async {
  final line = LyricLine(songID: 's', index: i, text: text);
  final watch = Stopwatch()..start();
  try {
    final e = await engine.explain(line, [line], target);
    return [
      '\n> $text  (${(watch.elapsedMilliseconds / 1000).toStringAsFixed(1)} s)',
      if (e.expressions.isEmpty) '  (nothing to learn)',
      if (e.hidden case final h?) '  {${h.kind.name}} “${h.quote}” ${h.text}',
      for (final x in e.expressions)
        '  [${x.phrase}] Lv.${x.level}${x.full.isEmpty ? '' : ' = ${x.full}'} ${x.meaning} — ${x.note}${text.contains(x.phrase) ? '' : '  (!) not in the line'}\n'
            '${x.example.isEmpty ? '    (!) no usable example' : '    ${x.markedExample}${x.exampleBlank == null ? '  (!) no blank' : ''}\n    ${x.exampleTranslation}'}',
    ].join('\n');
  } on LLMError catch (e) {
    return '\n> $text  FAILED $e';
  }
}
