import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../app/app_model.dart';
import '../app/dictionaries.dart';
import '../app/i18n.dart';
import '../app/speech.dart';
import '../app/theme.dart';
import '../core/dictionary.dart';
import '../core/models.dart';

/// The line in the line sheet with its words tappable for a dictionary card (QA #124, mockup A).
/// Only words the dictionaries cover are tappable: Korean words in a song translated into
/// English, English words in a song translated into Korean. Other lines stay selectable text.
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
  int? _open;

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final parts = [widget.text, widget.after];
    final words = [for (final p in parts) _word.allMatches(p).toList()];
    if (widget.gap == null && !words.expand((w) => w).any((m) => Dictionaries.covers(m[0]!, widget.target))) {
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
        if (m.start > at) spans.add(TextSpan(text: text.substring(at, m.start)));
        final w = m[0]!;
        final k = i++;
        if (Dictionaries.covers(w, widget.target)) {
          final r = TapGestureRecognizer()..onTapUp = (d) => _tap(k, w, before, d.globalPosition);
          _recognizers.add(r);
          spans.add(TextSpan(
            text: w,
            recognizer: r,
            style: TextStyle(
              backgroundColor: _open == k ? t.marker : null,
              decoration: TextDecoration.underline,
              decorationStyle: TextDecorationStyle.dotted,
              decorationColor: t.textTertiary,
            ),
          ));
        } else {
          spans.add(TextSpan(text: w));
        }
        at = m.end;
      }
      if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    }
    return Text.rich(TextSpan(style: widget.style, children: spans));
  }

  Future<void> _tap(int i, String word, String before, Offset at) async {
    setState(() => _open = i);
    await showWordCard(context,
        at: at,
        word: word,
        before: before,
        target: widget.target,
        translation: widget.translation,
        songID: widget.songID,
        index: widget.index,
        explanation: widget.explanation,
        compact: widget.compact);
    if (mounted) setState(() => _open = null);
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
/// to the word; left out, it is looked up in the song's line.
Future<void> showWordCard(
  BuildContext context, {
  required Offset at,
  required String word,
  required String target,
  required String? translation,
  required String songID,
  required int index,
  String? before,
  ValueListenable<Explanation?> explanation = noExplanation,
  bool compact = false,
}) {
  before ??= textBefore(context.model.collection.linesFor(songID).where((l) => l.index == index).firstOrNull?.text, word);
  final future = Dictionaries.instance.cardMaker(word, target, before: before);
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
      return Stack(children: [
        Positioned(
          left: left,
          width: width,
          top: below ? at.dy + 18 : null,
          bottom: below ? null : size.height - at.dy + 18,
          child: _WordCard(future: future, word: word, translation: translation, songID: songID, index: index, explanation: explanation, compact: compact),
        ),
      ]);
    },
  );
}

/// "Lv.12": the word's level from the level files (QA #124), or nothing for a phrase or an
/// unknown word. Shows at once when the file has been read, else when it has.
class LevelChip extends StatelessWidget {
  final String word;
  const LevelChip(this.word, {super.key});

  @override
  Widget build(BuildContext context) {
    final now = Dictionaries.instance.levelNow(word);
    if (now != null) return _chip(context, now);
    return FutureBuilder<int?>(
      future: Dictionaries.instance.level(word).catchError((Object _) => null),
      builder: (context, snap) => snap.data == null ? const SizedBox.shrink() : _chip(context, snap.data!),
    );
  }

  static Widget _chip(BuildContext context, int level) {
    final t = context.theme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: t.marker, borderRadius: BorderRadius.circular(6)),
      child: Text('Lv.$level', style: TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w700, color: t.brandInk)),
    );
  }
}

/// What the word book keeps for a word: the dictionary's meanings, the line's own first, at most
/// two ("시간, 시각"). Null when the dictionary has none.
String? savedMeaning(DictCard? card) => card == null || card.meanings.isEmpty ? null : card.meanings.take(2).join(', ');

/// The dictionary meaning for a one-word expression of the explanation (its star in the line
/// sheet), so "hour" saved there reads the same as from the word card. Null for a longer phrase
/// or a word no dictionary covers.
Future<({String headword, String meaning})?> dictionaryEntry(String phrase, String target, String? context, {String? line}) async {
  final w = phrase.trim();
  if (w.isEmpty || w.contains(RegExp(r'\s')) || !Dictionaries.covers(w, target)) return null;
  try {
    final card = (await Dictionaries.instance.cardMaker(w, target, before: textBefore(line, w)))(context);
    final m = savedMeaning(card);
    return card == null || m == null ? null : (headword: card.headword, meaning: m);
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
  }
  return null;
}

class _WordCard extends StatelessWidget {
  final Future<DictCard? Function(String? context)> future;
  final String word;
  final String? translation;
  final String songID;
  final int index;
  final ValueListenable<Explanation?> explanation;
  final bool compact;

  const _WordCard(
      {required this.future, required this.word, required this.translation, required this.songID, required this.index, required this.explanation, this.compact = false});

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
        _ => pos, // the English dictionary already names it in Korean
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
                return _body(context, t, card, inLine ?? wordLineMeaning(e, word, card?.headword));
              },
            );
          },
        ),
      ),
    );
  }

  Widget _body(BuildContext context, AppTheme t, DictCard? card, Expression? inLine) {
    final model = context.model;
    final headword = card?.headword ?? word.replaceAll(RegExp(r"[^\p{L}'’]", unicode: true), '');
    // The explanation's meaning is the word's own only when its phrase is the word; for a longer
    // phrase (sweep → "sweep the streets") the card saves the dictionary meaning.
    final sameWord = inLine != null && _norm(inLine.phrase) == _norm(card?.word ?? word);
    // The word book keeps the dictionary's meaning; the explanation's only when the dictionary has none.
    final meaning = savedMeaning(card) ?? inLine?.meaning;
    final saved = model.collection.isWordSaved(headword);
    final small = TextStyle(fontSize: 13, height: 18 / 13, color: t.textTertiary);
    final body = TextStyle(fontSize: 15, height: 21 / 15, letterSpacing: -0.2, color: t.textPrimary);
    final String? build;
    if (card == null) {
      build = null;
    } else if (card.parts.length >= 2) {
      build = '${card.word} = ${card.parts.join(' + ')}'; // 들어 = 듣다 + 어
    } else if (card.headword.toLowerCase() != card.word.toLowerCase()) {
      build = '${card.word} → ${card.headword}${card.form == null ? '' : ' · ${card.form}'}'; // held → hold · 과거·과거분사
    } else {
      build = null;
    }
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(crossAxisAlignment: WrapCrossAlignment.end, spacing: 8, runSpacing: 2, children: [
              Text(headword, style: TextStyle(fontSize: compact ? 17 : 20, height: 26 / 20, fontWeight: FontWeight.w700, letterSpacing: -0.4, color: t.textPrimary)),
              if (card != null && card.pos.isNotEmpty)
                Padding(padding: const EdgeInsets.only(bottom: 3), child: Text(posLabel(card.pos), style: small)),
              Padding(padding: const EdgeInsets.only(bottom: 3), child: LevelChip(headword)),
            ]),
          ),
        ),
        // The word read aloud by the phone's voice, for people who can't read it yet.
        IconButton(
          tooltip: tr('발음 듣기'),
          icon: Icon(Icons.volume_up_rounded, size: 22, color: t.textTertiary),
          onPressed: () => Speech.instance.say(headword),
        ),
        if (meaning != null)
          IconButton(
            tooltip: saved ? tr('단어장에서 빼기') : tr('단어장에 저장'),
            icon: Icon(saved ? Icons.star_rounded : Icons.star_outline_rounded, size: 24, color: saved ? t.brand : t.textTertiary),
            onPressed: () => model.toggleWord(headword, meaning, kind: WordKind.word, songID: songID, index: index),
          ),
      ]),
      if (build != null && !compact) Padding(padding: const EdgeInsets.only(top: 2, right: 8), child: Text(build, style: small)),
      SizedBox(height: compact ? 4 : 10),
      if (card == null)
        Padding(padding: const EdgeInsets.only(right: 8), child: Text(tr('사전에서 찾지 못했어요.'), style: body.copyWith(color: t.textSecondary)))
      else ...[
        for (final (i, m) in (compact ? card.meanings.take(2) : card.meanings).indexed)
          Padding(
            padding: const EdgeInsets.only(right: 8, bottom: 2),
            child: Text('${i + 1}. $m',
                style: i == 0 && card.matchedTranslation ? body.copyWith(fontWeight: FontWeight.w700) : body),
          ),
        if (card.others.isNotEmpty && !compact) ...[
          const SizedBox(height: 10),
          Text(tr('다른 뜻'), style: small),
          for (final (h, m) in card.others)
            Padding(
              padding: const EdgeInsets.only(top: 2, right: 8),
              child: Text('$h · $m', style: body.copyWith(fontSize: 14, color: t.textSecondary)),
            ),
        ],
      ],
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
          ]),
        ),
    ]);
  }
}
