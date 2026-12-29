// Asks Gemini to explain a set of sample lines with the app's real prompt, engine and checks, to see
// whether the model is good enough for it (QA #129's line explanations):
//   GEMINI_API_KEY=… dart run tool/explain_check.dart [ko|en|…] [model]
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
  ],
  'en': [
    '괜히 눈치만 보다가 또 하루가 갔어',
    '너 땜에 속이 다 타들어 가',
    '비가 오는 거리를 걷고 있어',
    '밀당은 그만해 이제 좀 솔직해져',
    '미쳐 난 너만 보면 so crazy',
    '마음에 걸려 네가 한 그 말이',
  ],
};

Future<void> main(List<String> args) async {
  final code = args.isEmpty ? 'ko' : args[0];
  final target = code == 'en' ? Language('en', 'English', 'English') : Language.korean;
  final engine = GeminiEngine(Platform.environment['GEMINI_API_KEY'] ?? 'set-by-the-proxy', model: args.length > 1 ? args[1] : null);
  for (final (i, text) in samples[target.code]!.indexed) {
    final line = LyricLine(songID: 's', index: i, text: text);
    final watch = Stopwatch()..start();
    try {
      final e = await engine.explain(line, [line], target);
      stdout.writeln('\n> $text  (${(watch.elapsedMilliseconds / 1000).toStringAsFixed(1)} s)');
      if (e.expressions.isEmpty) stdout.writeln('  (nothing to learn)');
      for (final x in e.expressions) {
        stdout.writeln('  [${x.phrase}] ${x.meaning} — ${x.note}\n    ${x.markedExample}${x.exampleBlank == null ? '  (!) no blank' : ''}\n    ${x.exampleTranslation}');
      }
    } on LLMError catch (e) {
      stdout.writeln('\n> $text  FAILED $e');
      if (e.kind == LLMErrorKind.invalidKey) exit(1);
    }
  }
  exit(0);
}
