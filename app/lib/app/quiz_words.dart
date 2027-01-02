import '../core/dictionary.dart';
import '../core/es_dictionary.dart';
import '../core/japanese.dart';
import '../core/japanese_quiz.dart';
import '../core/models.dart';
import '../core/quiz.dart';
import '../core/quiz_check.dart';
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
  // Read in Spanish, a Japanese song has no meanings: it is asked by its lines.
  if (target == 'es' && song.where((l) => RegExp('[ぁ-ヿ一-鿿]').hasMatch(l) && !RegExp('[가-힣]').hasMatch(l)).length * 4 >= song.length) return null;
  // Nor does a Japanese reader learn a Japanese song by its few English words.
  if (target == 'ja' && song.where((l) => RegExp('[ぁ-ヿ]').hasMatch(l) && !RegExp('[가-힣]').hasMatch(l)).length * 4 >= song.length) return null;
  final useKo = hangul != null && Dictionaries.covers(hangul, target);
  final useEn = latin != null && Dictionaries.covers(latin, target);
  final useJa = target == 'ko' && song.any((l) => isJapaneseLine(l, song));
  if (!useKo && !useEn && !useJa) return null;
  try {
    final ko = useKo ? await dicts.ko(target) : null;
    final en = useEn && target != 'en' ? await dicts.en(target) : null;
    final ja = useJa ? JaQuiz(await dicts.ja()) : null;
    if (useJa) await dicts.level('の');
    // A song with Spanish in it: those words from the Spanish dictionary (QA #129).
    if (useEn) await dicts.guess().then<void>((_) {}, onError: (Object _) {});
    // Nor has a Spanish song meanings for a reader of Spanish, or of Japanese, who has no Spanish dictionary.
    if ((target == 'es' || target == 'ja') && (useEn && !dicts.guessRead || !useKo && dicts.songNow(song) == 'es')) return null;
    final es = useEn && target != 'es' && target != 'ja' && song.any((l) => dicts.voiceNow(l, song: song) == 'es') ? await dicts.es(target) : null;
    if (es != null) await dicts.level('a', language: 'es');
    // An English reader gets no meanings of English words, so without Korean or Spanish there are none.
    if (target == 'en' && !useKo && es == null) return null;
    // Read once here, so that levelNow below has them.
    if (useKo) await dicts.level('가');
    if (useEn) await dicts.level('a');
    // An English reader of a Spanish song knows its English words. A K-pop song goes by its letters.
    final koreanSong = song.where((l) => RegExp(r'[가-힣]').hasMatch(l)).length * 4 >= song.length;
    final ownEnglish = es != null && target == 'en' && !koreanSong;
    final known = <(String, String?, String?, String?), QuizWord?>{};
    return (word, translation, [before, after]) => known.putIfAbsent((QuizBuilder.fold(word), translation, before, after), () {
          if (ja != null && hasJapaneseLetters(word) && !RegExp(r'[가-힣]').hasMatch(word)) {
            return ja.lookup(word, translation, before, after, level: (w) => dicts.levelNow(w, language: 'ja'));
          }
          final korean = RegExp(r'[가-힣]').hasMatch(word);
          if (es != null && !korean && dicts.languageNow(word, song: song, line: '${before ?? ''} $word ${after ?? ''}') == 'es' && es.has(word)) {
            return _spanish(es, word, translation, before, after);
          }
          if (ownEnglish && !korean) {
            return dicts.languageNow(word, song: song, line: '${before ?? ''} $word ${after ?? ''}') == 'en' ? QuizWord.own(word, 'en') : null;
          }
          // A Spanish word in a song read in Spanish: the reader's own, never asked. Nor is it in Japanese, without a dictionary.
          if ((target == 'es' || target == 'ja') && !korean && dicts.languageNow(word, song: song, line: '${before ?? ''} $word ${after ?? ''}') == 'es') {
            return QuizWord.own(word, 'es');
          }
          final card = korean ? ko?.card(word, translation: translation, before: before) : en?.card(word, translation: translation);
          if (card == null || card.meanings.isEmpty) return null;
          final level = korean ? dicts.levelNow(card.headword) : dicts.levelNow(word, plain: true) ?? dicts.levelNow(card.headword, plain: true);
          // The idiom the word is part of in its line, whatever card comes first (QA, 2026-12-22).
          QuizIdiom? idiom;
          if (korean) {
            final found = ko?.idiomIn(word, before: before, after: after);
            if (found case (final key, final span)) {
              final at = ko!.lineIndex(ko.idioms[key]!, translation);
              idiom = (key: key, meanings: QuizWord.lineFirst(ko.idioms[key]!, at), span: span, level: dicts.levelNow(key), sure: QuizWord.sureIdiom(at, translation));
            }
          } else if (en != null && (before != null || after != null)) {
            final pre = (before ?? '').trim().isEmpty ? <String>[] : before!.trim().split(RegExp(r'\s+'));
            final post = (after ?? '').trim().isEmpty ? <String>[] : after!.trim().split(RegExp(r'\s+'));
            final phrase = en.card(word, translation: translation, before: before, after: after);
            if (phrase != null && phrase.span.isNotEmpty && phrase.meanings.isNotEmpty && pre.length + post.length > 0) {
              idiom = (key: phrase.headword, meanings: QuizWord.lineFirst(phrase.meanings, phrase.lineIndex), span: phrase.span, level: dicts.levelNow(phrase.headword, plain: true), sure: QuizWord.sureIdiom(phrase.lineIndex, translation));
            }
          }
          // "better not forget it was", 잊지 마: the words as they are, no idiom (Jun 1/2).
          if (idiom != null && !idiom.sure && card.lineIndex != null) idiom = null;
          return QuizWord.of(card, level, idiom: idiom, translation: translation);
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
    pos: es.kind(own.headword),
    meanings: QuizWord.lineFirst(own.meanings, own.lineIndex),
    sure: QuizWord.sureOf(own.meanings, own.lineIndex, translation),
    level: level(own.headword),
    language: 'es',
    // baby, sexy, normal: the same word in English gives its own meaning away
    content: !(es.english && own.meanings.first.toLowerCase().split(', ').contains(own.headword)) &&
        RegExp('명사|동사|형용사|부사').hasMatch(es.kind(own.headword).replaceAll('대명사', '')) && !RegExp('전치사|한정사').hasMatch(es.kind(own.headword)),
    idiom: phrase == null ? null : (key: phrase.headword, meanings: QuizWord.lineFirst(phrase.meanings, phrase.lineIndex), span: phrase.span, level: level(phrase.headword), sure: QuizWord.sureIdiom(phrase.lineIndex, translation)),
  );
}


/// How a word is named to the AI that checks it: a Japanese one by its base form, as its pieces are cut finely.
String _checkName(String word, QuizWord w) => w.idiom?.key ?? (w.language == 'ja' || hasJapaneseLetters(word) ? w.headword : QuizBuilder.fold(word));

/// What the quiz of a song can ask by its meaning, each with the meaning it would show. With [en], also the other
/// idioms its word cards show, with all their meanings.
List<CheckLine> wordsToCheck(QuizLookup base, List<LyricLine> lines, Map<int, String> translations, {EnDict? en}) {
  final seen = <String>{};
  final song = [for (final l in lines) QuizToken.shown(l.text)];
  return [
    for (final l in lines)
      if (l.text.trim().isNotEmpty && seen.add(QuizCheck.squash(l.text)))
        () {
          final ts = QuizToken.split(l.text);
          final items = <String, CheckItem>{};
          for (final (i, t) in ts.indexed) {
            final w = base(t.word, translations[l.index], QuizQuestion.textUpTo(ts, i), QuizQuestion.textAfter(ts, i));
            if (w == null || !w.content) continue;
            final (meanings, sure) = w.idiom == null ? (w.meanings, w.sure) : (w.idiom!.meanings, w.idiom!.sure);
            if (!sure || meanings.isEmpty) continue;
            final name = _checkName(t.word, w), key = QuizCheck.keyOf(l.text, name);
            items.putIfAbsent(key, () => CheckItem(key, name, meanings.first));
          }
          final text = QuizToken.shown(l.text);
          if (en != null && Dictionaries.instance.voiceNow(text, song: song) != 'es') {
            final words = text.trim().split(RegExp(r'\s+'));
            for (final (_, at) in en.phrases(words)) {
              final i = at.first;
              final card = en.card(words[i], translation: translations[l.index], before: words.take(i).join(' '), after: words.skip(i + 1).join(' '));
              if (card == null || card.span.length < 2) continue;
              final key = QuizCheck.keyOf(l.text, card.headword);
              items.putIfAbsent(key, () => CheckItem(key, card.headword, card.meanings.join(' / '), sure: card.lineIndex != null));
            }
          }
          return (text: QuizToken.join(ts).replaceAll(QuizToken.glue, ''), translation: translations[l.index], items: items.values.toList());
        }(),
  ];
}

/// The quiz's word lookup without the meanings the AI [check] found wrong: those words are not asked by their meaning.
QuizLookup withCheck(QuizLookup base, QuizCheck? check) {
  if (check == null || check.wrong.isEmpty) return base;
  return (word, translation, [before, after]) {
    final w = base(word, translation, before, after);
    if (w == null || before == null && after == null) return w;
    if (!check.wrong.contains(QuizCheck.keyOf('${before ?? ''}$word${after ?? ''}', _checkName(word, w)))) return w;
    final x = w.idiom;
    return QuizWord(
      headword: w.headword,
      pos: w.pos,
      meanings: w.meanings,
      level: w.level,
      content: w.content,
      reading: w.reading,
      language: w.language,
      sure: x != null && w.sure,
      idiom: x == null ? null : (key: x.key, meanings: x.meanings, span: x.span, level: x.level, sure: false),
    );
  };
}

/// The quiz's word lookup with what the AI explained of the song's lines (Jun 1/2): the meaning it found
/// goes before the dictionary's, and a word of an expression it picked ("foldin' up", "courtesy of") is
/// asked as the expression. [told] are the explained lines.
QuizLookup withExplanations(QuizLookup base, Iterable<(String line, Explanation explanation)> told) {
  final byLine = <String, List<Expression>>{
    for (final (line, e) in told)
      if (e.expressions.isNotEmpty) _squash(line): e.expressions,
  };
  if (byLine.isEmpty) return base;
  return (word, translation, [before, after]) {
    final own = base(word, translation, before, after);
    if (before == null && after == null) return own;
    final pieces = [
      for (final p in [...(before ?? '').split(_gaps), word, ...(after ?? '').split(_gaps)])
        if (p.isNotEmpty) p,
    ];
    final here = (before ?? '').split(_gaps).where((p) => p.isNotEmpty).length;
    final parts = [for (final p in pieces) _squash(p)];
    final line = parts.join();
    final found = byLine[line];
    if (found == null || parts[here].isEmpty) return own;
    final starts = <int>[];
    var at = 0;
    for (final p in parts) {
      starts.add(at);
      at += p.length;
    }
    for (final x in found) {
      final phrase = _squash(x.phrase);
      if (phrase.isEmpty || x.meaning.isEmpty) continue;
      for (var from = line.indexOf(phrase); from >= 0; from = line.indexOf(phrase, from + 1)) {
        final to = from + phrase.length;
        final span = [for (var i = 0; i < parts.length; i++) if (parts[i].isNotEmpty && starts[i] < to && starts[i] + parts[i].length > from) i];
        // "art" is not in "heart"; a Korean or Japanese piece may have more on it (눈치만)
        final whole = starts[span.first] == from && (starts[span.last] + parts[span.last].length == to || !_latin.hasMatch(parts[span.last]));
        if (!whole || !span.contains(here) || span.length > 5) continue;
        final meanings = [x.meaning, if (span.length == 1) ...?own?.meanings.where((m) => m != x.meaning)];
        if (span.length == 1) {
          return QuizWord(
            headword: own?.headword ?? word, pos: own?.pos ?? '', meanings: meanings, level: own?.level ?? x.level, reading: own?.reading, language: own?.language);
        }
        return QuizWord(
          headword: own?.headword ?? word,
          pos: own?.pos ?? '',
          meanings: own?.meanings ?? meanings,
          level: own?.level,
          content: own?.content ?? true,
          reading: own?.reading,
          language: own?.language,
          sure: own?.sure ?? false,
          idiom: (
            key: [for (final i in span) QuizToken.of(pieces[i]).word].join(_latin.hasMatch(phrase) || line.contains(RegExp('[가-힣]')) ? ' ' : ''),
            meanings: meanings,
            span: [for (final i in span) i - here],
            level: x.level,
            sure: true
          ),
        );
      }
    }
    return own;
  };
}

final _gaps = RegExp(r'\s+');
final _latin = RegExp('[a-z]');
String _squash(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]', unicode: true), '');
