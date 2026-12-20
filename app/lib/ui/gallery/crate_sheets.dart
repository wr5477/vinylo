import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../core/racks.dart';
import '../components.dart' show keepWords;
import '../phrase/caption_widgets.dart' show dotDate;
import '../vintage/vintage.dart';
import 'crate_gallery.dart';
import 'gallery_styles.dart';

// What opens from the digging rack: a record, the racks, the storage box, the index of everything,
// and the pictures to share.

TextStyle _mono(double size, Color color, {bool bold = false}) => TextStyle(
    fontFamily: Vintage.mono, fontFamilyFallback: Vintage.fallback, fontWeight: bold ? FontWeight.w700 : FontWeight.w400, fontSize: size, color: color);

TextStyle _serif(double size, Color color) =>
    TextStyle(fontFamily: Vintage.serif, fontFamilyFallback: Vintage.fallback, fontWeight: FontWeight.w700, fontSize: size, color: color);

TextStyle _sans(double size, Color color, {FontWeight weight = FontWeight.w400}) =>
    TextStyle(fontFamily: AppTheme.fontFamilyOverride, letterSpacing: 0, fontSize: size, height: 1.35, fontWeight: weight, color: color);

const _paperNight = Color(0xFF26211A), _paperDay = Color(0xFFF6EDD6);

/// The shop's paper for the app's own sheets, by day and by night.
AppTheme shopTheme(BuildContext context) => ShopTone.of(context).night ? _nightTheme : _dayTheme;

const _dayTheme = AppTheme(
  background: _paperDay,
  surface: Vintage.paper,
  surfaceRaised: Color(0xFFE8DABB),
  stroke: Color(0xFFD3C4A0),
  textPrimary: Vintage.ink,
  textSecondary: Vintage.inkSoft,
  textTertiary: Vintage.inkSoft,
  disabled: Color(0xFFCDBF9E),
  accent: Vintage.burgundy,
  onAccent: Vintage.paper,
  brand: Vintage.mustard,
  brandInk: Vintage.burgundy,
  marker: Vintage.stickyYellow,
  gold: Color(0xFFE3B341),
);

const _nightTheme = AppTheme(
  isDark: true,
  background: _paperNight,
  surface: Color(0xFF1E1A14),
  surfaceRaised: Color(0xFF3A3328),
  stroke: Color(0xFF4A4234),
  textPrimary: Color(0xFFE9DFC6),
  textSecondary: Color(0xFFA99C80),
  textTertiary: Color(0xFFA99C80),
  disabled: Color(0xFF544B3B),
  accent: Vintage.subYellow,
  onAccent: Vintage.ink,
  brand: Vintage.mustard,
  brandInk: Vintage.subYellow,
  marker: Color(0xFF3A3115),
  gold: Color(0xFFE3B341),
);

/// A paper sheet from the bottom of the shop.
Future<T?> showPaperSheet<T>(BuildContext context, WidgetBuilder builder) => showModalBottomSheet<T>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: ShopTone.of(context).night ? _paperNight : _paperDay,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(14))),
      builder: (context) => SafeArea(
        top: false,
        child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 14), child: builder(context)),
      ),
    );

/// One record: what it is, the line on its sticky note, and what to do with it.
class RecordDetail extends StatelessWidget {
  final RackRecord record;

  /// The saved lines of the song, and which of them is on the note.
  final List<String> lines;
  final int? chosen;
  final ValueChanged<int> onChoose;

  /// In the storage box, not in a rack.
  final bool stored;

  /// Null leaves the button out.
  final VoidCallback? onLyrics, onQuiz, onShare, onCertificate, onMove;
  const RecordDetail({
    super.key,
    required this.record,
    required this.lines,
    required this.chosen,
    required this.onChoose,
    this.stored = false,
    this.onLyrics,
    this.onQuiz,
    this.onShare,
    this.onCertificate,
    this.onMove,
  });

  @override
  Widget build(BuildContext context) {
    final tone = ShopTone.of(context);
    final accent = tone.night ? Vintage.subYellow : Vintage.burgundy;
    final e = record.entry;
    Widget action(IconData icon, String label, VoidCallback on, {Color? color}) => Expanded(
          child: InkWell(
            onTap: on,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
              child: Column(children: [
                Icon(icon, size: 21, color: color ?? tone.text),
                const SizedBox(height: 5),
                Text(keepWords(label), textAlign: TextAlign.center, style: _sans(11.5, color ?? tone.text, weight: FontWeight.w700)),
              ]),
            ),
          ),
        );
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        SizedBox(
          width: 140,
          height: 92,
          child: Stack(children: [
            Positioned(left: 50, top: 2, width: 88, height: 88, child: GoldDisc(e)),
            SizedBox(width: 92, height: 92, child: Sleeve(e)),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: _serif(19, tone.text)),
            if (record.titleRomanized != null) Text(record.titleRomanized!, style: _mono(11.5, tone.soft)),
            Text(e.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: _sans(13, tone.soft)),
            const SizedBox(height: 8),
            Text('${dotDate(e.conqueredAt)} · No.${record.no}', style: _mono(11, tone.soft)),
            Text(tr('저장한 문장 {0}줄', [lines.length]), style: _sans(12, tone.soft)),
          ]),
        ),
      ]),
      if (e.dusty) ...[
        const SizedBox(height: 14),
        Text(keepWords(tr('{0}일 동안 안 꺼내서 먼지가 쌓였어요. 복습하면 다시 반짝여요.', [e.restedDays])), style: _sans(13, tone.text)),
      ],
      const SizedBox(height: 18),
      Text(tr('포스트잇에 붙일 문장'), style: _sans(13, tone.text, weight: FontWeight.w700)),
      const SizedBox(height: 4),
      if (lines.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(keepWords(tr('가사 옆의 ☆를 눌러 저장한 문장을 붙일 수 있어요')), style: _sans(13, tone.soft)),
        ),
      for (final (i, l) in lines.indexed)
        Semantics(
          selected: i == chosen,
          button: true,
          child: InkWell(
            onTap: () => onChoose(i),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(children: [
                Icon(i == chosen ? Icons.radio_button_checked_rounded : Icons.radio_button_unchecked_rounded, size: 18, color: i == chosen ? accent : tone.soft),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    color: i == chosen ? Vintage.stickyYellow : Colors.transparent,
                    child: Text(
                      l,
                      style: TextStyle(
                          fontFamily: Vintage.hand, fontFamilyFallback: Vintage.fallback, fontSize: 20, height: 1.1, color: i == chosen ? Vintage.ink : tone.text),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
      const SizedBox(height: 10),
      Container(height: 0.8, color: tone.text.withValues(alpha: 0.18)),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (onLyrics != null) action(Icons.lyrics_outlined, tr('가사 다시 보기'), onLyrics!),
        if (onQuiz != null) action(Icons.quiz_outlined, e.dusty ? tr('복습하고 닦기') : tr('복습 퀴즈'), onQuiz!, color: e.dusty ? accent : null),
        if (onShare != null) action(Icons.ios_share_rounded, tr('자랑하기'), onShare!),
        if (onMove != null)
          action(stored ? Icons.unarchive_outlined : Icons.inventory_2_outlined, stored ? tr('랙에 다시 꽂기') : tr('보관 상자로'), onMove!, color: accent),
      ]),
      if (onCertificate != null)
        TextButton.icon(
          onPressed: onCertificate,
          style: TextButton.styleFrom(foregroundColor: tone.soft),
          icon: const Icon(Icons.workspace_premium_outlined, size: 18),
          label: Text(tr('정복 증서 보기'), style: _sans(13, tone.soft, weight: FontWeight.w600)),
        ),
    ]);
  }
}

/// The racks to choose from, the storage box under them, and a new rack once the newest is nearly full.
class RackList extends StatelessWidget {
  final List<RackInfo> racks;
  final int current, stored;
  final ValueChanged<int> onPick, onRename;
  final VoidCallback? onStorage, onNewRack;

  /// Takes an empty rack away.
  final ValueChanged<int> onRemove;
  const RackList({
    super.key,
    required this.racks,
    required this.current,
    required this.stored,
    required this.onPick,
    required this.onRename,
    required this.onRemove,
    this.onStorage,
    this.onNewRack,
  });

  @override
  Widget build(BuildContext context) {
    final tone = ShopTone.of(context);
    final accent = tone.night ? Vintage.subYellow : Vintage.burgundy;
    Widget box({required bool on, required VoidCallback? onTap, required Widget child}) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            color: Colors.transparent,
            shape: RoundedRectangleBorder(
              side: BorderSide(color: on ? accent : tone.text.withValues(alpha: 0.2), width: on ? 1.6 : 1),
              borderRadius: const BorderRadius.all(Radius.circular(4)),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(onTap: onTap, child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 52), child: child)),
          ),
        );
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(tr('내 랙'), style: _serif(19, tone.text)),
      const SizedBox(height: 12),
      for (final (i, r) in racks.indexed)
        box(
          on: i == current,
          onTap: () => onPick(i),
          child: Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Row(children: [
              Text('No.${i + 1}', style: _mono(11, tone.soft)),
              const SizedBox(width: 12),
              Expanded(child: Text(r.name.toUpperCase(), maxLines: 2, overflow: TextOverflow.ellipsis, style: _mono(14, tone.text, bold: true))),
              const SizedBox(width: 8),
              Text('${r.used}/${Racks.size}', style: _mono(13, r.used >= Racks.size ? accent : tone.soft)),
              if (r.used == 0 && racks.length > 1)
                IconButton(tooltip: tr('삭제'), onPressed: () => onRemove(i), icon: Icon(Icons.delete_outline_rounded, size: 18, color: tone.soft)),
              IconButton(tooltip: tr('이름 바꾸기'), onPressed: () => onRename(i), icon: Icon(Icons.edit_outlined, size: 18, color: tone.soft)),
            ]),
          ),
        ),
      // Out of the racks, but still conquered.
      if (stored > 0)
        box(
          on: false,
          onTap: onStorage,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Icon(Icons.inventory_2_outlined, size: 18, color: tone.soft),
              const SizedBox(width: 12),
              Text('STORAGE', style: _mono(14, tone.soft, bold: true)),
              const SizedBox(width: 8),
              Expanded(child: Text(tr('{0}장 · 언제든 다시 꽂기', [stored]), textAlign: TextAlign.end, style: _sans(12, tone.soft))),
            ]),
          ),
        ),
      if (onNewRack != null)
        OutlinedButton.icon(
          onPressed: onNewRack,
          style: OutlinedButton.styleFrom(
            foregroundColor: tone.text,
            side: BorderSide(color: tone.text.withValues(alpha: 0.6)),
            padding: const EdgeInsets.symmetric(vertical: 13),
            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(4))),
          ),
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(tr('새 랙 (무료)'), style: _sans(14, tone.text, weight: FontWeight.w700)),
        ),
    ]);
  }
}

/// Asks for a rack's name; an empty one brings the default back.
class RackNameDialog extends StatefulWidget {
  final String name;
  const RackNameDialog(this.name, {super.key});
  @override
  State<RackNameDialog> createState() => _RackNameDialogState();
}

class _RackNameDialogState extends State<RackNameDialog> {
  late final _field = TextEditingController(text: widget.name)..selection = TextSelection(baseOffset: 0, extentOffset: widget.name.length);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return AlertDialog(
      title: Text(tr('랙 이름'), style: TextStyle(color: t.textPrimary, fontSize: 18)),
      content: TextField(
        controller: _field,
        autofocus: true,
        maxLength: 20,
        style: TextStyle(color: t.textPrimary),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('취소'), style: TextStyle(color: t.textSecondary))),
        TextButton(
          onPressed: () => Navigator.pop(context, _field.text),
          child: Text(tr('저장'), style: TextStyle(color: t.textPrimary, fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }
}

enum IndexFilter { all, dusty, byRack, stored }

/// Every record as a grid, to find one among many. Pops with the record picked.
class CrateIndex extends StatefulWidget {
  /// The racks' names with their records, the first rack first.
  final List<(String, List<RackRecord>)> racks;
  final List<RackRecord> stored;
  final IndexFilter filter;
  const CrateIndex({super.key, required this.racks, required this.stored, this.filter = IndexFilter.all});
  @override
  State<CrateIndex> createState() => _CrateIndexState();
}

class _CrateIndexState extends State<CrateIndex> {
  late var _filter = widget.filter;
  String _query = '';

  bool _matches(RackRecord r) {
    final q = _query.trim().toLowerCase();
    return q.isEmpty || [r.entry.title, r.entry.artist, r.titleRomanized].any((s) => s != null && s.toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final tone = ShopTone.of(context);
    final all = [for (final (_, rs) in widget.racks) ...rs, ...widget.stored]..sort((a, b) => b.entry.number.compareTo(a.entry.number));
    final dusty = [for (final r in all) if (r.entry.dusty) r];
    final List<(String?, List<RackRecord>)> groups = switch (_filter) {
      IndexFilter.all => [(null, all)],
      IndexFilter.dusty => [(null, dusty)],
      IndexFilter.stored => [(null, widget.stored)],
      IndexFilter.byRack => [...widget.racks, if (widget.stored.isNotEmpty) ('Storage', widget.stored)],
    };
    final shown = [
      for (final (name, rs) in groups)
        if ([for (final r in rs) if (_matches(r)) r] case final found when found.isNotEmpty) (name, found),
    ];
    Widget chip(String label, IndexFilter f) {
      final on = f == _filter;
      return Semantics(
        button: true,
        selected: on,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _filter = f),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: on ? Vintage.burgundy : Colors.transparent,
                border: Border.all(color: on ? Vintage.burgundy : tone.text.withValues(alpha: 0.35)),
                borderRadius: BorderRadius.circular(3),
              ),
              child: Text(label, style: _sans(12.5, on ? Vintage.paper : tone.text, weight: FontWeight.w700)),
            ),
          ),
        ),
      );
    }

    OutlineInputBorder border(double alpha) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(4), borderSide: BorderSide(color: tone.text.withValues(alpha: alpha)));

    return Scaffold(
      backgroundColor: tone.page,
      body: ShopPage(
        tone: tone,
        child: SafeArea(
          bottom: false,
          child: LayoutBuilder(builder: (context, box) {
            final cell = (box.maxWidth - 32 - 20) / 3;
            return CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverList.list(children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
                    child: Row(children: [
                      IconButton(
                        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                        onPressed: () => Navigator.pop(context),
                        icon: Icon(Icons.arrow_back_rounded, color: tone.text),
                      ),
                      Expanded(child: Text(tr('전체 보기'), style: _serif(19, tone.text))),
                      Text('${all.length} ${all.length == 1 ? 'record' : 'records'}', style: _mono(11, tone.soft)),
                    ]),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: TextField(
                      onChanged: (v) => setState(() => _query = v),
                      textInputAction: TextInputAction.search,
                      style: _sans(14, tone.text),
                      cursorColor: tone.text,
                      decoration: InputDecoration(
                        isDense: true,
                        filled: true,
                        fillColor: tone.night ? _paperNight : _paperDay,
                        prefixIcon: Icon(Icons.search_rounded, size: 19, color: tone.soft),
                        hintText: tr('곡·가수 검색'),
                        hintStyle: _sans(14, tone.soft),
                        enabledBorder: border(0.25),
                        focusedBorder: border(0.6),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                    child: Wrap(spacing: 8, children: [
                      chip(tr('전체'), IndexFilter.all),
                      if (dusty.isNotEmpty) chip('${tr('먼지')} ${dusty.length}', IndexFilter.dusty),
                      chip(tr('랙별'), IndexFilter.byRack),
                      if (widget.stored.isNotEmpty) chip('${tr('보관 상자')} ${widget.stored.length}', IndexFilter.stored),
                    ]),
                  ),
                  if (shown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 56, 24, 0),
                      child: Text(keepWords(tr('찾는 내용이 없어요')), textAlign: TextAlign.center, style: _sans(15, tone.soft)),
                    ),
                ]),
                for (final (name, rs) in shown) ...[
                  if (name != null)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                        child: Text('${name.toUpperCase()}  ${rs.length}', style: _mono(12.5, tone.text, bold: true)),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                    sliver: SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3, mainAxisSpacing: 14, crossAxisSpacing: 10, mainAxisExtent: cell + 8 + MediaQuery.textScalerOf(context).scale(36)),
                      itemCount: rs.length,
                      itemBuilder: (context, i) => _cell(tone, rs[i], cell),
                    ),
                  ),
                ],
                SliverToBoxAdapter(child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom)),
              ],
            );
          }),
        ),
      ),
    );
  }

  Widget _cell(ShopTone tone, RackRecord r, double size) {
    final e = r.entry;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.pop(context, r),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox.square(
            dimension: size,
            child: RepaintBoundary(
              child: Stack(fit: StackFit.expand, children: [
                Sleeve(e),
                Positioned(
                  left: 4,
                  top: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    color: Vintage.stickyYellow,
                    child: Text(r.no, style: _mono(10, Vintage.ink, bold: true)),
                  ),
                ),
                if (e.dusty) const Positioned(right: 4, top: 4, child: Icon(Icons.schedule_rounded, size: 14, color: Colors.white)),
              ]),
            ),
          ),
          const SizedBox(height: 6),
          Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _serif(12.5, tone.text)),
          Text([?r.titleRomanized, e.artist].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis, style: _sans(11, tone.soft)),
        ]),
      ),
    );
  }
}

// ═════════════════════════ Pictures to share (9:16) ═════════════════════════

/// A rack with its records, or with [single] only the front one.
class CratePoster extends StatelessWidget {
  final List<RackRecord> records;
  final RackInfo rack;
  final bool single;
  const CratePoster({super.key, required this.records, required this.rack, this.single = false});

  @override
  Widget build(BuildContext context) {
    final front = records.first;
    return ShopPage(
      tone: ShopTone.day,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 76, 24, 92),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const ShopName(size: 20),
          const SizedBox(height: 5),
          Text(
            single ? 'NOW IN MY CRATE · ${dotDate(front.entry.conqueredAt)}' : 'MY CRATE · ${rack.name.toUpperCase()}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _mono(10.5, Vintage.inkSoft),
          ),
          const Spacer(),
          RackStage(records: single ? [front] : records, tone: ShopTone.day, coverSize: 196),
          const SizedBox(height: 16),
          RecordCaption(record: front, tone: ShopTone.day),
          const Spacer(),
          Center(
            child: LabelTape(
              child: Text(
                single ? 'Vinylo Records' : '${rack.used} ${rack.used == 1 ? 'record' : 'records'} · Vinylo Records',
                style: _mono(12.5, Vintage.ink, bold: true),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// The platinum disc for 10, 25 or 50 conquered songs.
class PlatinumPoster extends StatelessWidget {
  final int count;
  final DateTime since;
  final String? holder;
  const PlatinumPoster({super.key, required this.count, required this.since, this.holder});

  @override
  Widget build(BuildContext context) {
    const paper = Color(0xFFE9DFC6);
    return ShopPage(
      tone: ShopTone.nightShop,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(28, 84, 28, 96),
        child: Center(
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            decoration: BoxDecoration(color: const Color(0xFF2A2621), border: Border.all(color: const Color(0xFF8C867B), width: 3)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const SizedBox.square(dimension: 190, child: FittedBox(child: PlatinumDisc())),
              const SizedBox(height: 24),
              Text('$count RECORDS', style: _mono(22, Vintage.subYellow, bold: true)),
              const SizedBox(height: 8),
              Text(keepWords(tr('가사로 정복한 노래 {0}곡', [count])), textAlign: TextAlign.center, style: _serif(16, paper)),
              if ((holder ?? '').isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(holder!, maxLines: 1, overflow: TextOverflow.ellipsis, style: _serif(18, paper)),
              ],
              const SizedBox(height: 14),
              Text('since ${dotDate(since)} · Vinylo Records', style: _mono(10.5, const Color(0xFFA99C80))),
            ]),
          ),
        ),
      ),
    );
  }
}
