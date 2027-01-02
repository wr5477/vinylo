import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/dictionary.dart';
import '../core/en_grammar.dart';
import '../core/en_japanese.dart';
import '../core/en_spanish.dart';
import '../core/es_dictionary.dart';
import '../core/grammar.dart';
import '../core/ko_grammar.dart';
import '../core/ko_japanese.dart';
import '../core/ko_spanish.dart';
import '../core/models.dart';
import '../core/quiz.dart';
import '../core/quiz_check.dart';
import '../core/word_language.dart';
import '../core/japanese.dart';
import '../core/japanese_meaning.dart';

/// The word-card dictionaries in assets/dict, read on first use and kept (QA #124).
class Dictionaries {
  static final instance = Dictionaries._();
  Dictionaries._();

  Future<KoDict>? _ko;
  // Korean with Spanish meanings (ko_es), for songs translated into Spanish.
  Future<KoDict>? _koSpanish;
  // Korean with Japanese meanings (ko_ja), for songs translated into Japanese.
  Future<KoDict>? _koJapanese;
  // Korean grammar for readers of English (ko_grammar).
  Future<KoGrammar>? _koGrammar;
  Future<EnDict>? _en;
  // English grammar for readers of Korean (en_grammar_ko).
  Future<EnGrammar>? _enGrammar;
  EnGrammar? _enGrammarNow;
  // English with Spanish meanings (en_es), for songs translated into Spanish.
  Future<EnDict>? _enSpanish;
  // English with Japanese meanings (en_ja), for songs translated into Japanese.
  Future<EnDict>? _enJapanese;
  Future<Map<String, int>>? _enLevels, _koLevels;
  Map<String, int>? _enLevelsNow, _koLevelsNow;

  // Japanese (QA #129): its dictionary, word splitter and levels, read only once a Japanese line is open.
  Future<JaDict>? _ja;
  JaDict? _jaNow;
  Future<Map<String, int>>? _jaLevels;
  Map<String, int>? _jaLevelsNow;
  // Spanish (QA #129): its dictionary and levels, read only once a song has a Spanish word.
  Future<EsDict>? _es;
  EsDict? _esNow;
  // Its English meanings (es_en), for songs translated into English.
  Future<EsDict>? _esEnglish;
  EsDict? _esEnglishNow;
  Future<Map<String, int>>? _esLevels;
  Map<String, int>? _esLevelsNow;
  Future<WordLanguage>? _guess;
  WordLanguage? _guessNow;

  /// Tests hand in dictionaries already read, as the isolate that reads the assets does not run
  /// inside a widget test's fake time.
  @visibleForTesting
  void useForTests({KoDict? ko, KoGrammar? koGrammar, KoDict? koSpanish, KoDict? koJapanese, Map<String, int>? koLevels, EnDict? en, EnGrammar? enGrammar, EnDict? enSpanish, EnDict? enJapanese, EsDict? es, EsDict? esEnglish, WordLanguage? guess, Map<String, int>? enLevels, Map<String, int>? esLevels, JaDict? ja, Map<String, int>? jaLevels}) {
    if (ko != null) _ko = Future.value(ko);
    if (koGrammar != null) _koGrammar = Future.value(koGrammar);
    if (koSpanish != null) _koSpanish = Future.value(koSpanish);
    if (koJapanese != null) _koJapanese = Future.value(koJapanese);
    if (koLevels != null) _koLevels = Future.value(_koLevelsNow = koLevels);
    if (en != null) _en = Future.value(en);
    if (enGrammar != null) _enGrammar = Future.value(_enGrammarNow = enGrammar);
    if (enGrammar == null && en != null) _enGrammar = Future.value(_enGrammarNow = EnGrammar.empty(en));
    if (enSpanish != null) _enSpanish = Future.value(enSpanish);
    if (enJapanese != null) _enJapanese = Future.value(enJapanese);
    if (es != null) _es = Future.value(_esNow = es);
    if (esEnglish != null) _esEnglish = Future.value(_esEnglishNow = esEnglish);
    if (guess != null) _guess = Future.value(_guessNow = guess);
    if (enLevels != null) _enLevels = Future.value(_enLevelsNow = enLevels);
    if (esLevels != null) _esLevels = Future.value(_esLevelsNow = esLevels);
    if (ja != null) _ja = Future.value(_jaNow = ja);
    if (jaLevels != null) _jaLevels = Future.value(_jaLevelsNow = jaLevels);
  }

  static final _hangul = RegExp(r'[가-힣]');
  static final _latin = RegExp(r'[A-Za-z]');

  static bool latinWord(String word) => _latin.hasMatch(word) && !_hangul.hasMatch(word);

  /// Whether there may be a card for a lyric word when lines are translated into `target`: Korean words open
  /// the Korean-English card, or the Korean-Spanish one into Spanish, words in Latin letters one in the target language. Into Korean both do: a K-pop
  /// line mixes the two, and into Japanese too. Into English or Spanish the reader's own words have none; see [opens].
  static bool covers(String word, String target) =>
      const {'en', 'ko', 'es', 'ja'}.contains(target) && (_hangul.hasMatch(word) || _latin.hasMatch(word));

  /// Whether a word of a [song]'s [line] opens a card: one [covers] says a dictionary is there for. Of the
  /// words in Latin letters only the English ones have one in a song translated into Spanish or Japanese, and only the
  /// Spanish ones in a song translated into English; which those are is known once [guess] has been read,
  /// and until then none does.
  bool opens(String word, String target, {required Iterable<String> song, String? line}) =>
      covers(word, target) && (target == 'ko' || !latinWord(word) || languageNow(word, song: song, line: line) == (target == 'en' ? 'es' : 'en'));
  bool get guessRead => _guessNow != null;

  /// The language a whole [song] is in, when it is clearly one; see [WordLanguage.song].
  String? songNow(Iterable<String> song) => _guessNow?.song(song);

  /// Makes the card for a word once its dictionary is read. The card is made again with more
  /// context (the line's translation, then its explanation) as that arrives; null when no
  /// dictionary covers the word or none has a reading of it. [before] is the line's text up to the
  /// word: it tells 걸다 (기대 걸어) from 걷다 (길을 걸어). With [after], the text after it, an English
  /// word in a phrase (give you up) gets the phrase's card.
  /// [language] ('es', 'en') says how to read a word in Latin letters; see [languageOf]. Left out, it
  /// is read as English. With 'ja' the word is a Japanese one on its own; one in a line has [japaneseCard].
  /// With the song's [check], an idiom the AI found to be none in this line gives way to the word's card.
  Future<DictCard? Function(String? context)> cardMaker(String word, String target, {String? before, String? after, String? language, QuizCheck? check}) async {
    if (language == 'ja' && target == 'ko') {
      final d = await ja();
      return (c) => d.card(word, translation: c);
    }
    if (!covers(word, target)) return (_) => null;
    if (_hangul.hasMatch(word)) {
      final d = await ko(target);
      if (target == 'ja') return (c) => koEndingsInJapanese(d.card(word, translation: c, before: before, after: after));
      if (target == 'en') {
        // what the endings say, when the grammar can be read; the card does without if not
        final g = await grammar('ko', 'en').then<GrammarFinder?>((g) => g, onError: (Object _) => null);
        if (g is KoGrammar) return (c) => g.withPieces(d.card(word, translation: c, before: before, after: after), after: after);
      }
      return (c) => d.card(word, translation: c, before: before, after: after);
    }
    // the reader's own language, or one without a dictionary in it
    if (language == 'es' && (target == 'es' || target == 'ja')) return (_) => null;
    if (language == 'es') {
      final d = await es(target);
      // an English word in a Spanish line (baby) that the Spanish dictionary lacks: its English card
      if (d.has(word) || word.contains(' ')) return (c) => d.card(word, translation: c, before: after == null ? null : before, after: after);
    }
    if (target == 'en') return (_) => null; // an English word, or a Spanish one the dictionary lacks
    final d = await en(target);
    final literal = check == null || after == null ? null : (String idiom) => check.literal('${before ?? ''}$word$after', idiom);
    if (target == 'ko') {
      // should has its grammar card, if has the one of this line below its own
      final g = await _enGrammarOr();
      if (g != null) return (c) => g.of(d.card(word, translation: c, before: after == null ? null : before, after: after, literal: literal), word, translation: c, before: before, after: after);
    }
    return (c) => d.card(word, translation: c, before: after == null ? null : before, after: after, literal: literal);
  }

  /// The English grammar, or null when it can't be read: the word cards do without.
  Future<EnGrammar?> _enGrammarOr() => (_enGrammar ??= _loadEnGrammar()).then<EnGrammar?>((g) => g, onError: (Object _) => null);

  /// What finds the grammar cards of lines in [language] for readers of [target]; null when there are none.
  Future<GrammarFinder?> grammar(String language, String target) => switch ((language, target)) {
        ('ko', 'en') => _koGrammar ??= _loadKoGrammar(),
        ('en', 'ko') => _enGrammar ??= _loadEnGrammar(),
        _ => Future.value(null),
      };

  /// The grammar finder when it is loaded already, else null; it starts loading then.
  GrammarFinder? grammarNow(String language, String target) {
    final now = _grammarNow[(language, target)];
    if (now != null) return now;
    grammar(language, target).then((g) {
      if (g != null) _grammarNow[(language, target)] = g;
    }, onError: (Object _) {});
    return null;
  }

  final _grammarNow = <(String, String), GrammarFinder>{};

  /// The language of a [line]'s grammar cards by its letters, when it is one [grammar] may have cards for.
  static String? grammarLanguage(String line, String target) => switch (target) {
        'en' => _hangul.hasMatch(line) ? 'ko' : null,
        // it may still be Spanish, for which the finder has no cards
        'ko' => _latin.hasMatch(line) ? 'en' : null,
        _ => null,
      };

  Future<KoGrammar> _loadKoGrammar() async {
    try {
      final d = await ko();
      return KoGrammar.fromJson(decodeDictionary(await _read('assets/dict/ko_grammar.json.gz')), d);
    } catch (_) {
      _koGrammar = null;
      rethrow;
    }
  }

  Future<EnGrammar> _loadEnGrammar() async {
    try {
      final d = await en();
      // without its word list Spanish lines are told by the English words they lack
      await guess().then<void>((_) {}, onError: (Object _) {});
      return _enGrammarNow = EnGrammar.fromJson(decodeDictionary(await _read('assets/dict/en_grammar_ko.json.gz')), d, spanish: (line) => voiceNow(line, song: const []) == 'es');
    } catch (_) {
      _enGrammar = null;
      rethrow;
    }
  }

  /// A word's level, Lv.1 (easy) to Lv.30 (hard): Korean words by their dictionary form
  /// (사랑하다), a word that is a grammar of its own by its card (should), English words as written, lowercased (held has the level of hold). Null for a
  /// word no level file has. An idiom has its own level (see [levelIn]). From
  /// assets/dict/*_levels.json.gz (tools/dict/levels.py, idioms by tools/dict/idiom_levels.py).
  Future<int?> level(String word, {String? language}) async {
    if (_isJapanese(word, language)) return _levelJa(await (_jaLevels ??= _loadLevels('ja')), word);
    final ko = _hangul.hasMatch(word);
    if (!ko && language == 'es') {
      final d = _esEnglishNow ?? await es();
      if (d.levelIn(await (_esLevels ??= _loadLevels('es')), word) case final l?) return l;
    }
    if (!ko && language != 'es') {
      if ((await _enGrammarOr())?.levelOf(word) case final l?) return l;
    }
    final map = await (ko ? (_koLevels ??= _loadLevels('ko')) : (_enLevels ??= _loadLevels('en')));
    return levelIn(map, word, korean: ko);
  }

  /// The level the app's own files give an expression of an explanation: its own, else that of the word or idiom it is
  /// a form of (fell in love: fall in love), else of the grammar card it is (as if). Null when they have none, and
  /// the engine's guess is all there is. [meaning] helps to tell a Korean idiom.
  Future<int?> expressionLevel(String phrase, String target, {String? language, String? meaning}) async {
    final text = phrase.trim().replaceAll(RegExp(r"^[^\p{L}]+|[^\p{L}'’]+$", unicode: true), '');
    if (text.isEmpty) return null;
    try {
      if (await level(text, language: language) case final l?) return l;
      final words = text.split(RegExp(r'\s+'));
      final card = (await cardMaker(words.first, target, before: '', after: words.skip(1).join(' '), language: language))(meaning);
      // an idiom inside a longer expression is not the expression
      if (card != null && (words.length == 1 || (card.span.contains(0) && card.span.contains(words.length - 1)))) {
        if (await level(card.headword, language: language) case final l?) return l;
      }
      final grammarOf = language == 'es' || language == 'ja' ? null : grammarLanguage(text, target);
      if (grammarOf != null) {
        for (final h in (await grammar(grammarOf, target))?.find(text) ?? const <GrammarHit>[]) {
          if (h.start == 0 && h.end == text.length) return h.card.level;
        }
      }
    } catch (_) {
      // without the files the engine's guess stands
    }
    return null;
  }

  /// The words of a lyric [line] most worth learning, by the dictionaries alone: there while the AI works, and when it
  /// can't (Jun, 2026-12-30). The hardest [most] by level, in the line's order; of a line of easy words (love) two; a
  /// pronoun or the like (I, the) or a sung sound (oh) only when it has nothing else. Names, rude words and grammar cards,
  /// which have their own place, never.
  ///
  /// With a [translation], the words whose meaning it shows come alone; when there are none, a single one comes that is not
  /// [DictionaryPick.sure]: "crumb: 빵 부스러기" may be wrong in "left no crumbs", until the AI's takes its place.
  Future<List<DictionaryPick>> picks(String line, String target, {required List<String> song, String? translation, int most = 3, QuizCheck? check}) async {
    final found = <(int, DictionaryPick, int)>[]; // place, pick, how much it is worth: 3 most, 0 a sung sound
    final heads = <String>{};
    Future<void> add(int at, int end, String word, DictCard? card, {required bool start}) async {
      if (card == null || card.meanings.isEmpty || card.grammar != null || QuizBuilder.rude(word)) return;
      final pos = card.pos.split('/').first;
      if (_namePos.hasMatch(card.pos) || !heads.add(card.headword.toLowerCase())) return;
      final lang = card.language ?? SavedWord.scriptLanguage(card.headword) ?? 'en';
      final l = await level(card.headword, language: lang) ?? await level(word, language: lang);
      // a rare word with a capital inside the line is a name
      if (!start && (l == null || l >= 21) && RegExp('^[A-ZÀ-Þ]').hasMatch(word)) return;
      final worth = QuizBuilder.adLib(word) || _sungPos.hasMatch(pos)
          ? 0
          : (_smallPos.hasMatch(pos) || _shortened.hasMatch(word) && card.headword.contains(' ')) && (l ?? 0) < 6
              ? 1
              : (l ?? 0) < 3
                  ? 2
                  : 3;
      found.add((at, DictionaryPick(card, lang, l, start: at, end: end, sure: translation == null || card.lineIndex != null), worth));
    }

    Future<void> spaced(Iterable<RegExpMatch> words) async {
      final all = words.toList();
      final taken = <int>{}; // the words of a phrase found before: give … up
      for (final (i, m) in all.indexed) {
        final word = m[0]!.replaceAll(_wordEdge, '');
        if (word.isEmpty || taken.contains(i) || !covers(word, target)) continue;
        final language = await languageOf(word, song: song, line: line);
        if (target != 'ko' && !opens(word, target, song: song, line: line)) continue;
        final card = (await cardMaker(m[0]!, target, before: line.substring(0, m.start), after: line.substring(m.end), language: language, check: check))(translation);
        if (card != null && card.span.length > 1) taken.addAll([for (final d in card.span) i + d]);
        final last = card == null || card.span.length < 2 ? i : i + card.span.reduce((a, b) => a > b ? a : b);
        await add(m.start, all[last < all.length ? last : i].end, word, card, start: i == 0);
      }
    }

    if (target == 'ko' && hasJapaneseLetters(line) && isJapaneseLine(line, [line, ...song])) {
      final d = await ja();
      final read = d.line(line);
      for (final w in read.words) {
        if (w.kind == 'p' || latinWord(w.surface) || !d.knows(w, read)) continue;
        await add(w.start, w.end, w.surface, d.cardAt(line, w.start, translation: translation), start: true);
      }
      await spaced(RegExp(r"[A-Za-z][A-Za-z'’]*").allMatches(line));
    } else {
      await spaced(target == 'ja' ? wordsBesideJapanese(line) : RegExp(r'\S+').allMatches(line));
    }
    if (found.isEmpty) return const [];
    if (found.any((f) => f.$2.sure && f.$3 >= 2)) found.removeWhere((f) => !f.$2.sure);
    final top = found.map((f) => f.$3).reduce((a, b) => a > b ? a : b);
    final from = [for (final f in found) if (f.$3 == top) f]..sort((a, b) => (b.$2.level ?? 0).compareTo(a.$2.level ?? 0));
    final best = from.take(!from.first.$2.sure ? 1 : top == 3 ? most : top == 2 && most > 1 ? 2 : 1).toList()..sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final f in best) f.$2];
  }

  // Parts of speech as the dictionaries name them: codes in the Korean one, else words in the reader's language.
  static final _namePos = RegExp('고유명사|固有名詞|nombre propio|^name\$');
  static final _sungPos = RegExp(r'^(int|감탄사|間投詞|interjection|interjección)$');
  static final _shortened = RegExp("['’]"); // don't: do not
  static final _smallPos = RegExp(r'^(pn|bn|av|aa|pt|det|대명사|전치사|접속사|한정사|조동사|代名詞|前置詞|接続詞|限定詞|助動詞|pronoun|preposition|conjunction|determiner'
      r'|pronombre|preposición|conjunción|determinante|verbo auxiliar)$');
  static final _wordEdge = RegExp(r"^[^\p{L}'’]+|[^\p{L}'’]+$", unicode: true);

  /// A level for an expression that neither the app's files nor the engine gave one, so that every one shows one (Jun,
  /// 2026-12-30): from its hardest word, as the English idioms in the level files go (the median of 1,007). One whose
  /// words no file has is new slang, mostly.
  Future<int> estimatedLevel(String phrase, {String? language}) async {
    int? hardest;
    final words = phrase.split(RegExp(r'\s+')).map((w) => w.replaceAll(_wordEdge, '')).where((w) => w.isNotEmpty).toList();
    for (final w in words) {
      final l = await level(w, language: language);
      if (l != null && l > (hardest ?? 0)) hardest = l;
    }
    if (hardest == null) return 18;
    if (words.length == 1) return hardest;
    return hardest <= 3 ? 13 : hardest <= 8 ? 18 : hardest <= 15 ? 20 : 24;
  }

  /// The level when its file has been read already, else null; see [level]. With [plain] that of the level files alone,
  /// by which the quiz picks its words.
  int? levelNow(String word, {String? language, bool plain = false}) {
    if (_isJapanese(word, language)) return _jaLevelsNow == null ? null : _levelJa(_jaLevelsNow!, word);
    final ko = _hangul.hasMatch(word);
    if (!ko && language == 'es') {
      final d = _esNow ?? _esEnglishNow;
      if (d == null || _esLevelsNow == null) return null;
      if (d.levelIn(_esLevelsNow!, word) case final l?) return l;
    }
    if (!ko && language != 'es' && !plain) {
      if (_enGrammarNow == null) return null; // not known yet whose level it is
      if (_enGrammarNow!.levelOf(word) case final l?) return l;
    }
    final map = ko ? _koLevelsNow : _enLevelsNow;
    return map == null ? null : levelIn(map, word, korean: ko);
  }

  static final _kana = RegExp(r'[ぁ-ゖァ-ヺ]');

  /// Kana tells a Japanese word; one of kanji only may be Chinese, unless [language] says 'ja'.
  static bool _isJapanese(String word, String? language) => !_hangul.hasMatch(word) && (language == 'ja' || _kana.hasMatch(word));
  static int? _levelJa(Map<String, int> map, String word) => map[word.trim()];

  /// The card of the word at [offset] of a Japanese [line]; see [JaDict.cardAt].
  Future<DictCard? Function(String? context)> japaneseCard(String line, int offset) async {
    final d = await ja();
    return (c) => d.cardAt(line, offset, translation: c);
  }

  /// Reads the Japanese word splitter, by which a Japanese meaning is found in a line's Japanese translation
  /// (japanese_meaning.dart). For every dictionary with meanings in Japanese, before its first card.
  Future<void> japaneseMeanings() => _jaMeanings ??= () async {
        try {
          if (JapaneseMeaning.morph != null) return;
          JapaneseMeaning.morph = await _readMorph(await _read('assets/dict/ja_morph.json.gz'));
        } catch (_) {
          _jaMeanings = null;
          rethrow;
        }
      }();
  Future<void>? _jaMeanings;

  /// On its own, so that what goes to the isolate does not hold this object, which can't be sent.
  static Future<JaMorph> _readMorph(Uint8List b) => Isolate.run(() => JaMorph.fromJson(decodeDictionary(b)));

  /// The Japanese dictionary when it has been read already, else null; see [ja].
  JaDict? get jaNow => _jaNow;
  Future<JaDict> ja() => _ja ??= _loadJa();

  Future<JaDict> _loadJa() async {
    try {
      final words = await _read('assets/dict/ja_ko.json.gz'), morph = await _read('assets/dict/ja_morph.json.gz');
      final d = await Isolate.run(() => JaDict.fromJson(decodeDictionary(words), JaMorph.fromJson(decodeDictionary(morph))));
      _jaNow = d;
      return d;
    } catch (_) {
      _ja = null;
      rethrow;
    }
  }

  static int? levelIn(Map<String, int> map, String word, {required bool korean}) {
    final w = word.trim();
    if (w.isEmpty) return null;
    // An idiom (give up, 기대를 걸다) has its own level under its words with spaces; only that
    // exact key is looked up, never its words one by one.
    if (w.contains(RegExp(r'\s'))) {
      final k = w.split(RegExp(r'\s+')).join(' ');
      return map[korean ? k : k.toLowerCase().replaceAll('’', "'")];
    }
    if (korean) return map[w];
    final k = w.toLowerCase().replaceAll('’', "'").replaceAll(RegExp(r"[^a-z']"), '');
    return map[k] ?? map[k.replaceAll(RegExp(r"^'+|'+$"), '')] ?? (k.endsWith("in'") ? map['${k.substring(0, k.length - 1)}g'] : null);
  }

  Future<Map<String, int>> _loadLevels(String lang) async {
    try {
      final b = await _read('assets/dict/${lang}_levels.json.gz');
      final m = await Isolate.run(() => decodeDictionary(b).map((k, v) => MapEntry(k, (v as num).toInt())));
      if (lang == 'ko') {
        _koLevelsNow = m;
      } else if (lang == 'ja') {
        _jaLevelsNow = m;
      } else if (lang == 'es') {
        _esLevelsNow = m;
      } else {
        _enLevelsNow = m;
      }
      return m;
    } catch (_) {
      if (lang == 'ko') {
        _koLevels = null;
      } else if (lang == 'ja') {
        _jaLevels = null;
      } else if (lang == 'es') {
        _esLevels = null;
      } else {
        _enLevels = null;
      }
      rethrow;
    }
  }

  // ── Spanish or English ──

  /// The language of a word in Latin letters, 'es' or 'en', from the [song]'s lines and the [line] it
  /// is in; see [WordLanguage]. Null for a Korean word or when the word list can't be read.
  Future<String?> languageOf(String word, {required Iterable<String> song, String? line}) async {
    if (!_latin.hasMatch(word)) return null;
    try {
      await guess();
    } catch (_) {
      return null;
    }
    return languageNow(word, song: song, line: line);
  }

  /// [languageOf] when the word list has been read already, else null.
  String? languageNow(String word, {required Iterable<String> song, String? line}) {
    final g = _guessNow;
    if (g == null || !_latin.hasMatch(word) || _hangul.hasMatch(word)) return null;
    return g.word(word, line: line ?? word, song: g.song(song), around: song.toList());
  }

  /// The language to read a whole [line] aloud in: 'es' for a Spanish one, else null (the letters tell).
  String? voiceNow(String line, {required Iterable<String> song}) {
    final g = _guessNow;
    if (g == null || !_latin.hasMatch(line) || _hangul.hasMatch(line)) return null;
    return g.line(line, song: g.song(song), around: song.toList()) == 'es' ? 'es' : null;
  }

  /// The other language a word also has a card in, for a switch on its card: once and pie are in
  /// both. Only in songs that are not plainly English, whose cards stay as they are.
  /// For a song translated into English or Spanish a word has one card at most, in that language.
  Future<String?> otherLanguage(String word, String language, {required Iterable<String> song, String target = 'ko'}) async {
    try {
      if (target != 'ko') return null;
      if (language == 'es') return (await en()).key(word) == null ? null : 'en';
      final l = (await guess()).song(song);
      if (l != null && l != 'es') return null;
      // a song too short or mixed: only with some Spanish in it
      if (l == null && !song.any((s) => _guessNow!.line(s, song: null) == 'es')) return null;
      return (await es(target)).has(word) ? 'es' : null;
    } catch (_) {
      return null;
    }
  }

  Future<WordLanguage> guess() => _guess ??= _loadGuess();

  /// The Spanish dictionary with its meanings in [target]: English for 'en', else Korean.
  Future<EsDict> es([String target = 'ko']) => target == 'en' ? _esEnglish ??= _loadEsEnglish() : _es ??= _loadEs();

  Future<WordLanguage> _loadGuess() async {
    try {
      final b = await _read('assets/dict/es_en_words.json.gz');
      final g = await Isolate.run(() => WordLanguage.fromJson(decodeDictionary(b)));
      _guessNow = g;
      return g;
    } catch (_) {
      _guess = null;
      rethrow;
    }
  }

  Future<EsDict> _loadEs() async {
    try {
      final b = await _read('assets/dict/es_ko.json.gz');
      final d = await Isolate.run(() => EsDict.fromJson(decodeDictionary(b)));
      _esNow = d;
      return d;
    } catch (_) {
      _es = null;
      rethrow;
    }
  }

  Future<EsDict> _loadEsEnglish() async {
    try {
      final words = await _read('assets/dict/es_ko.json.gz'), meanings = await _read('assets/dict/es_en.json.gz');
      final d = await Isolate.run(() => EsDict.fromJson(decodeDictionary(words), english: decodeDictionary(meanings)));
      _esEnglishNow = d;
      return d;
    } catch (_) {
      _esEnglish = null;
      rethrow;
    }
  }

  /// The Korean dictionary with its meanings in [target]: Spanish for 'es', Japanese for 'ja', else English.
  Future<KoDict> ko([String target = 'en']) => switch (target) {
        'es' => _koSpanish ??= _loadKoSpanish(),
        'ja' => _koJapanese ??= _loadKoJapanese(),
        _ => _ko ??= _loadKo(),
      };

  /// The English dictionary with its meanings in [target]: Spanish for 'es', Japanese for 'ja', else Korean.
  Future<EnDict> en([String target = 'ko']) => switch (target) {
        'es' => _enSpanish ??= _loadEnSpanish(),
        'ja' => _enJapanese ??= _loadEnJapanese(),
        _ => _en ??= _loadEn(),
      };

  // A failed read is not kept, so the next tap tries again.
  Future<KoDict> _loadKo() async {
    try {
      final b = await _read('assets/dict/ko_en.json.gz');
      return await Isolate.run(() => KoDict.fromJson(decodeDictionary(b)));
    } catch (_) {
      _ko = null;
      rethrow;
    }
  }

  Future<KoDict> _loadKoSpanish() async {
    try {
      final words = await _read('assets/dict/ko_en.json.gz'), meanings = await _read('assets/dict/ko_es.json.gz');
      return await Isolate.run(() => koDictInSpanish(decodeDictionary(words), decodeDictionary(meanings)));
    } catch (_) {
      _koSpanish = null;
      rethrow;
    }
  }

  Future<KoDict> _loadKoJapanese() async {
    try {
      final words = await _read('assets/dict/ko_en.json.gz'), meanings = await _read('assets/dict/ko_ja.json.gz');
      await japaneseMeanings();
      return await Isolate.run(() => koDictInJapanese(decodeDictionary(words), decodeDictionary(meanings)));
    } catch (_) {
      _koJapanese = null;
      rethrow;
    }
  }

  Future<EnDict> _loadEn() async {
    try {
      final b = await _read('assets/dict/en_ko.json.gz');
      return await Isolate.run(() => EnDict(decodeDictionary(b)));
    } catch (_) {
      _en = null;
      rethrow;
    }
  }

  Future<EnDict> _loadEnSpanish() async {
    try {
      final words = await _read('assets/dict/en_ko.json.gz'), meanings = await _read('assets/dict/en_es.json.gz');
      return await Isolate.run(() => enDictInSpanish(decodeDictionary(words), decodeDictionary(meanings)));
    } catch (_) {
      _enSpanish = null;
      rethrow;
    }
  }

  Future<EnDict> _loadEnJapanese() async {
    try {
      final words = await _read('assets/dict/en_ko.json.gz'), meanings = await _read('assets/dict/en_ja.json.gz');
      final d = await Isolate.run(() => enDictInJapanese(decodeDictionary(words), decodeDictionary(meanings)));
      await japaneseMeanings();
      return d;
    } catch (_) {
      _enJapanese = null;
      rethrow;
    }
  }

  static Future<Uint8List> _read(String path) async {
    final data = await rootBundle.load(path);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }
}

/// A word of a line from the dictionaries, with its language and level; see [Dictionaries.picks].
class DictionaryPick {
  final DictCard card;
  final String language;
  final int? level;

  /// Its place in the line; a phrase's from its first word to its last.
  final int start, end;

  /// Whether the line's translation shows its meaning, as far as that can be told.
  final bool sure;
  const DictionaryPick(this.card, this.language, this.level, {required this.start, required this.end, required this.sure});

  static String _plain(String s) => s.toLowerCase().replaceAll('’', "'");

  /// Whether [phrase], an expression the AI picked in the same [line], is about the same words: then the AI's meaning is
  /// the one to show, as it has read the lines around.
  bool sameWords(String phrase, String line) {
    final p = _plain(phrase).trim();
    if (p.isEmpty) return false;
    final whole = _plain(line);
    var known = false;
    for (var at = whole.indexOf(p); at >= 0; at = whole.indexOf(p, at + 1)) {
      known = true;
      if (at < end && at + p.length > start) return true;
    }
    // not as it stands in the line: by its words
    final words = p.split(RegExp(r"[^\p{L}\p{N}']+", unicode: true)).toSet();
    return !known && (words.contains(_plain(card.word)) || p == _plain(card.headword) || words.contains(_plain(card.headword)));
  }

  /// The meaning this line uses, when it can be told, else the dictionary's first two.
  String get meaning => card.lineIndex == null ? card.meanings.take(2).join(', ') : card.meanings[card.lineIndex!];
}
