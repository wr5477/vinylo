import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../app/app_model.dart';
import '../app/dictionaries.dart';
import '../app/i18n.dart';
import '../app/theme.dart';
import '../core/dictionary.dart';
import '../core/en_japanese.dart';
import '../core/grammar.dart';
import '../core/japanese.dart';
import '../core/models.dart';
import 'grammar_section.dart';
import 'say_button.dart';

/// The line in the line sheet with its words tappable for a dictionary card (QA #124, mockup A).
/// Only words the dictionaries cover are tappable: Korean words in a song translated into
/// English, English and Spanish words in a song translated into Korean, Spanish words in one translated into
/// English, English words in one translated into Spanish, Korean and English words in one translated into Japanese. A Japanese line translated into
/// Korean is split into its words first (QA #129). Other lines stay selectable text.
class TappableLine extends StatefulWidget {
  final String text;
  final TextStyle style;
  final String target;
  final String? translation;
  final String songID;
  final int index;

  /// The line's explanation once it has arrived; the card shows its meaning when it has one.
  final ValueListenable<Explanation?> explanation;

  /// A widget put between `text` and `after`, such as the quiz's blank.
  final InlineSpan? gap;
  final String after;

  /// A smaller card that covers less of the screen: the word and its first meanings (the quiz).
  final bool compact;

  const TappableLine({
    super.key,
    required this.text,
    required this.style,
    required this.target,
    required this.translation,
    required this.songID,
    required this.index,
    this.explanation = noExplanation,
    this.gap,
    this.after = '',
    this.compact = false,
  });

  @override
  State<TappableLine> createState() => _TappableLineState();
}

class _TappableLineState extends State<TappableLine> {
  static final _word = RegExp(r'\S+');
  final _recognizers = <TapGestureRecognizer>[];

  /// The tapped word, and the other words of its phrase (give … up), as places among the words.
  Set<int> _open = const {};

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_japanese) return _buildJapanese(context);
    final parts = [widget.text, widget.after];
    final words = [for (final p in parts) widget.target == 'ja' ? wordsBesideJapanese(p) : _word.allMatches(p).toList()];
    _readGuess();
    if (widget.gap == null && !words.expand((w) => w).any((m) => _opens(m[0]!))) {
      return SelectableText(widget.text, style: widget.style);
    }
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    final t = context.theme;
    final spans = <InlineSpan>[];
    var i = 0;
    for (final (n, text) in parts.indexed) {
      if (n == 1 && widget.gap != null) spans.add(widget.gap!);
      var at = 0;
      for (final m in words[n]) {
        // With a gap between, the word before the second part is the one left out.
        final before = text.substring(0, m.start);
        final after = text.substring(m.end);
        if (m.start > at) spans.add(TextSpan(text: text.substring(at, m.start)));
        final w = m[0]!;
        final k = i++;
        if (_opens(w)) {
          final r = TapGestureRecognizer()..onTapUp = (d) => _tap(k, w, before, after, d.globalPosition);
          _recognizers.add(r);
          spans.add(TextSpan(
            text: w,
            recognizer: r,
            style: TextStyle(
              backgroundColor: _open.contains(k) ? t.marker : null,
              decoration: TextDecoration.underline,
              decorationStyle: TextDecorationStyle.dotted,
              decorationColor: t.textTertiary,
            ),
          ));
        } else {
          spans.add(TextSpan(text: w, style: TextStyle(backgroundColor: _open.contains(k) ? t.marker : null)));
        }
        at = m.end;
      }
      if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    }
    return Text.rich(TextSpan(style: widget.style, children: spans));
  }

  /// Whether a word of the line has a card; see [Dictionaries.opens].
  bool _opens(String word) => Dictionaries.covers(word, widget.target) && (widget.target == 'ko' || !Dictionaries.latinWord(word) || Dictionaries.instance.opens(word, widget.target, song: _song, line: '${widget.text} ${widget.after}'));
  List<String> get _song => [for (final l in context.model.collection.linesFor(widget.songID)) l.text];

  /// Translated into Spanish, English or Japanese, the line's English words are told from its Spanish ones first.
  void _readGuess() {
    if (!const {'es', 'en', 'ja'}.contains(widget.target) || Dictionaries.instance.guessRead || _reading) return;
    if (!RegExp('[A-Za-z]').hasMatch('${widget.text}${widget.after}')) return;
    _reading = true;
    Dictionaries.instance.guess().then((_) {
      if (mounted) setState(() {});
    }, onError: (Object _) {
      _reading = false; // plain text; drawn again, it tries again
    });
  }

  // ── Japanese ──

  /// Whether the line is Japanese to be read in Korean, told by the whole song; see [isJapaneseLine].
  bool get _japanese =>
      widget.target == 'ko' &&
      widget.gap == null &&
      hasJapaneseLetters(widget.text) &&
      isJapaneseLine(widget.text, [widget.text, for (final l in context.model.collection.linesFor(widget.songID)) l.text]);

  static final _latinWord = RegExp(r"[A-Za-z][A-Za-z'’]*");
  bool _reading = false;

  Widget _buildJapanese(BuildContext context) {
    final text = widget.text;
    final d = Dictionaries.instance.jaNow;
    if (d == null) {
      if (!_reading) {
        _reading = true;
        Dictionaries.instance.ja().then((_) {
          if (mounted) setState(() {});
        }, onError: (Object _) {
          _reading = false; // plain text; drawn again, it tries again
        });
      }
      return SelectableText(text, style: widget.style);
    }
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    final t = context.theme;
    final line = d.line(text);
    // The Japanese words by their places, then the English ones among them (Baby), with English cards.
    final latin = _latinWord.allMatches(text).toList();
    final all = [
      for (final (i, w) in line.words.indexed)
        if (!latin.any((m) => m.start < w.end && m.end > w.start) && d.knows(w, line))
          (w.start, w.end, i, (TapUpDetails u) => _tapJapanese(i, w, u.globalPosition)),
      for (final (i, m) in latin.indexed)
        (
          m.start,
          m.end,
          line.words.length + i,
          (TapUpDetails u) => _tap(line.words.length + i, m[0]!, text.substring(0, m.start), text.substring(m.end), u.globalPosition)
        ),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final spans = <InlineSpan>[];
    var at = 0;
    for (final (start, end, i, tap) in all) {
      if (start > at) spans.add(TextSpan(text: text.substring(at, start)));
      final r = TapGestureRecognizer()..onTapUp = tap;
      _recognizers.add(r);
      spans.add(TextSpan(
        text: text.substring(start, end),
        recognizer: r,
        style: TextStyle(
          backgroundColor: _open.contains(i) ? t.marker : null,
          decoration: TextDecoration.underline,
          decorationStyle: TextDecorationStyle.dotted,
          decorationColor: t.textTertiary,
        ),
      ));
      at = end;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return Text.rich(TextSpan(style: widget.style, children: spans));
  }

  Future<void> _tapJapanese(int i, JaWord word, Offset at) async {
    setState(() => _open = {i});
    await showWordCard(context,
        at: at,
        word: word.surface,
        target: widget.target,
        translation: widget.translation,
        songID: widget.songID,
        index: widget.index,
        explanation: widget.explanation,
        compact: widget.compact,
        language: 'ja',
        cards: Dictionaries.instance.japaneseCard(widget.text, word.start),
        onPhrase: (span) {
          if (mounted) setState(() => _open = {for (final d in span) i + d});
        });
    if (mounted) setState(() => _open = const {});
  }

  Future<void> _tap(int i, String word, String before, String after, Offset at) async {
    setState(() => _open = {i});
    await showWordCard(context,
        at: at,
        word: word,
        before: before,
        after: after,
        target: widget.target,
        translation: widget.translation,
        songID: widget.songID,
        index: widget.index,
        explanation: widget.explanation,
        compact: widget.compact,
        // a phrase lights all its words: give … up
        onPhrase: (span) {
          if (mounted) setState(() => _open = {for (final d in span) i + d});
        });
    if (mounted) setState(() => _open = const {});
  }
}

/// For a line with no explanation (the quiz).
const ValueListenable<Explanation?> noExplanation = _NoExplanation();

class _NoExplanation implements ValueListenable<Explanation?> {
  const _NoExplanation();
  @override
  Explanation? get value => null;
  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
}

/// Mockup A: a small card by the tapped word. Taps outside close it. [before] is the line's text up
/// to the word; left out, it is looked up in the song's line. [after] is the text after it: with
/// both, an English phrase the word is part of (give you up) gets the phrase's card, and
/// [onPhrase] hears where the phrase's words are, counted from the tapped word (0, 2). [cards] makes
/// the card instead, and [language] is that of the words opened from it, for a Japanese word.
Future<void> showWordCard(
  BuildContext context, {
  required Offset at,
  required String word,
  required String target,
  required String? translation,
  required String songID,
  required int index,
  String? before,
  String? after,
  ValueListenable<Explanation?> explanation = noExplanation,
  bool compact = false,
  void Function(List<int> span)? onPhrase,
  Future<DictCard? Function(String? context)>? cards,
  String? language,
}) {
  before ??= textBefore(context.model.collection.linesFor(songID).where((l) => l.index == index).firstOrNull?.text, word);
  final dicts = Dictionaries.instance;
  // Spanish or English, for a word in Latin letters (QA #129): from the song, the line and the word.
  final song = [for (final l in context.model.collection.linesFor(songID)) l.text];
  final line = after != null ? '${before ?? ''} $word $after' : context.model.collection.line(songID, index)?.text;
  final latin = Dictionaries.latinWord(word);
  final check = latin ? context.readModel.songCheck(songID) : null;
  // The quiz also opens cards on the translation's words: those are Korean or English as before.
  final inSong = song.isNotEmpty && line != null && line.contains(word.trim());
  final guessed = latin && inSong ? dicts.languageOf(word, song: song, line: line) : null;
  Future<DictCard? Function(String? context)> make(String? l) => dicts.cardMaker(word, target, before: before, after: after, language: l, check: check);
  final future = cards ?? (guessed == null ? make(language) : guessed.then(make));
  final other = guessed?.then((l) async {
    if (l == null) return null;
    final o = await dicts.otherLanguage(word, l, song: song, target: target);
    return o == null ? null : (language: o, make: () => make(o));
  });
  if (onPhrase != null) {
    future.then((make) {
      final span = make(translation)?.span ?? const <int>[];
      if (span.length > 1) onPhrase(span);
    }, onError: (Object _) {});
  }
  return showGeneralDialog<void>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black.withValues(alpha: 0.12),
    transitionDuration: const Duration(milliseconds: 120),
    transitionBuilder: (_, a, _, child) => FadeTransition(opacity: a, child: child),
    pageBuilder: (ctx, _, _) {
      final size = MediaQuery.of(ctx).size;
      final width = (size.width - 32).clamp(0.0, compact ? 260.0 : 340.0);
      final left = (at.dx - width / 2).clamp(16.0, size.width - width - 16);
      // The quiz's choices are below its sentence, so its small card opens above when it fits.
      final below = compact ? at.dy < 220 : at.dy < size.height * 0.55;
      // A long card (its "more" open) scrolls inside itself, in the room left on its side.
      final pad = MediaQuery.of(ctx).padding;
      final room = below ? size.height - pad.bottom - (at.dy + 18) - 16 : at.dy - 18 - pad.top - 16;
      return Stack(children: [
        Positioned(
          left: left,
          width: width,
          top: below ? at.dy + 18 : null,
          bottom: below ? null : size.height - at.dy + 18,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: room.clamp(120.0, size.height)),
            child: _WordCard(future: future, other: other, word: word, target: target, translation: translation, songID: songID, index: index, explanation: explanation, compact: compact, language: language),
          ),
        ),
      ]);
    },
  );
}

/// "Lv.9" of a song in the collection; nothing while it is worked out or when it has none.
class SongLevelChip extends StatelessWidget {
  final String songID;
  final EdgeInsets padding;
  const SongLevelChip(this.songID, {super.key, this.padding = EdgeInsets.zero});

  @override
  Widget build(BuildContext context) => switch (context.model.songLevel(songID)) {
        final level? => Padding(padding: padding, child: LevelChip.song(context, level)),
        _ => const SizedBox.shrink(),
      };
}

/// "Lv.12": the word's level from the level files (QA #124), or nothing for a phrase or an
/// unknown word. Shows at once when the file has been read, else when it has.
class LevelChip extends StatelessWidget {
  final String word;

  /// 'es' for a Spanish word, 'ja' for a Japanese one; else its letters tell.
  final String? language;
  const LevelChip(this.word, {super.key, this.language});

  @override
  Widget build(BuildContext context) {
    final now = Dictionaries.instance.levelNow(word, language: language);
    if (now != null) return of(context, now);
    return FutureBuilder<int?>(
      future: Dictionaries.instance.level(word, language: language).catchError((Object _) => null),
      builder: (context, snap) => snap.data == null ? const SizedBox.shrink() : of(context, snap.data!),
    );
  }

  /// The level of a word or a grammar card: plain mint text, no box (Jun, 2026-12-30).
  static Widget of(BuildContext context, int level) => _text(level, context.theme.brandInk);

  /// The level of a song: grey, for the mint badges it stands next to.
  static Widget song(BuildContext context, int level) => _text(level, context.theme.textSecondary);

  static Widget _text(int level, Color color) => Text('Lv.$level', style: TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w700, color: color));
}

/// The level of an expression of an explanation: the app's own when its files have one, else [guess], the engine's,
/// else one estimated from its words.
class ExpressionLevel extends StatefulWidget {
  final String phrase, target;
  final String? meaning, language;
  final int? guess;
  const ExpressionLevel(this.phrase, {super.key, required this.target, this.meaning, this.language, this.guess});

  @override
  State<ExpressionLevel> createState() => _ExpressionLevelState();
}

class _ExpressionLevelState extends State<ExpressionLevel> {
  late var _level = _find();

  Future<int?> _find() async {
    final w = widget;
    final dicts = Dictionaries.instance;
    final own = await dicts.expressionLevel(w.phrase, w.target, language: w.language, meaning: w.meaning) ?? w.guess;
    if (own != null) return own;
    try {
      return await dicts.estimatedLevel(w.phrase, language: w.language);
    } catch (_) {
      return null; // the level files can't be read
    }
  }

  @override
  void didUpdateWidget(ExpressionLevel old) {
    super.didUpdateWidget(old);
    if (old.phrase != widget.phrase || old.language != widget.language || old.target != widget.target || old.guess != widget.guess) _level = _find();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<int?>(
        future: _level,
        // nothing until it is known whose level it is, so that the number does not change before the reader's eyes
        builder: (context, snap) => switch (snap.connectionState == ConnectionState.done ? snap.data : null) {
          final l? => LevelChip.of(context, l),
          _ => const SizedBox.shrink(),
        },
      );
}

/// What the word book keeps for a word: the dictionary's first two meanings ("시간, 시각"), the
/// same whichever song or line it is saved from. Null when the dictionary has none.
/// Japanese ones are parted as Japanese does: "時間、暇".
String? savedMeaning(DictCard? card) =>
    card == null || card.meanings.isEmpty ? null : card.meanings.take(2).join(RegExp(r'^[^가-힣]*[ぁ-ヿ一-鿿][^가-힣]*$').hasMatch(card.meanings.first) ? '、' : ', ');

/// The dictionary meaning for a one-word expression of the explanation (its star in the line
/// sheet), so "hour" saved there reads the same as from the word card. Null for a longer phrase
/// or a word no dictionary covers.
Future<({String headword, String meaning, String lang})?> dictionaryEntry(String phrase, String target, String? context, {String? line, Iterable<String> song = const []}) async {
  final w = phrase.trim();
  if (target == 'ko' && isJapaneseLine(w, [w, ?line, ...song])) {
    try {
      final card = (await Dictionaries.instance.cardMaker(w, target, language: 'ja'))(context);
      final m = savedMeaning(card);
      return card == null || m == null ? null : (headword: card.headword, meaning: m, lang: 'ja');
    } catch (_) {
      return null;
    }
  }
  if (w.isEmpty || w.contains(RegExp(r'\s')) || !Dictionaries.covers(w, target)) return null;
  try {
    final language = await Dictionaries.instance.languageOf(w, song: song, line: line);
    final card = (await Dictionaries.instance.cardMaker(w, target, before: textBefore(line, w), language: language))(context);
    final m = savedMeaning(card);
    return card == null || m == null ? null : (headword: card.headword, meaning: m, lang: card.language ?? SavedWord.scriptLanguage(card.headword) ?? 'en');
  } catch (_) {
    return null;
  }
}

/// The explanation's meaning for this word, when one of its expressions contains it.
/// An expression that is the word itself wins over a longer phrase around it
/// ("hour" before "in my hour of darkness").
Expression? wordLineMeaning(Explanation? e, String word, String? headword) {
  if (e == null) return null;
  String norm(String s) => s.toLowerCase().replaceAll('’', "'").replaceAll(RegExp(r"[^\p{L}\p{N}' ]", unicode: true), '');
  final w = norm(word).trim();
  if (w.isEmpty) return null;
  final h = headword == null ? null : norm(headword).trim();
  for (final x in e.expressions) {
    final p = norm(x.phrase).trim();
    if (p == w || (h != null && h.isNotEmpty && p == h)) return x;
  }
  final words = RegExp(r"[\p{L}\p{N}']+", unicode: true);
  for (final x in e.expressions) {
    final p = norm(x.phrase);
    final tokens = words.allMatches(p).map((m) => m[0]!).toSet();
    // a whole word of the phrase: "go" must not match "going through"
    if (tokens.contains(w) || (headword != null && tokens.contains(norm(headword)))) return x;
    if (RegExp(r'[가-힣]').hasMatch(w) && p.contains(w)) return x;
    // Japanese has no spaces: 会いたくて in 会いたくて震える
    if (w.length > 1 && hasJapaneseLetters(w) && p.contains(w)) return x;
  }
  return null;
}

typedef _OtherCard = ({String language, Future<DictCard? Function(String? context)> Function() make});

class _WordCard extends StatefulWidget {
  final Future<DictCard? Function(String? context)> future;

  /// The other language's card for the word, when it has one: once is Spanish and English.
  final Future<_OtherCard?>? other;
  final String word;
  final String target;
  final String? translation;
  final String songID;
  final int index;
  final ValueListenable<Explanation?> explanation;
  final bool compact;
  final String? language;

  const _WordCard(
      {required this.future, this.other, required this.word, this.target = '', required this.translation, required this.songID, required this.index, required this.explanation, this.compact = false, this.language});

  @override
  State<_WordCard> createState() => _WordCardState();
}

class _WordCardState extends State<_WordCard> {
  /// "More" opened: the meanings past the fourth and the words of the same form.
  bool _more = false;

  /// Words tapped under "more", each opening its own card in this one; back returns.
  final List<(String, Future<DictCard? Function(String? context)>)> _opened = [];

  /// The card switched to the other language, or null for the one it opened with.
  Future<DictCard? Function(String? context)>? _switched;

  Future<DictCard? Function(String? context)> get future => _opened.isEmpty ? _switched ?? widget.future : _opened.last.$2;
  String get word => _opened.isEmpty ? widget.word : _opened.last.$1;
  String? get translation => _opened.isEmpty ? widget.translation : null;
  ValueListenable<Explanation?> get explanation => _opened.isEmpty ? widget.explanation : noExplanation;

  void _open(String headword, String? language) => setState(() {
        _opened.add((headword, Dictionaries.instance.cardMaker(headword, widget.target, language: language ?? widget.language)));
        _more = false;
      });

  void _back() => setState(() {
        _opened.removeLast();
        _more = false;
      });
  String get songID => widget.songID;
  int get index => widget.index;
  bool get compact => widget.compact;

  static String posLabel(String pos) => switch (pos) {
        'n' => tr('명사'),
        'pn' => tr('대명사'),
        'nu' => tr('수사'),
        'bn' => tr('의존 명사'),
        'v' => tr('동사'),
        'adj' => tr('형용사'),
        'av' => tr('보조 동사'),
        'aa' => tr('보조 형용사'),
        'adv' => tr('부사'),
        'det' => tr('관형사'),
        'int' => tr('감탄사'),
        'pt' => tr('조사'),
        _ => pos, // the English and Spanish dictionaries already name it, in the language of their meanings
      };

  static String _norm(String s) => s.toLowerCase().replaceAll('’', "'").replaceAll(RegExp(r"[^\p{L}\p{N}']", unicode: true), '');

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Material(
      color: t.surfaceRaised,
      elevation: 8,
      shadowColor: Colors.black38,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: t.stroke)),
      child: Padding(
        padding: compact ? const EdgeInsets.fromLTRB(14, 6, 4, 10) : const EdgeInsets.fromLTRB(16, 12, 8, 14),
        child: FutureBuilder<DictCard? Function(String?)>(
          key: ValueKey((_opened.length, _switched != null)),
          future: future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const SizedBox(height: 56, child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))));
            }
            final make = snap.data ?? (_) => null;
            return ValueListenableBuilder<Explanation?>(
              valueListenable: explanation,
              builder: (context, e, _) {
                // First the translation picks the meaning; the explanation, once here, joins in
                // (들어 올리다 "to lift … '들다' (to lift/hold)" moves 들다 above 듣다).
                final first = make(translation);
                final inLine = wordLineMeaning(e, word, first?.headword);
                final card = inLine == null ? first : make([translation, inLine.meaning].whereType<String>().join(' '));
                return SingleChildScrollView(child: _body(context, t, card, inLine ?? wordLineMeaning(e, word, card?.headword)));
              },
            );
          },
        ),
      ),
    );
  }

  Widget _body(BuildContext context, AppTheme t, DictCard? card, Expression? inLine) {
    if (card?.grammar case final g? when !compact) return _grammarBody(t, card!, g);
    if (card != null && card.grammar != null && card.meanings.isEmpty) card = null;
    final model = context.model;
    final headword = card?.headword ?? word.replaceAll(RegExp(r"[^\p{L}'’]", unicode: true), '');
    // The explanation's meaning is the word's own only when its phrase is the word; for a longer
    // phrase (sweep → "sweep the streets") the card saves the dictionary meaning.
    final sameWord = inLine != null && _norm(inLine.phrase) == _norm(card?.word ?? word);
    // The word book keeps the dictionary's meaning; the explanation's only when the dictionary has none.
    final meaning = savedMeaning(card) ?? inLine?.meaning;
    // null when only the explanation knows the word
    final lang = card == null ? SavedWord.scriptLanguage(headword) : card.language ?? SavedWord.scriptLanguage(headword) ?? 'en';
    final saved = model.collection.isWordSaved(headword, lang: lang);
    final small = TextStyle(fontSize: 13, height: 18 / 13, color: t.textTertiary);
    final body = TextStyle(fontSize: 15, height: 21 / 15, letterSpacing: -0.2, color: t.textPrimary);
    final String? build;
    if (card == null || card.own != null) {
      build = null; // an idiom names its words itself
    } else if (card.parts.length >= 2) {
      build = '${card.word} = ${card.parts.join(' + ')}'; // 들어 = 듣다 + 어
    } else if (card.headword.toLowerCase() != card.word.toLowerCase()) {
      build = '${card.word} → ${card.headword}${card.form == null ? '' : ' · ${card.form}'}'; // held → hold · 과거·과거분사
    } else {
      build = null;
    }
    final more = body.copyWith(fontSize: 14, color: t.textSecondary);
    // a word under "more", tapped for its own card
    Widget tapWord(String h, String m) => InkWell(
          key: ValueKey('word-card-open-$h'),
          onTap: () => _open(h, card?.language),
          child: Padding(
            padding: const EdgeInsets.only(top: 3, right: 8, bottom: 3),
            child: Text.rich(TextSpan(children: [
              TextSpan(text: h, style: more.copyWith(decoration: TextDecoration.underline, decorationColor: t.textTertiary)),
              TextSpan(text: ' · $m'),
            ]), style: more),
          ),
        );
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      // First of all, what the tapped word is made of: the cards below are its parts.
      if (build != null && !compact)
        Padding(
          key: const ValueKey('word-card-build'),
          padding: const EdgeInsets.only(top: 6, right: 8),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: card!.word, style: TextStyle(fontWeight: FontWeight.w700, color: t.textPrimary)),
            TextSpan(text: build.substring(card.word.length)),
          ]), style: TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w500, letterSpacing: -0.2, color: t.textSecondary)),
        ),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (_opened.isNotEmpty)
          IconButton(
            key: const ValueKey('word-card-back'),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            icon: Icon(Icons.arrow_back_rounded, size: 22, color: t.textTertiary),
            onPressed: _back,
          ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 8, runSpacing: 2, children: [
              Text(headword, style: TextStyle(fontSize: compact ? 17 : 20, height: 26 / 20, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: t.textPrimary)),
              // how a Japanese word is read: 君 きみ
              if (card?.reading case final reading? when reading != headword)
                Padding(padding: const EdgeInsets.only(bottom: 3), child: Text(reading, style: small.copyWith(color: t.textSecondary))),
              if (card != null && card.pos.isNotEmpty)
                Padding(padding: const EdgeInsets.only(bottom: 3), child: Text(card.article == null ? posLabel(card.pos) : '${posLabel(card.pos)} · ${card.article}', style: small)),
            ]),
          ),
        ),
        // The word read aloud, for people who can't read it yet; each tap in the other voice.
        SayButton(card?.language == 'ja' ? JaDict.spoken(card!) : headword, color: t.textTertiary, language: card?.language),
        // the level always in the same place, by the star
        Padding(padding: const EdgeInsets.only(top: 16, left: 2, right: 2), child: LevelChip(headword, language: card?.language)),
        if (meaning != null)
          IconButton(
            tooltip: saved ? tr('단어장에서 빼기') : tr('단어장에 저장'),
            icon: Icon(saved ? Icons.star_rounded : Icons.star_outline_rounded, size: 24, color: saved ? t.brand : t.textTertiary),
            onPressed: () => model.toggleWord(headword, meaning, kind: WordKind.word, songID: songID, index: index, lang: lang),
          ),
      ]),
      // 현재 go · 과거 went · 과거분사 gone
      if (card != null && card.forms.isNotEmpty && !compact)
        Padding(
          key: const ValueKey('word-card-forms'),
          padding: const EdgeInsets.only(top: 2, right: 8),
          child: Text.rich(TextSpan(children: [
            for (final (i, (name, form)) in card.forms.indexed) ...[
              TextSpan(text: '${i == 0 ? '' : '  ·  '}$name '),
              TextSpan(text: form, style: TextStyle(fontWeight: FontWeight.w600, color: t.textSecondary)),
            ],
          ]), style: small),
        ),
      SizedBox(height: compact ? 4 : 10),
      if (card == null)
        Padding(padding: const EdgeInsets.only(right: 8), child: Text(tr('사전에서 찾지 못했어요.'), style: body.copyWith(color: t.textSecondary)))
      else ...[
        // The commonest meanings, numbered; the one this line uses in bold and underlined. Further
        // down than fourth, it takes the fourth place.
        for (final (n, i) in card.shown(max: compact ? 2 : 4).indexed)
          Padding(
            padding: const EdgeInsets.only(right: 8, bottom: 2),
            child: Text(
              '${n + 1}. ${card.meanings[i]}',
              style: i == card.lineIndex
                  ? body.copyWith(fontWeight: FontWeight.w700, decoration: TextDecoration.underline, decorationColor: t.textPrimary)
                  : body,
            ),
          ),
        if (!compact && (card.more().isNotEmpty || card.own != null || card.idiom != null || card.others.isNotEmpty)) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const ValueKey('word-card-more'),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                foregroundColor: t.textSecondary,
              ),
              onPressed: () => setState(() => _more = !_more),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(_more ? tr('접기') : tr('더보기'), style: small.copyWith(color: t.textSecondary, fontWeight: FontWeight.w600)),
                Icon(_more ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 18, color: t.textSecondary),
              ]),
            ),
          ),
          if (_more) ...[
            // the rest of the meanings, the tapped word's own for an idiom (걸다 · call), then the
            // words it could be mistaken for (걷다 · walk); a word opens its own card
            for (final (n, m) in card.more().indexed)
              Padding(
                padding: const EdgeInsets.only(right: 8, bottom: 2),
                child: Text('${n + card.shown().length + 1}. $m', style: more),
              ),
            if (card.own case (final h, final m)) Padding(padding: const EdgeInsets.only(top: 4), child: tapWord(h, m)),
            // the idiom the word is part of, when this line does not use its meaning
            if (card.idiom case (final h, final m)) ...[
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 1),
                child: Text(tr('이 단어가 든 숙어'), style: small.copyWith(fontWeight: FontWeight.w600)),
              ),
              tapWord(h, m),
            ],
            if (card.others.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 1),
                child: Text(tr('헷갈리는 단어'), style: small.copyWith(fontWeight: FontWeight.w600)),
              ),
              for (final (h, m) in card.others) tapWord(h, m),
            ],
          ],
        ],
      ],
      // A word both languages have, in a Spanish or mixed song: its card in the other one.
      if (widget.other != null && _opened.isEmpty)
        FutureBuilder<_OtherCard?>(
          future: widget.other,
          builder: (context, snap) {
            final other = snap.data;
            if (other == null) return const SizedBox.shrink();
            final toSpanish = (other.language == 'es') == (_switched == null);
            return TextButton(
              key: const ValueKey('word-card-language'),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 4),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                foregroundColor: t.textSecondary,
              ),
              onPressed: () => setState(() {
                _switched = _switched == null ? other.make() : null;
                _more = false;
              }),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.swap_horiz_rounded, size: 18, color: t.textSecondary),
                const SizedBox(width: 4),
                Text(toSpanish ? tr('스페인어 뜻 보기') : tr('영어 뜻 보기'), style: small.copyWith(color: t.textSecondary, fontWeight: FontWeight.w600)),
              ]),
            );
          },
        ),
      // The dictionary first, then what this line makes of the word.
      if (inLine != null && !compact)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 12, right: 8),
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(color: t.marker, borderRadius: BorderRadius.circular(8)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: tr('이 줄에서'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: t.brandInk)),
              if (!sameWord) TextSpan(text: '  ${inLine.phrase}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: t.textSecondary)),
            ])),
            const SizedBox(height: 2),
            Text(inLine.meaning, style: body),
            if (inLine.note.isNotEmpty) Text(inLine.note, style: small.copyWith(color: t.textSecondary)),
          ]),
        ),
      // the word's endings and particles, each a card of its own; an idiom's card is about more than the word
      if (card != null && card.pieces.isNotEmpty && card.own == null && !compact)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: GrammarPieces(card.pieces, key: ValueKey(card.word), language: Dictionaries.latinWord(card.word) ? 'en' : 'ko', songID: songID, index: index),
        ),
    ]);
  }

  /// A word that is a grammar of its own (should): its grammar card, with the one level and star it has everywhere.
  Widget _grammarBody(AppTheme t, DictCard card, GrammarCard g) {
    final small = TextStyle(fontSize: 14, height: 20 / 14, letterSpacing: -0.2, color: t.textSecondary);
    return Column(key: ValueKey('word-card-grammar-${g.id}'), mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        if (_opened.isNotEmpty)
          IconButton(
            key: const ValueKey('word-card-back'),
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            icon: Icon(Icons.arrow_back_rounded, size: 22, color: t.textTertiary),
            onPressed: _back,
          ),
        Expanded(
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 8, runSpacing: 2, children: [
            Text(g.title, style: TextStyle(fontSize: 20, height: 26 / 20, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: t.textPrimary)),
            Padding(padding: const EdgeInsets.only(bottom: 3), child: Text(tr('문법'), style: TextStyle(fontSize: 13, height: 18 / 13, color: t.textTertiary))),
          ]),
        ),
        SayButton(card.headword, color: t.textTertiary),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 2), child: LevelChip.of(context, g.level)),
        GrammarStar(g, language: 'en', songID: songID, index: index),
      ]),
      const SizedBox(height: 6),
      Text(g.meaning, style: TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w600, letterSpacing: -0.24, color: t.textPrimary)),
      const SizedBox(height: 2),
      Padding(padding: const EdgeInsets.only(right: 8), child: Text(g.note, style: small)),
      Padding(padding: const EdgeInsets.only(right: 8), child: GrammarExample(g)),
      GrammarRelated(g, language: 'en'),
      if (card.pieces.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: GrammarPieces(card.pieces, key: ValueKey(card.word), language: 'en', songID: songID, index: index),
        ),
    ]);
  }
}
