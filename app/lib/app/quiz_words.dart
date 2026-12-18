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
    final known = <(String, String?, String?), QuizWord?>{};
    return (word, translation, [before]) => known.putIfAbsent((QuizBuilder.fold(word), translation, before), () {
          final korean = RegExp(r'[가-힣]').hasMatch(word);
          final card = korean ? ko?.card(word, translation: translation, before: before) : en?.card(word, translation: translation);
          if (card == null || card.meanings.isEmpty) return null;
          final level = korean ? dicts.levelNow(card.headword) : dicts.levelNow(word) ?? dicts.levelNow(card.headword);
          return QuizWord.of(card, level);
        });
  } catch (_) {
    return null;
  }
}
