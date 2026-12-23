import '../core/japanese.dart';
import '../core/japanese_quiz.dart';
import '../core/models.dart';
import '../core/quiz.dart';
import 'dictionaries.dart';

/// The lines and their 발음 as the quiz takes them: a Japanese line is parted into words, with a 발음 for
/// each where the line has one (QA #129). Others come back as they are.
Future<({List<LyricLine> lines, Map<int, String> readings})> quizText(List<LyricLine> lines, Map<int, String> readings, String target) async {
  final song = [for (final l in lines) l.text];
  if (target == 'ja' || !song.any((l) => isJapaneseLine(l, song))) return (lines: lines, readings: readings);
  final JaQuiz ja;
  try {
    ja = JaQuiz(await Dictionaries.instance.ja());
  } catch (_) {
    return (lines: lines, readings: readings);
  }
  QuizBuilder.japanese = (words: ja.pieces, sound: ja.sound);
  final sounds = {...readings};
  return (
    lines: [
      for (final l in lines)
        if (!isJapaneseLine(l.text, song))
          l
        else
          () {
            final parted = ja.line(l.text.trim());
            // The engine writes one 발음 for the whole line, spaced its own way.
            if (target == 'ko' && readings[l.index] != null) sounds[l.index] = ja.reading(parted) ?? readings[l.index]!;
            return LyricLine(songID: l.songID, index: l.index, text: parted, start: l.start, end: l.end, detectedLanguage: l.detectedLanguage);
          }(),
    ],
    readings: sounds,
  );
}

/// Reads the word-card dictionaries and levels [lines] need and gives the quiz its word lookup.
/// Null when no dictionary covers the song's languages or reading one failed: the quiz is then
/// made of lines and blanks only, without meanings.
Future<QuizLookup?> quizLookup(List<LyricLine> lines, String target) async {
  final text = lines.map((l) => l.text).join(' ');
  final song = [for (final l in lines) QuizToken.shown(l.text)];
  final hangul = RegExp(r'[가-힣]').stringMatch(text), latin = RegExp(r'[A-Za-z]').stringMatch(text);
  final dicts = Dictionaries.instance;
  final useKo = hangul != null && Dictionaries.covers(hangul, target);
  final useEn = latin != null && Dictionaries.covers(latin, target);
  final useJa = target == 'ko' && song.any((l) => isJapaneseLine(l, song));
  if (!useKo && !useEn && !useJa) return null;
  try {
    final ko = useKo ? await dicts.ko() : null;
    final en = useEn ? await dicts.en() : null;
    final ja = useJa ? JaQuiz(await dicts.ja()) : null;
    if (useJa) await dicts.level('の');
    // Read once here, so that levelNow below has them.
    if (useKo) await dicts.level('가');
    if (useEn) await dicts.level('a');
    final known = <(String, String?, String?, String?), QuizWord?>{};
    return (word, translation, [before, after]) => known.putIfAbsent((QuizBuilder.fold(word), translation, before, after), () {
          if (ja != null && hasJapaneseLetters(word) && !RegExp(r'[가-힣]').hasMatch(word)) {
            return ja.lookup(word, translation, before, after, level: (w) => dicts.levelNow(w, language: 'ja'));
          }
          final korean = RegExp(r'[가-힣]').hasMatch(word);
          final card = korean ? ko?.card(word, translation: translation, before: before) : en?.card(word, translation: translation);
          if (card == null || card.meanings.isEmpty) return null;
          final level = korean ? dicts.levelNow(card.headword) : dicts.levelNow(word) ?? dicts.levelNow(card.headword);
          // The idiom the word is part of in its line, whatever card comes first (QA, 2026-12-22).
          QuizIdiom? idiom;
          if (korean) {
            final found = ko?.idiom(word, before: before, after: after) ?? ko?.literalIdiom(word, before: before, after: after);
            if (found case (final key, final span)) {
              idiom = (key: key, meanings: ko!.idioms[key]!, span: span, level: dicts.levelNow(key));
            }
          } else if (en != null && (before != null || after != null)) {
            final pre = (before ?? '').trim().isEmpty ? <String>[] : before!.trim().split(RegExp(r'\s+'));
            final post = (after ?? '').trim().isEmpty ? <String>[] : after!.trim().split(RegExp(r'\s+'));
            final phrase = en.card(word, translation: translation, before: before, after: after);
            if (phrase != null && phrase.span.isNotEmpty && phrase.meanings.isNotEmpty && pre.length + post.length > 0) {
              idiom = (key: phrase.headword, meanings: phrase.meanings, span: phrase.span, level: dicts.levelNow(phrase.headword));
            }
          }
          return QuizWord.of(card, level, idiom: idiom);
        });
  } catch (_) {
    return null;
  }
}
