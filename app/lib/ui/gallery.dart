import 'dart:async';
import 'dart:math' show min;

import 'package:flutter/material.dart' hide Route;
import 'package:flutter/services.dart';

import '../app/app_model.dart';
import '../app/i18n.dart';
import '../app/platform_services.dart';
import '../app/theme.dart';
import '../core/models.dart';
import '../core/racks.dart';
import 'gallery/crate_gallery.dart';
import 'gallery/crate_sheets.dart';
import 'gallery/gallery_styles.dart';
import 'phrase/phrase_share_card.dart' show coverTone, seedTone;
import 'quiz.dart';
import 'settings.dart' show certificateHolder, showCertificate;
import 'share_image.dart';
import 'song_actions.dart';
import 'vintage/vintage.dart';

/// Debug preview: --dart-define=VINYLO_GALLERY_DEMO=true shows every song as if conquered (one
/// every three days, oldest first). Display only; nothing is saved.
const _demo = bool.fromEnvironment('VINYLO_GALLERY_DEMO');

/// The conquered songs as the gallery shows them, in the order they were conquered.
List<GalleryEntry> galleryEntries(AppModel model) {
  final now = DateTime.now();
  var songs = [for (final s in model.collection.songs) if (s.conqueredAt case final at?) (s, at)]..sort((a, b) => a.$2.compareTo(b.$2));
  if (_demo) {
    final all = model.collection.songsNewestFirst.reversed.toList();
    songs = [for (final (i, s) in all.indexed) (s, now.subtract(Duration(days: (all.length - 1 - i) * 3)))];
  }
  return [for (final (i, (song, at)) in songs.indexed) _entry(model, song, at, i + 1, now)];
}

GalleryEntry _entry(AppModel model, Song song, DateTime at, int number, DateTime now) {
  final reviewed = model.quiz.reviewedAt(song.id);
  final last = reviewed != null && reviewed.isAfter(at) ? reviewed : at;
  return GalleryEntry(
    songID: song.id,
    title: song.title,
    artist: song.artist,
    conqueredAt: at.toLocal(),
    number: number,
    coverPath: song.coverPath,
    tone: _tones[song.coverPath] ?? seedTone(song.id),
    savedLines: model.collection.phrases.where((p) => p.songID == song.id).length,
    restedDays: now.difference(last).inDays,
  );
}

/// The colour of each stored cover, read once while the app is open.
final _tones = <String, Color>{};

/// The gallery tab (QA #78, #140): the conquered songs in a record shop's racks, to dig through.
class GalleryView extends StatefulWidget {
  const GalleryView({super.key});
  @override
  State<GalleryView> createState() => _GalleryViewState();
}

class _GalleryViewState extends State<GalleryView> with TickerProviderStateMixin {
  static const _hintKey = 'gallery.swipeHint.v1';

  /// How far the digging went, in records; it goes round the rack.
  late final _turn = AnimationController.unbounded(vsync: this)..addListener(_turned);

  /// Runs while the first visit's hint shows.
  late final _hint = AnimationController(vsync: this, duration: const Duration(seconds: 4))
    ..addListener(_sway)
    ..addStatusListener((s) {
      if (s.isCompleted && mounted) setState(() {});
    });
  bool _swayed = false;

  /// The rack looked at (null: the newest) and the song at its front (null: its newest).
  int? _rack;
  String? _front;

  /// The rack's songs as dug through: with [_turn] at 0 the first is at the front.
  var _order = const <String>[];

  /// [_turn], rounded.
  int _step = 0;

  /// An LP falls into the rack.
  bool _dropping = false;

  /// The front record's disc is out while its sheet is open.
  bool _pulled = false;
  bool _reading = false;

  @override
  void dispose() {
    _turn.dispose();
    _hint.dispose();
    super.dispose();
  }

  void _turned() {
    final step = _turn.value.round();
    if (step == _step || _order.isEmpty) return;
    Haptics.light();
    setState(() {
      _step = step;
      _front = _order[step % _order.length];
    });
  }

  void _sway() {
    if (_swayed || _hint.value < 0.12) return;
    _swayed = true;
    if (MediaQuery.disableAnimationsOf(context)) return;
    final from = _step.toDouble();
    _turn
        .animateTo(from + 0.07, duration: const Duration(milliseconds: 420), curve: Curves.easeInOut)
        .then((_) => mounted ? _turn.animateTo(from, duration: const Duration(milliseconds: 520), curve: Curves.easeInOut) : null);
  }

  void _endHint() {
    _swayed = true;
    if (_hint.isAnimating) _hint.value = 1;
  }

  void _digTo(int to) {
    _endHint();
    final steps = (to - _turn.value).abs();
    _turn.animateTo(to.toDouble(), duration: Duration(milliseconds: 260 + (120 * steps).round().clamp(0, 900)), curve: Curves.easeOutCubic);
  }

  Future<void> _readTones(AppModel model) async {
    if (_reading) return;
    final paths = {for (final s in model.collection.songs) if (s.isConquered || _demo) ?s.coverPath}..removeAll(_tones.keys);
    if (paths.isEmpty) return;
    _reading = true;
    for (final p in paths) {
      try {
        _tones[p] = await coverTone(await CoverStore.file(p).readAsBytes());
      } catch (_) {
        _tones[p] = const Color(0xFF6B645A); // not asked for again
      }
    }
    _reading = false;
    if (mounted) setState(() {});
  }

  // ── The records ──

  /// The saved lines of a song, which can go on its sticky note, in the order of the lyrics.
  static List<int> _lines(AppModel model, String songID) => [for (final p in model.collection.phrases) if (p.songID == songID) p.index]..sort();

  /// The line on the note: the one picked, else the first saved.
  static int? _noted(AppModel model, String songID, List<int> lines) {
    final picked = model.settings.racks.notes[songID];
    return lines.contains(picked) ? picked : lines.firstOrNull;
  }

  static RackRecord _record(AppModel model, GalleryEntry e, {required bool newest}) {
    final at = _noted(model, e.songID, _lines(model, e.songID));
    final quote = at == null ? null : model.collection.line(e.songID, at)?.text;
    final foreign = I18n.lang != 'ko';
    final translated = foreign && quote != null && RegExp('[가-힣]').hasMatch(quote) && !model.translationSkipped(e.songID);
    return RackRecord(
      e,
      quote: quote,
      quoteTranslation: translated ? model.collection.translationText(e.songID, at!, model.targetFor(e.songID).code) : null,
      titleRomanized: foreign ? model.latinTitle(e.title, e.artist) : null,
      isNew: newest,
    );
  }

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final tone = ShopTone.of(context);
    final entries = galleryEntries(model);
    _readTones(model);
    final ids = [for (final e in entries) e.songID];
    final plan = model.settings.racks.plan(ids);
    final racks = plan.racks;
    final open = model.selectedTab == AppTab.gallery;
    if (open && model.galleryArrival != null) {
      final at = racks.indexWhere((r) => r.contains(model.galleryArrival));
      if (at >= 0) {
        _rack = at;
        _front = model.galleryArrival;
        _dropping = true;
      }
      model.galleryArrival = null;
    }
    final at = (_rack ?? racks.length - 1).clamp(0, racks.length - 1);
    // The newest first. The front song stays at the front when the rack changes behind it.
    final rack = racks[at].reversed.toList();
    final n = rack.length;
    if (n > 0) {
      final front = rack.contains(_front) ? rack.indexOf(_front!) : 0;
      _front = rack[front];
      _order = [for (var i = 0; i < n; i++) rack[(front - _step + i) % n]];
    } else {
      _order = const [];
    }
    if (open && n > 1 && !_dropping && model.prefs.getBool(_hintKey) != true) {
      model.prefs.setBool(_hintKey, true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => unawaited(_hint.forward()));
      });
    }
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: tone.night ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: tone.page,
        body: ShopPage(
          tone: tone,
          child: SafeArea(
            bottom: false,
            child: ListView(
              padding: EdgeInsets.only(bottom: 24 + MediaQuery.paddingOf(context).bottom),
              children: entries.isEmpty
                  ? _empty(model, tone)
                  : _shop(model, tone, _Shop(
                      entries: entries,
                      ids: ids,
                      records: {for (final e in entries) e.songID: _record(model, e, newest: e.number == entries.length)},
                      racks: racks,
                      stored: plan.stored,
                      info: [for (final (i, r) in racks.indexed) RackInfo(model.settings.racks.nameOf(i), r.length)],
                      at: at,
                    )),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _shop(AppModel model, ShopTone tone, _Shop shop) {
    final n = _order.length;
    final dug = [for (final id in _order) shop.records[id]!];
    final front = n == 0 ? null : shop.records[_front]!;
    final milestone = const [50, 25, 10].where((m) => shop.entries.length >= m).firstOrNull;
    return [
      RecordsSign(
        tone: tone,
        records: shop.entries.length,
        racks: shop.racks.length,
        milestone: milestone,
        onMilestone: milestone == null
            ? null
            : () => showStoryShare(context, PlatinumPoster(count: milestone, since: shop.entries.first.conqueredAt, holder: certificateHolder(model)), theme: shopTheme(context)),
        onIndex: () => _index(model, shop),
        onShare: n == 0 ? null : () => _share([...dug]..sort((a, b) => b.entry.number.compareTo(a.entry.number)), shop.info[shop.at]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
        child: front == null
            ? RackStage(records: const [], tone: tone, note: StickyPaper(width: 150, lines: [(tr('다음 LP가 여기 꽂혀요'), 22, Vintage.ink, 3)]))
            : _dig(model, tone, dug, front),
      ),
      if (front != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            RecordCaption(record: front, tone: tone, position: (shop.racks[shop.at].indexOf(_front!) + 1, n)),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              // A dusty record asks for a review first.
              if (front.entry.dusty && model.canQuiz(front.entry.songID))
                ShopButton(label: tr('복습하고 닦기'), filled: true, tone: tone, onTap: () => openReview(context, front.entry.songID)),
              ShopButton(
                  label: tr('가사 다시 보기'),
                  filled: !front.entry.dusty || !model.canQuiz(front.entry.songID),
                  tone: tone,
                  onTap: () => _lyrics(model, front.entry.songID)),
              if (!front.entry.dusty && model.canQuiz(front.entry.songID))
                ShopButton(label: tr('복습 퀴즈'), tone: tone, onTap: () => openReview(context, front.entry.songID)),
            ]),
          ]),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 18, 16, 0),
        child: RackFooter(
          rack: shop.info[shop.at],
          tone: tone,
          onLabel: () => _racks(shop),
          onNewRack: shop.nearlyFull && shop.at == shop.racks.length - 1 ? () => _newRack(model, shop) : null,
        ),
      ),
    ];
  }

  /// The rack to swipe through.
  Widget _dig(AppModel model, ShopTone tone, List<RackRecord> dug, RackRecord front) {
    final more = dug.length > 1;
    return Semantics(
      onIncrease: more ? () => _digTo(_step + 1) : null,
      onDecrease: more ? () => _digTo(_step - 1) : null,
      child: LayoutBuilder(
        builder: (context, box) => GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragStart: more
              ? (_) {
                  _endHint();
                  _turn.stop();
                }
              : null,
          onHorizontalDragUpdate: more ? (d) => _turn.value -= d.delta.dx / (box.maxWidth * 0.62) : null,
          onHorizontalDragEnd: more
              ? (d) {
                  final v = d.primaryVelocity ?? 0;
                  _digTo(v < -300 ? _turn.value.floor() + 1 : (v > 300 ? _turn.value.ceil() - 1 : _turn.value.round()));
                }
              : null,
          child: Stack(clipBehavior: Clip.none, children: [
            RackStage(
              records: dug,
              turn: _turn,
              tone: tone,
              discOut: _pulled,
              dropping: _dropping,
              onDropped: () {
                Haptics.success();
                setState(() => _dropping = false);
              },
              onCover: () => _open(front),
              onEdge: (i) => _digTo(_step + i),
            ),
            if (_hint.isAnimating) Positioned(left: 0, right: 0, bottom: -6, child: IgnorePointer(child: Center(child: SwipeHint(tone: tone)))),
          ]),
        ),
      ),
    );
  }

  /// The song nearest to being conquered: the furthest stage, then the newest.
  static Song? _nearest(AppModel model) {
    Song? best;
    for (final s in model.collection.songsNewestFirst) {
      if (s.isConquered || !model.canQuiz(s.id)) continue;
      if (best == null || model.quiz.level(s.id) > model.quiz.level(best.id)) best = s;
    }
    return best;
  }

  List<Widget> _empty(AppModel model, ShopTone tone) {
    final song = _nearest(model);
    return [
      RecordsSign(tone: tone, records: 0, racks: 1),
      const SizedBox(height: 36),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: RackStage(
          records: const [],
          tone: tone,
          coverSize: 200,
          note: StickyPaper(width: 150, lines: [(tr('퀴즈를 다 맞히면 여기 꽂혀요'), 22, Vintage.ink, 4)]),
        ),
      ),
      const SizedBox(height: 20),
      Center(child: RackTape(RackInfo(model.settings.racks.nameOf(0), 0))),
      const SizedBox(height: 28),
      Center(
        child: ShopButton(
          label: song == null ? tr('퀴즈 하러 가기') : tr('이어서 공부하기'),
          filled: true,
          tone: tone,
          onTap: () => song == null ? model.selectTab(AppTab.quiz) : openSongQuiz(context, song),
        ),
      ),
      if (song != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 10, 24, 0),
          child: Text(
            '${song.title} · ${song.artist}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontSize: 11, color: tone.soft),
          ),
        ),
    ];
  }

  // ── What can be done ──

  static void _lyrics(AppModel model, String songID) {
    model.selectTab(AppTab.library);
    model.push(PlayerRoute(songID));
  }

  /// Puts a rack, or one song of it, in front.
  void _show(int rack, [String? songID]) => setState(() {
        _rack = rack;
        _front = songID;
      });

  void _newRack(AppModel model, _Shop shop) {
    late int at;
    model.updateSettings((s) => at = s.racks.add(shop.ids));
    _show(at);
  }

  /// The sheet of a record, in a rack or in storage.
  Future<void> _open(RackRecord record) async {
    final id = record.entry.songID;
    setState(() => _pulled = id == _front);
    await showPaperSheet<void>(context, (sheet) {
      final model = sheet.model;
      final ids = [for (final e in galleryEntries(model)) e.songID];
      final lines = _lines(model, id);
      final noted = _noted(model, id, lines);
      final stored = model.settings.racks.placed[id] == Racks.storage;
      VoidCallback then(VoidCallback run) => () {
            Navigator.pop(sheet);
            run();
          };
      return RecordDetail(
        record: record,
        lines: [for (final i in lines) model.collection.line(id, i)?.text ?? ''],
        chosen: noted == null ? null : lines.indexOf(noted),
        onChoose: (i) => model.updateSettings((s) => s.racks.notes[id] = lines[i]),
        stored: stored,
        onLyrics: then(() => _lyrics(model, id)),
        onQuiz: model.canQuiz(id) ? then(() => openReview(context, id)) : null,
        onShare: then(() => showStoryShare(context, CratePoster(records: [record], rack: const RackInfo('', 1), single: true), theme: shopTheme(context))),
        onCertificate: then(() => showCertificate(context, record.entry)),
        onMove: then(() {
          if (stored) {
            late int at;
            model.updateSettings((s) => at = s.racks.putBack(ids, id));
            _show(at, id);
          } else {
            _store(model, ids, id);
          }
        }),
      );
    });
    if (mounted) setState(() => _pulled = false);
  }

  void _store(AppModel model, List<String> ids, String id) {
    model.updateSettings((s) => s.racks.store(ids, id));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        duration: const Duration(seconds: 5),
        persist: false,
        backgroundColor: cinemaTheme.surfaceRaised,
        content: Text(tr('보관 상자로 옮겼어요. 정복 기록은 그대로예요.'), style: TextStyle(color: cinemaTheme.textPrimary)),
        action: SnackBarAction(textColor: Vintage.mustard, label: tr('실행 취소'), onPressed: () {
          if (model.settings.racks.placed[id] == Racks.storage) model.updateSettings((s) => s.racks.putBack(ids, id));
        }),
      ));
  }

  Future<void> _racks(_Shop shop) => showPaperSheet<void>(context, (sheet) {
        final model = sheet.model;
        VoidCallback then(VoidCallback run) => () {
              Navigator.pop(sheet);
              run();
            };
        return RackList(
          racks: [for (final (i, r) in shop.info.indexed) RackInfo(model.settings.racks.nameOf(i), r.used)],
          current: shop.at,
          stored: shop.stored.length,
          onPick: (i) => then(() {
            if (i != shop.at) _show(i);
          })(),
          onRename: (i) async {
            final name = await showDialog<String>(context: sheet, builder: (_) => RackNameDialog(model.settings.racks.nameOf(i)));
            if (name != null) model.updateSettings((s) => s.racks.rename(shop.ids, i, name));
          },
          onRemove: (i) => then(() {
            model.updateSettings((s) => s.racks.remove(shop.ids, i));
            _show(min(i, shop.racks.length - 2));
          })(),
          onStorage: then(() => _index(model, shop, filter: IndexFilter.stored)),
          onNewRack: shop.nearlyFull ? then(() => _newRack(model, shop)) : null,
        );
      });

  Future<void> _index(AppModel model, _Shop shop, {IndexFilter filter = IndexFilter.all}) async {
    final picked = await Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<RackRecord>(
      builder: (_) => CrateIndex(
        racks: [
          for (final (i, r) in shop.racks.indexed) (model.settings.racks.nameOf(i), [for (final id in r.reversed) shop.records[id]!]),
        ],
        stored: [for (final id in shop.stored) shop.records[id]!],
        filter: filter,
      ),
    ));
    if (picked == null || !mounted) return;
    final at = shop.racks.indexWhere((r) => r.contains(picked.entry.songID));
    if (at < 0) {
      await _open(picked);
    } else {
      _show(at, picked.entry.songID);
    }
  }

  /// The rack with the record conquered last in front; or only that one.
  Future<void> _share(List<RackRecord> records, RackInfo rack) {
    final single = ValueNotifier(false);
    return showStoryShare(
      context,
      theme: shopTheme(context),
      ValueListenableBuilder(valueListenable: single, builder: (_, v, _) => CratePoster(records: records, rack: rack, single: v)),
      extra: ValueListenableBuilder(
        valueListenable: single,
        builder: (context, v, _) {
          final t = context.theme;
          return Wrap(spacing: 8, alignment: WrapAlignment.center, children: [
            for (final (label, value) in [(tr('랙 전체'), false), (tr('맨 앞 LP만'), true)])
              ChoiceChip(
                label: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: v == value ? t.onAccent : t.textPrimary)),
                selected: v == value,
                showCheckmark: false,
                selectedColor: t.accent,
                backgroundColor: t.surfaceRaised,
                side: BorderSide.none,
                onSelected: (_) => single.value = value,
              ),
          ]);
        },
      ),
    );
  }
}

/// What the gallery shows in one build.
class _Shop {
  /// In the order of conquering, and their songs.
  final List<GalleryEntry> entries;
  final List<String> ids;
  final Map<String, RackRecord> records;
  final List<List<String>> racks;
  final List<String> stored;
  final List<RackInfo> info;

  /// The rack looked at.
  final int at;
  const _Shop({required this.entries, required this.ids, required this.records, required this.racks, required this.stored, required this.info, required this.at});

  bool get nearlyFull => racks.last.length >= Racks.nearlyFull;
}
