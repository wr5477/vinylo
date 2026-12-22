import '../core/models.dart';
import '../core/quiz.dart';
import 'dictionaries.dart';

/// Reads the word-card dictionaries and levels [lines] need and gives the quiz its word lookup.
/// Null when no dictionary covers the song's languages or reading one failed: the quiz is then
/// made of lines and blanks only, without meanings.
Future<QuizLookup?> quizLookup(List<LyricLine> lines, String target) async {
  final text = lines.map((l) => l.text).join(' ');
  final hangul = RegExp(r'[가-힣]').stringMatch(text), latin = RegExp(r'[A-Za-z]').stringMatch(text);
  final dicts = Dictionaries.instance;
  final useKo = hangul != null && Dictionaries.covers(hangul, target);
  final useEn = latin != null && Dictionaries.covers(latin, target);
  if (!useKo && !useEn) return null;
  try {
    final ko = useKo ? await dicts.ko() : null;
    final en = useEn ? await dicts.en() : null;
    // Read once here, so that levelNow below has them.
    if (useKo) await dicts.level('가');
    if (useEn) await dicts.level('a');
    final known = <(String, String?, String?, String?), QuizWord?>{};
    return (word, translation, [before, after]) => known.putIfAbsent((QuizBuilder.fold(word), translation, before, after), () {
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
