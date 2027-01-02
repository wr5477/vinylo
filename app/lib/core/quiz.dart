import 'dart:math';

import 'dictionary.dart';
import 'english_match.dart';
import 'grammar.dart';
import 'japanese.dart';
import 'japanese_meaning.dart';
import 'llm.dart' show LanguageGuess;
import 'models.dart';
import 'reading.dart';
import 'spanish_match.dart';

/// The kinds of question (Notion "퀴즈 아이디어"). Answered by tapping, by saying the line, or
/// (W1, W2) by writing.
enum QuizKind {
  blank, // A 빈칸 고르기
  blanks, // B 빈칸 2개
  build, // C 줄 조립
  half, // D 반만 조립
  pairs, // E 짝 맞추기
  meaning, // F 뜻 고르기
  speak, // H 보고 말하기
  listen, // K 듣고 배치하기
  echo, // L 듣고 따라 말하기
  next, // J 다음 줄 맞추기
  idiom, // M 숙어 채우기
  listenBlank, // N 듣고 빈칸
  grammarMeaning, // G1 문법 뜻 고르기
  grammarFind, // G2 문법 찾기
  write, // W1 단어 쓰기
  dictate, // W2 받아쓰기
  multiBlank, // 14 여러 줄 빈칸: three lines in a row, a blank in each (Jun 12/30)
}

/// The kinds by number, as Jun, the design board and Notion call them (12/30 night): 01 뜻 고르기 …
/// 12 단어 쓰기. 03 빈칸 채우기 is one kind with four levels ([quizKindLevels]). W2 받아쓰기 is out.
const quizKindNumbers = {
  QuizKind.meaning: 1,
  QuizKind.pairs: 2,
  QuizKind.blank: 3,
  QuizKind.blanks: 3,
  QuizKind.half: 3,
  QuizKind.build: 3,
  QuizKind.idiom: 4,
  QuizKind.multiBlank: 5,
  QuizKind.grammarMeaning: 6,
  QuizKind.grammarFind: 7,
  QuizKind.listen: 8,
  QuizKind.listenBlank: 9,
  QuizKind.echo: 10,
  QuizKind.next: 11,
  QuizKind.write: 12,
};

/// The levels of 03 빈칸 채우기: one blank, two, the end of the line, the whole line from its meaning.
const quizKindLevels = {QuizKind.blank: 1, QuizKind.blanks: 2, QuizKind.half: 3, QuizKind.build: 4};

/// What a kind trains (퀴즈 영역별 개편, 2026-12-29), for showing skill by area later.
enum QuizArea { vocab, listening, speaking, reading, grammar, writing }

extension QuizKindArea on QuizKind {
  /// The areas of the kind; the first is its own. W2 is writing and listening.
  List<QuizArea> get areas => switch (this) {
    QuizKind.blank || QuizKind.pairs || QuizKind.meaning || QuizKind.idiom => const [QuizArea.vocab],
    QuizKind.listen || QuizKind.listenBlank => const [QuizArea.listening],
    QuizKind.speak || QuizKind.echo || QuizKind.next => const [QuizArea.speaking],
    QuizKind.blanks || QuizKind.build || QuizKind.half || QuizKind.multiBlank => const [QuizArea.reading],
    QuizKind.grammarMeaning || QuizKind.grammarFind => const [QuizArea.grammar],
    QuizKind.write => const [QuizArea.writing],
    QuizKind.dictate => const [QuizArea.writing, QuizArea.listening],
  };
  QuizArea get area => areas.first;
}

/// The kinds the user answers by saying the line.
const speakingKinds = {QuizKind.speak, QuizKind.echo};

/// The kinds whose line is read aloud as soon as they are shown (QA, 2026-12-22).
const readAloudKinds = {QuizKind.listen, QuizKind.echo, QuizKind.next, QuizKind.listenBlank, QuizKind.dictate};

/// The kinds about a line's grammar cards (G1, G2): only in a stage, where the cards are found.
const grammarKinds = {QuizKind.grammarMeaning, QuizKind.grammarFind};

/// The kinds a quiz of one kind (유형별 보기) can ask.
final practiceKinds = QuizKind.values.toSet().difference(grammarKinds);

/// The kinds answered by writing a word or a few (W1, W2): typed, or put together from letters.
const writingKinds = {QuizKind.write, QuizKind.dictate};
/// An idiom of a line (give up, 기대를 걸다): its key, its meanings, and its words' places
/// counted from the looked-up word, as the line splits at spaces.
typedef QuizIdiom = ({String key, List<String> meanings, List<int> span, int? level, bool sure});

/// What the dictionary knows of a lyric word, for choosing and explaining answers.
class QuizWord {
  final String headword;
  final String pos;

  /// The meaning the line's translation uses comes first.
  final List<String> meanings;

  /// Lv.1 to Lv.30, or null when no level file has the word.
  final int? level;

  /// Worth asking about: a noun, verb, adjective or adverb, not a name or a misparsed form.
  final bool content;

  /// The idiom the word is part of in its line: it is then asked as the idiom, not alone.
  final QuizIdiom? idiom;

  /// How a Japanese word with kanji is read: きみ for 君.
  final String? reading;

  /// The word's language when its letters don't tell: 'es', 'ja'; else null.
  final String? language;

  /// Its first meaning is the one it has in its line: the line's translation says it, or the word has
  /// no other. An unsure one is never asked by its meaning: "turn" in "turn the music up" is not 돌다
  /// (Jun 1/2).
  final bool sure;
  const QuizWord(
      {required this.headword, required this.pos, required this.meanings, this.level, this.content = true, this.idiom, this.reading, this.language, this.sure = true});

  /// Whether the first of [meanings] can be taken for the line's: [at] is where the one its [translation] says stands.
  static bool sureOf(List<String> meanings, int? at, String? translation) => at != null || meanings.length < 2 || (translation ?? '').isEmpty;

  /// The same for an idiom, also one with a single meaning: its words may stand there as they are, so the
  /// translation has to say it.
  static bool sureIdiom(int? at, String? translation) => at != null || (translation ?? '').isEmpty;

  /// [meanings], the one at [at] first.
  static List<String> lineFirst(List<String> meanings, int? at) =>
      at == null || at == 0 ? meanings : [meanings[at], for (final (i, m) in meanings.indexed) if (i != at) m];

  /// A word of the reader's own language, never asked: baby in a Spanish song read in English.
  const QuizWord.own(String word, String this.language)
      : headword = word,
        pos = '',
        meanings = const [],
        level = null,
        content = false,
        idiom = null,
        reading = null,
        sure = false;

  static const _contentPos = {'명사', '동사', '형용사', '부사', '명사/동사', '동사/명사', 'n', 'v', 'adj', 'adv', //
    'sustantivo', 'verbo', 'adjetivo', 'adverbio', 'sustantivo/verbo', 'verbo/sustantivo',
    '名詞', '動詞', '形容詞', '副詞', '名詞/動詞', '動詞/名詞'};

  factory QuizWord.of(DictCard card, int? level, {QuizIdiom? idiom, String? translation}) => QuizWord(
        headword: card.headword,
        pos: card.pos,
        meanings: lineFirst(card.meanings, card.lineIndex),
        level: level,
        idiom: idiom,
        sure: sureOf(card.meanings, card.lineIndex, translation),
        // "newed", "trued": a past form of an adjective is a slip of the word list, not a word.
        content: _contentPos.contains(card.pos) && !(const {'형용사', 'adjetivo', '形容詞'}.contains(card.pos) && (card.form ?? '').contains(RegExp('과거|pasado|過去'))),
      );
}

/// Finds a lyric word, in the light of its line's translation and of the line's text [before] it
/// (기대 걸어 is 걸다, 길을 걸어 is 걷다), and [after] it (give it up). Null when no dictionary has it.
typedef QuizLookup = QuizWord? Function(String word, String? translation, [String? before, String? after]);

/// One space-separated piece of a line: the word and the punctuation around it.
class QuizToken {
  final String prefix, word, suffix;

  /// Written right after the piece before it, as Japanese is; see [glue].
  final bool glued;
  const QuizToken(this.prefix, this.word, this.suffix, {this.glued = false});

  /// The space between two pieces of a line that is written without one (JaQuiz). It counts as a
  /// space wherever a line is split, and is never shown.
  static const glue = '\u200A';

  static List<QuizToken> split(String line) => [
        for (final m in RegExp(r'(\s*)(\S+)').allMatches(line.trim())) QuizToken.of(m[2]!, glued: m[1] == glue),
      ];

  static String join(Iterable<QuizToken> tokens) {
    final out = StringBuffer();
    for (final (i, t) in tokens.indexed) {
      if (i > 0) out.write(t.glued ? glue : ' ');
      out.write(t.raw);
    }
    return out.toString();
  }

  /// A line as it is written, without the glue.
  static String shown(String line) => line.replaceAll(glue, '');

  static final _edges = RegExp(r"^([^\p{L}\p{N}'’]*)(.*?)([^\p{L}\p{N}]*)$", unicode: true);

  factory QuizToken.of(String raw, {bool glued = false}) {
    final m = _edges.firstMatch(raw)!;
    var word = m[2]!, suffix = m[3]!;
    // thinkin' keeps its apostrophe.
    if (RegExp(r"^['’]").hasMatch(suffix) && word.toLowerCase().endsWith('in')) {
      word += suffix[0];
      suffix = suffix.substring(1);
    }
    return QuizToken(m[1]!, word, suffix, glued: glued);
  }

  bool get isWord => RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(word);
  String get raw => '$prefix$word$suffix';
}

/// One question built from a song's lyrics.
class QuizQuestion {
  final QuizKind kind;

  /// The line the question is about; -1 for pairs.
  final int lineIndex;
  final List<QuizToken> tokens;

  /// The tokens to fill in, in order (A, B, C, D).
  final List<int> slots;

  /// The words to tap: the answers and, for some, others that don't belong (A, B, C, D).
  final List<String> chips;

  /// (word, meaning) to match (E).
  final List<(String, String)> pairs;

  /// The word asked about (F).
  final String prompt;

  /// One of these is right (F).
  final List<String> options;
  final String answer;

  /// What the dictionary knows of the choices (a chip, or a meaning's own word), to explain a
  /// wrong pick.
  final Map<String, (String, QuizWord)> known;

  final String? translation;

  /// Shown while answering; otherwise it comes with the feedback, since it can give the word away.
  final bool translationFirst;

  /// The question's Lv. (from, to), in a quiz of one kind when the dictionary knows it.
  final (int, int)? lv;

  /// The lines sung before the asked one (J), shown to go on from.
  final List<String> before;

  /// The idiom's meanings, to mark in the translation (M).
  final List<String> idiomMeanings;

  /// The grammar card asked about (G1, G2).
  final GrammarCard? grammar;

  /// The tokens the card is about (G1 marks them; in G2 tapping one is right).
  final List<int> marked;

  /// The tokens to write (W1 one, W2 two or three in a row). For writing without a keyboard, the
  /// [chips] are then their letters (W1) or words (W2), and a few that don't belong.
  final List<int> typed;

  /// The lines of 14, each a blank of its own (A) answered in turn; the question's own line is the
  /// middle one.
  final List<QuizQuestion> rows;

  const QuizQuestion({
    required this.kind,
    required this.lineIndex,
    this.tokens = const [],
    this.slots = const [],
    this.chips = const [],
    this.pairs = const [],
    this.prompt = '',
    this.options = const [],
    this.answer = '',
    this.known = const {},
    this.translation,
    this.translationFirst = false,
    this.lv,
    this.before = const [],
    this.idiomMeanings = const [],
    this.grammar,
    this.marked = const [],
    this.typed = const [],
    this.rows = const [],
  });

  bool get isFill => slots.isNotEmpty;
  bool get isWrite => typed.isNotEmpty;

  /// The words to write, in order (W1, W2).
  List<String> get typedWords => [for (final i in typed) tokens[i].word];

  /// How [written] answers word [n] of [typedWords]: see [QuizBuilder.written].
  WrittenGrade gradeWritten(int n, String written, {QuizLookup? lookup}) => QuizBuilder.written(
        typedWords[n],
        written,
        head: lookup == null ? null : (w) => lookup(w, null)?.headword,
        wantHead: lookup?.call(typedWords[n], translation, textUpTo(tokens, typed[n]))?.headword,
      );
  String get line => QuizToken.shown(parted);

  /// The line with its pieces apart, also where it is written without spaces; see [QuizToken.glue].
  String get parted => QuizToken.join(tokens);
  List<String> get slotWords => [for (final i in slots) tokens[i].word];

  /// By the words, not by which chip was tapped: a line can hold the same word twice.
  bool checkWords(List<String> placed) {
    if (placed.length != slots.length) return false;
    for (final (i, w) in slotWords.indexed) {
      if (!QuizBuilder.same(w, placed[i])) return false;
    }
    return true;
  }

  bool checkOption(String option) => option == answer;

  /// The same question with its choices in a new order, for the second try.
  QuizQuestion shuffled(Random r) => QuizQuestion(
        kind: kind,
        lineIndex: lineIndex,
        tokens: tokens,
        slots: slots,
        chips: [...chips]..shuffle(r),
        pairs: pairs,
        prompt: prompt,
        options: [...options]..shuffle(r),
        answer: answer,
        known: known,
        translation: translation,
        translationFirst: translationFirst,
        lv: lv,
        before: before,
        idiomMeanings: idiomMeanings,
    grammar: grammar,
    marked: marked,
    typed: typed,
    rows: [for (final x in rows) x.shuffled(r)],
      );

  /// The question for another try. A whole line comes back with its first half given.
  QuizQuestion again(Random r) {
    if (kind != QuizKind.build && kind != QuizKind.listen || slots.length < 4) return shuffled(r);
    final end = slots.sublist(slots.length ~/ 2);
    return QuizQuestion(
      kind: QuizKind.half,
      lineIndex: lineIndex,
      tokens: tokens,
      slots: end,
      chips: [for (final i in answerChips.sublist(slots.length ~/ 2)) chips[i]]..shuffle(r),
      known: known,
      translation: translation,
      translationFirst: translationFirst,
      lv: lv,
    );
  }

  /// The line up to token [i], for telling 걸다 from 걷다.
  static String textUpTo(List<QuizToken> tokens, int i) => 
      [for (final (k, t) in tokens.take(i).indexed) '${t.raw}${k + 1 < tokens.length && tokens[k + 1].glued ? QuizToken.glue : ' '}'].join();

  /// The line after token [i], for idioms that end later (give it up).
  static String textAfter(List<QuizToken> tokens, int i) => QuizToken.join(tokens.skip(i + 1));

  /// The chips a spoken answer names, in order: a blank takes its word or the whole line said.
  /// At most one chip for each slot, and none of the [used].
  List<int> chipsFrom(String said, {List<int> used = const []}) {
    final free = [for (var i = 0; i < chips.length; i++) if (!used.contains(i)) i];
    final picked = <int>[];
    if (chips.any(QuizBuilder._cjk.hasMatch)) {
      // Recognizers space Korean their own way, so the sounds are read as one string.
      final all = QuizBuilder.ear(said);
      for (var at = 0; at < all.length;) {
        final fits = [
          for (final i in free)
            if (QuizBuilder.ear(chips[i]) case final c when c.isNotEmpty && all.startsWith(c, at)) i,
        ]..sort((a, b) => chips[b].length.compareTo(chips[a].length));
        if (fits.isEmpty) {
          at++;
          continue;
        }
        free.remove(fits.first);
        picked.add(fits.first);
        at += QuizBuilder.ear(chips[fits.first]).length;
      }
    } else {
      for (final w in said.split(RegExp(r'\s+')).map(QuizBuilder.clean).where((w) => w.isNotEmpty)) {
        final exact = free.where((i) => QuizBuilder.clean(chips[i]) == w).firstOrNull;
        // A word that is a chip already used is that word again, not another like it.
        final again = chips.any((c) => QuizBuilder.clean(c) == w);
        final i = exact ?? (again ? null : free.where((i) => QuizBuilder.soundsLike(QuizBuilder.clean(chips[i]), w)).firstOrNull);
        if (i == null) continue;
        free.remove(i);
        picked.add(i);
      }
    }
    if (picked.length <= slots.length) return picked;
    // The end of a line said from its start: its own words come last.
    return kind == QuizKind.half ? picked.sublist(picked.length - slots.length) : picked.sublist(0, slots.length);
  }

  /// The chips that make the answer, in order.
  List<int> get answerChips {
    final out = <int>[];
    for (final w in slotWords) {
      out.add([for (var i = 0; i < chips.length; i++) i].firstWhere((i) => !out.contains(i) && QuizBuilder.same(chips[i], w)));
    }
    return out;
  }

  /// The words of the line worth singing, as places in [tokens].
  List<int> get sungTokens => _Line.sung(tokens);

  /// Which [sungTokens] were heard in [said].
  Set<int> sungIn(String said) {
    final sung = sungTokens;
    return {for (final n in QuizBuilder.heardIn([for (final i in sung) tokens[i].word], said)) sung[n]};
  }

  /// What [said] makes of a fill question. [right]: the answer is in there somewhere, alone or inside
  /// the whole line, after a slip or not. [near]: most of it is (see [QuizBuilder.mostOf]), which is
  /// enough once the voice pauses. One word alone is not: here the voice fills blanks, it doesn't
  /// answer for them (QA, 2026-12-22). [chips] are what to show until then: the last try, and a word
  /// said again starts a new one, as when the line is sung again from its start. [kept] chips were
  /// placed by hand: speech goes on from them, and a full set of them only gives way to another full
  /// set.
  ({List<int> chips, bool right, bool near}) hear(String said, {List<int> kept = const []}) {
    final words = QuizBuilder.saidWords(said);
    final begun = kept.isNotEmpty && kept.length < slots.length;
    final base = begun ? kept : const <int>[];
    final room = slots.length - base.length;

    var right = false, near = false;
    final startsRight = begun && [for (final (n, i) in kept.indexed) QuizBuilder.same(chips[i], slotWords[n])].every((x) => x);
    for (final all in [slotWords, if (startsRight) slotWords.sublist(kept.length)]) {
      // An "oh" may be sung or not, and recognizers leave it out.
      final want = all.where((w) => !QuizBuilder.adLib(w)).toList();
      final heard = QuizBuilder.heardIn(want, said, others: chips);
      right |= heard.length == want.length;
      near |= QuizBuilder.mostOf(want, heard);
    }

    List<int> pick(int from, int to) => chipsFrom(words.sublist(from, to).join(' '), used: base);
    var last = const <int>[];
    for (var from = 0, to = 1; to <= words.length; to++) {
      final before = last;
      last = pick(from, to).take(room).toList();
      // A word that is a chip of this try already: said again from there, a new try.
      if (last.length == before.length && to - 1 > from) {
        final again = chipsFrom(words[to - 1]);
        if (again.isNotEmpty && before.contains(again.first)) {
          from = to - 1;
          last = pick(from, to).take(room).toList();
        }
      }
      if (last.length < room) continue;
      if (pick(to, words.length).isEmpty) break;
      from = to; // all filled and still talking: a new try
    }
    if (kept.length >= slots.length && last.length < room) last = kept;
    return (chips: [...base, ...last], right: right, near: near);
  }

  /// What was said after [old], part of the same hearing. A recognizer may still change the words it
  /// gave, or in Korean the spaces, so those are counted: words, or letters for Korean.
  static String saidAfter(String old, String said) {
    List<String> words(String s) => s.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (!QuizBuilder._cjk.hasMatch(said)) return words(said).skip(words(old).length).join(' ');
    var skip = QuizBuilder.clean(old).length;
    if (!QuizBuilder._hangul.hasMatch(said) && hasJapaneseLetters(said)) {
      // Japanese comes without spaces: letter by letter.
      var at = 0;
      while (at < said.length && skip > 0) {
        skip -= QuizBuilder.clean(said[at++]).length;
      }
      return said.substring(at).trim();
    }
    return words(said).skipWhile((w) {
      if (skip <= 0) return false;
      skip -= QuizBuilder.clean(w).length;
      return true;
    }).join(' ');
  }

}

/// How a written answer did: [nearly] is right with a slip, shown mended.
enum WrittenGrade { wrong, nearly, right }

/// What a song's lyrics are like, measured from the text alone: how many different words it
/// sings (QA, 2026-12-22). Ad-libs (oh, yeah) don't count; Korean counts what stands between
/// spaces (어절).
class SongTraits {
  final int uniqueLines, totalLines, vocabulary;
  final double wordsPerLine;

  /// Different words sung, without ad-libs.
  final int words;
  const SongTraits({required this.uniqueLines, required this.totalLines, required this.vocabulary, required this.wordsPerLine, this.words = 0});

  /// Under this many different words a song is 하: few words, sung again and again.
  static const fewWords = 80;

  /// From this many it is 상: rap, long verses.
  static const manyWords = 170;

  /// 0 하, 1 중, 2 상.
  int get tier => words < fewWords ? 0 : (words < manyWords ? 1 : 2);
}

/// One of the three difficulties (하, 중, 상) of a song's questions of one kind: from which Lv. to
/// which, and how many words or lines that holds.
class QuizBand {
  final int from, to, count;

  /// False when the song has no dictionary: the numbers are then only guesses from word lengths.
  final bool known;
  const QuizBand(this.from, this.to, this.count, {this.known = true});

  /// 하, 중, 상 as parts of the way from Lv. 1 to the song's highest; neighbours share a little.
  static const shares = [(0.0, 0.45), (0.30, 0.75), (0.60, 1.0)];

  /// A band with fewer than this grows: 하 upwards, 상 downwards, 중 both ways.
  static const least = 6;

  static List<QuizBand> of(List<int> levels, {bool known = true}) {
    final top = levels.reduce(max);
    int at(double share) => (1 + share * (top - 1)).round();
    return [
      for (final (band, (a, b)) in shares.indexed)
        () {
          var from = at(a), to = at(b);
          int held() => levels.where((l) => l >= from && l <= to).length;
          while (held() < min(least, levels.length) && (from > 1 || to < top)) {
            if (band > 0) from = max(1, from - 1);
            if (band < 2) to = min(top, to + 1);
          }
          return QuizBand(from, to, held(), known: known);
        }(),
    ];
  }
}

/// Builds lyric quizzes on the device with no AI, so they work offline and appear instantly.
/// Each stage leans on its own kinds of question ([mix]); the words and the choices get harder.
/// Finishing all three conquers the song.
class QuizBuilder {
  static const levels = 3;

  /// The most and fewest questions of a stage ([perStage]).
  static const perLevel = 13, perLevelShort = 11;
  static const levelTitles = ['1단계 · 익히기', '2단계 · 채우기', '3단계 · 외우기'];

  static const _stop = {
    'the', 'and', 'but', 'for', 'nor', 'yet', 'you', 'your', 'are', 'was', 'were', 'his', 'her', 'its', 'our', 'wit',
    'they', 'them', 'this', 'that', 'with', 'from', 'into', 'have', 'has', 'had', 'not', 'all', 'can', 'just',
    'what', 'when', 'who', 'how', 'she', 'him', 'too', 'got', 'get', 'out', 'off', 'yeah', 'ooh', 'oh', 'uh',
    'la', 'na', 'hey', 'woah', 'whoa', 'mmm', 'ahh', 'ayy', 'gonna', 'wanna', 'gotta', 'there', 'then', 'than',
    "i'm", "i'll", "i've", "i'd", "you're", "you'll", "you've", "it's", "that's", "we're", "they're", "don't", "can't",
    "won't", "ain't", "didn't", "doesn't", "'cause", 'cause', 'been', 'did', 'does', 'will', 'would', 'could', 'should',
  };

  /// Spanish small words, not worth a blank of their own (QA #129): articles, pronouns, prepositions,
  /// and the forms of ser, estar, haber, ir and tener that every line has.
  static const _esStop = {
    'los', 'las', 'una', 'uno', 'unos', 'unas', 'del', 'con', 'sin', 'por', 'para', 'pero', 'que', 'qué', 'como', 'cómo', 'cuando',
    'cuándo', 'donde', 'dónde', 'quien', 'quién', 'porque', 'pues', 'sino', 'aunque', 'mientras', 'entre', 'sobre', 'desde', 'hasta', 'hacia',
    'muy', 'más', 'mas', 'tan', 'aún', 'así', 'aquí', 'ahí', 'allí', 'allá', 'acá', 'también', 'tampoco', 'solo', 'sólo',
    'ella', 'ellos', 'ellas', 'nos', 'les', 'mis', 'tus', 'sus', 'mío', 'mía', 'tuyo', 'tuya', 'suyo', 'suya', 'usted', 'ustedes', 'nosotros',
    'este', 'esta', 'esto', 'estos', 'estas', 'ese', 'esa', 'eso', 'esos', 'esas', 'aquel', 'aquella', 'algo', 'nada', 'cada', 'otro', 'otra',
    'todo', 'toda', 'todos', 'todas', 'soy', 'eres', 'son', 'era', 'eras', 'eran', 'fue', 'fui', 'ser', 'sea', 'estoy', 'está', 'estás', 'están',
    'estar', 'hay', 'has', 'han', 'haya', 'había', 'voy', 'vas', 'van', 'tengo', 'tienes', 'tiene', 'conmigo', 'contigo',
    "pa'", "to'", "na'", "pa'l", 'pal', 'toy',
  };

  /// Of these, the ones English doesn't use as words worth asking: for text whose language isn't known.
  static final _esOnlyStop = _esStop.difference(const {'son', 'sin', 'era', 'solo', 'tan', 'sea', 'has', 'van', 'pal', 'toy', 'mas', 'entre', 'nada', 'mis'});

  static bool _small(String folded) => _stop.contains(folded) || _esOnlyStop.contains(folded);

  static final _word = RegExp(r"[\p{L}][\p{L}'’]*", unicode: true);
  static final _latin = RegExp(r'[A-Za-zÀ-ɏ]');
  static final _hangul = RegExp(r'[가-힣]');
  static final _cjk = RegExp(r'[가-힣ぁ-ヿ一-鿿]');

  static final _adLib = RegExp(
      r"^(o+h*|u+h+|a+h+|e+h+|h+a+h*|h+e+y+|y+e+a*h*|y+a+h*|l+a+h*|n+a+h*|d+a+h*|wh?o+a*h*|w+ee+|m+|hm+|a+y+|huh|woo+|ta|doo+|ooh+|uo+h*|wuh+|yah+|ey+|epa+|(ja){2,}|(je){2,}|(ji){2,}|aj[aá]|[pb]?r{2,}a*h*|skrt+|auu+|아+|예+|야+|[오우워어]+|음+|헤이|라+|나나+"
      r"|[あア][ぁァあアーっッ]*|[おオ][ぉォおオーっッ]*|[うウ][ぅゥうウーっッ]*|[えエ][ぇェえエーっッ]*|[いイ][ぇェ][いイぇェーっッ]*|ら[らー]+|ラ[ラー]+|な[なー]+|ナ[ナー]+|へい|ヘイ|わお|ワオ|ふー|フー)$");

  /// "oh", "yeah", "la-la-la", "uh-huh", 워어: sung, but nothing to learn.
  static bool adLib(String w) {
    final parts = fold(w).split('-').where((p) => p.isNotEmpty);
    return parts.isNotEmpty && parts.every(_adLib.hasMatch);
  }

  static final _rude = RegExp(r"^(mother|bull)?(fuck|shit)|^(bitch|pussy|cunt|whore|slut|bastard|nigg|faggot|goddamn|dickhead)"
      r"|^(ass|asses|\w*asshole|dumbass|badass|dick|dicks|cock|fag|damn|hoe|hoes|tits)$"
      // Spanish
      r'|^(hijue?puta\w*|hijoputa|put[ao]s?|put(ada|azo|ón|ona|ear)\w*|mierdas?|coño|cabr[oó]n|cabron(a|as|es)|chinga\w*|chingue\w*|ching[oó]n\w*'
      r'|pendej\w+|vergas?|verg[oó]n|pinches?|culos?|culer[oa]s?|culito|joder|jod(e|a|an|en|ido|ida|idos|idas|iendo|ete)|foll(ar|ando|amos|arte|arme|ada)|maric(a|as|ón|ones)'
      r'|bellac\w+|bellaque\w+|bichos?|pollas?|tetas?|nalgas?|carajos?|malparid\w+|gonorrea|cojones|mamada|mamag[uü]evo|zorras?|perras?|singar|chichar|huevón|güevón|huevones)$'
      r'|[씨시]발|씨팔|좆|존나|개새끼|새끼|병신|지랄|미친[년놈]|썅'
      r'|クソ|糞|死ね|殺すぞ|ファック|ビッチ|セックス|^くそ|^しね$');

  /// A swear word: shown in its line, never an answer or a choice. "f**k" is one too.
  static bool rude(String w) => RegExp(r'\p{L}\*+', unicode: true).hasMatch(w) || _rude.hasMatch(clean(w));

  /// Lower-case letters only, for telling lines apart.
  static String clean(String s) => s.toLowerCase().replaceAll(RegExp(r"[^\p{L}]", unicode: true), '');

  static String fold(String s) => s.trim().toLowerCase().replaceAll('’', "'");
  static bool same(String a, String b) => fold(a) == fold(b);

  /// A written answer to [want] (W1, W2): case, punctuation, apostrophes and spaces don't count. An
  /// English word of five letters or more may have one slip (QA, 2026-12-29); Korean is as it is
  /// written, syllable by syllable.
  ///
  /// Jun 12/30: a few slips are fine (English 4–7 letters one, 8 or more two; Korean of 3 syllables
  /// or more one syllable), and so is another form of the word: plural -s, -es (cries for cry), or
  /// for Korean another ending; but not another tense (Jun 12/31), or for Korean the dictionary form or another ending. [head] gives a word's
  /// dictionary form when the dictionary knows it; [wantHead] that of the word in the line. Both
  /// are [WrittenGrade.nearly]: right, and the lyric's own form is shown with it.
  static WrittenGrade written(String want, String got, {String? Function(String word)? head, String? wantHead}) {
    String bare(String s) => s.toLowerCase().replaceAll(RegExp(r"[^\p{L}\p{N}]", unicode: true), '');
    final a = bare(want), b = bare(got);
    if (b.isEmpty) return WrittenGrade.wrong;
    if (a == b) return WrittenGrade.right;
    final latin = _latin.hasMatch(a) && !_cjk.hasMatch(a), korean = _hangul.hasMatch(a);
    final slips = latin ? (a.length >= 8 ? 2 : (a.length >= 4 ? 1 : 0)) : (korean && a.length >= 3 ? 1 : 0);
    if (slips > 0 && _slips(a, b) <= slips) return WrittenGrade.nearly;
    if (latin && _latin.hasMatch(b) && _englishBases(a).intersection(_englishBases(b)).isNotEmpty) return WrittenGrade.nearly;
    final h = wantHead ?? head?.call(want);
    // Korean: the same word with another ending is right, but not another tense (걸었어 for 걸어).
    if (korean && _koPast(a) != _koPast(b)) return WrittenGrade.wrong;
    if (h != null && h.isNotEmpty && bare(head?.call(got) ?? '') == bare(h)) return WrittenGrade.nearly;
    return WrittenGrade.wrong;
  }

  /// A Korean word in the past: a syllable with ㅆ under it (었, 았, 였, 했, 갔).
  static bool _koPast(String w) => w.runes.any((c) => c >= 0xAC00 && c <= 0xD7A3 && (c - 0xAC00) % 28 == 20);

  /// Letters (or syllables) added, left out, changed, or two side by side swapped, to go from [a] to [b].
  static int _slips(String a, String b) {
    final d = List.generate(a.length + 1, (i) => List.generate(b.length + 1, (j) => i == 0 ? j : (j == 0 ? i : 0)));
    for (var i = 1; i <= a.length; i++) {
      for (var j = 1; j <= b.length; j++) {
        final c = a[i - 1] == b[j - 1] ? 0 : 1;
        d[i][j] = [d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + c].reduce(min);
        if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) d[i][j] = min(d[i][j], d[i - 2][j - 2] + 1);
      }
    }
    return d[a.length][b.length];
  }

  static const _pastOf = {
    'be': 'was', 'go': 'went', 'do': 'did', 'have': 'had', 'make': 'made', 'say': 'said', 'get': 'got', 'know': 'knew',
    'think': 'thought', 'take': 'took', 'see': 'saw', 'come': 'came', 'give': 'gave', 'tell': 'told', 'feel': 'felt',
    'leave': 'left', 'keep': 'kept', 'hold': 'held', 'find': 'found', 'lose': 'lost', 'fall': 'fell', 'run': 'ran', 'sing': 'sang',
    'break': 'broke', 'speak': 'spoke', 'write': 'wrote', 'drive': 'drove', 'fly': 'flew', 'bring': 'brought', 'buy': 'bought',
    'catch': 'caught', 'teach': 'taught', 'fight': 'fought', 'sleep': 'slept', 'mean': 'meant', 'meet': 'met', 'pay': 'paid',
    'send': 'sent', 'spend': 'spent', 'stand': 'stood', 'win': 'won', 'wake': 'woke', 'wear': 'wore', 'begin': 'began',
    'become': 'became', 'forget': 'forgot', 'choose': 'chose', 'draw': 'drew', 'grow': 'grew', 'throw': 'threw', 'blow': 'blew',
    'build': 'built', 'hear': 'heard', 'lead': 'led', 'ride': 'rode', 'rise': 'rose', 'shake': 'shook', 'shine': 'shone',
    'sit': 'sat', 'swim': 'swam', 'tear': 'tore', 'hide': 'hid', 'eat': 'ate', 'drink': 'drank', 'hit': 'hit', 'let': 'let',
    'put': 'put', 'set': 'set', 'cut': 'cut', 'hurt': 'hurt', 'shut': 'shut', 'cost': 'cost', 'light': 'lit', 'dream': 'dreamed',
  };

  /// E1 (06 for an English line): a verb's four forms, the base first: rule, rules, ruled, ruling.
  static List<String> verbForms(String base) {
    final b = base.toLowerCase();
    bool vowel(String c) => 'aeiou'.contains(c);
    final yEnd = b.length > 1 && b.endsWith('y') && !vowel(b[b.length - 2]);
    final third = b == 'be' ? 'is' : (b == 'have' ? 'has' : (RegExp(r'(s|x|z|ch|sh|o)$').hasMatch(b) ? '${b}es' : (yEnd ? '${b.substring(0, b.length - 1)}ies' : '${b}s')));
    final past = _pastOf[b] ?? (b.endsWith('e') ? '${b}d' : (yEnd ? '${b.substring(0, b.length - 1)}ied' : '${b}ed'));
    final ing = b.endsWith('ie') ? '${b.substring(0, b.length - 2)}ying' : (b.endsWith('e') && !b.endsWith('ee') && b != 'be' ? '${b.substring(0, b.length - 1)}ing' : '${b}ing');
    return [b, third, past, ing];
  }

  /// E2 (07 for an English line): the small words that stand in for one another.
  static const smallWordSets = [
    ['in', 'on', 'at', 'for', 'with', 'of', 'to', 'from', 'by', 'about', 'into'],
    ['a', 'the', 'my', 'your', 'his', 'her', 'our', 'their', 'this', 'that'],
  ];

  /// Irregular forms that aren't past: plurals, and be. A past form is wrong (Jun 12/31).
  static const _irregular = {
    'is': 'be', 'am': 'be', 'are': 'be', 'children': 'child', 'men': 'man', 'women': 'woman', 'feet': 'foot', 'teeth': 'tooth',
    'mice': 'mouse', 'lives': 'life', 'knives': 'knife', 'wives': 'wife', 'leaves': 'leaf', 'wolves': 'wolf',
  };

  /// What an English word may be a form of: itself, without -s, -es (cries, wishes), or its irregular
  /// base (children → child). Not another tense, -ed or -ing (Jun 12/31).
  static Set<String> _englishBases(String w) {
    final out = {w, ?_irregular[w]};
    void cut(String end, [String add = '']) {
      if (w.length > end.length + 1 && w.endsWith(end)) {
        final stem = w.substring(0, w.length - end.length);
        if ((stem + add).length < 3) return; // his isn't hi
        out.add(stem + add);
        // stopped, running: one of a doubled letter
        if (add.isEmpty && stem.length >= 3 && stem[stem.length - 1] == stem[stem.length - 2]) out.add(stem.substring(0, stem.length - 1));
      }
    }
    cut('s');
    cut('es');
    cut('ies', 'y');
    return out;
  }

  static final _kanji = RegExp(r'[㐀-鿿々]');

  /// Long enough to ask about: one kanji is a word already (夢).
  static bool _long(String w) => _kanji.hasMatch(w) || clean(w).length >= (_cjk.hasMatch(w) ? 2 : 3);

  /// Japanese told apart and by sound, from the phone's dictionary once a Japanese song's quiz has read
  /// it (quiz_words.dart).
  static ({List<String> Function(String said) words, String Function(String text) sound})? japanese;

  static bool _isJa(String s) => !_hangul.hasMatch(s) && hasJapaneseLetters(s);

  /// What is compared of words heard: their letters, or the kana of Japanese (君 and きみ are one).
  static String ear(String s) => japanese != null && _isJa(s) ? clean(japanese!.sound(s)) : clean(s);

  /// What was said, word by word; Japanese comes without spaces.
  static List<String> saidWords(String said) =>
      japanese != null && _isJa(said) ? japanese!.words(said) : said.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

  /// Lines that can carry a question: unique texts (repeated choruses count once) with at least
  /// three words, one of them more than a filler.
  static List<LyricLine> eligibleLines(List<LyricLine> lines) {
    final seen = <String>{};
    return [
      for (final l in lines)
        if (l.text.trim().split(RegExp(r'\s+')).length >= 3 &&
            _word.allMatches(l.text).any((m) => _long(m[0]!) && !_small(fold(m[0]!))) &&
            seen.add(clean(l.text)))
          l,
    ];
  }

  static bool canQuiz(List<LyricLine> lines) => eligibleLines(lines).length >= 3 || _japaneseEnough(lines);

  /// A Japanese song is split only when its quiz opens, so before that its lines are judged by length:
  /// ten letters are three words or more.
  static bool _japaneseEnough(List<LyricLine> lines) {
    if (!lines.any((l) => hasJapaneseLetters(l.text))) return false;
    final song = [for (final l in lines) l.text];
    return {
          for (final l in lines)
            if (clean(l.text).length >= 10 && isJapaneseLine(l.text, song)) clean(l.text),
        }.length >=
        4;
  }

  /// The questions of one stage, 1 to [levels]. [target] is the language the user reads: words
  /// already in it are not asked. [readings] are the lines' 발음: a line whose reading doesn't pair
  /// word by word gets no blank. [saved] and [explained] lines come up more.
  static List<QuizQuestion> build({
    required List<LyricLine> lines,
    required Map<int, String> translations,
    Map<int, String> readings = const {},
    Set<int> saved = const {},
    Set<int> explained = const {},
    QuizLookup? lookup,
    String target = 'ko',
    bool canSpeak = false,
    required int level,
    Random? rng,
    Map<int, List<GrammarHit>> grammar = const {},
    List<GrammarCard> grammarCards = const [],
    Set<String> knownGrammar = const {},
    String grammarLanguage = 'ko',
  }) => notAloudFirst(
    (_Maker(lines, translations, readings, saved, explained, lookup, target, level, rng ?? Random())
          ..grammar = grammar
          ..grammarCards = grammarCards
          ..knownGrammar = knownGrammar
          ..grammarLanguage = grammarLanguage)
        .make(canSpeak),
  );
  /// A quiz doesn't open with a line read aloud: its voice is still being made then, and the
  /// first question would wait for it (QA 12/29). The first other one of a line goes first instead.
  static List<QuizQuestion> notAloudFirst(List<QuizQuestion> qs) {
    if (qs.isEmpty || !readAloudKinds.contains(qs.first.kind)) return qs;
    // Not a meaning, which comes once its word came up, nor the pairs, which close the stage.
    final i = qs.indexWhere((q) => !readAloudKinds.contains(q.kind) && q.kind != QuizKind.meaning && q.kind != QuizKind.pairs);
    if (i < 0) return qs;
    return [qs[i], ...qs.take(i), ...qs.skip(i + 1)];
  }

  /// Questions from each stage in a review of a conquered song (QA, 2026-12-19).
  static const perReviewLevel = 4;

  /// A review of a conquered song: [perReviewLevel] questions of stage 1, then of stage 2, then of
  /// stage 3, picked across each stage's mix so the kinds vary. Fewer for a short song.
  static List<QuizQuestion> review({
    required List<LyricLine> lines,
    required Map<int, String> translations,
    Map<int, String> readings = const {},
    Set<int> saved = const {},
    Set<int> explained = const {},
    QuizLookup? lookup,
    String target = 'ko',
    bool canSpeak = false,
    Random? rng,
    Map<int, List<GrammarHit>> grammar = const {},
    List<GrammarCard> grammarCards = const [],
    Set<String> knownGrammar = const {},
  }) {
    final r = rng ?? Random();
    return [
      for (var level = 1; level <= levels; level++)
        ...() {
          final all = build(
              lines: lines,
              translations: translations,
              readings: readings,
              saved: saved,
              explained: explained,
              lookup: lookup,
              target: target,
              canSpeak: canSpeak,
              level: level,
              rng: r,
              grammar: grammar,
              grammarCards: grammarCards,
              knownGrammar: knownGrammar);
          if (all.length <= perReviewLevel) return all;
          return [for (var i = 0; i < perReviewLevel; i++) all[i * all.length ~/ perReviewLevel]];
        }(),
    ];
  }

  /// The most questions a quiz of one kind asks at first.
  static const perKind = 10;

  /// The difficulties of each kind this song has questions of.
  static Map<QuizKind, List<QuizBand>> bands({
    required List<LyricLine> lines,
    required Map<int, String> translations,
    Map<int, String> readings = const {},
    QuizLookup? lookup,
    String target = 'ko',
  }) {
    final m = _Maker(lines, translations, readings, const {}, const {}, lookup, target, 1, Random(0));
    return {for (final k in QuizKind.values) k: ?m.bandsOf(k)};
  }

  /// Up to [perKind] questions of one [kind], of the difficulty [band] (0 to 2), picked at random.
  static List<QuizQuestion> practice({
    required List<LyricLine> lines,
    required Map<int, String> translations,
    Map<int, String> readings = const {},
    QuizLookup? lookup,
    String target = 'ko',
    required QuizKind kind,
    required int band,
    Random? rng,
  }) =>
      _Maker(lines, translations, readings, const {}, const {}, lookup, target, band + 1, rng ?? Random()).only(kind, band);

  static SongTraits traits(List<LyricLine> lines, {QuizLookup? lookup, String target = 'ko'}) =>
      _Maker(lines, const {}, const {}, const {}, const {}, lookup, target, 1, Random(0)).traits;

  /// What a stage asks, by the song's tier (하, 중, 상) and stage (퀴즈 영역별 개편, Jun 12/29): for
  /// each meeting with a line, how many of each kind. Stages 1 and 2 meet a line to know it (g1),
  /// for its structure (g2), then to make it (g3); stage 3 goes over the song, g2 then g3 twice.
  /// 하 (a short song) hears and says more, 상 reads more. The pairs close stages 1 and 3.
  static const _groups = <int, Map<int, List<Map<QuizKind, int>>>>{
    0: {
      1: [
        {QuizKind.blank: 2, QuizKind.listen: 2},
        {QuizKind.listenBlank: 1, QuizKind.idiom: 1, QuizKind.half: 1, QuizKind.meaning: 1},
        {QuizKind.echo: 1, QuizKind.build: 1},
      ],
      2: [
        {QuizKind.listen: 2, QuizKind.listenBlank: 1, QuizKind.blank: 1},
        {QuizKind.multiBlank: 1, QuizKind.grammarMeaning: 1, QuizKind.grammarFind: 1, QuizKind.idiom: 1},
        {QuizKind.build: 2, QuizKind.echo: 1, QuizKind.write: 1},
      ],
      3: [
        {QuizKind.multiBlank: 1, QuizKind.grammarMeaning: 1, QuizKind.grammarFind: 1, QuizKind.idiom: 1, QuizKind.blank: 1},
        {QuizKind.next: 2, QuizKind.build: 2, QuizKind.echo: 1, QuizKind.write: 2},
      ],
    },
    1: {
      1: [
        {QuizKind.blank: 2, QuizKind.listen: 1, QuizKind.meaning: 1},
        {QuizKind.listenBlank: 1, QuizKind.idiom: 1, QuizKind.half: 1, QuizKind.meaning: 1},
        {QuizKind.echo: 1, QuizKind.build: 1},
      ],
      2: [
        {QuizKind.blank: 1, QuizKind.listen: 1, QuizKind.listenBlank: 1, QuizKind.meaning: 1},
        {QuizKind.multiBlank: 1, QuizKind.grammarMeaning: 1, QuizKind.grammarFind: 1, QuizKind.idiom: 1},
        {QuizKind.build: 1, QuizKind.half: 1, QuizKind.echo: 1, QuizKind.write: 1},
      ],
      3: [
        {QuizKind.multiBlank: 1, QuizKind.grammarMeaning: 1, QuizKind.grammarFind: 1, QuizKind.idiom: 1, QuizKind.half: 1},
        {QuizKind.next: 2, QuizKind.build: 2, QuizKind.half: 1, QuizKind.write: 2},
      ],
    },
    2: {
      1: [
        {QuizKind.blank: 2, QuizKind.meaning: 1, QuizKind.listen: 1},
        {QuizKind.half: 2, QuizKind.idiom: 1, QuizKind.meaning: 1},
        {QuizKind.build: 1, QuizKind.echo: 1},
      ],
      2: [
        {QuizKind.blank: 1, QuizKind.meaning: 1, QuizKind.listenBlank: 1, QuizKind.listen: 1},
        {QuizKind.multiBlank: 1, QuizKind.grammarMeaning: 1, QuizKind.grammarFind: 1, QuizKind.idiom: 1},
        {QuizKind.half: 2, QuizKind.echo: 1, QuizKind.write: 1},
      ],
      3: [
        {QuizKind.blanks: 1, QuizKind.multiBlank: 1, QuizKind.grammarMeaning: 1, QuizKind.grammarFind: 1, QuizKind.idiom: 1},
        {QuizKind.next: 2, QuizKind.half: 2, QuizKind.build: 1, QuizKind.write: 2},
      ],
    },
  };

  /// The kinds each meeting may also ask when the line has none of the table's: g1 to know, g2
  /// for structure, g3 to make.
  static const meetingKinds = [
    {QuizKind.blank, QuizKind.meaning, QuizKind.listen, QuizKind.listenBlank},
    {QuizKind.blanks, QuizKind.half, QuizKind.idiom, QuizKind.multiBlank, QuizKind.grammarMeaning, QuizKind.grammarFind},
    {QuizKind.build, QuizKind.half, QuizKind.echo, QuizKind.next, QuizKind.write},
  ];

  /// What a kind gives way to when the line has none of it: no grammar card, no voice to hear.
  static const instead = {
    QuizKind.grammarMeaning: QuizKind.blanks,
    QuizKind.grammarFind: QuizKind.half,
    QuizKind.listenBlank: QuizKind.blank,
    QuizKind.write: QuizKind.blank,
    QuizKind.echo: QuizKind.listen,
    QuizKind.multiBlank: QuizKind.blanks,
  };

  /// The kinds that are answered aloud: no more than [maxSpoken] of them in a stage.
  static const spokenKinds = {QuizKind.speak, QuizKind.echo, QuizKind.next};
  static const maxSpoken = 3;

  /// The meetings of a stage, each with its kinds. Without a microphone, L gives way to K.
  static List<Map<QuizKind, int>> groups(int level, SongTraits s, {bool canSpeak = true}) => [
    for (final g in _groups[s.tier]![level]!)
      {for (final k in QuizKind.values) k: g[k] ?? 0}
        ..addAll(canSpeak ? const {} : {QuizKind.listen: (g[QuizKind.listen] ?? 0) + (g[QuizKind.echo] ?? 0), QuizKind.echo: 0}),
  ];

  /// The pairs at the end of a stage: stages 1 and 3.
  static int pairsOf(int level) => level == 2 ? 0 : 1;

  /// The stage's mix for a song like this: all its meetings, and the pairs.
  static Map<QuizKind, int> mix(int level, SongTraits s, {bool canSpeak = true}) {
    final m = {for (final k in QuizKind.values) k: 0};
    for (final g in groups(level, s, canSpeak: canSpeak)) {
      for (final MapEntry(:key, :value) in g.entries) {
        m[key] = m[key]! + value;
      }
    }

    m[QuizKind.pairs] = pairsOf(level);
    return m;
  }

  /// How many questions stage [level] asks: 11, 12, 13.
  static int perStage(int level) => 10 + level;
  /// Where the translation says the word: the piece of it (with its particle) that holds one of
  /// the [meanings], as (start, end). Null for a free translation, which is about half of them.
  /// [language] is the word's and [target] the translation's: a Spanish word's English meanings and an
  /// English word's Spanish ones are found in any form (miss, missed; rendirse, me rindo).
  static (int, int)? meaningSpan(String translation, List<String> meanings, {String? language, String? target}) {
    final korean = _hangul.hasMatch(translation);
    for (final meaning in meanings) {
      if (target == 'ja') {
        if (japaneseMeaningSpan(meaning, translation) case final span?) return span;
        continue;
      }
      if (target == 'es' && !korean) {
        if (spanishMeaningSpan(meaning, translation) case final span?) return span;
        continue;
      }
      if (language == 'es' && !korean) {
        if (englishMeaningSpan(meaning, translation) case final span?) return span;
        continue;
      }
      for (final m in RegExp(r'\S+').allMatches(translation)) {
        final piece = m[0]!;
        final bool hit;
        if (korean) {
          hit = koreanMeaningIn(meaning, piece);
        } else {
          final p = clean(piece);
          hit = meaning
              .toLowerCase()
              .split(RegExp(r'[^\p{L}]+', unicode: true))
              .any((w) => !_stop.contains(w) && (w.length >= 3 && w == p || w.length >= 4 && p.startsWith(w)));
        }
        if (!hit) continue;
        final t = QuizToken.of(piece);
        return (m.start + t.prefix.length, m.end - t.suffix.length);
      }
    }
    return null;
  }

  /// Enough of the [want]ed words to take the rest as said: any one word worth hearing (not "the",
  /// "I" or an "oh"). Singing along is the point, not the recognizer's ear. Where every word is a
  /// small one, any of them will do. [heard] are places in [want].
  static bool someOf(List<String> want, Iterable<int> heard) {
    if (heard.isEmpty) return false;
    bool real(String w) => _long(w) && !_small(fold(w)) && !adLib(w);
    return !want.any(real) || heard.any((n) => real(want[n]));
  }

  /// Most of the [want]ed words, for blanks filled by voice: three in five, and all of one or two.
  /// [heard] are places in [want].
  static bool mostOf(List<String> want, Iterable<int> heard) {
    final n = heard.toSet().length;
    if (want.isEmpty) return n > 0;
    return want.length <= 2 ? n >= want.length : n * 5 >= want.length * 3;
  }

  /// Which of the [want]ed words can be heard in [said], in their order, as places in [want]. Loose
  /// on purpose: a word that sounds about right counts, unless it is another of the choices
  /// ([others]) said plainly.
  static List<int> heardIn(List<String> want, String said, {List<String> others = const []}) {
    final words = [for (final w in want) ear(w)];
    final plain = {for (final o in others) ear(o)};
    final korean = words.any(_cjk.hasMatch);
    // Recognizers space Korean their own way, so there the sounds are read as one string.
    final text = [
      for (final w in said.split(RegExp(r'\s+')))
        if (clean(_numbers[w] ?? w) case final c when c.isNotEmpty) c,
    ];
    final joined = japanese != null && _isJa(said) ? ear(said) : text.join();
    bool fits(String w, String heard) => w == heard || !plain.contains(heard) && soundsLike(w, heard);

    /// Where [w] first ends at or after [at], in words (or letters, for Korean).
    int? end(String w, int at) {
      if (korean) {
        for (var i = at; i < joined.length; i++) {
          for (final n in {w.length, w.length - 1, w.length + 1}) {
            if (n > 0 && i + n <= joined.length && fits(w, joined.substring(i, i + n))) return i + n;
          }
        }
      } else {
        for (var i = at; i < text.length; i++) {
          if (fits(w, text[i])) return i + 1;
          if (i + 1 < text.length && w.length >= 5 && text[i] + text[i + 1] == w) return i + 2;
        }
      }
      return null;
    }

    // The earliest place where so many words have been heard, and which.
    final best = <(int, List<int>)>[(0, const [])];
    for (final (i, w) in words.indexed) {
      if (w.isEmpty) continue;
      for (var k = best.length - 1; k >= 0; k--) {
        final e = end(w, best[k].$1);
        if (e == null) continue;
        final longer = (e, [...best[k].$2, i]);
        if (k + 1 == best.length) {
          best.add(longer);
        } else if (e < best[k + 1].$1) {
          best[k + 1] = longer;
        }
      }
    }
    return best.last.$2;
  }

  static const _numbers = {
    '1': 'one', '2': 'two', '3': 'three', '4': 'four', '5': 'five', '6': 'six', '7': 'seven', '8': 'eight', '9': 'nine', '10': 'ten', //
  };

  /// Two cleaned words a recognizer may take for each other: right and write, down and town.
  static bool soundsLike(String a, String b) {
    if (a == b) return true;
    if (a.isEmpty || b.isEmpty) return false;
    if (_hangul.hasMatch(a) || _hangul.hasMatch(b)) {
      final x = _jamo(a), y = _jamo(b);
      return _distance(x, y) <= max(x.length, y.length) ~/ 3;
    }
    final longest = max(a.length, b.length);
    if (min(a.length, b.length) < 2 || longest < 3) return false;
    if (_sound(a) == _sound(b)) return true;
    return _distance(a.codeUnits, b.codeUnits) <= (longest < 6 ? 1 : (longest < 9 ? 2 : 3));
  }

  /// English spelled nearer to its sound.
  static String _sound(String w) => w
      .replaceFirst(RegExp('^wr'), 'r')
      .replaceFirst(RegExp('^kn'), 'n')
      .replaceAll('igh', 'i')
      .replaceAll('ph', 'f')
      .replaceAll('ck', 'k')
      .replaceAllMapped(RegExp('c([eiy])'), (m) => 's${m[1]}')
      .replaceAll('c', 'k')
      .replaceAll('z', 's')
      .replaceAll(RegExp('ee|ea'), 'i')
      .replaceFirst(RegExp(r'(?<=..)e$'), '')
      .replaceAllMapped(RegExp(r'(.)\1'), (m) => m[1]!);

  /// 한 → ㅎ, ㅏ, ㄴ, so that one wrong sound is one step and not a whole syllable.
  static List<int> _jamo(String s) => [
        for (final c in s.codeUnits)
          if (c >= 0xAC00 && c <= 0xD7A3) ...[
            0x1100 + (c - 0xAC00) ~/ 588,
            0x1161 + (c - 0xAC00) % 588 ~/ 28,
            if ((c - 0xAC00) % 28 case final end when end > 0) 0x11A7 + end,
          ] else
            c,
      ];

  static int _distance(List<int> a, List<int> b) {
    var row = [for (var j = 0; j <= b.length; j++) j];
    for (var i = 0; i < a.length; i++) {
      final next = [i + 1];
      for (var j = 0; j < b.length; j++) {
        next.add(min(min(next[j], row[j + 1]) + 1, row[j] + (a[i] == b[j] ? 0 : 1)));
      }
      row = next;
    }
    return row.last;
  }
}

/// A line with what the maker needs to weigh it.
class _Line {
  final LyricLine src;
  final List<QuizToken> tokens;
  final double score;

  /// Tokens worth asking about.
  final List<int> content;

  /// The part of its words that are in the language being learned.
  final double foreign;
  final bool pairable;

  /// What the dictionary says of each content token here, and which of them the line's translation
  /// says in the dictionary's own words, so the meaning can be pointed at.
  final Map<int, QuizWord> infos;
  final Set<int> said;

  /// Sung twice or more: the chorus, as far as the text tells.
  final bool chorus;

  /// The idioms of the line (give up, 기대를 걸다), with their words' places in [tokens]. Their words
  /// are asked as the idiom, not alone.
  final List<({QuizIdiom idiom, List<int> places})> idioms;
  int used = 0;
  _Line(this.src, this.tokens, this.score, this.content, this.foreign, this.pairable, this.infos, this.said, this.chorus,
      [this.idioms = const []]);

  /// Enough different words to ask for the line as a whole ("fantastic, fantastic" isn't).
  late final bool whole = {for (final i in words) QuizBuilder.fold(tokens[i].word)}.length >= 3;

  /// The words worth singing. Ad-libs ("oh", "yeah") and whatever is in brackets are shown but
  /// never asked, unless the whole line is in brackets.
  late final List<int> words = sung(tokens);

  /// The same with the ad-libs, for putting the whole line together: its translation says them.
  late final List<int> allWords = sung(tokens, adLibs: true);

  /// Japanese: fewer, longer words to a line than English.
  late final bool japanese = QuizBuilder._isJa(src.text);

  late final bool rude = tokens.any((t) => QuizBuilder.rude(t.word));

  static List<int> sung(List<QuizToken> tokens, {bool adLibs = false}) {
    final all = <int>[], open = <int>[];
    var depth = 0;
    for (final (i, t) in tokens.indexed) {
      depth += '('.allMatches(t.prefix).length;
      if (t.isWord && (adLibs || !QuizBuilder.adLib(t.word))) {
        all.add(i);
        if (depth <= 0) open.add(i);
      }
      depth += '('.allMatches(t.suffix).length - ')'.allMatches(t.prefix + t.suffix).length;
    }
    return open.isEmpty ? all : open;
  }
}

class _Vocab {
  final String shown;
  final QuizWord? info;

  /// Its meaning can be seen in its line's translation.
  final bool said;

  /// 0 (the song's easiest word) to 1 (its hardest).
  double rank = 0.5;
  _Vocab(this.shown, this.info, this.said);
  bool get sure => info?.sure ?? true;
}

class _Maker {
  final List<LyricLine> all;
  final Map<int, String> translations, readings;
  final Set<int> saved, explained;
  QuizLookup? lookup;
  /// The lookup as it was given, to tell the words of the reader's own language.
  final QuizLookup? _words;
  final String target;
  final int level;
  final Random r;

  final lines = <_Line>[];
  final vocab = <String, _Vocab>{};

  /// The grammar cards of the lines, by line (G1, G2), where a finder has them. All the
  /// cards there are give the wrong choices, and those the reader knows come last.
  Map<int, List<GrammarHit>> grammar = const {};
  List<GrammarCard> grammarCards = const [];
  Set<String> knownGrammar = const {};
  String grammarLanguage = 'ko';
  final _asked = <String>{}; // words already used as an answer in this stage
  final _taught = <String, (String, QuizWord)>{}; // and what they meant there, for the pairs
  int _builds = 0;
  final _seen = <String>{}; // questions already made
  late final SongTraits traits;

  _Maker(List<LyricLine> source, this.translations, this.readings, this.saved, this.explained, this.lookup, this.target, this.level, this.r)
      : _words = lookup,
        all = [...source]..sort((a, b) => a.index.compareTo(b.index)) {
    _read();
  }

  bool _anyWord = false; // ask words of any language: the song is all in the user's own
  Set<String> _names = {}; // always written with a capital

  late final bool _songIsCjk = all.where((l) => QuizBuilder._cjk.hasMatch(l.text)).length * 4 >= all.length;

  /// For a song no dictionary is there for: with one, each word knows its language.
  late final bool _spanishSong = LanguageGuess.songLanguage(all.map((l) => l.text)) == 'es';

  bool _isForeign(String w, [String? before, String? after]) {
    if (_anyWord) return true;
    if (target == 'ko') return !QuizBuilder._hangul.hasMatch(w);
    // An English reader of a K-pop line knows its English half; French into English stays.
    if (target == 'en') return QuizBuilder._cjk.hasMatch(w) || !_songIsCjk && _words?.call(w, null, before, after)?.language != 'en';
    // A reader of Spanish knows the Spanish half of a song that mixes the two.
    if (target == 'es') return _words?.call(w, null, before, after)?.language != 'es';
    // Nor is a Japanese reader asked the Japanese of a line.
    if (target == 'ja') return !QuizBuilder._isJa(w);
    return true;
  }

  void _read() {
    final eligible = QuizBuilder.eligibleLines(all);
    final tokens = {
      for (final l in all) l.index: QuizToken.split(l.text),
    };
    if (eligible.where((l) => tokens[l.index]!.any((t) => t.isWord && _isForeign(t.word))).length < 3) _anyWord = true;

    // Names: a capital in the middle of a line, and never without one. Title-cased lyrics say nothing.
    final lower = <String>{}, upper = <String>{};
    var mid = 0, midUpper = 0;
    for (final l in all) {
      for (final (i, t) in tokens[l.index]!.indexed) {
        if (!QuizBuilder._latin.hasMatch(t.word)) continue;
        final capital = t.word[0] != t.word[0].toLowerCase();
        if (!capital) lower.add(QuizBuilder.fold(t.word));
        if (i == 0) continue;
        mid++;
        if (capital && !RegExp(r"^I(['’]|$)").hasMatch(t.word)) {
          midUpper++;
          upper.add(QuizBuilder.fold(t.word));
        }
      }
    }
    _names = midUpper * 3 > mid ? {} : upper.difference(lower);

    // A dictionary that misses most of the song is the wrong one (French words in the English
    // dictionary): better none than wrong meanings.
    if (lookup != null) {
      final words = {
        for (final l in eligible)
          for (final t in tokens[l.index]!)
            if (_candidate(t.word)) QuizBuilder.fold(t.word),
      };
      final known = words.where((w) => lookup!(w, null) != null).length;
      if (known < words.length * 0.6) lookup = null;
    }
    _fill(eligible, tokens);
    if (lookup != null && lines.where((l) => l.content.isNotEmpty).length < 3) {
      lookup = null;
      lines.clear();
      vocab.clear();
      _fill(eligible, tokens);
    }

    final ranked = vocab.values.toList()..sort((a, b) => _difficulty(a).compareTo(_difficulty(b)));
    for (final (i, v) in ranked.indexed) {
      v.rank = ranked.length < 2 ? 0.5 : i / (ranked.length - 1);
    }
    final counts = [for (final l in lines) l.words.length]..sort();
    traits = SongTraits(
      uniqueLines: lines.length,
      totalLines: all.where((l) => tokens[l.index]!.length >= 3).length,
      vocabulary: vocab.length,
      wordsPerLine: counts.isEmpty ? 0 : counts[counts.length ~/ 2].toDouble(),
      words: {
        for (final l in all)
          for (final t in tokens[l.index]!)
            if (t.isWord && !QuizBuilder.adLib(t.word)) QuizBuilder.clean(t.word),
      }.where((w) => w.isNotEmpty).length,
    );
  }

  bool _candidate(String w) =>
      QuizBuilder._long(w) && !QuizBuilder.rude(w) && !QuizBuilder._stop.contains(QuizBuilder.fold(w)) && !_names.contains(QuizBuilder.fold(w)) && _isForeign(w);

  static int _difficulty(_Vocab v) => v.info?.level ?? min(30, v.shown.length * 2);

  static QuizWord _ofIdiom(QuizIdiom x) => QuizWord(headword: x.key, pos: '숙어', meanings: x.meanings, level: x.level, sure: x.sure);

  void _fill(List<LyricLine> eligible, Map<int, List<QuizToken>> tokens) {
    final repeats = <String, int>{};
    for (final l in all) {
      final k = QuizBuilder.clean(l.text);
      repeats[k] = (repeats[k] ?? 0) + 1;
    }
    // A chorus line saved at its second singing counts for the first.
    final savedText = {
      for (final l in all)
        if (saved.contains(l.index)) QuizBuilder.clean(l.text),
    };
    for (final l in eligible) {
      final ts = tokens[l.index]!;
      final content = <int>[];
      final infos = <int, QuizWord>{};
      final said = <int>{};
      final idioms = <({QuizIdiom idiom, List<int> places})>[];
      final inIdiom = <int>{};
      for (final i in _Line.sung(ts)) {
        final t = ts[i];
        if (!_candidate(t.word)) continue;
        final translation = translations[l.index];
        final info = lookup?.call(t.word, translation, QuizQuestion.textUpTo(ts, i), QuizQuestion.textAfter(ts, i));
        // A word of an idiom is asked as the idiom (QA, 2026-12-22).
        if (info?.idiom case final idiom?) {
          final places = [for (final d in idiom.span) i + d]..sort();
          if (places.every((p) => p >= 0 && p < ts.length) && !idioms.any((x) => x.idiom.key == idiom.key)) {
            idioms.add((idiom: idiom, places: places));
            inIdiom.addAll(places);
            final k = QuizBuilder.fold(idiom.key);
            final said = translation != null && QuizBuilder.meaningSpan(translation, idiom.meanings, language: info!.language, target: target) != null;
            if (vocab[k] == null || (said && !vocab[k]!.said) || (idiom.sure && !vocab[k]!.sure)) {
              vocab[k] = _Vocab(idiom.key, _ofIdiom(idiom), said);
            }
          }
          continue;
        }
        if (inIdiom.contains(i)) continue;
        if (lookup != null && (info == null || !info.content)) continue;
        if ((info == null ? _spanishSong : info.language == 'es') && QuizBuilder._esStop.contains(QuizBuilder.fold(t.word))) continue;
        content.add(i);
        if (info != null) infos[i] = info;
        final clear = info != null &&
            translation != null &&
            info.meanings.isNotEmpty &&
            QuizBuilder.meaningSpan(translation, [info.meanings.first], language: info.language, target: target) != null;
        if (clear) said.add(i);
        final k = QuizBuilder.fold(t.word);
        // Of a word's lines, one whose translation shows the meaning speaks for it.
        if (vocab[k] == null || (clear && !vocab[k]!.said) || (info != null && info.sure && !vocab[k]!.sure)) vocab[k] = _Vocab(show(t.word), info, clear);
      }
      final words = ts.where((t) => t.isWord).toList();
      final key = QuizBuilder.clean(l.text);
      final reading = readings[l.index];
      lines.add(_Line(
        l,
        ts,
        min(repeats[key]! - 1, 3) * 1.5 +
            (savedText.contains(key) ? 4 : 0) +
            (explained.contains(l.index) ? 1 : 0) +
            min(content.length, 4) * 0.5,
        content,
        words.isEmpty ? 0 : [for (final (i, t) in ts.indexed) if (t.isWord && _isForeign(t.word, QuizQuestion.textUpTo(ts, i), QuizQuestion.textAfter(ts, i))) i].length / words.length,
        reading == null || splitReading(l.text, reading) != null,
        infos,
        said,
        repeats[key]! > 1,
        idioms,
      ));
    }
  }

  /// A word as a chip: without the capital that says "I open the line".
  String show(String w) {
    if (RegExp(r"^I(['’]|$)").hasMatch(w) || _names.contains(QuizBuilder.fold(w))) return w;
    if (const {'고유명사', 'nombre propio', '固有名詞'}.contains(lookup?.call(w, null)?.pos)) return w;
    return w.toLowerCase();
  }

  /// A stage (Jun, 12/29, 기획안 4-1 and 퀴즈 영역별 개편): four or five lines of its part of the
  /// song, met in lyric order, each two or three times and harder each time ([QuizBuilder.groups]),
  /// with two or three questions between, as 1a 2a 1b 3a 2b 1c 4a 3b 2c 4b 3c 4c. A blank opens a
  /// stage, and the pairs close it over its own words.
  List<QuizQuestion> make(bool canSpeak) {
    if (lines.length < 3) return const [];
    final groups = QuizBuilder.groups(level, traits, canSpeak: canSpeak);
    final used = [for (final _ in groups) <QuizKind, int>{}];
    final out = <QuizQuestion>[];
    int spoken() => out.where((q) => QuizBuilder.spokenKinds.contains(q.kind)).length;
    final pairs = QuizBuilder.pairsOf(level);
    int sum(Map<QuizKind, int> g) => g.values.fold(0, (a, b) => a + b);
    final total = groups.fold(0, (a, g) => a + sum(g));
    final picked = _stageLines(sum(groups.first));
    // How many times each line comes: two, and three for some, saved lines first, else any. The
    // last line goes last: its third time would come right after its second.
    final meets = [for (var i = 0; i < picked.length; i++) 0];
    int rank(int i) => i == picked.length - 1 ? 2 : (_isSaved(picked[i]) ? 0 : 1);
    final extra = [for (var i = 0; i < picked.length; i++) i]
      ..shuffle(r)
      ..sort((a, b) => rank(a).compareTo(rank(b)));
    for (var k = 0; k < min(total, picked.length * 3); k++) {
      meets[extra[k % picked.length]]++;
    }
    final kinds = <int, Set<QuizKind>>{};

    QuizQuestion? meet(int line, int m, bool first) {
      final l = picked[line];
      final had = kinds.putIfAbsent(line, () => {});
      // Stage 3 has two meetings' kinds: the second is for the third time too.
      final g0 = min(m, groups.length - 1);
      final order = [
        g0,
        for (var d = 1; d < groups.length; d++) ...[if (g0 + d < groups.length) g0 + d, if (g0 - d >= 0) g0 - d],
      ];
      for (final g in first ? [0] : order) {
        final mix = groups[g];
        // The kinds of this meeting of the stage, then any its kind of meeting may ask.
        final meeting = level == 3 ? g + 1 : g;
        final group = {
          ...[
            for (final k in mix.keys)
              if (mix[k]! > 0) k,
          ],
          ...QuizBuilder.meetingKinds[meeting],
        }.toList();
        // The table shares out its kinds (Sainte-Laguë), then the least used. A kind the line had
        // already, or a line put together twice (K, then C), goes last; a little chance, so that a
        // song's stage isn't the same every time.
        final cost = {
          for (final k in group)
            k: (() {
              final want = mix[k] ?? 0, got = used[g][k] ?? 0;
              // A kind the table doesn't have here comes only after those it has.
              return (got < want ? -10 - want / (2 * got + 1) : got.toDouble() + (want == 0 ? 5 : 0)) +
                  (had.contains(k) ? 30 : 0) +
                  (k == QuizKind.build && had.contains(QuizKind.listen) ? 15 : 0) +
                  r.nextDouble() * 1.2;
            })(),
        };
        group.sort((a, b) => cost[a]!.compareTo(cost[b]!));
        for (final k in group) {
          // A blank opens the stage: not a line read aloud, whose voice is still being made.
          if (first && k != QuizKind.blank && k != QuizKind.blanks) continue;
          if (k == QuizKind.next && level < 3) continue;
          if (k == QuizKind.echo && !canSpeak) continue;
          // The kind, or what it gives way to on this line (G1 → B, N → A, W2 → K).
          for (final kind in [k, ?QuizBuilder.instead[k]]) {
            if (QuizBuilder.spokenKinds.contains(kind) && (spoken() >= QuizBuilder.maxSpoken || !canSpeak)) continue;
            if (kind == QuizKind.next && level < 3) continue;
            final q = _at(l, kind);
            if (q == null) continue;
            had.add(kind);
            used[g][k] = (used[g][k] ?? 0) + 1;
            return q;
          }
        }
      }
      return null;
    }

    // Diagonals of lines × meetings: line 2 comes in after line 1's first, and so on.
    for (var d = 0; d < picked.length + 2; d++) {
      for (var line = min(d, picked.length - 1); line >= 0; line--) {
        final m = d - line;
        if (m >= meets[line]) continue;
        final q = meet(line, m, out.isEmpty);
        if (q != null) out.add(q);
      }
    }

    // Never one line twice in a row: a later line's question comes between, or the two before swap.
    for (var i = 1; i < out.length; i++) {
      if (out[i].lineIndex != out[i - 1].lineIndex) continue;
      final j = out.indexWhere((q) => q.lineIndex != out[i].lineIndex, i);
      if (j > 0) {
        out.insert(i, out.removeAt(j));
      } else if (i >= 2 && out[i - 2].lineIndex != out[i].lineIndex && (i < 3 || out[i - 3].lineIndex != out[i - 1].lineIndex)) {
        out.insert(i - 2, out.removeAt(i - 1));
      }
    }

    // A song with too few lines for the stage fills it as it can.
    for (final k in const [QuizKind.blank, QuizKind.half, QuizKind.blanks, QuizKind.listen, QuizKind.build, QuizKind.meaning]) {
      for (var i = 0; i < 3 && out.length < total; i++) {
        if (k == QuizKind.build && level == 1) break;
        final q = _one(k);
        if (q == null) break;
        out.add(q);
      }
    }
    for (var i = 0; i < pairs; i++) {
      if (_pairs() case final q?) out.add(q);
    }
    return out;
  }

  /// The lines a stage asks: from its part of the song (stage 1 the first verse and chorus, stage 2
  /// the rest, stage 3 all of it), saved lines and the chorus first but never most of them, in
  /// lyric order.
  List<_Line> _stageLines(int n) {
    final part = _part();
    final byText = <String, _Line>{};
    for (final l in part) {
      byText.putIfAbsent(QuizBuilder.clean(l.src.text), () => l);
    }
    // What a line can be asked at each meeting counts as much as the line itself.
    double worth(_Line l) =>
        _value(l) +
        (_canBlank(l, 1) ? 4 : -20) +
        (_canBlank(l, 2) || _canHalf(l, 5) || l.idioms.isNotEmpty ? 4 : 0) +
        (_canBuild(l) || _canSpeak(l) ? 4 : 0) +
        (l.chorus ? 6 : 0) +
        (_isSaved(l) ? 20 : 0) -
        // and words of this stage's Lv. to ask
        6 * [for (final i in l.content) _off(_key(l, i)), 1.0].reduce(min);
    List<_Line> rank(Iterable<_Line> ls) => [
          for (final (l, _) in [for (final l in ls) (l, worth(l))]..sort((a, b) => b.$2.compareTo(a.$2))) l,
        ];
    final ranked = rank(byText.values);
    // Lines of the rest of the song, when the part has too few that aren't saved.
    final texts = byText.keys.toSet();
    final outside = rank({
      for (final l in lines)
        if (!_isSaved(l) && !texts.contains(QuizBuilder.clean(l.src.text))) QuizBuilder.clean(l.src.text): l,
    }.values);
    final out = <_Line>[];
    final cap = (n - 1) ~/ 2;
    var saved = 0, chorus = 0;
    for (final (from, capped) in [(ranked, true), (outside, true), (ranked, false), (outside, false)]) {
      for (final l in from) {
        if (out.length == n) break;
        if (out.any((o) => QuizBuilder.clean(o.src.text) == QuizBuilder.clean(l.src.text))) continue;
        if (capped && (_isSaved(l) && saved >= cap || l.chorus && chorus >= 2)) continue;
        out.add(l);
        if (_isSaved(l)) saved++;
        if (l.chorus) chorus++;
      }
    }
    // A blank opens the stage: the first line has to have one.
    out.sort((a, b) => a.src.index.compareTo(b.src.index));
    final opener = out.indexWhere((l) => _canBlank(l, 1));
    if (opener > 0) out.insert(0, out.removeAt(opener));
    return out;
  }

  /// The lines of this stage's part of the song.
  List<_Line> _part() {
    if (level == 3) return lines;
    final part = level == 1 ? lines.sublist(0, _cut) : lines.sublist(_cut);
    // Too little to ask there: the whole song.
    return {for (final l in part) QuizBuilder.clean(l.src.text)}.length < 4 ? lines : part;
  }

  /// Where stage 2's part starts: the first verse ends with the first chorus that ends a third of
  /// the way in or later; a song without one is cut in half.
  late final int _cut = () {
    final n = lines.length;
    for (var i = 0; i < n; i++) {
      if (!lines[i].chorus) continue;
      var j = i;
      // A chorus may have a line of its own in it.
      while (j + 1 < n && (lines[j + 1].chorus || j + 2 < n && lines[j + 2].chorus)) {
        j++;
      }
      if (j + 1 >= n * 0.3 && j + 1 <= n * 0.75) return j + 1;
      i = j;
    }
    return (n / 2).ceil();
  }();

  /// A question of kind [k] on line [l] only, or null when the line has none.
  QuizQuestion? _at(_Line l, QuizKind k) {
    _only = [l];
    try {
      return _one(k);
    } finally {
      _only = null;
    }
  }

  List<_Line>? _only;
  Iterable<_Line> get _pool => _only ?? lines;

  // ── One kind only, by Lv. ──

  /// The Lv. of a word as it stands in a line; without a dictionary a guess from its length. Null for
  /// a word no level file has.
  int? _lv(_Line l, int i) => lookup == null ? min(30, l.tokens[i].word.length * 2) : l.infos[i]?.level;

  /// The two hardest words of a line speak for it. Small words (the, 너) count as Lv. 1.
  int _lineLv(_Line l) {
    final all = [for (final i in l.words) (l.content.contains(i) ? _lv(l, i) : null) ?? 1]..sort((a, b) => b - a);
    return ((all[0] + all[1]) / 2).round();
  }

  bool _canBlank(_Line l, int n) => l.pairable && l.words.length >= n + 2;
  bool _canHalf(_Line l, int words) =>
      l.foreign > 0.5 && l.whole && !l.rude && l.pairable && l.words.length >= (l.japanese ? 4 : words) && _hasTranslation(l);
  bool _canBuild(_Line l) => l.foreign > 0.5 && l.whole && !l.rude && l.allWords.length <= 7 && _hasTranslation(l);
  bool _canSpeak(_Line l) =>
      l.foreign == 1 &&
      l.whole &&
      !l.rude &&
      l.words.length <= 8 &&
      l.words.every((i) => QuizBuilder._latin.hasMatch(l.tokens[i].word) || QuizBuilder._hangul.hasMatch(l.tokens[i].word) || l.japanese);

  /// Everything of kind [k] the song can ask, with its Lv.: the same key is the same question to the
  /// learner (a word in several lines, two words of one line).
  List<({String key, int lv, _Line line, List<int> slots})> _items(QuizKind k) {
    ({String key, int lv, _Line line, List<int> slots}) whole(_Line l) => (key: '${l.src.index}', lv: _lineLv(l), line: l, slots: const []);
    return [
      for (final l in lines)
        ...switch (k) {
          QuizKind.meaning || QuizKind.pairs => [
              for (final i in l.content)
                if (l.infos[i] case final info? when info.level != null && info.meanings.isNotEmpty && info.sure)
                  (key: info.headword, lv: info.level!, line: l, slots: [i]),
            // idioms come up as words do (QA, 2026-12-22)
            if (k == QuizKind.meaning)
              for (final x in l.idioms)
                if (x.idiom.meanings.isNotEmpty && x.idiom.sure) (key: x.idiom.key, lv: x.idiom.level ?? _lineLv(l), line: l, slots: x.places),
            ],
          QuizKind.blank || QuizKind.listenBlank || QuizKind.write => [
              if (_canBlank(l, 1))
                for (final i in l.content)
                  if (_lv(l, i) case final lv?) (key: _key(l, i), lv: lv, line: l, slots: [i]),
            ],
          QuizKind.blanks => [
              if (_canBlank(l, 2))
                for (final (n, i) in l.content.indexed)
                  for (final j in l.content.skip(n + 1))
                    if (_key(l, i) != _key(l, j))
                      if ((_lv(l, i), _lv(l, j)) case (final a?, final b?))
                        (key: '${l.src.index}', lv: ((a + b) / 2).round(), line: l, slots: [i, j]),
            ],
          QuizKind.half => [if (_canHalf(l, 5)) whole(l)],
          QuizKind.build => [if (_canBuild(l)) whole(l)],
          QuizKind.speak || QuizKind.echo => [if (_canSpeak(l)) whole(l)],
          QuizKind.listen => [if (_canBuild(l)) whole(l)],
          QuizKind.next => [if (_canNext(l)) whole(l)],
          QuizKind.dictate => [if (_canDictate(l)) whole(l)],
          QuizKind.multiBlank => [if (_rowsAround(l) != null) whole(l)],
          QuizKind.grammarMeaning || QuizKind.grammarFind => [for (final h in _hitsOf(l)) (key: h.card.id, lv: h.card.level, line: l, slots: h.tokens)],
          QuizKind.idiom => [
              for (final x in l.idioms)
                if (x.idiom.sure && _canIdiom(l, x.places)) (key: x.idiom.key, lv: x.idiom.level ?? _lineLv(l), line: l, slots: x.places),
            ],
        },
    ];
  }

  /// Null when the song has nothing of this kind.
  List<QuizBand>? bandsOf(QuizKind k) {
    if (lines.length < 3 || lookup == null && (k == QuizKind.meaning || k == QuizKind.pairs)) return null;
    final levels = {for (final x in _items(k)) (x.key, x.lv)}.map((x) => x.$2).toList();
    if (levels.length < (k == QuizKind.pairs || k == QuizKind.meaning ? 4 : 1)) return null;
    return QuizBand.of(levels, known: lookup != null);
  }

  List<QuizQuestion> only(QuizKind k, int band) {
    final b = bandsOf(k)?[band];
    if (b == null) return const [];
    final items = _items(k).where((x) => x.lv >= b.from && x.lv <= b.to).toList()..shuffle(r);
    (int, int)? lv(int from, int to) => b.known ? (from, to) : null;
    if (k == QuizKind.pairs) return _boards({for (final x in items) x.key: x}.values.toList(), lv);

    final out = <QuizQuestion>[];
    final asked = <String>{};
    // First every word or line once; a second blank pair of the same line only when those run out.
    for (final again in [false, if (k == QuizKind.blanks) true]) {
      for (final x in items) {
        if (out.length == QuizBuilder.perKind) break;
        if (asked.contains(x.key) != again || _seen.contains('${x.key} ${x.slots}')) continue;
        // A word that comes up in several lines takes the one asked least, where its meaning shows.
        final same = k == QuizKind.blank || k == QuizKind.meaning ? items.where((y) => y.key == x.key) : [x];
        double cost(({String key, int lv, _Line line, List<int> slots}) y) => y.line.used * 2.0 + (y.line.said.containsAll(y.slots) ? 0 : 1);
        final best = same.reduce((a, b) => cost(b) < cost(a) ? b : a);
        final q = _ask(k, best.line, best.slots, lv(best.lv, best.lv));
        if (q == null) continue;
        asked.add(x.key);
        _seen.add('${x.key} ${x.slots}');
        out.add(q);
      }
    }
    return out..shuffle(r);
  }

  QuizQuestion? _ask(QuizKind k, _Line l, List<int> slots, (int, int)? lv) {
    switch (k) {
      case QuizKind.blank || QuizKind.blanks:
        final others = _others(l, [for (final i in slots) l.tokens[i].word], k == QuizKind.blank ? min(level + 1, 3) : min(level, 2));
        return others.isEmpty ? null : _fillIn(k, l, slots, others, lv: lv);
      case QuizKind.half:
        return _askHalf(l, lv);
      case QuizKind.build:
        return _askBuild(l, {
          if (l.allWords.length >= (level == 1 ? 4 : (level == 2 ? 5 : 6))) 0,
          if (l.allWords.length >= (level == 1 ? 6 : 7) && level < 3) l.allWords.length ~/ 2,
        }, lv);
      case QuizKind.meaning:
        if (slots.length > 1) {
          final x = l.idioms.where((x) => x.places.join(' ') == slots.join(' ')).firstOrNull;
          if (x == null) return null;
          final info = _ofIdiom(x.idiom);
          final wrong = _otherMeanings(info, 3);
          return wrong.length < 3 ? null : _askIdiomMeaning(l, x, info, wrong, lv);
        }
        final wrong = _otherMeanings(l.infos[slots.single]!, 3);
        return wrong.length < 3 ? null : _askMeaning(l, slots.single, wrong, lv);
      case QuizKind.speak || QuizKind.echo:
        return _askSpeak(l, lv, kind: k);
      case QuizKind.listen:
        return _askListen(l, lv);
      case QuizKind.next:
        return _askNext(l, lv);
      case QuizKind.idiom:
        final x = l.idioms.where((x) => x.places.join(' ') == slots.join(' ')).firstOrNull;
        return x == null ? null : _askIdiom(l, x, lv);
      case QuizKind.pairs:
        return null; // [_boards]
      case QuizKind.listenBlank:
        return _askBlank(QuizKind.listenBlank, l, slots, lv);
      case QuizKind.write:
        return _askWrite(l, slots, lv);
      case QuizKind.dictate:
        return _askDictate(l, lv);
      case QuizKind.multiBlank:
        final rows = _rowsAround(l);
        return rows == null ? null : _askRows(l, rows, lv);
      case QuizKind.grammarMeaning || QuizKind.grammarFind:
        final h = _hitsOf(l).where((h) => h.tokens.join(' ') == slots.join(' ')).firstOrNull;
        return h == null ? null : (k == QuizKind.grammarMeaning ? _askGrammarMeaning(l, h, lv) : _askGrammarFind(l, h, lv));
    }
  }

  /// Boards of four words. Few words come back in other company, but no board comes twice.
  List<QuizQuestion> _boards(List<({String key, int lv, _Line line, List<int> slots})> words, (int, int)? Function(int, int) lv) {
    final used = {for (final w in words) w.key: 0};
    final boards = <String>{};
    final out = <QuizQuestion>[];
    for (var tries = 0; tries < QuizBuilder.perKind * 6 && out.length < QuizBuilder.perKind; tries++) {
      final order = [...words]..shuffle(r);
      order.sort((a, b) => used[a.key]!.compareTo(used[b.key]!));
      // Every other try mixes freely: the least used words alone could make the same boards again.
      if (tries.isOdd) order.shuffle(r);
      final picked = <({String key, int lv, _Line line, List<int> slots})>[];
      String meaning(({String key, int lv, _Line line, List<int> slots}) w) => w.line.infos[w.slots.single]!.meanings.first;
      for (final w in order) {
        if (picked.length == 4) break;
        if (picked.every((p) => !_alike(meaning(p), meaning(w)))) picked.add(w);
      }
      if (picked.length < 4) continue;
      if (!boards.add(([for (final w in picked) w.key]..sort()).join('|'))) continue;
      for (final w in picked) {
        used[w.key] = used[w.key]! + 1;
      }
      final levels = [for (final w in picked) w.lv];
      out.add(QuizQuestion(
        kind: QuizKind.pairs,
        lineIndex: -1,
        pairs: [for (final w in picked) (_pairWord(show(w.line.tokens[w.slots.single].word), w.line.infos[w.slots.single]!), meaning(w))],
        lv: lv(levels.reduce(min), levels.reduce(max)),
      ));
    }
    return out;
  }

  // ── A stage's questions ──

  QuizQuestion? _one(QuizKind k) => switch (k) {
        QuizKind.blank => _blank(1),
        QuizKind.blanks => _blank(2),
        QuizKind.build => _build(),
        QuizKind.half => _half(),
        QuizKind.pairs => _pairs(),
        QuizKind.meaning => _meaning(),
        QuizKind.speak => _speak(QuizKind.speak),
        QuizKind.echo => _speak(QuizKind.echo),
        QuizKind.listen => _listen(),
        QuizKind.next => _next(),
        QuizKind.idiom => _idiom(),
    QuizKind.listenBlank => _blank(1, kind: QuizKind.listenBlank),
    QuizKind.grammarMeaning => _grammarMeaning(),
    QuizKind.grammarFind => _grammarFind(),
    QuizKind.write => _write(),
    QuizKind.dictate => _dictate(),
    QuizKind.multiBlank => _multiBlank(),
      };

  /// How far a word is from the third of the song's words this stage asks: 0 inside it.
  double _off(String folded) {
    final rank = vocab[folded]?.rank ?? 0.5;
    // 하, 중, 상 of the song's words overlap a good deal, 하 and 상 too (QA, 2026-12-22).
    final (lo, hi) = const [(0.0, 0.55), (0.2, 0.8), (0.45, 1.0)][level - 1];
    return rank < lo ? lo - rank : max(0.0, rank - hi);
  }

  String _key(_Line l, int i) => QuizBuilder.fold(l.tokens[i].word);

  /// Chance weighs as much as the score: with less, a song's one best line came up in every quiz.
  double _value(_Line l) => l.score * 0.4 + r.nextDouble() * 8 - l.used * 5 + _savedBonus(l);

  /// Saved lines come up about once each over the three stages, each in its own stage, but they
  /// never make more than half a stage (QA, 2026-12-22).
  late final Map<int, int> _savedStage = () {
    // One of each part's saved lines in its own stage, the rest in stage 3, which asks the whole song.
    final stageOf = <String, int>{};
    final taken = <int>{};
    for (final l in lines) {
      final k = QuizBuilder.clean(l.src.text);
      if (!_isSaved(l) || stageOf.containsKey(k)) continue;
      final part = lines.indexOf(l) < _cut ? 1 : 2;
      stageOf[k] = taken.add(part) ? part : 3;
    }
    return {
      for (final l in lines)
        l.src.index: ?stageOf[QuizBuilder.clean(l.src.text)],
    };
  }();
  bool _isSaved(_Line l) => saved.contains(l.src.index) || _savedText.contains(QuizBuilder.clean(l.src.text));
  late final Set<String> _savedText = {
    for (final l in all)
      if (saved.contains(l.index)) QuizBuilder.clean(l.text),
  };
  double _savedBonus(_Line l) {
    final stage = _savedStage[l.src.index];
    if (stage == null) return 0;
    return stage == level && l.used == 0 ? 20 : 0;
  }

  bool _hasTranslation(_Line l) => translations.isEmpty || translations[l.src.index] != null;

  /// The best of [from] that makes a question not asked yet.
  QuizQuestion? _best<T>(Iterable<T> from, double Function(T) value, (String, QuizQuestion Function())? Function(T) make) {
    final ranked = [for (final x in from) (x, value(x))]..sort((a, b) => b.$2.compareTo(a.$2));
    for (final (x, _) in ranked) {
      final made = make(x);
      if (made == null || !_seen.add(made.$1)) continue;
      return made.$2();
    }
    return null;
  }

  /// A word whose meaning the translation shows comes first: it can be coloured there.
  double _blankCost(_Line l, int i) => _off(_key(l, i)) * 6 + (_asked.contains(_key(l, i)) ? 4 : 0) + (l.said.contains(i) ? 0 : 5);

  /// A or B; [kind] N hears its line with a word left out, among words that sound like it.
  QuizQuestion? _blank(int n, {QuizKind? kind}) {
    final k = kind ?? (n == 1 ? QuizKind.blank : QuizKind.blanks);
    double cost(_Line l, int i) => _blankCost(l, i);
    List<int> choose(_Line l) {
      final seen = <String>{};
      final c = {
        for (final i in l.content)
          if (seen.add(_key(l, i))) i: cost(l, i) + r.nextDouble() * 0.5,
      };
      final best = c.keys.toList()..sort((a, b) => c[a]!.compareTo(c[b]!));
      return best.take(n).toList()..sort();
    }

    final picks = {
      for (final l in _pool)
        if (l.pairable && l.words.length >= n + 2) l: choose(l),
    }..removeWhere((_, c) => c.length < n);

    return _best(picks.keys, (l) => _value(l) - picks[l]!.fold(0.0, (s, i) => s + cost(l, i)) / n, (l) {
      final slots = picks[l]!;
      if (k == QuizKind.listenBlank && (!_canHear(l) || _others(l, [l.tokens[slots.single].word], 3).length < 3)) return null;
      final answers = [for (final i in slots) l.tokens[i].word];
      // At most four to choose from (QA, 2026-12-22).
      final others = _others(l, answers, n == 1 ? min(level + 1, 3) : 2);
      if (others.isEmpty) return null;
      return ('${k == QuizKind.listenBlank ? 'hear' : 'fill'} ${l.src.index} $slots', () => _askBlank(k, l, slots, null));
    });
  }

  QuizQuestion _askBlank(QuizKind k, _Line l, List<int> slots, (int, int)? lv) {
    for (final i in slots) {
      _teach(l, i);
    }
    final answers = [for (final i in slots) l.tokens[i].word];
    if (k != QuizKind.listenBlank) return _fillIn(k, l, slots, _others(l, answers, k == QuizKind.blank ? min(level + 1, 3) : min(level, 2)), lv: lv);
    // N: heard, so the choices sound or look like the word (2×2); the translation comes after.
    final q = _fillIn(k, l, slots, _soundsLike(l, answers.single, 3), lv: lv);
    return QuizQuestion(kind: k, lineIndex: q.lineIndex, tokens: q.tokens, slots: q.slots, chips: q.chips, known: q.known, translation: q.translation, lv: lv);
  }

  /// 14: the line with the ones sung just before and after it, each with the word to leave out, or
  /// null when the three aren't there: lyric neighbours, three different lines, a word in each.
  List<(_Line, int)>? _rowsAround(_Line l) {
    final at = lines.indexOf(l);
    if (at < 1 || at + 1 >= lines.length) return null;
    final three = [lines[at - 1], l, lines[at + 1]];
    // Nothing sung between them: only empty lines (between verses) may come between.
    for (final x in all) {
      if (x.index > three[0].src.index && x.index < three[2].src.index && x.index != l.src.index && x.text.trim().isNotEmpty) return null;
    }
    if ({for (final x in three) QuizBuilder.clean(x.src.text)}.length < 3) return null;
    final out = <(_Line, int)>[];
    for (final x in three) {
      if (!_canBlank(x, 1)) return null;
      final c = [
        for (final i in x.content)
          if (_others(x, [x.tokens[i].word], 3).length == 3) i,
      ]..sort((a, b) => _blankCost(x, a).compareTo(_blankCost(x, b)));
      if (c.isEmpty) return null;
      out.add((x, c.first));
    }
    return out;
  }

  QuizQuestion? _multiBlank() => _best(
        [for (final l in _pool) if (_rowsAround(l) != null) l],
        (l) => _value(l),
        (l) => ('rows ${l.src.index}', () => _askRows(l, _rowsAround(l)!, null)),
      );

  QuizQuestion _askRows(_Line l, List<(_Line, int)> rows, (int, int)? lv) {
    final asked = <QuizQuestion>[];
    for (final (x, i) in rows) {
      _teach(x, i);
      asked.add(_fillIn(QuizKind.blank, x, [i], _others(x, [x.tokens[i].word], 3)));
    }
    final said = [for (final (x, _) in rows) translations[x.src.index]];
    return QuizQuestion(
      kind: QuizKind.multiBlank,
      lineIndex: l.src.index,
      tokens: l.tokens,
      rows: asked,
      translation: said.every((s) => s == null) ? null : [for (final s in said) s ?? ''].join('\n'),
      lv: lv,
    );
  }

  /// A line the voice can read: in the language learned, not too long.
  bool _canHear(_Line l) => l.foreign > 0.5 && l.whole && !l.rude && l.words.length <= 12;

  /// Words of the song that sound or look like [word]: the same first letter, a near length.
  List<String> _soundsLike(_Line l, String word, int count) {
    final inLine = {for (final t in l.tokens) QuizBuilder.fold(t.word)};
    final w = QuizBuilder.fold(word);
    final cost = <String, double>{
      for (final MapEntry(key: k, value: v) in vocab.entries)
        if (!inLine.contains(k) && k != w && k.isNotEmpty)
          v.shown:
              (k[0] == w[0] ? 0.0 : 4.0) +
              (k.length - w.length).abs() +
              (k.length > 1 && w.length > 1 && k.substring(k.length - 2) == w.substring(w.length - 2) ? -1.5 : 0) +
              r.nextDouble(),
    };
    final out = (cost.keys.toList()..sort((a, b) => cost[a]!.compareTo(cost[b]!))).take(count).toList();
    return out.length < count
        ? [
            ...out,
            ..._others(l, [word, ...out], count - out.length),
          ]
        : out;
  }

  void _teach(_Line l, int i) {
    final k = _key(l, i);
    _asked.add(k);
    if (l.infos[i] case final info? when info.meanings.isNotEmpty && info.sure) _taught[k] = (show(l.tokens[i].word), info);
  }

  QuizQuestion _fillIn(QuizKind kind, _Line l, List<int> slots, List<String> others, {(int, int)? lv}) {
    l.used++;
    return QuizQuestion(
      kind: kind,
      lineIndex: l.src.index,
      tokens: l.tokens,
      slots: slots,
      chips: [for (final i in slots) show(l.tokens[i].word), ...others]..shuffle(r),
      known: {
        for (final o in others)
          if (vocab[QuizBuilder.fold(o)]?.info case final info?) o: (o, info),
      },
      translation: translations[l.src.index],
      translationFirst: true,
      lv: lv,
    );
  }

  /// Words of the same song that could stand there: the same part of speech first, then a
  /// similar length, and never a word of the line itself.
  List<String> _others(_Line l, List<String> answers, int count) {
    final inLine = {for (final t in l.tokens) QuizBuilder.fold(t.word)};
    final infos = [for (final a in answers) vocab[QuizBuilder.fold(a)]?.info];
    final heads = {for (final i in infos) i?.headword};
    final cost = <String, double>{};
    for (final MapEntry(key: w, value: v) in vocab.entries) {
      if (inLine.contains(w) || (v.info != null && heads.contains(v.info!.headword))) continue;
      cost[v.shown] = [
            for (final (i, a) in answers.indexed) (infos[i]?.pos == v.info?.pos ? 0.0 : 3.0) + (a.length - v.shown.length).abs() +
                // 夢を with 空を, so that the particle doesn't tell
                (l.japanese && a[a.length - 1] != v.shown[v.shown.length - 1] ? 1.5 : 0),
          ].reduce(min) +
          r.nextDouble() * 2;
    }
    final out = (cost.keys.toList()..sort((a, b) => cost[a]!.compareTo(cost[b]!))).take(count).toList();
    if (answers.every((a) => QuizBuilder._latin.hasMatch(a))) {
      // Words of the line's own language: no "heart" beside corazón.
      final spanish = l.infos.isEmpty ? _spanishSong : l.infos.values.where((x) => x.language == 'es').length * 2 >= l.infos.length;
      for (final f in spanish ? const ['corazón', 'noche', 'sueño', 'cielo', 'tiempo', 'amor'] : const ['heart', 'night', 'dream', 'light', 'time', 'love']) {
        if (out.length >= count) break;
        if (!inLine.contains(f) && !out.contains(f)) out.add(f);
      }
    }
    if (l.japanese) {
      for (final f in const ['心が', '夢を', '空に', '光が', '風に', '夜は']) {
        if (out.length >= count) break;
        if (!inLine.contains(f) && !answers.any((a) => a.startsWith(f[0])) && !out.any((o) => o.startsWith(f[0]))) out.add(f);
      }
    }
    return out;
  }

  /// A whole line from its words: no more than seven, and none that doesn't belong. Stage 2 stays with the chorus, stage 3 takes as many other
  /// lines; a song that repeats little gives its short lines instead.
  QuizQuestion? _build() {
    if (level == 1 && _only == null) return null;
    final wantChorus = level == 2 || _builds < 1;
    return _best(
      _pool.where(_canBuild),
      (l) => _value(l) + (l.chorus == wantChorus ? 20 : 0) - (level == 2 ? l.words.length * 1.5 : 0),
      (l) => (
        'build ${l.src.index}',
        () {
          _builds++;
          // A lyric's translation is free, so it can't tell every word: a longer line gives one or two.
          final n = l.allWords.length;
          return _askBuild(l, {if (n >= 5) 0, if (n >= 7) n ~/ 2}, null);
        }
      ),
    );
  }

  QuizQuestion _askBuild(_Line l, Set<int> given, (int, int)? lv) =>
      _fillIn(QuizKind.build, l, [for (final (k, i) in l.allWords.indexed) if (!given.contains(k)) i], const [], lv: lv);

  /// The end of a line; its start is given. In stage 1 the last two or three words.
  QuizQuestion? _half() => _best(
        _pool.where((l) => _canHalf(l, level == 1 ? 5 : 6)),
        (l) => _value(l) + (level == 1 ? (l.chorus ? 4 : 0) : (l.words.length >= 10 ? 4 : 0)),
        (l) => ('half ${l.src.index}', () => _askHalf(l, null)),
      );

  QuizQuestion _askHalf(_Line l, (int, int)? lv) {
    final n = min(level == 1 ? 3 : 4, l.words.length - (l.japanese ? 2 : 3));
    final slots = l.words.sublist(l.words.length - n);
    return _fillIn(QuizKind.half, l, slots, _others(l, [for (final i in slots) l.tokens[i].word], n == 2 || level == 3 ? 1 : 0), lv: lv);
  }

  /// F: four meanings, one the word's (2×2). Idioms come up as words do (QA, 2026-12-22).
  QuizQuestion? _meaning() {
    if (lookup == null) return null;
    return _best(
      [
        for (final l in _pool) ...[
          for (final i in l.content) (l, i, null),
          for (final x in l.idioms) (l, -1, x),
        ],
      ],
      (x) {
        final k = x.$3 == null ? _key(x.$1, x.$2) : QuizBuilder.fold(x.$3!.idiom.key);
        final said = x.$3 == null ? x.$1.said.contains(x.$2) : vocab[k]?.said ?? false;
        // Stage 1 asks again the words its blanks asked, to learn them by heart.
        final again = _asked.contains(k) ? (level == 1 ? 8 : -5) : 0;
        return r.nextDouble() * 2 + (said ? 10 : 0) + again - _off(k) * 12 - x.$1.used * 2;
      },
      (x) {
        final (l, i, idiom) = x;
        final info = idiom == null ? l.infos[i] : _ofIdiom(idiom.idiom);
        if (info == null || info.meanings.isEmpty || !info.sure) return null;
        final wrong = _otherMeanings(info, 3);
        if (wrong.length < 3) return null;
        return ('meaning ${info.headword}', () => idiom == null ? _askMeaning(l, i, wrong, null) : _askIdiomMeaning(l, idiom, info, wrong, null));
      },
    );
  }

  QuizQuestion _askIdiomMeaning(_Line l, ({QuizIdiom idiom, List<int> places}) x, QuizWord info, Map<String, (String, QuizWord)> wrong, (int, int)? lv) {
    l.used++;
    final k = QuizBuilder.fold(x.idiom.key);
    _asked.add(k);
    _taught[k] = (x.idiom.key, info);
    return QuizQuestion(
      kind: QuizKind.meaning,
      lineIndex: l.src.index,
      tokens: l.tokens,
      slots: const [],
      prompt: x.idiom.key,
      options: [info.meanings.first, ...wrong.keys]..shuffle(r),
      answer: info.meanings.first,
      known: wrong,
      translation: translations[l.src.index],
      lv: lv,
      idiomMeanings: info.meanings,
    );
  }

  QuizQuestion _askMeaning(_Line l, int i, Map<String, (String, QuizWord)> wrong, (int, int)? lv) {
    l.used++;
    _teach(l, i);
    final meaning = l.infos[i]!.meanings.first;
    return QuizQuestion(
      kind: QuizKind.meaning,
      lineIndex: l.src.index,
      tokens: l.tokens,
      prompt: show(l.tokens[i].word),
      options: [meaning, ...wrong.keys]..shuffle(r),
      answer: meaning,
      known: wrong,
      translation: translations[l.src.index],
      lv: lv,
    );
  }

  bool _alike(String a, String b) {
    if (target == 'ja') return japaneseMeaningsAlike(a, b);
    if (target != 'es') return a.contains(b) || b.contains(a);
    // Spanish: by whole words, as ver is in verano and ir in decir
    Set<String> words(String s) => {for (final w in s.toLowerCase().split(RegExp(r'[^\p{L}]+', unicode: true))) if (w.length > 2) w};
    return a == b || words(a).intersection(words(b)).isNotEmpty;
  }

  /// Meanings of the song's other words that this word doesn't have, each with its word.
  Map<String, (String, QuizWord)> _otherMeanings(QuizWord word, int count) {
    final pool = [
      for (final v in vocab.values)
        if (v.info case final i? when i.headword != word.headword && i.meanings.isNotEmpty) (v.shown, i, v.said),
    ]..shuffle(r);
    // The same part of speech first, and of those the meanings that are plain in their lines.
    int rank((String, QuizWord, bool) p) => (p.$2.pos == word.pos ? 0 : 2) + (p.$3 ? 0 : 1);
    final out = <String, (String, QuizWord)>{};
    for (var k = 0; k < 4; k++) {
      for (final p in pool.where((p) => rank(p) == k)) {
        if (out.length >= count) return out;
        final m = p.$2.meanings.first;
        if (p.$2.meanings.any((x) => word.meanings.any((y) => _alike(x, y))) || out.keys.any((o) => _alike(o, m))) continue;
        out[m] = (p.$1, p.$2);
      }
    }
    return out;
  }

  /// A line to say: seen (H) or heard first (L). Heard lines are the short ones in stage 1.
  QuizQuestion? _speak(QuizKind kind) => _best(
        _pool.where(_canSpeak),
        (l) => _value(l) - (kind == QuizKind.echo && level == 1 ? l.words.length : 0),
        (l) => ('speak ${l.src.index}', () => _askSpeak(l, null, kind: kind)),
      );

  QuizQuestion _askSpeak(_Line l, (int, int)? lv, {QuizKind kind = QuizKind.speak}) {
    l.used++;
    return QuizQuestion(
      kind: kind,
      lineIndex: l.src.index,
      tokens: l.tokens,
      translation: translations[l.src.index],
      translationFirst: true,
      lv: lv,
    );
  }

  /// K: a line read aloud, put together from its words. Short lines first in stage 1; a long one
  /// gives its first half (상).
  QuizQuestion? _listen() => _best(
        _pool.where((l) => _canBuild(l) || _canHalf(l, 6)),
        (l) => _value(l) - (level == 1 ? l.words.length * 1.5 : 0),
        (l) => ('listen ${l.src.index}', () => _askListen(l, null)),
      );

  QuizQuestion _askListen(_Line l, (int, int)? lv) {
    final n = l.allWords.length;
    final from = n > 7 ? n ~/ 2 : 0;
    final q = _fillIn(QuizKind.listen, l, l.allWords.sublist(from), const [], lv: lv);
    return QuizQuestion(
      kind: QuizKind.listen,
      lineIndex: q.lineIndex,
      tokens: q.tokens,
      slots: q.slots,
      chips: q.chips,
      known: q.known,
      translation: q.translation,
      lv: lv,
    );
  }

  /// J: the two lines before, then which line comes next, of two; the user then sings it.
  bool _canNext(_Line l) => _before(l).length == 2 && _canSpeak(l) && _nextDecoy(l) != null;

  /// The two lines sung just before [l], with words to them, not only ad-libs.
  List<String> _before(_Line l) {
    final out = <String>[];
    for (final x in all.reversed.where((x) => x.index < l.src.index)) {
      if (out.length == 2) break;
      final ws = x.text.trim().split(RegExp(r'\s+')).where((w) => QuizToken.of(w).isWord && !QuizBuilder.adLib(QuizToken.of(w).word));
      if (ws.isEmpty) continue;
      out.insert(0, QuizToken.shown(x.text.trim()));
    }
    return out;
  }

  /// Another line of the song that could follow, not the same text.
  String? _nextDecoy(_Line l) {
    final others = [
      for (final x in lines)
        if (QuizBuilder.clean(x.src.text) != QuizBuilder.clean(l.src.text) && !_before(l).any((b) => QuizBuilder.clean(b) == QuizBuilder.clean(x.src.text))) x,
    ];
    if (others.isEmpty) return null;
    others.sort((a, b) => (a.words.length - l.words.length).abs().compareTo((b.words.length - l.words.length).abs()));
    return QuizToken.shown(others[r.nextInt(min(3, others.length))].src.text.trim());
  }

  QuizQuestion? _next() => _best(
        _pool.where(_canNext),
        (l) => _value(l) + (l.chorus ? 3 : 0),
        (l) => ('next ${l.src.index}', () => _askNext(l, null)!),
      );

  QuizQuestion? _askNext(_Line l, (int, int)? lv) {
    final decoy = _nextDecoy(l);
    if (decoy == null) return null;
    l.used++;
    final answer = QuizToken.shown(l.src.text.trim());
    return QuizQuestion(
      kind: QuizKind.next,
      lineIndex: l.src.index,
      tokens: l.tokens,
      before: _before(l),
      options: [answer, decoy]..shuffle(r),
      answer: answer,
      translation: translations[l.src.index],
      lv: lv,
    );
  }

  /// M: an idiom's two or three words left out; its meaning is marked in the translation.
  bool _canIdiom(_Line l, List<int> places) => places.length >= 2 && places.length <= 3 && l.pairable && !l.rude;

  QuizQuestion? _idiom() {
    if (lookup == null) return null;
    final items = [
      for (final l in _pool)
        for (final x in l.idioms)
          if (x.idiom.sure && _canIdiom(l, x.places)) (l, x),
    ];
    return _best(
      items,
      (x) => _value(x.$1) - (_asked.contains(QuizBuilder.fold(x.$2.idiom.key)) ? 6 : 0) - _off(QuizBuilder.fold(x.$2.idiom.key)) * 6,
      (x) => ('idiom ${x.$1.src.index} ${x.$2.idiom.key}', () => _askIdiom(x.$1, x.$2, null)),
    );
  }

  /// English phrases that can stand beside an idiom of the same length as its wrong choices.
  static const _phrases = [
    'used to', 'have to', 'want to', 'got to', 'going to', 'need to', 'all night', 'all day', 'right now', 'come on', 'let go',
    'give up', 'hold on', 'wake up', 'look at', 'turn around', 'so much', 'too much', 'let me', 'fall apart',
    'a lot of', 'in love with', 'all the time', 'out of time', 'on my mind', 'one more time', 'all night long',
  ];

  /// v3 04 (1/2): the idiom is one blank and the choices are idioms, as drawn; on an English line
  /// whose idiom's words stand together. Null where there aren't three others.
  QuizQuestion? _oneIdiomBlank(_Line l, ({QuizIdiom idiom, List<int> places}) x, (int, int)? lv) {
    final p = x.places;
    if (p.length < 2 || !_english(l)) return null;
    for (var k = 1; k < p.length; k++) {
      if (p[k] != p[k - 1] + 1) return null;
    }
    final words = [for (final i in p) l.tokens[i].word];
    final answer = show(words.join(' '));
    final key = QuizBuilder.fold(answer);
    final inLine = QuizBuilder.fold(l.src.text);
    final shared = {for (final w in words) QuizBuilder.fold(w)};
    final seen = <String>{key};
    final others = <(String, double)>[];
    void add(String o) {
      final f = QuizBuilder.fold(o);
      if (o.split(' ').length != words.length || !seen.add(f) || inLine.contains(f)) return;
      others.add((o, -o.split(' ').where((w) => shared.contains(QuizBuilder.fold(w))).length + r.nextDouble()));
    }

    for (final m in _pool) {
      for (final y in m.idioms) {
        add(y.idiom.key);
      }
    }
    for (final o in _phrases) {
      add(o);
    }
    if (others.length < 3) return null;
    others.sort((a, b) => a.$2.compareTo(b.$2));
    l.used++;
    final first = l.tokens[p.first], last = l.tokens[p.last];
    return QuizQuestion(
      kind: QuizKind.idiom,
      lineIndex: l.src.index,
      tokens: [...l.tokens.take(p.first), QuizToken(first.prefix, words.join(' '), last.suffix), ...l.tokens.skip(p.last + 1)],
      slots: [p.first],
      chips: [answer, for (final o in others.take(3)) o.$1]..shuffle(r),
      translation: translations[l.src.index],
      translationFirst: true,
      lv: lv,
      prompt: x.idiom.key,
      idiomMeanings: x.idiom.meanings,
    );
  }

  QuizQuestion _askIdiom(_Line l, ({QuizIdiom idiom, List<int> places}) x, (int, int)? lv) {
    _asked.add(QuizBuilder.fold(x.idiom.key));
    if (_oneIdiomBlank(l, x, lv) case final q?) return q;
    final others = _others(l, [for (final i in x.places) l.tokens[i].word], 4 - x.places.length);
    final q = _fillIn(QuizKind.idiom, l, x.places, others, lv: lv);
    return QuizQuestion(
      kind: QuizKind.idiom,
      lineIndex: q.lineIndex,
      tokens: q.tokens,
      slots: q.slots,
      chips: q.chips,
      known: q.known,
      translation: q.translation,
      translationFirst: true,
      lv: lv,
      prompt: x.idiom.key,
      idiomMeanings: x.idiom.meanings,
    );
  }

  // ── Grammar (G1, G2): the cards of a line, where the rule can tell where they are ──

  /// The hits of a line that say where they are, with the tokens they fall in.
  List<({GrammarCard card, List<int> tokens, String words})> _hitsOf(_Line l) {
    final text = l.src.text;
    // Where each token starts in the line as it is written.
    final starts = <int>[];
    var at = 0;
    for (final t in l.tokens) {
      final i = text.indexOf(t.raw, at);
      starts.add(i < 0 ? at : i);
      at = (i < 0 ? at : i) + t.raw.length;
    }
    return [
      for (final h in grammar[l.src.index] ?? const <GrammarHit>[])
        if ((h.start, h.end) case (final s?, final e?) when e > s)
          if ([
                for (final (i, t) in l.tokens.indexed)
                  if (starts[i] < e && starts[i] + t.raw.length > s) i,
              ]
              case final ts when ts.isNotEmpty)
            (card: h.card, tokens: ts, words: text.substring(s, e)),
    ];
  }

  /// A card the reader doesn't know yet, of about this stage's Lv.; then the easiest unknown one;
  /// then one they know.
  double _cardCost(GrammarCard c) {
    final known = knownGrammar.contains(c.id);
    final want = const [4, 10, 16][level - 1];
    return (known ? 100 : 0) + (c.level - want).abs() + r.nextDouble() * 2;
  }

  /// Meanings of other cards, none like this one's.
  List<String> _otherCardMeanings(GrammarCard card, int count) {
    final out = <String>[];
    for (final c in [...grammarCards]..shuffle(r)) {
      if (out.length == count) break;
      if (c.id == card.id || card.related.contains(c.id) || _sameMeaning(c.meaning, card.meaning) || out.any((o) => _sameMeaning(o, c.meaning))) continue;
      out.add(c.meaning);
    }
    return out;
  }

  bool _sameMeaning(String a, String b) {
    final x = a.toLowerCase(), y = b.toLowerCase();
    return x == y || x.contains(y) || y.contains(x);
  }

  /// An English line: its grammar is asked by rule (E1, E2), not by cards (12/31 draft).
  bool _english(_Line l) => QuizBuilder._latin.hasMatch(l.src.text) && !QuizBuilder._hangul.hasMatch(l.src.text) && !l.japanese;

  /// 06 (E1) on an English line for a Korean reader: a verb's form, the translation's tense the hint.
  QuizQuestion? _verbForm() => _best(
    [
      for (final l in _pool)
        if (target == 'ko' && _english(l) && l.pairable && l.words.length >= 3)
          for (final i in l.words)
            if (l.infos[i] case final info? when info.pos == 'v' || info.pos == '동사' || info.pos.contains('verb'))
              if (QuizBuilder.verbForms(info.headword) case final forms when forms.toSet().length == 4 && forms.contains(QuizBuilder.fold(l.tokens[i].word))) (l, i, forms),
    ],
    (x) => _value(x.$1) - _blankCost(x.$1, x.$2) * 0.3,
    (x) => ('verb ${x.$1.src.index} ${x.$2}', () {
          final (l, i, forms) = x;
          final w = QuizBuilder.fold(l.tokens[i].word);
          final q = _fillIn(QuizKind.grammarMeaning, l, [i], [for (final f in forms) if (f != w) f]);
          return q;
        }),
  );

  /// 07 (E2) on an English line: a small word (in, the) among its own kind.
  QuizQuestion? _smallWord() => _best(
    [
      for (final l in _pool)
        if (target == 'ko' && _english(l) && l.pairable && l.words.length >= 4)
          for (final i in l.words)
            for (final set in QuizBuilder.smallWordSets)
              if (set.contains(QuizBuilder.fold(l.tokens[i].word))) (l, i, set),
    ],
    (x) => _value(x.$1) + r.nextDouble(),
    (x) {
      final (l, i, set) = x;
      final inLine = {for (final t in l.tokens) QuizBuilder.fold(t.word)};
      final others = ([for (final w in set) if (!inLine.contains(w)) w]..shuffle(r)).take(3).toList();
      if (others.length < 3) return null;
      return ('small ${l.src.index} $i', () => _fillIn(QuizKind.grammarFind, l, [i], others));
    },
  );

  /// The ending a card stands for (-잖아 → 잖아), when it is written as it is.
  String? _ending(GrammarCard c) {
    final e = c.title.replaceAll(RegExp(r'^[\s\-~]+|[\s\-~]+$'), '');
    return RegExp(r'^[가-힣]{1,3}$').hasMatch(e) ? e : null;
  }

  /// 07 (K2) on a Korean line: the ending left out of its word, among other cards' endings.
  QuizQuestion? _koEnding() => _best(
    [
      for (final l in _pool)
        if (!_english(l))
          for (final h in _hitsOf(l))
            if (h.tokens.length == 1)
              if (_ending(h.card) case final e? when l.tokens[h.tokens.single].word.endsWith(e) && l.tokens[h.tokens.single].word.length > e.length) (l, h, e),
    ],
    (x) => -_cardCost(x.$2.card) * 2 + _value(x.$1) * 0.2,
    (x) {
      final (l, h, e) = x;
      final others = <String>[];
      for (final c in [...grammarCards]..shuffle(r)) {
        final o = _ending(c);
        if (others.length == 3) break;
        if (o != null && o != e && !others.contains(o) && !e.endsWith(o) && !o.endsWith(e)) others.add(o);
      }
      if (others.length < 3) return null;
      return ('ending ${l.src.index} ${h.card.id}', () {
        l.used++;
        final i = h.tokens.single, t = l.tokens[i];
        final tokens = [
          ...l.tokens.take(i),
          QuizToken(t.prefix, t.word.substring(0, t.word.length - e.length), '', glued: t.glued),
          QuizToken('', e, t.suffix, glued: true),
          ...l.tokens.skip(i + 1),
        ];
        return QuizQuestion(
          kind: QuizKind.grammarFind,
          lineIndex: l.src.index,
          tokens: tokens,
          slots: [i + 1],
          chips: [e, ...others]..shuffle(r),
          translation: translations[l.src.index],
          translationFirst: true,
          grammar: h.card,
          marked: [i, i + 1],
        );
      });
    },
  );

  /// 06: the card meaning first, on any line the cards were found in (Korean, and English by
  /// en_grammar_ko); E1 only when no card fits (12/31).
  QuizQuestion? _grammarMeaning() => _cardMeaning() ?? _verbForm();

  /// 06 (K1): what the marked part means, by the line's grammar cards.
  QuizQuestion? _cardMeaning() => _best(
    [
      for (final l in _pool)
        for (final h in _hitsOf(l)) (l, h),
    ],
    (x) => -_cardCost(x.$2.card) * 2 + _value(x.$1) * 0.2,
    (x) => _otherCardMeanings(x.$2.card, 3).length < 3 ? null : ('grammar ${x.$1.src.index} ${x.$2.card.id}', () => _askGrammarMeaning(x.$1, x.$2, null)),
  );

  QuizQuestion _askGrammarMeaning(_Line l, ({GrammarCard card, List<int> tokens, String words}) h, (int, int)? lv) {
    l.used++;
    return QuizQuestion(
      kind: QuizKind.grammarMeaning,
      lineIndex: l.src.index,
      tokens: l.tokens,
      prompt: h.words,
      options: [h.card.meaning, ..._otherCardMeanings(h.card, 3)]..shuffle(r),
      answer: h.card.meaning,
      translation: translations[l.src.index],
      lv: lv,
      grammar: h.card,
      marked: h.tokens,
    );
  }

  QuizQuestion? _grammarFind() => _smallWord() ?? _koEnding();

  /// The old G2: the card on top, the line's words to tap; the one the card is in is right. Not
  /// asked now (07 is K2 and E2, 12/31), kept for when Jun makes the grammar questions.
  // ignore: unused_element
  QuizQuestion? _cardFind() => _best(
    [
      for (final l in _pool)
        if (l.tokens.length >= 3)
          for (final h in _hitsOf(l))
            if (h.tokens.length == 1) (l, h),
    ],
    (x) => -_cardCost(x.$2.card) * 2 + _value(x.$1) * 0.2,
    (x) => ('find ${x.$1.src.index} ${x.$2.card.id}', () => _askGrammarFind(x.$1, x.$2, null)),
  );

  QuizQuestion _askGrammarFind(_Line l, ({GrammarCard card, List<int> tokens, String words}) h, (int, int)? lv) {
    l.used++;
    return QuizQuestion(
      kind: QuizKind.grammarFind,
      lineIndex: l.src.index,
      tokens: l.tokens,
      prompt: '${h.card.title} · ${h.card.meaning}',
      options: [for (final t in l.tokens) t.raw],
      answer: l.tokens[h.tokens.first].raw,
      translation: translations[l.src.index],
      lv: lv,
      grammar: h.card,
      marked: h.tokens,
    );
  }

  // ── Writing (W1, W2) ──

  /// W1: one word of the line to write, its translation shown.
  QuizQuestion? _write() => _best(
    [
      for (final l in _pool)
        if (l.pairable && l.words.length >= 3)
          for (final i in l.content)
            if (QuizBuilder.clean(l.tokens[i].word).length >= 2) (l, i),
    ],
    (x) => _value(x.$1) - _blankCost(x.$1, x.$2) + (_asked.contains(_key(x.$1, x.$2)) ? 3 : 0),
    (x) => ('write ${x.$1.src.index} ${x.$2}', () => _askWrite(x.$1, [x.$2], null)),
  );

  QuizQuestion _askWrite(_Line l, List<int> slots, (int, int)? lv) {
    l.used++;
    final i = slots.single;
    _teach(l, i);
    final word = show(l.tokens[i].word);
    final pieces = _letters(word);
    // Two that don't belong, from the song's other words.
    final spare = [for (final v in vocab.values) ..._letters(v.shown)]..shuffle(r);
    final extra = <String>[];
    for (final p in spare) {
      if (extra.length == 2) break;
      if (!pieces.contains(p) && !extra.contains(p)) extra.add(p);
    }
    return QuizQuestion(
      kind: QuizKind.write,
      lineIndex: l.src.index,
      tokens: l.tokens,
      typed: slots,
      chips: [...pieces, ...extra]..shuffle(r),
      translation: translations[l.src.index],
      translationFirst: true,
      lv: lv,
    );
  }

  /// What a word is written with: its letters, or its syllables in Korean and Japanese.
  static List<String> _letters(String word) => [
    for (final c in word.runes.map(String.fromCharCode))
      if (RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(c)) c.toLowerCase(),
  ];

  /// W2: the line read aloud, two or three words in a row of it to write.
  bool _canDictate(_Line l) => _canHear(l) && l.words.length >= 4;

  QuizQuestion? _dictate() =>
      _best(_pool.where(_canDictate), (l) => _value(l) - (l.words.length > 8 ? 3 : 0), (l) => ('dictate ${l.src.index}', () => _askDictate(l, null)!));

  QuizQuestion? _askDictate(_Line l, (int, int)? lv) {
    final ws = l.words;
    final n = ws.length >= 7 ? 3 : 2;
    // The run with the most words worth asking.
    var best = 0, most = -1.0;
    for (var s = 0; s + n <= ws.length; s++) {
      final run = ws.sublist(s, s + n);
      if (run.last - run.first != n - 1) continue; // in a row, nothing in brackets between
      final worth = run.where(l.content.contains).length + r.nextDouble() * 0.5;
      if (worth > most) (best, most) = (s, worth);
    }
    if (most < 1) return null;
    l.used++;
    final typed = ws.sublist(best, best + n);
    for (final i in typed) {
      if (l.content.contains(i)) _teach(l, i);
    }
    return QuizQuestion(
      kind: QuizKind.dictate,
      lineIndex: l.src.index,
      tokens: l.tokens,
      typed: typed,
      chips: [
        for (final i in typed) show(l.tokens[i].word),
        ..._others(l, [for (final i in typed) l.tokens[i].word], 1),
      ]..shuffle(r),
      translation: translations[l.src.index],
      lv: lv,
    );
  }

  /// A word on a pairs board: Korean in its dictionary form (보니 → 보다, 친구들이 → 친구), so that
  /// it matches a meaning and not its endings (QA, 2026-12-22).
  static String _pairWord(String shown, QuizWord info) => QuizBuilder._hangul.hasMatch(shown) || QuizBuilder._isJa(shown) ? info.headword : shown;

  /// Four words with their meanings: the ones this stage has asked, then others plain in their lines.
  QuizQuestion? _pairs() {
    if (lookup == null) return null;
    // Stage 1 goes over the words of the lines it has asked, to learn them by heart (QA, 2026-12-22).
    final seen = {
      for (final l in lines)
        if (l.used > 0) ...[for (final i in l.content) _key(l, i), for (final x in l.idioms) QuizBuilder.fold(x.idiom.key)],
    };
    final rest = [for (final k in vocab.keys) if (!_taught.containsKey(k)) k]..shuffle(r);
    final cost = {for (final k in rest) k: _off(k) * 4 + (vocab[k]!.said ? 0 : 3) + (!seen.contains(k) ? 20 : 0)};
    rest.sort((a, b) => cost[a]!.compareTo(cost[b]!));
    final heads = <String>{};
    final out = <(String, String)>[];
    for (final w in [
      ...[..._taught.values]..shuffle(r),
      for (final k in rest)
        if (vocab[k]!.info case final info? when info.meanings.isNotEmpty && info.sure) (vocab[k]!.shown, info),
    ]) {
      if (out.length == 4) break;
      final m = w.$2.meanings.first;
      if (out.any((p) => _alike(p.$2, m)) || heads.contains(w.$2.headword)) continue;
      heads.add(w.$2.headword);
      out.add((_pairWord(w.$1, w.$2), m));
    }
    if (out.length < 4 || !_seen.add('pairs')) return null;
    return QuizQuestion(kind: QuizKind.pairs, lineIndex: -1, pairs: out);
  }
}

/// One go at a stage: the questions, then the missed ones again. There is no failing; the first
/// try is what the score remembers.
class QuizRun {
  static const maxRetries = 2;

  final Random _r;
  final List<({QuizQuestion q, int attempt})> _queue;
  int _at = 0, _step = 0;
  int _total, _solved = 0, _counted = 0, _right = 0;
  int combo = 0, bestCombo = 0;
  bool answered = false;

  QuizRun(List<QuizQuestion> questions, {Random? rng})
      : _r = rng ?? Random(),
        _queue = [for (final q in questions) (q: q, attempt: 0)],
        _total = questions.length;

  bool get done => _at >= _queue.length;
  QuizQuestion get question => _queue[_at].q;

  /// The place of the question on screen, from 1, and how many there are with the second tries.
  int get number => _at + 1;
  int get count => _queue.length;

  /// The question on screen and those after it.
  List<QuizQuestion> get left => [for (final e in _queue.skip(_at)) e.q];

  /// New for every question shown, so it can key the question on screen.
  int get step => _step;
  bool get isRetry => _queue[_at].attempt > 0;
  double get progress => _total == 0 ? 1 : _solved / _total;

  /// How much faster the bar runs at the start than at the end.
  static const barCurve = 1.7;

  /// The bar on screen: quick at first, slower later, so the end looks near early on. A missed
  /// question doesn't count until its second try at the end, so the bar is full only with the very
  /// last answer, and it never goes back.
  double get bar => 1 - pow(1 - progress, barCurve).toDouble();

  int get counted => _counted;
  int get right => _right;

  /// First tries that were right, 0 to 100. A stage of only skipped questions scores 100.
  int get score => _counted == 0 ? 100 : (_right * 100 / _counted).round();

  /// [retry] false keeps a miss from coming back (a pairs board was finished anyway).
  void answer(bool ok, {bool retry = true}) {
    if (done || answered) return;
    answered = true;
    final (:q, :attempt) = _queue[_at];
    if (attempt == 0) {
      _counted++;
      if (ok) _right++;
    }
    combo = ok ? combo + 1 : 0;
    bestCombo = max(bestCombo, combo);
    if (!ok && retry && attempt < maxRetries) {
      _queue.add((q: q.again(_r), attempt: attempt + 1));
    } else {
      _solved++;
    }
  }

  void next() {
    if (done) return;
    _at++;
    _step++;
    answered = false;
  }

  /// Puts the questions of [fresh] in place of those not seen yet: the words have been checked since the quiz was
  /// made. What was asked already is not asked again, second tries stay, and there are never more than before.
  void renew(List<QuizQuestion> fresh) {
    if (done) return;
    String id(QuizQuestion q) => '${q.kind} ${q.lineIndex} ${q.prompt} ${q.slots}';
    final seen = {for (final e in _queue.take(_at + 1)) id(e.q)};
    final ahead = [for (final e in _queue.skip(_at + 1)) if (e.attempt == 0) e], again = [for (final e in _queue.skip(_at + 1)) if (e.attempt > 0) e];
    // From the same place on, so the quiz keeps getting harder; the first ones fill up what was asked already.
    final rest = [for (final q in [...fresh.skip(_at + 1), ...fresh.take(_at + 1)]) if (!seen.contains(id(q))) (q: q, attempt: 0)].take(ahead.length).toList();
    _queue.replaceRange(_at + 1, _queue.length, [...rest, ...again]);
    _total -= ahead.length - rest.length;
  }

  /// The question on screen goes away, at no cost.
  void skip() {
    if (!done) _drop(_at);
  }

  /// "지금은 말할 수 없어요": this and every later speaking question go away, at no cost.
  void skipSpeaking() {
    for (var i = _queue.length - 1; i >= _at; i--) {
      if (speakingKinds.contains(_queue[i].q.kind)) _drop(i);
    }
  }

  void _drop(int i) {
    _queue.removeAt(i);
    _total--;
    _step++;
    answered = false;
  }
}
