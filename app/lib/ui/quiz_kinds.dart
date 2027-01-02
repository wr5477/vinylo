import 'package:flutter/material.dart';

import '../app/app_model.dart';
import '../app/i18n.dart';
import '../app/quiz_words.dart';
import '../app/screen_tracker.dart';
import '../app/theme.dart';
import '../core/models.dart';
import '../core/quiz.dart';
import 'quiz.dart';
import 'quiz_rules.dart';
import 'quiz_session.dart';

// 유형별 보기 (마이페이지 → 실험중): one kind of question at a time, for trying the kinds out. Nothing here
// counts towards a song's stages, the streak or any record.

/// The kinds that can be tried here, by their numbers (01 … 12). 06 and 07 need a song's grammar
/// cards, which only a stage looks up.
final quizKindsInOrder = [
  for (final k in quizKindGroups.expand((g) => g.$2))
    if (k != QuizKind.grammarMeaning && k != QuizKind.grammarFind) k,
]..sort((a, b) => (quizKindNumbers[a]! * 10 + (quizKindLevels[a] ?? 0)).compareTo(quizKindNumbers[b]! * 10 + (quizKindLevels[b] ?? 0)));

/// The kinds that are alike, together (Jun 12/30 night): words, sentences, grammar, listening,
/// speaking, writing.
const quizKindGroups = [
  ('단어', [QuizKind.meaning, QuizKind.pairs, QuizKind.idiom]),
  ('문장', [QuizKind.blank, QuizKind.blanks, QuizKind.half, QuizKind.build, QuizKind.multiBlank]),
  ('문법', [QuizKind.grammarMeaning, QuizKind.grammarFind]),
  ('듣기', [QuizKind.listen, QuizKind.listenBlank]),
  ('말하기', [QuizKind.echo, QuizKind.next]),
  ('쓰기', [QuizKind.write]),
];

String quizKindLabel(QuizKind k) => switch (k) {
      QuizKind.meaning => tr('뜻 고르기'),
      QuizKind.pairs => tr('짝 맞추기'),
      QuizKind.blank => tr('빈칸 하나'),
      QuizKind.blanks => tr('빈칸 두 개'),
      QuizKind.half => tr('뒷부분 완성'),
      QuizKind.build => tr('뜻 보고 문장 만들기'),
      QuizKind.speak => tr('소리 내어 말하기'),
      QuizKind.idiom => tr('숙어 빈칸'),
      QuizKind.listen => tr('듣고 배치하기'),
      QuizKind.echo => tr('듣고 따라 말하기'),
      QuizKind.next => tr('다음 줄 말하기'),
      QuizKind.listenBlank => tr('듣고 빈칸'),
      QuizKind.grammarMeaning => tr('문법 뜻 고르기'),
      QuizKind.grammarFind => tr('문법 찾기'),
      QuizKind.write => tr('단어 쓰기'),
      QuizKind.dictate => tr('받아쓰기'),
      QuizKind.multiBlank => tr('여러 줄 빈칸'),
    };

/// "01 뜻 고르기", "03 빈칸 채우기 Lv2 · 빈칸 두 개": the kind's own number, the same everywhere, to
/// talk about the kinds by (Jun 12/30). 받아쓰기 has none: it is out.
String quizKindNumbered(QuizKind k) {
  final n = quizKindNumbers[k]?.toString().padLeft(2, '0') ?? '--';
  final lv = quizKindLevels[k];
  return lv == null ? '$n ${quizKindLabel(k)}' : '$n ${tr('빈칸 채우기')} Lv$lv · ${quizKindLabel(k)}';
}

IconData _icon(QuizKind k) => switch (k) {
      QuizKind.meaning => Icons.lightbulb_outline_rounded,
      QuizKind.pairs => Icons.compare_arrows_rounded,
      QuizKind.blank => Icons.check_box_outline_blank_rounded,
      QuizKind.blanks => Icons.auto_awesome_mosaic_outlined,
      QuizKind.half => Icons.last_page_rounded,
      QuizKind.build => Icons.sort_rounded,
      QuizKind.speak => Icons.mic_none_rounded,
      QuizKind.idiom => Icons.link_rounded,
      QuizKind.listen => Icons.hearing_rounded,
      QuizKind.echo => Icons.record_voice_over_outlined,
      QuizKind.next => Icons.queue_music_rounded,
      QuizKind.listenBlank => Icons.hearing_disabled_outlined,
      QuizKind.grammarMeaning => Icons.school_outlined,
      QuizKind.grammarFind => Icons.manage_search_rounded,
      QuizKind.write => Icons.keyboard_outlined,
      QuizKind.dictate => Icons.edit_note_rounded,
      QuizKind.multiBlank => Icons.view_agenda_outlined,
    };

/// 하, 중, 상.
String quizBandLabel(int band) => switch (band) { 0 => tr('하'), 1 => tr('중'), _ => tr('상') };

/// The quiz tab while 유형별 보기 is on: first the kind, then the song.
class QuizKindsView extends StatelessWidget {
  const QuizKindsView({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Scaffold(
      appBar: AppBar(title: Text(tr('유형별 보기'))),
      body: ListView(
        padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          Text(tr('여기서 푼 문제는 정복이나 기록에 들어가지 않아요'), style: TextStyle(fontSize: 13, height: 18 / 13, color: t.textTertiary)),
          const SizedBox(height: 12),
          for (final (name, kinds) in quizKindGroups)
            if (kinds.where(quizKindsInOrder.contains).toList() case final shown when shown.isNotEmpty) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
                child: Text(tr(name), style: TextStyle(fontSize: 13, height: 18 / 13, fontWeight: FontWeight.w700, color: context.theme.textSecondary)),
              ),
              for (final k in shown) _tile(context, _icon(k), quizKindNumbered(k), () => QuizKindSongsView(kind: k)),
            ],
          const SizedBox(height: 14),
          _tile(context, Icons.menu_book_rounded, tr('문제 규칙 보기'), () => const QuizRulesView()),
          _tile(context, Icons.checklist_rounded, QuizFeedbackView.title, () => const QuizFeedbackView()),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, IconData icon, String label, Widget Function() page) {
    final t = context.theme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: t.surface,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: Icon(icon, color: t.textPrimary),
          title: Text(label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: t.textPrimary)),
          trailing: Icon(Icons.chevron_right_rounded, color: t.textTertiary),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page())),
        ),
      ),
    );
  }
}

/// The songs for one [kind]: each with its 하, 중 and 상 and the Lv. they hold.
class QuizKindSongsView extends StatelessWidget {
  final QuizKind kind;

  /// For tests: the word lookup.
  final Future<QuizLookup?> Function(List<LyricLine> lines, String target) words;
  const QuizKindSongsView({super.key, required this.kind, this.words = quizLookup});

  @override
  Widget build(BuildContext context) {
    final model = context.model;
    final t = context.theme;
    final songs = model.collection.songsNewestFirst.where((s) => model.canQuiz(s.id)).toList();
    return Scaffold(
      appBar: AppBar(title: Text(quizKindLabel(kind))),
      body: songs.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(tr('노래를 추가하면 그 가사로 퀴즈를 풀 수 있어요'),
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: t.textSecondary)),
              ),
            )
          : ListView.builder(
              padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + MediaQuery.paddingOf(context).bottom),
              itemCount: songs.length,
              itemBuilder: (_, i) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _KindSongRow(key: ValueKey(songs[i].id), song: songs[i], kind: kind, words: words),
              ),
            ),
    );
  }
}

typedef _Bands = Map<QuizKind, List<QuizBand>>;

class _KindSongRow extends StatelessWidget {
  final Song song;
  final QuizKind kind;
  final Future<QuizLookup?> Function(List<LyricLine> lines, String target) words;
  const _KindSongRow({super.key, required this.song, required this.kind, required this.words});

  /// Measured once for every kind; again when the collection has changed.
  static final _measured = <String, Future<_Bands>>{};
  static (AppModel, int)? _of;

  Future<_Bands> _bands(AppModel model) {
    final now = (model, model.collection.version);
    if (_of != now) {
      _measured.clear();
      _of = now;
    }
    final target = model.targetFor(song.id).code;
    return _measured['${song.id} $target'] ??= () async {
      final text = await quizText(model.collection.linesFor(song.id), model.readingsFor(song.id), target);
      final lines = text.lines;
      final found = await words(lines, target);
      return QuizBuilder.bands(
        lines: lines,
        translations: model.translationsFor(song.id),
        readings: text.readings,
        lookup: found == null ? null : withExplanations(withCheck(found, model.quizChecks.known(song.id, lines, model.translationsFor(song.id), target)), explainedLines(model, song.id)),
        target: target,
      );
    }();
  }

  void _open(BuildContext context, int band) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          settings: ScreenTracker.named('quiz_kind_${kind.name}'),
          builder: (_) => QuizSessionView(songID: song.id, level: band + 1, kind: kind, words: words),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          SizedBox(width: 52, height: 52, child: QuizCover(song)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(song.title,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: t.textPrimary)),
              Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: t.textTertiary)),
            ]),
          ),
        ]),
        const SizedBox(height: 10),
        FutureBuilder<_Bands>(
          future: _bands(context.model),
          builder: (context, found) {
            if (!found.hasData) return const SizedBox(height: 52);
            final bands = found.data![kind];
            if (bands == null) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(tr('이 곡에는 이 유형으로 낼 문제가 없어요'), style: TextStyle(fontSize: 13, color: t.textTertiary)),
              );
            }
            return Row(children: [
              for (final (i, b) in bands.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: _bandButton(context, i, b)),
              ],
            ]);
          },
        ),
      ]),
    );
  }

  Widget _bandButton(BuildContext context, int band, QuizBand b) {
    final t = context.theme;
    final on = b.count > 0;
    return Material(
      color: t.surfaceRaised,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: on ? () => _open(context, band) : null,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          alignment: Alignment.center,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(quizBandLabel(band), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: on ? t.textPrimary : t.textTertiary)),
            Text(quizLv(b.from, b.to, known: b.known), style: TextStyle(fontSize: 12, color: t.textSecondary)),
          ]),
        ),
      ),
    );
  }
}

/// "Lv 1~8"; a song without a dictionary is split by the length of its words.
String quizLv(int from, int to, {bool known = true}) => !known ? tr('단어 길이로') : (from == to ? 'Lv $from' : 'Lv $from~$to');
