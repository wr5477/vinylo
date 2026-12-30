import 'package:flutter/material.dart' hide Route;

import '../app/app_model.dart';
import '../app/dictionaries.dart';
import '../app/i18n.dart';
import '../app/theme.dart';
import '../core/models.dart';
import 'components.dart';
import 'covers.dart';
import 'film_scene.dart';
import 'grammar_section.dart';
import 'line_detail.dart';
import 'phrase/caption_widgets.dart';
import 'phrase_share.dart';
import 'song_actions.dart';
import 'word_card.dart';

/// FG-08 Phrase box (RQ-12; the RQ-13 numbers are on My page), with the word book beside it (QA
/// #124). Saved lines read like film subtitles, grouped by song or by date, with five of them on
/// top each day (QA #96); each can be shared as a picture (QA #76).
class PhraseBoxView extends StatefulWidget {
  const PhraseBoxView({super.key});
  @override
  State<PhraseBoxView> createState() => _PhraseBoxViewState();
}

enum _Tab { sentences, words, grammar }

/// Pronunciation with a saved line: where the song has it on, and for someone learning Korean from
/// another app language, who may not read Hangul yet.
bool showsReading(AppModel model, String songID) => model.readingOn(songID) || (I18n.lang != 'ko' && model.targetFor(songID).code != 'ko');

class _PhraseBoxViewState extends State<PhraseBoxView> {
  _Tab tab = _Tab.sentences;
  bool bySong = true;

  /// Songs folded in the by-song view; kept while the app is open.
  final _folded = <String>{};

  /// What is searched for; null while the search field is closed.
  String? _query;

  static const _hintKey = 'phrases.shareHint.v1';

  bool _matches(Iterable<String?> texts) {
    final q = _query?.trim().toLowerCase() ?? '';
    return q.isEmpty || texts.any((s) => s != null && s.toLowerCase().contains(q));
  }

  CaptionData _caption(AppModel model, Phrase p) {
    final song = model.collection.song(p.songID);
    final target = model.targetFor(p.songID).code;
    final skipped = model.translationSkipped(p.songID);
    final reading = skipped || !showsReading(model, p.songID) ? null : model.collection.readingText(p.songID, p.index, target)?.trim();
    return CaptionData(
      id: p.id,
      songID: p.songID,
      text: model.collection.line(p.songID, p.index)?.text ?? '',
      translation: skipped ? null : model.collection.translationText(p.songID, p.index, target),
      reading: reading == null || reading.isEmpty ? null : reading,
      songTitle: song?.title ?? tr('삭제된 노래'),
      artist: song?.artist ?? '',
      cover: song?.coverPath == null ? null : CoverArt(path: song!.coverPath, radius: 4),
      scene: FilmBackdrop(song: song, seed: p.songID),
      savedAt: p.savedAt.toLocal(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final t = context.theme;
    final phrases = {for (final p in model.collection.phrases) p.id: p};
    final lines = [for (final p in phrases.values) _caption(model, p)];
    if (model.phrasesAsked case final words?) {
      model.phrasesAsked = null;
      tab = words ? _Tab.words : _Tab.sentences;
    }
    final words = [for (final w in model.collection.words) if (w.kind != WordKind.grammar) w];
    final grammar = [for (final w in model.collection.words) if (w.kind == WordKind.grammar) w];
    final entries = tab == _Tab.grammar ? grammar : words;
    final sentences = tab == _Tab.sentences;
    final searching = _query != null;
    final shown = [for (final c in lines) if (_matches([c.text, c.translation, c.reading, c.songTitle, c.artist])) c];
    final shownWords = [for (final w in entries) if (_matches([w.text, w.meaning, w.grammar?.note, w.line, w.songTitle, w.artist])) w];
    final empty = sentences ? lines.isEmpty : entries.isEmpty;
    return Scaffold(
      appBar: AppBar(
        title: searching
            ? TextField(
                autofocus: true,
                onChanged: (v) => setState(() => _query = v),
                textInputAction: TextInputAction.search,
                style: TextStyle(fontSize: 16, color: t.textPrimary),
                decoration: InputDecoration(
                    border: InputBorder.none, hintText: tr('문장, 해석, 노래 찾기'), hintStyle: TextStyle(fontSize: 16, color: t.textTertiary)),
              )
            : Text(tr('저장함')),
        actions: [
          if (searching || !empty)
            IconButton(
              tooltip: searching ? tr('닫기') : tr('검색'),
              icon: Icon(searching ? Icons.close_rounded : Icons.search_rounded),
              onPressed: () => setState(() => _query = searching ? null : ''),
            ),
        ],
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: EdgeInsets.only(top: 8, bottom: 20 + MediaQuery.paddingOf(context).bottom),
        children: [
          _inset(Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 8,
            children: [
              Wrap(spacing: 16, children: [
                _segment(t, tr('문장'), lines.length, _Tab.sentences),
                _segment(t, tr('단어'), words.length, _Tab.words),
                _segment(t, tr('문법'), grammar.length, _Tab.grammar),
              ]),
              if (!empty) ViewToggle(bySong: bySong, onChanged: (v) => setState(() => bySong = v)),
            ],
          )),
          const SizedBox(height: 8),
          if (empty)
            sentences ? _emptyLines(model) : _note(tab == _Tab.grammar ? tr('문법 카드의 ☆를 눌러 문법을 모아보세요.') : tr('해설의 ☆를 눌러 모르는 단어와 표현을 모아보세요.'))
          else if (sentences ? shown.isEmpty : shownWords.isEmpty)
            _note(tr('찾는 내용이 없어요'))
          else if (sentences) ...[
            if (!searching && model.prefs.getBool(_hintKey) != true) _hint(model),
            ..._groups(model, shown, (c) => (c.songID, c.songTitle, c.savedAt), (c) {
              final p = phrases[c.id]!;
              return Padding(
                padding: EdgeInsets.only(left: bySong ? 18 : 0),
                child: CaptionLine(
                  data: c,
                  showSong: !bySong,
                  onTap: () => _open(p),
                  onLongPress: () => _menu(model, p, c),
                  onUnsave: () => _unsave(model, p),
                ),
              );
            }),
          ] else
            ..._groups(model, shownWords, (w) => (w.songID ?? '', w.songTitle ?? '', w.savedAt.toLocal()),
                (w) => Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: _wordCard(model, w))),
        ],
      ),
    );
  }

  static Widget _inset(Widget child) => Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: child);

  /// Text tabs with an underline; the list is the content.
  Widget _segment(AppTheme t, String label, int n, _Tab value) {
    final on = tab == value;
    return Semantics(
      button: true,
      selected: on,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => setState(() => tab = value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(children: [
              TextSpan(
                  text: label, style: TextStyle(fontSize: 16, fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: on ? t.textPrimary : t.textTertiary)),
              TextSpan(text: ' $n', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: on ? t.brandInk : t.textTertiary)),
            ])),
            const SizedBox(height: 6),
            AnimatedContainer(duration: const Duration(milliseconds: 160), height: 2, width: on ? 28 : 0, color: t.textPrimary),
          ]),
        ),
      ),
    );
  }

  /// The entries under their song (the one saved to last comes first), or under dates, newest first.
  List<Widget> _groups<T>(AppModel model, List<T> items, (String, String, DateTime) Function(T) of, Widget Function(T) row) {
    final t = context.theme;
    final newest = [...items]..sort((a, b) => of(b).$3.compareTo(of(a).$3));
    final now = DateTime.now();
    final groups = <String, List<T>>{};
    for (final x in newest) {
      groups.putIfAbsent(bySong ? of(x).$1 : DateDivider.labelFor(of(x).$3, now), () => []).add(x);
    }
    return [
      for (final (i, g) in groups.entries.indexed) ...[
        if (!bySong)
          _inset(DateDivider(g.key))
        else ...[
          if (i > 0) _inset(Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Divider(color: t.stroke, height: 1))),
          _inset(_songHeader(model, g.key, of(g.value.first).$2, g.value.length)),
        ],
        // A search shows what it found in folded songs too.
        if (!bySong || _query != null || !_folded.contains(g.key)) ...[
          for (final x in g.value) FadeIn(index: i, child: _inset(row(x))),
          if (bySong && g.value.length > 1) _quizButton(model, g.key),
        ],
      ],
    ];
  }

  Widget _songHeader(AppModel model, String songID, String title, int count) {
    final song = model.collection.song(songID);
    final open = !_folded.contains(songID);
    return Semantics(
      button: true,
      expanded: open,
      child: SongGroupHeader(
        songID: songID,
        title: song?.title ?? (title.isEmpty ? tr('삭제된 노래') : title),
        artist: song?.artist ?? '',
        count: count,
        countLabel: tab == _Tab.sentences ? null : '$count',
        cover: song?.coverPath == null ? null : CoverArt(path: song!.coverPath, radius: 6),
        expanded: open,
        conquered: song?.isConquered ?? false,
        onTap: () => setState(() => open ? _folded.add(songID) : _folded.remove(songID)),
      ),
    );
  }

  /// From looking at the lines to practising them: the song's quiz.
  Widget _quizButton(AppModel model, String songID) {
    final song = model.collection.song(songID);
    if (song == null || !model.canQuiz(songID)) return const SizedBox();
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: 30),
        child: TextButton.icon(
          onPressed: () => openSongQuiz(context, song),
          style: TextButton.styleFrom(foregroundColor: context.theme.brandInk, padding: const EdgeInsets.symmetric(horizontal: 8)),
          icon: const Icon(Icons.bolt_rounded, size: 18),
          label: Text(tr('이 노래 퀴즈 풀기'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
        ),
      ),
    );
  }

  /// Once: holding a line is the way to its picture and the rest.
  Widget _hint(AppModel model) {
    final t = context.theme;
    return _inset(Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.only(left: 14),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Icon(Icons.touch_app_outlined, size: 18, color: t.brandInk),
        const SizedBox(width: 8),
        Expanded(child: Text(keepWords(tr('문장을 길게 누르면 이미지로 공유할 수 있어요')), style: TextStyle(letterSpacing: 0, fontSize: 13, height: 1.4, color: t.textSecondary))),
        IconButton(
          tooltip: tr('닫기'),
          icon: Icon(Icons.close_rounded, size: 18, color: t.textTertiary),
          onPressed: () => _hintSeen(model),
        ),
      ]),
    ));
  }

  void _hintSeen(AppModel model) {
    model.prefs.setBool(_hintKey, true);
    if (mounted) setState(() {});
  }

  Widget _emptyLines(AppModel model) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 48, 20, 0),
        child: Column(children: [
          SizedBox(
            width: 260,
            height: 150,
            child: FilmStillCard(
              tone: context.theme.brandInk,
              data: CaptionData(
                id: '',
                songID: 'vinylo',
                text: tr('마음에 드는 가사 한 줄'),
                translation: tr('여기에 자막처럼 모여요'),
                songTitle: 'Vinylo',
                artist: '',
                scene: const FilmBackdrop(song: null, seed: 'vinylo'),
                savedAt: DateTime(2026),
              ),
            ),
          ),
          const SizedBox(height: 24),
          _noteText(tr('가사 옆의 ☆를 눌러 마음에 드는 문장을 모아보세요.')),
          const SizedBox(height: 20),
          PrimaryButton(tr('노래 열고 ☆ 눌러보기'), onPressed: () {
            final song = model.collection.songsNewestFirst.where((s) => model.collection.linesFor(s.id).isNotEmpty).firstOrNull;
            model.selectTab(AppTab.library);
            if (song != null) model.push(PlayerRoute(song.id));
          }),
        ]),
      );

  Widget _note(String text) => Padding(padding: const EdgeInsets.fromLTRB(20, 56, 20, 0), child: _noteText(text));

  Widget _noteText(String text) =>
      Text(keepWords(text), textAlign: TextAlign.center, style: TextStyle(letterSpacing: 0, fontSize: 15, height: 1.45, color: context.theme.textSecondary));

  // ── A line ──

  void _open(Phrase p) => showLineDetail(context, songID: p.songID, index: p.index, canReplay: false);

  void _share(Phrase p) {
    _hintSeen(context.readModel);
    showPhraseShare(context, songID: p.songID, index: p.index);
  }

  /// Opens the song and starts it at this line; null where that can't work.
  VoidCallback? _playOf(AppModel model, Phrase p) {
    final song = model.collection.song(p.songID);
    final start = model.collection.line(p.songID, p.index)?.start;
    if (song == null || start == null || model.playsElsewhere) return null;
    return () {
      model.selectTab(AppTab.library);
      model.push(PlayerRoute(song.id));
      model.playSong(song, at: start);
    };
  }

  Future<void> _menu(AppModel model, Phrase p, CaptionData c) {
    _hintSeen(model);
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: context.theme.background,
      showDragHandle: true,
      builder: (sheet) {
        VoidCallback then(VoidCallback run) => () {
              Navigator.pop(sheet);
              run();
            };
        final play = _playOf(model, p);
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: PhraseActionSheet(
              data: c,
              onShare: then(() => _share(p)),
              onExplain: then(() => _open(p)),
              onPlay: play == null ? null : then(play),
              onRemove: then(() => _unsave(model, p)),
            ),
          ),
        );
      },
    );
  }

  void _unsave(AppModel model, Phrase p) {
    model.toggleSaved(p.songID, p.index);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        duration: const Duration(seconds: 5),
        content: Text(tr('문장을 삭제했어요')),
        action: SnackBarAction(
          label: tr('실행 취소'),
          onPressed: () {
            if (!model.collection.isSaved(p.songID, p.index)) model.toggleSaved(p.songID, p.index);
          },
        ),
      ));
  }

  /// The level of a saved word, read in the language of the line it came from: querer is Spanish.
  Widget _wordLevel(AppModel model, SavedWord w) {
    if (w.kind == WordKind.expression && w.level != null) {
      return ExpressionLevel(w.text, target: w.songID == null ? model.settings.targetLanguage : model.targetFor(w.songID!).code, meaning: w.meaning, language: w.language, guess: w.level);
    }
    if (w.language != null) return LevelChip(w.text, language: w.language);
    // an expression saved before entries had a language
    if (w.line == null || !Dictionaries.latinWord(w.text)) return LevelChip(w.text);
    final song = [if (w.songID != null) for (final l in model.collection.linesFor(w.songID!)) l.text];
    final now = Dictionaries.instance.languageNow(w.text, song: song, line: w.line);
    if (now != null) return LevelChip(w.text, language: now);
    return FutureBuilder<String?>(
      future: Dictionaries.instance.languageOf(w.text, song: song, line: w.line),
      builder: (context, snap) => snap.connectionState == ConnectionState.done ? LevelChip(w.text, language: snap.data) : const SizedBox.shrink(),
    );
  }

  /// A word book entry: the word and its meaning, then the line it came from (QA #124).
  Widget _wordCard(AppModel model, SavedWord w) {
    final t = context.theme;
    final full = SavedWord.fullForm(w.text);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(border: Border.all(color: t.stroke), borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
                Text.rich(TextSpan(children: [
                  TextSpan(text: w.text, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: t.textPrimary)),
                  if (full != null) TextSpan(text: '  = $full', style: TextStyle(fontSize: 14, color: t.textTertiary)),
                ])),
              ]),
            ]),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 36,
            child: Center(widthFactor: 1, child: w.kind != WordKind.grammar ? _wordLevel(model, w) : w.grammar == null ? null : LevelChip.of(context, w.grammar!.level)),
          ),
          SizedBox(
            width: 36,
            height: 36,
            child: IconButton(
              padding: EdgeInsets.zero,
              tooltip: tr('저장 취소'),
              icon: Icon(Icons.star_rounded, color: t.brand),
              onPressed: () {
                model.toggleWord(w.text, w.meaning, kind: w.kind, songID: w.songID, index: w.index, lang: w.language, grammar: w.grammar, level: w.level);
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(
                    duration: const Duration(seconds: 5),
                    content: Text(w.kind == WordKind.grammar ? tr('문법을 삭제했어요') : tr('단어를 삭제했어요')),
                    action: SnackBarAction(
                      label: tr('실행 취소'),
                      onPressed: () {
                        if (!model.collection.isEntrySaved(w)) model.restoreWord(w);
                      },
                    ),
                  ));
              },
            ),
          ),
        ]),
        if (w.meaning.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(w.meaning, style: TextStyle(fontSize: 15, height: 1.4, color: t.textPrimary)),
        ],
        if (w.grammar case final g?) ...[
          const SizedBox(height: 2),
          Text(g.note, style: TextStyle(fontSize: 14, height: 20 / 14, color: t.textSecondary)),
          GrammarExample(g),
          GrammarForms(g),
          GrammarRelated(g, language: w.language ?? 'en'),
        ],
        if (w.line != null) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(8)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(w.line!, style: TextStyle(fontSize: 14, height: 1.4, fontWeight: FontWeight.w600, color: t.textPrimary)),
              if (w.lineTranslation != null) ...[
                const SizedBox(height: 4),
                Text(w.lineTranslation!, style: TextStyle(fontSize: 13, height: 1.4, color: t.textSecondary)),
              ],
            ]),
          ),
        ],
        if (w.songTitle != null) ...[
          const SizedBox(height: 10),
          Row(children: [
            SizedBox(
              width: 18,
              height: 18,
              child: switch (model.collection.song(w.songID ?? '')?.coverPath) {
                final cover? => CoverArt(path: cover, radius: 3),
                _ => GeneratedCover(seed: w.songID ?? w.songTitle!, radius: 3),
              },
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text('${w.songTitle} · ${w.artist ?? ''}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: t.textSecondary)),
            ),
          ]),
        ],
      ]),
    );
  }
}
