import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Route;
import 'package:flutter/services.dart' show FilteringTextInputFormatter;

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
import '../core/llm.dart';
import '../core/models.dart';
import '../core/quiz.dart';
import '../core/quiz_check.dart';
import '../core/reading.dart';
import 'coin_sheet.dart' show EnergyChip, showEnergySheet;
import 'components.dart';
import 'conquer/conquer_celebration.dart';
import 'covers.dart' show GeneratedCover;
import 'gallery.dart';
import 'gallery/gallery_styles.dart';
import 'grammar_section.dart';
import 'quiz_kinds.dart';
import 'quiz_mini_player.dart';
import 'recommend/recommend_widgets.dart';
import 'share_image.dart';
import 'line_detail.dart';
import 'say_button.dart';
import 'word_card.dart';

const _wrong = Color(0xFFE5484D);

/// v3 (12/31): the mint of a right answer, its pale ground, the red of a wrong one and its ground.
const _mint = Color(0xFF00A284), _mintPale = Color(0xFFDBFFF8), _red = Color(0xFFE03131), _redPale = Color(0xFFFFE3E3);

/// The faint grey of an empty place, a used chip, the bar's ground (#EEEFF1), darker in the dark.
Color _faint(AppTheme t) => t.isDark ? t.surfaceRaised : const Color(0xFFEEEFF1);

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
    final found = await widget.words(lines, target);
    if (!mounted) return;
    final translations = model.translationsFor(widget.songID);
    final checked = model.quizChecks.known(widget.songID, lines, translations, target);
    void look(QuizCheck? check) => lookup = found == null ? null : withExplanations(withCheck(found, check), explainedLines(model, widget.songID));
    look(checked);
    await _findGrammar(lines);
    if (!mounted) return;
    final started = QuizRun(_questions(lines), rng: widget.rng);
    if (found != null && checked == null) {
      // The quiz doesn't wait: the questions to come are made again when the answer is here (Jun 1/2).
      unawaited(model.checkSong(widget.songID, lines: lines, words: found).then((check) {
        if (!mounted || check == null || finished || run != started || started.done) return;
        look(check);
        started.renew(_questions(lines));
        setState(() {});
        _prepareVoice();
      }));
    }
    setState(() {
      run = started;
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

  /// The questions, by what is known of the words now.
  List<QuizQuestion> _questions(List<LyricLine> lines) {
    final model = context.readModel;
    final kind = widget.kind;
    return widget.review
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
  /// The kinds about a sound (08 to 11): the sleeve, not the cover and the translation.
  bool _aloud(QuizQuestion q) => const {QuizKind.listen, QuizKind.listenBlank, QuizKind.echo, QuizKind.next, QuizKind.speak}.contains(q.kind);

  /// 04's hint shown.
  bool _hint = false;

  /// 01's translation opened.
  bool _showTr = false;

  void _clear() {
    _hint = false;
    _showTr = false;
    _readWords = 0;
    _readingNow = -1;
    _readDone = false;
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
      ? [for (final (n, c) in _fieldsFor(q).indexed) q.gradeWritten(n, c.text, lookup: lookup)].every((g) => g != WrittenGrade.wrong)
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
    // 유형별 보기 is for trying the kinds out: it costs none and gives none (Jun 1/2).
    final trying = widget.kind != null, paid = !run!.isRetry && !trying;
    setState(() {
      run!.answer(ok, retry: retry);
      right = ok;
      if (!ok) _shakes++;
    });
    final model = context.readModel;
    if (paid) model.spendEnergy();
    _feel(ok);
    // A run of right answers in the stage gives some back.
    final gift = ok && !trying ? Energy.streakGifts[run!.combo] : null;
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
    if (widget.kind != null || run == null || finished || run.done || run.isRetry || context.readModel.energy > 0) return;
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
              body: SafeArea(
                child: _DesignScale(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_topBar(t, song), Expanded(child: body)]),
                ),
              ),
            ),
    );
  }

  /// The song's cover, [size] square, with a soft shadow.
  Widget _cover(double size, {double? radius}) {
    final song = context.model.collection.song(widget.songID);
    final r = radius ?? size * 0.15;
    final art = song?.coverPath != null ? CoverArt(path: song!.coverPath, radius: r) : GeneratedCover(seed: widget.songID, radius: r);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(r), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 10, offset: const Offset(0, 4))]),
      child: art,
    );
  }

  /// T1 (12/31): X, the song and its stage in the middle, the energy; no picture. The sounds are
  /// set in the settings.
  Widget _topBar(AppTheme t, Song? song) {
    final stage = widget.review
        ? tr('복습')
        : widget.kind == null
            ? tr('{0}단계', [level])
            : '${quizKindNumbered(widget.kind!)} · ${quizBandLabel(level - 1)}';
    return SizedBox(
      height: 52,
      child: Row(children: [
        IconButton(tooltip: tr('닫기'), icon: const Icon(Icons.close), onPressed: _close),
        Expanded(
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(song?.title ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, height: 17 / 12.5, fontWeight: FontWeight.w800, color: t.textPrimary)),
            // The artist gives way first, then the title (LT1).
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(
                child: Text(song?.artist ?? '', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, height: 15 / 10.5, fontWeight: FontWeight.w500, color: t.textTertiary)),
              ),
              Flexible(
                flex: 2,
                child: Text(' · $stage', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, height: 15 / 10.5, fontWeight: FontWeight.w500, color: t.textTertiary)),
              ),
            ]),
          ]),
        ),
        const Padding(padding: EdgeInsets.only(right: 12, left: 4), child: EnergyChip()),
      ]),
    );
  }

  // ── The question ──

  /// 11 asks to sing the line once it was picked right (12/31).
  String _titleOf(QuizQuestion q) => q.kind == QuizKind.next && _speaks
      ? tr('소리 내어 불러 보세요')
      : (q.isFill && (q.kind == QuizKind.grammarMeaning || q.kind == QuizKind.grammarFind) ? _title(QuizKind.blank) : _title(q.kind));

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
        QuizKind.next => tr('다음 가사는?'),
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
        _checkBar(t, q, ready)
      // answered by a tap or the voice: 확인 stands there greyed, as in Duolingo (Jun 1/3)
      else if (q.kind == QuizKind.pairs || q.kind == QuizKind.multiBlank || q.kind == QuizKind.next)
        _checkBar(t, q, false),
    ]);
  }

  Widget _questionList(AppTheme t, QuizRun run, QuizQuestion q) {
    final bottom = _bottom(q);
    final top = _top(t, run, q);
    if (bottom.isEmpty) return ListView(key: ValueKey((_back, _step)), padding: const EdgeInsets.fromLTRB(20, 16, 20, 20), children: top);
    // The question at the top, the choices at the bottom; all of it scrolls when it doesn't fit.
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        key: ValueKey((_back, _step)),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: max(0, box.maxHeight - 24)),
          child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: top),
            // not pressed to the bottom (Jun 1/3)
            Padding(padding: EdgeInsets.only(top: 16, bottom: box.maxHeight * 0.06), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: bottom)),
          ]),
        ),
      ),
    );
  }

  List<Widget> _top(AppTheme t, QuizRun run, QuizQuestion q) => [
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
              // One line always, smaller when long (12/31).
              Expanded(
                child: Text(
                  _titleOf(q),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.fade,
                  style: TextStyle(fontSize: _titleOf(q).length > 18 ? 17 : 20, height: 26 / 20, fontWeight: FontWeight.w700, color: t.textPrimary),
                ),
              ),
              if (!context.model.settings.quizMiniPlayer && readings.isNotEmpty)
                IconButton(
                  tooltip: showReading ? tr('발음 가리기') : tr('발음 보기'),
                  visualDensity: VisualDensity.compact,
                  style: IconButton.styleFrom(backgroundColor: showReading ? t.marker : _faint(t), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                  icon: Icon(showReading ? Icons.visibility_rounded : Icons.visibility_outlined, size: 20, color: t.textPrimary),
                  onPressed: () => _setReading(!showReading),
                ),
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
            if (q.translation != null && q.translationFirst && !_aloud(q)) ...[
              // v3 (12/31): the cover in the middle, the translation in a bubble under it, the asked
              // part in mint. 04 shows its idiom's meaning only as a hint.
              _AlbumBubble(
                side: q.kind == QuizKind.write,
                cover: _cover(q.kind == QuizKind.write ? 60 : 96),
                child: _translation(
                  t,
                  q,
                  TextStyle(fontSize: 13.5, height: 20 / 13.5, fontWeight: FontWeight.w500, color: t.textSecondary),
                  marks: q.kind != QuizKind.idiom,
                  markStyle: TextStyle(fontWeight: FontWeight.w800, color: t.isDark ? t.brandInk : _mint, backgroundColor: t.isDark ? t.marker : _mintPale),
                ),
              ),
              SizedBox(height: q.kind == QuizKind.write ? 16 : 24),
            ],
            ..._body(t, q),
          ];

  int get _step => _back == null ? run!.step : _past[_back!].step;

  /// 유형별 보기: which question this is, its Lv., and the way back to the ones before.
  Widget _placeRow(AppTheme t, QuizRun run) {
    final before = (_back ?? _past.length) - 1;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 20, 0),
      child: Row(children: [
        TextButton.icon(
          onPressed: before < 0 ? null : () => _look(before),
          style: TextButton.styleFrom(foregroundColor: t.textPrimary, disabledForegroundColor: t.textTertiary.withValues(alpha: 0.5)),
          icon: const Icon(Icons.chevron_left_rounded, size: 20),
          label: Text(tr('이전 문제')),
        ),
        // no count or Lv. on screen (Jun 1/3)
        const Spacer(),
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
            Expanded(child: _Push(tr('확인'), onPressed: ready ? _check : null)),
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
        // v3 (12/31): the voice's wave, and a big round microphone with a mint halo while it hears.
        SizedBox(height: 40, child: speakOff ? null : _Wave(color: t.textPrimary, height: 40, bars: 21)),
        const SizedBox(height: 14),
        Semantics(
          button: true,
          label: speakOff ? tr('눌러서 말하기') : tr('듣고 있어요'),
          excludeSemantics: true,
          child: GestureDetector(
            onTap: _toggleMic,
            child: Container(
              width: 128,
              height: 128,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: speakOff ? Colors.transparent : _mintPale.withValues(alpha: t.isDark ? 0.15 : 0.7)),
              child: Container(
                width: 104,
                height: 104,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: t.textPrimary,
                  border: Border.all(color: speakOff ? Colors.transparent : const Color(0xFF9FF5E3), width: 8),
                ),
                child: Icon(Icons.mic_none_rounded, size: 40, color: t.background),
              ),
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
  /// [big] opens the full one, from the short card under an answer.
  void _card(String word, String before, Offset at, {required String? of, required int index, String? after, bool big = false}) {
    if (target == 'ko' && _isJapanese(word)) {
      unawaited(_japaneseCard(word, QuizToken.shown(before), at, of: of, index: index, big: big));
      return;
    }
    showWordCard(context,
        at: at, word: word, before: QuizToken.shown(before), after: after == null ? null : QuizToken.shown(after), target: target, translation: of, songID: widget.songID, index: index, compact: !big,
        explanation: big && of != null ? ValueNotifier(context.readModel.cachedExplanation(widget.songID, index)) : noExplanation);
  }

  /// The full card of the word at [i] of the question's line.
  void _bigCard(QuizQuestion q, int i, Offset at) => _card(q.tokens[i].word, QuizQuestion.textUpTo(q.tokens, i), at,
      of: q.translation, index: q.lineIndex, after: QuizQuestion.textAfter(q.tokens, i), big: true);

  /// The full card of the idiom asked about, by the first of its words in the line.
  void _idiomCard(QuizQuestion q, Offset at) {
    for (final (i, t) in q.tokens.indexed) {
      final found = lookup?.call(t.word, q.translation, QuizQuestion.textUpTo(q.tokens, i), QuizQuestion.textAfter(q.tokens, i));
      if (found?.idiom?.key == q.prompt) return _bigCard(q, i, at);
    }
    _otherCard(q.prompt, at);
  }

  /// The full card of a word of another line (an answer picked instead): its meaning isn't marked.
  void _otherCard(String word, Offset at) => _card(word, '', at, of: null, index: q.lineIndex, big: true);

  /// The card of a Japanese piece (君に): of its word, read in the line.
  Future<void> _japaneseCard(String piece, String before, Offset at, {required String? of, required int index, bool big = false}) async {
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
        compact: !big,
        language: 'ja',
        cards: Dictionaries.instance.japaneseCard(text, word.start));
  }

  /// The translation, the asked words coloured in it; each of its words opens its card too.
  Widget _translation(AppTheme t, QuizQuestion q, TextStyle style, {bool marks = true, TextStyle? markStyle}) => _Words(
        q.translation!,
        style: style,
        marks: marks ? _answerSpans : const [],
        markStyle: markStyle,
        target: target,
        // a translation's words are the reader's own: no card
        hasCard: target == 'es' || target == 'en' || target == 'ja' ? (_) => false : null,
        onTap: (w, before, at) => _card(w, before, at, of: q.line, index: q.lineIndex),
      );

  /// 03 Lv3 · Lv4 and 08 (Lv1, Lv3): the words go onto ruled lines, as in a notebook (v3, 12/31).
  bool _onNote(QuizQuestion q) => q.kind == QuizKind.build || q.kind == QuizKind.half || q.kind == QuizKind.listen && level != 2;

  List<Widget> _body(AppTheme t, QuizQuestion q) => switch (q.kind) {
        QuizKind.half || QuizKind.build => [_noteSentence(t, q)],
        QuizKind.blank || QuizKind.blanks => [_sentence(t, q)],
        QuizKind.idiom => [_sentence(t, q), const SizedBox(height: 14), _idiomHint(t, q)],
    QuizKind.listen => [
      _sleeve(t, q.line),
      const SizedBox(height: 22),
      if (level == 3 && q.translation != null) ...[
        _AlbumBubble(cover: const SizedBox.shrink(), child: _translation(t, q, TextStyle(fontSize: 13.5, height: 20 / 13.5, color: t.textSecondary), marks: false)),
        const SizedBox(height: 16),
      ],
      _onNote(q) ? _noteSentence(t, q) : _sentence(t, q),
    ],
    QuizKind.listenBlank => [_sleeve(t, q.line), const SizedBox(height: 24), _sentence(t, q)],
    QuizKind.write || QuizKind.dictate => [
      if (q.kind == QuizKind.dictate) ...[_again(t, q.line), const SizedBox(height: 16)],
      _sentence(t, q),
      const SizedBox(height: 28),
      _writePanel(t, q),
    ],
    // 06 E1, 07 E2 and K2 (12/31 draft): a blank like 03's.
    QuizKind.grammarMeaning || QuizKind.grammarFind when q.isFill => [_sentence(t, q)],
    QuizKind.grammarMeaning => [_sentence(t, q, marked: q.marked.contains)],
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
            // 11 (v3): the cover, the lines before in bubbles read word by word, and a ? card for the
            // line to come; the choices wake once they are read.
            Builder(builder: (context) {
              final fill = t.isDark ? t.surface : const Color(0xFFF7F8F9);
              final ready = _readDone || answered || option != null || _back != null;
              // Read a line at a time (Jun 1/3): a line not read yet is grey, the one read now has a
              // sound mark.
              var seen = 0;
              Widget bubble(String line) {
                final n = seen++;
                final heard = ready || n < _readWords;
                final now = n == _readingNow;
                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: const BorderRadius.only(topLeft: Radius.circular(14), topRight: Radius.circular(14), bottomRight: Radius.circular(14), bottomLeft: Radius.circular(4)),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                        child: Text(
                          line,
                          style: TextStyle(fontSize: 17, height: 24 / 17, fontWeight: FontWeight.w700, color: heard ? t.textPrimary : (t.isDark ? t.textTertiary : const Color(0xFFD1D3D8))),
                        ),
                      ),
                      // its place kept, so the bubble doesn't grow when it shows
                      Padding(
                        padding: const EdgeInsets.only(left: 6, top: 2),
                        child: Opacity(opacity: now ? 1 : 0, child: Icon(Icons.volume_up_rounded, size: 18, color: t.isDark ? t.brandInk : _mint)),
                      ),
                    ]),
                    if (_readingOfLine(line) case final r?) Text(r, style: TextStyle(fontSize: 12, height: 16 / 12, color: t.textTertiary)),
                  ]),
                );
              }

              final picked = option != null && q.checkOption(option!);
              return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _cover(64, radius: 10),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(children: [
                    for (final b in q.before) bubble(b),
                    // heard again, at the usual speed or slow (Jun 1/3)
                    if (!answered)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(children: [
                          _soundPush(t, false, () => _readLines(run!.step)),
                          const SizedBox(width: 10),
                          _soundPush(t, true, () => _readLines(run!.step, slow: true)),
                        ]),
                      ),
                    const SizedBox(height: 4),
                    CustomPaint(
                      painter: picked ? null : _Dashed(color: t.isDark ? t.stroke : const Color(0xFFDCDEE3)),
                      child: Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(minHeight: 86),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(14),
                        decoration: picked ? BoxDecoration(color: t.isDark ? t.marker : _mintPale, borderRadius: BorderRadius.circular(14)) : null,
                        child: picked
                            ? Text(q.answer, textAlign: TextAlign.center, style: TextStyle(fontSize: 17, height: 24 / 17, fontWeight: FontWeight.w800, color: t.isDark ? t.brandInk : _mint))
                            : Container(
                                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
                                decoration: BoxDecoration(color: _faint(t), borderRadius: BorderRadius.circular(8)),
                                child: Text('?', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: t.textTertiary)),
                              ),
                      ),
                    ),
                  ]),
                ),
              ]);
            }),
            const SizedBox(height: 28),
            if (!_speaks)
              for (final o in q.options)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 250),
                    opacity: _readDone || option != null || answered || _back != null ? 1 : 0.35,
                    child: _Chip(
                      o,
                      wide: true,
                      reading: _readingOfLine(o),
                      look: option == null
                          ? _ChipLook.idle
                          : (o == q.answer ? (option == o ? _ChipLook.picked : (answered ? _ChipLook.right : _ChipLook.dim)) : (option == o ? _ChipLook.wrong : _ChipLook.dim)),
                      onTap: option != null || answered || !(_readDone || _back != null) ? null : () => _pickNext(o),
                    ),
                  ),
                ),
            if (_speaks && !answered) ...[const SizedBox(height: 8), _speakPanel(t)],
          ],
        QuizKind.multiBlank => [
            _RowsBoard(
              key: ValueKey(_step),
              rows: q.rows,
              over: answered,
              onDone: (slips) => _answer(slips == 0),
              lineReading: _readingOfLine,
              wordReading: (w) => showReading ? _wordReading(w) : null,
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
            // 01 (v3): a card of the word, big, and its line with the word in mint; the translation
            // waits behind 해석 보기. An idiom has a small tag.
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
              // white and raised like the chips (v3 01-C)
              decoration: BoxDecoration(
                color: t.isDark ? t.surface : Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border(
                  top: BorderSide(color: t.isDark ? t.stroke : const Color(0xFFDCDEE3), width: 2),
                  left: BorderSide(color: t.isDark ? t.stroke : const Color(0xFFDCDEE3), width: 2),
                  right: BorderSide(color: t.isDark ? t.stroke : const Color(0xFFDCDEE3), width: 2),
                  bottom: BorderSide(color: t.isDark ? t.stroke : const Color(0xFFDCDEE3), width: 4),
                ),
              ),
              child: Column(children: [
                if (q.idiomMeanings.isNotEmpty || q.prompt.contains(' '))
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: _faint(t), borderRadius: BorderRadius.circular(6)),
                    child: Text(tr('숙어'), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: t.textSecondary)),
                  ),
                Builder(builder: (context) {
                  final big = Text(q.prompt,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: q.prompt.length > 14 ? 24 : 30, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -0.6, color: t.textPrimary));
                  final i = _asked.firstOrNull;
                  if (i == null || !_hasCard(q.prompt)) return big;
                  return GestureDetector(
                    onTapUp: (d) => _card(q.tokens[i].raw, QuizQuestion.textUpTo(q.tokens, i), d.globalPosition, of: q.translation, index: q.lineIndex),
                    child: big,
                  );
                }),
                if (showReading && _wordReading(q.prompt) != null)
                  Text(_wordReading(q.prompt)!, style: TextStyle(fontSize: 14, color: t.textTertiary)),
                const SizedBox(height: 12),
                _sentence(t, q, size: 16, bold: (i) => _asked.contains(i)),
                if (q.translation != null && !answered) ...[
                  const SizedBox(height: 4),
                  _showTr
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: _translation(t, q, TextStyle(fontSize: 13, height: 19 / 13, color: t.textSecondary), marks: false),
                        )
                      : TextButton(
                          onPressed: () => setState(() => _showTr = true),
                          style: TextButton.styleFrom(foregroundColor: t.textTertiary, visualDensity: VisualDensity.compact),
                          child: Text(tr('해석 보기'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        ),
                ],
              ]),
            ),
          ],
        QuizKind.echo => [
            _sleeve(t, q.line),
            const SizedBox(height: 26),
            // what is still to say in grey, what was said in mint
            _sentence(t, q, ink: answered ? null : (t.isDark ? t.textTertiary : const Color(0xFFD1D3D8))),
          ],
        QuizKind.speak => [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: _sentence(t, q)),
              if (!answered)
                SoundButtons(q.line, voice: _voice, language: _spoken(q.line), color: t.textPrimary),
            ]),
          ],
      };

  /// v3 (1/2): the choices sit at the bottom, right over 확인, as drawn; the question scrolls
  /// above them when long.
  List<Widget> _bottom(QuizQuestion q) => switch (q.kind) {
        QuizKind.half || QuizKind.build || QuizKind.blank || QuizKind.blanks || QuizKind.idiom || QuizKind.listen || QuizKind.listenBlank => [_chips(q)],
        QuizKind.grammarMeaning || QuizKind.grammarFind when q.isFill => [_chips(q)],
        QuizKind.meaning || QuizKind.grammarMeaning => _options(q),
        QuizKind.echo || QuizKind.speak when !answered => [_speakPanel(context.theme)],
        _ => const [],
      };

  /// The line on ruled lines: the words given (the start of 03 Lv3) and those put there, a tap
  /// taking one back.
  Widget _noteSentence(AppTheme t, QuizQuestion q) {
    const pitch = 58.0;
    final missed = answered && !right! ? {for (final n in _missed) n} : const <int>{};
    final items = <Widget>[
      for (final (i, w) in q.tokens.indexed)
        if (!q.slots.contains(i))
          SizedBox(height: 48, child: Center(widthFactor: 1, child: Text(QuizToken.shown(w.raw), style: TextStyle(fontSize: 19, height: 1.3, fontWeight: FontWeight.w700, color: t.textPrimary))))
        else if (_wordAt(q.slots.indexOf(i)) case final word?)
          _noteChip(q, q.slots.indexOf(i), _Chip(
            word,
            look: !answered ? _ChipLook.idle : (missed.contains(q.slots.indexOf(i)) ? _ChipLook.wrong : _ChipLook.right),
            onTap: answered
                ? null
                : () => _edit(() {
                      final n = q.slots.indexOf(i);
                      final left = [...placed]..[n] = _empty;
                      while (left.isNotEmpty && left.last == _empty) {
                        left.removeLast();
                      }
                      placed = left;
                    }),
          ))
        else
          // an empty place for each word to come, so that "For on" doesn't read as one (Jun 1/3)
          Container(width: 52, height: 48, decoration: BoxDecoration(color: _faint(t), borderRadius: BorderRadius.circular(12))),
    ];
    return LayoutBuilder(builder: (context, box) {
      // as many lines as the words take, guessed from their length: two mostly (Jun 1/3)
      final wide = q.tokens.fold<double>(0, (w, tk) => w + tk.raw.length * 9.5 + 36);
      final rows = max(2, (wide / box.maxWidth).ceil());
      return Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _NoteLines(pitch: pitch, color: _faint(t)))),
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: pitch * rows),
          child: Wrap(spacing: 8, runSpacing: pitch - 48, crossAxisAlignment: WrapCrossAlignment.center, children: items),
        ),
      ]);
    });
  }

  /// A word on the ruled lines can be dragged onto another to change places, until the answer.
  Widget _noteChip(QuizQuestion q, int n, Widget chip) {
    if (answered || q.slots.length < 2) return chip;
    return _draggable(
      chip: placed[n],
      feedback: Material(color: Colors.transparent, child: _Chip(q.chips[placed[n]], look: _ChipLook.picked)),
      onDrop: (from) => _edit(() {
        final at = placed.indexOf(from);
        placed = [...placed]
          ..[at] = placed[n]
          ..[n] = from;
      }),
      child: chip,
    );
  }

  /// S4 (08, 09, 10): the cover with a band of the line's wave, and under it the sound, the usual
  /// speed in mint and the slow one in white, both standing up.
  /// 🔊 in mint and 🐢 in white, standing up (S4).
  Widget _soundPush(AppTheme t, bool slow, VoidCallback onTap) => Semantics(
          button: true,
          label: slow ? tr('천천히 듣기') : tr('다시 듣기'),
          excludeSemantics: true,
          child: GestureDetector(
            onTap: onTap,
            child: Container(
              width: slow ? 44 : 66,
              height: 44,
              padding: const EdgeInsets.fromLTRB(2, 2, 2, 5),
              decoration: BoxDecoration(color: slow ? const Color(0xFFDCDEE3) : const Color(0xFF00C9A3), borderRadius: BorderRadius.circular(12)),
              child: Container(
                decoration: BoxDecoration(color: slow ? t.background : const Color(0xFF1DF2CB), borderRadius: BorderRadius.circular(10)),
                child: Center(
                  child: slow
                      ? const CustomPaint(size: Size(24, 18), painter: _Turtle(Color(0xFF1A1C20)))
                      : const Icon(Icons.volume_up_rounded, size: 22, color: Color(0xFF1A1C20)),
                ),
              ),
            ),
          ),
        );

  Widget _sleeve(AppTheme t, String text) {
    final language = _spoken(text);
    Widget push(bool slow) => _soundPush(t, slow, () => Speech.instance.say(text, voice: _voice, language: language, slow: slow));
    return Column(children: [
      SizedBox(
        height: 70,
        // the cover in front of the wave band, not behind it (Jun 1/3)
        child: Center(
          child: Stack(alignment: Alignment.centerLeft, children: [
            Padding(
            padding: const EdgeInsets.only(left: 60),
            child: Container(
              width: 120,
              height: 50,
              padding: const EdgeInsets.only(left: 20, right: 16),
              decoration: BoxDecoration(
                color: t.isDark ? t.surface : const Color(0xFFF7F8F9),
                borderRadius: const BorderRadius.horizontal(right: Radius.circular(25)),
                border: Border.all(color: t.isDark ? t.stroke : const Color(0xFFDCDEE3), width: 1.5),
              ),
              child: ValueListenableBuilder(
                valueListenable: Speech.instance.pending,
                builder: (_, now, _) => FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SoundWave(color: _mint, height: 22, bars: 11, playing: now != null && now.$1 == text.trim()),
                ),
              ),
            ),
          ),
            _cover(70, radius: 10),
          ]),
        ),
      ),
      const SizedBox(height: 10),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [push(false), const SizedBox(width: 12), push(true)]),
    ]);
  }

  /// 04: the idiom's meaning is a hint, hidden until it is asked for (Jun 12/31).
  Widget _idiomHint(AppTheme t, QuizQuestion q) {
    if (q.idiomMeanings.isEmpty) return const SizedBox.shrink();
    return Center(
      child: _hint || answered
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: t.isDark ? t.marker : _mintPale, borderRadius: BorderRadius.circular(10)),
              child: Text(q.idiomMeanings.first, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: t.isDark ? t.brandInk : _mint)),
            )
          : TextButton.icon(
              onPressed: () => setState(() => _hint = true),
              icon: const Icon(Icons.lightbulb_outline_rounded, size: 18),
              label: Text(tr('힌트')),
            ),
    );
  }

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
  Widget _sentence(AppTheme t, QuizQuestion q, {double size = 0, bool Function(int token)? bold, bool Function(int token)? marked, Color? ink}) {
    final sounds = _lineReading(q);
    // v3: the line in the middle, 18 to 19, smaller when long.
    if (size == 0) size = q.line.length > 48 ? 17 : 19;
    final style = TextStyle(fontSize: size, height: 1.4, fontWeight: bold == null ? FontWeight.w700 : FontWeight.w400, color: ink ?? (bold == null ? t.textPrimary : t.textSecondary));
    final small = TextStyle(fontSize: 12, height: 16 / 12, color: t.textTertiary);
    final strong = TextStyle(fontWeight: FontWeight.w800, color: t.isDark ? t.brandInk : _mint), said = TextStyle(fontWeight: FontWeight.w700, color: t.isDark ? t.brandInk : _mint);
    // left aligned, as before (Jun 1/3)
    final words = Wrap(spacing: 6, runSpacing: 8, alignment: WrapAlignment.start, crossAxisAlignment: WrapCrossAlignment.end, children: [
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
          // a faint line under each word that opens a card (v3, 12/31)
          style: style.copyWith(decoration: TextDecoration.underline, decorationThickness: 1.5, decorationColor: t.textPrimary.withValues(alpha: 0.16))),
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
    final grade = answered ? q.gradeWritten(n, written, lookup: lookup) : null;
    final ink = switch (grade) {
      WrittenGrade.right || WrittenGrade.nearly => _mint, // a slip is right (12/31)
      WrittenGrade.wrong => _red,
      null => _mint,
    };
    final now = !answered && n == _writing;
    // A3: a box for each letter (설정 → 실험중 → 단어 쓰기 칸).
    final want = q.typedWords[n];
    if (!answered && !_writeChips && context.model.settings.quizWriteBoxes && want.length <= 14) {
      return GestureDetector(
        onTap: () {
          setState(() => _writing = n);
          _writeFocus[n].requestFocus();
        },
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var k = 0; k < want.length; k++)
            Container(
              width: 26,
              height: 34,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: k < written.length ? (t.isDark ? t.marker : _mintPale) : _faint(t),
                borderRadius: BorderRadius.circular(7),
                border: Border(bottom: BorderSide(color: now && k == written.length ? _mint : Colors.transparent, width: 2)),
              ),
              child: Text(k < written.length ? written[k] : '', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: t.textPrimary)),
            ),
        ]),
      );
    }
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
          color: !answered ? (now ? (t.isDark ? t.marker : _mintPale) : _faint(t)) : ink.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(8),
          border: Border(bottom: BorderSide(color: answered ? ink : (now ? _mint : t.textTertiary), width: 2)),
        ),
        child: Text(
          // A1: written right in the blank, the caret after it
          answered ? q.typedWords[n] : (now && !_writeChips ? '$written|' : (written.isEmpty ? ' ' : written)),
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
          if (q.gradeWritten(n, c.text, lookup: lookup) != WrittenGrade.right) (n, c.text.trim(), q.gradeWritten(n, c.text, lookup: lookup)),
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
      // The keyboard is up at once and writes into the blank itself (A1) or its boxes (A3); the
      // field it types into isn't seen (12/31).
      input = Column(
        children: [
          for (final (n, c) in fields.indexed)
            SizedBox(
              height: 1,
              child: Opacity(
                opacity: 0,
              child: TextField(
                inputFormatters: [FilteringTextInputFormatter.deny(RegExp(r'\s'))], // one word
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
    final single = q.slots.length == 1 && q.kind != QuizKind.half && q.kind != QuizKind.build && q.kind != QuizKind.listen;
    _ChipLook lookOf(int i) => answered
        ? (inBlanks
            ? (placed.contains(i) ? _ChipLook.gone : _ChipLook.dim)
            : (rightChips.contains(i) ? _ChipLook.right : (placed.contains(i) ? _ChipLook.wrong : _ChipLook.dim)))
        : (placed.contains(i) ? (single ? _ChipLook.picked : _ChipLook.gone) : _ChipLook.idle);
    // One blank: its words two by two (v3, 12/31); three in one row (Jun 1/3).
    if (single && q.chips.length == 3) {
      return IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _Chip(q.chips[i], wide: true, reading: showReading ? _wordReading(q.chips[i]) : null, look: lookOf(i), onTap: answered ? null : () => _edit(() => placed = [i])),
            ),
          ],
        ]),
      );
    }
    if (single && q.chips.length <= 4) {
      Widget one(int i) => _Chip(
            q.chips[i],
            wide: true,
            reading: showReading ? _wordReading(q.chips[i]) : null,
            look: lookOf(i),
            onTap: answered ? null : () => _edit(() => placed = [i]),
          );
      return Column(children: [
        for (var i = 0; i < q.chips.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: one(i)),
                const SizedBox(width: 8),
                Expanded(child: i + 1 < q.chips.length ? one(i + 1) : const SizedBox()),
              ]),
            ),
          ),
      ]);
    }
    return Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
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
    if (q.options.length == 3) {
      return [
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, o) in q.options.indexed) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: one(o))],
          ]),
        ),
      ];
    }
    return [
      for (var i = 0; i < q.options.length; i += 2)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: one(q.options[i])),
              const SizedBox(width: 8),
              Expanded(child: i + 1 < q.options.length ? one(q.options[i + 1]) : const SizedBox()),
            ]),
          ),
        ),
    ];
  }

  // ── The feedback ──

  /// What the dictionary says of the line's word [i], read in the line.
  QuizWord? _info(int i) => lookup?.call(q.tokens[i].word, q.translation, QuizQuestion.textUpTo(q.tokens, i), QuizQuestion.textAfter(q.tokens, i));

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
      for (final text in next.kind == QuizKind.next ? next.before : [next.line]) {
        Speech.instance.prepare(text, (run!.step + k).isEven ? Voice.f1 : Voice.m2, language: _spoken(text));
      }
      return;
    }
  }

  /// The longest the microphone waits for the line read aloud (QA #147).
  static const voiceWait = Duration(seconds: 8);

  /// J, K and L read their line (J: the two before it) as soon as they are shown (QA, 2026-12-22).
  void _readAloud() {
    if (finished || run!.done || _back != null || !readAloudKinds.contains(q.kind)) return;
    final isNext = q.kind == QuizKind.next;
    final text = isNext ? q.before.join('\n') : q.line;
    final step = run!.step;
    _voicePending = true;
    void done() {
      if (!mounted || run?.step != step || !_voicePending) return;
      _voiceTimer?.cancel();
      _voicePending = false;
      // a voice that never ends doesn't keep 11's choices asleep
      if (isNext && !_readDone) setState(() => _readDone = true);
      _tune();
    }

    // Never waits for ever: a voice that does not come back leaves the microphone to it.
    _voiceTimer?.cancel();
    _voiceTimer = Timer(voiceWait, done);
    Future<void>.delayed(const Duration(milliseconds: 350), () async {
      bool still() => mounted && !finished && run?.step == step && !answered;
      if (isNext) {
        if (still()) await _readLines(step);
        done();
        return;
      }
      // Once more when no sound came (the voice wasn't ready, QA 12/29).
      if (still() && !await Speech.instance.say(text, voice: _voice, language: _spoken(text)) && still() && Speech.instance.pending.value == null) {
        await Speech.instance.say(text, voice: _voice, language: _spoken(text));
      }
      done();
    });
  }

  Timer? _voiceTimer;

  /// 11: how many words of the lines before have been read, as the voice reads them, and whether
  /// it is done; the choices wait for it (v3, 12/31).
  int _readWords = 0;
  bool _readDone = false;

  /// 11: the lines before read one by one, a second between them, each marked as it is read
  /// (Jun 1/3: they ran into one, and the words' timing was off). [slow] for 🐢.
  int _readTurn = 0;

  /// The line being read now, -1 when none.
  int _readingNow = -1;
  Future<void> _readLines(int step, {bool slow = false}) async {
    final turn = ++_readTurn; // heard again: the reading before stops
    bool still() => mounted && !finished && run?.step == step && turn == _readTurn;
    final lines = q.before;
    for (final (k, line) in lines.indexed) {
      if (!still()) return;
      setState(() {
        _readWords = max(_readWords, k + 1);
        _readingNow = k;
      });
      final language = _spoken(line);
      // the next line made while this one is read, so the pause stays a second
      if (k + 1 < lines.length) Speech.instance.prepare(lines[k + 1], _voice, language: _spoken(lines[k + 1]));
      if (!await Speech.instance.say(line, voice: _voice, language: language, slow: slow) && still() && Speech.instance.pending.value == null) {
        await Speech.instance.say(line, voice: _voice, language: language, slow: slow);
      }
      if (k + 1 < lines.length) await Future<void>.delayed(const Duration(seconds: 1));
    }
    if (still()) {
      setState(() {
        _readDone = true;
        _readingNow = -1;
      });
    }
  }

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
          _Push(tr('계속'), onPressed: goOn),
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
    Widget card(String shown, QuizWord info, ValueChanged<Offset> open) => _FocusWord(
          onTap: open,
          word: shown,
          info: info,
          // Nothing is saved to the word book by itself.
          onSave: () => model.toggleWord(info.headword, info.meanings.take(2).join(', '), songID: widget.songID, index: q.lineIndex, lang: _wordLang(info)),
          saved: model.collection.isWordSaved(info.headword, lang: _wordLang(info)),
          language: info.language,
        );
    final ink2 = t.isDark ? (ok ? t.brandInk : _wrong) : (ok ? _mint : _red);
    return Container(
      color: t.isDark ? Color.alphaBlend((ok ? _mint : _red).withValues(alpha: 0.18), t.background) : (ok ? _mintPale : _redPale),
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.6),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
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
              // v3 (12/31): "정답!" with its check, or "정답: rise".
              child: Row(children: [
                if (ok) ...[Icon(Icons.check_circle_rounded, size: 18, color: ink2), const SizedBox(width: 5)],
                Flexible(
                  child: Text(
                    pairs ? tr('다 맞췄어요!') : (ok ? tr('정답!') : tr('정답: {0}', [_answerText(q)])),
                    style: TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w800, color: ink2),
                  ),
                ),
                if (speakable != null && (Dictionaries.covers(speakable, 'ko') || _isJapanese(speakable)))
                  SayButton(speakable, voice: _voice, language: _spoken(speakable), color: ink, visualDensity: VisualDensity.compact),
              ]),
            ),
          ),
          if (ok ? null : _whyAsk(picks) case final ask?)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: t.brandInk,
                backgroundColor: t.brandInk.withValues(alpha: 0.1),
                side: BorderSide(color: t.brandInk.withValues(alpha: 0.4)),
                shape: const StadiumBorder(),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.auto_awesome, size: 14),
              label: Text(tr('AI 해설'), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              onPressed: () => _showWhy(q, ask),
            ),
        ]),
        Flexible(
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // A slip in a written word: what was written, and the word (rize → rise).
              if (_slipLine case final slip?)
                Padding(
                  padding: const EdgeInsets.only(top: 2, bottom: 2),
                  child: Text(slip, style: TextStyle(fontSize: 15, height: 22 / 15, fontWeight: FontWeight.w700, color: ink2)),
                ),
              // The line, with what belongs to it: save it, or its explanation (Jun 1/2).
              // 05: a card for each of its lines (Jun 1/3)
              if (q.rows.isNotEmpty)
                for (final r in q.rows) ...[const SizedBox(height: 8), _lineCard(t, r, misplaced: const {}, marked: r.slots.toSet())]
              else if (q.lineIndex >= 0) ...[const SizedBox(height: 8), _lineCard(t, q, misplaced: misplaced)],
              if (q.grammar case final g?) ...[const SizedBox(height: 10), _grammarBox(t, g)],
              for (final i in _explained) ...[const SizedBox(height: 10), card(q.tokens[i].word, _info(i)!, (at) => _bigCard(q, i, at))],
              // an idiom asked (M, or its meaning in F) has its card like a word (QA, 2026-12-22)
              if (q.idiomMeanings.isNotEmpty && q.prompt.isNotEmpty) ...[
                const SizedBox(height: 10),
                card(q.prompt, QuizWord(headword: q.prompt, pos: '숙어', meanings: q.idiomMeanings), (at) => _idiomCard(q, at)),
              ],
              if (picks.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(tr('내가 고른 답'), style: TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w600, color: t.textTertiary)),
                for (final (shown, info) in picks) ...[const SizedBox(height: 6), card(shown, info, (at) => _otherCard(shown, at))],
              ],
            ]),
          ),
        ),
        const SizedBox(height: 12),
        _Push(_back == null ? tr('계속') : tr('다음 문제'), onPressed: goOn, color: ink2),
      ]),
    );
  }



  /// The line of the question under its answer, with its translation, its star and its explanation.
  /// [misplaced]: the words put in the wrong place, marked instead of the words asked.
  Widget _lineCard(AppTheme t, QuizQuestion q, {required Set<int> misplaced, Set<int>? marked}) {
    final model = context.model;
    final saved = model.collection.isSaved(widget.songID, q.lineIndex);
    final asked = misplaced.isNotEmpty ? misplaced : (marked ?? (_asked.length < q.tokens.length ? _asked.toSet() : const <int>{}));
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 2, 6),
      decoration: BoxDecoration(color: t.background, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _lyric(
              q,
              style: TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: t.textPrimary),
              mark: asked.contains,
              markStyle: TextStyle(fontWeight: FontWeight.w800, color: t.brandInk, backgroundColor: misplaced.isEmpty ? null : t.marker),
            ),
            if (q.translation != null) ...[
              const SizedBox(height: 3),
              _translation(t, q, TextStyle(fontSize: 13, height: 18 / 13, color: t.textSecondary)),
            ],
          ]),
        ),
        IconButton(
          tooltip: tr('세부 설명'),
          icon: Icon(Icons.menu_book_rounded, size: 20, color: t.textPrimary),
          onPressed: () => showLineDetail(context, songID: widget.songID, index: q.lineIndex, canReplay: false),
        ),
        IconButton(
          tooltip: saved ? tr('저장한 문장에서 빼기') : tr('문장 저장'),
          icon: Icon(saved ? Icons.star_rounded : Icons.star_outline_rounded, size: 22, color: saved ? t.brandInk : t.textPrimary),
          onPressed: () => model.toggleSaved(widget.songID, q.lineIndex),
        ),
      ]),
    );
  }

  /// Why the pick is wrong, in a sheet from below: the AI is asked only when the button is tapped (Jun 1/2).
  void _showWhy(QuizQuestion q, ({String asked, String picked, String? of}) ask) {
    final key = (q, ask.picked);
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: context.theme.surface,
      builder: (_) => _WhySheet(
        answer: _whyAnswer(q),
        picked: ask.picked,
        ask: () => _whys[key] ??= _askWhy(q, ask),
        again: () => _whys.remove(key),
      ),
    );
  }

  String _whyAnswer(QuizQuestion q) => q.isWrite
      ? q.typedWords.join(', ')
      : (q.kind == QuizKind.meaning || q.kind == QuizKind.grammarMeaning) && !q.isFill
          ? q.answer
          : q.slotWords.join(', ');

  /// The AI's reasons for the wrong answers of this go, kept for 이전 문제.
  final _whys = <(QuizQuestion, String), Future<QuizWhy>>{};

  /// What to ask the AI about a wrong answer: only where one of several was picked, and with an AI in the cloud.
  ({String asked, String picked, String? of})? _whyAsk(List<(String, QuizWord)> picks) {
    final e = context.readModel.currentEngine();
    if (e is! CloudChatEngine || !e.isAvailable || q.lineIndex < 0) return null;
    if ((q.kind == QuizKind.meaning || q.kind == QuizKind.grammarMeaning) && !q.isFill) {
      final picked = option;
      if (picked == null) return null;
      return (asked: 'What does "${q.prompt}" mean in this line?', picked: picked, of: picks.firstOrNull?.$1);
    }
    // AI 해설 where a wrong pick can be told why (Jun 1/3): 01, 03 Lv1·2, 04, 06, 07, 09, 12; not
    // where it is the order (03 Lv3·4, 08), the pairs or the voice.
    final blank = [for (final (i, t) in q.tokens.indexed) q.slots.contains(i) ? '___' : t.raw].join(' ');
    if (q.isWrite) {
      final written = [for (final c in _fieldsFor(q)) c.text.trim()].where((w) => w.isNotEmpty).join(', ');
      if (written.isEmpty) return null;
      return (asked: 'Which word goes in the blank: $blank', picked: written, of: null);
    }
    if (!(_asksWords || q.kind == QuizKind.idiom || (q.isFill && (q.kind == QuizKind.grammarMeaning || q.kind == QuizKind.grammarFind)))) return null;
    final words = [for (var n = 0; n < q.slots.length; n++) _wordAt(n) ?? '-'];
    if (words.every((w) => w == '-')) return null;
    return (
      asked: 'Which word goes in the blank: $blank',
      picked: words.join(', '),
      of: null
    );
  }

  Future<QuizWhy> _askWhy(QuizQuestion q, ({String asked, String picked, String? of}) ask) {
    final model = context.readModel;
    return (model.currentEngine() as CloudChatEngine)
        .quizWhy(line: q.line, translation: q.translation, asked: ask.asked, answer: _whyAnswer(q), picked: ask.picked, pickedOf: ask.of, target: model.targetFor(widget.songID))
        .timeout(const Duration(seconds: 15));
  }

  /// The answer, for "정답: …".
  String _answerText(QuizQuestion q) {
    if (q.rows.isNotEmpty) return [for (final x in q.rows) x.slotWords.single].join(' · ');
    if (q.isWrite) return q.typedWords.join(' ');
    if (q.isFill) return q.slots.length > 3 ? q.line : q.slotWords.join(' ');
    if (q.options.isNotEmpty && q.answer.isNotEmpty) return q.answer;
    return q.line;
  }

  /// A written word right but for a slip: "rize → rise".
  String? get _slipLine {
    if (!q.isWrite || right != true) return null;
    final fields = _fieldsFor(q);
    final out = [
      for (final (n, c) in fields.indexed)
        if (q.gradeWritten(n, c.text, lookup: lookup) == WrittenGrade.nearly) '${c.text.trim()} → ${q.typedWords[n]}',
    ];
    return out.isEmpty ? null : out.join(', ');
  }

  /// The grammar card asked about, in short, and the way to all of the line's cards.
  Widget _grammarBox(AppTheme t, GrammarCard g) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(14, 6, 2, 4),
    decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(12)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // its star, as a word's (Jun 1/3)
        Row(children: [
          Expanded(
            child: Text(
              '${g.title} · ${g.meaning}',
              style: TextStyle(fontSize: 15, height: 21 / 15, fontWeight: FontWeight.w700, color: t.textPrimary),
            ),
          ),
          GrammarStar(g, language: Dictionaries.grammarLanguage(q.line, target) ?? 'ko', songID: widget.songID, index: q.lineIndex),
        ]),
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
        builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 8, color: hot ? t.gold : t.textPrimary, backgroundColor: _faint(t)),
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

/// A dashed rounded edge: the place of the line to come (11).
class _Dashed extends CustomPainter {
  final Color color;
  const _Dashed({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14)));
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 12) {
        canvas.drawPath(m.extractPath(d, min(d + 6, m.length)), p);
      }
    }
  }

  @override
  bool shouldRepaint(_Dashed old) => old.color != color;
}

/// Ruled lines [pitch] apart, the first one [pitch] down, under words put in order.
class _NoteLines extends CustomPainter {
  final double pitch;
  final Color color;
  const _NoteLines({required this.pitch, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    for (var y = pitch - 2; y <= size.height; y += pitch) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(_NoteLines old) => old.pitch != pitch || old.color != color;
}

/// The song's cover, and under it a bubble whose tail points up at it (03, 04, 06, 07, 12).
class _AlbumBubble extends StatelessWidget {
  final Widget cover;
  final Widget child;

  /// The cover at the left and the bubble beside it, its tail to the left (v3 12, over the keyboard).
  final bool side;
  const _AlbumBubble({required this.cover, required this.child, this.side = false});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final fill = t.isDark ? t.surface : const Color(0xFFF7F8F9), edge = t.isDark ? t.stroke : const Color(0xFFDCDEE3);
    if (side) {
      return Row(children: [
        cover,
        const SizedBox(width: 14),
        Expanded(
          child: Stack(clipBehavior: Clip.none, alignment: Alignment.centerLeft, children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(16), border: Border.all(color: edge, width: 1.5)),
              child: child,
            ),
            Positioned(
              left: -7,
              child: Transform.rotate(
                angle: -pi / 4,
                child: Container(width: 13, height: 13, decoration: BoxDecoration(color: fill, border: Border(top: BorderSide(color: edge, width: 1.5), left: BorderSide(color: edge, width: 1.5)))),
              ),
            ),
          ]),
        ),
      ]);
    }
    return Column(children: [
      cover,
      const SizedBox(height: 12),
      Stack(clipBehavior: Clip.none, alignment: Alignment.topCenter, children: [
        // the width of the screen, as before (Jun 1/3)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(16), border: Border.all(color: edge, width: 1.5)),
          child: Center(child: child),
        ),
        // the tail: a square turned, its top half above the bubble, over its edge
        Positioned(
          top: -7,
          child: Transform.rotate(
            angle: pi / 4,
            child: Container(width: 13, height: 13, decoration: BoxDecoration(color: fill, border: Border(top: BorderSide(color: edge, width: 1.5), left: BorderSide(color: edge, width: 1.5)))),
          ),
        ),
      ]),
    ]);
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
    // v3 (12/31): every choice stands up, a border of 2 and 4 under it; a used chip leaves its
    // place in grey, without its word.
    final (fill, edge, ink) = switch (look) {
      _ChipLook.idle => (t.background, t.isDark ? t.stroke : const Color(0xFFDCDEE3), t.textPrimary),
      _ChipLook.picked => (t.isDark ? t.marker : _mintPale, _mint, t.textPrimary),
      _ChipLook.gone => (_faint(t), _faint(t), Colors.transparent),
      _ChipLook.right => (t.isDark ? Color.alphaBlend(_mint.withValues(alpha: 0.25), t.background) : _mintPale, _mint, t.isDark ? t.textPrimary : _mint),
      _ChipLook.wrong => (t.isDark ? Color.alphaBlend(_red.withValues(alpha: 0.2), t.background) : _redPale, _red, t.isDark ? t.textPrimary : _red),
      _ChipLook.dim => (t.background, _faint(t), t.textTertiary),
    };
    final gone = look == _ChipLook.gone;
    return Semantics(
      button: onTap != null,
      selected: look == _ChipLook.picked,
      child: ExcludeSemantics(
        excluding: gone,
        child: Container(
          width: wide ? double.infinity : null,
          padding: gone ? const EdgeInsets.fromLTRB(0, 0, 0, 4) : const EdgeInsets.fromLTRB(2, 2, 2, 4),
          decoration: BoxDecoration(color: gone ? Colors.transparent : edge, borderRadius: BorderRadius.circular(14)),
          child: Material(
            color: fill,
            borderRadius: BorderRadius.circular(gone ? 14 : 12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onTap == null
                  ? null
                  : () {
                      Haptics.tap();
                      onTap!();
                    },
              child: Container(
                // the word chips are smaller than the 2×2 choices, as drawn
                constraints: BoxConstraints(minHeight: wide ? 54 : 42, minWidth: wide ? 54 : 42),
                padding: EdgeInsets.symmetric(horizontal: gone ? (wide ? 16 : 16) : (wide ? 14 : 14), vertical: gone ? 10 : 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: wide ? 17 : 16, height: 22 / 17, fontWeight: FontWeight.w600, color: ink)),
                    if (reading != null && reading!.isNotEmpty)
                      Text(reading!, style: TextStyle(fontSize: 11, height: 14 / 11, color: gone ? Colors.transparent : t.textTertiary)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A button that stands up (v3, 12/31): 50 high, 14 round, its edge 4 under it. The check at the
/// bottom, and 계속 in the colour of the answer.
class _Push extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final Color? color;
  const _Push(this.label, {this.onPressed, this.color});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final on = onPressed != null;
    final fill = on ? (color ?? t.textPrimary) : _faint(t);
    final edge = on ? Color.lerp(fill, Colors.black, 0.35)! : _faint(t);
    final ink = on ? (color == null ? t.background : Colors.white) : t.textTertiary;
    return Semantics(
      button: true,
      enabled: on,
      label: label,
      excludeSemantics: true,
      child: Container(
        height: 52,
        padding: const EdgeInsets.only(bottom: 4),
        decoration: BoxDecoration(color: edge, borderRadius: BorderRadius.circular(14)),
        child: Material(
          color: fill,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onPressed,
            child: Center(child: Text(label, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: ink))),
          ),
        ),
      ),
    );
  }
}

/// The AI's reasons for a wrong answer: why the answer is right, and why the pick isn't.
class _WhySheet extends StatefulWidget {
  final String answer, picked;
  final Future<QuizWhy> Function() ask;

  /// Forgets a failed try, before another.
  final VoidCallback again;
  const _WhySheet({required this.answer, required this.picked, required this.ask, required this.again});

  @override
  State<_WhySheet> createState() => _WhySheetState();
}

class _WhySheetState extends State<_WhySheet> {
  late Future<QuizWhy> _why = widget.ask();

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return SafeArea(
      top: false,
      child: FutureBuilder<QuizWhy>(
        future: _why,
        builder: (_, s) {
          final busy = s.connectionState != ConnectionState.done;
          final why = busy ? null : s.data;
          Widget part(String label, Color color, String word, String? text) => Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.rich(TextSpan(children: [
                    TextSpan(text: '$label  ', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color)),
                    TextSpan(text: word, style: TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w700, color: t.textPrimary)),
                  ])),
                  if (busy) const Padding(padding: EdgeInsets.only(top: 8), child: SkeletonLines(count: 2)),
                  if (text != null && text.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(text, style: TextStyle(fontSize: 15, height: 23 / 15, color: t.textPrimary)),
                  ],
                ]),
              );
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Icon(Icons.auto_awesome, size: 17, color: t.brandInk, semanticLabel: 'AI'),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    busy ? tr('왜 틀렸는지 찾는 중이에요') : (why == null ? tr('해설을 못 가져왔어요') : tr('왜 틀렸을까요?')),
                    style: TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w700, color: t.brandInk),
                  ),
                ),
                if (!busy && why == null)
                  TextButton(
                    onPressed: () => setState(() {
                      widget.again();
                      _why = widget.ask();
                    }),
                    child: Text(tr('다시 시도'), style: TextStyle(fontSize: 14, color: t.textPrimary)),
                  ),
                IconButton(
                  tooltip: tr('닫기'),
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.close_rounded, size: 22, color: t.textSecondary),
                  onPressed: () => Navigator.pop(context),
                ),
              ]),
              part(tr('정답'), t.brandInk, widget.answer, why?.right),
              part(tr('내가 고른 답'), _wrong, widget.picked, why?.wrong),
              if (why != null) ...[
                const SizedBox(height: 16),
                Text(tr('AI 해설은 틀릴 수 있어요.'), style: TextStyle(fontSize: 11, height: 14 / 11, color: t.textTertiary)),
              ],
            ]),
          );
        },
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

  /// Opens the full word card, by where it was tapped.
  final ValueChanged<Offset> onTap;
  const _FocusWord({required this.word, required this.info, required this.onSave, required this.saved, this.language, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final form = info.headword.toLowerCase() == word.toLowerCase() ? word : '$word → ${info.headword}';
    return Semantics(
      button: true,
      child: Material(
        color: t.background,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: Haptics.tap,
          onTapUp: (d) => onTap(d.globalPosition),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 4, 8),
            child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(form, style: TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w700, color: t.textPrimary)),
              if (info.reading case final reading?) Text(reading, style: TextStyle(fontSize: 13, height: 18 / 13, color: t.textSecondary)),
              Icon(Icons.open_in_full_rounded, size: 10, color: t.textTertiary),
            ]),
            const SizedBox(height: 2),
            Text(info.meanings.take(2).join(', '), style: TextStyle(fontSize: 13, height: 18 / 13, color: t.textSecondary)),
          ]),
        ),
        LevelChip(info.headword, language: language),
        if (onSave != null)
          IconButton(
            tooltip: saved ? tr('단어장에서 빼기') : tr('단어장에 저장'),
            visualDensity: const VisualDensity(vertical: -2),
            icon: Icon(saved ? Icons.star_rounded : Icons.star_outline_rounded, size: 22, color: saved ? t.brandInk : t.textPrimary),
            onPressed: onSave,
          ),
            ]),
          ),
        ),
      ),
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
  /// 발음 of a line and of a word, while it is on (Jun 1/3: the switch did nothing here).
  final String? Function(String line)? lineReading;
  final String? Function(String word)? wordReading;
  const _RowsBoard({super.key, required this.rows, this.over = false, required this.onDone, this.lineReading, this.wordReading});

  @override
  State<_RowsBoard> createState() => _RowsBoardState();
}

class _RowsBoardState extends State<_RowsBoard> {
  late int at = widget.over ? widget.rows.length : 0;
  final picked = <int, String>{};
  Timer? _on;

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
    final size = 21.0; // the wheel makes the others smaller
    final ink = t.textPrimary;
    final style = TextStyle(fontSize: size, height: 1.35, fontWeight: FontWeight.w700, color: ink);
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
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final n = widget.rows.length;
    // The line on turn sits in the middle; when all are done the last one stays there.
    final focus = min(at, n - 1);
    final q = at < n ? widget.rows[at] : null;
    // A wheel (05 확정, 12/31): the further a line is from the middle, the smaller, fainter and more
    // tilted away; answered, it turns one line on.
    const scales = [1.0, 0.82, 0.68], fades = [1.0, 0.42, 0.24, 0.12], tilts = [0.0, 18.0, 30.0];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // the lines as dots, the one on turn long
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < n; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == at ? 22 : 8,
            height: 8,
            decoration: BoxDecoration(color: i <= at ? t.textPrimary : _faint(t), borderRadius: BorderRadius.circular(4)),
          ),
      ]),
      const SizedBox(height: 10),
      SizedBox(
        height: 300,
        child: ClipRect(
          child: Stack(alignment: Alignment.center, children: [
            for (var i = 0; i < n; i++)
              if ((i - focus).abs() <= 3)
                TweenAnimationBuilder<double>(
                  key: ValueKey(i),
                  tween: Tween(end: (i - focus).toDouble()),
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOut,
                  builder: (_, d, child) {
                    final k = d.abs().clamp(0.0, 2.0);
                    double lerp(List<double> v) => v[k.floor()] + (v[min(k.floor() + 1, v.length - 1)] - v[k.floor()]) * (k - k.floor());
                    final y = d.abs() <= 1 ? 96.0 * d : d.sign * (96 + 64 * (d.abs() - 1));
                    return Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.0015)
                        ..translateByDouble(0, y, 0, 1)
                        ..rotateX(-d.sign * lerp(tilts) * pi / 180)
                        ..scaleByDouble(lerp(scales), lerp(scales), 1, 1),
                      child: Opacity(opacity: (at >= n ? 1.0 : lerp(fades)).clamp(0.0, 1.0), child: child),
                    );
                  },
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    _row(t, i),
                    // not before it is answered: the 발음 would give the word away
                    if (i == focus && (picked.containsKey(i) || widget.over) ? widget.lineReading?.call(widget.rows[i].line) : null case final r?)
                      Text(r, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, height: 16 / 12, color: t.textTertiary)),
                    if (i == focus && widget.rows[i].translation != null) ...[
                      const SizedBox(height: 4),
                      Text(widget.rows[i].translation!, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, height: 18 / 13, color: t.textSecondary)),
                    ],
                  ]),
                ),
          ]),
        ),
      ),
      const SizedBox(height: 16),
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
                            reading: widget.wordReading?.call(q.chips[j]),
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
  final _lit = <int>{}; // pairs just made, bright for a moment before they go grey (Jun 1/3)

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
        final made = word!;
        _lit.add(made);
        Timer(const Duration(milliseconds: 700), () {
          if (mounted) setState(() => _lit.remove(made));
        });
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
    // A pair made lights up with a pop, then goes grey (Jun 1/3).
    _ChipLook look(int i, int? picked, int? missed) => done.contains(i)
        ? (_lit.contains(i) ? _ChipLook.right : _ChipLook.dim)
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


/// The quiz's letters are Pretendard, the v3 drawings' font (1/2). At the size of the other
/// screens, not made bigger (Jun 1/3).
class _DesignScale extends StatelessWidget {
  const _DesignScale({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(textTheme: theme.textTheme.apply(fontFamily: 'Pretendard'), primaryTextTheme: theme.primaryTextTheme.apply(fontFamily: 'Pretendard')),
      child: DefaultTextStyle.merge(style: const TextStyle(fontFamily: 'Pretendard'), child: child),
    );
  }
}
/// The slow sound's turtle as a line drawing (v3 08-10), not the emoji.
class _Turtle extends CustomPainter {
  final Color color;
  const _Turtle(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // the shell, a dome on a line
    final shell = Rect.fromLTRB(w * 0.08, h * 0.12, w * 0.74, h * 1.1);
    canvas.drawArc(shell, pi, pi, false, p);
    canvas.drawLine(Offset(w * 0.02, h * 0.62), Offset(w * 0.8, h * 0.62), p);
    // the pattern on it
    canvas.drawLine(Offset(w * 0.41, h * 0.14), Offset(w * 0.41, h * 0.62), p);
    canvas.drawArc(Rect.fromLTRB(w * 0.2, h * 0.3, w * 0.62, h * 0.9), pi, pi, false, p);
    // the head and the feet
    canvas.drawCircle(Offset(w * 0.88, h * 0.5), h * 0.13, p);
    canvas.drawLine(Offset(w * 0.2, h * 0.62), Offset(w * 0.16, h * 0.88), p);
    canvas.drawLine(Offset(w * 0.6, h * 0.62), Offset(w * 0.64, h * 0.88), p);
  }

  @override
  bool shouldRepaint(_Turtle old) => old.color != color;
}
