import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../../core/demo_song.dart';
import '../../core/wallet.dart';
import '../coin_sheet.dart' show LpCoin;
import '../components.dart';
import '../covers.dart';
import '../phrase/phrase_share_card.dart' show seedTone;

// Onboarding (QA #95, #97, #8). Value first: questions, demo song, first conquered song, streak
// goal, reminder, home. Widgets without the model; onboarding.dart and key_flow.dart wire them.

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
            tooltip: onBack == null ? null : tr('뒤로'),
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
            width: 84,
            child: onSkip == null
                ? null
                : TextButton(
                    onPressed: onSkip,
                    child: Text(
                      tr('건너뛰기'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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

  /// The answers scroll by themselves (a grid).
  final bool ownScroll;
  final VoidCallback? onBack, onSkip;
  const OnboardingQuestion({super.key, required this.step, required this.total, required this.title, this.subtitle, required this.child, this.footer, this.ownScroll = false, this.onBack, this.onSkip});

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
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    keepWords(title),
                    style: TextStyle(fontSize: 25, height: 1.3, fontWeight: FontWeight.w800, letterSpacing: 0, color: t.textPrimary),
                  ),
                  if (subtitle != null) ...[const SizedBox(height: 8), Text(keepWords(subtitle!), style: TextStyle(letterSpacing: 0, fontSize: 14.5, height: 1.45, color: t.textSecondary))],
                ],
              ),
            ),
            const SizedBox(height: 24),
            Expanded(
              child: ownScroll
                  ? Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: child)
                  : SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 12), child: child),
            ),
            if (footer != null) Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 12), child: footer),
          ],
        ),
      ),
    );
  }
}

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
      child: Semantics(
        button: true,
        selected: selected,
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

class ArtistPick {
  final String name;

  /// A cover of one of their songs (online); their initials otherwise.
  final String? art;
  const ArtistPick(this.name, {this.art});
}

/// Round artist photos, 3 per row. Picked ones get a brand ring and a check.
class ArtistGrid extends StatelessWidget {
  final List<ArtistPick> artists;
  final Set<String> picked;
  final ValueChanged<String>? onToggle;
  const ArtistGrid({super.key, required this.artists, required this.picked, this.onToggle});

  static Widget _photo(ArtistPick a) {
    final initials = ColoredBox(
      color: seedTone(a.name),
      child: Center(
        child: Text(
          a.name.characters.first.toUpperCase(),
          style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, color: Colors.white),
        ),
      ),
    );
    final art = a.art;
    if (art == null) return initials;
    return Image.network(art, fit: BoxFit.cover, errorBuilder: (_, _, _) => initials, frameBuilder: (_, child, frame, sync) => sync || frame != null ? child : initials);
  }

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
          Semantics(
            button: true,
            selected: picked.contains(a.name),
            child: Pressable(
            onTap: () => onToggle?.call(a.name),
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
                              border: Border.all(color: picked.contains(a.name) ? t.brand : Colors.transparent, width: 2.5),
                            ),
                            child: ClipOval(child: _photo(a)),
                          ),
                        ),
                        if (picked.contains(a.name))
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
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: picked.contains(a.name) ? t.textPrimary : t.textSecondary),
                ),
              ],
            ),
            ),
          ),
      ],
    );
  }
}

/// "다음" once one is picked.
class PickCountButton extends StatelessWidget {
  final int count;
  final int need;
  final VoidCallback? onNext;
  const PickCountButton({super.key, required this.count, this.need = 1, this.onNext});

  @override
  Widget build(BuildContext context) => PrimaryButton(count >= need ? tr('다음 ({0}명 선택)', [count]) : tr('한 명 이상 골라주세요'), onPressed: count >= need ? onNext : null);
}

/// Search above the artist grid; a name that is not in it can be added.
class ArtistSearchField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  const ArtistSearchField({super.key, required this.controller, this.onChanged});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.done,
        style: TextStyle(fontSize: 15, color: t.textPrimary),
        decoration: InputDecoration(
          hintText: tr('가수 이름 검색'),
          hintStyle: TextStyle(color: t.textTertiary),
          prefixIcon: Icon(Icons.search_rounded, size: 20, color: t.textTertiary),
          filled: true,
          fillColor: t.surface,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 13),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        ),
      ),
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
                  Text(tr(labels[i - 1]), textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: selected == i ? t.textPrimary : t.textSecondary)),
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

/// The bundled demo song's lyrics (assets/onboarding/), one line spotlit with a coach mark.
/// Works offline: no AI call. Other lines dim so the eye goes to the line to tap.
class DemoLyricsView extends StatelessWidget {
  final String title, artist;
  final List<DemoLine> lines;
  final int spotlight;

  /// What the bubble under the spotlit line says; without it every line is bright.
  final String? coach;
  final bool showReading;
  final ValueChanged<int>? onTapLine;
  const DemoLyricsView({super.key, required this.title, required this.artist, required this.lines, required this.spotlight, this.coach, this.showReading = false, this.onTapLine});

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
          Flexible(child: Text(tr('체험은 음원 없이 가사만으로 해요'), style: TextStyle(fontSize: 12, color: t.textTertiary))),
        ]),
        const SizedBox(height: 16),
        for (final (i, l) in lines.indexed) ...[
          AnimatedOpacity(
            duration: const Duration(milliseconds: 200),
            opacity: coach == null || i == spotlight ? 1 : 0.32,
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
                      l.text,
                      style: TextStyle(fontSize: 17, height: 1.35, fontWeight: FontWeight.w700, color: t.textPrimary),
                    ),
                    if (showReading) Text(l.reading, style: TextStyle(fontSize: 12.5, color: t.textTertiary)),
                    const SizedBox(height: 3),
                    Text(l.translation, style: TextStyle(fontSize: 14, height: 1.4, color: t.textSecondary)),
                  ],
                ),
              ),
            ),
          ),
          if (i == spotlight && coach != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: _IntoView(child: CoachBubble(tr(coach!))),
            ),
        ],
      ],
    );
  }
}

/// Scrolls itself on screen when it first shows: on a small phone the line to tap is below the fold.
class _IntoView extends StatefulWidget {
  final Widget child;
  const _IntoView({required this.child});

  @override
  State<_IntoView> createState() => _IntoViewState();
}

class _IntoViewState extends State<_IntoView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Scrollable.ensureVisible(context, duration: const Duration(milliseconds: 400), curve: Curves.easeOut, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// A hint under what it points at.
class CoachBubble extends StatelessWidget {
  final String text;
  const CoachBubble(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.touch_app_rounded, size: 16, color: t.onAccent),
          const SizedBox(width: 6),
          Flexible(child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.onAccent))),
        ]),
      ),
    );
  }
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
    return SafeArea(
      top: false,
      child: SingleChildScrollView(child: Container(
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
                      line.text,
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
                    constraints: const BoxConstraints(minWidth: 52),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(6)),
                    child: Text(
                      n.label,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: t.textSecondary),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(keepWords(n.body), style: TextStyle(letterSpacing: 0, fontSize: 14, height: 1.5, color: t.textPrimary)),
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
    )));
  }
}

class _PulseStar extends StatelessWidget {
  final bool saved;
  final VoidCallback? onTap;
  const _PulseStar({required this.saved, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Semantics(
      button: true,
      selected: saved,
      label: tr('저장'),
      child: GestureDetector(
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
      decoration: BoxDecoration(color: t.accent, borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.north_east_rounded, size: 15, color: t.onAccent),
          const SizedBox(width: 6),
          Flexible(child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.onAccent))),
        ],
      ),
    );
  }
}

/// 7, 14 or 30 days in a row, with the LPs each one really gives. It can be changed at any time.
class StreakGoalPicker extends StatelessWidget {
  final int? selected;
  final ValueChanged<int>? onPick;
  const StreakGoalPicker({super.key, this.selected, this.onPick});

  static String _label(int days) => switch (days) {
        7 => '가볍게',
        14 => '꾸준히',
        _ => '제대로',
      };

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Column(
      children: [
        for (final days in Wallet.goals)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Pressable(
              onTap: () => onPick?.call(days),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                decoration: BoxDecoration(
                  color: selected == days ? t.marker : t.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: selected == days ? t.brandInk : Colors.transparent, width: 1.5),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 62,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tr('{0}일', [days]),
                            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: t.textPrimary),
                          ),
                          Text(tr(_label(days)), style: TextStyle(fontSize: 12.5, color: t.textTertiary)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _StreakDots(days: days),
                          if (Wallet.streakRewardsOn) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              const LpCoin(size: 16),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  tr('달성하면 LP {0}개', [Wallet.streakRewardTable[days] ?? 0]),
                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: t.textSecondary),
                                ),
                              ),
                            ],
                          ),
                          ],
                        ],
                      ),
                    ),
                    Icon(selected == days ? Icons.check_circle_rounded : Icons.circle_outlined, size: 22, color: selected == days ? t.brandInk : t.stroke),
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
            Flexible(child: Text(tr('목표는 언제든 바꿀 수 있어요'), style: TextStyle(fontSize: 12.5, color: t.textTertiary))),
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

/// Shown before the system's own question, which only "좋아요" opens: a "no" there can't be asked again.
class NotificationPrePrompt extends StatelessWidget {
  final String time;
  final VoidCallback? onTime;
  const NotificationPrePrompt({super.key, required this.time, this.onTime});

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
                child: const Padding(padding: EdgeInsets.all(5), child: Image(image: AssetImage('assets/brand/vinylo_logo.png'))),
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
                      tr('오늘의 노래 공부'),
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: t.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(tr('좋아하는 노래 한 줄, 퀴즈 한 단계만 해볼까요?'), style: TextStyle(fontSize: 13, color: t.textSecondary)),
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
                Expanded(child: Text(tr('알림 시간'), style: TextStyle(fontSize: 15, color: t.textPrimary))),
                Text(
                  time,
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
            Flexible(child: Text(tr('하루에 한 번만, 그날 공부했으면 안 보내요'), style: TextStyle(fontSize: 13, color: t.textTertiary))),
          ],
        ),
      ],
    );
  }
}

/// A. Why a key: free, stays on this phone. "키 없이 쓰기" opens the on-device and (soon) Vinylo AI.
class KeyWhyView extends StatelessWidget {
  final bool expanded;
  final bool notifyRequested;

  /// The on-device model can run here.
  final bool onDevice;
  final VoidCallback? onMakeKey, onHaveKey, onToggle, onOnDevice, onNotify, onSaveOnly;
  const KeyWhyView({super.key, this.expanded = false, this.notifyRequested = false, this.onDevice = true, this.onMakeKey, this.onHaveKey, this.onToggle, this.onOnDevice, this.onNotify, this.onSaveOnly});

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
          tr('처음 한 번만 하면 돼요!'),
          style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: t.brandInk),
        ),
        const SizedBox(height: 6),
        Text(
          tr('내 노래를 해석하려면\nGoogle AI 키가 필요해요'),
          style: TextStyle(fontSize: 24, height: 1.3, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: t.textPrimary),
        ),
        const SizedBox(height: 10),
        Text(keepWords(tr('Vinylo는 Google AI로 가사를 해석해요. 내 Google 계정으로 무료 키를 만들면 바로 써요.')), style: TextStyle(letterSpacing: 0, fontSize: 14.5, height: 1.5, color: t.textSecondary)),
        const SizedBox(height: 18),
        check(tr('결제 수단을 등록하지 않으면 요금 0원')),
        check(tr('키는 이 폰에만 저장돼요')),
        const SizedBox(height: 16),
        PrimaryButton(tr('무료 키 만들기'), icon: Icons.vpn_key_rounded, onPressed: onMakeKey ?? () {}),
        const SizedBox(height: 6),
        TextButton(
          onPressed: onHaveKey,
          child: Text(tr('이미 키가 있어요'), style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: t.textSecondary)),
        ),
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
          ...noKeyOptions(onDevice: onDevice, notifyRequested: notifyRequested, onOnDevice: onOnDevice, onNotify: onNotify),
          if (onSaveOnly != null)
            TextButton(
              onPressed: onSaveOnly,
              child: Text(tr('지금은 저장만 하기'), style: TextStyle(fontSize: 14, color: t.textTertiary)),
            ),
        ],
      ],
    );
  }
}

/// Ways to go on without a key: the on-device model now, Vinylo AI later (a fake door).
List<Widget> noKeyOptions({required bool onDevice, required bool notifyRequested, VoidCallback? onOnDevice, VoidCallback? onNotify}) => [
  if (onDevice) ...[
    _NoKeyOption(icon: Icons.phone_android_rounded, title: tr('기기 안 AI로 해석'), body: tr('인터넷 없이 돼요. 처음에 약 1GB를 받아서 Wi-Fi를 권해요. 느리고 덜 정확할 수 있어요.'), action: tr('받기'), onAction: onOnDevice),
    const SizedBox(height: 10),
  ],
  _NoKeyOption(
    icon: Icons.auto_awesome_rounded,
    title: 'Vinylo AI',
    badge: tr('준비 중'),
    body: tr('키 없이 바로 해석하는 방법을 준비하고 있어요.'),
    action: notifyRequested ? tr('알림 신청됨') : tr('알림 받기'),
    done: notifyRequested,
    onAction: onNotify,
  ),
];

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
                    Flexible(child: Text(title, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.textPrimary))),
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
                Text(keepWords(body), style: TextStyle(letterSpacing: 0, fontSize: 12.5, height: 1.45, color: t.textSecondary)),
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
                    TextSpan(text: keepWords(text)),
                  ],
                ),
                style: TextStyle(letterSpacing: 0, fontSize: 14.5, height: 1.45, color: t.textPrimary),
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
      child: Column(children: [
        Expanded(child: SingleChildScrollView(child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('키를 만들기 전에\n확인해 주세요'),
            style: TextStyle(fontSize: 24, height: 1.3, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: t.textPrimary),
          ),
          const SizedBox(height: 8),
          Text(keepWords(tr('Google 정책이라 Vinylo가 대신 동의할 수 없어요.')), style: TextStyle(letterSpacing: 0, fontSize: 14, color: t.textSecondary)),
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
        ]))),
          Center(
            child: TextButton(
              onPressed: onUnder18 ?? () {},
              child: Text(
                tr('18세 미만이에요'),
                style: TextStyle(fontSize: 13.5, color: t.textTertiary, decoration: TextDecoration.underline, decorationColor: t.textTertiary),
              ),
            ),
          ),
          PrimaryButton(tr('다음'), onPressed: all ? onNext : null),
        ],
      ),
    );
  }
}

enum KeyResult { ok, format, invalid, region, network, busy }

/// E. Result of the free model-list check: success, or one of four distinct failures.
class KeyResultView extends StatelessWidget {
  final KeyResult result;
  final String? model;

  /// The user was adding a song and goes back to it.
  final bool adding;
  final VoidCallback? onPrimary, onSecondary;
  const KeyResultView({super.key, required this.result, this.model, this.adding = false, this.onPrimary, this.onSecondary});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final ok = result == KeyResult.ok;
    final danger = t.isDark ? const Color(0xFFFF8A80) : const Color(0xFFE03131);
    final (IconData icon, String title, String body, String primary, String? secondary) = switch (result) {
      KeyResult.ok => (Icons.check_rounded, tr('연결됐어요'), tr('이제 어떤 노래든 해석할 수 있어요.'), !adding ? tr('시작하기') : tr('노래 이어서 추가하기'), null),
      KeyResult.format => (Icons.text_fields_rounded, tr('키 모양이 달라요'), tr('키의 일부만 복사됐거나 다른 글이 섞인 것 같아요. 키 전체를 다시 복사해 주세요.'), tr('다시 붙여넣기'), tr('키 만드는 법 다시 보기')),
      KeyResult.invalid => (Icons.key_off_rounded, tr('사용할 수 없는 키예요'), tr('지웠거나 잘못 복사된 키 같아요. AI Studio에서 새 키를 만들어 복사해 주세요.'), tr('AI Studio 열기'), tr('다시 붙여넣기')),
      KeyResult.region => (Icons.public_off_rounded, tr('이 지역에선 무료 키를 못 써요'), tr('Google이 Gemini API를 아직 열지 않은 지역이에요. 기기 안 AI로 해석할 수 있어요.'), tr('기기 안 AI로 쓰기'), tr('다른 키 넣기')),
      KeyResult.network => (Icons.wifi_off_rounded, tr('인터넷 연결을 확인해 주세요'), tr('넣은 키는 그대로 있어요. 연결되면 다시 시도해 주세요.'), tr('다시 시도'), null),
      KeyResult.busy => (Icons.hourglass_empty_rounded, tr('지금은 확인하지 못했어요'), tr('Google 서버가 잠시 붐비는 것 같아요. 조금 뒤에 다시 시도해 주세요.'), tr('다시 시도'), null),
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
            keepWords(body),
            textAlign: TextAlign.center,
            style: TextStyle(letterSpacing: 0, fontSize: 14.5, height: 1.5, color: t.textSecondary),
          ),
          if (ok && model != null) ...[
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(99)),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.memory_rounded, size: 16, color: t.textSecondary),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      tr('사용할 모델 · {0}', [model!]),
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: t.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(tr('마이페이지의 설정에서 바꿀 수 있어요'), style: TextStyle(fontSize: 12, color: t.textTertiary)),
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

/// Under 18: no key path (Google policy). On-device now, Vinylo AI later (fake door).
class Under18View extends StatelessWidget {
  final bool onDevice, notifyRequested;
  final VoidCallback? onOnDevice, onNotify;
  const Under18View({super.key, this.onDevice = true, this.notifyRequested = false, this.onOnDevice, this.onNotify});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return ListView(padding: const EdgeInsets.fromLTRB(24, 12, 24, 24), children: [
      Text(tr('키 없이도 쓸 수 있어요'), style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: t.textPrimary)),
      const SizedBox(height: 8),
      Text(keepWords(tr('Google AI 키는 만 18세부터 만들 수 있어요. 대신 이렇게 써요.')), style: TextStyle(letterSpacing: 0, fontSize: 14.5, height: 1.5, color: t.textSecondary)),
      const SizedBox(height: 22),
      ...noKeyOptions(onDevice: onDevice, notifyRequested: notifyRequested, onOnDevice: onOnDevice, onNotify: onNotify),
    ]);
  }
}
