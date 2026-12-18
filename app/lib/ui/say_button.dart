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
  const SayButton(this.text, {super.key, this.voice, this.size = 22, required this.color, this.visualDensity});

  @override
  State<SayButton> createState() => _SayButtonState();
}

class _SayButtonState extends State<SayButton> {
  /// The voice that wasn't heard last.
  static Voice _next = Voice.f1;
  Voice _turn = _next;
  int _waiting = 0, _taps = 0;

  Voice get _voice => widget.voice ?? _turn;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void didUpdateWidget(SayButton old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text && old.voice == widget.voice) return;
    if (old.text != widget.text) _turn = _next;
    _prepare();
  }

  void _prepare() => Speech.instance.prepare(widget.text, _voice);

  @override
  void dispose() {
    if (_waiting != 0) Speech.instance.forget();
    super.dispose();
  }

  Future<void> _say() async {
    final tap = ++_taps, voice = _voice;
    setState(() => _waiting = tap);
    void here() {
      if (mounted && _waiting == tap) setState(() => _waiting = 0);
    }

    final said = Speech.instance.say(widget.text, voice: voice, onSound: here);
    if (widget.voice == null) {
      _turn = _next = voice.other;
      _prepare();
    }
    await said;
    here();
  }

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tr('발음 듣기'),
        visualDensity: widget.visualDensity,
        icon: _waiting != 0
            ? SizedBox.square(
                dimension: widget.size,
                child: Padding(padding: const EdgeInsets.all(3), child: CircularProgressIndicator(strokeWidth: 2, color: widget.color)),
              )
            : Icon(Icons.volume_up_rounded, size: widget.size, color: widget.color),
        onPressed: _say,
      );
}
