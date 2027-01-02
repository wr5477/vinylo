import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/app_model.dart';
import '../app/dictionaries.dart';
import '../app/i18n.dart';
import '../app/platform_services.dart';
import '../app/theme.dart';
import '../core/llm.dart';
import '../core/japanese.dart';
import '../core/models.dart';
import 'explain_loader.dart';
import 'grammar_section.dart';
import 'phrase_share.dart';
import 'player_controls.dart';
import 'song_actions.dart';
import 'word_card.dart';

/// Opens FG-07 as the prototype's sheet: opens at about two thirds (06-1), drag up for full (06-2).
/// The player controls and the replay/save buttons stay fixed at the bottom.
/// Resolves to true when the user taps "이 줄 다시 듣기".
Future<bool?> showLineDetail(BuildContext context, {required String songID, required int index, required bool canReplay}) {
  final h = MediaQuery.of(context).size.height;
  final sheet = DraggableScrollableController();
  return showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    backgroundColor: context.theme.background,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    clipBehavior: Clip.antiAlias,
    builder: (_) => DraggableScrollableSheet(
      controller: sheet,
      expand: false,
      // Tall enough at first for the line, part of the explanation and the fixed controls.
      initialChildSize: (540 / h).clamp(0.5, 0.75),
      minChildSize: (300 / h).clamp(0.3, 0.45),
      maxChildSize: (760 / h).clamp(0.75, 0.95),
      snap: true,
      snapSizes: [(540 / h).clamp(0.5, 0.75)],
      builder: (_, scroll) => LineDetailView(songID: songID, index: index, canReplay: canReplay, scroll: scroll, sheet: sheet),
    ),
  );
}

/// FG-07 Line detail (RQ-11, ONRQ-5, ONRQ-12, ONRQ-13).
/// Generated on first tap with a skeleton loader, cached permanently afterwards.
class LineDetailView extends StatefulWidget {
  final String songID;
  final int index;
  final bool canReplay;
  final ScrollController? scroll;

  /// Moves the sheet up, out of the keyboard's way, while the translation is being written.
  final DraggableScrollableController? sheet;

  /// The engine for the first explanation; null uses the cache, then the current engine.
  @visibleForTesting
  final TranslationEngine? engine;
  const LineDetailView({super.key, required this.songID, required this.index, required this.canReplay, this.scroll, this.sheet, this.engine});

  @override
  State<LineDetailView> createState() => _LineDetailViewState();
}

class _LineDetailViewState extends State<LineDetailView> {
  // A notifier, so an open word card sees the explanation when it arrives.
  final _explanation = ValueNotifier<Explanation?>(null);
  Explanation? get explanation => _explanation.value;
  set explanation(Explanation? e) => _explanation.value = e;
  LLMError? error;
  bool isLoading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _load(engine: widget.engine);
      _findPicks();
      // for a song translated before its words were checked, or when that failed
      unawaited(context.readModel.checkSong(widget.songID));
    });
  }

  /// The line's words from the app's own dictionaries: there at once, while the AI works and when it can't.
  List<DictionaryPick> _picks = const [];

  Future<void> _findPicks() async {
    final model = context.readModel;
    final target = model.targetFor(widget.songID).code;
    final line = model.collection.line(widget.songID, widget.index)?.text;
    if (line == null) return;
    try {
      final picks = await Dictionaries.instance.picks(
        line,
        target,
        song: [for (final l in model.collection.linesFor(widget.songID)) l.text],
        translation: model.translationSkipped(widget.songID) ? null : model.collection.translationText(widget.songID, widget.index, target),
        // the hardest one alone, as the AI adds up to three of its own (Jun, 2026-12-30)
        most: model.currentEngine().isAvailable ? 1 : 3,
        check: model.songCheck(widget.songID),
      );
      if (mounted) setState(() => _picks = picks);
    } catch (e) {
      debugPrint('dictionary picks: $e');
    }
  }

  /// What the reader is writing over the translation; null when they are not.
  TextEditingController? _writing;
  double? _heightBefore;
  String? _lineNote;

  Future<void> _retranslate() async {
    HapticFeedback.lightImpact();
    setState(() => _lineNote = null);
    String? note;
    try {
      if (!await context.readModel.retranslateLine(widget.songID, widget.index)) note = tr('다시 번역해도 같은 결과예요.');
    } on LLMError catch (e) {
      note = e.kind == LLMErrorKind.refused ? tr('새 번역을 받지 못했어요.') : tr(e.userMessage);
    }
    if (!mounted) return;
    setState(() => _lineNote = note);
    if (note == null) unawaited(_findPicks());
  }

  void _undo() {
    HapticFeedback.lightImpact();
    context.readModel.undoLine(widget.songID, widget.index);
    setState(() => _lineNote = null);
    unawaited(_findPicks());
  }

  void _write(String translation) {
    setState(() {
      _lineNote = null;
      _writing = TextEditingController(text: translation)..selection = TextSelection.collapsed(offset: translation.length);
    });
    final sheet = widget.sheet;
    if (sheet == null || !sheet.isAttached) return;
    _heightBefore = sheet.size;
    unawaited(sheet.animateTo(1, duration: const Duration(milliseconds: 250), curve: Curves.easeOut)); // as far as it goes
  }

  void _endWriting({required bool keep}) {
    final field = _writing;
    if (field == null) return;
    if (keep) context.readModel.writeLine(widget.songID, widget.index, field.text);
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _writing = null);
    WidgetsBinding.instance.addPostFrameCallback((_) => field.dispose());
    if (keep) unawaited(_findPicks());
    final sheet = widget.sheet, before = _heightBefore;
    if (sheet != null && before != null && sheet.isAttached) unawaited(sheet.animateTo(before, duration: const Duration(milliseconds: 250), curve: Curves.easeOut));
  }

  /// The line's translation with what can be done about it: once more by the AI, by hand, back, or a report (Jun 1/2).
  List<Widget> _translation(AppModel model, AppTheme t, String translation) {
    final id = widget.songID, i = widget.index;
    if (_writing case final field?) {
      final border = OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: t.brandInk));
      return [
        const SizedBox(height: 8),
        TextField(
          controller: field,
          autofocus: true,
          minLines: 1,
          maxLines: 3,
          maxLength: 300,
          textInputAction: TextInputAction.done,
          onSubmitted: (v) => _endWriting(keep: v.trim().isNotEmpty),
          style: TextStyle(fontSize: 14, height: 18 / 14, letterSpacing: -0.21, color: t.textPrimary),
          cursorColor: t.brandInk,
          decoration: InputDecoration(
            isDense: true,
            counterText: '',
            filled: true,
            fillColor: t.surfaceRaised,
            enabledBorder: border,
            focusedBorder: border,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
        ),
        const SizedBox(height: 8),
        Row(children: [
          ValueListenableBuilder(
            valueListenable: field,
            builder: (_, v, _) => FilledButton(
              onPressed: v.text.trim().isEmpty ? null : () => _endWriting(keep: true),
              style: FilledButton.styleFrom(
                backgroundColor: t.accent,
                foregroundColor: t.onAccent,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                minimumSize: const Size(0, 36),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              child: Text(tr('저장'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => _endWriting(keep: false),
            style: TextButton.styleFrom(foregroundColor: t.textSecondary, minimumSize: const Size(0, 36)),
            child: Text(tr('취소'), style: const TextStyle(fontSize: 13)),
          ),
        ]),
      ];
    }
    if (model.isRetranslatingLine(id, i)) return [const SizedBox(height: 8), _LineLoader(like: translation)];
    final reported = model.wasReported(id, i), byReader = model.collection.translation(id, i, model.targetFor(id).code)?.isByReader ?? false;
    return [
      const SizedBox(height: 8),
      Text(translation, style: TextStyle(fontSize: 14, height: 18 / 14, letterSpacing: -0.21, color: t.textSecondary)),
      const SizedBox(height: 4),
      Row(children: [
        if (model.canUndoLine(id, i)) _LineAction(Icons.undo_rounded, tr('되돌리기'), _undo, color: t.brandInk),
        _LineAction(Icons.refresh_rounded, tr('이 줄 다시 번역'), _retranslate),
        _LineAction(Icons.edit_outlined, tr('번역 직접 수정'), () => _write(translation)),
        // Report this line's AI translation (Notion 11/19); the reader's own is none.
        if (!byReader) _LineAction(reported ? Icons.flag_rounded : Icons.flag_outlined, reported ? tr('신고함') : tr('번역 신고'), reported ? null : () => showReport(context, id, lineIndex: i)),
      ]),
      if (_lineNote case final note?) Text(note, style: TextStyle(fontSize: 12, height: 16 / 12, color: t.textTertiary)),
    ];
  }

  @override
  void dispose() {
    _writing?.dispose();
    _explanation.dispose();
    super.dispose();
  }

  /// Past this the sheet stops spinning and offers a retry; the answer may still come (QA #124).
  static const _timeout = Duration(seconds: 15);
  int _attempt = 0;

  Future<void> _load({TranslationEngine? engine}) async {
    final model = context.readModel;
    if (engine == null) {
      final cached = model.cachedExplanation(widget.songID, widget.index);
      if (cached != null && !model.explanationIsOld(widget.songID, widget.index)) {
        setState(() {
          explanation = cached;
          error = null;
        });
        return;
      }
      explanation ??= cached; // there while a newer one is asked for
    }
    final attempt = ++_attempt;
    setState(() {
      isLoading = true;
      error = null;
    });
    final pending = model.explain(widget.songID, widget.index, engine: engine);
    bool current() => mounted && attempt == _attempt;
    try {
      final e = await pending.timeout(_timeout);
      if (current()) setState(() => explanation = e);
    } on TimeoutException {
      if (current()) setState(() => error = LLMError(LLMErrorKind.unavailable, detail: tr('응답이 15초 넘게 오지 않았어요.')));
      // A late answer is still cached by the model, and shown here if nothing newer started.
      unawaited(pending.then((e) {
        if (current()) {
          setState(() {
            explanation = e;
            error = null;
          });
        }
      }, onError: (Object _) {}));
    } on LLMError catch (e) {
      if (current()) setState(() => error = e);
    } catch (_) {
      if (current()) setState(() => error = LLMError(LLMErrorKind.unavailable, detail: tr('해설을 불러오지 못했어요.')));
    } finally {
      if (current()) setState(() => isLoading = false);
    }
  }

  EngineKind? get _availableCloudEngine {
    final model = context.readModel;
    for (final k in [EngineKind.gemini, EngineKind.gateway]) {
      if (EngineFactory.make(k, model.apiKey(k), model.settings.engineConfig).isAvailable) return k;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final t = context.theme;
    final line = model.collection.line(widget.songID, widget.index);
    final saved = model.collection.isSaved(widget.songID, widget.index);
    final translation = model.translationSkipped(widget.songID) ? null : model.collection.translationText(widget.songID, widget.index, model.targetFor(widget.songID).code);

    // The controls and buttons are a fixed footer, visible at any sheet height; only the
    // explanation above them scrolls.
    return Column(children: [
      Expanded(
        child: CustomScrollView(controller: widget.scroll, slivers: [
      // Header: grab handle, line, translation and the save star (Figma p-sh-head). Pinned, so
      // the line stays in sight over the explanation and its loader (QA #50).
      PinnedHeaderSliver(
        child: Container(
          decoration: BoxDecoration(color: t.background, border: Border(bottom: BorderSide(color: t.stroke))),
          padding: const EdgeInsets.fromLTRB(20, 0, 10, 20),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 12),
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: t.stroke, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const SizedBox(height: 4),
                  // Words open a dictionary card (QA #124).
                  TappableLine(
                    text: line?.text ?? '',
                    style: TextStyle(fontSize: 18, height: 24 / 18, fontWeight: FontWeight.w700, letterSpacing: -0.36, color: t.textPrimary),
                    target: model.targetFor(widget.songID).code,
                    translation: translation,
                    songID: widget.songID,
                    index: widget.index,
                    explanation: _explanation,
                  ),
                  if (translation != null) ..._translation(model, t, translation),
                ]),
              ),
              if (line != null)
                IconButton(
                  tooltip: tr('이미지로 공유하기'),
                  onPressed: () => showPhraseShare(context, songID: widget.songID, index: widget.index),
                  icon: Icon(Icons.ios_share_rounded, size: 22, color: t.textTertiary),
                ),
              IconButton(
                tooltip: saved ? tr('담은 문장에서 빼기') : tr('문장 담기'),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  model.toggleSaved(widget.songID, widget.index);
                },
                icon: Icon(saved ? Icons.star_rounded : Icons.star_outline_rounded, size: 28, color: saved ? t.brand : t.textTertiary),
              ),
            ]),
          ]),
        ),
      ),
      SliverPadding(padding: const EdgeInsets.fromLTRB(20, 24, 20, 16), sliver: SliverToBoxAdapter(child: _content(model))),
        ]),
      ),
      _footer(model, t, saved),
    ]);
  }

  Widget _footer(AppModel model, AppTheme t, bool saved) {
    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(color: t.background, border: Border(top: BorderSide(color: t.stroke))),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          // The player's controls stay at hand while reading (Figma line sheet).
          PlaybackControls(songID: widget.songID, compact: true, colors: ControlColors.of(t)),
          const SizedBox(height: 8),
          Row(children: [
            // Another music app on iOS can't be moved to the line (Jun, 12/30).
            if (!model.playsElsewhere) ...[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: widget.canReplay ? () => Navigator.pop(context, true) : null,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: t.textPrimary,
                    side: BorderSide(color: t.stroke),
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.replay_rounded, size: 18),
                  label: Text(tr('이 줄 다시 듣기'),
                      maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(width: 10),
            ],
            // A new explanation with the current engine, past the cache (QA #50); the line's
            // translation stays. Saving the line stays on the star in the header.
            Expanded(
              child: FilledButton.icon(
                onPressed: isLoading
                    ? null
                    : () {
                        HapticFeedback.lightImpact();
                        _load(engine: model.currentEngine());
                      },
                style: FilledButton.styleFrom(
                  backgroundColor: t.accent,
                  foregroundColor: t.onAccent,
                  minimumSize: const Size(0, 48),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: Text(tr('해설 다시 받기'),
                    maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ),
            ),
          ]),
        ]),
      ),
    );
  }

  Widget _content(AppModel model) {
    final t = context.theme;
    final text = model.collection.line(widget.songID, widget.index)?.text;
    // The words and expressions, then what the AI is doing or has found besides (Jun, 2026-12-30).
    final children = <Widget>[
      ..._expressions(text ?? ''),
      AnimatedSwitcher(
        duration: const Duration(milliseconds: 200),
        layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
        child: _aiPart(model),
      ),
    ];

    final cloud = _availableCloudEngine;
    if (model.settings.engine == EngineKind.onDevice && explanation != null && cloud != null) {
      children.add(TextButton.icon(
        onPressed: isLoading ? null : () => _load(engine: EngineFactory.make(cloud, model.apiKey(cloud), model.settings.engineConfig)),
        icon: Icon(Icons.auto_awesome, size: 16, color: t.brandInk),
        label: Text(tr('더 정확한 해설 보기 (내 API 키)'), style: TextStyle(fontSize: 13, color: t.brandInk)),
      ));
    }
    // Found on the phone, so there while the explanation loads, and without one too.
    if (text != null) {
      children.add(GrammarSection(
        songID: widget.songID,
        index: widget.index,
        line: text,
        before: model.collection.line(widget.songID, widget.index - 1)?.text,
        translation: model.translationSkipped(widget.songID) ? null : model.collection.translationText(widget.songID, widget.index, model.targetFor(widget.songID).code),
        target: model.targetFor(widget.songID).code,
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }

  /// One list: the dictionary's words, where an expression of the AI about the same words takes their place, then the AI's
  /// other ones, so that nothing the reader is looking at moves.
  List<Widget> _expressions(String line) {
    final t = context.theme;
    final left = [...?explanation?.expressions];
    final placed = <Expression>[];
    Widget ai(Expression x, [DictionaryPick? instead]) => _ExpressionCard(
          x,
          key: ValueKey('ai-${x.phrase}'),
          // a word saved before the AI answered stays saved, with its star
          star: instead != null && context.model.collection.isWordSaved(instead.card.headword, lang: instead.language) ? _pickStar(instead) : _wordStar(x),
          language: _languageOf(x),
          songID: widget.songID,
          index: widget.index,
        );
    final cards = <Widget>[];
    for (final p in _picks) {
      if (placed.any((x) => p.sameWords(x.phrase, line))) continue;
      final better = left.where((x) => p.sameWords(x.phrase, line)).firstOrNull;
      if (better != null) {
        left.remove(better);
        placed.add(better);
        cards.add(ai(better, p));
      } else {
        cards.add(_DictionaryCard(p, key: ValueKey('dict-${p.card.headword}'), star: _pickStar(p)));
      }
    }
    cards.addAll(left.map(ai));
    if (cards.isEmpty) return const [];
    return [
      Text(tr('이 줄의 단어와 표현'), style: TextStyle(fontSize: 14, height: 18 / 14, fontWeight: FontWeight.w500, letterSpacing: -0.28, color: t.textTertiary)),
      const SizedBox(height: 8),
      for (final (i, c) in cards.indexed) ...[if (i > 0) const SizedBox(height: 16), c],
      const SizedBox(height: 20),
    ];
  }

  /// Under the words: the AI at work, a retry when it failed, the hidden meaning it found, or that there is nothing more.
  Widget _aiPart(AppModel model) {
    final t = context.theme;
    final small = TextStyle(fontSize: 14, height: 20 / 14, letterSpacing: -0.2, color: t.textSecondary);
    // What there is stays while a new answer is asked for, and when none comes.
    final e = explanation;
    final hidden = e?.hidden;
    final found = hidden != null || e != null && e.expressions.isNotEmpty;
    final Widget? status;
    final String state;
    if (error case final err?) {
      state = 'error';
      status = _AiBox(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(err.kind == LLMErrorKind.refused ? tr('현재 엔진에서는 이 해설을 제공할 수 없어요.') : tr('해설을 불러오지 못했어요 — {0}', [tr(err.userMessage)]), style: small),
          Wrap(spacing: 8, children: [
            TextButton.icon(
              onPressed: () => _load(engine: e == null ? null : model.currentEngine()),
              style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 40)),
              icon: Icon(Icons.refresh_rounded, size: 18, color: t.textPrimary),
              label: Text(tr('다시 시도'), style: TextStyle(color: t.textPrimary, fontWeight: FontWeight.w600)),
            ),
            if (model.settings.engine != EngineKind.onDevice)
              TextButton(
                onPressed: () => _load(engine: EngineFactory.make(EngineKind.onDevice, null)),
                style: TextButton.styleFrom(minimumSize: const Size(0, 40)),
                child: Text(tr('온디바이스로 시도'), style: TextStyle(color: t.textPrimary, fontWeight: FontWeight.w600)),
              ),
          ]),
        ]),
      );
    } else if (isLoading || e == null) {
      state = 'loading';
      status = const _AiBox(child: ExplainLoader());
    } else if (!found) {
      state = 'nothing';
      status = _AiBox(child: Text(tr('더 알아둘 슬랭이나 숨은 맥락은 없어요.'), style: small));
    } else {
      state = 'done';
      status = null;
    }
    return Padding(
      key: ValueKey('ai-$state-${hidden != null}'),
      padding: const EdgeInsets.only(bottom: 28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (hidden != null) _HiddenCard(hidden),
        if (hidden != null && status != null) const SizedBox(height: 10),
        ?status,
        // there for who looks for it, out of the way of who reads
        if (found)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              Icon(Icons.auto_awesome, size: 10, color: t.brandInk),
              const SizedBox(width: 4),
              Flexible(child: Text(tr('AI 해설은 틀릴 수 있어요.'), style: TextStyle(fontSize: 10, height: 13 / 10, color: t.textTertiary))),
            ]),
          ),
      ]),
    );
  }

  /// The language of an expression of this line, null when it can't be told.
  String? _languageOf(Expression x) {
    final lines = context.model.collection;
    final song = [for (final l in lines.linesFor(widget.songID)) l.text];
    return SavedWord.scriptLanguage(x.phrase) ??
        (isJapaneseLine(x.phrase, song) ? 'ja' : null) ??
        Dictionaries.instance.languageNow(x.phrase, song: song, line: lines.line(widget.songID, widget.index)?.text);
  }

  /// Saves the expression to the word book with the meaning it has in this line (QA #124).
  Widget _wordStar(Expression x) {
    final model = context.model;
    final t = context.theme;
    final song = [for (final l in model.collection.linesFor(widget.songID)) l.text];
    final line = model.collection.line(widget.songID, widget.index)?.text;
    final lang = _languageOf(x);
    final saved = model.collection.isWordSaved(x.phrase, lang: lang);
    return SizedBox(
      width: 36,
      height: 36,
      child: IconButton(
        padding: EdgeInsets.zero,
        tooltip: saved ? tr('단어장에서 빼기') : tr('단어장에 저장'),
        icon: Icon(saved ? Icons.star_rounded : Icons.star_outline_rounded, size: 22, color: saved ? t.brand : t.textTertiary),
        onPressed: () async {
          if (saved) {
            model.toggleWord(x.phrase, x.meaning, kind: WordKind.expression, songID: widget.songID, index: widget.index, lang: lang);
            return;
          }
          // A single word the dictionary knows is saved with the dictionary's meaning.
          final translation = model.translationSkipped(widget.songID) ? null : model.collection.translationText(widget.songID, widget.index, model.targetFor(widget.songID).code);
          final d = await dictionaryEntry(x.phrase, model.targetFor(widget.songID).code, [translation, x.meaning].whereType<String>().join(' '),
              line: line, song: song);
          final known = d?.lang ?? lang ?? await Dictionaries.instance.languageOf(x.phrase, song: song, line: line);
          if (!mounted || model.collection.isWordSaved(x.phrase, lang: known)) return;
          model.toggleWord(x.phrase, d?.meaning ?? x.meaning, kind: d == null ? WordKind.expression : WordKind.word, songID: widget.songID, index: widget.index, lang: known, level: d == null ? x.level : null);
        },
      ),
    );
  }

  /// Saves a word of the dictionary as its card does.
  Widget _pickStar(DictionaryPick p) {
    final model = context.model;
    final t = context.theme;
    final saved = model.collection.isWordSaved(p.card.headword, lang: p.language);
    return SizedBox(
      width: 36,
      height: 36,
      child: IconButton(
        padding: EdgeInsets.zero,
        tooltip: saved ? tr('단어장에서 빼기') : tr('단어장에 저장'),
        icon: Icon(saved ? Icons.star_rounded : Icons.star_outline_rounded, size: 22, color: saved ? t.brand : t.textTertiary),
        onPressed: () => model.toggleWord(p.card.headword, savedMeaning(p.card) ?? p.meaning, songID: widget.songID, index: widget.index, lang: p.language),
      ),
    );
  }
}

/// An icon under the line's translation; its name shows on a long press and is read aloud.
class _LineAction extends StatelessWidget {
  final IconData icon;
  final String name;
  final VoidCallback? onTap;
  final Color? color;
  const _LineAction(this.icon, this.name, this.onTap, {this.color});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return IconButton(
      tooltip: name,
      onPressed: onTap,
      // the first one lines up with the text above
      alignment: Alignment.centerLeft,
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        fixedSize: const Size(40, 36),
        minimumSize: const Size(40, 36),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: color ?? t.textTertiary,
        disabledForegroundColor: t.textTertiary,
        highlightColor: Colors.transparent,
        splashFactory: NoSplash.splashFactory,
      ),
      icon: Icon(icon, size: 18),
    );
  }
}

/// In the translation's place while the line is translated again. As tall as what it stands for, so nothing moves.
class _LineLoader extends StatefulWidget {
  final String like;
  const _LineLoader({required this.like});

  @override
  State<_LineLoader> createState() => _LineLoaderState();
}

class _LineLoaderState extends State<_LineLoader> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.of(context).disableAnimations) {
      _turn.stop();
    } else if (!_turn.isAnimating) {
      _turn.repeat();
    }
  }

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Stack(alignment: Alignment.centerLeft, children: [
        ExcludeSemantics(child: Text(widget.like, style: const TextStyle(fontSize: 14, height: 18 / 14, letterSpacing: -0.21, color: Colors.transparent))),
        FractionallySizedBox(
          widthFactor: 0.7,
          child: Container(height: 12, decoration: BoxDecoration(color: t.stroke, borderRadius: BorderRadius.circular(6))),
        ),
      ]),
      const SizedBox(height: 4),
      SizedBox(
        height: 36,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          RotationTransition(turns: _turn, child: Icon(Icons.refresh_rounded, size: 18, color: t.brandInk)),
          const SizedBox(width: 6),
          Text(tr('번역하는 중'), style: TextStyle(fontSize: 12, color: t.brandInk)),
        ]),
      ),
    ]);
  }
}

/// The frame of what the AI says under the words.
class _AiBox extends StatelessWidget {
  final Widget child;
  const _AiBox({required this.child});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(border: Border.all(color: t.stroke), borderRadius: BorderRadius.circular(12)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: Icon(Icons.auto_awesome, size: 16, color: t.brandInk)),
        const SizedBox(width: 8),
        Expanded(child: child),
      ]),
    );
  }
}

/// A word of the line with its dictionary meaning.
class _DictionaryCard extends StatelessWidget {
  final DictionaryPick p;
  final Widget star;
  const _DictionaryCard(this.p, {super.key, required this.star});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final body = TextStyle(fontSize: 16, height: 22 / 16, letterSpacing: -0.24, color: t.textPrimary);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: t.marker, borderRadius: BorderRadius.circular(4)),
              child: Text(p.card.headword, style: body.copyWith(fontWeight: FontWeight.w700, color: t.brandInk)),
            ),
            if (p.card.reading case final r? when r != p.card.headword) Text(r, style: TextStyle(fontSize: 14, color: t.textTertiary)),
          ]),
        ),
        const SizedBox(width: 8),
        if (p.level case final l?) LevelChip.of(context, l),
        star,
      ]),
      const SizedBox(height: 4),
      SelectableText(p.meaning, style: body.copyWith(fontWeight: FontWeight.w600)),
    ]);
  }
}

/// The line's punchline or the reference behind it; only lines that have one show this.
class _HiddenCard extends StatelessWidget {
  final HiddenMeaning h;
  const _HiddenCard(this.h);

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(border: Border.all(color: t.stroke), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          // the same sparkle as on the AI's expressions (Jun, 2026-12-30)
          Icon(Icons.auto_awesome, size: 16, color: t.brandInk, semanticLabel: 'AI'),
          const SizedBox(width: 6),
          Text(h.kind == HiddenKind.punchline ? tr('펀치라인') : tr('숨은 맥락'),
              style: TextStyle(fontSize: 14, height: 18 / 14, fontWeight: FontWeight.w600, letterSpacing: -0.28, color: t.brandInk)),
        ]),
        const SizedBox(height: 8),
        Text('“${h.quote}”', style: TextStyle(fontSize: 14, height: 20 / 14, letterSpacing: -0.2, color: t.textSecondary)),
        const SizedBox(height: 4),
        SelectableText(h.text, style: TextStyle(fontSize: 16, height: 22 / 16, letterSpacing: -0.24, color: t.textPrimary)),
      ]),
    );
  }
}

/// A word or expression of the line: its meaning and a note, and under "더보기" an example with its
/// translation.
class _ExpressionCard extends StatefulWidget {
  final Expression x;
  final Widget star;

  /// The language of the expression, when it can be told.
  final String? language;
  final String songID;
  final int index;
  const _ExpressionCard(this.x, {super.key, required this.star, required this.language, required this.songID, required this.index});

  @override
  State<_ExpressionCard> createState() => _ExpressionCardState();
}

class _ExpressionCardState extends State<_ExpressionCard> {
  bool _more = false;

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final x = widget.x;
    final body = TextStyle(fontSize: 16, height: 22 / 16, letterSpacing: -0.24, color: t.textPrimary);
    final small = TextStyle(fontSize: 14, height: 20 / 14, letterSpacing: -0.2, color: t.textSecondary);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(color: t.marker, borderRadius: BorderRadius.circular(4)),
              child: Text(x.phrase, style: body.copyWith(fontWeight: FontWeight.w700, color: t.brandInk)),
            ),
            if (SavedWord.fullForm(x.phrase) ?? (x.full.isEmpty ? null : x.full) case final full?) Text('= $full', style: TextStyle(fontSize: 14, color: t.textTertiary)),
            // from the AI, unlike the dictionary's
            Icon(Icons.auto_awesome, size: 13, color: t.brandInk, semanticLabel: 'AI'),
          ]),
        ),
        const SizedBox(width: 8),
        ExpressionLevel(x.phrase, target: context.model.targetFor(widget.songID).code, meaning: x.meaning, language: widget.language, guess: x.level),
        widget.star,
      ]),
      const SizedBox(height: 4),
      // Explanations kept from before have no note; their meaning is the whole explanation.
      SelectableText(x.meaning, style: x.note.isEmpty ? body : body.copyWith(fontWeight: FontWeight.w600)),
      if (x.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: SelectableText(x.note, style: small)),
      if (x.example.isNotEmpty) ...[
        TextButton(
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 4),
            minimumSize: const Size(0, 32),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            foregroundColor: t.textSecondary,
          ),
          onPressed: () => setState(() => _more = !_more),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(_more ? tr('접기') : tr('더보기'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.textSecondary)),
            Icon(_more ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 18, color: t.textSecondary),
          ]),
        ),
        if (_more)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.only(left: 12),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: t.stroke, width: 2))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Its words open the word card too, as the line's do.
              TappableLine(
                text: x.example,
                style: body.copyWith(fontSize: 15),
                target: context.model.targetFor(widget.songID).code,
                translation: x.exampleTranslation.isEmpty ? null : x.exampleTranslation,
                songID: widget.songID,
                index: widget.index,
              ),
              if (x.exampleTranslation.isNotEmpty) ...[
                const SizedBox(height: 2),
                SelectableText(x.exampleTranslation, style: small),
              ],
            ]),
          ),
      ],
    ]);
  }
}
