import 'package:flutter/material.dart';

import '../../app/account.dart';
import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../core/romanize.dart';
import '../components.dart' show keepWords;
import '../gallery/gallery_styles.dart';
import '../streak.dart' show StreakChip;

// My page (QA #37, #40, #82, #131). Widgets without the model; settings.dart wires them.

/// The name shown for an account. Apple may share no name (only the first time) and may hide the
/// e-mail, so the name falls back to the e-mail's local part; null when there is neither.
String? accountName(AccountInfo a) {
  final name = (a.name ?? '').trim(), email = (a.email ?? '').trim();
  return name.isNotEmpty ? name : (email.isNotEmpty ? email.split('@').first : null);
}

// ─────────────── Who (#37) ───────────────

class ProfileHeader extends StatelessWidget {
  final AccountInfo account;
  final VoidCallback onTap;
  const ProfileHeader({super.key, required this.account, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final provider = account.isApple ? tr('Apple 계정') : tr('Google 계정');
    final name = accountName(account);
    final email = (account.email ?? '').trim();
    final sub = name == null ? null : (email.isNotEmpty && email != name ? email : provider);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(shape: BoxShape.circle, color: t.marker),
            child: name == null
                ? Icon(Icons.person_rounded, color: t.brandInk)
                : Text(name.characters.first.toUpperCase(),
                    textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: t.brandInk)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name ?? provider,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: -0.4, color: t.textPrimary)),
              if (sub != null) ...[
                const SizedBox(height: 2),
                Row(children: [
                  Icon(account.isApple ? Icons.apple : Icons.account_circle_outlined, size: 14, color: t.textTertiary),
                  const SizedBox(width: 4),
                  Flexible(child: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: t.textTertiary))),
                ]),
              ],
            ]),
          ),
          const SizedBox(width: 8),
          const StreakChip(),
        ]),
      ),
    );
  }
}

/// In the header's place while signed out. It says what an account really keeps: nothing is
/// copied back to another phone yet.
class SignInCard extends StatelessWidget {
  final int songs;

  /// The build has an account server; else the account stays on this phone.
  final bool server;
  final VoidCallback? onGoogle, onApple;
  const SignInCard({super.key, required this.songs, required this.server, this.onGoogle, this.onApple});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: t.brandInk.withValues(alpha: 0.35))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(tr('계정 연결'), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: t.textPrimary))),
          const SizedBox(width: 8),
          const StreakChip(),
        ]),
        const SizedBox(height: 4),
        Text(
          !server
              ? tr('선택 사항이에요. 지금은 계정만 연결되고, 새 폰으로 기록이 옮겨지지는 않아요.')
              : songs > 0
                  ? tr('지금까지 모은 {0}곡의 제목과 정복 기록을 계정에 남겨요. 아직 새 폰으로 옮겨지지는 않아요.', [songs])
                  : tr('노래 제목과 정복 기록을 계정에 남겨요. 아직 새 폰으로 옮겨지지는 않아요.'),
          style: TextStyle(fontSize: 13, height: 1.45, color: t.textSecondary),
        ),
        const SizedBox(height: 14),
        // Apple first on iOS, the same size.
        if (onApple != null) ...[
          _button(context, Icons.apple, tr('Apple로 계속하기'), onApple!, bg: t.isDark ? Colors.white : Colors.black, fg: t.isDark ? Colors.black : Colors.white),
          const SizedBox(height: 8),
        ],
        if (onGoogle != null) _button(context, Icons.account_circle_outlined, tr('Google로 계속하기'), onGoogle!, bg: t.background, fg: t.textPrimary, line: t.stroke),
      ]),
    );
  }

  Widget _button(BuildContext context, IconData icon, String label, VoidCallback onTap, {required Color bg, required Color fg, Color? line}) => SizedBox(
        width: double.infinity,
        child: FilledButton.icon(
          onPressed: onTap,
          icon: Icon(icon, size: 21),
          label: Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          style: FilledButton.styleFrom(
            backgroundColor: bg,
            foregroundColor: fg,
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: line == null ? BorderSide.none : BorderSide(color: line)),
          ),
        ),
      );
}

// ─────────────── Numbers ───────────────

/// What was collected; each number opens the place it counts.
class MyStatTiles extends StatelessWidget {
  final int songs, conquered, phrases, words;
  final VoidCallback onSongs, onConquered, onPhrases, onWords;
  const MyStatTiles({
    super.key,
    required this.songs,
    required this.conquered,
    required this.phrases,
    required this.words,
    required this.onSongs,
    required this.onConquered,
    required this.onPhrases,
    required this.onWords,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    Widget tile(int n, String label, VoidCallback onTap, {bool gold = false}) => Expanded(
          child: Semantics(
            button: true,
            child: Material(
              color: gold ? t.gold.withValues(alpha: 0.14) : t.surface,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
                  child: Column(children: [
                    FittedBox(
                      child: Text('$n', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: gold ? t.gold : t.textPrimary)),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      child: Row(children: [
                        Text(label, style: TextStyle(fontSize: 12, color: t.textSecondary)),
                        Icon(Icons.chevron_right_rounded, size: 14, color: t.textTertiary),
                      ]),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        );
    return Row(spacing: 6, children: [
      tile(songs, tr('모은 노래'), onSongs),
      tile(conquered, tr('정복'), onConquered, gold: true),
      tile(phrases, tr('문장'), onPhrases),
      tile(words, tr('단어'), onWords),
    ]);
  }
}

/// "복습할 LP N장": conquered songs that gathered dust; a tap reviews the oldest.
class ReviewTile extends StatelessWidget {
  final int count;
  final VoidCallback onTap;
  const ReviewTile({super.key, required this.count, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Material(
      color: t.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(children: [
            Icon(Icons.auto_awesome_outlined, size: 18, color: t.gold),
            const SizedBox(width: 8),
            Expanded(child: Text(tr('복습할 LP {0}장', [count]), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: t.textPrimary))),
            Text(tr('복습하기'), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: t.gold)),
            Icon(Icons.chevron_right_rounded, size: 16, color: t.textTertiary),
          ]),
        ),
      ),
    );
  }
}

// ─────────────── Conquered songs and the certificate (#82) ───────────────

/// Gold records in a row, the newest first. Gold records are only here, on the conquered screen and
/// in the certificate, so the home stays calm.
class ConquerShowcase extends StatelessWidget {
  final List<GalleryEntry> entries;
  final void Function(GalleryEntry) onTap;
  const ConquerShowcase({super.key, required this.entries, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final e in entries.reversed)
          Semantics(
            button: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => onTap(e),
              child: SizedBox(
                width: 108,
                child: Column(children: [
                  GoldLp(entry: e, size: 88),
                  Text(e.title,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: t.textPrimary)),
                  const SizedBox(height: 4),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}

/// 정복 증서, as a story (9:16): cream paper in a double gold frame.
class CertificatePoster extends StatelessWidget {
  final GalleryEntry entry;

  /// Whose it is; the line is left out when there is no name.
  final String? holder;
  const CertificatePoster(this.entry, {super.key, this.holder});

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF2B2418), soft = Color(0xFF75674C), gold = Color(0xFFC8962E);
    // For someone who may not read Hangul.
    final roman = I18n.lang == 'ko' ? entry.title : Romanize.hangul(entry.title);
    final name = (holder ?? '').trim();
    return ColoredBox(
      color: const Color(0xFFE9DFC8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 70, 22, 78),
        child: Container(
          padding: const EdgeInsets.all(8),
          color: const Color(0xFFFBF6E8),
          child: Container(
            decoration: BoxDecoration(border: Border.all(color: gold, width: 2)),
            padding: const EdgeInsets.all(3),
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(border: Border.all(color: gold.withValues(alpha: 0.6), width: 0.8)),
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 14),
              child: Column(children: [
                const Text('CERTIFICATE OF MASTERY', style: TextStyle(fontSize: 9.5, letterSpacing: 2.2, fontWeight: FontWeight.w700, color: Color(0xFF9A6F16))),
                const SizedBox(height: 6),
                Text(tr('정복 증서'), style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: 1, color: ink)),
                const SizedBox(height: 3),
                Text('No.${entry.number.toString().padLeft(3, '0')}', style: const TextStyle(fontSize: 11, letterSpacing: 1, color: soft)),
                // It takes what the words leave: long titles make it smaller.
                Expanded(child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: GoldLp(entry: entry, size: 130)))),
                Text(entry.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 19, height: 1.2, fontWeight: FontWeight.w800, color: ink)),
                if (roman != entry.title)
                  Text(roman, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, fontStyle: FontStyle.italic, color: soft)),
                const SizedBox(height: 2),
                Text(entry.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: soft)),
                const SizedBox(height: 14),
                if (name.isNotEmpty) ...[
                  Text(tr('{0} 님', [name]),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ink)),
                  Container(width: 130, height: 0.8, margin: const EdgeInsets.only(top: 3, bottom: 8), color: gold),
                ],
                Text(tr('이 노래의 가사를 익히고\n퀴즈 3단계를 모두 통과했어요.'),
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, height: 1.5, color: ink)),
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(child: Text(galleryDate(entry.conqueredAt), style: const TextStyle(fontSize: 11.5, color: ink))),
                  const Text('Vinylo', style: TextStyle(fontSize: 17, fontStyle: FontStyle.italic, fontWeight: FontWeight.w800, color: ink)),
                  const SizedBox(width: 8),
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFD94A3A)),
                    child: const Icon(Icons.workspace_premium_rounded, size: 19, color: Color(0xFFFFE6C2)),
                  ),
                ]),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────── Translation engines (#40) ───────────────

/// One engine to choose, with where it stands. "사용 중" is only on a chosen engine that can
/// translate now; a chosen one that cannot says so.
class EngineTile extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final bool chosen, ready;

  /// How it stands in a line: the key, the model.
  final String? status;

  /// What it needs before it can be used.
  final String? action;

  /// 0 to 1 while its model comes down.
  final double? progress;
  final VoidCallback onTap;
  final VoidCallback? onAction, onCancel, onDetail;
  const EngineTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.chosen,
    required this.ready,
    this.status,
    this.action,
    this.progress,
    required this.onTap,
    this.onAction,
    this.onCancel,
    this.onDetail,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final on = chosen && ready;
    final amber = t.isDark ? const Color(0xFFF5B042) : const Color(0xFF8A5A00);
    return Semantics(
      selected: on,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.fromLTRB(10, 10, 10, 0),
        decoration: BoxDecoration(
          color: on ? t.marker : t.background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: on ? t.brandInk : t.stroke.withValues(alpha: 0.6), width: 1.5),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(on ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded, size: 22, color: on ? t.brandInk : t.textTertiary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(icon, size: 18, color: t.textSecondary),
                        const SizedBox(width: 6),
                        Flexible(child: Text(title, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: t.textPrimary))),
                      ]),
                      if (chosen)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: on ? t.brandInk : amber.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(99)),
                          child: Text(on ? tr('사용 중') : tr('준비 필요'),
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: on ? (t.isDark ? const Color(0xFF16171B) : Colors.white) : amber)),
                        ),
                    ]),
                    const SizedBox(height: 4),
                    Text(keepWords(subtitle), style: TextStyle(letterSpacing: 0, fontSize: 12.5, height: 1.4, color: t.textSecondary)),
                    if (progress case final p?) ...[
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(value: p, minHeight: 6, backgroundColor: t.surfaceRaised, color: t.brandInk),
                      ),
                      Row(children: [
                        Expanded(
                          child: Text(tr('받는 중 {0}% · 끝나면 바로 바뀌어요', [(p * 100).floor()]), style: TextStyle(fontSize: 12.5, color: t.textSecondary)),
                        ),
                        TextButton(onPressed: onCancel, child: Text(tr('취소'), style: TextStyle(color: t.textSecondary))),
                      ]),
                    ] else ...[
                      if (status != null) ...[
                        const SizedBox(height: 8),
                        Row(children: [
                          Icon(ready ? Icons.check_circle_rounded : Icons.info_outline_rounded, size: 15, color: ready ? t.brandInk : amber),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(status!, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: ready ? t.textPrimary : amber)),
                          ),
                        ]),
                      ],
                      if (action != null) ...[
                        const SizedBox(height: 8),
                        FilledButton(
                          onPressed: onAction,
                          style: FilledButton.styleFrom(
                            backgroundColor: t.brand,
                            foregroundColor: const Color(0xFF16171B),
                            minimumSize: const Size(0, 40),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          child: Text(action!, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ],
                  ]),
                ),
                if (onDetail != null)
                  IconButton(tooltip: tr('설정'), onPressed: onDetail, icon: Icon(Icons.tune_rounded, size: 20, color: t.textTertiary), visualDensity: VisualDensity.compact),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────── Info (#131) ───────────────

class InfoRow {
  final IconData icon;
  final String label;
  final String? trailing;

  /// It leaves the app's own screens.
  final bool web;
  final VoidCallback onTap;
  const InfoRow(this.icon, this.label, this.onTap, {this.trailing, this.web = false});
}

class InfoSection extends StatelessWidget {
  final List<InfoRow> rows;
  const InfoSection(this.rows, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Material(
      color: t.surface,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) Divider(height: 1, thickness: 1, indent: 50, color: t.stroke.withValues(alpha: 0.5)),
          ListTile(
            leading: Icon(r.icon, size: 20, color: t.textSecondary),
            minLeadingWidth: 20,
            title: Text(r.label, style: TextStyle(fontSize: 14.5, color: t.textPrimary)),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (r.trailing != null) Text(r.trailing!, style: TextStyle(fontSize: 13, color: t.textTertiary)),
              const SizedBox(width: 4),
              Icon(r.web ? Icons.open_in_new_rounded : Icons.chevron_right_rounded, size: 18, color: t.textTertiary),
            ]),
            onTap: r.onTap,
          ),
        ],
      ]),
    );
  }
}
