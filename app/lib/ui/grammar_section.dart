import 'package:flutter/material.dart';

import '../app/app_model.dart';
import '../app/dictionaries.dart';
import '../app/i18n.dart';
import '../app/theme.dart';
import '../core/grammar.dart';
import '../core/models.dart';
import 'word_card.dart' show LevelChip;

/// The grammar cards of a line, under its explanation (QA #129): two at first, so they don't overwhelm,
/// the rest under "more". Nothing at all when the line has none.
class GrammarSection extends StatefulWidget {
  final String line;

  /// The line before it, which some rules read too.
  final String? before;
  final String? translation;
  final String target;

  /// Where the line is, kept with a card its star saves.
  final String? songID;
  final int? index;
  const GrammarSection({super.key, this.songID, this.index, required this.line, this.before, this.translation, required this.target});

  @override
  State<GrammarSection> createState() => _GrammarSectionState();
}

class _GrammarSectionState extends State<GrammarSection> {
  List<GrammarHit> _hits = const [];
  String _language = '';

  bool _all = false;

  @override
  void initState() {
    super.initState();
    _find();
  }

  @override
  void didUpdateWidget(GrammarSection old) {
    super.didUpdateWidget(old);
    if (old.line != widget.line || old.translation != widget.translation || old.target != widget.target) _find();
  }

  Future<void> _find() async {
    final w = widget;
    final language = Dictionaries.grammarLanguage(w.line, w.target);
    var hits = const <GrammarHit>[];
    if (language != null) {
      try {
        hits = (await Dictionaries.instance.grammar(language, w.target))?.find(w.line, translation: w.translation, before: w.before) ?? const [];
      } catch (_) {
        // the section is an extra: without its file the sheet is as before
      }
    }
    if (!mounted || w != widget) return;
    setState(() {
      _language = language ?? '';
      _hits = hits;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_hits.isEmpty) return const SizedBox.shrink();
    final t = context.theme;
    final (:hits, :first) = orderGrammar(_hits);
    final shown = _all ? hits : hits.take(first).toList();
    final left = hits.length - shown.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('문법'), style: TextStyle(fontSize: 14, height: 18 / 14, fontWeight: FontWeight.w500, letterSpacing: -0.28, color: t.textTertiary)),
        const SizedBox(height: 8),
        for (final h in shown)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _GrammarTile(h, key: ValueKey('grammar-${h.card.id}'), excerpt: h.excerpt(widget.line), language: _language, songID: widget.songID, index: widget.index),
          ),
        if (left > 0)
          TextButton(
            key: const ValueKey('grammar-more'),
            style: _flat(t),
            onPressed: () => setState(() => _all = true),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(tr('{0}개 더 보기', [left]), style: _link(t)),
              Icon(Icons.expand_more_rounded, size: 18, color: t.textSecondary),
            ]),
          ),
      ]),
    );
  }
}

ButtonStyle _flat(AppTheme t) => TextButton.styleFrom(
    padding: const EdgeInsets.symmetric(vertical: 4), minimumSize: const Size(0, 32), tapTargetSize: MaterialTapTargetSize.shrinkWrap, foregroundColor: t.textSecondary);
TextStyle _link(AppTheme t) => TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.textSecondary);

/// One card: its name, level and short meaning, the words of the line, a sentence on it, and under "더보기" an example
/// and the cards like it.
class _GrammarTile extends StatefulWidget {
  final GrammarHit hit;

  /// The words of the line it is about, and some around them.
  final ({String before, String words, String after})? excerpt;
  final String language;
  final String? songID;
  final int? index;
  const _GrammarTile(this.hit, {super.key, required this.excerpt, required this.language, this.songID, this.index});

  @override
  State<_GrammarTile> createState() => _GrammarTileState();
}

class _GrammarTileState extends State<_GrammarTile> {
  bool _more = false;

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final c = widget.hit.card;
    final small = TextStyle(fontSize: 14, height: 20 / 14, letterSpacing: -0.2, color: t.textSecondary);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 6),
      decoration: BoxDecoration(border: Border.all(color: t.stroke), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(c.title, style: TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w700, letterSpacing: -0.24, color: t.textPrimary))),
          const SizedBox(width: 8),
          LevelChip.of(context, c.level),
          GrammarStar(c, language: widget.language, songID: widget.songID, index: widget.index),
        ]),
        Text(c.meaning, style: TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w600, letterSpacing: -0.24, color: t.textPrimary)),
        // where the line has it: the words around it too, its own marked
        if (widget.excerpt case (:final before, :final words, :final after))
          Padding(
            key: ValueKey('grammar-words-${c.id}'),
            padding: const EdgeInsets.only(top: 6, bottom: 4, right: 6),
            child: Text.rich(TextSpan(children: [
              TextSpan(text: before),
              TextSpan(text: words, style: TextStyle(backgroundColor: t.marker, fontWeight: FontWeight.w700, color: t.brandInk)),
              TextSpan(text: after),
            ]), style: TextStyle(fontSize: 15, height: 22 / 15, letterSpacing: -0.2, color: t.textPrimary)),
          ),
        const SizedBox(height: 2),
        Padding(padding: const EdgeInsets.only(right: 6), child: Text(c.note, style: small)),
        if (_more) ...[GrammarExample(c), GrammarForms(c), GrammarRelated(c, language: widget.language)],
        TextButton(
          key: ValueKey('grammar-example-${c.id}'),
          style: _flat(t),
          onPressed: () => setState(() => _more = !_more),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(_more ? tr('접기') : tr('더보기'), style: _link(t)),
            Icon(_more ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 18, color: t.textSecondary),
          ]),
        ),
      ]),
    );
  }
}

/// The example of a card and what it means.
class GrammarExample extends StatelessWidget {
  final GrammarCard card;
  const GrammarExample(this.card, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final small = TextStyle(fontSize: 14, height: 20 / 14, letterSpacing: -0.2, color: t.textSecondary);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(border: Border(left: BorderSide(color: t.stroke, width: 2))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SelectableText(card.example, style: small.copyWith(fontSize: 15, color: t.textPrimary)),
        SelectableText(card.translation, style: small),
      ]),
    );
  }
}

/// Under a saved card: its example, its forms and the cards like it, as the app has them now.
class SavedGrammar extends StatelessWidget {
  final GrammarCard card;
  final String language;
  const SavedGrammar(this.card, {super.key, required this.language});

  @override
  Widget build(BuildContext context) => FutureBuilder<GrammarFinder?>(
        future: Dictionaries.instance.grammar(language, language == 'ko' ? 'en' : 'ko'),
        builder: (context, snap) {
          final now = snap.data?.allCards.where((c) => c.id == card.id).firstOrNull;
          final c = now == null ? card : card.refreshed(now);
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [GrammarExample(c), GrammarForms(c), GrammarRelated(c, language: language)]);
        },
      );
}

/// How a card's grammar is put on a word, a row for each case: other vowels: add 어, 먹다 → 먹어.
class GrammarForms extends StatelessWidget {
  final GrammarCard card;
  const GrammarForms(this.card, {super.key});

  @override
  Widget build(BuildContext context) {
    if (card.forms.isEmpty) return const SizedBox.shrink();
    final t = context.theme;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('붙이는 법'), style: TextStyle(fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w600, color: t.textSecondary)),
        for (final (at, examples, means) in card.forms)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(at, style: TextStyle(fontSize: 13, height: 18 / 13, color: t.textTertiary)),
              // 가다 → 가니까, and under it go → because I go
              for (final (i, x) in examples.split(' · ').indexed) ...[
                if (i > 0) const SizedBox(height: 4),
                Text(x, style: TextStyle(fontSize: 15, height: 21 / 15, letterSpacing: -0.2, color: t.textPrimary)),
                if (i < means.length) Text(means[i], style: TextStyle(fontSize: 14, height: 19 / 14, letterSpacing: -0.2, color: t.textSecondary)),
              ],
            ]),
          ),
      ]),
    );
  }
}

/// The cards that say the same in another form, a row each: gotta under have to.
class GrammarRelated extends StatelessWidget {
  final GrammarCard card;

  /// The language of the card, en or ko.
  final String language;
  const GrammarRelated(this.card, {super.key, required this.language});

  @override
  Widget build(BuildContext context) {
    if (card.related.isEmpty) return const SizedBox.shrink();
    final t = context.theme;
    return FutureBuilder<GrammarFinder?>(
      future: Dictionaries.instance.grammar(language, language == 'ko' ? 'en' : 'ko'),
      builder: (context, snap) {
        final by = {for (final c in snap.data?.allCards ?? const <GrammarCard>[]) c.id: c};
        final cards = [for (final id in card.related) ?by[id]];
        if (cards.isEmpty) return const SizedBox.shrink();
        return Padding(
          key: ValueKey('grammar-related-${card.id}'),
          padding: const EdgeInsets.only(top: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('비슷한 문법'), style: TextStyle(fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w600, color: t.textSecondary)),
            const SizedBox(height: 4),
            GrammarPieces([for (final c in cards) GrammarPiece(c, c.meaning)], language: language),
          ]),
        );
      },
    );
  }
}

/// Keeps a grammar card in the word book, with the line it was met in.
class GrammarStar extends StatelessWidget {
  final GrammarCard card;
  final String language;
  final String? songID;
  final int? index;
  const GrammarStar(this.card, {super.key, required this.language, this.songID, this.index});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final model = context.model;
    final saved = model.collection.isGrammarSaved(card.id, language);
    return IconButton(
      key: ValueKey('grammar-star-${card.id}'),
      tooltip: saved ? tr('단어장에서 빼기') : tr('단어장에 저장'),
      icon: Icon(saved ? Icons.star_rounded : Icons.star_outline_rounded, size: 22, color: saved ? t.brand : t.textTertiary),
      onPressed: () => model.toggleWord(card.title, card.meaning, kind: WordKind.grammar, songID: songID, index: index, lang: language, grammar: card),
    );
  }
}

/// The endings and particles of a word, a row each under its card: 이다 and 네 for 오랜만이네. A row has
/// its star, and opens to a sentence on it and an example.
class GrammarPieces extends StatefulWidget {
  final List<GrammarPiece> pieces;
  final String language;
  final String? songID;
  final int? index;
  const GrammarPieces(this.pieces, {super.key, required this.language, this.songID, this.index});

  @override
  State<GrammarPieces> createState() => _GrammarPiecesState();
}

class _GrammarPiecesState extends State<GrammarPieces> {
  int? _open;

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, p) in widget.pieces.indexed) ...[
        Divider(height: 1, color: t.stroke),
        InkWell(
          key: ValueKey('grammar-piece-${p.card.id}'),
          onTap: () => setState(() => _open = _open == i ? null : i),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 2, children: [
                    Text(p.card.title, style: TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w700, letterSpacing: -0.24, color: t.textPrimary)),
                    Text(p.meaning, style: TextStyle(fontSize: 15, height: 21 / 15, letterSpacing: -0.2, color: t.textPrimary)),
                    Icon(_open == i ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 18, color: t.textTertiary),
                  ]),
                ),
              ),
              const SizedBox(width: 8),
              LevelChip.of(context, p.card.level),
              GrammarStar(p.card, language: widget.language, songID: widget.songID, index: widget.index),
            ]),
            if (_open == i)
              Padding(
                padding: const EdgeInsets.only(right: 8, bottom: 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // why this word looks as it does comes first: it is what the reader tapped
                  if (p.how case (final how, final why))
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(8)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(how, style: TextStyle(fontSize: 15, height: 21 / 15, fontWeight: FontWeight.w700, letterSpacing: -0.2, color: t.textPrimary)),
                        const SizedBox(height: 2),
                        Text(why, style: TextStyle(fontSize: 14, height: 20 / 14, letterSpacing: -0.2, color: t.textSecondary)),
                      ]),
                    ),
                  Text(p.card.note, style: TextStyle(fontSize: 14, height: 20 / 14, letterSpacing: -0.2, color: t.textSecondary)),
                  GrammarExample(p.card),
                  GrammarForms(p.card),
                ]),
              ),
          ]),
        ),
      ],
    ]);
  }
}
