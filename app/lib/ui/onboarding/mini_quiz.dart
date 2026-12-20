import 'package:flutter/material.dart';

import '../../app/i18n.dart';
import '../../app/platform_services.dart';
import '../../app/theme.dart';
import '../../core/demo_song.dart';
import '../components.dart';

/// The demo song's three questions: a blank, a meaning and the pairs. A wrong answer is tried
/// again; [onDone] gets how many were right at the first try.
class MiniQuiz extends StatefulWidget {
  final DemoSong demo;
  final ValueChanged<int> onDone;
  const MiniQuiz({super.key, required this.demo, required this.onDone});

  @override
  State<MiniQuiz> createState() => _MiniQuizState();
}

class _MiniQuizState extends State<MiniQuiz> {
  int _at = 0, _right = 0;
  int _misses = 0;
  bool _solved = false;

  /// Missed twice: the answer shows itself and the quiz goes on. Pairs end by themselves.
  bool get _shown => _misses >= 2 && _q.kind != DemoKind.pairs;

  DemoQuestion get _q => widget.demo.quiz[_at];

  void _answer(bool right) {
    setState(() {
      if (!right) {
        _misses++;
      } else if (!_solved) {
        _solved = true;
        if (_misses == 0) _right++;
      }
    });
    right ? Haptics.success() : Haptics.wrong();
  }

  void _next() {
    if (_at + 1 >= widget.demo.quiz.length) {
      Haptics.win();
      widget.onDone(_right);
      return;
    }
    setState(() {
      _at++;
      _misses = 0;
      _solved = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final q = _q;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${_at + 1} / ${widget.demo.quiz.length}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: t.brandInk)),
            const SizedBox(height: 6),
            Text(
              keepWords(switch (q.kind) {
                DemoKind.blank => tr('빈칸에 들어갈 말은?'),
                DemoKind.meaning => tr('무슨 뜻일까요?'),
                DemoKind.pairs => tr('뜻이 같은 것끼리 이어보세요'),
              }),
              style: TextStyle(fontSize: 23, height: 1.3, fontWeight: FontWeight.w800, letterSpacing: 0, color: t.textPrimary),
            ),
            const SizedBox(height: 20),
            if (q.kind == DemoKind.pairs)
              _Pairs(key: ValueKey(_at), pairs: q.pairs, sounds: q.sounds, onWrong: () => _answer(false), onAll: () => _answer(true))
            else
              _Choices(
                key: ValueKey(_at),
                prompt: q.kind == DemoKind.blank && (_solved || _shown) ? q.prompt.replaceFirst('___', q.answer) : q.prompt,
                hint: q.kind == DemoKind.blank ? widget.demo.lines[q.line!].translation : null,
                answer: q.answer,
                choices: q.choices,
                sounds: q.sounds,
                onAnswer: _answer,
              ),
          ]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            height: 26,
            child: Text(
              _solved ? tr('맞았어요!') : _shown ? tr('정답을 보여드릴게요. 다음으로 가요.') : (_misses > 0 ? tr('아쉬워요. 다시 골라보세요.') : ''),
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: _solved || _shown ? t.brandInk : const Color(0xFFE5484D)),
            ),
          ),
          PrimaryButton(tr('다음'), onPressed: _solved || _shown ? _next : null),
        ]),
      ),
    ]);
  }
}

/// A prompt and its four answers. The answers are put in an order that does not give the right one
/// away (the files list it first).
class _Choices extends StatefulWidget {
  final String prompt, answer;
  final String? hint;
  final List<String> choices;
  final Map<String, String> sounds;
  final ValueChanged<bool> onAnswer;
  const _Choices({super.key, required this.prompt, required this.answer, this.hint, required this.choices, this.sounds = const {}, required this.onAnswer});

  @override
  State<_Choices> createState() => _ChoicesState();
}

class _ChoicesState extends State<_Choices> {
  late final _order = mixed(widget.choices);
  final _wrong = <String>{};
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: t.surface, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.prompt, style: TextStyle(fontSize: 19, height: 1.4, fontWeight: FontWeight.w700, color: t.textPrimary)),
          if (widget.hint != null) ...[const SizedBox(height: 6), Text(keepWords(widget.hint!), style: TextStyle(letterSpacing: 0, fontSize: 14, color: t.textSecondary))],
        ]),
      ),
      const SizedBox(height: 16),
      for (final c in _order) _AnswerTile(c, sound: widget.sounds[c], state: _done && c == widget.answer ? true : (_wrong.contains(c) ? false : null), onTap: _done || _wrong.contains(c) ? null : () => _pick(c)),
    ]);
  }

  void _pick(String c) {
    final right = c == widget.answer;
    setState(() {
      if (!right) _wrong.add(c);
      _done = right || _wrong.length >= 2;
    });
    widget.onAnswer(right);
  }
}

class _Pairs extends StatefulWidget {
  final List<(String, String)> pairs;
  final Map<String, String> sounds;
  final VoidCallback onWrong, onAll;
  const _Pairs({super.key, required this.pairs, this.sounds = const {}, required this.onWrong, required this.onAll});

  @override
  State<_Pairs> createState() => _PairsState();
}

class _PairsState extends State<_Pairs> {
  late final _meanings = mixed([for (final p in widget.pairs) p.$2]);
  final _found = <String>{};
  String? _word, _meaning;

  void _tap({String? word, String? meaning}) {
    setState(() {
      _word = word ?? _word;
      _meaning = meaning ?? _meaning;
    });
    if (_word == null || _meaning == null) {
      Haptics.tap();
      return;
    }
    final right = widget.pairs.contains((_word!, _meaning!));
    setState(() {
      if (right) _found.add(_word!);
      _word = _meaning = null;
    });
    if (!right) {
      widget.onWrong();
    } else if (_found.length == widget.pairs.length) {
      widget.onAll();
    } else {
      Haptics.light();
    }
  }

  @override
  Widget build(BuildContext context) {
    final done = {for (final p in widget.pairs) if (_found.contains(p.$1)) p.$2};
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: Column(children: [
          for (final (w, _) in widget.pairs) _AnswerTile(w, sound: widget.sounds[w], state: _found.contains(w) ? true : null, chosen: _word == w, onTap: _found.contains(w) ? null : () => _tap(word: w)),
        ]),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(children: [
          for (final m in _meanings) _AnswerTile(m, state: done.contains(m) ? true : null, chosen: _meaning == m, onTap: done.contains(m) ? null : () => _tap(meaning: m)),
        ]),
      ),
    ]);
  }
}

/// The same order every time, with the first one moved away from the top.
List<String> mixed(List<String> l) => l.length < 3 ? l.reversed.toList() : [l[2], l[0], ...l.skip(3), l[1]];

class _AnswerTile extends StatelessWidget {
  final String text;
  final String? sound;

  /// Right, wrong, or not answered (null).
  final bool? state;
  final bool chosen;
  final VoidCallback? onTap;
  const _AnswerTile(this.text, {this.sound, this.state, this.chosen = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = context.theme;
    final right = state == true, wrong = state == false;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        button: true,
        selected: chosen || right,
        child: Pressable(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            constraints: const BoxConstraints(minHeight: 54),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: right || chosen ? t.marker : t.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: right || chosen ? t.brandInk : (wrong ? const Color(0xFFE5484D) : Colors.transparent), width: 1.5),
            ),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(keepWords(text), style: TextStyle(letterSpacing: 0, fontSize: 15.5, fontWeight: FontWeight.w600, color: wrong ? t.textTertiary : t.textPrimary)),
                  if (sound != null) Text(sound!, style: TextStyle(fontSize: 12, color: t.textTertiary)),
                ]),
              ),
              if (right) Icon(Icons.check_rounded, size: 20, color: t.brandInk),
              if (wrong) const Icon(Icons.close_rounded, size: 20, color: Color(0xFFE5484D)),
            ]),
          ),
        ),
      ),
    );
  }
}
