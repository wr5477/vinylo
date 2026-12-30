import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Route;

import '../app/app_model.dart';
import '../app/dictionaries.dart';
import '../app/i18n.dart';
import '../app/listening.dart';
import '../app/natural_voice.dart';
import '../app/platform_services.dart';
import '../app/quiz_sounds.dart';
import '../app/quiz_words.dart';
import '../app/speech.dart';
import '../app/theme.dart';
import '../core/collection.dart' show ShelfEntry;
import '../core/energy.dart';
import '../core/grammar.dart';
import '../core/japanese.dart';
import '../core/japanese_quiz.dart';
import '../core/models.dart';
import '../core/quiz.dart';
import '../core/reading.dart';
import 'coin_sheet.dart' show EnergyChip, showEnergySheet;
import 'components.dart';
import 'conquer/conquer_celebration.dart';
import 'gallery.dart';
import 'gallery/gallery_styles.dart';
import 'quiz_kinds.dart';
import 'quiz_mini_player.dart';
import 'recommend/recommend_widgets.dart';
import 'share_image.dart';
import 'line_detail.dart';
import 'say_button.dart';
import 'word_card.dart';

const _wrong = Color(0xFFE5484D);

/// One stage of a song's quiz: 10 to 12 questions of mixed kinds, then the missed ones again.
/// Reaching the end passes the stage, whatever the score. With a [kind], up to 10 questions of that
/// kind alone, which count for nothing.
class QuizSessionView extends StatefulWidget {
  final String songID;
  final int level;

  /// The one kind asked (유형별 보기); [level] 1 to 3 is then 하, 중 and 상.
  final QuizKind? kind;

  /// A review of a conquered song: questions of stage 1, 2 and 3 in that order. It changes no stage,
  /// score or conquest; it counts as a day of study.
  final bool review;

  /// For tests: the word lookup and the order of things.
  final Future<QuizLookup?> Function(List<LyricLine> lines, String target) words;
  final Random? rng;
  const QuizSessionView({super.key, required this.songID, required this.level, this.kind, this.review = false, this.words = quizLookup, this.rng});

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

  /// The questions answered so far (유형별 보기), and which of them is being looked at again.
  final _past = <_Shown>[];
  int? _back;
  _Shown? _live; // the question on turn, as it was left

  /// The small microphone by 확인: once on, it stays on from question to question. A speaking
  /// question has it on by itself, unless it was put off there. See [_tune].
  bool micOn = false, micBlocked = false, speakOff = false;

  /// The line's words said so far (speaking questions), as places in its tokens.
  Set<int> sung = {};
  bool _hearing = false;

  /// The question's own reading is still to come or sounding (J, L): the microphone waits until
  /// it is over, as listening at the same time cuts the sound off on the phone (QA #147).
  bool _voicePending = false;

  /// Taps on L's sound before 가사 보기: slow first, then the usual speed (QA #148).
  static const _empty = -1; // a place in [placed] whose word was taken out again
  List<int> _kept = const []; // chips placed by hand, that speech goes on from
  String _heardNow = '', _stale = ''; // what was heard, and how much of it was before an edit
  (List<String>, bool)? _meanwhile; // heard while a word was being dragged
  bool _dragging = false;
  Timer? _pause;

  /// L shows its line and translation only when asked to: it is heard first (QA, 2026-12-22).
  bool _peek = false;
  bool get _hidden => q.kind == QuizKind.echo && !_peek && !answered;

  /// A pause this long ends an answer that is mostly there.
  static const _breath = Duration(milliseconds: 900);

  /// 발음 under the words: on at first, then as the user last left it (this device).
  static const readingKey = 'quizShowReading';
  late bool showReading = context.readModel.prefs.getBool(readingKey) ?? true;
  Map<int, String> readings = {};

  /// 손맛 (QA #127): the quiz's sounds, on at first, then as the user last left them (this device).
  late bool sound = context.readModel.prefs.getBool(QuizSounds.prefKey) ?? true;
  int _shakes = 0; // a wrong answer shakes the question
  String? _cheer; // a word between questions: a run of right answers, half the stage
  bool _halfCheered = false;
  Timer? _cheerTimer;
  Map<String, String> wordReadings = {};

  /// 발음 of a whole line by its text, for lines shown as text (J's lines and choices).
  Map<String, String> lineReadings = {};
  String? _readingOfLine(String text) => showReading ? lineReadings[QuizBuilder.clean(text)] : null;
  /// 발음 of a word or a choice; a Japanese one in its dictionary form has none in the song's lines.
  String? _wordReading(String word) {
    final own = wordReadings[QuizBuilder.fold(word)];
    if (own != null || wordReadings.isEmpty || target != 'ko' || !_isJapanese(word)) return own;
    final ja = Dictionaries.instance.jaNow;
    return ja == null ? null : JaQuiz(ja).reading(word);
  }

  List<String> _hints = const []; // the song's lines, which the microphone then expects

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Speech.instance.busy.addListener(_onSpeaking);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    final model = context.readModel;
    // Japanese lines come parted into words (QA #129); the others as they are.
    final text = await quizText(model.collection.linesFor(widget.songID), model.readingsFor(widget.songID), target);
    if (!mounted) return;
    final lines = text.lines;
    readings = text.readings;
    for (final l in lines) {
      final reading = readings[l.index];
      if (reading == null) continue;
      for (final w in splitReading(l.text, reading) ?? const <WordReading>[]) {
        wordReadings.putIfAbsent(QuizBuilder.fold(QuizToken.of(w.word).word), () => QuizToken.of(w.reading).word);
      }
    }
    _hints = {for (final l in lines) if (l.text.trim().isNotEmpty) QuizToken.shown(l.text.trim())}.toList();
    lineReadings = {
      for (final l in lines)
        QuizBuilder.clean(l.text): ?readings[l.index],
    };
    setState(() => run = null);
    lookup ??= await widget.words(lines, target);
    if (!mounted) return;
    await _findGrammar(lines);
    if (!mounted) return;
    final kind = widget.kind;
    final questions = widget.review
        ? QuizBuilder.review(
            lines: lines,
            translations: model.translationsFor(widget.songID),
            readings: readings,
            saved: {for (final l in lines) if (model.collection.isSaved(widget.songID, l.index)) l.index},
            explained: {for (final l in lines) if (model.cachedExplanation(widget.songID, l.index) != null) l.index},
            lookup: lookup,
            target: target,
            canSpeak: true,
            rng: widget.rng,
            grammar: _grammar,
            grammarCards: _grammarCards,
          )
        : kind != null
        ? QuizBuilder.practice(
            lines: lines,
            translations: model.translationsFor(widget.songID),
            readings: readings,
            lookup: lookup,
            target: target,
            kind: kind,
            band: level - 1,
            rng: widget.rng,
          )
        : QuizBuilder.build(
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
            grammar: _grammar,
            grammarCards: _grammarCards,
          );
    setState(() {
      run = QuizRun(questions, rng: widget.rng);
      finished = false;
      conqueredNow = false;
      _startedAt = DateTime.now();
      _past.clear();
      _back = null;
      _halfCheered = false;
      _cheer = null;
      _clear();
    });
    _prepareVoice();
    _tune();
    _checkEnergy();
  }


  /// The grammar cards of the song's lines (G1, G2), where there is a finder for them.
  Map<int, List<GrammarHit>> _grammar = const {};
  List<GrammarCard> _grammarCards = const [];

  Future<void> _findGrammar(List<LyricLine> lines) async {
    final language = lines.map((l) => Dictionaries.grammarLanguage(l.text, target)).nonNulls.firstOrNull;
    if (language == null) return;
    // In tests the cards are there only when the test gave them: a file read would never end there.
    GrammarFinder? finder = Dictionaries.instance.grammarNow(language, target);
    if (finder == null && !Platform.environment.containsKey('FLUTTER_TEST')) {
      try {
        finder = await Dictionaries.instance.grammar(language, target);
      } catch (_) {
        return;
      }
    }
    if (finder == null || !mounted) return;
    final translations = context.readModel.translationsFor(widget.songID);
    String? before;
    final out = <int, List<GrammarHit>>{};
    for (final l in lines) {
      if (Dictionaries.grammarLanguage(l.text, target) == language) {
        final hits = finder.find(l.text, translation: translations[l.index], before: before);
        if (hits.isNotEmpty) out[l.index] = hits;
      }
      before = l.text;
    }
    _grammar = out;
    _grammarCards = finder.allCards;
  }

  /// What is written for each word of a writing question (W1, W2), and which one is being written.
  List<TextEditingController> _writes = [];
  final _writeFocus = <FocusNode>[];
  int _writing = 0;
  int? _writesOf; // the step they are for

  List<TextEditingController> _fieldsFor(QuizQuestion q) {
    if (_writesOf != _step) {
      for (final c in _writes) {
        c.dispose();
      }
      for (final f in _writeFocus) {
        f.dispose();
      }
      _writeFocus.clear();
      _writes = [for (final _ in q.typed) TextEditingController()];
      _writeFocus.addAll([for (final _ in q.typed) FocusNode()]);
      _writing = 0;
      _writesOf = _step;
    }
    return _writes;
  }

  bool get _writeChips => context.readModel.settings.quizWriteChips;
  void _clear() {
    _voicePending = false;
    _byVoice = false;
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
    _peek = false;
    _pause?.cancel();
  }

  @override
  void dispose() {
    Speech.instance.busy.removeListener(_onSpeaking);
    _speechTimer?.cancel();
    _voiceTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _pause?.cancel();
    _cheerTimer?.cancel();
    Haptics.cancel();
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

  bool _canDictate(QuizQuestion q) => q.isFill && (Dictionaries.covers(q.line, 'ko') || _isJapanese(q.line));

  /// Whether a word of the song has a card: one a dictionary covers, or a Japanese one read in Korean.
  bool _hasCard(String word) => Dictionaries.instance.opens(word, target, song: _hints, line: q.line) || target == 'ko' && _isJapanese(word);

  /// A sound starts or ends: the microphone steps aside for it, and comes back after (QA #147).
  void _onSpeaking() {
    _soundPlaying = Speech.instance.busy.value;
    _speechTimer?.cancel();
    // A sound that never says it ended lets the microphone back after [voiceWait].
    if (_soundPlaying) {
      _speechTimer = Timer(voiceWait, () {
        _soundPlaying = false;
        if (mounted) _tune();
      });
    }
    if (mounted) _tune();
  }

  bool _soundPlaying = false;
  Timer? _speechTimer;

  /// Points the microphone at the question on screen, or rests it when there is nothing to hear.
  Future<void> _tune() async {
    if (!mounted) return;
    final run = this.run;
    final open = run != null && !finished && _back == null && !run.done && !answered;
    // A sound playing (the line read aloud, a sound button): the microphone rests until it ends.
    if (_voicePending || _soundPlaying) {
      if (_hearing) {
        _hearing = false;
        Listening.instance.stop();
      }
      return;
    }
    if (!open || !(_speaks ? !speakOff : micOn && _canDictate(q))) {
      _hearing = false;
      return micOn ? Listening.instance.rest() : Listening.instance.stop();
    }
    final step = run.step;
    bool here() => mounted && _hearing && !finished && !run.done && run.step == step && !answered;
    _hearing = true;
    _heardNow = _stale = '';
    final ok = await Listening.instance.start(
      q.line,
      language: _spoken(q.line),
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
    // Tapped again while saying the line: the answer is taken as it is (QA, 2026-12-22).
    if (_speaks && !speakOff && !answered && (sung.isNotEmpty || _heardNow.isNotEmpty)) {
      final all = q.sungTokens;
      final ok = QuizBuilder.someOf([for (final i in all) q.tokens[i].word], [for (final (n, i) in all.indexed) if (sung.contains(i)) n]);
      if (ok) setState(() => sung = {...all});
      _answer(ok || q.kind == QuizKind.next);
      return;
    }
    setState(() {
      micBlocked = false;
      if (_speaks) {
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
    if (_speaks) {
      final heard = {...sung};
      for (final said in texts) {
        heard.addAll(q.sungIn(said));
      }
      setState(() => sung = heard);
      right = heard.length == q.sungTokens.length;
      final sungAll = q.sungTokens;
      near = QuizBuilder.someOf([for (final i in sungAll) q.tokens[i].word], [for (final (n, i) in sungAll.indexed) if (heard.contains(i)) n]);
    } else {
      final fresh = [for (final said in texts) QuizQuestion.saidAfter(_stale, said)];
      if (fresh.first.isEmpty) return;
      final tries = [for (final said in fresh) q.hear(said, kept: _kept)];
      right = tries.any((h) => h.right);
      near = tries.any((h) => h.near);
      // Words after a gap stay until something new is heard.
      if (!listEquals(tries.first.chips, _kept)) {
        setState(() => placed = tries.first.chips);
        _byVoice = true;
      }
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
    if (_speaks) {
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
    _kept = placed.takeWhile((i) => i != _empty).toList();
    _stale = _heardNow;
    _meanwhile = null;
    if (!_dragging) _checkIfRight();
  }

  void _checkIfRight() {
    if (answered) return;
    // Every blank filled by hand and still wrong is wrong at once; not when the microphone filled
    // some, since it may have misheard (QA 12/29).
    if (_single ? _answerGiven : _isRight || _allFilled && !_byVoice) _check();
  }

  /// Every blank has a word.
  bool get _allFilled => q.isFill && placed.length >= q.slots.length && !placed.contains(_empty);

  /// What the microphone heard filled some of the answer in.
  bool _byVoice = false;

  /// The question is answered by saying its line: a speaking kind, or a next line picked right (J).
  bool get _speaks => speakingKinds.contains(q.kind) || q.kind == QuizKind.next && option != null && q.checkOption(option!);

  /// One tap is the whole answer, so right or wrong it is taken at once. Where words are put in
  /// order, a wrong one can still be mended.
  bool get _single => const {QuizKind.blank, QuizKind.meaning, QuizKind.listenBlank, QuizKind.grammarMeaning, QuizKind.grammarFind}.contains(q.kind);
  bool get _answerGiven => q.isWrite ? _fieldsFor(q).any((c) => c.text.trim().isNotEmpty) : (q.isFill ? placed.any((i) => i != _empty) : option != null);
  bool get _isRight => q.isWrite
      ? [for (final (n, c) in _fieldsFor(q).indexed) q.gradeWritten(n, c.text)].every((g) => g != WrittenGrade.wrong)
      : (q.isFill ? q.checkWords([for (var n = 0; n < placed.length; n++) _wordAt(n) ?? '']) : option != null && q.checkOption(option!));
  /// The word put in blank [n], if any.
  String? _wordAt(int n) => n < placed.length && placed[n] != _empty ? q.chips[placed[n]] : null;

  void _dropped() {
    _dragging = false;
    if (!mounted) return;
    _checkIfRight();
    if (_meanwhile case final m? when !answered) _hear(m.$1, m.$2);
    _meanwhile = null;
  }

  QuizQuestion get q => _back == null ? run!.question : _past[_back!].q!;
  bool get answered => right != null || leftSpeaking;

  void _answer(bool ok, {bool retry = true}) {
    // A question costs one energy; a mistake asked again is free (레벨제도 확정안, 2026-12-22).
    final paid = !run!.isRetry;
    setState(() {
      run!.answer(ok, retry: retry);
      right = ok;
      if (!ok) _shakes++;
    });
    final model = context.readModel;
    if (paid) model.spendEnergy();
    _feel(ok);
    // A run of right answers in the stage gives some back.
    final gift = ok ? Energy.streakGifts[run!.combo] : null;
    if (gift != null) {
      model.giveEnergy(gift);
      Haptics.light();
      _say(tr('{0}번 연속 정답! 에너지 +{1}', [run!.combo, gift]));
    }
    _pause?.cancel();
    _tune();
  }

  void _check() => _answer(_isRight);

  void _play(QuizSound s) {
    if (sound) QuizSounds.instance.play(s);
  }

  /// 손맛: every answer is felt and heard; a run of five, and half the stage, get a word too.
  void _feel(bool ok) {
    final run = this.run!;
    final streak = ok && run.combo > 0 && run.combo % 5 == 0;
    final half = !_halfCheered && widget.kind == null && run.progress >= 0.5 && run.progress < 1;
    if (streak) {
      Haptics.streak();
      _play(QuizSound.streak);
      _say(tr('{0}번 연속 정답!', [run.combo]));
    } else {
      ok ? Haptics.success() : Haptics.wrong();
      _play(ok ? QuizSound.right : QuizSound.wrong);
    }
    if (half) {
      _halfCheered = true;
      if (!streak) _say(tr('절반 왔어요! 계속 가볼까요?'));
    }
  }

  void _say(String cheer) {
    _cheerTimer?.cancel();
    setState(() => _cheer = cheer);
    _cheerTimer = Timer(const Duration(milliseconds: 1600), () {
      if (mounted) setState(() => _cheer = null);
    });
  }

  void _setSound(bool on) {
    setState(() => sound = on);
    context.readModel.prefs.setBool(QuizSounds.prefKey, on);
    if (on) QuizSounds.instance.play(QuizSound.right);
  }

  /// To the next question, or the end.
  void goOn() {
    if (_back != null) return _look(_back! + 1);
    setState(() {
      if (widget.kind != null) _past.add(_shown(q));
      leftSpeaking ? run!.skipSpeaking() : run!.next();
      _clear();
    });
    _finishIfDone();
    _prepareVoice();
    _tune();
    _checkEnergy();
  }

  /// No energy for a new question: the energy sheet, and the quiz ends unless some was got.
  Future<void> _checkEnergy() async {
    final run = this.run;
    if (run == null || finished || run.done || run.isRetry || context.readModel.energy > 0) return;
    await showEnergySheet(context, source: 'out_of_energy');
    if (mounted && context.readModel.energy <= 0) Navigator.of(context).maybePop();
  }

  _Shown _shown(QuizQuestion? q) =>
      (q: q, placed: placed, option: option, right: right, sung: sung, number: run!.number, step: run!.step, retry: q != null && run!.isRetry);

  /// To question [i] of those answered, as it was left, or back to the one on turn.
  void _look(int i) {
    if (_back == null) _live = _shown(null);
    _pause?.cancel();
    setState(() {
      final at = i < _past.length ? _past[i] : _live!;
      _back = i < _past.length ? i : null;
      placed = at.placed;
      option = at.option;
      right = at.right;
      sung = at.sung;
      _kept = placed.takeWhile((i) => i != _empty).toList();
    });
    _tune();
  }

  /// Without its other kinds a quiz of speaking lets one question go, not all of them.
  void _skipOne() {
    setState(() {
      run!.skip();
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
    if (widget.kind != null) {
      _play(QuizSound.win);
      setState(() => finished = true); // only tried out: nothing is kept
      return;
    }
    if (widget.review) {
      model.quiz.recordReview(widget.songID);
      model.recordQuizActivity(); // a day of study; no stage changes
      Haptics.win();
      _play(QuizSound.win);
      setState(() => finished = true);
      return;
    }
    model.recordQuizActivity();
    model.quiz.recordRun(widget.songID, level, combo: run.bestCombo, seconds: took.inSeconds);
    final conquered = model.passQuizLevel(widget.songID, level, score: run.score);
    Haptics.win();
    _play(QuizSound.win);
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
    final mini = context.model.settings.quizMiniPlayer && song != null;
    final Widget body;
    if (song == null || (run != null && !finished && run.done)) {
      body = Center(child: Text(tr('이 노래로는 퀴즈를 만들 수 없어요'), style: TextStyle(color: t.textSecondary)));
    } else if (run == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (finished && _back == null) {
      body = _result(t);
    } else {
      body = _question(t, run);
    }
    return PopScope(
      canPop: !_underWay,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: mini
          ? Scaffold(
              body: SafeArea(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  QuizMiniPlayer(song: song, subtitle: '${song.artist} · ${widget.review ? tr('복습') : tr('{0}단계', [level])}'),
                  // X, the bar and the energy under the player; 발음 보기 went beside the question.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 14, 14, 4),
                    child: Row(children: [
                      IconButton(tooltip: tr('닫기'), icon: const Icon(Icons.close), onPressed: _close),
                      Expanded(child: run != null && !finished ? _Progress(value: run.bar, combo: run.combo, inline: true) : const SizedBox()),
                      const SizedBox(width: 10),
                      const EnergyChip(),
                    ]),
                  ),
                  Expanded(child: body),
                ]),
              ),
            )
          : Scaffold(
        appBar: AppBar(
          leading: IconButton(tooltip: tr('닫기'), icon: const Icon(Icons.close), onPressed: _close),
          title: Text(widget.review ? tr('복습') : widget.kind == null ? tr(QuizBuilder.levelTitles[level - 1]) : '${quizKindLabel(widget.kind!)} · ${quizBandLabel(level - 1)}', style: const TextStyle(fontSize: 15)),
          actions: [
            // The energy left, top right as in the tabs (레벨제도 확정안, 2026-12-22).
            const Padding(padding: EdgeInsets.only(right: 2), child: EnergyChip()),
            IconButton(
              tooltip: sound ? tr('효과음 끄기') : tr('효과음 켜기'),
              icon: Icon(sound ? Icons.volume_up_rounded : Icons.volume_off_rounded, size: 22, color: sound ? t.textPrimary : t.textTertiary),
              onPressed: () => _setSound(!sound),
            ),
            if ((!finished || _back != null) && readings.isNotEmpty)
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
        QuizKind.idiom => tr('숙어를 완성하세요'),
        QuizKind.listen => tr('듣고 가사를 순서대로 놓으세요'),
        QuizKind.echo => tr('듣고 따라 말해 보세요'),
        QuizKind.next => tr('다음에 오는 가사를 골라 소리 내어 말해 보세요'),
    QuizKind.listenBlank => tr('듣고 빈칸에 들어갈 단어를 고르세요'),
    QuizKind.grammarMeaning => tr('이 부분은 무슨 뜻일까요?'),
    QuizKind.grammarFind => tr('이 문법이 쓰인 곳을 누르세요'),
    QuizKind.write => tr('빈칸에 들어갈 단어를 쓰세요'),
    QuizKind.dictate => tr('듣고 빈칸을 받아 쓰세요'),
    QuizKind.multiBlank => tr('줄마다 빈칸을 채우세요'),
      };

  Widget _question(AppTheme t, QuizRun run) {
    final q = this.q;
    // Any answer can be checked, also a short one.
    final ready = _answerGiven;
    final self = q.kind == QuizKind.pairs || q.kind == QuizKind.multiBlank || speakingKinds.contains(q.kind) || q.kind == QuizKind.next; // answers itself, no check button
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!context.model.settings.quizMiniPlayer) _Progress(value: run.bar, combo: run.combo),
      if (widget.kind != null) _placeRow(t, run),
      Expanded(
        child: Stack(children: [
          Positioned.fill(child: _Shake(trigger: _shakes, child: _questionList(t, run, q))),
          // A word between questions, over the top of the question.
          Positioned(
            top: 8,
            left: 0,
            right: 0,
            child: IgnorePointer(
              child: Center(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  transitionBuilder: (child, a) =>
                      ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack), child: FadeTransition(opacity: a, child: child)),
                  child: _cheer == null ? const SizedBox.shrink() : _CheerBadge(_cheer!, key: ValueKey(_cheer)),
                ),
              ),
            ),
          ),
        ]),
      ),
      if (leftSpeaking)
        _leftPanel(t)
      else if (answered)
        _feedback(t, q)
      else if (!self)
        _checkBar(t, q, ready),
    ]);
  }

  Widget _questionList(AppTheme t, QuizRun run, QuizQuestion q) => ListView(
          key: ValueKey((_back, _step)),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          children: [
            if (q.kind == QuizKind.build && widget.kind == null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(children: [
                  Icon(Icons.local_fire_department_rounded, size: 16, color: t.gold),
                  const SizedBox(width: 4),
                  Text(tr('어려운 문제'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.gold)),
                ]),
              ),
            if (_back == null ? run.isRetry : _past[_back!].retry)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(children: [
                  Icon(Icons.replay_rounded, size: 16, color: t.gold),
                  const SizedBox(width: 4),
                  Text(tr('아까 틀린 문제예요'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.gold)),
                ]),
              ),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Text(_title(q.kind), style: TextStyle(fontSize: 20, height: 28 / 20, fontWeight: FontWeight.w700, color: t.textPrimary))),
              // With the mini player the top bar is gone: the sound and 발음 switches come here.
              if (context.model.settings.quizMiniPlayer) ...[
                IconButton(
                  tooltip: sound ? tr('효과음 끄기') : tr('효과음 켜기'),
                  visualDensity: VisualDensity.compact,
                  icon: Icon(sound ? Icons.volume_up_rounded : Icons.volume_off_rounded, size: 20, color: sound ? t.textSecondary : t.textTertiary),
                  onPressed: () => _setSound(!sound),
                ),
                if (readings.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: _ReadingSwitch(on: showReading, onChanged: _setReading)),
              ],
            ]),
            const SizedBox(height: 20),
            if (q.translation != null && q.translationFirst && !_hidden) ...[
              _TranslationCard(_translation(t, q, TextStyle(fontSize: 16, height: 23 / 16, color: t.textPrimary))),
              const SizedBox(height: 24),
            ],
            ..._body(t, q),
          ],
        );

  int get _step => _back == null ? run!.step : _past[_back!].step;

  /// 유형별 보기: which question this is, its Lv., and the way back to the ones before.
  Widget _placeRow(AppTheme t, QuizRun run) {
    final before = (_back ?? _past.length) - 1;
    final number = _back == null ? run.number : _past[_back!].number;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 20, 0),
      child: Row(children: [
        TextButton.icon(
          onPressed: before < 0 ? null : () => _look(before),
          style: TextButton.styleFrom(foregroundColor: t.textPrimary, disabledForegroundColor: t.textTertiary.withValues(alpha: 0.5)),
          icon: const Icon(Icons.chevron_left_rounded, size: 20),
          label: Text(tr('이전 문제')),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            ['$number / ${run.count}', if (q.lv case (final from, final to)?) quizLv(from, to)].join('  ·  '),
            textAlign: TextAlign.end,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: t.textSecondary),
          ),
        ),
      ]),
    );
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
                icon: Icon(Icons.record_voice_over_rounded, size: 24, color: micOn ? t.brandInk : t.textPrimary),
                onPressed: _toggleMic,
              ),
              const SizedBox(width: 10),
            ],
            // Where a tap answers, only a word that was said still needs it.
            if (!_single || ready) Expanded(child: PrimaryButton(tr('확인'), onPressed: ready ? _check : null)),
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
                speakOff ? Icon(Icons.record_voice_over_rounded, size: 28, color: t.textPrimary) : _Wave(color: t.brandInk, height: 36, bars: 7),
                const SizedBox(width: 14),
                Text(speakOff ? tr('눌러서 말하기') : tr('듣고 있어요'),
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: speakOff ? t.textPrimary : t.brandInk)),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 24),
        q.kind == QuizKind.next
            ? TextButton(onPressed: () => _answer(true), child: Text(tr('말하지 않고 넘어가기'), style: TextStyle(color: t.textTertiary)))
            : widget.kind == null
            ? TextButton(onPressed: _leaveSpeaking, child: Text(tr('지금은 말할 수 없어요'), style: TextStyle(color: t.textTertiary)))
            : TextButton(onPressed: _skipOne, child: Text(tr('이 문제 넘어가기'), style: TextStyle(color: t.textTertiary))),
      ]);

  /// The small dictionary card for a word of the question. [of] is the other language's side of
  /// the line, which picks the meaning.
  void _card(String word, String before, Offset at, {required String? of, required int index}) {
    if (target == 'ko' && _isJapanese(word)) {
      unawaited(_japaneseCard(word, QuizToken.shown(before), at, of: of, index: index));
      return;
    }
    showWordCard(context,
        at: at, word: word, before: QuizToken.shown(before), target: target, translation: of, songID: widget.songID, index: index, compact: true);
  }

  /// The card of a Japanese piece (君に): of its word, read in the line.
  Future<void> _japaneseCard(String piece, String before, Offset at, {required String? of, required int index}) async {
    final text = q.line.startsWith('$before$piece') ? q.line : '$before$piece';
    final JaWord? word;
    try {
      word = (await Dictionaries.instance.ja()).headIn(text, before.length, before.length + piece.length);
    } catch (_) {
      return;
    }
    if (!mounted || word == null) return;
    await showWordCard(context,
        at: at,
        word: word.surface,
        target: target,
        translation: of,
        songID: widget.songID,
        index: index,
        compact: true,
        language: 'ja',
        cards: Dictionaries.instance.japaneseCard(text, word.start));
  }

  /// The translation, the asked words coloured in it; each of its words opens its card too.
  Widget _translation(AppTheme t, QuizQuestion q, TextStyle style) => _Words(
        q.translation!,
        style: style,
        marks: _answerSpans,
        target: target,
        // a translation's words are the reader's own: no card
        hasCard: target == 'es' || target == 'en' || target == 'ja' ? (_) => false : null,
        onTap: (w, before, at) => _card(w, before, at, of: q.line, index: q.lineIndex),
      );

  List<Widget> _body(AppTheme t, QuizQuestion q) => switch (q.kind) {
        QuizKind.blank || QuizKind.blanks || QuizKind.half || QuizKind.build || QuizKind.idiom => [_sentence(t, q), const SizedBox(height: 32), _chips(q)],
    QuizKind.listen || QuizKind.listenBlank => [_again(t, q.line), const SizedBox(height: 16), _sentence(t, q), const SizedBox(height: 32), _chips(q)],
    QuizKind.write || QuizKind.dictate => [
      if (q.kind == QuizKind.dictate) ...[_again(t, q.line), const SizedBox(height: 16)],
      _sentence(t, q),
      const SizedBox(height: 28),
      _writePanel(t, q),
    ],
    QuizKind.grammarMeaning => [_sentence(t, q, marked: q.marked.contains), const SizedBox(height: 28), ..._options(q)],
    QuizKind.grammarFind => [
      Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(12)),
        child: Text(
          q.prompt,
          style: TextStyle(fontSize: 22, height: 30 / 22, fontWeight: FontWeight.w800, color: t.textPrimary),
        ),
      ),
      const SizedBox(height: 28),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final (i, o) in q.options.indexed)
            _Chip(
              o,
              look: !answered
                  ? _ChipLook.idle
                  : (q.marked.contains(i) ? _ChipLook.right : (option == o && !q.checkOption(o) ? _ChipLook.wrong : _ChipLook.dim)),
              onTap: answered ? null : () => _edit(() => option = o),
            ),
        ],
      ),
    ],
        QuizKind.next => [
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
              decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(12)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final b in q.before) ...[
                      Text(b, style: TextStyle(fontSize: 17, height: 25 / 17, color: t.textSecondary)),
                      if (_readingOfLine(b) case final r?) Text(r, style: TextStyle(fontSize: 12, height: 16 / 12, color: t.textTertiary)),
                    ],
                  ]),
                ),
                SoundButtons(q.before.join('\n'), voice: _voice, language: _spoken(q.before.join('\n')), color: t.textPrimary),
              ]),
            ),
            const SizedBox(height: 10),
            Icon(Icons.arrow_downward_rounded, color: t.textTertiary),
            const SizedBox(height: 10),
            for (final o in q.options)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _Chip(
                  o,
                  wide: true,
                  reading: _readingOfLine(o),
                  look: option == null
                      ? _ChipLook.idle
                      : (o == q.answer ? (option == o ? _ChipLook.picked : (answered ? _ChipLook.right : _ChipLook.dim)) : (option == o ? _ChipLook.wrong : _ChipLook.dim)),
                  onTap: option != null || answered ? null : () => _pickNext(o),
                ),
              ),
            if (_speaks && !answered) ...[const SizedBox(height: 24), _speakPanel(t)],
          ],
        QuizKind.multiBlank => [
            _RowsBoard(
              key: ValueKey(_step),
              rows: q.rows,
              over: answered,
              onDone: (slips) => _answer(slips == 0),
            ),
          ],
        QuizKind.pairs => [
            _PairsBoard(
              pairs: q.pairs,
              voice: _voice,
              language: _spoken,
              readings: showReading ? {...wordReadings, for (final (w, _) in q.pairs) QuizBuilder.fold(w): ?_wordReading(w)} : const {},
              rng: widget.rng,
              over: answered,
              // The board is finished either way, so a slip doesn't bring all of it back.
              onDone: (slips) => _answer(slips == 0, retry: false),
            ),
          ],
        QuizKind.meaning => [
            Builder(builder: (context) {
              final big = Text(q.prompt,
                  style: TextStyle(fontSize: 30, height: 38 / 30, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: t.textPrimary));
              final i = _asked.firstOrNull;
              if (i == null || !_hasCard(q.prompt)) return big;
              return Align(
                alignment: Alignment.centerLeft,
                child: GestureDetector(
                  onTapUp: (d) =>
                      _card(q.tokens[i].raw, QuizQuestion.textUpTo(q.tokens, i), d.globalPosition, of: q.translation, index: q.lineIndex),
                  child: big,
                ),
              );
            }),
            if (showReading && _wordReading(q.prompt) != null)
              Text(_wordReading(q.prompt)!, style: TextStyle(fontSize: 14, color: t.textTertiary)),
            const SizedBox(height: 10),
            _boldLine(t, q),
            const SizedBox(height: 28),
            ..._options(q),
          ],
        QuizKind.echo when _hidden => [
            _heard(t, q.line),
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                onPressed: () => setState(() => _peek = true),
                icon: const Icon(Icons.visibility_outlined, size: 18),
                label: Text(tr('가사 보기')),
              ),
            ),
            const SizedBox(height: 24),
            _speakPanel(t),
          ],
        QuizKind.speak || QuizKind.echo => [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: _sentence(t, q)),
              if (!answered)
                SoundButtons(q.line, voice: _voice, language: _spoken(q.line), color: t.textPrimary),
            ]),
            const SizedBox(height: 40),
            if (!answered) _speakPanel(t),
          ],
      };

  /// The line as a sound only (L, before 가사 보기): its wave moves while it plays, a tap plays it again.
  Widget _heard(AppTheme t, String text) => Row(children: [
        Expanded(
          child: Semantics(
            button: true,
            label: tr('다시 듣기'),
            excludeSemantics: true,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              // The usual speed; the turtle beside it is the slow one (QA #148).
              onTap: () => Speech.instance.say(text, voice: _voice, language: _spoken(text)),
              child: Container(
                height: 88,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                decoration: BoxDecoration(
                  color: t.brand.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: t.brand.withValues(alpha: 0.5), width: 1.5),
                ),
                // It moves from the tap on, while the sound is still being made (QA 12/29).
                child: ValueListenableBuilder(
                  valueListenable: Speech.instance.pending,
                  builder: (_, now, _) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.volume_up_rounded, size: 30, color: t.brandInk),
                    const SizedBox(width: 14),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SoundWave(color: t.brandInk, height: 40, bars: 15, playing: now != null && now.$1 == text.trim() && !now.$2),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        SlowButton(text, voice: _voice, language: _spoken(text), color: t.brandInk, size: 88),
      ]);

  /// The line read aloud again (K): one button in two, as Duolingo has it (QA 12/29).
  Widget _again(AppTheme t, String text) => Align(
        alignment: Alignment.centerLeft,
        child: SoundButtons(text, voice: _voice, language: _spoken(text), color: t.brandInk, big: true),
      );

  /// J: the right line is then said; a wrong one is the answer.
  void _pickNext(String o) {
    Haptics.tap();
    setState(() => option = o);
    if (!q.checkOption(o)) return _answer(false);
    _play(QuizSound.right);
    _tune();
  }

  /// The line with the asked word in bold, where its meaning comes from, with its 발음.
  Widget _boldLine(AppTheme t, QuizQuestion q) => _sentence(t, q, size: 16, bold: (i) => _asked.contains(i));

  /// The question's line, some words marked, every word opening its card.
  Widget _lyric(QuizQuestion q, {required TextStyle style, required bool Function(int token) mark, TextStyle? markStyle}) => _Words(
        q.parted,
        style: style,
        marks: [
          for (final (i, w) in q.tokens.indexed)
            if (mark(i))
              if (QuizQuestion.textUpTo(q.tokens, i).length + w.prefix.length case final at) (at, at + w.word.length),
        ],
        markStyle: markStyle,
        target: target,
        hasCard: _hasCard,
        onTap: (w, before, at) => _card(w, before, at, of: q.translation, index: q.lineIndex),
      );

  /// The line's 발음, word by word, or null when it is off or doesn't pair.
  List<WordReading>? _lineReading(QuizQuestion q) {
    final r = showReading ? readings[q.lineIndex] : null;
    final parts = r == null ? null : splitReading(q.parted, r);
    return parts?.length == q.tokens.length ? parts : null;
  }

  /// The line with its blanks; the other words open the word card. A blank's 발음 comes with the
  /// answer.
  Widget _sentence(AppTheme t, QuizQuestion q, {double size = 22, bool Function(int token)? bold, bool Function(int token)? marked}) {
    final sounds = _lineReading(q);
    final style = TextStyle(fontSize: size, height: 1.4, color: bold == null ? t.textPrimary : t.textSecondary);
    final small = TextStyle(fontSize: 12, height: 16 / 12, color: t.textTertiary);
    final strong = TextStyle(fontWeight: FontWeight.w700, color: t.textPrimary), said = TextStyle(fontWeight: FontWeight.w700, color: t.brandInk);
    final words = Wrap(spacing: 6, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.end, children: [
      for (final (i, w) in q.tokens.indexed)
        Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (q.slots.contains(i) || q.typed.contains(i))
            Row(mainAxisSize: MainAxisSize.min, children: [
              if (w.prefix.isNotEmpty) Text(w.prefix, style: style),
                    q.typed.contains(i) ? _typedBox(t, q, q.typed.indexOf(i)) : _blank(t, q, q.slots.indexOf(i)),
              if (w.suffix.isNotEmpty) Text(w.suffix, style: style),
            ])
              else if (marked?.call(i) ?? false)
                Container(
                  decoration: BoxDecoration(color: t.marker, borderRadius: BorderRadius.circular(4)),
                  child: _lineWord(t, q, i, style.merge(strong)),
                )
          else
            _lineWord(t, q, i, sung.contains(i) ? style.merge(said) : (bold?.call(i) ?? false ? style.merge(strong) : style)),
              if (sounds != null)
                Text(
                  q.slots.contains(i) ? _blankReading(q, q.slots.indexOf(i), sounds[i].reading) : (q.typed.contains(i) && !answered ? '' : sounds[i].reading),
                  style: small,
                ),
        ]),
    ]);
    // A 발음 that doesn't pair word by word goes under the whole line, unless it would tell a blank:
    // then once the line is all there.
    final whole = showReading && sounds == null && (q.slots.isEmpty && q.typed.isEmpty || answered) ? readings[q.lineIndex] : null;
    if (whole == null) return words;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [words, const SizedBox(height: 2), Text(whole, style: small)]);
  }

  Widget _lineWord(AppTheme t, QuizQuestion q, int i, TextStyle style) {
    final word = q.tokens[i].raw;
    if (!_hasCard(word)) return Text(word, style: style);
    return GestureDetector(
      onTapUp: (d) => _card(word, QuizQuestion.textUpTo(q.tokens, i), d.globalPosition, of: q.translation, index: q.lineIndex),
      child: Text(word,
          style: style.copyWith(decoration: TextDecoration.underline, decorationStyle: TextDecorationStyle.dotted, decorationColor: t.textTertiary)),
    );
  }

  /// What blank [n] shows: the word put there, also after a wrong answer, so it can be held against
  /// the line in the feedback. A lone blank ends with the right word; its chip shows the wrong pick.
  String? _shownAt(QuizQuestion q, int n) => answered && (right! || q.slots.length == 1) ? q.slotWords[n] : _wordAt(n);

  String _blankReading(QuizQuestion q, int n, String ofAnswer) {
    final shown = _shownAt(q, n);
    if (!answered || shown == null) return '';
    return QuizBuilder.same(shown, q.slotWords[n]) ? ofAnswer : _wordReading(shown) ?? '';
  }

  /// Every blank starts the same width, so it doesn't tell the word's length. Tapping a filled one
  /// empties it. Filled blanks can be dragged onto each other to change places.
  Widget _blank(AppTheme t, QuizQuestion q, int n) {
    final word = _shownAt(q, n);
    final next = placed.contains(_empty) ? placed.indexOf(_empty) : placed.length;
    final ink = answered && (word == null || !QuizBuilder.same(word, q.slotWords[n])) ? _wrong : t.brand;
    final line = answered ? ink : (n == next ? t.brandInk : t.textTertiary);
    final box = GestureDetector(
      onTap: answered || word == null ? null : () => _edit(() {
                final left = [...placed]..[n] = _empty;
                while (left.isNotEmpty && left.last == _empty) {
                  left.removeLast();
                }
                placed = left;
              }),
      child: Container(
        constraints: const BoxConstraints(minWidth: 72),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: !answered ? t.surfaceRaised : ink.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(8),
          border: Border(bottom: BorderSide(color: line, width: 2)),
        ),
        child: Text(
          word ?? ' ',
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

  /// A word to write (W1, W2): what is written so far, then the right word, coloured by how it went.
  Widget _typedBox(AppTheme t, QuizQuestion q, int n) {
    final fields = _fieldsFor(q);
    final written = fields[n].text.trim();
    final grade = answered ? q.gradeWritten(n, written) : null;
    final ink = switch (grade) {
      WrittenGrade.right => t.brand,
      WrittenGrade.nearly => t.gold,
      WrittenGrade.wrong => _wrong,
      null => t.brand,
    };
    final now = !answered && n == _writing;
    return GestureDetector(
      onTap: answered
          ? null
          : () {
              setState(() => _writing = n);
              if (!_writeChips) _writeFocus[n].requestFocus();
            },
      child: Container(
        constraints: const BoxConstraints(minWidth: 72),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: !answered ? t.surfaceRaised : ink.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(8),
          border: Border(bottom: BorderSide(color: answered ? ink : (now ? t.brandInk : t.textTertiary), width: 2)),
        ),
        child: Text(
          answered ? q.typedWords[n] : (written.isEmpty ? ' ' : written),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 20, height: 1.4, fontWeight: FontWeight.w700, color: t.textPrimary),
        ),
      ),
    );
  }

  /// Where the words are written: by keyboard, or from letters (W1) or words (W2) to tap. A button
  /// switches between the two and the setting keeps it (설정 → 실험중 → 쓰기 문제).
  Widget _writePanel(AppTheme t, QuizQuestion q) {
    final fields = _fieldsFor(q);
    final chips = _writeChips;
    void typed() {
      setState(() {});
    }

    final Widget input;
    if (answered) {
      // What was written, where it wasn't the word.
      final off = [
        for (final (n, c) in fields.indexed)
          if (q.gradeWritten(n, c.text) != WrittenGrade.right) (n, c.text.trim(), q.gradeWritten(n, c.text)),
      ];
      input = off.isEmpty
          ? const SizedBox.shrink()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('내가 쓴 답'),
                  style: TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, color: t.textTertiary),
                ),
                const SizedBox(height: 4),
                for (final (n, w, g) in off)
                  Text(
                    '${w.isEmpty ? '—' : w}  →  ${q.typedWords[n]}${g == WrittenGrade.nearly ? '  (${tr('철자 확인')})' : ''}',
                    style: TextStyle(fontSize: 16, height: 24 / 16, color: g == WrittenGrade.nearly ? t.gold : _wrong, fontWeight: FontWeight.w600),
                  ),
              ],
            );
    } else if (!chips) {
      input = Column(
        children: [
          for (final (n, c) in fields.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: TextField(
                controller: c,
                focusNode: _writeFocus[n],
                autofocus: n == 0,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: n + 1 < fields.length ? TextInputAction.next : TextInputAction.done,
                style: TextStyle(fontSize: 18, color: t.textPrimary),
                decoration: InputDecoration(
                  hintText: fields.length > 1 ? tr('{0}번째 단어', [n + 1]) : tr('단어를 쓰세요'),
                  filled: true,
                  fillColor: t.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: t.stroke),
                  ),
                ),
                onTap: () => setState(() => _writing = n),
                onChanged: (_) => typed(),
                onSubmitted: (_) {
                  if (n + 1 < fields.length) {
                    setState(() => _writing = n + 1);
                    _writeFocus[n + 1].requestFocus();
                  } else if (_answerGiven) {
                    _check();
                  }
                },
              ),
            ),
        ],
      );
    } else {
      // W1: letters, added to the word in order; W2: words, each to the next place.
      final letters = q.kind == QuizKind.write;
      final used = [...q.chips];
      input = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in used)
                _Chip(
                  c,
                  look: _ChipLook.idle,
                  onTap: () => setState(() {
                    final f = fields[_writing.clamp(0, fields.length - 1)];
                    if (letters) {
                      f.text += c;
                    } else {
                      f.text = c;
                      if (_writing + 1 < fields.length) _writing++;
                    }
                  }),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => setState(() {
                final f = fields[_writing.clamp(0, fields.length - 1)];
                if (f.text.isNotEmpty) {
                  f.text = letters ? f.text.substring(0, f.text.length - 1) : '';
                } else if (!letters && _writing > 0) {
                  _writing--;
                  fields[_writing].text = '';
                }
              }),
              icon: const Icon(Icons.backspace_outlined, size: 18),
              label: Text(tr('지우기')),
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        input,
        if (!answered)
          Center(
            child: TextButton(
              onPressed: () {
                FocusScope.of(context).unfocus();
                context.readModel.updateSettings((x) => x.quizWriteChips = !chips);
                setState(() {});
              },
              child: Text(chips ? tr('키보드로 풀기') : tr('키보드 없이 풀기'), style: TextStyle(fontSize: 13, color: t.textTertiary)),
            ),
          ),
      ],
    );
  }

  /// A placed word that can be picked up and is a place to bring another to.
  Widget _draggable({required int chip, required Widget feedback, required Widget child, required ValueChanged<int> onDrop}) =>
      DragTarget<int>(
        key: ValueKey('placed $chip'),
        onWillAcceptWithDetails: (d) => d.data != chip && placed.contains(d.data) && !answered,
        onAcceptWithDetails: (d) => onDrop(d.data),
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
          child: over.isNotEmpty ? Opacity(opacity: 0.6, child: child) : child,
        ),
      );

  Widget _chips(QuizQuestion q) {
    // After the answer the right words show green once each, a wrong pick red. Where the order counts,
    // a wrong answer is told in the blanks.
    final inBlanks = answered && !right! && q.slots.length > 1;
    final rightChips = <int>{};
    if (answered) {
      for (final w in q.slotWords) {
        for (final (i, c) in q.chips.indexed) {
          if (QuizBuilder.same(c, w) && rightChips.add(i)) break;
        }
      }
    }
    final single = q.kind == QuizKind.blank || q.kind == QuizKind.listenBlank;
    return Wrap(spacing: 10, runSpacing: 10, children: [
      for (final (i, c) in q.chips.indexed)
        _Chip(
          c,
          reading: showReading ? _wordReading(c) : null,
          look: answered
              ? (inBlanks
                  ? (placed.contains(i) ? _ChipLook.gone : _ChipLook.dim)
                  : (rightChips.contains(i) ? _ChipLook.right : (placed.contains(i) ? _ChipLook.wrong : _ChipLook.dim)))
              : (placed.contains(i) ? (single ? _ChipLook.picked : _ChipLook.gone) : _ChipLook.idle),
          onTap: answered || (placed.contains(i) && !single)
              ? null
              : () => _edit(() {
                    if (single) {
                      placed = [i];
                    } else if (placed.contains(_empty)) {
                      placed = [...placed]..[placed.indexOf(_empty)] = i;
                    } else if (placed.length < q.slots.length) {
                      placed = [...placed, i];
                    }
                  }),
        ),
    ]);
  }

  /// The meanings, two by two (QA, 2026-12-22).
  List<Widget> _options(QuizQuestion q) {
    Widget one(String o) => _Chip(
          o,
          wide: true,
          look: !answered
              ? (option == o ? _ChipLook.picked : _ChipLook.idle)
              : (o == q.answer ? _ChipLook.right : (option == o ? _ChipLook.wrong : _ChipLook.dim)),
          onTap: answered ? null : () => _edit(() => option = o),
        );
    return [
      for (var i = 0; i < q.options.length; i += 2)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: one(q.options[i])),
              const SizedBox(width: 10),
              Expanded(child: i + 1 < q.options.length ? one(q.options[i + 1]) : const SizedBox()),
            ]),
          ),
        ),
    ];
  }

  // ── The feedback ──

  /// What the dictionary says of the line's word [i], read in the line.
  QuizWord? _info(int i) => lookup?.call(q.tokens[i].word, q.translation, QuizQuestion.textUpTo(q.tokens, i));

  /// The slots filled with another word.
  List<int> get _missed => [
        for (final (n, w) in q.slotWords.indexed)
          if (!QuizBuilder.same(w, _wordAt(n) ?? '')) n,
      ];

  bool get _asksWords => q.kind == QuizKind.blank || q.kind == QuizKind.blanks || q.kind == QuizKind.listenBlank;
  /// The words the question is about.
  List<int> get _asked => q.isWrite
      ? [
          for (final i in q.typed)
            if (lookup?.call(q.tokens[i].word, q.translation) != null) i,
        ]
      : _asksWords
      ? q.slots
      : (q.kind == QuizKind.meaning ? q.tokens.indexed.where((t) => QuizBuilder.same(t.$2.word, q.prompt)).map((t) => t.$1).take(1).toList() : const []);

  /// The words the feedback explains: all that were asked, each once.
  List<int> get _explained {
    final seen = <String>{};
    return [
      for (final i in _asked)
        if (_info(i) case final info? when info.meanings.isNotEmpty && seen.add(info.headword)) i,
    ];
  }

  /// What the sound button reads: the one word explained, or the whole line.
  String? get _speakable {
    if (q.lineIndex < 0) return null;
    if (q.rows.isNotEmpty) return [for (final x in q.rows) x.line].join('\n'); // 14: the three read on
    // A line filled in is read whole, once it is all there (QA, 2026-12-22).
    if (q.isFill || q.isWrite || q.grammar != null || speakingKinds.contains(q.kind) || q.kind == QuizKind.next) return q.line;
    if (q.kind == QuizKind.meaning) return q.prompt;
    final cards = _explained;
    return cards.length == 1 ? q.tokens[cards.first].word : q.line;
  }

  /// The language a word of the quiz is saved in: the dictionary that explained it tells.
  static String _wordLang(QuizWord info) => info.language ?? SavedWord.scriptLanguage(info.headword) ?? 'en';

  bool _isJapanese(String text) => isJapaneseLine(text, _hints);

  /// 'es' or 'ja' for a Spanish or Japanese line or word of the song, else null: its letters tell the voice.
  String? _spoken(String text) => _isJapanese(text) ? 'ja' : Dictionaries.instance.voiceNow(text, song: _hints);

  /// The two voices take turns, question by question; one question keeps its voice.
  Voice get _voice => _step.isEven ? Voice.f1 : Voice.m2;

  /// The sound is made while the question is being answered.
  void _prepareVoice() {
    if (finished || run!.done) return;
    // 듣고 따라 말하기: the microphone waits for its button, so it never cuts the voice (QA 12/29).
    speakOff = q.kind == QuizKind.echo;
    final text = speakingKinds.contains(q.kind) ? q.line : _speakable;
    if (text != null && (speakingKinds.contains(q.kind) || Dictionaries.covers(text, 'ko'))) Speech.instance.prepare(text, _voice, language: _spoken(text));
    _prepareAhead();
    _readAloud();
  }

  /// The next question read aloud, within two, has its voice made now, so that it sounds as soon as
  /// it is shown (QA 12/29). Its voice is that of its own step.
  void _prepareAhead() {
    final left = run!.left;
    for (var k = 1; k <= 2 && k < left.length; k++) {
      final next = left[k];
      if (!readAloudKinds.contains(next.kind)) continue;
      final text = next.kind == QuizKind.next ? next.before.join('\n') : next.line;
      Speech.instance.prepare(text, (run!.step + k).isEven ? Voice.f1 : Voice.m2, language: _spoken(text));
      return;
    }
  }

  /// The longest the microphone waits for the line read aloud (QA #147).
  static const voiceWait = Duration(seconds: 8);

  /// J, K and L read their line (J: the two before it) as soon as they are shown (QA, 2026-12-22).
  void _readAloud() {
    if (finished || run!.done || _back != null || !readAloudKinds.contains(q.kind)) return;
    final text = q.kind == QuizKind.next ? q.before.join('\n') : q.line;
    final step = run!.step;
    _voicePending = true;
    void done() {
      if (!mounted || run?.step != step || !_voicePending) return;
      _voiceTimer?.cancel();
      _voicePending = false;
      _tune();
    }

    // Never waits for ever: a voice that does not come back leaves the microphone to it.
    _voiceTimer?.cancel();
    _voiceTimer = Timer(voiceWait, done);
    Future<void>.delayed(const Duration(milliseconds: 350), () async {
      bool still() => mounted && !finished && run?.step == step && !answered;
      // Once more when no sound came (the voice wasn't ready, QA 12/29).
      if (still() && !await Speech.instance.say(text, voice: _voice, language: _spoken(text)) && still() && Speech.instance.pending.value == null) {
        await Speech.instance.say(text, voice: _voice, language: _spoken(text));
      }
      done();
    });
  }

  Timer? _voiceTimer;

  /// Where the translation says the asked words, when the dictionary can tell for every one of
  /// them, each in a place of its own. Marking only some would leave the others to guess, so then
  /// none is marked (QA #33).
  List<(int, int)> get _answerSpans {
    final tr = q.translation;
    if (tr == null) return const [];
    // An idiom: where the translation says its meaning (M).
    if (q.idiomMeanings.isNotEmpty) {
      final span = QuizBuilder.meaningSpan(tr, q.idiomMeanings, language: _spoken(q.line), target: target);
      return span == null ? const [] : [span];
    }
    final spans = <(int, int)>[];
    for (final i in _asked) {
      final span = switch (_info(i)) { final info? => QuizBuilder.meaningSpan(tr, info.meanings, language: info.language, target: target), _ => null };
      if (span == null) return const [];
      // Two asked words met in one place of the translation would look like one marked (QA, 12/22).
      if (spans.any((o) => o.$1 < span.$2 && span.$1 < o.$2)) return const [];
      spans.add(span);
    }
    return spans;
  }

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
    final model = context.model;
    final speakable = _speakable;
    final ordered = q.slots.length > 1;
    final misplaced = ordered && !ok ? {for (final n in _missed) q.slots[n]} : const <int>{};
    // What was picked instead, so the two can be told apart.
    final picks = ok
        ? const <(String, QuizWord)>[]
        : [
            if (q.kind == QuizKind.meaning) ?q.known[option],
            if (_asksWords)
              for (final n in _missed)
                ?q.known[_wordAt(n)],
          ];
    Widget card(String shown, QuizWord info) => _FocusWord(
          word: shown,
          info: info,
          // Nothing is saved to the word book by itself.
          onSave: () => model.toggleWord(info.headword, info.meanings.take(2).join(', '), songID: widget.songID, index: q.lineIndex, lang: _wordLang(info)),
          saved: model.collection.isWordSaved(info.headword, lang: _wordLang(info)),
          language: info.language,
        );
    return Container(
      color: Color.alphaBlend(ok ? t.brand.withValues(alpha: 0.16) : _wrong.withValues(alpha: 0.14), t.background),
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Expanded(
            // 손맛: the word pops in, a right one with a bounce.
            child: TweenAnimationBuilder<double>(
              key: ValueKey((_step, ok)),
              tween: Tween(begin: 0.6, end: 1),
              duration: Duration(milliseconds: ok ? 420 : 240),
              curve: ok ? Curves.elasticOut : Curves.easeOutCubic,
              builder: (_, v, child) => Transform.scale(scale: v, alignment: Alignment.centerLeft, child: child),
              child: Text(
                    pairs ? tr('다 맞췄어요!') : (ok ? (_nearly ? tr('거의 맞았어요!') : tr('정답이에요!')) : tr('아쉬워요')),
                style: TextStyle(fontSize: 17, height: 24 / 17, fontWeight: FontWeight.w700, color: ink),
              ),
            ),
          ),
          if (speakable != null && (Dictionaries.covers(speakable, 'ko') || _isJapanese(speakable)))
            SayButton(speakable, voice: _voice, language: _spoken(speakable), color: ink, visualDensity: VisualDensity.compact),
        ]),
        // The line to the saved lines, right or wrong (QA #33), and its explanation (QA 12/29): a
        // row of their own, so a small phone with large text still has room for them.
        if (q.lineIndex >= 0)
          Wrap(spacing: 4, children: [
            Builder(builder: (_) {
              final lineSaved = model.collection.isSaved(widget.songID, q.lineIndex);
              return TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: lineSaved ? t.brandInk : t.textPrimary,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  visualDensity: VisualDensity.compact,
                ),
                icon: Icon(lineSaved ? Icons.star_rounded : Icons.star_outline_rounded, size: 20),
                label: Text(lineSaved ? tr('저장됨') : tr('문장 저장'), style: const TextStyle(fontSize: 13)),
                onPressed: () => model.toggleSaved(widget.songID, q.lineIndex),
              );
            }),
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: t.textPrimary,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.menu_book_rounded, size: 18),
              label: Text(tr('세부 설명'), style: const TextStyle(fontSize: 13)),
              onPressed: () => showLineDetail(context, songID: widget.songID, index: q.lineIndex, canReplay: false),
            ),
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
                  if (q.grammar case final g?) ...[const SizedBox(height: 10), _grammarBox(t, g)],
              for (final i in _explained) ...[const SizedBox(height: 10), card(q.tokens[i].word, _info(i)!)],
              // an idiom asked (M, or its meaning in F) has its card like a word (QA, 2026-12-22)
              if (q.idiomMeanings.isNotEmpty && q.prompt.isNotEmpty) ...[
                const SizedBox(height: 10),
                card(q.prompt, QuizWord(headword: q.prompt, pos: '숙어', meanings: q.idiomMeanings)),
              ],
              if (picks.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(tr('내가 고른 답'), style: TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, color: t.textTertiary)),
                for (final (shown, info) in picks) ...[const SizedBox(height: 6), card(shown, info)],
              ],
            ]),
          ),
        ),
        const SizedBox(height: 12),
        PrimaryButton(_back == null ? tr('계속하기') : tr('다음 문제'), onPressed: goOn),
      ]),
    );
  }


  /// A written answer right but for a slip.
  bool get _nearly => q.isWrite && [for (final (n, c) in _fieldsFor(q).indexed) q.gradeWritten(n, c.text)].contains(WrittenGrade.nearly);

  /// The grammar card asked about, in short, and the way to all of the line's cards.
  Widget _grammarBox(AppTheme t, GrammarCard g) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
    decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(12)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${g.title} · ${g.meaning}',
          style: TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w700, color: t.textPrimary),
        ),
        if (g.note.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            g.note,
            style: TextStyle(fontSize: 14, height: 20 / 14, color: t.textSecondary),
          ),
        ],
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
            onPressed: () => showLineDetail(context, songID: widget.songID, index: q.lineIndex, canReplay: false),
            child: Text(tr('문법 카드 보기'), style: const TextStyle(fontSize: 13)),
          ),
        ),
      ],
    ),
  );
  // ── The end ──

  Widget _result(AppTheme t) {
    final run = this.run!;
    final kind = widget.kind;
    final review = widget.review;
    final hasNext = kind == null && !review && level < QuizBuilder.levels;
    final lp = conqueredNow ? galleryEntries(context.model).where((e) => e.songID == widget.songID).firstOrNull : null;
    final time = '${took.inMinutes}:${(took.inSeconds % 60).toString().padLeft(2, '0')}';
    if (lp != null) {
      final model = context.model;
      // The next song to learn: one the user put aside, or one like this.
      final queue = model.nextUp;
      final song = model.collection.song(lp.songID);
      final next = queue.isNotEmpty ? queue : (song == null ? const <ShelfEntry>[] : model.recommendations(after: song, limit: 1));
      return Stack(children: [
        ConquerCelebration(
          entry: lp,
          subtitle: tr('첫 시도 정답 {0}% · 최고 연속 {1}개 · {2}', [run.score, run.bestCombo, time]),
          onShare: () => showStoryShare(context, ConqueredPoster(lp)),
          nextUp: next.isEmpty
              ? null
              : NextUpCard(
                  songs: next,
                  headline: queue.isEmpty ? tr('이 노래가 좋다면') : null,
                  onStart: (e) {
                    Navigator.pop(context);
                    model.startNext(e);
                  },
                ),
          continueLabel: tr('닫기'),
          onContinue: () => Navigator.pop(context),
        ),
        const Positioned.fill(child: IgnorePointer(child: _Confetti(gold: true))),
      ]);
    }
    Widget stat(String value, String label) => Expanded(
          child: Column(children: [
            Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: t.textPrimary)),
            const SizedBox(height: 2),
            Text(label, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: t.textTertiary)),
          ]),
        );
    return Stack(children: [
      Positioned.fill(child: IgnorePointer(child: _Confetti(gold: conqueredNow))),
      Padding(
      padding: const EdgeInsets.all(20),
      child: Column(children: [
        const Spacer(),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 700),
          curve: Curves.elasticOut,
          builder: (_, v, child) => Transform.scale(scale: v, child: child),
          child: Icon(Icons.check_circle, size: 72, color: t.brand),
        ),
        const SizedBox(height: 16),
        Text(
          review ? tr('복습 완료!') : kind != null ? tr('다 풀었어요!') : (conqueredNow ? tr('이 노래를 정복했어요!') : tr('{0}단계 완료!', [level])),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: t.textPrimary),
        ),
        const SizedBox(height: 28),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(12)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            stat(kind == null ? '${run.score}%' : '${run.right} / ${run.counted}', tr('첫 시도 정답')),
            stat('${run.bestCombo}', tr('최고 연속 정답')),
            stat(time, tr('걸린 시간')),
          ]),
        ),
        const Spacer(flex: 2),
        if (review) ...[
          PrimaryButton(tr('한 번 더 복습'), onPressed: _start),
          const SizedBox(height: 12),
          SecondaryButton(tr('닫기'), onPressed: () => Navigator.pop(context)),
        ] else if (kind != null) ...[
          if (_past.isNotEmpty) ...[
            TextButton(onPressed: () => _look(_past.length - 1), child: Text(tr('이전 문제'), style: TextStyle(color: t.textSecondary))),
            const SizedBox(height: 4),
          ],
          PrimaryButton(tr('새 문제로 다시 풀기'), onPressed: _start),
          const SizedBox(height: 12),
          SecondaryButton(tr('닫기'), onPressed: () => Navigator.pop(context)),
        ] else if (hasNext) ...[
          PrimaryButton(tr('{0}단계 시작하기', [level + 1]), onPressed: () {
            level++;
            _start();
          }),
          const SizedBox(height: 12),
          SecondaryButton(tr('닫기'), onPressed: () => Navigator.pop(context)),
        ] else
          PrimaryButton(tr('완료'), onPressed: () => Navigator.pop(context)),
      ]),
    ),
    ]);
  }
}

/// A question of 유형별 보기 as it was answered, to look at again; without [q] the one on turn.
typedef _Shown = ({QuizQuestion? q, List<int> placed, String? option, bool? right, Set<int> sung, int number, int step, bool retry});

/// The bar, and above it the run of right answers once there is one. Gold from three in a row.
class _Progress extends StatelessWidget {
  final double value;
  final int combo;

  /// In a row (X, bar, energy) under the mini player: the run of right answers floats above.
  final bool inline;
  const _Progress({required this.value, required this.combo, this.inline = false});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final hot = combo >= 3;
    final label = hot
        // Each new one pops.
        ? TweenAnimationBuilder<double>(
            key: ValueKey(combo),
            tween: Tween(begin: 1.5, end: 1),
            duration: const Duration(milliseconds: 360),
            curve: Curves.easeOutBack,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: Text(tr('{0}번 연속 정답', [combo]), style: TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w700, color: t.gold)),
          )
        : null;
    final bar = ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: value),
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 10, color: hot ? t.gold : t.brand, backgroundColor: t.surfaceRaised),
      ),
    );
    if (inline) {
      return Stack(clipBehavior: Clip.none, children: [
        bar,
        if (label != null) Positioned(left: 0, right: 0, bottom: 14, child: Center(child: label)),
      ]);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
      child: Column(children: [
        SizedBox(height: 20, child: label),
        bar,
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

  /// Which words can be tapped; left out, those a dictionary covers.
  final bool Function(String word)? hasCard;
  const _Words(this.text, {required this.style, this.marks = const [], this.markStyle, required this.target, this.hasCard, required this.onTap});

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
      if (m.start > at) spans.add(TextSpan(text: QuizToken.shown(text.substring(at, m.start))));
      at = m.end;
      final word = m[0]!, before = text.substring(0, m.start);
      TapGestureRecognizer? tap;
      if (widget.hasCard?.call(word) ?? Dictionaries.covers(word, widget.target)) {
        _recognizers.add(tap = TapGestureRecognizer()..onTapUp = (d) => widget.onTap(word, before, d.globalPosition));
      }
      // A mark is a part of one word: "기억을" of "기억을,". A Japanese line is one "word" and may hold two.
      final pieces = <(int, int, bool)>[];
      var from = m.start;
      for (final (a, b) in widget.marks.where((k) => k.$1 < m.end && k.$2 > m.start).toList()..sort((x, y) => x.$1.compareTo(y.$1))) {
        pieces.addAll([(from, max(a, from), false), (max(a, from), min(b, m.end), true)]);
        from = max(from, min(b, m.end));
      }
      for (final (from, to, on) in [...pieces, (from, m.end, false)]) {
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
                    Haptics.tap();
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
  final String? language;
  const _FocusWord({required this.word, required this.info, required this.onSave, required this.saved, this.language});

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
              if (info.reading case final reading?) Text(reading, style: TextStyle(fontSize: 13, height: 18 / 13, color: t.textSecondary)),
              LevelChip(info.headword, language: language),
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
/// 14: three lines in a row as the lyrics show them, a blank in each. The line on turn is big in
/// the middle; once it is answered the next comes up from below (Jun 12/30).
class _RowsBoard extends StatefulWidget {
  final List<QuizQuestion> rows;

  /// Looked at again: every line is already answered.
  final bool over;

  /// How many lines were missed.
  final ValueChanged<int> onDone;
  const _RowsBoard({super.key, required this.rows, this.over = false, required this.onDone});

  @override
  State<_RowsBoard> createState() => _RowsBoardState();
}

class _RowsBoardState extends State<_RowsBoard> {
  late int at = widget.over ? widget.rows.length : 0;
  final picked = <int, String>{};
  Timer? _on;

  static const _gap = 96.0;

  @override
  void dispose() {
    _on?.cancel();
    super.dispose();
  }

  bool _ok(int row) => QuizBuilder.same(picked[row] ?? '', widget.rows[row].slotWords.single);

  void _pick(String chip) {
    if (at >= widget.rows.length || picked.containsKey(at)) return;
    final row = at;
    setState(() => picked[row] = chip);
    _ok(row) ? Haptics.success() : Haptics.wrong();
    // A moment to see it, longer for a miss, then the next line comes up.
    _on = Timer(Duration(milliseconds: _ok(row) ? 550 : 1100), () {
      if (!mounted) return;
      setState(() => at++);
      if (at == widget.rows.length) widget.onDone([for (var i = 0; i < widget.rows.length; i++) i].where((i) => !_ok(i)).length);
    });
  }

  Widget _row(AppTheme t, int i) {
    final q = widget.rows[i], now = i == at, done = i < at || picked.containsKey(i) || widget.over;
    final size = now ? 22.0 : 17.0;
    final ink = now ? t.textPrimary : t.textTertiary;
    final style = TextStyle(fontSize: size, height: 1.4, fontWeight: now ? FontWeight.w600 : FontWeight.w400, color: ink);
    final slot = q.slots.single;
    final answer = q.slotWords.single;
    final got = widget.over ? answer : picked[i];
    final right = got != null && QuizBuilder.same(got, answer);
    final box = Container(
      constraints: BoxConstraints(minWidth: now ? 72 : 48),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: done ? (right ? t.brand : _wrong).withValues(alpha: 0.2) : (now ? t.surfaceRaised : Colors.transparent),
        borderRadius: BorderRadius.circular(8),
        border: Border(bottom: BorderSide(color: done ? (right ? t.brand : _wrong) : (now ? t.brandInk : t.textTertiary), width: 2)),
      ),
      child: Text(done ? answer : ' ', textAlign: TextAlign.center, style: style.copyWith(fontWeight: FontWeight.w700, color: done ? t.textPrimary : ink)),
    );
    final w = q.tokens[slot];
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: QuizToken.shown(QuizQuestion.textUpTo(q.tokens, slot)) + w.prefix),
        WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: box),
        TextSpan(text: w.suffix + (slot + 1 < q.tokens.length && !q.tokens[slot + 1].glued ? ' ' : '') + QuizToken.shown(QuizQuestion.textAfter(q.tokens, slot))),
      ]),
      style: style,
      maxLines: now ? 3 : 2,
      overflow: TextOverflow.ellipsis,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final n = widget.rows.length;
    // The line on turn sits in the middle; when all are done the last one stays there.
    final focus = min(at, n - 1).toDouble();
    final q = at < n ? widget.rows[at] : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SizedBox(
        height: _gap * 3,
        child: ClipRect(
          child: Stack(children: [
            for (var i = 0; i < n; i++)
              AnimatedPositioned(
                duration: const Duration(milliseconds: 380),
                curve: Curves.easeOutCubic,
                left: 0,
                right: 0,
                top: _gap * (1 + i - focus),
                height: _gap,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 380),
                  opacity: i == at || at >= n ? 1 : (i < at ? 0.55 : 0.35),
                  child: Align(alignment: Alignment.centerLeft, child: _row(t, i)),
                ),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 20),
      if (q != null)
        for (var c = 0; c < q.chips.length; c += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final j in [c, c + 1]) ...[
                  if (j == c + 1) const SizedBox(width: 10),
                  Expanded(
                    child: j >= q.chips.length
                        ? const SizedBox()
                        : _Chip(
                            q.chips[j],
                            wide: true,
                            look: !picked.containsKey(at)
                                ? _ChipLook.idle
                                : (QuizBuilder.same(q.chips[j], q.slotWords.single)
                                    ? _ChipLook.right
                                    : (picked[at] == q.chips[j] ? _ChipLook.wrong : _ChipLook.dim)),
                            onTap: picked.containsKey(at) ? null : () => _pick(q.chips[j]),
                          ),
                  ),
                ],
              ]),
            ),
          ),
    ]);
  }
}

class _PairsBoard extends StatefulWidget {
  final List<(String, String)> pairs;
  final Map<String, String> readings;
  final Random? rng;
  final ValueChanged<int> onDone;

  /// Each word made into a pair is said in this voice (QA, 2026-12-22).
  final Voice voice;

  /// Looked at again: every pair is already made.
  final bool over;
  const _PairsBoard({required this.pairs, required this.readings, this.rng, this.over = false, required this.onDone, this.voice = Voice.f1, this.language});

  /// The language to say a word in, when its letters don't tell.
  final String? Function(String word)? language;

  @override
  State<_PairsBoard> createState() => _PairsBoardState();
}

class _PairsBoardState extends State<_PairsBoard> {
  late final left = [for (var i = 0; i < widget.pairs.length; i++) i]..shuffle(widget.rng);
  // No meaning starts beside its own word: every row is off by the same random step.
  late final int _step = 1 + (widget.rng ?? Random()).nextInt(max(1, widget.pairs.length - 1));
  late final right = [for (var i = 0; i < left.length; i++) left[(i + _step) % left.length]];
  late final done = {if (widget.over) for (var i = 0; i < widget.pairs.length; i++) i};
  int? word, meaning;
  (int, int)? miss; // shown red until the next tap
  int slips = 0;
  int? _pop; // the pair just made, a little bigger for a moment (QA 12/29)
  Timer? _popTimer;

  @override
  void dispose() {
    _popTimer?.cancel();
    super.dispose();
  }

  void _tap({int? w, int? m}) {
    setState(() {
      miss = null;
      word = w ?? word;
      meaning = m ?? meaning;
      if (word == null || meaning == null) return;
      if (word == meaning) {
        done.add(word!);
        _pop = word;
        _popTimer?.cancel();
        _popTimer = Timer(const Duration(milliseconds: 220), () {
          if (mounted) setState(() => _pop = null);
        });
        Haptics.success();
        // The word in the language being learned, said as its pair is made.
        Speech.instance.say(widget.pairs[word!].$1, voice: widget.voice, language: widget.language?.call(widget.pairs[word!].$1));
      } else {
        miss = (word!, meaning!);
        slips++;
        Haptics.wrong();
      }
      word = meaning = null;
    });
    if (done.length == widget.pairs.length) widget.onDone(slips);
  }

  @override
  Widget build(BuildContext context) {
    // A pair made turns green and stays so (QA 12/29), with a pop as it is made.
    _ChipLook look(int i, int? picked, int? missed) => done.contains(i)
        ? _ChipLook.right
        : (missed == i ? _ChipLook.wrong : (picked == i ? _ChipLook.picked : _ChipLook.idle));
    return Column(children: [
      for (final (row, w) in left.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: AnimatedScale(
                  scale: _pop == w ? 1.07 : 1,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  child: _Chip(widget.pairs[w].$1,
                    wide: true,
                    reading: widget.readings[QuizBuilder.fold(widget.pairs[w].$1)],
                    look: look(w, word, miss?.$1),
                    onTap: done.contains(w) ? null : () => _tap(w: w)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AnimatedScale(
                  scale: _pop == right[row] ? 1.07 : 1,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  child: _Chip(widget.pairs[right[row]].$2,
                    wide: true,
                    look: look(right[row], meaning, miss?.$2),
                    onTap: done.contains(right[row]) ? null : () => _tap(m: right[row])),
                ),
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

/// 손맛: shakes its child side to side each time [trigger] changes (a wrong answer).
class _Shake extends StatefulWidget {
  final int trigger;
  final Widget child;
  const _Shake({required this.trigger, required this.child});

  @override
  State<_Shake> createState() => _ShakeState();
}

class _ShakeState extends State<_Shake> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  @override
  void didUpdateWidget(_Shake old) {
    super.didUpdateWidget(old);
    if (widget.trigger != old.trigger) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, child) => Transform.translate(offset: Offset(sin(_c.value * pi * 6) * 10 * (1 - _c.value), 0), child: child),
    child: widget.child,
  );
}

/// A word between questions: a run of right answers, half the stage.
class _CheerBadge extends StatelessWidget {
  final String text;
  const _CheerBadge(this.text, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFFF7DE95), Color(0xFFC9932E)]),
        borderRadius: BorderRadius.circular(99),
        boxShadow: [BoxShadow(color: t.gold.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 4))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.local_fire_department_rounded, size: 20, color: Color(0xFF4A2F00)),
          const SizedBox(width: 6),
          Text(
            text,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF4A2F00)),
          ),
        ],
      ),
    );
  }
}

/// Paper bits falling once over the end of a stage; gold ones for a conquered song.
class _Confetti extends StatefulWidget {
  final bool gold;
  const _Confetti({required this.gold});

  @override
  State<_Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<_Confetti> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..forward();
  late final _bits = () {
    final r = Random();
    return [
      for (var i = 0; i < 70; i++)
        (
          x: r.nextDouble(),
          delay: r.nextDouble() * 0.35,
          speed: 0.8 + r.nextDouble() * 0.6,
          sway: r.nextDouble() * 2 * pi,
          spin: r.nextDouble() * 8,
          color: r.nextInt(5),
        ),
    ];
  }();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final colors = widget.gold
        ? const [Color(0xFFF3D27A), Color(0xFFC9932E), Color(0xFFF7DE95), Color(0xFFB98222), Color(0xFFFFF1C4)]
        : [t.brand, t.gold, const Color(0xFFFF8FA3), const Color(0xFF7FC8F8), const Color(0xFFB8E986)];
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) => CustomPaint(painter: _ConfettiPainter(_c.value, _bits, colors)),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  final double time;
  final List<({double x, double delay, double speed, double sway, double spin, int color})> bits;
  final List<Color> colors;
  _ConfettiPainter(this.time, this.bits, this.colors);

  @override
  void paint(Canvas canvas, Size size) {
    if (time >= 1) return;
    final paint = Paint();
    for (final b in bits) {
      final p = ((time - b.delay) / (1 - b.delay)).clamp(0.0, 1.0);
      if (p <= 0) continue;
      final y = -20 + p * b.speed * (size.height + 40);
      final x = b.x * size.width + sin(b.sway + p * 6) * 18;
      paint.color = colors[b.color].withValues(alpha: (1 - p * p).clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(b.spin * p * pi);
      canvas.drawRect(const Rect.fromLTWH(-4, -2.5, 8, 5), paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.time != time;
}
