import 'package:flutter/material.dart' hide Route;
import 'package:flutter/services.dart';

import '../app/app_model.dart';
import '../app/i18n.dart';
import '../app/theme.dart';
import '../core/collection.dart' show ShelfEntry;
import '../core/models.dart';
import '../core/romanize.dart';
import 'components.dart';
import 'line_detail.dart';
import 'phrase/caption_widgets.dart';
import 'phrase/cinema_widgets.dart';
import 'phrase_share.dart';
import 'song_actions.dart';
import 'vintage/vintage.dart';
import 'word_card.dart';

/// FG-08 Phrase box (RQ-12; the RQ-13 numbers are on My page), with the word book beside it (QA
/// #124). Saved lines are cuts of a film with subtitles in both languages, by song or by date, with
/// five of them on top each day (QA #96); each can be shared as a picture (QA #76).
class PhraseBoxView extends StatefulWidget {
  const PhraseBoxView({super.key});
  @override
  State<PhraseBoxView> createState() => _PhraseBoxViewState();
}

/// Pronunciation with a saved line: where the song has it on, and for someone learning Korean from
/// another app language, who may not read Hangul yet.
bool showsReading(AppModel model, String songID) => model.readingOn(songID) || (I18n.lang != 'ko' && model.targetFor(songID).code != 'ko');

class _PhraseBoxViewState extends State<PhraseBoxView> {
  PhraseSegment tab = PhraseSegment.lines;
  bool bySong = true;

  /// Songs folded in the by-song view; kept while the app is open.
  final _folded = <String>{};

  /// What is searched for; null while the search field is closed.
  String? _query;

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
      coverPath: song?.coverPath,
      savedAt: p.savedAt.toLocal(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final phrases = {for (final p in model.collection.phrases) p.id: p};
    final lines = [for (final p in phrases.values) _caption(model, p)];
    if (model.phrasesAsked case final words?) {
      model.phrasesAsked = null;
      tab = words ? PhraseSegment.words : PhraseSegment.lines;
    }
    final words = model.collection.words;
    final sentences = tab == PhraseSegment.lines;
    final searching = _query != null;
    final today = sentences && !searching ? pickTodayLines([for (final c in lines) if (c.text.isNotEmpty) c], DateTime.now()) : const <CaptionData>[];
    final shown = [for (final c in lines) if (_matches([c.text, c.translation, c.reading, c.songTitle, c.artist])) c];
    final shownWords = [for (final w in words) if (_matches([w.text, w.meaning, w.line, w.songTitle, w.artist])) w];
    final empty = sentences ? lines.isEmpty : words.isEmpty;
    String? timecode(String songID, int index) => lineTimecode(model.collection.line(songID, index)?.start);
    // Always the dark theatre, in the light theme too.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: Vintage.filmBlack,
        body: SafeArea(
          bottom: false,
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.only(bottom: 20 + MediaQuery.paddingOf(context).bottom),
            children: [
              if (searching)
                _searchField()
              else
                CinemaMasthead(
                  lines: lines.length,
                  songs: {for (final c in lines) c.songID}.length,
                  segment: tab,
                  bySong: bySong,
                  showSort: !empty,
                  onSegment: (v) => setState(() => tab = v),
                  onSort: (v) => setState(() => bySong = v),
                  onSearch: empty ? null : () => setState(() => _query = ''),
                ),
              if (today.isNotEmpty)
                TodayScenes(
                  lines: today,
                  timecodeOf: (c) => timecode(c.songID, phrases[c.id]!.index),
                  onTap: (c) => _open(phrases[c.id]!),
                  playOf: (c) => _playOf(model, phrases[c.id]!),
                  onShare: (c) => _share(phrases[c.id]!),
                ),
              if (empty)
                sentences ? _emptyLines(model) : _note(tr('해설의 ☆를 눌러 모르는 단어와 표현을 모아보세요.'))
              else if (sentences ? shown.isEmpty : shownWords.isEmpty)
                _note(tr('찾는 내용이 없어요'))
              else if (sentences)
                ..._groups(model, shown, (c) => (c.songID, c.songTitle, c.savedAt), (c) {
                  final p = phrases[c.id]!;
                  return CinemaRow(
                    data: c,
                    timecode: timecode(p.songID, p.index),
                    showTitle: !bySong,
                    meta: bySong ? dotDate(c.savedAt) : null,
                    onTap: () => _open(p),
                    onLongPress: () => _menu(model, p, c),
                    onShare: () => _share(p),
                    onUnsave: () => _unsave(model, p),
                  );
                })
              else
                ..._groups(model, shownWords, (w) => (w.songID ?? '', w.songTitle ?? '', w.savedAt.toLocal()), (w) => _word(model, w, timecode)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _searchField() => Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 10, 8),
        child: Row(children: [
          Expanded(
            child: TextField(
              autofocus: true,
              onChanged: (v) => setState(() => _query = v),
              textInputAction: TextInputAction.search,
              cursorColor: Vintage.subYellow,
              keyboardAppearance: Brightness.dark,
              style: const TextStyle(fontSize: 16, color: Vintage.subYellow),
              decoration: InputDecoration(
                border: InputBorder.none,
                hintText: tr('문장, 해석, 노래 찾기'),
                hintStyle: const TextStyle(fontSize: 16, color: Vintage.subYellowDim),
              ),
            ),
          ),
          IconButton(
            tooltip: tr('닫기'),
            icon: const Icon(Icons.close_rounded, color: Vintage.subYellowDim),
            onPressed: () => setState(() => _query = null),
          ),
        ]),
      );

  static Widget _inset(Widget child) => Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: child);

  /// The entries under their song as chapters (the one saved to last comes first), or under dates,
  /// newest first.
  List<Widget> _groups<T>(AppModel model, List<T> items, (String, String, DateTime) Function(T) of, Widget Function(T) row) {
    final newest = [...items]..sort((a, b) => of(b).$3.compareTo(of(a).$3));
    final groups = <String, List<T>>{};
    for (final x in newest) {
      groups.putIfAbsent(bySong ? of(x).$1 : dotDate(of(x).$3), () => []).add(x);
    }
    final chapters = _chapters(model);
    return [
      for (final (i, g) in groups.entries.indexed) ...[
        _inset(bySong ? _chapter(model, g.key, chapters[g.key] ?? groups.length - i, of(g.value.first).$2, g.value.length) : SceneDateDivider(of(g.value.first).$3)),
        // A search shows what it found in folded songs too.
        if (!bySong || _query != null || !_folded.contains(g.key))
          for (final x in g.value) FadeIn(index: i, child: _inset(row(x))),
      ],
    ];
  }

  /// Numbers the songs of this tab in the order they were first saved from.
  Map<String, int> _chapters(AppModel model) {
    final saved = tab == PhraseSegment.lines
        ? [for (final p in model.collection.phrases) (p.songID, p.savedAt)]
        : [for (final w in model.collection.words) (w.songID ?? '', w.savedAt)];
    saved.sort((a, b) => a.$2.compareTo(b.$2));
    final out = <String, int>{};
    for (final (id, _) in saved) {
      out.putIfAbsent(id, () => out.length + 1);
    }
    return out;
  }

  Widget _chapter(AppModel model, String songID, int number, String title, int count) {
    final song = model.collection.song(songID);
    final open = !_folded.contains(songID);
    final name = song?.title ?? (title.isEmpty ? tr('삭제된 노래') : title);
    return Semantics(
      button: true,
      expanded: open,
      child: ChapterHeader(
        chapter: number,
        title: name,
        titleRomanized: I18n.lang == 'ko' ? null : ShelfEntry.romanizedTitle(name),
        artist: song?.artist ?? '',
        count: count,
        words: tab != PhraseSegment.lines,
        open: open,
        onTap: () => setState(() => open ? _folded.add(songID) : _folded.remove(songID)),
        onMenu: song == null ? null : () => _songMenu(model, song),
      ),
    );
  }

  /// From looking at the lines to practising them, or to the song.
  Future<void> _songMenu(AppModel model, Song song) {
    final t = context.theme;
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      backgroundColor: t.background,
      showDragHandle: true,
      builder: (sheet) {
        Widget item(IconData icon, String label, VoidCallback run) => ListTile(
              leading: Icon(icon, size: 22, color: t.textPrimary),
              title: Text(label, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500, color: t.textPrimary)),
              onTap: () {
                Navigator.pop(sheet);
                run();
              },
            );
        return SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (model.canQuiz(song.id)) item(Icons.bolt_rounded, tr('이 노래 퀴즈 풀기'), () => openSongQuiz(context, song)),
            item(Icons.lyrics_outlined, tr('가사 보기'), () => _openSong(model, song)),
            const SizedBox(height: 8),
          ]),
        );
      },
    );
  }

  static void _openSong(AppModel model, Song song) {
    model.selectTab(AppTab.library);
    model.push(PlayerRoute(song.id));
  }

  Widget _emptyLines(AppModel model) => Padding(
        padding: const EdgeInsets.only(top: 40),
        child: CinemaEmpty(onStart: () {
          final song = model.collection.songsNewestFirst.where((s) => model.collection.linesFor(s.id).isNotEmpty).firstOrNull;
          song == null ? model.selectTab(AppTab.library) : _openSong(model, song);
        }),
      );

  Widget _note(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 72, 24, 0),
        child: SubtitleText(keepWords(text), size: 16, weight: FontWeight.w400),
      );

  // ── A line ──

  void _open(Phrase p) => showLineDetail(context, songID: p.songID, index: p.index, canReplay: false);

  void _share(Phrase p) => showPhraseShare(context, songID: p.songID, index: p.index);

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

  Future<void> _menu(AppModel model, Phrase p, CaptionData c) => showModalBottomSheet<void>(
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

  void _unsave(AppModel model, Phrase p) {
    model.toggleSaved(p.songID, p.index);
    _undo(tr('문장을 삭제했어요'), () {
      if (!model.collection.isSaved(p.songID, p.index)) model.toggleSaved(p.songID, p.index);
    });
  }

  /// A word book entry: the word, its meaning and where it was heard (QA #124).
  Widget _word(AppModel model, SavedWord w, String? Function(String, int) timecode) {
    final songID = w.songID, index = w.index;
    final song = songID == null ? null : model.collection.song(songID);
    final known = song != null && index != null && model.collection.line(song.id, index) != null;
    final full = SavedWord.fullForm(w.text);
    final korean = RegExp('[가-힣]').hasMatch(w.text);
    return WordCut(
      source: CaptionData(
        id: w.id,
        songID: songID ?? w.songTitle ?? w.text,
        text: w.line ?? '',
        songTitle: w.songTitle ?? '',
        artist: w.artist ?? '',
        coverPath: song?.coverPath,
        savedAt: w.savedAt.toLocal(),
      ),
      word: full == null ? w.text : '${w.text} = $full',
      reading: korean && I18n.lang != 'ko' ? Romanize.hangul(w.text) : null,
      meaning: w.meaning,
      timecode: known ? timecode(song.id, index) : null,
      level: LevelChip(w.text),
      onTap: known ? () => showLineDetail(context, songID: song.id, index: index, canReplay: false) : null,
      onUnsave: () {
        model.toggleWord(w.text, w.meaning, kind: w.kind, songID: w.songID, index: w.index);
        _undo(tr('단어를 삭제했어요'), () {
          if (!model.collection.isWordSaved(w.text)) model.restoreWord(w);
        });
      },
    );
  }

  void _undo(String said, VoidCallback undo) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      duration: const Duration(seconds: 5),
      content: Text(said),
      action: SnackBarAction(label: tr('실행 취소'), onPressed: undo),
    ));
}
