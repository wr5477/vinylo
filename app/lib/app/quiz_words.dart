import '../core/es_dictionary.dart';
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
    // A song with Spanish in it: those words from the Spanish dictionary (QA #129).
    final song = [for (final l in lines) l.text];
    if (useEn) await dicts.guess().then<void>((_) {}, onError: (Object _) {});
    final es = useEn && song.any((l) => dicts.voiceNow(l, song: song) == 'es') ? await dicts.es() : null;
    if (es != null) await dicts.level('a', language: 'es');
    // Read once here, so that levelNow below has them.
    if (useKo) await dicts.level('가');
    if (useEn) await dicts.level('a');
    final known = <(String, String?, String?, String?), QuizWord?>{};
    return (word, translation, [before, after]) => known.putIfAbsent((QuizBuilder.fold(word), translation, before, after), () {
          final korean = RegExp(r'[가-힣]').hasMatch(word);
          if (es != null && !korean && dicts.languageNow(word, song: song, line: '${before ?? ''} $word ${after ?? ''}') == 'es' && es.has(word)) {
            return _spanish(es, word, translation, before, after);
          }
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

QuizWord? _spanish(EsDict es, String word, String? translation, String? before, String? after) {
  int? level(String w) => Dictionaries.instance.levelNow(w, language: 'es');
  final inLine = es.card(word, translation: translation, before: before ?? '', after: after ?? '');
  final phrase = inLine != null && inLine.span.length > 1 ? inLine : null;
  // the word's own card, the verb or noun told by the word before it
  final r = es.read(word, translation: translation, before: before);
  if (r.isEmpty) return null;
  final own = phrase == null ? inLine! : es.card(r.first.headword, translation: translation)!;
  return QuizWord(
    headword: own.headword,
    pos: own.pos,
    meanings: own.meanings,
    level: level(own.headword),
    language: 'es',
    content: RegExp('명사|동사|형용사|부사').hasMatch(own.pos.replaceAll('대명사', '')) && !RegExp('전치사|한정사').hasMatch(own.pos),
    idiom: phrase == null ? null : (key: phrase.headword, meanings: phrase.meanings, span: phrase.span, level: level(phrase.headword)),
  );
}
