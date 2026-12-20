import 'package:flutter/material.dart' hide Route;

import '../app/app_model.dart';
import '../app/i18n.dart';
import '../app/platform_services.dart';
import '../app/theme.dart';
import '../core/models.dart';
import 'components.dart';
import 'covers.dart';
import 'phrase/caption_widgets.dart' show DateDivider;
import 'share_image.dart';
import 'streak.dart';

/// Collection calendar (Notion idea c, QA #120): each day is the cover of a song added or conquered
/// that day. Gold around the days a song was conquered, a dot under the days with a quiz. A day
/// opens its songs, a swipe changes the month.
class CollectionCalendar extends StatefulWidget {
  /// Days to mark as studied (the streak page): a small flame on each, instead of the quiz dots.
  final Set<String>? studyDays;
  const CollectionCalendar({super.key, this.studyDays});
  @override
  State<CollectionCalendar> createState() => _CollectionCalendarState();
}

/// The songs of a day, those conquered first.
class _Day {
  final added = <Song>[], conquered = <Song>[];
  List<Song> get songs => [...conquered, ...added.where((s) => !conquered.contains(s))];
}

class _CollectionCalendarState extends State<CollectionCalendar> {
  late DateTime month = DateTime(DateTime.now().year, DateTime.now().month);

  void _go(int by) => setState(() => month = DateTime(month.year, month.month + by));

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final t = context.theme;
    final days = <String, _Day>{};
    for (final s in model.collection.songsNewestFirst) {
      days.putIfAbsent(QuizProgress.dayKey(s.addedAt.toLocal()), _Day.new).added.add(s);
      if (s.conqueredAt case final at?) days.putIfAbsent(QuizProgress.dayKey(at.toLocal()), _Day.new).conquered.add(s);
    }
    final inMonth = [
      for (final e in days.entries)
        if (e.key.startsWith(QuizProgress.dayKey(month).substring(0, 7))) e.value,
    ];
    final title = _MonthTitle(
      month: month,
      added: inMonth.fold(0, (n, d) => n + d.added.length),
      conquered: inMonth.fold(0, (n, d) => n + d.conquered.length),
    );
    Widget monthView({void Function(DateTime, _Day)? onDay}) =>
        _Month(month: month, days: days, quizDays: model.quiz.days.toSet(), studyDays: widget.studyDays, onDay: onDay);
    Widget button(IconData icon, String label, VoidCallback onTap) => IconButton(
          tooltip: label,
          icon: Icon(icon, size: 22, color: t.textSecondary),
          onPressed: onTap,
          visualDensity: VisualDensity.compact,
        );

    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() > 200) _go(v < 0 ? 1 : -1);
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          Row(children: [
            Expanded(child: title),
            if (widget.studyDays == null && inMonth.isNotEmpty)
              button(Icons.ios_share_rounded, tr('자랑하기'), () => showStoryShare(context, _CalendarPoster(title: title, child: monthView()))),
            button(Icons.chevron_left_rounded, tr('이전 달'), () => _go(-1)),
            button(Icons.chevron_right_rounded, tr('다음 달'), () => _go(1)),
          ]),
          const SizedBox(height: 12),
          monthView(onDay: (date, day) => _openDay(model, date, day)),
          const SizedBox(height: 10),
          _legend(t),
        ]),
      ),
    );
  }

  Widget _legend(AppTheme t) {
    Widget item(Widget mark, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
          mark,
          const SizedBox(width: 5),
          Flexible(child: Text(label, style: TextStyle(fontSize: 11.5, color: t.textTertiary))),
        ]);
    Widget ring(Color c) => Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), border: Border.all(color: c, width: 2)),
        );
    return Wrap(spacing: 16, runSpacing: 6, alignment: WrapAlignment.center, children: [
      item(ring(t.gold), tr('정복한 날')),
      item(ring(t.brandInk), tr('오늘')),
      widget.studyDays != null ? item(const StreakFlameIcon(size: 12), tr('퀴즈 단계를 통과한 날')) : item(_dot(t), tr('퀴즈를 푼 날')),
    ]);
  }

  void _openDay(AppModel model, DateTime date, _Day day) => showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        backgroundColor: context.theme.background,
        builder: (sheet) {
          final t = sheet.theme;
          return SafeArea(
            top: false,
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(_dayName(date), style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: t.textPrimary)),
                ),
                for (final s in day.songs)
                  ListTile(
                    leading: SizedBox(width: 46, height: 46, child: _cover(s, 6)),
                    title: Text(s.title,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.textPrimary)),
                    subtitle: Text(s.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: t.textTertiary)),
                    trailing: Text(day.conquered.contains(s) ? tr('정복') : tr('추가'),
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: day.conquered.contains(s) ? t.gold : t.textTertiary)),
                    onTap: () {
                      Navigator.pop(sheet);
                      // The streak page lies over the tabs.
                      if (widget.studyDays != null) Navigator.pop(context);
                      model.selectTab(AppTab.library);
                      model.setPath([PlayerRoute(s.id)]);
                    },
                  ),
              ],
            ),
          );
        },
      );
}

String _dayName(DateTime d) => I18n.lang == 'en' ? '${DateDivider.monthName(d.month)} ${d.day}' : tr('{0}월 {1}일', [d.month, d.day]);

Widget _cover(Song s, double radius) => s.coverPath != null ? CoverArt(path: s.coverPath, radius: radius) : GeneratedCover(seed: s.id, radius: radius);

Widget _dot(AppTheme t) => Container(width: 5, height: 5, decoration: BoxDecoration(color: t.brandInk, shape: BoxShape.circle));

/// The month as a big number, its name, and what came in.
class _MonthTitle extends StatelessWidget {
  final DateTime month;
  final int added, conquered;
  const _MonthTitle({required this.month, required this.added, required this.conquered});

  /// In English in every language, as the design has it: the number beside it says the month.
  static const _names = ['JANUARY', 'FEBRUARY', 'MARCH', 'APRIL', 'MAY', 'JUNE', 'JULY', 'AUGUST', 'SEPTEMBER', 'OCTOBER', 'NOVEMBER', 'DECEMBER'];

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Row(children: [
      Text('${month.month}',
          textScaler: TextScaler.noScaling,
          style: TextStyle(fontSize: 48, height: 1, fontWeight: FontWeight.w800, letterSpacing: -2, color: t.textPrimary)),
      const SizedBox(width: 10),
      Flexible(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FittedBox(
            child: Text('${_names[month.month - 1]} ${month.year}',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.4, color: t.textTertiary)),
          ),
          const SizedBox(height: 2),
          FittedBox(
            child: Text(tr('{0}곡 추가 · {1}곡 정복', [added, conquered]), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: t.textSecondary)),
          ),
        ]),
      ),
    ]);
  }
}

class _Month extends StatelessWidget {
  final DateTime month;
  final Map<String, _Day> days;
  final Set<String> quizDays;
  final Set<String>? studyDays;
  final void Function(DateTime, _Day)? onDay;
  const _Month({required this.month, required this.days, required this.quizDays, this.studyDays, this.onDay});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final count = DateTime(month.year, month.month + 1, 0).day;
    final lead = month.weekday % 7; // Sunday first
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        for (final (i, d) in [tr('일'), tr('월'), tr('화'), tr('수'), tr('목'), tr('금'), tr('토')].indexed)
          Expanded(
            child: Center(child: Text(d, style: TextStyle(fontSize: 11, color: i == 0 ? const Color(0xFFE5484D) : t.textTertiary))),
          ),
      ]),
      const SizedBox(height: 6),
      GridView.builder(
        shrinkWrap: true,
        padding: EdgeInsets.zero, // else it takes the screen's, the tab bar's height included
        physics: const NeverScrollableScrollPhysics(),
        // A little taller than wide: the cover is square, and the quiz dot goes under it.
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 7, crossAxisSpacing: 4, childAspectRatio: 0.86),
        itemCount: lead + count,
        itemBuilder: (_, i) => i < lead ? const SizedBox() : _cell(t, DateTime(month.year, month.month, i - lead + 1)),
      ),
    ]);
  }

  Widget _cell(AppTheme t, DateTime date) {
    final key = QuizProgress.dayKey(date);
    final now = DateTime.now();
    final today = key == QuizProgress.dayKey(now);
    final day = days[key];
    final song = day?.songs.firstOrNull;
    final rim = today ? t.brandInk : (day != null && day.conquered.isNotEmpty ? t.gold : null);
    final cell = Column(children: [
      AspectRatio(
        aspectRatio: 1,
        child: Container(
          foregroundDecoration: rim == null ? null : BoxDecoration(borderRadius: BorderRadius.circular(5), border: Border.all(color: rim, width: 2)),
          child: Stack(fit: StackFit.expand, children: [
            if (song != null) ...[
              _cover(song, 5),
              Positioned(
                left: 4,
                bottom: 2,
                child: Text('${date.day}',
                    textScaler: TextScaler.noScaling,
                    style: const TextStyle(
                        fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white, shadows: [Shadow(blurRadius: 3), Shadow(blurRadius: 3)])),
              ),
            ] else
              Center(
                child: Text('${date.day}',
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: today ? FontWeight.w800 : FontWeight.w500,
                        color: date.isAfter(now) ? t.disabled : t.textSecondary)),
              ),
            if (day != null && day.songs.length > 1)
              Positioned(
                right: 3,
                top: 3,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.65), borderRadius: BorderRadius.circular(4)),
                  child: Text('+${day.songs.length - 1}',
                      textScaler: TextScaler.noScaling, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: Colors.white)),
                ),
              ),
            if (studyDays?.contains(key) ?? false) const Positioned(right: 1, bottom: 1, child: StreakFlameIcon(size: 14)),
          ]),
        ),
      ),
      if (studyDays == null && quizDays.contains(key)) Expanded(child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: _dot(t)))),
    ]);
    if (day == null || onDay == null) return cell;
    return Semantics(
      button: true,
      label: '${_dayName(date)}, ${day.songs.map((s) => s.title).join(', ')}',
      excludeSemantics: true,
      child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => onDay!(date, day), child: cell),
    );
  }
}

/// The month as a story.
class _CalendarPoster extends StatelessWidget {
  final Widget title, child;
  const _CalendarPoster({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return ColoredBox(
      color: t.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 84, 18, 92),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Spacer(),
          title,
          const SizedBox(height: 18),
          child,
          const Spacer(),
          Text('Vinylo', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: t.textPrimary)),
        ]),
      ),
    );
  }
}
