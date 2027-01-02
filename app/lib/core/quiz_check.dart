import 'dart:convert';

import 'llm.dart';
import 'models.dart';

/// A word or an idiom of a line as its quiz would ask it: with [meaning] as the right answer.
class CheckItem {
  /// Which line and word, as [QuizCheck.keyOf] writes it.
  final String key;
  final String word, meaning;
  const CheckItem(this.key, this.word, this.meaning);
}

/// A line of the song, and what its quiz can ask in it.
typedef CheckLine = ({String text, String? translation, List<CheckItem> items});

/// A light AI's look at the meanings a song's quiz would ask (Jun 1/2): one request a song, kept. It only
/// takes out those that are wrong in their line ("Go!" in a Spanish song is no 바둑); it adds no meaning and no
/// word, as its own ("scores", 원한) would make the quiz too hard.
class QuizCheck {
  /// With a changed prompt the songs are asked about again.
  static const version = 'c2';

  /// More than this is not asked in one request; the rest stays as it is.
  static const maxItems = 400;

  /// [keyOf] the words that are not to be asked.
  final Set<String> wrong;
  const QuizCheck(this.wrong);

  static String squash(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
  static String keyOf(String line, String word) => '${squash(line)}|${word.toLowerCase()}';

  static String system(Language target) {
    final t = target.englishName;
    return '''You check a vocabulary quiz made from one song. The learner reads $t.
You get the song's lines, each with its translation, and under each line the words the quiz will ask, as "#id word: meaning". The meanings come from a dictionary, and a program chose them, so some are wrong for their line.
For every id give [the word, what it means, fits]:
- the word: copied exactly as given, so that no id is mixed up;
- "what it means": work out yourself what the word means IN THAT LINE, in 1 to 3 $t words;
- "fits": 1 when the quiz's meaning is right for the line, 0 when it is wrong. It is wrong when it is another sense of the word, another word spelled the same, or when the word there is a name, a sound or a grammar piece without that meaning, or only part of a longer expression. It is right when a teacher would accept it: a basic or dictionary-form meaning of the same sense is right, also when the translation words it differently.
The translation may be free or wrong; trust the line itself.
Respond only with JSON: {"w":{"<id>":["<word>","<what it means>",<1 or 0>]}}''';
  }

  /// The prompt, and the items in the order of their ids (from 1).
  static (String, List<CheckItem>) user(List<CheckLine> lines) {
    final out = StringBuffer();
    final asked = <CheckItem>[];
    for (final l in lines) {
      out.writeln('- ${l.text}${(l.translation ?? '').isEmpty ? '' : ' = ${l.translation}'}');
      for (final x in l.items) {
        if (asked.length == maxItems) break;
        asked.add(x);
        out.writeln('  #${asked.length} ${x.word}: ${x.meaning}');
      }
    }
    return (out.toString(), asked);
  }

  /// The answer for [asked]. An entry whose word isn't the one asked about is left out, as a light model can slip
  /// by one, and so is one whose meaning is the one it calls wrong.
  factory QuizCheck.parse(String text, List<CheckItem> asked) {
    const bad = LLMError(LLMErrorKind.malformedOutput, detail: 'check');
    final json = OutputValidator.extractJSON(text);
    if (json == null) throw bad;
    final Map<dynamic, dynamic> found;
    try {
      found = (jsonDecode(json) as Map)['w'] as Map;
    } on FormatException {
      throw bad;
    } on TypeError {
      throw bad;
    }
    if (found.isEmpty && asked.isNotEmpty) throw bad;
    final out = <String>{};
    for (final (i, x) in asked.indexed) {
      final v = found['${i + 1}'] ?? found['#${i + 1}'];
      if (v is! List || v.length < 3 || '${v[2]}' != '0') continue;
      if (squash('${v[0]}') != squash(x.word) || squash('${v[1]}') == squash(x.meaning)) continue;
      out.add(x.key);
    }
    // Most of a song's words can't be wrong: then the model has misread the question.
    if (out.length * 2 > asked.length && asked.length > 8) throw bad;
    return QuizCheck(out);
  }
}
