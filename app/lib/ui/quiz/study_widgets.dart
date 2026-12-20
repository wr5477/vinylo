import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/theme.dart';
import '../components.dart';
import '../covers.dart';

// "진짜 공부가 되도록" (factory stage 4, QA #139): the 3 quiz stages each cover a part of the
// lyrics and start with a few study cards. DESIGN ONLY for now (coding on hold until the AI
// engine decision): the cards are chosen without AI (saved lines → cached details → rare words).

class StudyStage {
  final int level; // 1..3
  final String name; // 익히기 · 채우기 · 외우기
  final String range; // "앞 절반 · 1~12줄"
  final double from, to; // part of the song, 0..1
  final int cards;
  final int questions;
  final bool done;
  final bool locked;
  const StudyStage({required this.level, required this.name, required this.range, required this.from, required this.to, required this.cards, required this.questions, this.done = false, this.locked = false});
}

/// The song's quiz page: three stages as a vertical path, each with a lyrics-range bar.
class StudyStagePath extends StatelessWidget {
  final List<StudyStage> stages;
  final ValueChanged<int>? onStart;
  const StudyStagePath({super.key, required this.stages, this.onStart});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final current = stages.indexWhere((s) => !s.done && !s.locked);
    return Column(children: [
      for (final (i, s) in stages.indexed)
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              width: 40,
              child: Column(children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: s.done ? t.brand : (i == current ? t.marker : t.surface),
                    border: i == current ? Border.all(color: t.brandInk, width: 2) : null,
                  ),
                  child: s.done
                      ? const Icon(Icons.check_rounded, size: 20, color: Color(0xFF16171B))
                      : s.locked
                          ? Icon(Icons.lock_rounded, size: 16, color: t.textTertiary)
                          : Text('${s.level}', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: t.brandInk)),
                ),
                if (i < stages.length - 1) Expanded(child: Container(width: 2, margin: const EdgeInsets.symmetric(vertical: 4), color: s.done ? t.brand : t.surfaceRaised)),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Opacity(
                  opacity: s.locked ? 0.5 : 1,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    decoration: BoxDecoration(
                      color: i == current ? t.marker : t.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: i == current ? t.brandInk.withValues(alpha: 0.6) : Colors.transparent),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Text(tr('{0}단계 · {1}', [s.level, tr(s.name)]), style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: t.textPrimary)),
                        const Spacer(),
                        if (s.done) Text(tr('완료'), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: t.brandInk)),
                      ]),
                      const SizedBox(height: 4),
                      Text(tr(s.range), style: TextStyle(fontSize: 12.5, color: t.textSecondary)),
                      const SizedBox(height: 10),
                      _RangeBar(from: s.from, to: s.to, on: !s.locked),
                      const SizedBox(height: 10),
                      Row(children: [
                        Icon(Icons.style_outlined, size: 15, color: t.textTertiary),
                        const SizedBox(width: 4),
                        Text(tr('공부 카드 {0}장', [s.cards]), style: TextStyle(fontSize: 12.5, color: t.textTertiary)),
                        const SizedBox(width: 12),
                        Icon(Icons.quiz_outlined, size: 15, color: t.textTertiary),
                        const SizedBox(width: 4),
                        Text(tr('문제 {0}개', [s.questions]), style: TextStyle(fontSize: 12.5, color: t.textTertiary)),
                      ]),
                      if (i == current) ...[
                        const SizedBox(height: 14),
                        PrimaryButton('시작하기', onPressed: () => onStart?.call(s.level)),
                      ],
                    ]),
                  ),
                ),
              ),
            ),
          ]),
        ),
    ]);
  }
}

/// A thin bar for the whole song with the stage's part filled, chorus ticks as markers.
class _RangeBar extends StatelessWidget {
  final double from, to;
  final bool on;
  const _RangeBar({required this.from, required this.to, required this.on});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    // Flex segments (no LayoutBuilder: the stage path measures intrinsic height).
    final a = (from * 100).round(), b = ((to - from) * 100).round(), c = 100 - a - b;
    return Container(
      height: 8,
      decoration: BoxDecoration(color: t.surfaceRaised, borderRadius: BorderRadius.circular(99)),
      child: Row(children: [
        if (a > 0) Spacer(flex: a),
        Expanded(flex: b, child: Container(decoration: BoxDecoration(color: on ? t.brand : t.stroke, borderRadius: BorderRadius.circular(99)))),
        if (c > 0) Spacer(flex: c),
      ]),
    );
  }
}

enum StudyCardSource { saved, detail, word, review }

/// One study card before the questions. Big expression, its meaning, the song line with the
/// expression marked, and where the card came from (내가 저장 / 해설 / 단어 / 복습).
class StudyCard extends StatelessWidget {
  final String expression;
  final String meaning;
  final String line;
  final String lineTranslation;
  final String? note;
  final StudyCardSource source;
  final String songTitle;
  final String? reading; // romanization for Korean expressions (K-pop learners)
  final bool saved;
  final VoidCallback? onSave;
  const StudyCard({super.key, required this.expression, required this.meaning, required this.line, required this.lineTranslation, this.note, required this.source, required this.songTitle, this.reading, this.saved = false, this.onSave});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final (IconData icon, String label, Color color) = switch (source) {
      StudyCardSource.saved => (Icons.star_rounded, tr('내가 저장한 문장'), t.gold),
      StudyCardSource.detail => (Icons.lightbulb_outline_rounded, tr('세부 해설에서'), t.brandInk),
      StudyCardSource.word => (Icons.translate_rounded, tr('낯선 단어'), t.brandInk),
      StudyCardSource.review => (Icons.replay_rounded, tr('지난 단계에서 틀렸어요'), const Color(0xFFFF8A3D)),
    };
    final start = line.toLowerCase().indexOf(expression.toLowerCase());
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 24, offset: Offset(0, 10))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(99)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: color)),
            ]),
          ),
          const Spacer(),
          Icon(Icons.volume_up_rounded, size: 22, color: t.textSecondary),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: onSave,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(color: saved ? t.gold.withValues(alpha: 0.16) : t.surfaceRaised, borderRadius: BorderRadius.circular(99)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(saved ? Icons.star_rounded : Icons.star_outline_rounded, size: 16, color: saved ? t.gold : t.textSecondary),
                const SizedBox(width: 3),
                Text(saved ? tr('저장됨') : tr('표현 저장'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: saved ? t.gold : t.textSecondary)),
              ]),
            ),
          ),
        ]),
        const SizedBox(height: 22),
        Text(expression, style: TextStyle(fontSize: 30, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: t.textPrimary)),
        if (reading != null) Text(reading!, style: TextStyle(fontSize: 14, fontStyle: FontStyle.italic, color: t.textTertiary)),
        const SizedBox(height: 8),
        Text(meaning, style: TextStyle(fontSize: 17, height: 1.4, fontWeight: FontWeight.w600, color: t.brandInk)),
        if (note != null) ...[
          const SizedBox(height: 10),
          Text(note!, style: TextStyle(fontSize: 14, height: 1.5, color: t.textSecondary)),
        ],
        const SizedBox(height: 22),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          decoration: BoxDecoration(color: t.background, borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              SizedBox(width: 16, height: 16, child: GeneratedCover(seed: 'demo-$songTitle', radius: 3)),
              const SizedBox(width: 6),
              Text(songTitle, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: t.textTertiary)),
            ]),
            const SizedBox(height: 8),
            Text.rich(
              start < 0
                  ? TextSpan(text: line)
                  : TextSpan(children: [
                      TextSpan(text: line.substring(0, start)),
                      TextSpan(
                        text: line.substring(start, start + expression.length),
                        style: TextStyle(fontWeight: FontWeight.w800, color: t.textPrimary, backgroundColor: t.marker),
                      ),
                      TextSpan(text: line.substring(start + expression.length)),
                    ]),
              style: TextStyle(fontSize: 15.5, height: 1.45, fontWeight: FontWeight.w600, color: t.textSecondary),
            ),
            const SizedBox(height: 3),
            Text(lineTranslation, style: TextStyle(fontSize: 13, height: 1.4, color: t.textTertiary)),
          ]),
        ),
      ]),
    );
  }
}

/// Top of the study-card pages: stage name, card dots, skip.
class StudyCardsHeader extends StatelessWidget {
  final int level;
  final String stageName;
  final int index, count;
  final VoidCallback? onSkip, onClose;
  const StudyCardsHeader({super.key, required this.level, required this.stageName, required this.index, required this.count, this.onSkip, this.onClose});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
      child: Row(children: [
        IconButton(onPressed: onClose, icon: Icon(Icons.close_rounded, color: t.textSecondary)),
        Expanded(
          child: Column(children: [
            Text(tr('{0}단계 · {1}', [level, tr(stageName)]), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: t.textPrimary)),
            const SizedBox(height: 6),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < count; i++)
                Container(
                  width: i == index ? 18 : 6,
                  height: 6,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(color: i <= index ? t.brand : t.surfaceRaised, borderRadius: BorderRadius.circular(99)),
                ),
            ]),
          ]),
        ),
        SizedBox(width: 76, child: TextButton(onPressed: onSkip, child: Text(tr('건너뛰기'), style: TextStyle(fontSize: 14, color: t.textTertiary)))),
      ]),
    );
  }
}

/// "구간 듣기": play only this stage's part. Android all apps / iOS Apple Music, synced lyrics only.
class SegmentListenBar extends StatelessWidget {
  final String range;
  final bool playing;
  final bool available;

  /// Why it's off, e.g. "iOS Spotify에선 구간 재생이 안 돼요". Null → the synced-lyrics reason.
  final String? unavailableReason;
  final VoidCallback? onPlay;
  const SegmentListenBar({super.key, required this.range, this.playing = false, this.available = true, this.unavailableReason, this.onPlay});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 8, 14, 8),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(99)),
      child: Row(children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(shape: BoxShape.circle, color: available ? t.brand : t.surfaceRaised),
          child: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: available ? const Color(0xFF16171B) : t.textTertiary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('이 구간만 듣기'), style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: available ? t.textPrimary : t.textTertiary)),
            Text(available ? tr(range) : (unavailableReason ?? tr('싱크 가사가 있는 곡만 돼요')), style: TextStyle(fontSize: 11.5, color: t.textTertiary)),
          ]),
        ),
        available ? Icon(Icons.headphones_rounded, size: 18, color: t.textTertiary) : Icon(Icons.info_outline_rounded, size: 18, color: t.textTertiary),
      ]),
    );
  }
}

/// Stage 3 opener: "내 저장 문장" preview — the lines this quiz will lean on.
class SavedLinesPreview extends StatelessWidget {
  final List<(String, String)> lines;
  const SavedLinesPreview({super.key, required this.lines});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.star_rounded, size: 18, color: t.gold),
          const SizedBox(width: 6),
          Text(tr('이번엔 내가 저장한 문장이 나와요'), style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: t.textPrimary)),
        ]),
        const SizedBox(height: 4),
        Text(tr('전체 가사에서 줄 조립 문제가 많아져요. 한 번 읽고 시작해요.'), style: TextStyle(fontSize: 13, height: 1.4, color: t.textSecondary)),
        const SizedBox(height: 14),
        for (final (o, tr0) in lines)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.only(left: 12),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: t.gold, width: 2.5))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(o, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.textPrimary)),
              Text(tr0, style: TextStyle(fontSize: 13, color: t.textSecondary)),
            ]),
          ),
      ]),
    );
  }
}
