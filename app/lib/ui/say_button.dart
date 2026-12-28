import 'dart:math';

import 'package:flutter/material.dart';

import '../app/i18n.dart';
import '../app/natural_voice.dart';
import '../app/speech.dart';

/// The sound button of a word or a line. It makes the sound as soon as it is on screen, and turns
/// while the sound isn't there yet. Without a [voice] the two voices take turns, tap by tap and
/// from one button to the next.
class SayButton extends StatefulWidget {
  final String text;
  final Voice? voice;
  final double size;
  final Color color;
  final VisualDensity? visualDensity;

  /// 'es' for Spanish, 'ja' for Japanese; else the letters tell.
  final String? language;

  /// Slower (0.7x), for the turtle button beside the usual one (QA #148, 2026-12-28).
  final bool slow;

  /// In place of the speaker.
  final String? emoji;
  final String? tooltip;
  const SayButton(this.text,
      {super.key, this.voice, this.size = 22, required this.color, this.visualDensity, this.language, this.slow = false, this.emoji, this.tooltip});

  @override
  State<SayButton> createState() => _SayButtonState();
}

class _SayButtonState extends State<SayButton> {
  /// The voice that wasn't heard last.
  static Voice _next = Voice.f1;
  Voice _turn = _next;
  int _waiting = 0, _taps = 0;
  bool _mine = false; // the sound playing was started here, not by the other speed's button

  Voice get _voice => widget.voice ?? _turn;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void didUpdateWidget(SayButton old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text && old.voice == widget.voice && old.language == widget.language && old.slow == widget.slow) return;
    if (old.text != widget.text) _turn = _next;
    _prepare();
  }

  void _prepare() => Speech.instance.prepare(widget.text, _voice, language: widget.language, slow: widget.slow);

  @override
  void dispose() {
    if (_waiting != 0) Speech.instance.forget();
    super.dispose();
  }

  Future<void> _say() async {
    final tap = ++_taps, voice = _voice;
    setState(() {
      _waiting = tap;
      _mine = true;
    });
    void here() {
      if (mounted && _waiting == tap) setState(() => _waiting = 0);
    }

    final said = Speech.instance.say(widget.text, voice: voice, language: widget.language, onSound: here, slow: widget.slow);
    if (widget.voice == null) {
      _turn = _next = voice.other;
      _prepare();
    }
    await said;
    here();
    if (mounted && _taps == tap) setState(() => _mine = false);
  }

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: widget.tooltip ?? tr('발음 듣기'),
        visualDensity: widget.visualDensity,
        // Moving from the tap on, while the sound is still being made (QA 12/29).
        icon: _waiting != 0
            ? SoundWave(color: widget.color, height: widget.size, bars: 4, playing: true)
            // While its sound plays, wherever it was started from, the icon moves (QA, 2026-12-22).
            : ValueListenableBuilder(
                valueListenable: Speech.instance.sounding,
                builder: (_, now, _) => now != null && now == widget.text.trim() && (widget.emoji == null || _mine)
                    ? SoundWave(color: widget.color, height: widget.size, bars: 4, playing: true)
                    : widget.emoji != null
                        ? SizedBox.square(
                            dimension: widget.size,
                            child: FittedBox(child: Text(widget.emoji!, style: TextStyle(fontSize: widget.size))),
                          )
                        : Icon(Icons.volume_up_rounded, size: widget.size, color: widget.color),
              ),
        onPressed: _say,
      );
}

/// The sound of a line as one button cut in two, as Duolingo has it (QA 12/29): the usual speed
/// on the left, slow (the turtle) on the right. The half that was asked moves at once, while the
/// sound is still being made, so a short wait doesn't look like nothing happened.
class SoundButtons extends StatefulWidget {
  final String text;
  final Voice? voice;
  final String? language;
  final Color color;

  /// The tall pair of K (듣고 배치하기); else one as tall as a line.
  final bool big;
  const SoundButtons(this.text, {super.key, this.voice, this.language, required this.color, this.big = false});

  @override
  State<SoundButtons> createState() => _SoundButtonsState();
}

class _SoundButtonsState extends State<SoundButtons> {
  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void didUpdateWidget(SoundButtons old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text || old.voice != widget.voice || old.language != widget.language) _prepare();
  }

  void _prepare() {
    final voice = widget.voice ?? Voice.f1;
    Speech.instance.prepare(widget.text, voice, language: widget.language);
    Speech.instance.prepare(widget.text, voice, language: widget.language, slow: true);
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.big ? 72.0 : 44.0, w = widget.big ? 96.0 : 52.0, icon = widget.big ? 34.0 : 22.0;
    final edge = widget.color.withValues(alpha: 0.35);
    Widget half(bool slow) => Semantics(
          button: true,
          label: slow ? tr('천천히 듣기') : tr('발음 듣기'),
          excludeSemantics: true,
          child: InkWell(
            onTap: () => Speech.instance.say(widget.text, voice: widget.voice ?? Voice.f1, language: widget.language, slow: slow),
            child: SizedBox(
              width: w,
              height: h,
              child: Center(
                child: ValueListenableBuilder(
                  valueListenable: Speech.instance.pending,
                  builder: (_, now, _) => now != null && now.$1 == widget.text.trim() && now.$2 == slow
                      ? SoundWave(color: widget.color, height: icon, bars: 4, playing: true)
                      : slow
                          ? Text('🐢', style: TextStyle(fontSize: icon * 0.9, height: 1))
                          : Icon(Icons.volume_up_rounded, size: icon, color: widget.color),
                ),
              ),
            ),
          ),
        );
    return Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(widget.big ? 18 : 14), side: BorderSide(color: edge, width: 1.5)),
      clipBehavior: Clip.antiAlias,
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        half(false),
        Container(width: 1.5, height: h * 0.6, color: edge),
        half(true),
      ]),
    );
  }
}

/// The turtle alone, as a button: the slow sound beside something that plays the usual one.
class SlowButton extends StatelessWidget {
  final String text;
  final Voice? voice;
  final String? language;
  final Color color;
  final double size;
  const SlowButton(this.text, {super.key, this.voice, this.language, required this.color, this.size = 56});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tr('천천히 듣기'),
        excludeSemantics: true,
        child: Material(
          color: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: color.withValues(alpha: 0.35), width: 1.5)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Speech.instance.say(text, voice: voice ?? Voice.f1, language: language, slow: true),
            child: SizedBox.square(
              dimension: size,
              child: Center(
                child: ValueListenableBuilder(
                  valueListenable: Speech.instance.pending,
                  builder: (_, now, _) => now != null && now.$1 == text.trim() && now.$2
                      ? SoundWave(color: color, height: size * 0.4, bars: 4, playing: true)
                      : Text('🐢', style: TextStyle(fontSize: size * 0.42, height: 1)),
                ),
              ),
            ),
          ),
        ),
      );
}

/// A sound's wave: bars that move while it plays and rest when it doesn't.
class SoundWave extends StatefulWidget {
  final Color color;
  final double height;
  final int bars;
  final bool playing;
  const SoundWave({super.key, required this.color, required this.height, this.bars = 5, required this.playing});

  @override
  State<SoundWave> createState() => _SoundWaveState();
}

class _SoundWaveState extends State<SoundWave> with SingleTickerProviderStateMixin {
  late final _clock = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void didUpdateWidget(SoundWave old) {
    super.didUpdateWidget(old);
    if (old.playing != widget.playing) _run();
  }

  void _run() {
    if (widget.playing && !MediaQuery.of(context).disableAnimations) {
      if (!_clock.isAnimating) _clock.repeat();
    } else {
      _clock.stop();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  /// A still wave, high in the middle, so it reads as sound when nothing plays.
  double _rest(int i) => 0.3 + 0.5 * sin(pi * (i + 0.5) / widget.bars) * (i.isEven ? 1 : 0.6);

  @override
  Widget build(BuildContext context) {
    final n = widget.bars;
    // Bars and gaps share the width of a square as tall as the wave, or more for many bars.
    final width = n <= 5 ? widget.height / (n * 1.7) : widget.height / 7;
    return AnimatedBuilder(
      animation: _clock,
      builder: (_, _) => SizedBox(
        height: widget.height,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < n; i++)
            Container(
              width: width,
              height: widget.height *
                  (widget.playing ? 0.25 + 0.75 * (0.5 + 0.5 * sin(_clock.value * 2 * pi * (1 + i % 3 * 0.5) - i * 1.3)).abs() : _rest(i)),
              margin: EdgeInsets.only(left: i == 0 ? 0 : width * 0.7),
              decoration: BoxDecoration(color: widget.color, borderRadius: BorderRadius.circular(99)),
            ),
        ]),
      ),
    );
  }
}
