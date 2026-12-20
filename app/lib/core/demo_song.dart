/// The short song written for onboarding (assets/onboarding/demo_en.json, demo_ko.json): lyrics,
/// translation, 발음, notes and three questions, so the first song works without a key or network.
class DemoSong {
  final String title, artist;

  /// The line to tap, with [notes] about it.
  final int spotlight;
  final List<DemoLine> lines;
  final List<DemoNote> notes;
  final List<DemoQuestion> quiz;
  const DemoSong({required this.title, required this.artist, required this.spotlight, required this.lines, required this.notes, required this.quiz});

  /// [Song.sourceProvider] of this song in the collection. It is not the user's own song: it stays
  /// off the server, has no recording to play, and no album art is looked up for it.
  static const provider = 'onboarding';

  factory DemoSong.fromJson(Map<String, dynamic> j) => DemoSong(
        title: j['title'] as String,
        artist: j['artist'] as String,
        spotlight: j['spotlight'] as int,
        lines: [for (final l in j['lines'] as List) DemoLine(l['text'] as String, l['t'] as String, l['r'] as String)],
        notes: [for (final n in j['notes'] as List) DemoNote(n['label'] as String, n['body'] as String)],
        quiz: [for (final q in j['quiz'] as List) DemoQuestion.fromJson(q as Map<String, dynamic>)],
      );
}

class DemoLine {
  final String text, translation, reading;
  const DemoLine(this.text, this.translation, this.reading);
}

class DemoNote {
  final String label, body;
  const DemoNote(this.label, this.body);
}

enum DemoKind { blank, meaning, pairs }

class DemoQuestion {
  final DemoKind kind;

  /// The line it is about (blank and meaning).
  final int? line;
  final String prompt, answer;
  final List<String> choices;

  /// Lyric word and its meaning (pairs).
  final List<(String, String)> pairs;

  /// How a Korean answer sounds, for people who cannot read it yet.
  final Map<String, String> sounds;
  const DemoQuestion(this.kind, {this.line, this.prompt = '', this.answer = '', this.choices = const [], this.pairs = const [], this.sounds = const {}});

  factory DemoQuestion.fromJson(Map<String, dynamic> j) => DemoQuestion(
        DemoKind.values.byName(j['kind'] as String),
        line: j['line'] as int?,
        prompt: j['prompt'] as String? ?? '',
        answer: j['answer'] as String? ?? '',
        choices: [...(j['choices'] as List? ?? const []).cast<String>()],
        pairs: [for (final p in j['pairs'] as List? ?? const []) (p[0] as String, p[1] as String)],
        sounds: (j['r'] as Map? ?? const {}).cast<String, String>(),
      );
}
