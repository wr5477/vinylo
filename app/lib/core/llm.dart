import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'quiz_check.dart';

/// User-facing engine choice (FG-00, FG-09).
enum EngineKind {
  onDevice,
  vinylo,
  gateway,
  claude,
  gemini;

  /// The engines the app offers (Notion 11/19: on-device, Gemini, gateway). Vinylo server and
  /// Claude are no longer offered; saved settings that used them move to Gemini.
  static const offered = [EngineKind.onDevice, EngineKind.gemini, EngineKind.gateway];
  bool get isOffered => offered.contains(this);

  /// Engines whose key is entered on the API key screen (Claude, Gemini).
  /// The Vinylo server and gateways have their own settings screens.
  bool get requiresAPIKey => this == EngineKind.claude || this == EngineKind.gemini;

  /// Sends lyrics off the device, so the one-time cloud notice applies (SIR-3).
  bool get isCloud => this != EngineKind.onDevice;

  /// Badge label shown on FG-04/FG-06 (SIR-3).
  String get badgeLabel => switch (this) {
        EngineKind.onDevice => 'On-device',
        EngineKind.vinylo => 'Vinylo',
        EngineKind.gateway => 'Gateway',
        EngineKind.claude => 'Claude',
        EngineKind.gemini => 'Gemini',
      };
}

/// Per-line outcome of a song translation.
sealed class LineResult {
  final int index;
  const LineResult(this.index);
}

class Translated extends LineResult {
  final String text;

  /// 발음 of the original line in the reader's script, when the engine gives one.
  final String? reading;
  const Translated(super.index, this.text, {this.reading});
}

/// Line already in the target language; copied, not translated (RQ-7).
class Copied extends LineResult {
  const Copied(super.index);
}

class Failed extends LineResult {
  final String reason;
  const Failed(super.index, this.reason);
}

extension LineResults on LineResult {
  /// The same result for another line with identical text.
  static LineResult reindex(LineResult r, int index) => switch (r) {
        Translated() => Translated(index, r.text, reading: r.reading),
        Copied() => Copied(index),
        Failed() => Failed(index, r.reason),
      };
}

/// SSRD A.III `Translator` + `Explainer`.
/// id: `llama:<model>@<quant>` | `claude:<model>` | `gemini:<model>` | `demo@<prompt>`
abstract class TranslationEngine {
  String get id;
  bool get isAvailable;
  EngineKind get kind;

  /// Yields one result per line, in any order.
  Stream<LineResult> translateSong(List<LyricLine> lines, Language target);
  Future<Explanation> explain(LyricLine line, List<LyricLine> context, Language target, {String? song});
}

enum LLMErrorKind { missingAPIKey, invalidKey, outOfCredit, rateLimited, server, network, malformedOutput, refused, unavailable }

class LLMError implements Exception {
  final LLMErrorKind kind;
  final int? status;
  final String? detail;

  /// How long the provider asked to wait (a 429's retry delay), when it said.
  final Duration? retryAfter;
  const LLMError(this.kind, {this.status, this.detail, this.retryAfter});

  /// A rate limit that lasts until tomorrow (the free daily quota), not a minute.
  bool get isDailyLimit => kind == LLMErrorKind.rateLimited && detail == dailyLimit;
  static const dailyLimit = 'daily';

  static const missingAPIKey = LLMError(LLMErrorKind.missingAPIKey);
  static const invalidKey = LLMError(LLMErrorKind.invalidKey);
  static const outOfCredit = LLMError(LLMErrorKind.outOfCredit);
  static const rateLimited = LLMError(LLMErrorKind.rateLimited);
  static const network = LLMError(LLMErrorKind.network);
  static const refused = LLMError(LLMErrorKind.refused);

  /// Plain-language message for the UI (Korean, matching the Figma copy).
  String get userMessage => switch (kind) {
        LLMErrorKind.missingAPIKey => 'API 키를 먼저 입력해 주세요.',
        LLMErrorKind.invalidKey => 'API 키가 올바르지 않아요. 키를 다시 확인해 주세요.',
        LLMErrorKind.outOfCredit => 'API 계정의 크레딧이 부족해요.',
        LLMErrorKind.rateLimited => isDailyLimit ? '오늘 쓸 수 있는 AI 요청을 다 썼어요. 내일 다시 시도해 주세요.' : '요청이 많아 잠시 후 다시 시도해요.',
        LLMErrorKind.server => status == 503 || status == 504
            ? 'AI 서버가 지금 붐벼요. 잠시 후 다시 시도해 주세요 ($status).'
            : '일시적인 오류예요. 잠시 후 다시 시도해 주세요 ($status).',
        LLMErrorKind.network => '인터넷에 연결되어 있지 않아요.',
        LLMErrorKind.malformedOutput => '번역 결과를 확인하지 못했어요. 다시 시도해 주세요.',
        LLMErrorKind.refused => '현재 엔진에서는 이 해설을 제공할 수 없어요.',
        LLMErrorKind.unavailable => detail ?? '사용할 수 없어요.',
      };

  bool get isRetryable => (kind == LLMErrorKind.rateLimited && !isDailyLimit) || kind == LLMErrorKind.server;

  @override
  String toString() => 'LLMError($kind, $status, $detail)';
}

/// Retry with exponential backoff, up to 3 attempts (ONRQ-10).
Future<T> withBackoff<T>(Future<T> Function() op, {int attempts = 3, double baseDelay = 0.5}) async {
  LLMError? last;
  for (var attempt = 0; attempt < attempts; attempt++) {
    try {
      return await op();
    } on LLMError catch (e) {
      if (!e.isRetryable) rethrow;
      last = e;
      if (attempt < attempts - 1) {
        await Future.delayed(Duration(milliseconds: (baseDelay * pow(2, attempt) * 1000).round()));
      }
    }
  }
  throw last ?? LLMError.network;
}

/// Prompt templates. Versioned: translations and explanations are keyed by prompt version,
/// so changing a prompt never overwrites earlier results (A.III data model).
class Prompts {
  /// p2 adds the reading ("r") of each translated line; p3 softens profanity; p4 keeps "t" (meaning)
  /// and "r" (sound) apart and stops copying lines in other scripts.
  static const version = 'p4';

  /// Explanations have their own version: p5 gives each expression its note and example, and drops
  /// the line's structure, usage and example; p7 gives each a level.
  static const explanationVersion = 'p7';

  /// Why a quiz answer was wrong (Jun 1/2): one sentence on the answer, one on what was picked instead.
  static String quizWhySystem(Language target) => '''You are a kind tutor in a quiz made from song lyrics. The learner, whose language is ${target.englishName}, picked a wrong answer. Explain it in ${target.englishName}${target.code == 'ko' ? ", in the friendly 해요 style" : ""}.
- "right": one short sentence, why the correct answer fits this line. Point to the words of the line that show it.
- "wrong": one short sentence, what the picked one means and why it does not fit here.
Use easy words and no grammar terms. Do not greet, praise or scold. Do not repeat the question. Explain the words as they are used in this line. If the correct answer is only the word's basic meaning and the line uses it in another way, say so and give the meaning it has here.
Respond only with JSON: {"right":"...","wrong":"..."}''';

  static String quizWhyUser({required String line, String? translation, required String asked, required String answer, required String picked, String? pickedOf}) => [
        'Line: $line',
        if (translation != null && translation.isNotEmpty) 'Translation: $translation',
        'Question: $asked',
        'Correct answer: $answer',
        'Picked: $picked${pickedOf == null || pickedOf == picked ? '' : ' (the meaning of "$pickedOf", another word of the song)'}',
      ].join('\n');

  /// The script a reader of [target] uses to read how a foreign line sounds (발음).
  static String readingScript(Language target) => switch (target.code) {
        'ko' => 'Hangul letters that spell the sound (발음)',
        'ja' => 'Katakana',
        'zh' => 'Pinyin with tone marks for Chinese lines, otherwise Latin letters',
        _ => 'Latin letters (romanization)',
      };

  static String translationSystem(Language target) => '''You translate song lyrics for language learners.
Translate each numbered line into natural, idiomatic ${target.englishName} (${target.code}).
Rules:
- Keep the meaning, tone and register of the song; prefer natural phrasing over literal word order.
- Use the surrounding lines as context for pronouns, tense and slang.
- Return exactly one entry per input index. Never merge or split lines.
- "t" is always the MEANING of the line written in ${target.englishName}. Never put a transcription of the sound in "t".
- Use "copy": true only when the line's words are already ${target.englishName}. A line in any other language or script (Japanese, Chinese, English…) must be translated, even when it is short.
- For every translated line also give "r": how the ORIGINAL line sounds when sung, written in ${readingScript(target)}. "r" is the sound only, never the meaning. Leave "r" out when the original is already written in that script.
${target.code == 'ko' ? '- Example for the Japanese line 君の名前を呼んだ: {"i":0,"t":"너의 이름을 불렀어","r":"키미노 나마에오 욘다"}\n' : ''}- Profanity, slurs and crude sexual words: keep what the line means and how strong the feeling is, but write it in milder words a general audience can read (e.g. "fucking" used as an intensifier → "really"; a slur → a neutral word for the person). Never use asterisks or blanks; never leave a line untranslated because of its words.
Respond only with JSON: {"lines":[{"i":0,"t":"...","r":"..."},{"i":1,"copy":true}]}''';

  /// With [whole], [lines] are a part of that song, which is given to be read only.
  static String translationUser(List<LyricLine> lines, {List<LyricLine>? whole}) => [
        if (whole != null) 'The whole song, for context only:\n${whole.map((l) => l.text).join('\n')}\n\nTranslate only these lines:',
        for (final l in lines) '${l.index}\t${l.text}',
      ].join('\n');

  /// One line asked for again (Jun 1/2): the whole song to read, how the lines around it were put so that the tone
  /// stays, and the translations the reader has turned down.
  static String retranslationUser(LyricLine line, List<LyricLine> lines, {Map<int, String> translations = const {}, List<String> turnedDown = const [], String? song}) {
    final around = [
      for (final l in context(line, lines))
        if (l.index != line.index && translations[l.index] != null) '${l.text} = ${translations[l.index]}',
    ];
    return [
      if (song != null) 'Song: $song',
      'The whole song, for context only. The line to translate is marked with >:\n${[for (final l in lines) if (l.text.isNotEmpty) '${l.index == line.index ? '> ' : '  '}${l.text}'].join('\n')}',
      if (around.isNotEmpty) 'How the lines around it are translated (keep the same speaker, tone and politeness):\n${around.join('\n')}',
      if (turnedDown.isNotEmpty)
        'The reader was not happy with this translation of the line. Read the lines around it again, look for what it got wrong or put awkwardly, and write a better one that is not the same:\n${turnedDown.map((t) => '- $t').join('\n')}',
      'Translate only this line:\n${line.index}\t${line.text}',
    ].join('\n\n');
  }

  /// [line] is the lyric, when known: small models keep to its language better when it is named.
  static String explanationSystem(Language target, {String line = '', bool hidden = true}) =>
      '''You are a language-learning AI that helps a learner whose native language is ${target.englishName} understand one line of song lyrics. You pick the expressions a dictionary alone would not explain${hidden ? ', and the hidden meaning a translation would miss' : ''}.

LANGUAGE
- Write "meaning", "note" and "exampleMeaning" in ${target.englishName}, whatever language the lyric is in: an English lyric is still explained in ${target.englishName}.
- "phrase" and "example" stay in the lyric's language.
- never pick an expression that is already in ${target.englishName}. In a line that mixes languages, pick only from the other one.

EXPRESSIONS: 0 to 3, the most worth learning first. Fewer is better than filler.
- Prefer slang, idioms, phrasal verbs and set phrases whose words alone do not give the meaning, however common (I ran into you → ran into).
- A single word only when its meaning here is far from its usual one.
- Leave out grammar, ordinary words and what is easily understood from the context. A plain line (We walked home in the rain, 학교에 갔다가 집에 왔어) gives an empty list.
- Shortened and coined words (얼죽아, idk): read them from the context. When the meaning is uncertain, do not pick them.
Fields:
- "phrase": exactly as in the line, in the same form (picks up, not pick up), as short as it can be.
- "full": only for a shortened word, its whole form (얼죽아 → 얼어 죽어도 아이스 아메리카노).
- "meaning": one word or one very short phrase that could stand in its place here, never two, no brackets. Keep who does what to whom.
- "note": a single short, easy sentence on its nuance or when people say it, without repeating "meaning"${target.code == 'ko' ? ', in the friendly 해요 style (써요, 말해요)' : ''}. Say when it is slang. When it is profane or a slur, say so and give a milder word.
- "example": a new, short, natural everyday sentence in the lyric's language, with the expression in the same meaning in square brackets, once. Its form may change to fit the sentence${target.code == 'ko' ? '' : ' (솔직해져 → 나한테는 [솔직하게] 말해 줘)'}. Do not reuse the lyric. For profanity and slurs, use the milder word.
- "exampleMeaning": its natural translation, without brackets.
- "level": how hard this meaning is to understand, one whole number from 1 to 30. 1-5 first words (good night), 6-10 beginners' phrases (wake up), 11-15 everyday phrases everyone knows (figure out, hang out), 16-21 most slang, and idioms intermediate learners miss (throw shade, read the room), 22-27 new slang or slang only some use, rare idioms (spill the tea, rizz), 28-30 hardly ever met. Slang is never below 16. Use the whole range: weigh each one on its own, do not repeat a favourite number.

${hidden ? _hiddenRules(target) : ''}Respond only with JSON:
{"expressions":[{"phrase":"...","level":<1-30, always>,"full":"<whole form of a shortened word, else leave out>","meaning":"<${target.englishName}>","note":"<${target.englishName}>","example":"<whole sentence in ${_scriptLanguage(line) ?? "the lyric's language"}, with the expression in [ ]>","exampleMeaning":"<that sentence in ${target.englishName}>"}]${hidden ? ',"hidden":null or {"kind":"punchline" or "context","quote":"...","text":"<${target.englishName}>"}' : ''}}''';

  static String _hiddenRules(Language target) =>
      '''HIDDEN MEANING: "hidden" is what a learner would still not get after reading a good translation. It is null for most lines. Only these count:
- "punchline": wordplay, one word or sound with two meanings at once. Explain both and what joins them.
- "context", one of two:
  a reference to something outside the song: a real person, place, brand, event, film, book, saying or custom. Explain what it is and what it means here.
  a line whose translation is clear word by word but leaves the listener asking "so what does that mean?", because a step is left out. Use the lines around it, fill in the step and say plainly what happened or what the singer means (My pillow is mascara → she cried all night and her makeup came off on it).
When a brand or name is used that way, do both: what it is, then what the whole line tells.
Test: if your text would only say the translation again, say what the singer feels, or comment on the style, it is null. I feel like nobody hears me, We fight and you won't listen, You are my sunshine: null. What an idiom or slang means belongs in "expressions", not here. Only what the words and the lines around them support, else null.
- "quote": the shortest words of the marked line that carry it, copied exactly.
- "text": one or two easy sentences in ${target.englishName}${target.code == 'ko' ? ', in the friendly 해요 style' : ''}. Put a sexual second meaning mildly.

''';

  /// The language a line's letters give away; null for Latin letters.
  static String? _scriptLanguage(String text) => RegExp('[가-힣]').hasMatch(text)
      ? 'Korean'
      : RegExp('[぀-ヿ]').hasMatch(text)
          ? 'Japanese'
          : RegExp('[㐀-鿿]').hasMatch(text)
              ? 'Chinese'
              : null;

  static String explanationUser(LyricLine line, List<LyricLine> context, [Language? target, String? song]) {
    final ctx = context.map((l) => (l.index == line.index ? '> ' : '  ') + l.text).join('\n');
    final answerIn = target == null ? '' : '\n\nEach "example" is a sentence in ${_scriptLanguage(line.text) ?? 'the language of that line'}, not in ${target.englishName}. Answer in ${target.englishName}.';
    return '${song == null ? '' : 'Song: $song\n\n'}Stanza:\n$ctx\n\nExplain the line marked with >:\n${line.text}$answerIn';
  }

  /// An explanation kept from before (QA #143) written in another language than [target]'s
  /// script, e.g. an English line explained in English for a Korean reader: asked for again.
  static bool explanationInOtherLanguage(Explanation e, String target, {String line = ''}) {
    // A Korean (Japanese, Chinese) line explained to a reader of a Latin-script language through
    // its English words only (QA #143: "미쳐 난 flipping 마치 fried eggs" → "flipping").
    final asian = RegExp('[぀-ヿ㐀-鿿가-힣]');
    if (!const {'ko', 'ja', 'zh'}.contains(target) && asian.hasMatch(line) && e.expressions.isNotEmpty &&
        e.expressions.every((x) => !asian.hasMatch(x.phrase))) {
      return true;
    }
    final script = switch (target) {
      'ko' => RegExp('[가-힣]'),
      'ja' => RegExp('[぀-ヿ一-鿿]'),
      'zh' => RegExp('[一-鿿]'),
      _ => null,
    };
    if (script == null) return false;
    final text = [for (final x in e.expressions) '${x.meaning} ${x.note}'].join(' ');
    return text.trim().isNotEmpty && !script.hasMatch(text);
  }

  /// Stanza-sized context window around a line (RQ-7).
  static List<LyricLine> context(LyricLine line, List<LyricLine> lines, {int radius = 3}) {
    final lo = max(0, line.index - radius);
    final hi = min(lines.length - 1, line.index + radius);
    if (lo > hi) return [line];
    return lines.sublist(lo, hi + 1);
  }
}

/// Picks complete line entries out of a translation response while it is still being generated, so
/// each line can be shown as soon as the model has written it.
class StreamingLineParser {
  final Set<int> wanted;
  final _text = StringBuffer();
  int _pos = 0;
  final _seen = <int>{};
  static final _entryStart = RegExp(r'\{\s*"(i|t|r|copy)"\s*:');

  StreamingLineParser(this.wanted);

  /// Adds a piece of model text; returns the entries completed by it. Failed entries are left for
  /// the final validation and retry.
  List<LineResult> feed(String piece) {
    _text.write(piece);
    final s = _text.toString();
    final out = <LineResult>[];
    while (true) {
      final m = _entryStart.firstMatch(s.substring(_pos));
      if (m == null) break;
      final start = _pos + m.start;
      final end = _closing(s, start);
      if (end < 0) break; // the entry is not finished yet
      _pos = end + 1;
      try {
        final e = jsonDecode(s.substring(start, end + 1));
        if (e is! Map || e['i'] is! num) continue;
        final i = (e['i'] as num).toInt();
        if (!wanted.contains(i) || !_seen.add(i)) continue;
        final r = OutputValidator.entryResult(i, e);
        if (r is Failed) {
          _seen.remove(i);
        } else {
          out.add(r);
        }
      } catch (_) {}
    }
    return out;
  }

  String get text => _text.toString();

  /// Index of the brace closing the object that starts at [start], or -1. Braces inside strings
  /// (and escaped quotes) are ignored.
  static int _closing(String s, int start) {
    var depth = 0;
    var inString = false;
    for (var k = start; k < s.length; k++) {
      final c = s[k];
      if (inString) {
        if (c == '\\') {
          k++;
        } else if (c == '"') {
          inString = false;
        }
      } else if (c == '"') {
        inString = true;
      } else if (c == '{') {
        depth++;
      } else if (c == '}') {
        depth--;
        if (depth == 0) return k;
      }
    }
    return -1;
  }
}

/// Decoding and validation of model output (ONRQ-12).
class OutputValidator {
  /// Extracts the first JSON object from model text (models sometimes wrap it in prose or fences).
  static String? extractJSON(String text) {
    final start = text.indexOf('{');
    final end = text.lastIndexOf('}');
    if (start < 0 || end < 0 || start >= end) return null;
    return text.substring(start, end + 1);
  }

  /// Maps raw model output to per-line results. Every input index is accounted for:
  /// missing, empty, or repeated-garbage lines become failed so they can be retried (LOS-2).
  static List<LineResult> translationResults(String text, List<LyricLine> lines) {
    final byIndex = <int, Map>{};
    final json = extractJSON(text);
    if (json != null) {
      try {
        final payload = jsonDecode(json);
        for (final e in (payload['lines'] as List)) {
          final i = (e['i'] as num).toInt();
          byIndex.putIfAbsent(i, () => e as Map);
        }
      } catch (_) {}
    }
    return lines.map<LineResult>((line) {
      final entry = byIndex[line.index];
      if (entry == null) return Failed(line.index, 'missing');
      return entryResult(line.index, entry);
    }).toList();
  }

  /// One `{"i":…,"t":…}` / `{"i":…,"copy":true}` entry → result, with the same checks for whole and
  /// streamed output.
  static LineResult entryResult(int index, Map entry) {
    if (entry['copy'] == true) return Copied(index);
    final t = '${entry['t'] ?? ''}'.trim();
    if (t.isEmpty) return Failed(index, 'empty');
    if (isDegenerate(t)) return Failed(index, 'repetition');
    final r = '${entry['r'] ?? ''}'.trim();
    // A bad reading never fails the line; it is just left out.
    return Translated(index, t, reading: r.isEmpty || isDegenerate(r) ? null : r);
  }

  /// Whether an example is in the lyric's language and its translation in the reader's, as far as
  /// the scripts tell. Small models sometimes swap them ("오늘 [lowkey] 피곤해"), or write their
  /// second thoughts into the example; then the expression is not marked exactly once.
  static bool exampleFits(Expression x, String target) {
    if (x.exampleBlank == null || x.example.length > 160 || x.example.contains('->')) return false;
    final asian = RegExp('[぀-ヿ㐀-鿿가-힣]');
    final script = switch (target) {
      'ko' => RegExp('[가-힣]'),
      'ja' => RegExp('[぀-ヿ]'),
      'zh' => RegExp('[㐀-鿿]'),
      _ => null,
    };
    if (script == null) {
      // An English word or two is normal in a Korean sentence, but not "[밀당은 그만해] and just talk".
      return !asian.hasMatch(x.phrase) ||
          (asian.hasMatch(x.example) && RegExp('[A-Za-z]+').allMatches(x.example).length < 3 && !asian.hasMatch(x.exampleTranslation));
    }
    return script.hasMatch(x.exampleTranslation) && (script.hasMatch(x.phrase) || !script.hasMatch(x.example));
  }

  /// With [target], an example that does not fit ([exampleFits]) is left out; the expression stays.
  /// With [context], so is a hidden meaning whose quoted words are not in the lyric: made up.
  static Explanation explanation(String text, {String? target, List<LyricLine>? context, String line = ''}) {
    final json = extractJSON(text);
    if (json == null) throw const LLMError(LLMErrorKind.malformedOutput, detail: 'no JSON');
    Explanation e;
    try {
      final m = jsonDecode(json) as Map;
      // A line with only a hidden meaning may come without the list.
      final picks = (m['expressions'] ?? (m['hidden'] is Map ? const [] : null)) as List;
      e = Explanation.fromJson(Map<String, dynamic>.from(m));
      // An empty list is an answer (nothing worth learning); a list of unusable entries is not.
      if (picks.isNotEmpty && e.expressions.isEmpty) throw const FormatException();
      if (target != null) {
        e = Explanation(expressions: [
          for (final x in e.expressions)
            // The English words of a Korean line are no news to an English reader ("kickin' in").
            if (target != 'en' || !_asian.hasMatch(line) || _asian.hasMatch(x.phrase))
              exampleFits(x, target) ? x : Expression(phrase: x.phrase, full: x.full, meaning: x.meaning, note: x.note, level: x.level),
        ], hidden: e.hidden);
      }
      if (e.hidden case final h?
          when (context != null && !_quoted(h.quote, context)) || (target != null && !_readable(h.text, target))) {
        e = Explanation(expressions: e.expressions);
      }
    } catch (_) {
      throw const LLMError(LLMErrorKind.malformedOutput, detail: 'schema');
    }
    return e;
  }

  static final _asian = RegExp('[぀-ヿ㐀-鿿가-힣]');

  static bool _quoted(String quote, List<LyricLine> context) {
    String plain(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
    final q = plain(quote);
    return q.isNotEmpty && plain(context.map((l) => l.text).join()).contains(q);
  }

  /// Whether a text is in the script of [target], as far as that tells.
  static bool _readable(String text, String target) => switch (target) {
        'ko' => RegExp('[가-힣]').hasMatch(text),
        'ja' => RegExp('[぀-ヿ]').hasMatch(text),
        'zh' => RegExp('[㐀-鿿]').hasMatch(text),
        _ => RegExp('[A-Za-z]{2}').hasMatch(text),
      };

  /// Detects runaway repetition such as "la la la la la la la la" produced by small models.
  static bool isDegenerate(String s) {
    final words = s.split(' ').where((w) => w.isNotEmpty).toList();
    if (words.length < 8) return false;
    return words.toSet().length * 4 < words.length;
  }
}

/// Cheap script-based guess used by the demo engine and on-device language detection (RQ-15).
class LanguageGuess {
  static final _letter = RegExp(r'\p{L}', unicode: true);

  static const _englishWords = {
    'i', 'you', 'me', 'my', 'your', 'we', 'our', 'it', 'the', 'a', 'and', 'to', 'of', 'in', 'on', 'is', 'are',
    'am', "i'm", "it's", "don't", 'with', 'for', 'all', 'that', 'this', 'just', 'so', 'no', 'not', 'be', 'do',
    'get', 'got', 'can', 'what', 'when', 'love', 'baby', 'yeah', 'oh', 'like', 'up', 'out', 'go', 'know',
  };

  /// The whole line is already in [code], so no engine needs to see it: Korean with no other
  /// letters, or English with no other letters and at least one common English word (a French or
  /// Spanish line is plain ASCII too). A line with a little of another language, and every other
  /// target language, goes to the model, which decides.
  static bool isWhollyIn(String text, String code) {
    final letters = text.runes.where((r) => _letter.hasMatch(String.fromCharCode(r))).toList();
    if (letters.isEmpty) return false;
    switch (code) {
      case 'ko':
        return letters.every((r) => r >= 0xAC00 && r <= 0xD7A3);
      case 'en':
        if (!letters.every((r) => r < 128)) return false;
        final words = RegExp(r"[a-z']+").allMatches(text.toLowerCase().replaceAll('’', "'")).map((m) => m[0]!);
        return words.any(_englishWords.contains);
      default:
        return false;
    }
  }

  static bool isLikely(String text, String code) {
    final letters = text.runes.where((r) => _letter.hasMatch(String.fromCharCode(r))).toList();
    if (letters.isEmpty) return true;
    final hangul = letters.where((r) => (r >= 0xAC00 && r <= 0xD7A3) || (r >= 0x1100 && r <= 0x11FF)).length;
    final latin = letters.where((r) => r < 128).length;
    final kana = letters.where((r) => r >= 0x3040 && r <= 0x30FF).length;
    final han = letters.where((r) => r >= 0x4E00 && r <= 0x9FFF).length;
    return switch (code) {
      'ko' => hangul / letters.length > 0.5,
      'en' => latin / letters.length > 0.9,
      'ja' => kana / letters.length > 0.2,
      'zh' => kana == 0 && han / letters.length > 0.5,
      _ => false, // German, French…: the model decides whether a line is already translated
    };
  }

  static const _stopwords = {
    'en': {'the', 'and', 'you', 'i', 'is', 'are', 'to', 'of', 'in', 'my', 'me', 'it', 'that', 'your', 'on', 'for', 'with', 'be', 'all', 'love'},
    'de': {'der', 'die', 'das', 'und', 'ist', 'nicht', 'ich', 'du', 'wir', 'ein', 'eine', 'mit', 'mich', 'dich', 'auf', 'zu', 'es', 'sie', 'mein', 'dein'},
    'fr': {'le', 'la', 'les', 'et', 'est', 'je', 'tu', 'nous', 'vous', 'pas', 'une', 'des', 'que', 'qui', 'mon', 'ma', 'dans', 'pour', 'avec', 'moi'},
    'tr': {'bir', 've', 'bu', 'ben', 'sen', 'beni', 'seni', 'bana', 'sana', 'benim', 'senin', 'için', 'gibi', 'çok', 'değil', 'kadar', 'var', 'yok', 'ama', 'aşk'},
    'es': {'el', 'los', 'las', 'y', 'es', 'yo', 'tú', 'que', 'no', 'una', 'con', 'mi', 'por', 'para', 'pero', 'como', 'te', 'se', 'lo', 'amor'},
  };

  /// Main language of a whole song, or null when mixed or unsure. Scripts decide for Korean,
  /// Japanese and Chinese; common words decide between English, German, French, Turkish and Spanish.
  /// Used to skip translating a song that is already in the target language.
  static String? songLanguage(Iterable<String> lines, {double share = 0.7}) {
    final text = lines.join('\n');
    final letters = text.runes.where((r) => _letter.hasMatch(String.fromCharCode(r))).toList();
    if (letters.length < 20) return null;
    int count(bool Function(int) f) => letters.where(f).length;
    final n = letters.length;
    final hangul = count((r) => r >= 0xAC00 && r <= 0xD7A3) / n;
    final kana = count((r) => r >= 0x3040 && r <= 0x30FF) / n;
    final han = count((r) => r >= 0x4E00 && r <= 0x9FFF) / n;
    final latin = count((r) => r < 0x250) / n;
    if (hangul >= share) return 'ko';
    if (kana >= 0.15 && kana + han >= share) return 'ja';
    if (han >= share && kana == 0) return 'zh';
    if (latin < share + 0.2) return null;
    final words = RegExp(r"[\p{L}']+", unicode: true).allMatches(text.toLowerCase()).map((m) => m[0]!).toList();
    if (words.length < 8) return null;
    final hits = {for (final e in _stopwords.entries) e.key: words.where(e.value.contains).length};
    final ranked = hits.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final best = ranked.first, second = ranked[1];
    // Clearly ahead of the next language, and frequent enough to be the song's language.
    if (best.value >= words.length * 0.12 && best.value >= second.value * 2) return best.key;
    return null;
  }

  /// Best-effort BCP-47 code for a line, or null when unsure.
  static String? detect(String text) {
    final letters = text.runes.where((r) => _letter.hasMatch(String.fromCharCode(r))).toList();
    if (letters.length < 3) return null;
    int count(bool Function(int) f) => letters.where(f).length;
    final n = letters.length;
    if (count((r) => r >= 0xAC00 && r <= 0xD7A3) / n >= 0.5) return 'ko';
    if (count((r) => (r >= 0x3040 && r <= 0x30FF)) / n >= 0.2) return 'ja';
    if (count((r) => r >= 0x4E00 && r <= 0x9FFF) / n >= 0.5) return 'zh';
    if (count((r) => r < 128) / n >= 0.9) return RegExp(r'[ñ¿¡]').hasMatch(text) ? 'es' : 'en';
    return null;
  }
}

// ─────────────────────────────── Demo engine ───────────────────────────────

/// Deterministic stand-in engine. It lets the full add → translate → study loop run before
/// spike S1 picks the real on-device engine (llama.cpp vs. platform models, Win-AGRE-4).
/// An engine that cannot run yet (for example the on-device model is not downloaded). Every request
/// fails with [reason] instead of producing placeholder text.
class UnavailableEngine implements TranslationEngine {
  @override
  final EngineKind kind;
  final String reason;
  const UnavailableEngine(this.kind, this.reason);

  @override
  String get id => '${kind.name}:unavailable';
  @override
  bool get isAvailable => false;
  @override
  Stream<LineResult> translateSong(List<LyricLine> lines, Language target) => Stream.error(LLMError(LLMErrorKind.unavailable, detail: reason));
  @override
  Future<Explanation> explain(LyricLine line, List<LyricLine> context, Language target, {String? song}) async =>
      throw LLMError(LLMErrorKind.unavailable, detail: reason);
}

/// Test double with canned output. Not used by the app.
class DemoEngine implements TranslationEngine {
  /// Simulated per-line latency so progress UI (FG-04) can be exercised.
  final Duration lineDelay;
  final Map<String, String> glossary;

  const DemoEngine({this.lineDelay = const Duration(milliseconds: 150), this.glossary = sampleGlossary});

  @override
  String get id => 'demo@${Prompts.version}';
  @override
  bool get isAvailable => true;
  @override
  EngineKind get kind => EngineKind.onDevice;

  @override
  Stream<LineResult> translateSong(List<LyricLine> lines, Language target) async* {
    for (final line in lines) {
      if (lineDelay > Duration.zero) await Future.delayed(lineDelay);
      if (LanguageGuess.isLikely(line.text, target.code)) {
        yield Copied(line.index);
      } else if (glossary[line.text] case final known?) {
        yield Translated(line.index, known);
      } else {
        yield Translated(line.index, '(${target.nativeName}) ${line.text}');
      }
    }
  }

  @override
  Future<Explanation> explain(LyricLine line, List<LyricLine> context, Language target, {String? song}) async {
    if (lineDelay > Duration.zero) await Future.delayed(lineDelay * 4);
    final words = line.text.split(' ').where((w) => w.isNotEmpty).toList();
    final phrase = words.take(min(3, words.length)).join(' ');
    return Explanation(
      expressions: [
        Expression(
          phrase: phrase,
          meaning: '‘$phrase’의 뜻 (데모 엔진)',
          note: '어떤 상황에서 쓰는 표현인지 설명합니다.',
          markedExample: 'Example sentence using [$phrase].',
          exampleTranslation: '예문의 해석입니다.',
        ),
      ],
    );
  }

  /// Matches the bundled demo song in `DemoContent` (original text written for this prototype).
  static const sampleGlossary = {
    "Wake up, the city's humming low": '일어나, 도시가 낮게 웅웅거려',
    "I've been running on empty since the summer show": '여름 공연 이후로 난 계속 바닥난 채로 달려왔어',
    'But you said take it easy, let it go': '근데 넌 말했지, 편하게 생각해, 그냥 흘려보내',
    "So I'm calling it a day-off, nowhere to go": '그래서 오늘은 쉬는 날로 할래, 갈 데도 없이',
  };
}

// ─────────────────────────────── Cloud engines ───────────────────────────────

/// Shared shape of the BYOK engines: one request per song, never one per line (SIR-9).
abstract class CloudChatEngine implements TranslationEngine {
  final String apiKey;
  final String model;
  final http.Client client;

  CloudChatEngine(this.apiKey, this.model, http.Client? client) : client = client ?? http.Client();

  Future<String> complete({required String system, required String user, required int maxTokens});

  @override
  bool get isAvailable => apiKey.isNotEmpty;

  Future<http.Response> post(Uri url, Map<String, String> headers, Map<String, dynamic> body) async {
    try {
      return await client.post(url, headers: headers, body: jsonEncode(body)).timeout(const Duration(seconds: 90));
    } catch (_) {
      throw LLMError.network;
    }
  }

  /// The model's text as it is generated. Engines without streaming deliver it in one piece.
  Stream<String> completeStream({required String system, required String user, required int maxTokens}) async* {
    yield await complete(system: system, user: user, maxTokens: maxTokens);
  }

  /// POST with server-sent events. [delta] reads the text of one event; [whole] reads a plain JSON
  /// body, for gateways that ignore `stream: true`.
  Stream<String> postStream(Uri url, Map<String, String> headers, Map<String, dynamic> body,
      {required String? Function(Map event) delta, required String Function(String body) whole}) async* {
    final req = http.Request('POST', url)
      ..headers.addAll(headers)
      ..body = jsonEncode(body);
    http.StreamedResponse r;
    try {
      r = await client.send(req).timeout(const Duration(seconds: 30));
    } catch (_) {
      throw LLMError.network;
    }
    if (r.statusCode < 200 || r.statusCode >= 300) {
      ClaudeEngine.check(r.statusCode, await r.stream.bytesToString());
    }
    if (!(r.headers['content-type'] ?? '').contains('event-stream')) {
      yield whole(await r.stream.bytesToString());
      return;
    }
    try {
      await for (final line in r.stream.transform(utf8.decoder).transform(const LineSplitter()).timeout(const Duration(seconds: 60))) {
        if (!line.startsWith('data:')) continue;
        final data = line.substring(5).trim();
        if (data == '[DONE]') break;
        try {
          final t = delta(jsonDecode(data) as Map);
          if (t != null && t.isNotEmpty) yield t;
        } on LLMError {
          rethrow;
        } catch (_) {}
      }
    } on LLMError {
      rethrow;
    } catch (_) {
      throw LLMError.network;
    }
  }

  /// Lines are handed on as soon as the model has written them (streamed responses), so the song
  /// fills in line by line. Lines the stream did not deliver are validated from the full text and
  /// retried individually, as before.
  ///
  /// A long song goes in [parts], one after the other, each with the whole song to read: asked for a hundred lines
  /// of rap at once a light model gets more of them wrong (11 of 102, in parts 3 to 5; 2027-01-02).
  @override
  Stream<LineResult> translateSong(List<LyricLine> lines, Language target) async* {
    final toTranslate = lines.where((l) => l.text.isNotEmpty).toList();
    final all = parts(toTranslate);
    // A part that can't be had ends the job: what has arrived is kept, and the rest is asked for again later.
    for (final part in all) {
      yield* _translatePart(part, lines, target, whole: all.length > 1 ? toTranslate : null);
    }
  }

  /// A song of up to this many lines and characters is asked for at once.
  static const _wholeLines = 50, _wholeChars = 2500;
  static const _partLines = 30, _partChars = 1400;

  /// [lines] as they are asked for: all at once, or in parts of about the same size.
  static List<List<LyricLine>> parts(List<LyricLine> lines) {
    final chars = lines.fold(0, (n, l) => n + l.text.length);
    if (lines.length <= _wholeLines && chars <= _wholeChars) return [lines];
    final n = max((lines.length / _partLines).ceil(), (chars / _partChars).ceil());
    final out = [<LyricLine>[]];
    var so = 0;
    for (final l in lines) {
      // by what a line weighs, its letters and being a line at all
      if (out.length < n && out.last.isNotEmpty && so >= out.length * (chars + lines.length * 20) / n) out.add([]);
      out.last.add(l);
      so += l.text.length + 20;
    }
    return out;
  }

  Stream<LineResult> _translatePart(List<LyricLine> toTranslate, List<LyricLine> lines, Language target, {List<LyricLine>? whole}) async* {
    final parser = StreamingLineParser({for (final l in toTranslate) l.index});
    final delivered = <int>{};
    for (var attempt = 0;; attempt++) {
      try {
        await for (final piece in completeStream(
            system: Prompts.translationSystem(target), user: Prompts.translationUser(toTranslate, whole: whole), maxTokens: 4096)) {
          for (final r in parser.feed(piece)) {
            delivered.add(r.index);
            yield r;
          }
        }
        break;
      } on LLMError catch (e) {
        // Retry only while nothing has arrived; a partial answer is completed line by line below.
        if (delivered.isNotEmpty) break;
        if (!e.isRetryable || attempt >= 2) rethrow;
        await Future.delayed(Duration(milliseconds: (500 * pow(2, attempt)).round()));
      }
    }
    final rest = toTranslate.where((l) => !delivered.contains(l.index)).toList();
    if (rest.isEmpty) return;
    final results = OutputValidator.translationResults(parser.text, rest);

    // Failed lines are retried individually once with a stricter prompt (ONRQ-12).
    for (var pos = 0; pos < results.length; pos++) {
      final r = results[pos];
      if (r is! Failed) continue;
      final line = lines.firstWhere((l) => l.index == r.index);
      final ctx = Prompts.context(line, lines);
      try {
        final retry = await complete(
          system: '${Prompts.translationSystem(target)}\nReturn exactly one entry, for the index given.',
          user: '${Prompts.translationUser([line])}\n\nContext:\n${ctx.map((l) => l.text).join('\n')}',
          maxTokens: 512,
        );
        results[pos] = OutputValidator.translationResults(retry, [line]).first;
      } catch (_) {}
    }
    for (final r in results) {
      yield r;
    }
  }

  /// [line] once more, by what the song around it says, and unlike the [turnedDown] ones.
  Future<LineResult> retranslateLine(LyricLine line, List<LyricLine> lines, Language target,
      {Map<int, String> translations = const {}, List<String> turnedDown = const [], String? song}) async {
    Future<LineResult> ask() async => OutputValidator.translationResults(
        await withBackoff(() => complete(
            system: '${Prompts.translationSystem(target)}\nReturn exactly one entry, for the index given.',
            user: Prompts.retranslationUser(line, lines, translations: translations, turnedDown: turnedDown, song: song),
            maxTokens: 512)),
        [line]).first;
    final r = await ask();
    // one line in ten comes back without its index or its words
    return r is Translated ? r : await ask();
  }

  // Streaming is used for translations; explanations stay single requests.

  @override
  Future<Explanation> explain(LyricLine line, List<LyricLine> context, Language target, {String? song}) async {
    final system = Prompts.explanationSystem(target, line: line.text, hidden: kind != EngineKind.onDevice);
    final user = Prompts.explanationUser(line, context, target, song);
    final text = await withBackoff(() => complete(system: system, user: user, maxTokens: 1024));
    try {
      return OutputValidator.explanation(text, target: target.code, context: context, line: line.text);
    } on LLMError {
      // Invalid output is retried once, then surfaced as unavailable (RQ-11).
      final retry = await complete(system: '$system\nOutput valid JSON only.', user: user, maxTokens: 1024);
      return OutputValidator.explanation(retry, target: target.code, context: context, line: line.text);
    }
  }

  /// Why [answer] is right and [picked] is not, in a quiz question on [line].
  Future<QuizWhy> quizWhy(
      {required String line, String? translation, required String asked, required String answer, required String picked, String? pickedOf, required Language target}) async {
    final text = await withBackoff(() => complete(
        system: Prompts.quizWhySystem(target),
        user: Prompts.quizWhyUser(line: line, translation: translation, asked: asked, answer: answer, picked: picked, pickedOf: pickedOf),
        maxTokens: 400));
    return QuizWhy.parse(text);
  }

  /// Which meanings of a song's quiz are wrong in their lines.
  Future<QuizCheck> checkWords(List<CheckLine> lines, Language target) async {
    final (user, asked) = QuizCheck.user(lines);
    return QuizCheck.parse(await complete(system: QuizCheck.system(target), user: user, maxTokens: 800 + 32 * asked.length), asked);
  }

  /// One minimal request for "Verify key" (RQ-14).
  Future<void> verifyKey() => complete(system: 'Reply with OK.', user: 'ping', maxTokens: 5);
}

/// The AI's word on a wrong quiz answer.
class QuizWhy {
  final String right, wrong;
  const QuizWhy(this.right, this.wrong);

  factory QuizWhy.parse(String text) {
    const bad = LLMError(LLMErrorKind.malformedOutput, detail: 'why');
    final json = OutputValidator.extractJSON(text);
    if (json == null) throw bad;
    try {
      final m = jsonDecode(json) as Map;
      final right = '${m['right'] ?? ''}'.trim(), wrong = '${m['wrong'] ?? ''}'.trim();
      if (right.isEmpty && wrong.isEmpty) throw bad;
      return QuizWhy(right, wrong);
    } on FormatException {
      throw bad;
    } on TypeError {
      throw bad;
    }
  }
}

/// Claude Messages API adapter (SIR-9).
class ClaudeEngine extends CloudChatEngine {
  static const defaultModel = 'claude-haiku-5-5';
  static final endpoint = Uri.parse('https://api.anthropic.com/v1/messages');

  ClaudeEngine(String apiKey, {String model = defaultModel, http.Client? client}) : super(apiKey, model, client);

  @override
  String get id => 'claude:$model';
  @override
  EngineKind get kind => EngineKind.claude;

  @override
  Future<String> complete({required String system, required String user, required int maxTokens}) async {
    if (apiKey.isEmpty) throw LLMError.missingAPIKey;
    final r = await post(endpoint, {
      'x-api-key': apiKey,
      'anthropic-version': '2023-06-01',
      'content-type': 'application/json',
    }, {
      'model': model,
      'max_tokens': maxTokens,
      'system': system,
      'messages': [
        {'role': 'user', 'content': user},
      ],
    });
    check(r.statusCode, r.body);
    try {
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      if (j['stop_reason'] == 'refusal') throw LLMError.refused;
      return (j['content'] as List).map((b) => b['text']).whereType<String>().join();
    } on LLMError {
      rethrow;
    } catch (_) {
      throw const LLMError(LLMErrorKind.malformedOutput, detail: 'response');
    }
  }

  @override
  Stream<String> completeStream({required String system, required String user, required int maxTokens}) {
    if (apiKey.isEmpty) throw LLMError.missingAPIKey;
    return postStream(endpoint, {
      'x-api-key': apiKey,
      'anthropic-version': '2023-06-01',
      'content-type': 'application/json',
    }, {
      'model': model,
      'max_tokens': maxTokens,
      'system': system,
      'stream': true,
      'messages': [
        {'role': 'user', 'content': user},
      ],
    }, delta: (e) {
      if (e['type'] == 'message_delta' && (e['delta'] as Map?)?['stop_reason'] == 'refusal') throw LLMError.refused;
      if (e['type'] != 'content_block_delta') return null;
      final text = (e['delta'] as Map?)?['text'];
      return text is String ? text : null;
    }, whole: (body) {
      final j = jsonDecode(body) as Map;
      return (j['content'] as List).map((b) => b['text']).whereType<String>().join();
    });
  }

  static void check(int status, String body) {
    if (status >= 200 && status < 300) return;
    switch (status) {
      case 401 || 403:
        throw LLMError.invalidKey;
      case 400:
        if (body.contains('credit')) throw LLMError.outOfCredit;
        throw const LLMError(LLMErrorKind.malformedOutput, detail: 'bad request');
      case 429:
        throw LLMError.rateLimited;
      default:
        throw LLMError(LLMErrorKind.server, status: status);
    }
  }
}

/// Gemini API adapter (SIR-10). Same contract as Claude behind the same engine interface.
class GeminiEngine extends CloudChatEngine {
  /// Used only when the model list cannot be read. Google closes older models to new keys
  /// (2.5 Flash answers 404 "no longer available to new users"), so models normally come from the
  /// key's own model list.
  static const defaultModel = 'gemini-3.5-flash-lite';
  static const _api = 'https://generativelanguage.googleapis.com/v1beta';

  /// Models to try for each key, best first, and the one that last answered.
  static final _candidates = <String, List<String>>{};
  static final _working = <String, String>{};

  /// Models that just failed for a key, until when to skip them: a 404 (closed to this key) for a
  /// day, an overloaded or hanging model for a few minutes.
  static final _resting = <String, Map<String, DateTime>>{};
  static DateTime Function() now = DateTime.now;

  /// Pause before the second round when every model was busy.
  static Duration retryDelay = const Duration(milliseconds: 500);

  final String? _fixedModel;

  GeminiEngine(String apiKey, {String? model, http.Client? client})
      : _fixedModel = model,
        super(apiKey, model ?? defaultModel, client);

  /// The model in use: the one given, else the one that last answered for this key, else the best
  /// candidate, else [defaultModel].
  String get currentModel => _fixedModel ?? _working[apiKey] ?? _candidates[apiKey]?.firstOrNull ?? defaultModel;

  @override
  String get id => 'gemini:$currentModel';
  @override
  EngineKind get kind => EngineKind.gemini;

  Map<String, String> get _headers => {'x-goog-api-key': apiKey, 'content-type': 'application/json'};

  /// Stable Flash and Flash-Lite models from [names], best first: Flash-Lite before Flash (Flash
  /// models answer 503 or hang for most free keys, while Flash-Lite answers), then the higher
  /// version. Previews, experiments, aliases and special-purpose models (image, audio,
  /// live, TTS) are left out.
  static List<String> rankModels(Iterable<String> names) {
    final re = RegExp(r'^gemini-(\d+(?:\.\d+)?)-flash(-lite)?(?:-(\d{3}))?$');
    final found = <(double, int, int, String)>[];
    for (final n in names) {
      final m = re.firstMatch(n);
      if (m != null) found.add((double.parse(m.group(1)!), m.group(2) == null ? 0 : 1, m.group(3) == null ? 1 : 0, n));
    }
    found.sort((a, b) => a.$2 != b.$2 ? b.$2 - a.$2 : (a.$1 != b.$1 ? b.$1.compareTo(a.$1) : b.$3 - a.$3));
    return [for (final f in found) f.$4];
  }

  /// The first model [rankModels] would try (aliases only when nothing else fits).
  static String? pickModel(Iterable<String> names) {
    final ranked = rankModels(names);
    if (ranked.isNotEmpty) return ranked.first;
    return names.contains('gemini-flash-latest') ? 'gemini-flash-latest' : null;
  }

  /// Reads the models this key can use (no text is generated, so it costs nothing).
  /// Throws [LLMError.invalidKey] for a key Google does not accept.
  Future<List<String>> _models() async {
    final fixed = _fixedModel;
    if (fixed != null) return [fixed];
    final known = _candidates[apiKey];
    if (known != null) return known;
    if (apiKey.isEmpty) throw LLMError.missingAPIKey;
    final names = <String>[];
    String? page;
    for (var n = 0; n < 5; n++) {
      final http.Response r;
      try {
        r = await client
            .get(Uri.parse('$_api/models?pageSize=200${page == null ? '' : '&pageToken=$page'}'), headers: _headers)
            .timeout(const Duration(seconds: 20));
      } catch (_) {
        throw LLMError.network;
      }
      _check(r);
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      for (final m in (j['models'] as List? ?? const [])) {
        final methods = (m['supportedGenerationMethods'] as List?)?.cast<String>() ?? const [];
        if (methods.contains('generateContent')) names.add('${m['name']}'.replaceFirst('models/', ''));
      }
      page = j['nextPageToken'] as String?;
      if (page == null || page.isEmpty) break;
    }
    final ranked = rankModels(names);
    if (ranked.isEmpty) ranked.add(pickModel(names) ?? defaultModel);
    return _candidates[apiKey] = ranked;
  }

  /// Maps Gemini's error answers. 400 is a wrong key only when Google says so (API_KEY_INVALID);
  /// other 400s are bad requests, not the user's key.
  static void _check(http.Response r) {
    final s = r.statusCode;
    if (s >= 200 && s < 300) return;
    final body = utf8.decode(r.bodyBytes, allowMalformed: true);
    if (s == 401 || s == 403 || (s == 400 && body.contains('API_KEY_INVALID'))) throw LLMError.invalidKey;
    if (s == 429) throw rateLimit(body);
    throw LLMError(LLMErrorKind.server, status: s, detail: _message(body));
  }

  /// A 429 from Gemini: how long it asks to wait (RetryInfo "37s"), and whether the daily quota
  /// ran out ("…PerDay…" quota id), which no wait of a minute fixes.
  static LLMError rateLimit(String body) {
    final delay = RegExp(r'"retryDelay"\s*:\s*"(\d+(?:\.\d+)?)s"').firstMatch(body);
    final daily = RegExp(r'PerDay', caseSensitive: false).hasMatch(body);
    return LLMError(LLMErrorKind.rateLimited,
        status: 429,
        detail: daily ? LLMError.dailyLimit : null,
        retryAfter: delay == null ? null : Duration(milliseconds: (double.parse(delay.group(1)!) * 1000).round()));
  }

  static String? _message(String body) {
    try {
      return '${((jsonDecode(body) as Map)['error'] as Map)['message']}';
    } catch (_) {
      return null;
    }
  }

  /// Thinking models count their reasoning against maxOutputTokens, which left translations cut
  /// off mid-JSON. 2.x models switch thinking off with a zero budget; later models get a low
  /// thinking level and extra room.
  static Map<String, dynamic>? _thinking(String model) {
    if (model.startsWith('gemini-2.5-flash')) return {'thinkingBudget': 0};
    if (model.startsWith('gemini-2.')) return null;
    return {'thinkingLevel': 'low'};
  }

  /// A model that cannot answer now: closed to this key (404), overloaded (500, 503, 504) or
  /// too slow. The next model is tried.
  /// A rate limit (429) counts too: free quotas are per model, so another model may still answer.
  static bool _tryNext(LLMError e) =>
      e.kind == LLMErrorKind.network ||
      e.kind == LLMErrorKind.rateLimited ||
      (e.kind == LLMErrorKind.server && const {404, 500, 503, 504}.contains(e.status));

  void _rest(String model, LLMError e) {
    final d = e.status == 404 || e.isDailyLimit
        ? const Duration(days: 1)
        : e.kind == LLMErrorKind.rateLimited
            ? (e.retryAfter ?? const Duration(minutes: 1))
            : const Duration(minutes: 5);
    (_resting[apiKey] ??= {})[model] = now().add(d);
  }

  bool _isResting(String model) {
    final until = _resting[apiKey]?[model];
    return until != null && now().isBefore(until);
  }

  @override
  Future<void> verifyKey() async {
    _candidates.remove(apiKey);
    _working.remove(apiKey);
    _resting.remove(apiKey);
    await _models();
  }

  @override
  Future<String> complete({required String system, required String user, required int maxTokens}) async {
    if (apiKey.isEmpty) throw LLMError.missingAPIKey;
    final models = await _models();
    // An engine set to one model asks only that one.
    final working = _fixedModel == null ? _working[apiKey] : null;
    final all = [?working, ...models.where((m) => m != working)];
    LLMError? last;
    // When every model is busy, wait a moment and go round once more before giving up.
    for (var round = 0; round < 2; round++) {
      if (round > 0) {
        // Closed models and rate limits do not pass in half a second; the song job waits instead.
        if (last == null || last.status == 404 || last.kind == LLMErrorKind.rateLimited) break;
        await Future<void>.delayed(retryDelay);
      }
      // Resting models go last instead of being dropped, so a key with only busy models still tries.
      final order = [...all.where((m) => !_isResting(m)), ...all.where(_isResting)];
      for (final model in order) {
        try {
          final text = await _ask(model, system, user, maxTokens);
          if (_fixedModel == null) _working[apiKey] = model;
          return text;
        } on LLMError catch (e) {
          if (!_tryNext(e)) rethrow;
          // Report the most telling failure: a busy model (503) over one that is closed (404), and a
          // rate limit that passes (the shortest wait) over one that lasts the day.
          if (last == null || last.status == 404 || last.isDailyLimit || (e.kind == LLMErrorKind.rateLimited && last.kind == LLMErrorKind.rateLimited && (e.retryAfter ?? Duration.zero) < (last.retryAfter ?? Duration.zero))) {
            last = e;
          }
          if (_fixedModel == null) _rest(model, e);
          if (_working[apiKey] == model) _working.remove(apiKey);
        }
      }
    }
    throw last ?? const LLMError(LLMErrorKind.server);
  }

  /// Explains Japanese lines. The newer 3.5 Flash-Lite writes their examples in the reader's language
  /// with the Japanese word dropped in ("그 노래가 [頭から離れない]요"); 3.1 Flash-Lite does not
  /// (tool/explain_check.dart). It sometimes hangs, so it gets [japaneseWait], then the usual models.
  static const japaneseModel = 'gemini-3.1-flash-lite';
  static Duration japaneseWait = const Duration(seconds: 8);

  @override
  Future<Explanation> explain(LyricLine line, List<LyricLine> context, Language target, {String? song}) async {
    if (_fixedModel == null && RegExp('[぀-ヿ]').hasMatch(line.text) && (await _models()).contains(japaneseModel)) {
      try {
        return await GeminiEngine(apiKey, model: japaneseModel, client: client).explain(line, context, target, song: song).timeout(japaneseWait);
      } on TimeoutException {
        // the usual models answer
      } on LLMError catch (e) {
        if (e.kind == LLMErrorKind.invalidKey || e.kind == LLMErrorKind.refused) rethrow;
      }
    }
    return super.explain(line, context, target, song: song);
  }

  /// 3.1 Flash-Lite finds the meaning in the line more often than the newer 3.5, which tends to take the
  /// dictionary's first (8 songs, 2027-01-02); then the usual models.
  @override
  Future<QuizCheck> checkWords(List<CheckLine> lines, Language target) async {
    if (_fixedModel == null && (await _models()).contains(japaneseModel)) {
      try {
        return await GeminiEngine(apiKey, model: japaneseModel, client: client).checkWords(lines, target).timeout(const Duration(seconds: 40));
      } on TimeoutException {
        // the usual models answer
      } on LLMError catch (e) {
        if (e.kind == LLMErrorKind.invalidKey || e.kind == LLMErrorKind.refused) rethrow;
      }
    }
    return super.checkWords(lines, target);
  }

  Future<String> _ask(String model, String system, String user, int maxTokens) async {
    var thinking = _thinking(model);
    for (var attempt = 0;; attempt++) {
      final http.Response r;
      try {
        r = await client
            .post(Uri.parse('$_api/models/$model:generateContent'),
                headers: _headers,
                body: jsonEncode({
                  'systemInstruction': {
                    'parts': [
                      {'text': system},
                    ],
                  },
                  'contents': [
                    {
                      'role': 'user',
                      'parts': [
                        {'text': user},
                      ],
                    },
                  ],
                  'generationConfig': {
                    // Room for reasoning unless thinking is switched off.
                    'maxOutputTokens': thinking != null && thinking['thinkingBudget'] == 0 ? maxTokens : maxTokens + 4096,
                    'responseMimeType': 'application/json',
                    'thinkingConfig': ?thinking,
                  },
                }))
            // A busy model can hang instead of answering 503; give up and try the next one.
            .timeout(const Duration(seconds: 40));
      } catch (_) {
        throw LLMError.network;
      }
      try {
        _check(r);
      } on LLMError catch (e) {
        if (e.status == 400 && thinking != null && attempt == 0) {
          // A model that does not take this thinking setting: ask again without it.
          thinking = null;
          continue;
        }
        rethrow;
      }
      try {
        final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
        final candidates = j['candidates'] as List?;
        if (candidates == null || candidates.isEmpty) {
          if (j['promptFeedback']?['blockReason'] != null) throw LLMError.refused;
          throw const LLMError(LLMErrorKind.malformedOutput, detail: 'no candidates');
        }
        final c = candidates.first as Map;
        if (c['finishReason'] == 'SAFETY' || c['finishReason'] == 'PROHIBITED_CONTENT') throw LLMError.refused;
        final parts = (c['content']?['parts'] as List?) ?? const [];
        // Thought summaries (thought: true) are not part of the answer.
        final text = parts.where((p) => p['thought'] != true).map((p) => p['text']).whereType<String>().join();
        if (text.isEmpty) throw LLMError(LLMErrorKind.malformedOutput, detail: 'empty (${c['finishReason']})');
        return text;
      } on LLMError {
        rethrow;
      } catch (_) {
        throw const LLMError(LLMErrorKind.malformedOutput, detail: 'response');
      }
    }
  }
}

/// Any OpenAI-compatible `/chat/completions` gateway (Baze, OpenRouter, OpenAI, …).
/// URL, key and model are entered by the user; nothing is pre-filled.
class GatewayEngine extends CloudChatEngine {
  final String baseURL;

  GatewayEngine(this.baseURL, String apiKey, String model, {http.Client? client}) : super(apiKey, model, client);

  @override
  String get id => 'gateway:$model';
  @override
  EngineKind get kind => EngineKind.gateway;
  @override
  bool get isAvailable => baseURL.isNotEmpty && apiKey.isNotEmpty && model.isNotEmpty;

  String get _base => baseURL.trim().replaceAll(RegExp(r'/+$'), '');

  @override
  Future<String> complete({required String system, required String user, required int maxTokens}) async {
    if (!isAvailable) throw LLMError.missingAPIKey;
    final r = await post(Uri.parse('$_base/chat/completions'), {
      'authorization': 'Bearer $apiKey',
      'content-type': 'application/json',
    }, {
      'model': model,
      'max_tokens': maxTokens,
      'temperature': 0,
      'messages': [
        {'role': 'system', 'content': system},
        {'role': 'user', 'content': user},
      ],
    });
    ClaudeEngine.check(r.statusCode, r.body);
    try {
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
      return '${(j['choices'] as List).first['message']['content'] ?? ''}';
    } catch (_) {
      throw const LLMError(LLMErrorKind.malformedOutput, detail: 'response');
    }
  }

  @override
  Stream<String> completeStream({required String system, required String user, required int maxTokens}) {
    if (!isAvailable) throw LLMError.missingAPIKey;
    return postStream(Uri.parse('$_base/chat/completions'), {
      'authorization': 'Bearer $apiKey',
      'content-type': 'application/json',
    }, {
      'model': model,
      'max_tokens': maxTokens,
      'temperature': 0,
      'stream': true,
      'messages': [
        {'role': 'system', 'content': system},
        {'role': 'user', 'content': user},
      ],
    }, delta: (e) {
      final choices = e['choices'] as List?;
      if (choices == null || choices.isEmpty) return null;
      return ((choices.first as Map)['delta'] as Map?)?['content'] as String?;
    }, whole: (body) => '${((jsonDecode(body) as Map)['choices'] as List).first['message']['content'] ?? ''}');
  }

  /// Chat models listed by the gateway's `/models` endpoint.
  static Future<List<String>> listModels(String baseURL, String apiKey, {http.Client? client}) async {
    final c = client ?? http.Client();
    http.Response r;
    try {
      r = await c
          .get(Uri.parse('${baseURL.trim().replaceAll(RegExp(r'/+$'), '')}/models'), headers: {'authorization': 'Bearer $apiKey'})
          .timeout(const Duration(seconds: 30));
    } catch (_) {
      throw LLMError.network;
    }
    ClaudeEngine.check(r.statusCode, r.body);
    final data = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['data'] as List;
    return [
      for (final m in data.cast<Map>())
        if ((m['type'] ?? 'llm') == 'llm' &&
            (m['endpoints'] == null || (m['endpoints'] as List).any((e) => '$e'.contains('chat/completions'))))
          '${m['id']}',
    ];
  }
}

/// The self-hosted Vinylo translation server (`POST /v1/translate`, API key `vyk_…`).
/// The server applies its own prompt, so lyrics go stanza by stanza as plain text and are
/// matched back line by line; a stanza whose line count changes is redone one line at a time.
class VinyloServerEngine implements TranslationEngine {
  final String baseURL;
  final String apiKey;
  final String? model;
  final http.Client client;

  VinyloServerEngine(this.baseURL, this.apiKey, {this.model, http.Client? client}) : client = client ?? http.Client();

  static const defaultURL = 'https://yuribinserver.tailf72010.ts.net:8448';

  String get _base => baseURL.trim().replaceAll(RegExp(r'/+$'), '');

  @override
  String get id => 'vinylo:${model ?? 'default'}';
  @override
  bool get isAvailable => baseURL.isNotEmpty && apiKey.isNotEmpty;
  @override
  EngineKind get kind => EngineKind.vinylo;

  Future<String> translate(String text, Language target) async {
    if (!isAvailable) throw LLMError.missingAPIKey;
    http.Response r;
    try {
      r = await client
          .post(Uri.parse('$_base/v1/translate'),
              headers: {'authorization': 'Bearer $apiKey', 'content-type': 'application/json'},
              body: jsonEncode({'text': text, 'target': target.code, if (model != null && model!.isNotEmpty) 'model': model}))
          .timeout(const Duration(seconds: 180));
    } catch (_) {
      throw LLMError.network;
    }
    ClaudeEngine.check(r.statusCode, r.body);
    try {
      return '${(jsonDecode(utf8.decode(r.bodyBytes)) as Map)['translation']}'.trim();
    } catch (_) {
      throw const LLMError(LLMErrorKind.malformedOutput, detail: 'response');
    }
  }

  @override
  Stream<LineResult> translateSong(List<LyricLine> lines, Language target) async* {
    final cache = <String, String>{};
    for (final stanza in stanzas(lines.where((l) => l.text.isNotEmpty).toList())) {
      final pending = stanza.where((l) => !LanguageGuess.isLikely(l.text, target.code)).toList();
      final missing = pending.map((l) => l.text).where((t) => !cache.containsKey(t)).toSet().toList();
      if (missing.isNotEmpty) {
        final out = (await withBackoff(() => translate(missing.join('\n'), target)))
            .split('\n')
            .map((t) => t.trim())
            .where((t) => t.isNotEmpty)
            .toList();
        if (out.length == missing.length) {
          for (var i = 0; i < out.length; i++) {
            cache[missing[i]] = out[i];
          }
        } else {
          for (final t in missing) {
            try {
              cache[t] = (await translate(t, target)).split('\n').first.trim();
            } catch (_) {}
          }
        }
      }
      for (final l in stanza) {
        if (!pending.contains(l)) {
          yield Copied(l.index);
        } else if (cache[l.text] case final t? when t.isNotEmpty && !OutputValidator.isDegenerate(t)) {
          yield Translated(l.index, t);
        } else {
          yield Failed(l.index, 'missing');
        }
      }
    }
  }

  /// Splits lyrics into stanzas: consecutive lines, at most 8, broken at gaps in the line index.
  static List<List<LyricLine>> stanzas(List<LyricLine> lines, {int maxLines = 8}) {
    final out = <List<LyricLine>>[];
    var cur = <LyricLine>[];
    for (final l in lines) {
      if (cur.isNotEmpty && (l.index != cur.last.index + 1 || cur.length == maxLines)) {
        out.add(cur);
        cur = [];
      }
      cur.add(l);
    }
    if (cur.isNotEmpty) out.add(cur);
    return out;
  }

  @override
  Future<Explanation> explain(LyricLine line, List<LyricLine> context, Language target, {String? song}) async => throw const LLMError(
      LLMErrorKind.unavailable,
      detail: 'Vinylo 서버는 번역 전용이에요. 해설은 온디바이스, 게이트웨이, Claude, Gemini 엔진에서 볼 수 있어요.');

  /// `GET /v1/config` with the key: checks the key and lists the server's models.
  static Future<List<String>> listModels(String baseURL, String apiKey, {http.Client? client}) async {
    final c = client ?? http.Client();
    http.Response r;
    try {
      r = await c.get(Uri.parse('${baseURL.trim().replaceAll(RegExp(r'/+$'), '')}/v1/config'),
          headers: {'authorization': 'Bearer $apiKey'}).timeout(const Duration(seconds: 30));
    } catch (_) {
      throw LLMError.network;
    }
    ClaudeEngine.check(r.statusCode, r.body);
    return [for (final m in ((jsonDecode(utf8.decode(r.bodyBytes)) as Map)['models'] as List)) '$m'];
  }
}

// ─────────────────────────────── On-device llama.cpp ───────────────────────────────

/// Runs one Gemma prompt on the device and returns the generated text (platform channel).
/// [closeDepth] > 0 stops generation once the model closes that many open JSON objects/arrays.
typedef LocalRunner = Future<String> Function(String prompt, int maxTokens, {int closeDepth});

/// vinylo-e2b-lyrics through llama.cpp on the phone (SIR-8): Gemma 4 E2B distilled from Gemma 4 31B on
/// this app's prompt and quantized to 2 bits with QAT (0.98 GB).
///
/// One request per lyric line, so each line shows as soon as it is done. It costs no more than
/// 8-line chunks: the system prompt stays in llama.cpp's KV cache and is decoded once per song,
/// the answer's opening `{"lines":[{"i":` is written into the prompt instead of generated, and
/// generation stops the moment the line's entry closes.
class LocalLlamaEngine extends CloudChatEngine {
  final LocalRunner runner;
  final String modelName;

  LocalLlamaEngine(this.runner, {this.modelName = 'vinylo-e2b-lyrics'}) : super('local', modelName, null);

  /// The prompt the model was trained on (the app's p2). It is pinned here: the cloud prompt moves
  /// on, and a 2-bit model answers best to the exact text it learned.
  static const promptVersion = 'p2';

  /// The answer up to the line's index; the model continues with `5,"t":"…","r":"…"}`.
  static const answerPrefix = '{"lines":[{"i":';

  static const maxLineTokens = 256;

  @override
  String get id => 'llama:$modelName@$promptVersion';
  @override
  EngineKind get kind => EngineKind.onDevice;
  @override
  bool get isAvailable => true;

  /// Gemma 4 chat format; the system prompt goes in its own turn.
  static String gemmaPrompt(String system, String user) =>
      '<|turn>system\n$system<turn|>\n<|turn>user\n$user<turn|>\n<|turn>model\n';

  // Training text, verbatim (including the word 독음): do not edit without retraining the model.
  static String _readingScript(Language target) => switch (target.code) {
        'ko' => 'Hangul (Korean 독음, e.g. 君の名は → 키미노 나와)',
        'ja' => 'Katakana',
        'zh' => 'Pinyin with tone marks for Chinese lines, otherwise Latin letters',
        _ => 'Latin letters (romanization)',
      };

  static String translationSystem(Language target) {
    final name = target.englishName;
    return 'You translate song lyrics for language learners.\n'
        'Translate each numbered line into natural, idiomatic $name (${target.code}).\n'
        'Rules:\n'
        '- Keep the meaning, tone and register of the song; prefer natural phrasing over literal word order.\n'
        '- Use the surrounding lines as context for pronouns, tense and slang.\n'
        '- Return exactly one entry per input index. Never merge or split lines.\n'
        '- If a line is already in $name, return it with "copy": true and no translation.\n'
        '- For every translated line also give "r": how the ORIGINAL line sounds when sung, written in '
        '${_readingScript(target)}. Transcribe the sound only; do not translate it. '
        'Leave "r" out when the original is already written in that script.\n'
        '- Do not censor the original meaning.\n'
        'Respond only with JSON: {"lines":[{"i":0,"t":"...","r":"..."},{"i":1,"copy":true}]}';
  }

  /// The prompt for one line, ending inside the opened answer.
  static String linePrompt(Language target, LyricLine line) =>
      gemmaPrompt(translationSystem(target), Prompts.translationUser([line])) + answerPrefix;

  @override
  Future<String> complete({required String system, required String user, required int maxTokens}) async {
    final out = await runner(gemmaPrompt(system, user), maxTokens);
    // Drop a thinking block if the model emits one.
    final i = out.lastIndexOf('<channel|>');
    return i >= 0 ? out.substring(i + '<channel|>'.length) : out;
  }

  @override
  Stream<LineResult> translateSong(List<LyricLine> lines, Language target) async* {
    for (final l in lines.where((l) => l.text.isNotEmpty)) {
      yield LanguageGuess.isLikely(l.text, target.code) ? Copied(l.index) : await translateLine(l, target);
    }
  }

  /// The small model knows only the prompt it was trained on, so it gets the stanza and nothing else.
  @override
  Future<LineResult> retranslateLine(LyricLine line, List<LyricLine> lines, Language target,
      {Map<int, String> translations = const {}, List<String> turnedDown = const [], String? song}) async {
    final around = Prompts.context(line, lines).map((l) => l.text).join('\n');
    final out = await runner(gemmaPrompt(translationSystem(target), '${Prompts.translationUser([line])}\n\nContext:\n$around'), maxLineTokens);
    return OutputValidator.translationResults(out, [line]).first;
  }

  /// One line. A failed answer is asked for once more without the forced opening (greedy decoding
  /// would repeat the same answer to the same prompt).
  Future<LineResult> translateLine(LyricLine line, Language target) async {
    final out = await runner(linePrompt(target, line), maxLineTokens, closeDepth: 1);
    final first = OutputValidator.translationResults('$answerPrefix$out]}', [line]).first;
    if (first is! Failed) return first;
    final retry = await runner(gemmaPrompt(translationSystem(target), Prompts.translationUser([line])), maxLineTokens);
    final second = OutputValidator.translationResults(retry, [line]).first;
    return second is Failed ? first : second;
  }
}

// ─────────────────────────────── Translation job ───────────────────────────────

enum Stage { fetchLyrics, translate, save }

/// Progress of a whole-song pre-translation (FG-04).
class TranslationProgress {
  final int done;
  final int total;
  final Stage stage;

  /// Estimated seconds remaining, null until the first line completes.
  final double? eta;
  final String? firstLinePreview;

  const TranslationProgress({required this.done, required this.total, required this.stage, this.eta, this.firstLinePreview});

  double get fraction => total == 0 ? 1 : done / total;
}

class CancelToken {
  bool isCancelled = false;
  void cancel() => isCancelled = true;
}

class CancelledException implements Exception {
  const CancelledException();
}

/// Runs a full-song pre-translation (RQ-7). Lines that already have a successful translation
/// for this target are skipped, so a restarted job only processes what is left.
class TranslationJob {
  final String songID;
  final List<LyricLine> lines;
  final Language target;
  final TranslationEngine engine;

  const TranslationJob({required this.songID, required this.lines, required this.target, required this.engine});

  Future<void> run({
    required Set<int> alreadyDone,
    required void Function(LineResult) commit,
    required void Function(TranslationProgress) progress,
    required CancelToken token,
  }) async {
    final pending = lines.where((l) => !alreadyDone.contains(l.index)).toList();
    final total = lines.length;
    var done = total - pending.length;
    String? firstPreview;
    final started = DateTime.now();

    progress(TranslationProgress(done: done, total: total, stage: Stage.translate));
    if (pending.isEmpty) {
      progress(TranslationProgress(done: total, total: total, stage: Stage.save, eta: 0));
      return;
    }

    // A repeated line (a chorus) is translated once: only the first line of each identical text
    // goes to the engine, and its result is copied to the repeats.
    final groups = <String, List<LyricLine>>{};
    for (final l in pending) {
      groups.putIfAbsent(l.text.trim(), () => []).add(l);
    }
    final firsts = [for (final g in groups.values) g.first];
    final repeatsOf = {for (final g in groups.values) g.first.index: g};

    final seen = <int>{};
    await for (final result in engine.translateSong(firsts, target)) {
      if (token.isCancelled) break;
      final group = repeatsOf[result.index];
      if (group == null || !seen.add(result.index)) continue;
      for (final l in group) {
        commit(LineResults.reindex(result, l.index));
      }
      done += group.length;
      if (firstPreview == null && result is Translated) firstPreview = result.text;
      final processed = seen.length;
      final perLine = DateTime.now().difference(started).inMilliseconds / 1000 / processed;
      final eta = perLine * (firsts.length - processed);
      progress(TranslationProgress(done: done, total: total, stage: Stage.translate, eta: eta, firstLinePreview: firstPreview));
    }

    // A cancelled job (app backgrounded, ONRQ-9) resumes later; it must not mark lines failed.
    if (token.isCancelled) throw const CancelledException();

    // Every line must be accounted for (LOS-2): anything the engine skipped is marked failed.
    for (final first in firsts) {
      if (seen.contains(first.index)) continue;
      for (final l in repeatsOf[first.index]!) {
        commit(Failed(l.index, 'missing'));
      }
    }
    progress(TranslationProgress(done: total, total: total, stage: Stage.save, eta: 0, firstLinePreview: firstPreview));
  }
}
