import 'dart:convert';

import 'llm.dart';
import 'models.dart';

/// A word or an idiom of a line whose meaning there isn't certain: [meanings] are the dictionary's.
class CheckItem {
  /// Which line and word, as [QuizCheck.keyOf] writes it.
  final String key;
  final String word;
  final List<String> meanings;
  const CheckItem(this.key, this.word, this.meanings);
}

/// A line of the song, and what is asked about in it.
typedef CheckLine = ({String text, String? translation, List<CheckItem> items});

/// A light AI's look at the words a song's quiz can ask by their meaning (Jun 1/2): one request a song, kept.
/// The dictionary has the meanings; the AI says which one a word has in its line, writes its own where
/// none fits (high = 쾌감), or finds it is nothing to ask ("Go!" in a Spanish song).
class QuizCheck {
  /// With a changed prompt the songs are asked about again.
  static const version = 'c1';

  /// More than this is not asked in one request; the rest stays with the dictionary.
  static const maxItems = 360;

  /// [keyOf] a word -> its meaning in the line; '' for one not to ask.
  final Map<String, String> meanings;
  const QuizCheck(this.meanings);

  static String squash(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
  static String keyOf(String line, String word) => '${squash(line)}|${word.toLowerCase()}';

  static String system(Language target) {
    final t = target.englishName;
    return '''You check the word meanings of a vocabulary quiz made from one song. The learner reads $t.
You get the song's lines, each with its translation, and under it the words to check, each with its id and the meanings our dictionary has.
For every word, give [the word, meaning, number]:
- the word: copied exactly as given, so that no id is mixed up;
- "meaning": first work out yourself what the word means IN THAT LINE, and write it as a short $t dictionary-form meaning (1 to 3 words). Slang, drugs, brands and jokes count: give what it really means there.
- "number": then the number of the dictionary meaning that says the same thing, or 0 when none does.
Give [] instead when it should not be asked: a name, a sound, a helper word, or a word that only has its meaning as part of a longer expression.
The translation may be free or wrong; trust the line itself.
Respond only with JSON: {"w":{"<id>":["<word>","<meaning>",<number>]}}''';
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
        out.writeln('  #${asked.length} ${x.word}: ${[for (final (i, m) in x.meanings.take(5).indexed) '${i + 1}) $m'].join(' ')}');
      }
    }
    return (out.toString(), asked);
  }

  /// The answer for [asked]. An entry whose word isn't the one asked about is left out: in a long song a
  /// light model can slip by one.
  factory QuizCheck.parse(String text, List<CheckItem> asked, String target) {
    const bad = LLMError(LLMErrorKind.malformedOutput, detail: 'check');
    final json = OutputValidator.extractJSON(text);
    if (json == null) throw bad;
    final Map<dynamic, dynamic> words;
    try {
      words = (jsonDecode(json) as Map)['w'] as Map;
    } on FormatException {
      throw bad;
    } on TypeError {
      throw bad;
    }
    final out = <String, String>{};
    for (final (i, x) in asked.indexed) {
      final v = words['${i + 1}'] ?? words['#${i + 1}'];
      if (v is! List) continue;
      if (v.isEmpty) {
        out[x.key] = '';
        continue;
      }
      if (v.length < 2 || squash('${v[0]}') != squash(x.word)) continue;
      final n = v.length > 2 ? int.tryParse('${v[2]}') ?? 0 : 0;
      if (n > 0 && n <= x.meanings.length && n <= 5) {
        out[x.key] = x.meanings[n - 1];
        continue;
      }
      final own = '${v[1]}'.trim();
      if (own.isEmpty) {
        out[x.key] = '';
      } else if (_fits(own, target) && squash(own) != squash(x.word)) {
        out[x.key] = own;
      }
    }
    if (out.isEmpty && asked.isNotEmpty) throw bad;
    return QuizCheck(out);
  }

  /// A short meaning in the reader's letters.
  static bool _fits(String s, String target) =>
      s.length <= 24 &&
      switch (target) {
        'ko' => s.contains(RegExp('[가-힣]')) && !s.contains(RegExp('[぀-ヿ一-鿿]')),
        'ja' => s.contains(RegExp('[぀-ヿ一-鿿]')),
        _ => !s.contains(RegExp('[가-힣぀-ヿ一-鿿]')),
      };
}
