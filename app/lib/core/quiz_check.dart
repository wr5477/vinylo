import 'dart:convert';

import 'llm.dart';
import 'models.dart';

/// A word or an idiom of a line as its quiz would ask it: with [meaning] as the right answer.
class CheckItem {
  /// Which line and word, as [QuizCheck.keyOf] writes it.
  final String key;
  final String word, meaning;

  /// False for an idiom the line's translation doesn't show: the quiz never asks it, but the word card does show
  /// it, and its words often mean just what they say (left on the table).
  final bool sure;
  const CheckItem(this.key, this.word, this.meaning, {this.sure = true});
}

/// A line of the song, and what its quiz can ask in it, or its word cards show.
typedef CheckLine = ({String text, String? translation, List<CheckItem> items});

/// A light AI's look at the meanings a song's quiz would ask (Jun 1/2): one request a song, kept. It only
/// takes out those that are wrong in their line ("Go!" in a Spanish song is no 바둑); it adds no meaning and no
/// word, as its own ("scores", 원한) would make the quiz too hard. The word cards go by it too: an idiom it
/// calls wrong gives way to the word's own card.
class QuizCheck {
  /// With a changed prompt the songs are asked about again.
  static const version = 'c3';

  /// More than this is not asked in one request; the rest stays as it is.
  static const maxItems = 400;

  /// [keyOf] the words that are not to be asked, and the idioms not to be shown.
  final Set<String> wrong;
  const QuizCheck(this.wrong);

  static String squash(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
  static String keyOf(String line, String word) => '${squash(line)}|${word.toLowerCase()}';

  static String system(Language target) {
    final t = target.englishName;
    return '''You check the vocabulary of one song, for a quiz and word cards. The learner reads $t.
You get the song's lines, each with its translation, and under each line words and expressions from it, as "#id word: meaning". The meanings come from a dictionary, and a program chose them, so some are wrong for their line.
For every id give [the word, what it means, fits]:
- the word: copied exactly as given, so that no id is mixed up;
- "what it means": work out yourself what the word means IN THAT LINE, in 1 to 3 $t words;
- "fits": 1 when the meaning given is right for the line, 0 when it is wrong. It is wrong when it is another sense of the word, another word spelled the same, or when the word there is a name, a sound or a grammar piece without that meaning, or only part of a longer expression. It is right when a teacher would accept it: a basic or dictionary-form meaning of the same sense is right, also when the translation words it differently. Meanings parted by " / " are all of one expression: 1 when any of them is right.
- an expression (several words) is wrong when its words only mean what they literally say in that line, as "left on the table" of a glass that stands on a table, or only happen to stand side by side.
The translation may be free or wrong; trust the line itself.
Respond only with JSON: {"w":{"<id>":["<word>","<what it means>",<1 or 0>]}}''';
  }

  /// Whether the AI found that the [idiom] of a [line] is none there.
  bool literal(String line, String idiom) => wrong.contains(keyOf(line, idiom));

  /// The prompt, and the items in the order of their ids (from 1).
  static (String, List<CheckItem>) user(List<CheckLine> lines) {
    final out = StringBuffer();
    final asked = <CheckItem>[];
    // In a song with too many, the idioms the translation doesn't show come first: they are wrong the most.
    final unsure = lines.fold(0, (n, l) => n + l.items.where((x) => !x.sure).length);
    var room = maxItems - unsure;
    for (final l in lines) {
      out.writeln('- ${l.text}${(l.translation ?? '').isEmpty ? '' : ' = ${l.translation}'}');
      for (final x in l.items) {
        if (asked.length == maxItems) break;
        if (x.sure && room-- <= 0) continue;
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
    // Most of a song's words can't be wrong: then the model has misread the question. The unsure ones can.
    final sure = asked.where((x) => x.sure);
    if (sure.length > 8 && sure.where((x) => out.contains(x.key)).length * 2 > sure.length) throw bad;
    return QuizCheck(out);
  }
}
