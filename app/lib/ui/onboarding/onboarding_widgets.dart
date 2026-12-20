import 'dart:math';

import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../components.dart';
import '../covers.dart';
import '../my/my_page_widgets.dart' show GoldDisc;
import '../phrase/caption_widgets.dart' show CoachBubble;

// Onboarding redesign (factory stage 5, QA #95 #97 #8). Value first: questions → demo song →
// first conquer → streak goal → notification pre-prompt → home. The Gemini key flow (A–E) only
// appears when the user adds their own first song. Model-free widgets; onboarding.dart wires them.

// ─────────────── Frame: progress + skip ───────────────

/// Top bar of every onboarding step: back, a thin progress bar, and an always-there skip.
class OnboardingHeader extends StatelessWidget {
  final int step;
  final int total;
  final VoidCallback? onBack;
  final VoidCallback? onSkip;
  const OnboardingHeader({super.key, required this.step, required this.total, this.onBack, this.onSkip});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return SizedBox(
      height: 48,
      child: Row(
        children: [
          IconButton(
            onPressed: onBack,
            icon: Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: onBack == null ? Colors.transparent : t.textSecondary),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: Stack(
                children: [
                  Container(height: 6, color: t.surfaceRaised),
                  FractionallySizedBox(
                    widthFactor: (step / total).clamp(0.0, 1.0),
                    child: Container(height: 6, color: t.brand),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            width: 76,
            child: onSkip == null
                ? null
                : TextButton(
                    onPressed: onSkip,
                    child: Text(
                      tr('건너뛰기'),
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: t.textTertiary),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// One question screen: header, big title, a quiet subtitle, then the answers.
/// Choosing an answer moves on by itself (no "next" button) unless [footer] is given.
class OnboardingQuestion extends StatelessWidget {
  final int step, total;
  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? footer;
  final VoidCallback? onBack, onSkip;
  const OnboardingQuestion({super.key, required this.step, required this.total, required this.title, this.subtitle, required this.child, this.footer, this.onBack, this.onSkip});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OnboardingHeader(step: step, total: total, onBack: onBack, onSkip: onSkip),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(fontSize: 25, height: 1.3, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: t.textPrimary),
                  ),
                  if (subtitle != null) ...[const SizedBox(height: 8), Text(subtitle!, style: TextStyle(fontSize: 14.5, height: 1.45, color: t.textSecondary))],
                ],
              ),
            ),
            const SizedBox(height: 24),
            Expanded(
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: child),
            ),
            if (footer != null) Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 12), child: footer),
          ],
        ),
      ),
    );
  }
}

// ─────────────── Answers ───────────────

class ChoiceCard extends StatelessWidget {
  final Widget? leading;
  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback? onTap;
  const ChoiceCard({super.key, this.leading, required this.title, this.subtitle, this.selected = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.fromLTRB(16, 16, 14, 16),
          decoration: BoxDecoration(
            color: selected ? t.marker : t.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? t.brandInk : Colors.transparent, width: 1.5),
          ),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 14)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: t.textPrimary),
                    ),
                    if (subtitle != null) ...[const SizedBox(height: 3), Text(subtitle!, style: TextStyle(fontSize: 13, height: 1.4, color: t.textSecondary))],
                  ],
                ),
              ),
              Icon(selected ? Icons.check_circle_rounded : Icons.circle_outlined, size: 22, color: selected ? t.brandInk : t.stroke),
            ],
          ),
        ),
      ),
    );
  }
}

/// "EN → 한" badge for the study direction (flag emoji don't render everywhere).
class DirectionBadge extends StatelessWidget {
  final String from, to;
  const DirectionBadge({super.key, required this.from, required this.to});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    Widget cell(String s, bool strong) => Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: strong ? t.brand : t.surfaceRaised, borderRadius: BorderRadius.circular(9)),
      child: Text(
        s,
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: strong ? const Color(0xFF16171B) : t.textPrimary),
      ),
    );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        cell(from, false),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Icon(Icons.arrow_forward_rounded, size: 14, color: t.textTertiary),
        ),
        cell(to, true),
      ],
    );
  }
}

/// Three little bars, filled up to [level] (1–3), for "how well do you read lyrics?".
class LevelMeter extends StatelessWidget {
  final int level;
  const LevelMeter(this.level, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return SizedBox(
      width: 30,
      height: 26,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var i = 1; i <= 3; i++)
            Container(
              width: 7,
              height: 8.0 + i * 6,
              decoration: BoxDecoration(color: i <= level ? t.brand : t.surfaceRaised, borderRadius: BorderRadius.circular(3)),
            ),
        ],
      ),
    );
  }
}

class ReferralOption {
  final String label;
  final IconData icon;
  const ReferralOption(this.label, this.icon);
}

const referralOptions = [
  ReferralOption('인스타그램', Icons.camera_alt_outlined),
  ReferralOption('틱톡', Icons.music_note_rounded),
  ReferralOption('유튜브', Icons.smart_display_outlined),
  ReferralOption('에브리타임', Icons.school_outlined),
  ReferralOption('친구 추천', Icons.people_alt_outlined),
  ReferralOption('앱스토어 검색', Icons.search_rounded),
  ReferralOption('기타', Icons.more_horiz_rounded),
];

/// Two-column chips for "어디서 알게 됐어요?".
class ReferralGrid extends StatelessWidget {
  final String? selected;
  final ValueChanged<String>? onPick;
  const ReferralGrid({super.key, this.selected, this.onPick});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return LayoutBuilder(
      builder: (context, c) {
        final w = (c.maxWidth - 10) / 2;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final o in referralOptions)
              Pressable(
                onTap: () => onPick?.call(o.label),
                child: Container(
                  width: w,
                  height: 58,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: selected == o.label ? t.marker : t.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: selected == o.label ? t.brandInk : Colors.transparent, width: 1.5),
                  ),
                  child: Row(
                    children: [
                      Icon(o.icon, size: 20, color: selected == o.label ? t.brandInk : t.textSecondary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          tr(o.label),
                          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: t.textPrimary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

// ─────────────── Taste: artist grid ───────────────

class ArtistPick {
  final String id;
  final String name;
  final Widget? photo; // real artist photo when online; generated cover otherwise
  const ArtistPick(this.id, this.name, {this.photo});
}

/// Round artist photos, 3 per row. Picked ones get a brand ring and a check.
class ArtistGrid extends StatelessWidget {
  final List<ArtistPick> artists;
  final Set<String> picked;
  final ValueChanged<String>? onToggle;
  const ArtistGrid({super.key, required this.artists, required this.picked, this.onToggle});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return GridView.count(
      crossAxisCount: 3,
      mainAxisSpacing: 14,
      crossAxisSpacing: 12,
      childAspectRatio: 0.8,
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        for (final a in artists)
          Pressable(
            onTap: () => onToggle?.call(a.id),
            child: Column(
              children: [
                Expanded(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: picked.contains(a.id) ? t.brand : Colors.transparent, width: 2.5),
                            ),
                            child: ClipOval(child: a.photo ?? GeneratedCover(seed: a.id, radius: 0)),
                          ),
                        ),
                        if (picked.contains(a.id))
                          Positioned(
                            right: 0,
                            bottom: 2,
                            child: Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: t.brand,
                                border: Border.all(color: t.background, width: 2.5),
                              ),
                              child: const Icon(Icons.check_rounded, size: 15, color: Color(0xFF16171B)),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  a.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: picked.contains(a.id) ? t.textPrimary : t.textSecondary),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// "2명 더 골라주세요" → "다음" once 3 are picked.
class PickCountButton extends StatelessWidget {
  final int count;
  final int need;
  final VoidCallback? onNext;
  const PickCountButton({super.key, required this.count, this.need = 1, this.onNext});

  @override
  Widget build(BuildContext context) => PrimaryButton(count >= need ? tr('다음 ({0}명 선택)', [count]) : tr('한 명 이상 골라주세요'), onPressed: count >= need ? onNext : null);
}

/// Search above the artist grid (for anyone whose favourite isn't shown).
class ArtistSearchField extends StatelessWidget {
  final String? query;
  const ArtistSearchField({super.key, this.query});
  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Container(
      height: 46,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Icon(Icons.search_rounded, size: 20, color: t.textTertiary),
        const SizedBox(width: 8),
        Text(query ?? tr('가수 이름 검색'), style: TextStyle(fontSize: 15, color: query == null ? t.textTertiary : t.textPrimary)),
      ]),
    );
  }
}

/// Reading level as one row of 3 chips, under the direction cards (question 1 + 3 merged).
class LevelChips extends StatelessWidget {
  final String title;
  final int? selected; // 1..3
  final ValueChanged<int>? onPick;
  const LevelChips({super.key, required this.title, this.selected, this.onPick});
  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    const labels = ['거의 못 읽어요', '후렴 정도', '대부분 읽혀요'];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.textPrimary)),
      const SizedBox(height: 10),
      Row(children: [
        for (var i = 1; i <= 3; i++)
          Expanded(
            child: GestureDetector(
              onTap: () => onPick?.call(i),
              child: Container(
                margin: EdgeInsets.only(right: i < 3 ? 8 : 0),
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: selected == i ? t.marker : t.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: selected == i ? t.brandInk : Colors.transparent, width: 1.5),
                ),
                child: Column(children: [
                  LevelMeter(i),
                  const SizedBox(height: 6),
                  Text(tr(labels[i - 1]), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: selected == i ? t.textPrimary : t.textSecondary)),
                ]),
              ),
            ),
          ),
      ]),
      if (selected == 1) ...[
        const SizedBox(height: 8),
        Text(tr('발음을 같이 보여드릴게요'), style: TextStyle(fontSize: 12.5, color: t.brandInk)),
      ],
    ]);
  }
}

// ─────────────── Music app (#95) ───────────────

class MusicAppChoice {
  final String name;
  final Color color;
  final String mark;
  const MusicAppChoice(this.name, this.color, this.mark);
}

/// Korean order from the Notion notes: YouTube Music > Spotify > Melon > ...
const musicAppChoices = [
  MusicAppChoice('YouTube Music', Color(0xFFFF0033), 'Y'),
  MusicAppChoice('Spotify', Color(0xFF1ED760), 'S'),
  MusicAppChoice('멜론', Color(0xFF00CD3C), 'M'),
  MusicAppChoice('Apple Music', Color(0xFFFA2D48), 'A'),
  MusicAppChoice('지니', Color(0xFF2A7FFF), 'G'),
  MusicAppChoice('FLO', Color(0xFF3F3FFF), 'F'),
];

class MusicAppList extends StatelessWidget {
  final String? selected;
  final ValueChanged<String>? onPick;
  const MusicAppList({super.key, this.selected, this.onPick});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    Widget mark(MusicAppChoice a) => Container(
      width: 38,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: a.color, borderRadius: BorderRadius.circular(10)),
      child: Text(
        a.mark,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white),
      ),
    );
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        for (final a in musicAppChoices) ChoiceCard(leading: mark(a), title: tr(a.name), selected: selected == a.name, onTap: () => onPick?.call(a.name)),
        ChoiceCard(
          leading: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: t.surfaceRaised, borderRadius: BorderRadius.circular(10)),
            child: Icon(Icons.more_horiz_rounded, color: t.textSecondary),
          ),
          title: tr('기타 / 여러 개 써요'),
          selected: selected == '기타',
          onTap: () => onPick?.call('기타'),
        ),
      ],
    );
  }
}

// ─────────────── Demo song (step 6) ───────────────

class DemoLine {
  final String original;
  final String translation;
  final String? reading;
  const DemoLine(this.original, this.translation, {this.reading});
}

/// The bundled demo song's lyrics (assets/onboarding/), one line spotlit with a coach mark.
/// Works offline: no AI call. Other lines dim so the eye goes to the line to tap.
class DemoLyricsView extends StatelessWidget {
  final String title, artist;
  final List<DemoLine> lines;
  final int spotlight;
  final String coach;
  final bool showReading;
  final ValueChanged<int>? onTapLine;
  const DemoLyricsView({super.key, required this.title, required this.artist, required this.lines, required this.spotlight, this.coach = '이 줄을 눌러보세요', this.showReading = false, this.onTapLine});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
      children: [
        Row(
          children: [
            SizedBox(
              width: 56,
              height: 56,
              child: GeneratedCover(seed: 'demo-$title', label: title, radius: 6),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: t.marker, borderRadius: BorderRadius.circular(6)),
                    child: Text(
                      tr('체험용 데모 곡'),
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: t.brandInk),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    title,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: t.textPrimary),
                  ),
                  Text(artist, style: TextStyle(fontSize: 13, color: t.textTertiary)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(children: [
          Icon(Icons.volume_off_rounded, size: 14, color: t.textTertiary),
          const SizedBox(width: 5),
          Text(tr('체험은 음원 없이 가사만으로 해요'), style: TextStyle(fontSize: 12, color: t.textTertiary)),
        ]),
        const SizedBox(height: 16),
        for (final (i, l) in lines.indexed) ...[
          AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: i == spotlight ? 1 : 0.32,
            child: GestureDetector(
              onTap: () => onTapLine?.call(i),
              child: Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                decoration: i == spotlight
                    ? BoxDecoration(
                        color: t.marker,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: t.brandInk.withValues(alpha: 0.7), width: 1.2),
                      )
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.original,
                      style: TextStyle(fontSize: 17, height: 1.35, fontWeight: FontWeight.w700, color: t.textPrimary),
                    ),
                    if (showReading && l.reading != null) Text(l.reading!, style: TextStyle(fontSize: 12.5, color: t.textTertiary)),
                    const SizedBox(height: 3),
                    Text(l.translation, style: TextStyle(fontSize: 14, height: 1.4, color: t.textSecondary)),
                  ],
                ),
              ),
            ),
          ),
          if (i == spotlight)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: CoachBubble(text: tr(coach)),
            ),
        ],
      ],
    );
  }
}

class DemoNote {
  final String tag;
  final String text;
  const DemoNote(this.tag, this.text);
}

/// The line-detail sheet for the demo line: 3 short notes and a star that asks to be pressed.
class DemoDetailSheet extends StatelessWidget {
  final DemoLine line;
  final List<DemoNote> notes;
  final bool saved;
  final VoidCallback? onSave;
  const DemoDetailSheet({super.key, required this.line, required this.notes, this.saved = false, this.onSave});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 10, 22, 26),
      decoration: BoxDecoration(
        color: t.surfaceRaised,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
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
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      line.original,
                      style: TextStyle(fontSize: 19, height: 1.35, fontWeight: FontWeight.w800, color: t.textPrimary),
                    ),
                    const SizedBox(height: 4),
                    Text(line.translation, style: TextStyle(fontSize: 14.5, height: 1.4, color: t.textSecondary)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                children: [
                  _PulseStar(saved: saved, onTap: onSave),
                  const SizedBox(height: 2),
                  Text(
                    saved ? tr('저장됨') : tr('저장'),
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: saved ? t.gold : t.brandInk),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          for (final n in notes)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 52,
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(6)),
                    child: Text(
                      tr(n.tag),
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: t.textSecondary),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(n.text, style: TextStyle(fontSize: 14, height: 1.5, color: t.textPrimary)),
                  ),
                ],
              ),
            ),
          if (!saved) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 4),
                child: _CoachUp(text: tr('마음에 들면 별을 눌러 저장해보세요')),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PulseStar extends StatelessWidget {
  final bool saved;
  final VoidCallback? onTap;
  const _PulseStar({required this.saved, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: saved ? t.gold.withValues(alpha: 0.18) : t.marker,
          boxShadow: saved ? null : [BoxShadow(color: t.brand.withValues(alpha: 0.35), blurRadius: 0, spreadRadius: 6)],
        ),
        child: Icon(saved ? Icons.star_rounded : Icons.star_outline_rounded, size: 28, color: saved ? t.gold : t.brandInk),
      ),
    );
  }
}

/// Coach bubble whose nub points up-right (towards the star).
class _CoachUp extends StatelessWidget {
  final String text;
  const _CoachUp({required this.text});
  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: t.brand, borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.north_east_rounded, size: 15, color: Color(0xFF16171B)),
          const SizedBox(width: 6),
          Text(
            text,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF16171B)),
          ),
        ],
      ),
    );
  }
}

// ─────────────── First conquer (step 8) ───────────────

/// The aha moment: a gold LP, "첫 곡 정복!", and what it earned (gallery + LP coin).
class FirstConquerView extends StatelessWidget {
  final String title;
  final int correct, total;
  final Widget cover;
  final VoidCallback? onNext;
  const FirstConquerView({super.key, required this.title, required this.correct, required this.total, required this.cover, this.onNext});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    Widget reward(IconData icon, String text, Color c) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: c),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c),
          ),
        ],
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            const Positioned.fill(
              child: IgnorePointer(child: CustomPaint(painter: _Sparkles())),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: Column(
                children: [
                  const Spacer(flex: 3),
                  Text(
                    tr('첫 곡 정복!'),
                    style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -0.8, color: t.gold),
                  ),
                  const SizedBox(height: 6),
                  Text(tr('{0} · {1}문제 중 {2}개 맞혔어요', [title, total, correct]), style: TextStyle(fontSize: 14.5, color: t.textSecondary)),
                  const Spacer(flex: 2),
                  SizedBox(width: 230, height: 230, child: GoldDisc(cover: cover)),
                  const Spacer(flex: 2),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [reward(Icons.photo_library_outlined, tr('갤러리에 걸었어요'), t.brandInk), reward(Icons.album_rounded, tr('LP 코인 +1'), t.gold)],
                  ),
                  const SizedBox(height: 14),
                  Text(tr('이렇게 노래 한 곡씩 내 것이 돼요'), style: TextStyle(fontSize: 13.5, color: t.textTertiary)),
                  const Spacer(flex: 3),
                  PrimaryButton('계속하기', onPressed: onNext ?? () {}),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Sparkles extends CustomPainter {
  const _Sparkles();
  @override
  void paint(Canvas canvas, Size size) {
    final r = Random(7);
    const colors = [Color(0xFFE3B341), Color(0xFFF3D27A), Color(0xFF08F0C4), Color(0xFFFFFFFF)];
    for (var i = 0; i < 46; i++) {
      final p = Offset(r.nextDouble() * size.width, r.nextDouble() * size.height * 0.62);
      final c = colors[i % colors.length].withValues(alpha: 0.35 + r.nextDouble() * 0.5);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(r.nextDouble() * pi);
      if (i.isEven) {
        canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-4, -1.5, 8, 3), const Radius.circular(1.5)), Paint()..color = c);
      } else {
        canvas.drawCircle(Offset.zero, 1.6 + r.nextDouble() * 1.4, Paint()..color = c);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Sparkles old) => false;
}

// ─────────────── Streak goal (#95) ───────────────

class StreakGoalOption {
  final int days;
  final String label;
  final String reward;
  final IconData rewardIcon;
  const StreakGoalOption(this.days, this.label, this.reward, this.rewardIcon);
}

/// TODO(planning): rewards are placeholders until the coin/reward table is fixed.
const streakGoalOptions = [
  StreakGoalOption(7, '가볍게', '은빛 LP 테두리', Icons.album_outlined),
  StreakGoalOption(14, '꾸준히', 'LP 코인 3개', Icons.toll_rounded),
  StreakGoalOption(30, '제대로', '금빛 턴테이블 스킨', Icons.workspace_premium_rounded),
];

class StreakGoalPicker extends StatelessWidget {
  final int? selected;
  final ValueChanged<int>? onPick;
  const StreakGoalPicker({super.key, this.selected, this.onPick});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Column(
      children: [
        for (final o in streakGoalOptions)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Pressable(
              onTap: () => onPick?.call(o.days),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                decoration: BoxDecoration(
                  color: selected == o.days ? t.marker : t.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: selected == o.days ? t.brandInk : Colors.transparent, width: 1.5),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 62,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('{0}일', [o.days]),
                            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: t.textPrimary),
                          ),
                          Text(tr(o.label), style: TextStyle(fontSize: 12.5, color: t.textTertiary)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _StreakDots(days: o.days),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Icon(o.rewardIcon, size: 15, color: t.gold.withValues(alpha: 0.5)),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  tr('달성하면 {0}', [tr(o.reward)]),
                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: t.textTertiary),
                                ),
                              ),
                              const SizedBox(width: 5),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(border: Border.all(color: t.stroke), borderRadius: BorderRadius.circular(5)),
                                child: Text(tr('예정'), style: TextStyle(fontSize: 10, color: t.textTertiary)),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Icon(selected == o.days ? Icons.check_circle_rounded : Icons.circle_outlined, size: 22, color: selected == o.days ? t.brandInk : t.stroke),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.tune_rounded, size: 15, color: t.textTertiary),
            const SizedBox(width: 6),
            Text(tr('목표는 마이페이지에서 언제든 바꿀 수 있어요'), style: TextStyle(fontSize: 12.5, color: t.textTertiary)),
          ],
        ),
      ],
    );
  }
}

/// Small row of dots, one per day (week rows squashed), to feel the length of the goal.
class _StreakDots extends StatelessWidget {
  final int days;
  const _StreakDots({required this.days});
  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final size = days <= 7 ? 9.0 : (days <= 14 ? 7.0 : 4.6);
    return Wrap(
      spacing: days <= 14 ? 4 : 2.2,
      runSpacing: 2.2,
      children: [
        for (var i = 0; i < days; i++)
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(shape: BoxShape.circle, color: i == 0 ? t.brand : t.surfaceRaised),
          ),
      ],
    );
  }
}

// ─────────────── Notification pre-prompt (step 10) ───────────────

/// Our own screen before the system permission popup: only "좋아요" triggers the real one,
/// so a "no" here doesn't burn Android 13+'s two-strikes limit.
class NotificationPrePrompt extends StatelessWidget {
  final String time;
  final String sampleLine;
  final VoidCallback? onYes, onLater, onTime;
  const NotificationPrePrompt({super.key, this.time = '저녁 9:00', required this.sampleLine, this.onYes, this.onLater, this.onTime});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 10),
        // A sample notification, as it would look on the lock screen.
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: t.surfaceRaised,
            borderRadius: BorderRadius.circular(18),
            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 24, offset: Offset(0, 10))],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: const Color(0xFF16171B), borderRadius: BorderRadius.circular(9)),
                child: const Padding(padding: EdgeInsets.all(5), child: VinylRecord()),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Vinylo',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.textPrimary),
                        ),
                        const Spacer(),
                        Text(tr('지금'), style: TextStyle(fontSize: 12, color: t.textTertiary)),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      tr('오늘의 한 줄 · 7일 연속까지 2일!'),
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: t.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(sampleLine, style: TextStyle(fontSize: 13, color: t.textSecondary)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Pressable(
          onTap: onTime,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(14)),
            child: Row(
              children: [
                Icon(Icons.schedule_rounded, size: 20, color: t.textSecondary),
                const SizedBox(width: 10),
                Text(tr('알림 시간'), style: TextStyle(fontSize: 15, color: t.textPrimary)),
                const Spacer(),
                Text(
                  tr(time),
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.brandInk),
                ),
                Icon(Icons.chevron_right_rounded, color: t.textTertiary),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(Icons.check_rounded, size: 16, color: t.textTertiary),
            const SizedBox(width: 6),
            Text(tr('하루 최대 1번, 연속 기록이 끊기기 전에만'), style: TextStyle(fontSize: 13, color: t.textTertiary)),
          ],
        ),
        const Spacer(),
        PrimaryButton('좋아요', onPressed: onYes ?? () {}),
        const SizedBox(height: 4),
        TextButton(
          onPressed: onLater ?? () {},
          child: Text(tr('나중에 할게요'), style: TextStyle(fontSize: 15, color: t.textTertiary)),
        ),
      ],
    );
  }
}

// ─────────────── Gemini key (#8, #97) ───────────────

/// A. Why a key: free, stays on this phone. "키 없이 쓰기" opens the on-device and (soon) Vinylo AI.
class KeyWhyView extends StatelessWidget {
  final bool expanded;
  final bool notifyRequested;

  /// Only if Jun picks the hybrid plan (first 3 songs on the team key): A opens after the trial.
  final bool trialEnded;
  final VoidCallback? onMakeKey, onToggle, onOnDevice, onNotify;
  const KeyWhyView({super.key, this.expanded = false, this.notifyRequested = false, this.trialEnded = false, this.onMakeKey, this.onToggle, this.onOnDevice, this.onNotify});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    Widget check(String s) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(color: t.marker, shape: BoxShape.circle),
            child: Icon(Icons.check_rounded, size: 15, color: t.brandInk),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              s,
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: t.textPrimary),
            ),
          ),
        ],
      ),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      children: [
        const _KeyHero(),
        const SizedBox(height: 22),
        Text(
          trialEnded ? tr('무료 체험 3곡을 다 들었어요') : tr('처음 한 번만 하면 돼요!'),
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: trialEnded ? t.gold : t.brandInk),
        ),
        const SizedBox(height: 6),
        Text(
          trialEnded ? tr('4곡째부터는\n내 Google AI 키로 계속해요') : tr('내 노래를 해석하려면\nGoogle AI 키가 필요해요'),
          style: TextStyle(fontSize: 24, height: 1.3, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: t.textPrimary),
        ),
        const SizedBox(height: 10),
        Text(tr('Vinylo는 Google AI로 가사를 해석해요. 내 Google 계정으로 무료 키를 만들면 바로 써요.'), style: TextStyle(fontSize: 14.5, height: 1.5, color: t.textSecondary)),
        const SizedBox(height: 18),
        check(tr('결제 수단을 등록하지 않으면 요금 0원')),
        check(tr('키는 이 폰에만 저장돼요')),
        check(tr('1분이면 끝나요')),
        const SizedBox(height: 16),
        PrimaryButton('키 만들러 가기 (1분)', icon: Icons.vpn_key_rounded, onPressed: onMakeKey ?? () {}),
        const SizedBox(height: 6),
        TextButton(
          onPressed: onToggle ?? () {},
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr('키 없이 쓰기'),
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: t.textSecondary),
              ),
              Icon(expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: t.textSecondary),
            ],
          ),
        ),
        if (expanded) ...[
          _NoKeyOption(icon: Icons.phone_android_rounded, title: tr('기기 안 AI로 해석'), body: tr('인터넷 없이 돼요. 처음에 Wi-Fi로 약 1GB를 받고, 해석이 느리고 해설은 짧아요.'), action: tr('받기'), onAction: onOnDevice),
          const SizedBox(height: 10),
          _NoKeyOption(
            icon: Icons.auto_awesome_rounded,
            title: tr('Vinylo AI'),
            badge: tr('곧 나와요'),
            body: tr('키 없이 LP 코인으로 바로 해석해요.'),
            action: notifyRequested ? tr('알림 신청됨') : tr('알림 받기'),
            done: notifyRequested,
            onAction: onNotify,
          ),
        ],
      ],
    );
  }
}

class _KeyHero extends StatelessWidget {
  const _KeyHero();
  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return SizedBox(
      height: 120,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(width: 92, height: 92, child: VinylRecord()),
          const SizedBox(width: 10),
          ...List.generate(
            3,
            (i) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: t.brand.withValues(alpha: 0.4 + i * 0.25),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: t.stroke),
            ),
            child: Icon(Icons.vpn_key_rounded, size: 34, color: t.brandInk),
          ),
        ],
      ),
    );
  }
}

class _NoKeyOption extends StatelessWidget {
  final IconData icon;
  final String title, body, action;
  final String? badge;
  final bool done;
  final VoidCallback? onAction;
  const _NoKeyOption({required this.icon, required this.title, required this.body, required this.action, this.badge, this.done = false, this.onAction});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(14)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 22, color: t.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.textPrimary),
                    ),
                    if (badge != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: t.gold.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(6)),
                        child: Text(
                          badge!,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: t.gold),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(body, style: TextStyle(fontSize: 12.5, height: 1.45, color: t.textSecondary)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          done
              ? Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    action,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: t.textTertiary),
                  ),
                )
              : OutlinedButton(
                  onPressed: onAction ?? () {},
                  style: OutlinedButton.styleFrom(
                    foregroundColor: t.brandInk,
                    side: BorderSide(color: t.brandInk),
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: Text(action, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                ),
        ],
      ),
    );
  }
}

/// B. Consent (#97): three required checks + "모두 동의". Under 18 → the key path closes.
class KeyConsentView extends StatelessWidget {
  final bool age18, dataUse, terms;
  final ValueChanged<int>? onToggle; // 0 age, 1 data, 2 terms, -1 all
  final ValueChanged<int>? onDetail; // 1 data, 2 terms
  final VoidCallback? onNext, onUnder18;
  const KeyConsentView({super.key, this.age18 = false, this.dataUse = false, this.terms = false, this.onToggle, this.onDetail, this.onNext, this.onUnder18});

  bool get all => age18 && dataUse && terms;

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    Widget row(int i, bool on, String text, {String? link}) => InkWell(
      onTap: () => onToggle?.call(i),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(on ? Icons.check_circle_rounded : Icons.check_circle_outline_rounded, size: 24, color: on ? t.brandInk : t.stroke),
            const SizedBox(width: 12),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: tr('(필수) '),
                      style: TextStyle(color: t.brandInk, fontWeight: FontWeight.w700),
                    ),
                    TextSpan(text: text),
                  ],
                ),
                style: TextStyle(fontSize: 14.5, height: 1.45, color: t.textPrimary),
              ),
            ),
            if (link != null)
              GestureDetector(
                onTap: () => onDetail?.call(i),
                child: Padding(
                  padding: const EdgeInsets.only(left: 8, top: 2),
                  child: Text(
                    link,
                    style: TextStyle(fontSize: 13, decoration: TextDecoration.underline, decorationColor: t.textTertiary, color: t.textTertiary),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('키를 만들기 전에\n확인해 주세요'),
            style: TextStyle(fontSize: 24, height: 1.3, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: t.textPrimary),
          ),
          const SizedBox(height: 8),
          Text(tr('Google 정책이라 Vinylo가 대신 동의할 수 없어요.'), style: TextStyle(fontSize: 14, color: t.textSecondary)),
          const SizedBox(height: 22),
          Material(
            color: t.surface,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => onToggle?.call(-1),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(all ? Icons.check_circle_rounded : Icons.check_circle_outline_rounded, size: 26, color: all ? t.brandInk : t.stroke),
                    const SizedBox(width: 12),
                    Text(
                      tr('모두 동의해요'),
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: t.textPrimary),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              children: [
                row(0, age18, tr('만 18세 이상이에요 (Google 정책)')),
                row(1, dataUse, tr('가사가 Google로 전송되고, 무료 키 데이터는 Google 개선에 쓰일 수 있어요'), link: tr('자세히')),
                row(2, terms, tr('Google Gemini API 약관에 동의해요'), link: tr('보기')),
              ],
            ),
          ),
          const Spacer(),
          Center(
            child: TextButton(
              onPressed: onUnder18 ?? () {},
              child: Text(
                tr('18세 미만이에요'),
                style: TextStyle(fontSize: 13.5, color: t.textTertiary, decoration: TextDecoration.underline, decorationColor: t.textTertiary),
              ),
            ),
          ),
          PrimaryButton('다음', onPressed: all ? (onNext ?? () {}) : null),
        ],
      ),
    );
  }
}

/// C. Three-cut guide to aistudio.google.com/apikey.
class KeyGuideSteps extends StatelessWidget {
  final VoidCallback? onOpen;
  const KeyGuideSteps({super.key, this.onOpen});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('3단계면 끝나요'),
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: t.textPrimary),
          ),
          const SizedBox(height: 8),
          Text(tr('Google AI Studio에서 키를 복사해서 돌아오면 돼요.'), style: TextStyle(fontSize: 14, color: t.textSecondary)),
          const SizedBox(height: 20),
          _GuideStep(n: 1, title: tr('Google 계정으로 로그인'), art: const _MiniBrowser(kind: 0)),
          _GuideStep(n: 2, title: tr("'API 키 만들기' 누르기"), art: const _MiniBrowser(kind: 1)),
          _GuideStep(n: 3, title: tr('복사 아이콘 누르고 Vinylo로 돌아오기'), art: const _MiniBrowser(kind: 2), last: true),
          const Spacer(),
          PrimaryButton('Google AI Studio 열기', icon: Icons.open_in_new_rounded, onPressed: onOpen ?? () {}),
          const SizedBox(height: 8),
          Center(
            child: Text('aistudio.google.com/apikey', style: TextStyle(fontSize: 12, color: t.textTertiary)),
          ),
        ],
      ),
    );
  }
}

class _GuideStep extends StatelessWidget {
  final int n;
  final String title;
  final Widget art;
  final bool last;
  const _GuideStep({required this.n, required this.title, required this.art, this.last = false});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: t.brand),
                child: Text(
                  '$n',
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF16171B)),
                ),
              ),
              if (!last)
                Expanded(
                  child: Container(width: 2, margin: const EdgeInsets.symmetric(vertical: 4), color: t.surfaceRaised),
                ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      title,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.textPrimary),
                    ),
                  ),
                  const SizedBox(height: 8),
                  art,
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A tiny, generic browser card (no Google artwork): 0 sign-in, 1 create button, 2 key + copy.
class _MiniBrowser extends StatelessWidget {
  final int kind;
  const _MiniBrowser({required this.kind});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final paper = t.isDark ? const Color(0xFF24272E) : const Color(0xFFF4F5F7);
    final line = t.isDark ? const Color(0xFF3A3E47) : const Color(0xFFDDE0E5);
    Widget bar(double w) => Container(
      width: w,
      height: 7,
      decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(4)),
    );
    final body = switch (kind) {
      0 => Row(
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(shape: BoxShape.circle, color: line),
            child: Icon(Icons.person_rounded, size: 15, color: t.textTertiary),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [bar(90), const SizedBox(height: 5), bar(60)]),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: const Color(0xFF1A73E8), borderRadius: BorderRadius.circular(6)),
            child: Text(
              tr('로그인'),
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
            ),
          ),
        ],
      ),
      1 => Row(
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [bar(70), const SizedBox(height: 5), bar(110)]),
          const Spacer(),
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: const Color(0xFF1A73E8), borderRadius: BorderRadius.circular(6)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.vpn_key_rounded, size: 12, color: Colors.white),
                    const SizedBox(width: 4),
                    Text(
                      tr('API 키 만들기'),
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
                    ),
                  ],
                ),
              ),
              Positioned(right: -6, bottom: -12, child: Icon(Icons.touch_app_rounded, size: 22, color: t.brand)),
            ],
          ),
        ],
      ),
      _ => Row(
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: t.isDark ? const Color(0xFF1B1D22) : Colors.white,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: line),
              ),
              child: Text('AIzaSy············a1F', style: TextStyle(fontSize: 11.5, color: t.textSecondary)),
            ),
          ),
          const SizedBox(width: 8),
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(color: line, borderRadius: BorderRadius.circular(6)),
                child: Icon(Icons.content_copy_rounded, size: 14, color: t.textPrimary),
              ),
              Positioned(right: -8, bottom: -12, child: Icon(Icons.touch_app_rounded, size: 22, color: t.brand)),
            ],
          ),
        ],
      ),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 12, 12),
      decoration: BoxDecoration(color: paper, borderRadius: BorderRadius.circular(10)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (final c in [const Color(0xFFFF5F57), const Color(0xFFFEBC2E), const Color(0xFF28C840)])
                Container(
                  width: 6,
                  height: 6,
                  margin: const EdgeInsets.only(right: 4),
                  decoration: BoxDecoration(shape: BoxShape.circle, color: c.withValues(alpha: 0.8)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          body,
        ],
      ),
    );
  }
}

/// D. Back from the browser: the key field, and a card when the clipboard holds 'AIza…' (39 chars).
class KeyEntryView extends StatelessWidget {
  final String? clipboardKey; // masked, e.g. AIza••••a1F; null = nothing found
  final String? value;
  final VoidCallback? onPaste, onConnect, onGuide;
  const KeyEntryView({super.key, this.clipboardKey, this.value, this.onPaste, this.onConnect, this.onGuide});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('복사한 키를 붙여넣어 주세요'),
            style: TextStyle(fontSize: 24, height: 1.3, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: t.textPrimary),
          ),
          const SizedBox(height: 8),
          Text(tr("'AIza'로 시작하는 39자예요."), style: TextStyle(fontSize: 14, color: t.textSecondary)),
          const SizedBox(height: 22),
          if (clipboardKey != null) ...[
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              decoration: BoxDecoration(
                color: t.marker,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: t.brandInk.withValues(alpha: 0.6)),
              ),
              child: Row(
                children: [
                  Icon(Icons.content_paste_rounded, size: 22, color: t.brandInk),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('복사한 키를 찾았어요'),
                          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: t.textPrimary),
                        ),
                        const SizedBox(height: 2),
                        Text(clipboardKey!, style: TextStyle(fontSize: 13, color: t.textSecondary)),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: onPaste ?? () {},
                    style: FilledButton.styleFrom(
                      backgroundColor: t.brand,
                      foregroundColor: const Color(0xFF16171B),
                      minimumSize: const Size(0, 38),
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: Text(tr('붙여넣기'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],
          Container(
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: t.stroke),
            ),
            child: Row(
              children: [
                Icon(Icons.vpn_key_outlined, size: 20, color: t.textTertiary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(value ?? 'AIza...', style: TextStyle(fontSize: 15, color: value == null ? t.textTertiary : t.textPrimary)),
                ),
                Icon(Icons.content_paste_go_rounded, size: 20, color: t.textSecondary),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(Icons.lock_outline_rounded, size: 15, color: t.textTertiary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(tr('키는 이 폰의 보안 저장소에만 저장되고 Vinylo 서버로 보내지 않아요'), style: TextStyle(fontSize: 12.5, color: t.textTertiary)),
              ),
            ],
          ),
          const Spacer(),
          Center(
            child: TextButton(
              onPressed: onGuide ?? () {},
              child: Text(tr('키 만드는 법 다시 보기'), style: TextStyle(fontSize: 13.5, color: t.textTertiary)),
            ),
          ),
          PrimaryButton('연결하기', onPressed: value == null ? null : (onConnect ?? () {})),
        ],
      ),
    );
  }
}

enum KeyResult { ok, format, invalid, region, network }

/// E. Result of the free model-list check: success, or one of four distinct failures.
class KeyResultView extends StatelessWidget {
  final KeyResult result;
  final String model;
  final String? songTitle; // the song the user was adding, to return to (F)
  final VoidCallback? onPrimary, onSecondary;
  const KeyResultView({super.key, required this.result, this.model = 'gemini-3.5-flash-lite', this.songTitle, this.onPrimary, this.onSecondary});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final ok = result == KeyResult.ok;
    final danger = t.isDark ? const Color(0xFFFF8A80) : const Color(0xFFE03131);
    final (IconData icon, String title, String body, String primary, String? secondary) = switch (result) {
      KeyResult.ok => (Icons.check_rounded, tr('연결됐어요'), tr('이제 어떤 노래든 해석할 수 있어요.'), songTitle == null ? tr('시작하기') : tr("'{0}' 이어서 추가하기", [songTitle!]), null),
      KeyResult.format => (Icons.text_fields_rounded, tr('키 모양이 달라요'), tr("'AIza'로 시작하는 39자인지 확인해 주세요. 앞뒤 공백이나 일부만 복사된 경우가 많아요."), tr('다시 붙여넣기'), tr('키 만드는 법 다시 보기')),
      KeyResult.invalid => (Icons.key_off_rounded, tr('사용할 수 없는 키예요'), tr('지웠거나 잘못 복사된 키 같아요. AI Studio에서 새 키를 만들어 복사해 주세요.'), tr('AI Studio 열기'), tr('다시 붙여넣기')),
      KeyResult.region => (Icons.public_off_rounded, tr('이 지역에선 무료 키를 못 써요'), tr('Google이 Gemini API를 아직 열지 않은 지역이에요. 기기 안 AI로 해석할 수 있어요.'), tr('기기 안 AI로 쓰기'), tr('다른 키 넣기')),
      KeyResult.network => (Icons.wifi_off_rounded, tr('인터넷 연결을 확인해 주세요'), tr('키는 저장해 뒀어요. 연결되면 바로 확인할게요.'), tr('다시 시도'), null),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
      child: Column(
        children: [
          const Spacer(flex: 2),
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(shape: BoxShape.circle, color: ok ? t.brand : danger.withValues(alpha: 0.14)),
            child: Icon(icon, size: 44, color: ok ? const Color(0xFF16171B) : danger),
          ),
          const SizedBox(height: 22),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: t.textPrimary),
          ),
          const SizedBox(height: 10),
          Text(
            body,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14.5, height: 1.5, color: t.textSecondary),
          ),
          if (ok) ...[
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(99)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.memory_rounded, size: 16, color: t.textSecondary),
                  const SizedBox(width: 6),
                  Text(
                    tr('사용할 모델 · {0}', [model]),
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(tr('키 ···a1F · 마이페이지 > 번역 엔진에서 바꿀 수 있어요'), style: TextStyle(fontSize: 12, color: t.textTertiary)),
          ],
          const Spacer(flex: 3),
          PrimaryButton(primary, onPressed: onPrimary ?? () {}),
          if (secondary != null) ...[
            const SizedBox(height: 4),
            TextButton(
              onPressed: onSecondary ?? () {},
              child: Text(secondary, style: TextStyle(fontSize: 14.5, color: t.textTertiary)),
            ),
          ],
        ],
      ),
    );
  }
}

/// Header for the key flow (A–E): no progress dots, just back and "나중에".
class KeyFlowScaffold extends StatelessWidget {
  final int step; // 0..4 → small "1/4" style progress
  final Widget child;
  const KeyFlowScaffold({super.key, required this.step, required this.child});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          OnboardingHeader(step: step + 1, total: 5, onBack: step == 0 ? null : () {}, onSkip: () {}),
          Expanded(child: child),
        ],
      ),
    ),
  );
}

/// Under 18: no key path (Google policy). On-device now, Vinylo AI later (fake door).
class Under18View extends StatelessWidget {
  final bool notifyRequested;
  final VoidCallback? onOnDevice, onNotify;
  const Under18View({super.key, this.notifyRequested = false, this.onOnDevice, this.onNotify});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return ListView(padding: const EdgeInsets.fromLTRB(24, 12, 24, 24), children: [
      Text(tr('키 없이도 쓸 수 있어요'), style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: t.textPrimary)),
      const SizedBox(height: 8),
      Text(tr('Google AI 키는 만 18세부터 만들 수 있어요. 대신 이렇게 써요.'), style: TextStyle(fontSize: 14.5, height: 1.5, color: t.textSecondary)),
      const SizedBox(height: 22),
      _NoKeyOption(icon: Icons.phone_android_rounded, title: tr('기기 안 AI로 해석'), body: tr('인터넷 없이 돼요. 처음에 Wi-Fi로 약 1GB를 받고, 해석이 느리고 해설은 짧아요.'), action: tr('받기'), onAction: onOnDevice),
      const SizedBox(height: 10),
      _NoKeyOption(
        icon: Icons.auto_awesome_rounded,
        title: tr('Vinylo AI'),
        badge: tr('곧 나와요'),
        body: tr('키 없이 LP 코인으로 바로 해석해요.'),
        action: notifyRequested ? tr('알림 신청됨') : tr('알림 받기'),
        done: notifyRequested,
        onAction: onNotify,
      ),
    ]);
  }
}
