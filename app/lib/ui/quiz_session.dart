import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Route;

import '../app/app_model.dart';
import '../app/dictionaries.dart';
import '../app/i18n.dart';
import '../app/listening.dart';
import '../app/natural_voice.dart';
import '../app/platform_services.dart';
import '../app/quiz_words.dart';
import '../app/speech.dart';
import '../app/theme.dart';
import '../core/models.dart';
import '../core/quiz.dart';
import '../core/reading.dart';
import 'components.dart';
import 'line_detail.dart';
import 'say_button.dart';
import 'word_card.dart';

const _wrong = Color(0xFFE5484D);

/// One stage of a song's quiz: 10 to 12 questions of mixed kinds, then the missed ones again.
/// Reaching the end passes the stage, whatever the score.
class QuizSessionView extends StatefulWidget {
  final String songID;
  final int level;

  /// For tests: the word lookup and the order of things.
  final Future<QuizLookup?> Function(List<LyricLine> lines, String target) words;
  final Random? rng;
  const QuizSessionView({super.key, required this.songID, required this.level, this.words = quizLookup, this.rng});

  @override
  State<QuizSessionView> createState() => _QuizSessionViewState();
}

class _QuizSessionViewState extends State<QuizSessionView> with WidgetsBindingObserver {
  late int level = widget.level;
  late final String target = context.readModel.targetFor(widget.songID).code;
  QuizRun? run;
  QuizLookup? lookup;
  bool finished = false, conqueredNow = false;
  DateTime _startedAt = DateTime.now();
  Duration took = Duration.zero;

  /// The chips tapped so far, by their place in the question's chips (fill questions).
  List<int> placed = [];
  String? option; // the option tapped (meaning, next line)
  bool? right; // null until answered
  bool leftSpeaking = false; // "지금은 말할 수 없어요" was the answer

  /// The small microphone by 확인: once on, it stays on from question to question. A speaking
  /// question has it on by itself, unless it was put off there. See [_tune].
  bool micOn = false, micBlocked = false, speakOff = false;

  /// The line's words said so far (speaking questions), as places in its tokens.
  Set<int> sung = {};
  bool _hearing = false;
  List<int> _kept = const []; // chips placed by hand, that speech goes on from
  String _heardNow = '', _stale = ''; // what was heard, and how much of it was before an edit
  (List<String>, bool)? _meanwhile; // heard while a word was being dragged
  bool _dragging = false;
  Timer? _pause;

  /// A pause this long ends an answer that is mostly there.
  static const _breath = Duration(milliseconds: 900);

  /// 발음 under the words: on at first, then as the user last left it (this device).
  static const readingKey = 'quizShowReading';
  late bool showReading = context.readModel.prefs.getBool(readingKey) ?? true;
  Map<int, String> readings = {};
  Map<String, String> wordReadings = {};
  List<String> _hints = const []; // the song's lines, which the microphone then expects

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    final model = context.readModel;
    final lines = model.collection.linesFor(widget.songID);
    readings = {
      for (final l in lines)
        if (model.collection.readingText(widget.songID, l.index, target) case final r? when r.trim().isNotEmpty) l.index: r,
    };
    for (final l in lines) {
      final reading = readings[l.index];
      if (reading == null) continue;
      for (final w in splitReading(l.text, reading) ?? const <WordReading>[]) {
        wordReadings.putIfAbsent(QuizBuilder.fold(QuizToken.of(w.word).word), () => QuizToken.of(w.reading).word);
      }
    }
    _hints = {for (final l in lines) if (l.text.trim().isNotEmpty) l.text.trim()}.toList();
    setState(() => run = null);
    lookup ??= await widget.words(lines, target);
    if (!mounted) return;
    final questions = QuizBuilder.build(
      lines: lines,
      translations: model.translationsFor(widget.songID),
      readings: readings,
      saved: {for (final l in lines) if (model.collection.isSaved(widget.songID, l.index)) l.index},
      explained: {for (final l in lines) if (model.cachedExplanation(widget.songID, l.index) != null) l.index},
      lookup: lookup,
      target: target,
      level: level,
      canSpeak: true,
      rng: widget.rng,
    );
    setState(() {
      run = QuizRun(questions, rng: widget.rng);
      finished = false;
      conqueredNow = false;
      _startedAt = DateTime.now();
      _clear();
    });
    _prepareVoice();
    _tune();
  }

  void _clear() {
    placed = [];
    option = null;
    right = null;
    leftSpeaking = false;
    sung = {};
    _kept = const [];
    _heardNow = _stale = '';
    _meanwhile = null;
    _dragging = false;
    speakOff = false;
    _pause?.cancel();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pause?.cancel();
    Listening.instance.stop();
    super.dispose();
  }

  /// The microphone is the phone's again while the app is away.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _hearing = false;
      Listening.instance.stop();
    } else if (state == AppLifecycleState.resumed && !_hearing) {
      _tune();
    }
  }

  bool _canDictate(QuizQuestion q) => q.isFill && Dictionaries.covers(q.line, 'ko');

  /// Points the microphone at the question on screen, or rests it when there is nothing to hear.
  Future<void> _tune() async {
    if (!mounted) return;
    final run = this.run;
    final open = run != null && !finished && !run.done && !answered;
    if (!open || !(q.kind == QuizKind.speak ? !speakOff : micOn && _canDictate(q))) {
      _hearing = false;
      return micOn ? Listening.instance.rest() : Listening.instance.stop();
    }
    final step = run.step;
    bool here() => mounted && _hearing && !finished && !run.done && run.step == step && !answered;
    _hearing = true;
    _heardNow = _stale = '';
    final ok = await Listening.instance.start(
      q.line,
      hints: _hints,
      onHeard: (texts, settled) {
        if (here()) _hear(texts, settled);
      },
      onLost: () {
        if (here()) _micOff(blocked: false);
      },
    );
    if (!ok && here()) _micOff(blocked: true);
  }

  void _micOff({required bool blocked}) => setState(() {
        _hearing = micOn = false;
        speakOff = true;
        micBlocked = blocked;
      });

  void _toggleMic() {
    setState(() {
      micBlocked = false;
      if (q.kind == QuizKind.speak) {
        speakOff = !speakOff;
      } else {
        micOn = !micOn;
      }
    });
    _tune();
  }

  /// What is said fills the answer in. A right answer is taken at once, one that is mostly there
  /// after a short pause. Anything else waits, since it may have been misheard, until it is said
  /// again or mended by hand.
  void _hear(List<String> texts, bool settled) {
    _heardNow = texts.first;
    if (_dragging) {
      _meanwhile = (texts, settled); // not under the finger
      return;
    }
    _pause?.cancel();
    var right = false, near = false;
    if (q.kind == QuizKind.speak) {
      final heard = {...sung};
      for (final said in texts) {
        heard.addAll(q.sungIn(said));
      }
      setState(() => sung = heard);
      right = heard.length == q.sungTokens.length;
      near = QuizBuilder.mostOf(heard.length, q.sungTokens.length);
    } else {
      final fresh = [for (final said in texts) QuizQuestion.saidAfter(_stale, said)];
      if (fresh.first.isEmpty) return;
      final tries = [for (final said in fresh) q.hear(said, kept: _kept)];
      right = tries.any((h) => h.right);
      near = tries.any((h) => h.near);
      if (tries.first.chips.isNotEmpty) setState(() => placed = tries.first.chips);
    }
    if (right || near && settled) {
      _said();
    } else if (near) {
      _pause = Timer(_breath, _said);
    }
  }

  /// The answer was said.
  void _said() {
    if (answered) return;
    if (q.kind == QuizKind.speak) {
      setState(() => sung = {...q.sungTokens});
      _answer(true);
    } else {
      setState(() => placed = q.answerChips);
      _check();
    }
  }

  /// The answer changed by hand: a right one is taken at once. The microphone stays on, but what it
  /// heard until now is spent, so a late result can't undo the change.
  void _edit(VoidCallback change) {
    if (answered) return;
    _pause?.cancel();
    setState(change);
    _kept = placed;
    _stale = _heardNow;
    _meanwhile = null;
    if (!_dragging) _checkIfRight();
  }

  void _checkIfRight() {
    if (answered) return;
    if (q.isFill ? q.checkWords([for (final i in placed) q.chips[i]]) : option != null && q.checkOption(option!)) _check();
  }

  void _dropped() {
    _dragging = false;
    if (!mounted) return;
    _checkIfRight();
    if (_meanwhile case final m? when !answered) _hear(m.$1, m.$2);
    _meanwhile = null;
  }

  QuizQuestion get q => run!.question;
  bool get answered => right != null || leftSpeaking;

  void _answer(bool ok, {bool retry = true}) {
    ok ? Haptics.success() : Haptics.light();
    setState(() {
      run!.answer(ok, retry: retry);
      right = ok;
    });
    _pause?.cancel();
    _tune();
  }

  void _check() {
    if (q.isFill) {
      _answer(q.checkWords([for (final i in placed) q.chips[i]]));
    } else {
      _answer(q.checkOption(option!));
    }
  }

  /// To the next question, or the end.
  void goOn() {
    setState(() {
      leftSpeaking ? run!.skipSpeaking() : run!.next();
      _clear();
    });
    _finishIfDone();
    _prepareVoice();
    _tune();
  }

  /// "지금은 말할 수 없어요": no more speaking questions in this quiz, at no cost. The next one asks
  /// them again.
  void _leaveSpeaking() {
    Haptics.light();
    setState(() => leftSpeaking = true);
    _tune();
  }

  void _finishIfDone() {
    final run = this.run!;
    if (!run.done) return;
    final model = context.readModel;
    took = DateTime.now().difference(_startedAt);
    model.recordQuizActivity();
    model.quiz.recordRun(widget.songID, level, combo: run.bestCombo, seconds: took.inSeconds);
    final conquered = model.passQuizLevel(widget.songID, level, score: run.score);
    setState(() {
      conqueredNow = conquered;
      finished = true;
    });
  }

  void _setReading(bool on) {
    setState(() => showReading = on);
    context.readModel.prefs.setBool(readingKey, on);
  }

  bool get _underWay => !finished && run != null && !run!.done && (run!.step > 0 || answered);

  Future<void> _close() async {
    if (_underWay) {
      final leave = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(tr('퀴즈를 그만둘까요?')),
          content: Text(tr('지금까지 푼 문제는 저장되지 않아요.')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('계속 풀기'))),
            TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('그만두기'), style: const TextStyle(color: _wrong))),
          ],
        ),
      );
      if (leave != true || !mounted) return;
    }
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final song = context.model.collection.song(widget.songID);
    final run = this.run;
    final Widget body;
    if (song == null || (run != null && !finished && run.done)) {
      body = Center(child: Text(tr('이 노래로는 퀴즈를 만들 수 없어요'), style: TextStyle(color: t.textSecondary)));
    } else if (run == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (finished) {
      body = _result(t);
    } else {
      body = _question(t, run);
    }
    return PopScope(
      canPop: !_underWay,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(tooltip: tr('닫기'), icon: const Icon(Icons.close), onPressed: _close),
          title: Text(tr(QuizBuilder.levelTitles[level - 1]), style: const TextStyle(fontSize: 15)),
          actions: [
            if (!finished && readings.isNotEmpty)
              Padding(padding: const EdgeInsets.only(right: 8), child: _ReadingSwitch(on: showReading, onChanged: _setReading)),
          ],
        ),
        body: SafeArea(child: body),
      ),
    );
  }

  // ── The question ──

  String _title(QuizKind k) => switch (k) {
        QuizKind.blank => tr('빈칸에 들어갈 단어를 고르세요'),
        QuizKind.blanks => tr('빈칸 두 개를 순서대로 채우세요'),
        QuizKind.build => tr('뜻을 보고 가사를 완성하세요'),
        QuizKind.half => tr('가사의 뒷부분을 완성하세요'),
        QuizKind.pairs => tr('단어와 뜻을 짝지어 보세요'),
        QuizKind.meaning => tr('무슨 뜻일까요?'),
        QuizKind.speak => tr('가사를 소리 내어 말해 보세요'),
      };

  Widget _question(AppTheme t, QuizRun run) {
    final q = this.q;
    // Any answer can be checked, also a short one: the number of words isn't told.
    final ready = q.isFill ? placed.isNotEmpty : option != null;
    final self = q.kind == QuizKind.pairs || q.kind == QuizKind.speak; // answers itself, no check button
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _Progress(value: run.bar, combo: run.combo),
      Expanded(
        child: ListView(
          key: ValueKey(run.step),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          children: [
            if (q.kind == QuizKind.build)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(children: [
                  Icon(Icons.local_fire_department_rounded, size: 16, color: t.gold),
                  const SizedBox(width: 4),
                  Text(tr('어려운 문제'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.gold)),
                ]),
              ),
            if (run.isRetry)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(children: [
                  Icon(Icons.replay_rounded, size: 16, color: t.gold),
                  const SizedBox(width: 4),
                  Text(tr('아까 틀린 문제예요'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.gold)),
                ]),
              ),
            Text(_title(q.kind), style: TextStyle(fontSize: 20, height: 28 / 20, fontWeight: FontWeight.w700, color: t.textPrimary)),
            const SizedBox(height: 20),
            if (q.translation != null && q.translationFirst) ...[
              _TranslationCard(_translation(t, q, TextStyle(fontSize: 16, height: 23 / 16, color: t.textPrimary))),
              const SizedBox(height: 24),
            ],
            ..._body(t, q),
          ],
        ),
      ),
      if (leftSpeaking)
        _leftPanel(t)
      else if (answered)
        _feedback(t, q)
      else if (!self)
        _checkBar(t, q, ready),
    ]);
  }

  Widget _checkBar(AppTheme t, QuizQuestion q, bool ready) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (micBlocked) Padding(padding: const EdgeInsets.only(bottom: 10), child: _blockedNote(t)),
          Row(children: [
            if (_canDictate(q)) ...[
              IconButton.outlined(
                tooltip: micOn ? tr('그만 듣기') : tr('말해서 채우기'),
                style: IconButton.styleFrom(
                  fixedSize: const Size(52, 52),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  side: BorderSide(color: micOn ? t.brandInk : t.stroke, width: 1.5),
                  backgroundColor: micOn ? t.brand.withValues(alpha: 0.16) : null,
                ),
                icon: micOn ? _Wave(color: t.brandInk, height: 22) : Icon(Icons.mic_rounded, size: 24, color: t.textPrimary),
                onPressed: _toggleMic,
              ),
              const SizedBox(width: 10),
            ],
            Expanded(child: PrimaryButton(tr('확인'), onPressed: ready ? _check : null)),
          ]),
        ]),
      );

  Widget _blockedNote(AppTheme t) => Semantics(
        liveRegion: true,
        child: Text(tr('마이크를 쓸 수 없어요. 휴대폰 설정에서 마이크와 음성 인식을 허용해 주세요.'),
            textAlign: TextAlign.center, style: TextStyle(fontSize: 14, height: 20 / 14, color: t.textSecondary)),
      );

  /// A speaking question listens from the start; the wave says so. A tap puts it off and on.
  Widget _speakPanel(AppTheme t) => Column(children: [
        if (micBlocked) Padding(padding: const EdgeInsets.only(bottom: 16), child: _blockedNote(t)),
        Semantics(
          button: true,
          label: speakOff ? tr('눌러서 말하기') : tr('듣고 있어요'),
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(99),
            onTap: _toggleMic,
            child: Container(
              height: 72,
              constraints: const BoxConstraints(minWidth: 168),
              padding: const EdgeInsets.symmetric(horizontal: 28),
              decoration: BoxDecoration(
                color: speakOff ? t.surface : t.brand.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: speakOff ? t.stroke : t.brandInk, width: 1.5),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                speakOff ? Icon(Icons.mic_rounded, size: 28, color: t.textPrimary) : _Wave(color: t.brandInk, height: 36, bars: 7),
                const SizedBox(width: 14),
                Text(speakOff ? tr('눌러서 말하기') : tr('듣고 있어요'),
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: speakOff ? t.textPrimary : t.brandInk)),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 24),
        TextButton(onPressed: _leaveSpeaking, child: Text(tr('지금은 말할 수 없어요'), style: TextStyle(color: t.textTertiary))),
      ]);

  /// The small dictionary card for a word of the question. [of] is the other language's side of
  /// the line, which picks the meaning.
  void _card(String word, String before, Offset at, {required String? of, required int index}) => showWordCard(context,
      at: at, word: word, before: before, target: target, translation: of, songID: widget.songID, index: index, compact: true);

  /// The translation, the asked words coloured in it; each of its words opens its card too.
  Widget _translation(AppTheme t, QuizQuestion q, TextStyle style) => _Words(
        q.translation!,
        style: style,
        marks: _answerSpans,
        target: target,
        onTap: (w, before, at) => _card(w, before, at, of: q.line, index: q.lineIndex),
      );

  List<Widget> _body(AppTheme t, QuizQuestion q) => switch (q.kind) {
        QuizKind.blank || QuizKind.blanks || QuizKind.half => [_sentence(t, q), const SizedBox(height: 32), _chips(q)],
        QuizKind.build => [_tray(t, q), const SizedBox(height: 32), _chips(q)],
        QuizKind.pairs => [
            _PairsBoard(
              pairs: q.pairs,
              readings: showReading ? wordReadings : const {},
              rng: widget.rng,
              // The board is finished either way, so a slip doesn't bring all of it back.
              onDone: (slips) => _answer(slips == 0, retry: false),
            ),
          ],
        QuizKind.meaning => [
            Builder(builder: (context) {
              final big = Text(q.prompt,
                  style: TextStyle(fontSize: 30, height: 38 / 30, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: t.textPrimary));
              final i = _asked.firstOrNull;
              if (i == null || !Dictionaries.covers(q.prompt, target)) return big;
              return Align(
                alignment: Alignment.centerLeft,
                child: GestureDetector(
                  onTapUp: (d) =>
                      _card(q.tokens[i].raw, QuizQuestion.textUpTo(q.tokens, i), d.globalPosition, of: q.translation, index: q.lineIndex),
                  child: big,
                ),
              );
            }),
            if (showReading && wordReadings[QuizBuilder.fold(q.prompt)] != null)
              Text(wordReadings[QuizBuilder.fold(q.prompt)]!, style: TextStyle(fontSize: 14, color: t.textTertiary)),
            const SizedBox(height: 10),
            _boldLine(t, q),
            const SizedBox(height: 28),
            ..._options(q),
          ],
        QuizKind.speak => [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: _sentence(t, q)),
              if (!answered)
                SayButton(q.line, voice: _voice, size: 24, color: t.textPrimary),
            ]),
            const SizedBox(height: 40),
            if (!answered) _speakPanel(t),
          ],
      };

  /// The line with the asked word in bold, where its meaning comes from, with its 발음.
  Widget _boldLine(AppTheme t, QuizQuestion q) => _sentence(t, q, size: 16, bold: (i) => _asked.contains(i));

  /// The question's line, some words marked, every word opening its card.
  Widget _lyric(QuizQuestion q, {required TextStyle style, required bool Function(int token) mark, TextStyle? markStyle}) => _Words(
        q.line,
        style: style,
        marks: [
          for (final (i, w) in q.tokens.indexed)
            if (mark(i))
              if (QuizQuestion.textUpTo(q.tokens, i).length + w.prefix.length case final at) (at, at + w.word.length),
        ],
        markStyle: markStyle,
        target: target,
        onTap: (w, before, at) => _card(w, before, at, of: q.translation, index: q.lineIndex),
      );

  /// The line's 발음, word by word, or null when it is off or doesn't pair.
  List<WordReading>? _lineReading(QuizQuestion q) {
    final r = showReading ? readings[q.lineIndex] : null;
    final parts = r == null ? null : splitReading(q.line, r);
    return parts?.length == q.tokens.length ? parts : null;
  }

  /// The line with its blanks; the other words open the word card. A blank's 발음 comes with the
  /// answer.
  Widget _sentence(AppTheme t, QuizQuestion q, {double size = 22, bool Function(int token)? bold}) {
    final sounds = _lineReading(q);
    final style = TextStyle(fontSize: size, height: 1.4, color: bold == null ? t.textPrimary : t.textSecondary);
    final small = TextStyle(fontSize: 12, height: 16 / 12, color: t.textTertiary);
    final strong = TextStyle(fontWeight: FontWeight.w700, color: t.textPrimary), said = TextStyle(fontWeight: FontWeight.w700, color: t.brandInk);
    final words = Wrap(spacing: 6, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.end, children: [
      for (final (i, w) in q.tokens.indexed)
        Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (q.slots.contains(i))
            Row(mainAxisSize: MainAxisSize.min, children: [
              if (w.prefix.isNotEmpty) Text(w.prefix, style: style),
              _blank(t, q, q.slots.indexOf(i)),
              if (w.suffix.isNotEmpty) Text(w.suffix, style: style),
            ])
          else
            _lineWord(t, q, i, sung.contains(i) ? style.merge(said) : (bold?.call(i) ?? false ? style.merge(strong) : style)),
          if (sounds != null) Text(q.slots.contains(i) && !answered ? '' : sounds[i].reading, style: small),
        ]),
    ]);
    // A 발음 that doesn't pair word by word goes under the whole line, unless it would tell a blank.
    final whole = showReading && sounds == null && q.slots.isEmpty ? readings[q.lineIndex] : null;
    if (whole == null) return words;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [words, const SizedBox(height: 2), Text(whole, style: small)]);
  }

  Widget _lineWord(AppTheme t, QuizQuestion q, int i, TextStyle style) {
    final word = q.tokens[i].raw;
    if (!Dictionaries.covers(word, target)) return Text(word, style: style);
    return GestureDetector(
      onTapUp: (d) => _card(word, QuizQuestion.textUpTo(q.tokens, i), d.globalPosition, of: q.translation, index: q.lineIndex),
      child: Text(word,
          style: style.copyWith(decoration: TextDecoration.underline, decorationStyle: TextDecorationStyle.dotted, decorationColor: t.textTertiary)),
    );
  }

  /// Every blank starts the same width, so it doesn't tell the word's length. Tapping a filled one
  /// empties it and those after it. Once answered it holds the right word, so it is never red: the
  /// chip below shows the wrong pick. Filled blanks can be dragged onto each other to change places.
  Widget _blank(AppTheme t, QuizQuestion q, int n) {
    final word = n < placed.length ? q.chips[placed[n]] : null;
    final line = !answered ? (word == null && n == placed.length ? t.brandInk : t.textTertiary) : t.brand;
    final box = GestureDetector(
      onTap: answered || word == null ? null : () => _edit(() => placed = placed.sublist(0, n)),
      child: Container(
        constraints: const BoxConstraints(minWidth: 72),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: !answered ? t.surfaceRaised : t.brand.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(8),
          border: Border(bottom: BorderSide(color: line, width: 2)),
        ),
        child: Text(
          answered ? q.slotWords[n] : (word ?? ' '),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 20, height: 1.4, fontWeight: FontWeight.w700, color: t.textPrimary),
        ),
      ),
    );
    if (answered || word == null || q.slots.length < 2) return box;
    return _draggable(
      chip: placed[n],
      feedback: _Chip(word, look: _ChipLook.picked),
      onDrop: (from) => _edit(() {
        final at = placed.indexOf(from);
        placed = [...placed]
          ..[at] = placed[n]
          ..[n] = from;
      }),
      child: box,
    );
  }

  /// A placed word that can be picked up and is a place to bring another to: [onOver] as soon as
  /// another is above it, [onDrop] when it is let go there.
  Widget _draggable({required int chip, required Widget feedback, required Widget child, ValueChanged<int>? onOver, ValueChanged<int>? onDrop}) =>
      DragTarget<int>(
        key: ValueKey('placed $chip'),
        onWillAcceptWithDetails: (d) {
          if (d.data == chip || !placed.contains(d.data) || answered) return false;
          onOver?.call(d.data);
          return true;
        },
        onAcceptWithDetails: (d) => onDrop?.call(d.data),
        builder: (_, over, _) => Draggable<int>(
          data: chip,
          maxSimultaneousDrags: 1,
          onDragStarted: () {
            _dragging = true;
            Haptics.light();
          },
          onDragEnd: (_) => _dropped(),
          feedback: feedback,
          childWhenDragging: Opacity(opacity: 0.35, child: child),
          child: over.isNotEmpty && onDrop != null ? Opacity(opacity: 0.6, child: child) : child,
        ),
      );

  /// Where a whole line is put together: the tapped words in order, on two ruled lines. A tap
  /// takes a word out, a drag moves it.
  Widget _tray(AppTheme t, QuizQuestion q) => Container(
        constraints: const BoxConstraints(minHeight: 112),
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: Border.symmetric(horizontal: BorderSide(color: answered ? (right! ? t.brand : _wrong) : t.stroke, width: answered ? 2 : 1)),
        ),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (n, i) in placed.indexed)
            if (answered)
              _Chip(
                q.chips[i],
                reading: showReading ? wordReadings[QuizBuilder.fold(q.chips[i])] : null,
                look: n < q.slots.length && QuizBuilder.same(q.chips[i], q.slotWords[n]) ? _ChipLook.right : _ChipLook.wrong,
              )
            else
              _draggable(
                chip: i,
                feedback: _Chip(q.chips[i], reading: showReading ? wordReadings[QuizBuilder.fold(q.chips[i])] : null, look: _ChipLook.picked),
                // The others make room while it is still in the air.
                onOver: (from) => _edit(() {
                  final to = placed.indexOf(i);
                  placed = [...placed]
                    ..remove(from)
                    ..insert(to, from);
                }),
                child: _Chip(
                  q.chips[i],
                  reading: showReading ? wordReadings[QuizBuilder.fold(q.chips[i])] : null,
                  look: _ChipLook.idle,
                  onTap: () => _edit(() => placed = [...placed]..remove(i)),
                ),
              ),
        ]),
      );

  Widget _chips(QuizQuestion q) {
    // After the answer the right words show green once each, a wrong pick red.
    final rightChips = <int>{};
    if (answered) {
      for (final w in q.slotWords) {
        for (final (i, c) in q.chips.indexed) {
          if (QuizBuilder.same(c, w) && rightChips.add(i)) break;
        }
      }
    }
    final single = q.kind == QuizKind.blank;
    return Wrap(spacing: 10, runSpacing: 10, children: [
      for (final (i, c) in q.chips.indexed)
        _Chip(
          c,
          reading: showReading ? wordReadings[QuizBuilder.fold(c)] : null,
          look: answered
              ? (q.kind == QuizKind.build
                  ? (placed.contains(i) ? _ChipLook.gone : _ChipLook.dim)
                  : (rightChips.contains(i) ? _ChipLook.right : (placed.contains(i) ? _ChipLook.wrong : _ChipLook.dim)))
              : (placed.contains(i) ? (single ? _ChipLook.picked : _ChipLook.gone) : _ChipLook.idle),
          onTap: answered || (placed.contains(i) && !single)
              ? null
              : () => _edit(() {
                    if (single) {
                      placed = [i];
                    } else if (q.kind == QuizKind.build || placed.length < q.slots.length) {
                      placed = [...placed, i];
                    }
                  }),
        ),
    ]);
  }

  List<Widget> _options(QuizQuestion q) => [
        for (final o in q.options)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _Chip(
              o,
              wide: true,
              look: !answered
                  ? (option == o ? _ChipLook.picked : _ChipLook.idle)
                  : (o == q.answer ? _ChipLook.right : (option == o ? _ChipLook.wrong : _ChipLook.dim)),
              onTap: answered ? null : () => _edit(() => option = o),
            ),
          ),
      ];

  // ── The feedback ──

  /// What the dictionary says of the line's word [i], read in the line.
  QuizWord? _info(int i) => lookup?.call(q.tokens[i].word, q.translation, QuizQuestion.textUpTo(q.tokens, i));

  /// The slots filled with another word.
  List<int> get _missed => [
        for (final (n, w) in q.slotWords.indexed)
          if (n >= placed.length || !QuizBuilder.same(w, q.chips[placed[n]])) n,
      ];

  bool get _asksWords => q.kind == QuizKind.blank || q.kind == QuizKind.blanks;

  /// The words the question is about.
  List<int> get _asked => _asksWords
      ? q.slots
      : (q.kind == QuizKind.meaning ? q.tokens.indexed.where((t) => QuizBuilder.same(t.$2.word, q.prompt)).map((t) => t.$1).take(1).toList() : const []);

  /// The word the feedback explains: the one asked, the first missed, or the hardest.
  int? get _focus {
    final words = [for (final i in _asked) if (_info(i)?.content ?? false) i];
    if (words.length < 2) return words.firstOrNull;
    if (right == false) {
      for (final n in _missed) {
        if (words.contains(q.slots[n])) return q.slots[n];
      }
    }
    return words.reduce((a, b) => (_info(a)!.level ?? 0) >= (_info(b)!.level ?? 0) ? a : b);
  }

  /// What the sound button reads: the word explained, or the whole line.
  String? get _speakable {
    final focus = _focus;
    return focus != null ? q.tokens[focus].word : (q.lineIndex >= 0 ? q.line : null);
  }

  /// The two voices take turns, question by question; one question keeps its voice.
  Voice get _voice => run!.step.isEven ? Voice.f1 : Voice.m2;

  /// The sound is made while the question is being answered.
  void _prepareVoice() {
    if (finished || run!.done) return;
    final text = q.kind == QuizKind.speak ? q.line : _speakable;
    if (text != null && (q.kind == QuizKind.speak || Dictionaries.covers(text, 'ko'))) Speech.instance.prepare(text, _voice);
  }

  /// Where the translation says the asked words, when the dictionary can tell.
  List<(int, int)> get _answerSpans => [
        if (q.translation != null)
          for (final i in q.kind == QuizKind.half ? q.slots : _asked)
            if (_info(i) case final info?)
              ?QuizBuilder.meaningSpan(q.translation!, info.meanings),
      ];

  /// Leaving the speaking questions ends like any answer, with a button to go on.
  Widget _leftPanel(AppTheme t) => Container(
        color: Color.alphaBlend(t.brand.withValues(alpha: 0.16), t.background),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(tr('알겠어요! 이번 퀴즈에서는 이 유형이 안 나와요'), style: TextStyle(fontSize: 17, height: 24 / 17, fontWeight: FontWeight.w700, color: t.brandInk)),
          const SizedBox(height: 12),
          PrimaryButton(tr('계속하기'), onPressed: goOn),
        ]),
      );

  Widget _feedback(AppTheme t, QuizQuestion q) {
    // A pairs board always ends with every pair made; a slip on the way isn't a wrong answer to show.
    final pairs = q.kind == QuizKind.pairs;
    final ok = right! || pairs;
    final ink = ok ? t.brandInk : _wrong;
    final focus = _focus, word = focus == null ? null : _info(focus);
    final model = context.model;
    final explained = !ok && q.lineIndex >= 0 && model.cachedExplanation(widget.songID, q.lineIndex) != null;
    final speakable = _speakable;
    final ordered = q.kind == QuizKind.build || q.kind == QuizKind.half;
    final misplaced = ordered && !ok ? {for (final n in _missed) q.slots[n]} : const <int>{};
    // What was picked instead, so the two can be told apart.
    final picks = ok
        ? const <(String, QuizWord)>[]
        : [
            if (q.kind == QuizKind.meaning) ?q.known[option],
            if (_asksWords)
              for (final n in _missed)
                if (n < placed.length) ?q.known[q.chips[placed[n]]],
          ];
    Widget card(String shown, QuizWord info) => _FocusWord(
          word: shown,
          info: info,
          // Nothing is saved to the word book by itself.
          onSave: () => model.toggleWord(info.headword, info.meanings.take(2).join(', '), songID: widget.songID, index: q.lineIndex),
          saved: model.collection.isWordSaved(info.headword),
        );
    return Container(
      color: Color.alphaBlend(ok ? t.brand.withValues(alpha: 0.16) : _wrong.withValues(alpha: 0.14), t.background),
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Expanded(
            child: Text(
              pairs ? tr('다 맞췄어요!') : (ok ? tr('정답이에요!') : tr('아쉬워요')),
              style: TextStyle(fontSize: 17, height: 24 / 17, fontWeight: FontWeight.w700, color: ink),
            ),
          ),
          if (speakable != null && Dictionaries.covers(speakable, 'ko'))
            SayButton(speakable, voice: _voice, color: ink, visualDensity: VisualDensity.compact),
        ]),
        Flexible(
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Words out of order: the line itself is the answer, with the missed places marked.
              if (ordered && !ok)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: _lyric(
                    q,
                    style: TextStyle(fontSize: 20, height: 30 / 20, fontWeight: FontWeight.w600, color: t.textPrimary),
                    mark: misplaced.contains,
                    markStyle: TextStyle(fontWeight: FontWeight.w800, color: t.brandInk, backgroundColor: t.marker),
                  ),
                ),
              if (q.translation != null && !q.translationFirst)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: _translation(t, q, TextStyle(fontSize: 15, height: 22 / 15, color: t.textSecondary)),
                ),
              if (word != null) ...[const SizedBox(height: 10), card(q.tokens[focus!].word, word)],
              if (picks.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(tr('내가 고른 답'), style: TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, color: t.textTertiary)),
                for (final (shown, info) in picks) ...[const SizedBox(height: 6), card(shown, info)],
              ],
              if (explained)
                TextButton.icon(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: t.textPrimary),
                  icon: const Icon(Icons.menu_book_rounded, size: 18),
                  label: Text(tr('이 가사 해설 보기')),
                  onPressed: () => showLineDetail(context, songID: widget.songID, index: q.lineIndex, canReplay: false),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        PrimaryButton(tr('계속하기'), onPressed: goOn),
      ]),
    );
  }

  // ── The end ──

  Widget _result(AppTheme t) {
    final run = this.run!;
    final hasNext = level < QuizBuilder.levels;
    final time = '${took.inMinutes}:${(took.inSeconds % 60).toString().padLeft(2, '0')}';
    Widget stat(String value, String label) => Expanded(
          child: Column(children: [
            Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: t.textPrimary)),
            const SizedBox(height: 2),
            Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: t.textTertiary)),
          ]),
        );
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(children: [
        const Spacer(),
        Icon(conqueredNow ? Icons.emoji_events : Icons.check_circle, size: 72, color: conqueredNow ? t.gold : t.brand),
        const SizedBox(height: 16),
        Text(
          conqueredNow ? tr('이 노래를 정복했어요!') : tr('{0}단계 완료!', [level]),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: t.textPrimary),
        ),
        const SizedBox(height: 28),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(12)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            stat('${run.score}%', tr('첫 시도 정답')),
            stat('${run.bestCombo}', tr('최고 연속 정답')),
            stat(time, tr('걸린 시간')),
          ]),
        ),
        const Spacer(flex: 2),
        if (hasNext) ...[
          PrimaryButton(tr('{0}단계 시작하기', [level + 1]), onPressed: () {
            level++;
            _start();
          }),
          const SizedBox(height: 12),
          SecondaryButton(tr('닫기'), onPressed: () => Navigator.pop(context)),
        ] else
          PrimaryButton(tr('완료'), onPressed: () => Navigator.pop(context)),
      ]),
    );
  }
}

/// The bar, and above it the run of right answers once there is one. Gold from three in a row.
class _Progress extends StatelessWidget {
  final double value;
  final int combo;
  const _Progress({required this.value, required this.combo});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final hot = combo >= 3;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
      child: Column(children: [
        SizedBox(
          height: 20,
          child: hot ? Text(tr('{0}번 연속 정답', [combo]), style: TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w700, color: t.gold)) : null,
        ),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: value),
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 10, color: hot ? t.gold : t.brand, backgroundColor: t.surfaceRaised),
          ),
        ),
      ]),
    );
  }
}

/// A line of text whose words can be tapped for their card, as on the lyrics page, with some
/// parts marked.
class _Words extends StatefulWidget {
  final String text;
  final TextStyle style;
  final List<(int, int)> marks;
  final TextStyle? markStyle;
  final String target;
  final void Function(String word, String before, Offset at) onTap;
  const _Words(this.text, {required this.style, this.marks = const [], this.markStyle, required this.target, required this.onTap});

  @override
  State<_Words> createState() => _WordsState();
}

class _WordsState extends State<_Words> {
  final _recognizers = <TapGestureRecognizer>[];

  void _drop() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _drop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _drop();
    final t = context.theme;
    final text = widget.text;
    final marked = widget.markStyle ?? TextStyle(fontWeight: FontWeight.w700, color: t.brandInk, backgroundColor: t.marker);
    final link = TextStyle(decoration: TextDecoration.underline, decorationStyle: TextDecorationStyle.dotted, decorationColor: t.textTertiary);
    final spans = <InlineSpan>[];
    var at = 0;
    for (final m in RegExp(r'\S+').allMatches(text)) {
      if (m.start > at) spans.add(TextSpan(text: text.substring(at, m.start)));
      at = m.end;
      final word = m[0]!, before = text.substring(0, m.start);
      TapGestureRecognizer? tap;
      if (Dictionaries.covers(word, widget.target)) {
        _recognizers.add(tap = TapGestureRecognizer()..onTapUp = (d) => widget.onTap(word, before, d.globalPosition));
      }
      // A mark is a part of one word: "기억을" of "기억을,".
      final (a, b) = widget.marks.where((k) => k.$1 < m.end && k.$2 > m.start).firstOrNull ?? (m.start, m.start);
      for (final (from, to, on) in [(m.start, max(a, m.start), false), (max(a, m.start), min(b, m.end), true), (max(m.start, min(b, m.end)), m.end, false)]) {
        if (to <= from) continue;
        final base = tap == null ? const TextStyle() : link;
        spans.add(TextSpan(text: text.substring(from, to), recognizer: tap, style: on ? base.merge(marked) : base));
      }
    }
    return Text.rich(TextSpan(style: widget.style, children: spans));
  }
}

class _TranslationCard extends StatelessWidget {
  final Widget child;
  const _TranslationCard(this.child);

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Icon(Icons.translate, size: 18, color: t.brandInk),
        const SizedBox(width: 10),
        Expanded(child: child),
      ]),
    );
  }
}

enum _ChipLook { idle, picked, gone, right, wrong, dim }

/// A word or a line to tap, with its 발음 under it when that is on.
class _Chip extends StatelessWidget {
  final String text;
  final String? reading;
  final _ChipLook look;
  final VoidCallback? onTap;
  final bool wide;
  const _Chip(this.text, {this.reading, required this.look, this.onTap, this.wide = false});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final (fill, edge, ink) = switch (look) {
      _ChipLook.idle => (t.surface, t.stroke, t.textPrimary),
      _ChipLook.picked => (t.marker, t.brandInk, t.textPrimary),
      _ChipLook.gone => (t.surfaceRaised, t.surfaceRaised, Colors.transparent), // its place stays, so the others don't move
      _ChipLook.right => (Color.alphaBlend(t.brand.withValues(alpha: 0.2), t.background), t.brand, t.textPrimary),
      _ChipLook.wrong => (Color.alphaBlend(_wrong.withValues(alpha: 0.14), t.background), _wrong, t.textPrimary),
      _ChipLook.dim => (t.surface, t.surface, t.textTertiary),
    };
    final gone = look == _ChipLook.gone;
    return Semantics(
      button: onTap != null,
      selected: look == _ChipLook.picked,
      child: ExcludeSemantics(
        excluding: gone,
        child: Material(
          color: fill,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: edge, width: 1.5)),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap == null
                ? null
                : () {
                    Haptics.light();
                    onTap!();
                  },
            child: Container(
              width: wide ? double.infinity : null,
              constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: wide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
                children: [
                  Text(text, style: TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w600, color: ink)),
                  if (reading != null && reading!.isNotEmpty)
                    Text(reading!, style: TextStyle(fontSize: 11, height: 14 / 11, color: gone ? Colors.transparent : t.textTertiary)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The explained word in the feedback: what it is, its level, its meaning, and the word book.
class _FocusWord extends StatelessWidget {
  final String word;
  final QuizWord info;
  final VoidCallback? onSave;
  final bool saved;
  const _FocusWord({required this.word, required this.info, required this.onSave, required this.saved});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final form = info.headword.toLowerCase() == word.toLowerCase() ? word : '$word → ${info.headword}';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      decoration: BoxDecoration(color: t.background, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(form, style: TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w700, color: t.textPrimary)),
              LevelChip(info.headword),
            ]),
            const SizedBox(height: 2),
            Text(info.meanings.take(2).join(', '), style: TextStyle(fontSize: 14, height: 20 / 14, color: t.textSecondary)),
          ]),
        ),
        if (onSave != null)
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: saved ? t.brandInk : t.textPrimary, padding: const EdgeInsets.symmetric(horizontal: 8)),
            icon: Icon(saved ? Icons.star_rounded : Icons.star_outline_rounded, size: 20),
            label: Text(saved ? tr('저장됨') : tr('단어장에 저장'), style: const TextStyle(fontSize: 13)),
            onPressed: onSave,
          ),
      ]),
    );
  }
}

/// E: words on the left, meanings on the right; tap one of each.
class _PairsBoard extends StatefulWidget {
  final List<(String, String)> pairs;
  final Map<String, String> readings;
  final Random? rng;
  final ValueChanged<int> onDone;
  const _PairsBoard({required this.pairs, required this.readings, this.rng, required this.onDone});

  @override
  State<_PairsBoard> createState() => _PairsBoardState();
}

class _PairsBoardState extends State<_PairsBoard> {
  late final left = [for (var i = 0; i < widget.pairs.length; i++) i]..shuffle(widget.rng);
  // No meaning starts beside its own word: every row is off by the same random step.
  late final int _step = 1 + (widget.rng ?? Random()).nextInt(max(1, widget.pairs.length - 1));
  late final right = [for (var i = 0; i < left.length; i++) left[(i + _step) % left.length]];
  final done = <int>{};
  int? word, meaning;
  (int, int)? miss; // shown red until the next tap
  int slips = 0;

  void _tap({int? w, int? m}) {
    setState(() {
      miss = null;
      word = w ?? word;
      meaning = m ?? meaning;
      if (word == null || meaning == null) return;
      if (word == meaning) {
        done.add(word!);
      } else {
        miss = (word!, meaning!);
        slips++;
        Haptics.light();
      }
      word = meaning = null;
    });
    if (done.length == widget.pairs.length) widget.onDone(slips);
  }

  @override
  Widget build(BuildContext context) {
    _ChipLook look(int i, int? picked, int? missed) => done.contains(i)
        ? _ChipLook.dim
        : (missed == i ? _ChipLook.wrong : (picked == i ? _ChipLook.picked : _ChipLook.idle));
    return Column(children: [
      for (final (row, w) in left.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: _Chip(widget.pairs[w].$1,
                    wide: true,
                    reading: widget.readings[QuizBuilder.fold(widget.pairs[w].$1)],
                    look: look(w, word, miss?.$1),
                    onTap: done.contains(w) ? null : () => _tap(w: w)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Chip(widget.pairs[right[row]].$2,
                    wide: true,
                    look: look(right[row], meaning, miss?.$2),
                    onTap: done.contains(right[row]) ? null : () => _tap(m: right[row])),
              ),
            ]),
          ),
        ),
    ]);
  }
}

/// Bars that move with the voice: the microphone is listening.
class _Wave extends StatefulWidget {
  final Color color;
  final double height;
  final int bars;
  const _Wave({required this.color, required this.height, this.bars = 5});

  @override
  State<_Wave> createState() => _WaveState();
}

class _WaveState extends State<_Wave> with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  double _level = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    MediaQuery.of(context).disableAnimations ? _clock.stop() : _clock.repeat();
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final width = widget.height / 7;
    return AnimatedBuilder(
      animation: _clock,
      builder: (_, _) {
        _level += (Listening.instance.level.value - _level) * 0.25; // follows the voice smoothly
        return SizedBox(
          height: widget.height,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < widget.bars; i++)
              Container(
                width: width,
                height: widget.height * (0.22 + (0.1 + 0.68 * _level) * (0.5 + 0.5 * sin(_clock.value * 2 * pi - i * 0.9))),
                margin: EdgeInsets.only(left: i == 0 ? 0 : width * 0.7),
                decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(99)),
              ),
          ]),
        );
      },
    );
  }
}

/// The quiz's 발음 switch, top right: "발음 보기" while hidden, "발음 가리기" while shown.
class _ReadingSwitch extends StatelessWidget {
  final bool on;
  final ValueChanged<bool> onChanged;
  const _ReadingSwitch({required this.on, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Semantics(
      toggled: on,
      label: tr('발음 표시'),
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: () => onChanged(!on),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: on ? t.marker : Colors.transparent,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(color: on ? Colors.transparent : t.stroke),
          ),
          child: Text(on ? tr('발음 가리기') : tr('발음 보기'),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: on ? t.brandInk : t.textSecondary)),
        ),
      ),
    );
  }
}
