import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../covers.dart';

// My page redesign (factory stage 3): profile header + sign-in (QA #37), engine cells with an
// "in use" chip (#40), cover calendar (#120), conquered showcase + certificate (#82) and the
// info / legal links (#131). Model-free widgets; settings.dart / calendar.dart wire them.

/// Public pages (Notion "공개페이지"). One place, so they can move to our own domain later.
/// TODO(coding): confirm each opens as a public page while signed out.
abstract final class VinyloLinks {
  static const support = 'https://www.notion.so/439339d49487817890d5f23f69a19265';
  static const terms = 'https://www.notion.so/439339d49487817b9e1ce6b5159d9d02';
  static const copyright = 'https://www.notion.so/439339d49487815ba17fc0d4ccfaadec';
  static const privacy = 'https://www.notion.so/41a339d49487812fadd5d10be487d26c';
  static const accountDeletion = 'https://www.notion.so/41a339d494878099b30bf8665d46b50f';
}

// ─────────────── Profile header (#37) ───────────────

enum SignInProvider { google, apple }

class ProfileHeaderCard extends StatelessWidget {
  /// Null when signed out: the card asks to sign in instead.
  final String? name;
  final SignInProvider? provider;
  final int streakDays;
  final bool showApple;
  final VoidCallback? onGoogle;
  final VoidCallback? onApple;
  final VoidCallback? onTap;

  /// Songs collected before signing in: they move to the account (shown on the signed-out card).
  final int localSongs;

  const ProfileHeaderCard({super.key, this.name, this.provider, this.streakDays = 0, this.showApple = false, this.onGoogle, this.onApple, this.onTap, this.localSongs = 0});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final signedIn = name != null;
    final flame = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: const Color(0xFFFF8A3D).withValues(alpha: 0.14), borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.local_fire_department_rounded, size: 16, color: Color(0xFFFF8A3D)),
          const SizedBox(width: 3),
          Text(
            tr('{0}일', [streakDays]),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFFFF8A3D)),
          ),
        ],
      ),
    );
    if (signedIn) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(colors: [t.brand, Color.alphaBlend(Colors.black.withValues(alpha: 0.35), t.brand)]),
                ),
                child: Text(
                  name!.characters.first.toUpperCase(),
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: t.isDark ? const Color(0xFF16171B) : Colors.white),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name!,
                      style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: t.textPrimary),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        _ProviderMark(provider ?? SignInProvider.google, size: 13),
                        const SizedBox(width: 5),
                        Text(tr('{0}로 로그인됨', [provider == SignInProvider.apple ? 'Apple' : 'Google']), style: TextStyle(fontSize: 12.5, color: t.textTertiary)),
                      ],
                    ),
                  ],
                ),
              ),
              flame,
            ],
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [t.marker, t.surface]),
        border: Border.all(color: t.brandInk.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.shield_outlined, size: 20, color: t.brandInk),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  tr('로그인하고 컬렉션 지키기'),
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: t.textPrimary),
                ),
              ),
              flame,
            ],
          ),
          const SizedBox(height: 4),
          Text(tr('폰을 바꿔도 정복한 LP와 저장 문장이 그대로 남아요'), style: TextStyle(fontSize: 13, height: 1.4, color: t.textSecondary)),
          if (localSongs > 0) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(Icons.sync_rounded, size: 15, color: t.brandInk),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    tr('지금까지 모은 {0}곡, 로그인하면 그대로 옮겨져요', [localSongs]),
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: t.brandInk),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),
          // Apple first on iOS (HIG), same size.
          if (showApple) ...[_SignInButton(provider: SignInProvider.apple, onTap: onApple), const SizedBox(height: 8)],
          _SignInButton(provider: SignInProvider.google, onTap: onGoogle),
        ],
      ),
    );
  }
}

class _ProviderMark extends StatelessWidget {
  final SignInProvider provider;
  final double size;
  const _ProviderMark(this.provider, {this.size = 18});
  @override
  Widget build(BuildContext context) => provider == SignInProvider.apple
      ? Icon(Icons.apple, size: size + 2, color: context.theme.textPrimary)
      : Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
          child: Text(
            'G',
            style: TextStyle(fontSize: size * 0.7, fontWeight: FontWeight.w900, color: const Color(0xFF4285F4)),
          ),
        );
}

class _SignInButton extends StatelessWidget {
  final SignInProvider provider;
  final VoidCallback? onTap;
  const _SignInButton({required this.provider, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final apple = provider == SignInProvider.apple;
    final bg = apple ? (t.isDark ? Colors.white : Colors.black) : t.background;
    final fg = apple ? (t.isDark ? Colors.black : Colors.white) : t.textPrimary;
    return SizedBox(
      height: 48,
      width: double.infinity,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: apple ? BorderSide.none : BorderSide(color: t.stroke),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              apple ? Icon(Icons.apple, size: 22, color: fg) : const _ProviderMark(SignInProvider.google, size: 20),
              const SizedBox(width: 8),
              Text(
                apple ? tr('Apple로 계속하기') : tr('Google로 계속하기'),
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────── Stats ───────────────

class MyStatTiles extends StatelessWidget {
  final int songs, conquered, phrases, words;

  /// Each tile opens its place: songs → home, conquered → gallery, phrases/words → 저장 tab.
  final VoidCallback? onSongs, onConquered, onPhrases, onWords;
  const MyStatTiles({super.key, required this.songs, required this.conquered, required this.phrases, required this.words, this.onSongs, this.onConquered, this.onPhrases, this.onWords});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    Widget tile(String n, String label, VoidCallback? onTap, {bool gold = false}) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: Material(
          color: gold ? t.gold.withValues(alpha: t.isDark ? 0.14 : 0.12) : t.surface,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (gold) ...[Icon(Icons.workspace_premium_rounded, size: 16, color: t.gold), const SizedBox(width: 2)],
                      Text(
                        n,
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: gold ? t.gold : t.textPrimary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(label, style: TextStyle(fontSize: 11.5, color: t.textTertiary)),
                      Icon(Icons.chevron_right_rounded, size: 13, color: t.textTertiary),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return Row(children: [tile('$songs', tr('모은 노래'), onSongs), tile('$conquered', tr('정복'), onConquered, gold: true), tile('$phrases', tr('저장 문장'), onPhrases), tile('$words', tr('단어'), onWords)]);
  }
}

// ─────────────── Engine cells (#40) ───────────────

class EngineOption {
  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;

  /// e.g. "모델을 받아야 써요 (0.98GB)" for the on-device engine before download.
  final String? needs;
  final String? needsAction;

  /// One honest status line, e.g. "키 연결됨 ···a1F" (ok) or "키 없음 · 눌러서 연결" (not ok),
  /// or the quality trade-off for on-device.
  final String? status;
  final bool statusOk;

  /// Download in progress (0–1). The engine in use stays the old one until this finishes.
  final double? progress;
  const EngineOption({required this.title, required this.subtitle, required this.icon, this.selected = false, this.needs, this.needsAction, this.status, this.statusOk = true, this.progress});
}

/// One engine as a selectable card: radio, title, subtitle, and an "사용 중" chip + accent border
/// on the one in use (replaces the separate "사용 중" row).
class EngineOptionTile extends StatelessWidget {
  final EngineOption option;
  final VoidCallback? onTap;
  final VoidCallback? onNeedsAction;
  final VoidCallback? onDetail;
  const EngineOptionTile({super.key, required this.option, this.onTap, this.onNeedsAction, this.onDetail});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final on = option.selected;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: on ? t.marker : t.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: on ? t.brandInk : Colors.transparent, width: 1.5),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(on ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, size: 22, color: on ? t.brandInk : t.textTertiary),
                    const SizedBox(width: 12),
                    Icon(option.icon, size: 20, color: t.textSecondary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        option.title,
                        style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: t.textPrimary),
                      ),
                    ),
                    if (on)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(color: t.brandInk, borderRadius: BorderRadius.circular(99)),
                        child: Text(
                          tr('사용 중'),
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: t.isDark ? const Color(0xFF16171B) : Colors.white),
                        ),
                      ),
                    if (onDetail != null)
                      IconButton(
                        onPressed: onDetail,
                        icon: Icon(Icons.chevron_right_rounded, color: t.textTertiary),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 34, top: 4, right: 8),
                  child: Text(option.subtitle, style: TextStyle(fontSize: 12.5, height: 1.4, color: t.textSecondary)),
                ),
                if (option.status != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 34, top: 8, right: 8),
                    child: Row(
                      children: [
                        Icon(option.statusOk ? Icons.check_circle_rounded : Icons.info_outline_rounded, size: 15, color: option.statusOk ? t.brandInk : const Color(0xFFF59F00)),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            option.status!,
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: option.statusOk ? t.textPrimary : const Color(0xFFF59F00)),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (option.progress != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 34, top: 10, right: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: LinearProgressIndicator(value: option.progress, minHeight: 6, backgroundColor: t.surfaceRaised, color: t.brand),
                        ),
                        const SizedBox(height: 6),
                        Text(tr('받는 중 {0}% · 끝나면 바로 바뀌어요', [(option.progress! * 100).round()]), style: TextStyle(fontSize: 12, color: t.textSecondary)),
                      ],
                    ),
                  )
                else if (option.needs != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 34, top: 10, right: 4),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
                      decoration: BoxDecoration(
                        color: t.background,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: t.stroke),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.download_for_offline_outlined, size: 18, color: t.textSecondary),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(option.needs!, style: TextStyle(fontSize: 12.5, color: t.textSecondary)),
                          ),
                          if (option.needsAction != null)
                            FilledButton(
                              onPressed: onNeedsAction,
                              style: FilledButton.styleFrom(
                                backgroundColor: t.brand,
                                foregroundColor: const Color(0xFF16171B),
                                minimumSize: const Size(0, 32),
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                              child: Text(option.needsAction!, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Folded "고급" group (e.g. LLM gateway) so beginners don't meet server jargon first.
class AdvancedSection extends StatelessWidget {
  final bool expanded;
  final VoidCallback? onToggle;
  final List<Widget> children;
  const AdvancedSection({super.key, this.expanded = false, this.onToggle, required this.children});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: onToggle,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
            child: Row(
              children: [
                Text(
                  tr('고급'),
                  style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: t.textTertiary),
                ),
                Icon(expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20, color: t.textTertiary),
              ],
            ),
          ),
        ),
        if (expanded) ...children,
      ],
    );
  }
}

// ─────────────── Cover calendar (#120) ───────────────

class CalendarDay {
  final List<String> songIDs;
  final List<Widget?> covers;
  final bool conquered;
  final bool quiz;
  const CalendarDay({this.songIDs = const [], this.covers = const [], this.conquered = false, this.quiz = false});
}

const _months = ['JANUARY', 'FEBRUARY', 'MARCH', 'APRIL', 'MAY', 'JUNE', 'JULY', 'AUGUST', 'SEPTEMBER', 'OCTOBER', 'NOVEMBER', 'DECEMBER'];

class CoverCalendar extends StatelessWidget {
  final DateTime month;
  final DateTime today;
  final Map<int, CalendarDay> days;
  final VoidCallback? onPrev;
  final VoidCallback? onNext;
  final VoidCallback? onShare;
  final ValueChanged<int>? onDay;
  const CoverCalendar({super.key, required this.month, required this.today, required this.days, this.onPrev, this.onNext, this.onShare, this.onDay});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final first = DateTime(month.year, month.month);
    final count = DateTime(month.year, month.month + 1, 0).day;
    final lead = first.weekday % 7;
    final songs = days.values.fold<int>(0, (n, d) => n + d.songIDs.length);
    final conquered = days.values.where((d) => d.conquered).length;
    const week = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(18)),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${month.month}',
                style: TextStyle(fontSize: 52, height: 0.9, fontWeight: FontWeight.w800, letterSpacing: -2, color: t.textPrimary),
              ),
              const SizedBox(width: 10),
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _months[month.month - 1],
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 2, color: t.textTertiary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tr('이번 달 {0}곡 · 정복 {1}', [songs, conquered]),
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: t.textSecondary),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              _CircleBtn(Icons.chevron_left_rounded, onPrev),
              _CircleBtn(Icons.chevron_right_rounded, onNext),
              _CircleBtn(Icons.ios_share_rounded, onShare, size: 18),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              for (final (i, w) in week.indexed)
                Expanded(
                  child: Center(
                    child: Text(
                      w,
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: i == 0 ? const Color(0xFFE5484D).withValues(alpha: 0.8) : t.textTertiary),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            children: [
              for (var i = 0; i < lead; i++) const SizedBox(),
              for (var d = 1; d <= count; d++)
                GestureDetector(
                  onTap: days[d] == null ? null : () => onDay?.call(d),
                  child: _DayCell(
                    day: d,
                    data: days[d],
                    isToday: DateTime(month.year, month.month, d) == DateTime(today.year, today.month, today.day),
                    future: DateTime(month.year, month.month, d).isAfter(today),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          const CalendarLegend(),
        ],
      ),
    );
  }
}

/// 금테 = 정복, 링 = 오늘, 점 = 퀴즈한 날.
class CalendarLegend extends StatelessWidget {
  const CalendarLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    Widget item(Widget mark, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: 5),
        Text(label, style: TextStyle(fontSize: 11.5, color: t.textTertiary)),
      ],
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        item(
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              border: Border.all(color: t.gold, width: 2),
            ),
          ),
          tr('정복'),
        ),
        const SizedBox(width: 16),
        item(
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              border: Border.all(color: t.brandInk, width: 2),
            ),
          ),
          tr('오늘'),
        ),
        const SizedBox(width: 16),
        item(
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(shape: BoxShape.circle, color: t.brandInk),
          ),
          tr('퀴즈한 날'),
        ),
      ],
    );
  }
}

class DaySong {
  final String songID, title, artist;
  final bool conquered;
  final int savedLines;
  const DaySong(this.songID, this.title, this.artist, {this.conquered = false, this.savedLines = 0});
}

/// Sheet from tapping a calendar day: the songs studied that day.
class DaySongsSheet extends StatelessWidget {
  final DateTime date;
  final List<DaySong> songs;
  final bool quiz;
  final ValueChanged<String>? onOpen;
  const DaySongsSheet({super.key, required this.date, required this.songs, this.quiz = false, this.onOpen});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Material(
      color: t.surfaceRaised,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(color: t.stroke, borderRadius: BorderRadius.circular(9)),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  tr('{0}월 {1}일', [date.month, date.day]),
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: t.textPrimary),
                ),
                const SizedBox(width: 8),
                if (quiz)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: t.marker, borderRadius: BorderRadius.circular(6)),
                    child: Text(
                      tr('퀴즈 완료'),
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: t.brandInk),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            for (final s in songs)
              InkWell(
                onTap: () => onOpen?.call(s.songID),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        padding: s.conquered ? const EdgeInsets.all(2) : EdgeInsets.zero,
                        decoration: BoxDecoration(color: s.conquered ? t.gold : null, borderRadius: BorderRadius.circular(7)),
                        child: GeneratedCover(seed: s.songID, radius: 5),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.title,
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.textPrimary),
                            ),
                            Text(s.conquered ? tr('{0} · 정복', [s.artist]) : s.artist, style: TextStyle(fontSize: 12.5, color: s.conquered ? t.gold : t.textTertiary)),
                          ],
                        ),
                      ),
                      if (s.savedLines > 0) Text(tr('문장 {0}', [s.savedLines]), style: TextStyle(fontSize: 12.5, color: t.textSecondary)),
                      Icon(Icons.chevron_right_rounded, color: t.textTertiary),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Small study pulse for 민재-type learners: quiz accuracy this week + LPs due for review (gallery dust).
class StudyPulseCard extends StatelessWidget {
  final double accuracy;
  final int reviewDue;
  final VoidCallback? onReview;
  const StudyPulseCard({super.key, required this.accuracy, required this.reviewDue, this.onReview});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          SizedBox(
            width: 46,
            height: 46,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(value: accuracy, strokeWidth: 5, backgroundColor: t.surfaceRaised, color: t.brand),
                Text(
                  '${(accuracy * 100).round()}',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: t.textPrimary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('이번 주 퀴즈 정답률 {0}%', [(accuracy * 100).round()]),
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: t.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(tr('먼지 쌓인 LP {0}장 · 복습할 때예요', [reviewDue]), style: TextStyle(fontSize: 12.5, color: t.textSecondary)),
              ],
            ),
          ),
          TextButton(
            onPressed: onReview,
            child: Text(
              tr('복습하기'),
              style: TextStyle(fontWeight: FontWeight.w700, color: t.brandInk),
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final double size;
  const _CircleBtn(this.icon, this.onTap, {this.size = 22});
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 34,
    height: 34,
    child: IconButton(
      padding: EdgeInsets.zero,
      onPressed: onTap,
      icon: Icon(icon, size: size, color: context.theme.textSecondary),
    ),
  );
}

class _DayCell extends StatelessWidget {
  final int day;
  final CalendarDay? data;
  final bool isToday;
  final bool future;
  const _DayCell({required this.day, this.data, this.isToday = false, this.future = false});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final d = data;
    final has = d != null && d.songIDs.isNotEmpty;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: isToday ? Border.all(color: t.brandInk, width: 2) : null,
      ),
      padding: isToday ? const EdgeInsets.all(2) : EdgeInsets.zero,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: has
                ? Container(
                    padding: d.conquered ? const EdgeInsets.all(1.5) : EdgeInsets.zero,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(5), color: d.conquered ? t.gold : null),
                    child: d.covers.first ?? GeneratedCover(seed: d.songIDs.first, radius: 4),
                  )
                : Center(
                    child: Text(
                      '$day',
                      style: TextStyle(fontSize: 12.5, fontWeight: isToday ? FontWeight.w800 : FontWeight.w500, color: future ? t.disabled : t.textTertiary),
                    ),
                  ),
          ),
          if (has && d.songIDs.length > 1)
            Positioned(
              right: 1,
              top: 1,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.65), borderRadius: BorderRadius.circular(4)),
                child: Text(
                  '+${d.songIDs.length - 1}',
                  style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: Colors.white),
                ),
              ),
            ),
          if (has)
            Positioned(
              left: 2,
              bottom: 1,
              child: Text(
                '$day',
                style: const TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  shadows: [Shadow(color: Colors.black, blurRadius: 3)],
                ),
              ),
            ),
          if (d != null && d.quiz)
            Positioned(
              left: 0,
              right: 0,
              bottom: -5,
              child: Center(
                child: Container(
                  width: 4,
                  height: 4,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: t.brandInk),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────── Conquered showcase + certificate (#82) ───────────────

class ShowcaseItem {
  final String songID;
  final String title;
  final String artist;
  final DateTime conqueredAt;
  final Widget? cover;
  final int savedLines;
  const ShowcaseItem({required this.songID, required this.title, required this.artist, required this.conqueredAt, this.cover, this.savedLines = 0});
  Widget coverWidget() => cover ?? GeneratedCover(seed: songID, label: title, radius: 0);
}

/// Gold records (cover on the label) in a row. The gold record lives only here and in the
/// certificate, so the home screen stays calm (Jun's worry on #82).
class ConquerShowcase extends StatelessWidget {
  final List<ShowcaseItem> items;
  final void Function(ShowcaseItem)? onTap;
  const ConquerShowcase({super.key, required this.items, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return SizedBox(
      height: 132,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, i) => GestureDetector(
          onTap: onTap == null ? null : () => onTap!(items[i]),
          child: SizedBox(
            width: 96,
            child: Column(
              children: [
                SizedBox(width: 96, height: 96, child: GoldDisc(cover: items[i].coverWidget())),
                const SizedBox(height: 6),
                Text(
                  items[i].title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: t.textPrimary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class GoldDisc extends StatelessWidget {
  final Widget cover;
  const GoldDisc({super.key, required this.cover});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final s = c.maxWidth;
      return Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(size: Size.square(s), painter: _GoldDiscPainter()),
          SizedBox(
            width: s * 0.38,
            height: s * 0.38,
            child: ClipOval(child: cover),
          ),
          Container(
            width: s * 0.05,
            height: s * 0.05,
            decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFF3A2A08)),
          ),
        ],
      );
    },
  );
}

class _GoldDiscPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = const Color(0x33000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    canvas.drawCircle(
      c,
      r - 1,
      Paint()
        ..shader = const SweepGradient(colors: [Color(0xFFB07F22), Color(0xFFF3D27A), Color(0xFFC8962E), Color(0xFFFFE9A8), Color(0xFFB07F22)]).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    final g = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6
      ..color = const Color(0x55704F10);
    for (var i = 1; i < 7; i++) {
      canvas.drawCircle(c, r * (1 - i * 0.085), g);
    }
  }

  @override
  bool shouldRepaint(_GoldDiscPainter old) => false;
}

/// "정복 증서" (Notion 바이닐 아이디어: 정복 시 상장처럼). Cream paper, double gold border.
class CertificateCard extends StatelessWidget {
  final ShowcaseItem item;
  final int number;

  /// "Jun" → "Jun 님". Null when signed out and no nickname was given: the line is left out.
  final String? holder;

  /// Romanized title for Korean songs (shown under the title, for K-pop learners).
  final String? romanized;
  const CertificateCard({super.key, required this.item, required this.number, this.holder, this.romanized});

  static const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static String dateLabel(DateTime d) => I18n.lang == 'ko' || I18n.lang == 'zh' || I18n.lang == 'ja' ? '${d.year}. ${d.month}. ${d.day}.' : '${_mon[d.month - 1]} ${d.day}, ${d.year}';

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF2B2418), soft = Color(0xFF8A7A5C), gold = Color(0xFFC8962E);
    final d = item.conqueredAt;
    return AspectRatio(
      aspectRatio: 0.72,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: const Color(0xFFFBF6E8),
          borderRadius: BorderRadius.circular(6),
          boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 20, offset: Offset(0, 10))],
        ),
        child: Container(
          decoration: BoxDecoration(border: Border.all(color: gold, width: 2)),
          padding: const EdgeInsets.all(3),
          child: Container(
            decoration: BoxDecoration(border: Border.all(color: gold.withValues(alpha: 0.6), width: 0.8)),
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 16),
            child: Column(
              children: [
                Text(
                  'CERTIFICATE OF MASTERY',
                  style: TextStyle(fontSize: 9.5, letterSpacing: 2.2, fontWeight: FontWeight.w700, color: gold.withValues(alpha: 0.9)),
                ),
                const SizedBox(height: 6),
                Text(
                  tr('정복 증서'),
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 2, color: ink),
                ),
                const SizedBox(height: 4),
                Text('No.${number.toString().padLeft(3, '0')}', style: const TextStyle(fontSize: 11, letterSpacing: 1, color: soft)),
                const Spacer(),
                SizedBox(width: 108, height: 108, child: GoldDisc(cover: item.coverWidget())),
                const Spacer(),
                Text(
                  item.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: ink),
                ),
                if (romanized != null)
                  Text(
                    romanized!,
                    style: const TextStyle(fontSize: 11.5, fontStyle: FontStyle.italic, color: soft),
                  ),
                Text(item.artist, style: const TextStyle(fontSize: 13, color: soft)),
                const SizedBox(height: 12),
                if (holder != null) ...[
                  Text(
                    tr('{0} 님', [holder!]),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ink),
                  ),
                  Container(width: 120, height: 0.8, margin: const EdgeInsets.only(top: 2, bottom: 6), color: gold),
                ],
                Text(
                  tr('위 곡의 가사를 끝까지 이해하고\n퀴즈 3단계를 모두 통과했기에 이 증서를 드립니다.'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 11.5, height: 1.55, color: ink),
                ),
                const SizedBox(height: 10),
                Text(tr('저장한 문장 {0}개', [item.savedLines]), style: const TextStyle(fontSize: 11, color: soft)),
                const Spacer(),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(dateLabel(d), style: const TextStyle(fontSize: 11.5, color: ink)),
                    const Spacer(),
                    Column(
                      children: [
                        Transform.rotate(
                          angle: -0.12,
                          child: const Text(
                            'Vinylo',
                            style: TextStyle(fontSize: 18, fontStyle: FontStyle.italic, fontWeight: FontWeight.w800, color: ink),
                          ),
                        ),
                        Container(width: 70, height: 0.8, color: ink),
                      ],
                    ),
                    const SizedBox(width: 6),
                    // Seal.
                    Container(
                      width: 34,
                      height: 34,
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFD94A3A)),
                      alignment: Alignment.center,
                      child: Transform.rotate(
                        angle: pi / 12,
                        child: const Icon(Icons.workspace_premium_rounded, size: 20, color: Color(0xFFFFE6C2)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────── Info / legal (#131) ───────────────

class InfoLink {
  final IconData icon;
  final String label;
  final String? url;
  final String? trailing;
  const InfoLink(this.icon, this.label, {this.url, this.trailing});
}

List<InfoLink> defaultInfoLinks(String version) => [
  InfoLink(Icons.support_agent_rounded, tr('고객지원'), url: VinyloLinks.support),
  InfoLink(Icons.description_outlined, tr('이용약관'), url: VinyloLinks.terms),
  InfoLink(Icons.privacy_tip_outlined, tr('개인정보처리방침'), url: VinyloLinks.privacy),
  InfoLink(Icons.copyright_rounded, tr('저작권 문의'), url: VinyloLinks.copyright),
  InfoLink(Icons.person_remove_outlined, tr('계정 삭제 안내'), url: VinyloLinks.accountDeletion),
  InfoLink(Icons.code_rounded, tr('오픈소스 라이선스')),
  InfoLink(Icons.info_outline_rounded, tr('버전'), trailing: version),
];

class InfoSection extends StatelessWidget {
  final List<InfoLink> links;
  final void Function(InfoLink)? onTap;
  const InfoSection({super.key, required this.links, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Container(
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(14)),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: Column(
          children: [
            for (final (i, l) in links.indexed) ...[
              if (i > 0) Divider(height: 1, indent: 48, color: t.stroke.withValues(alpha: 0.6)),
              InkWell(
                onTap: onTap == null || l.trailing != null ? null : () => onTap!(l),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                  child: Row(
                    children: [
                      Icon(l.icon, size: 20, color: t.textSecondary),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(l.label, style: TextStyle(fontSize: 14.5, color: t.textPrimary)),
                      ),
                      if (l.trailing != null)
                        Text(l.trailing!, style: TextStyle(fontSize: 13, color: t.textTertiary))
                      else
                        Icon(l.url != null ? Icons.open_in_new_rounded : Icons.chevron_right_rounded, size: 18, color: t.textTertiary),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Section title used on My page ("내 컬렉션 달력", "정복 진열장", "정보").
class MySectionTitle extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  const MySectionTitle(this.title, {super.key, this.action, this.onAction});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 0, 10),
      child: Row(
        children: [
          Text(
            title,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, letterSpacing: -0.3, color: t.textPrimary),
          ),
          const Spacer(),
          if (action != null)
            GestureDetector(
              onTap: onAction,
              child: Text(
                action!,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.textTertiary),
              ),
            ),
        ],
      ),
    );
  }
}
