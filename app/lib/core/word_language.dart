import 'llm.dart';

/// Tells Spanish from English in a song, for its word cards and its voice (QA #129): once is 열하나 in
/// a Spanish line and 한 번 in an English one. First the song as a whole, then the line, then the word
/// itself: the smaller piece only changes the answer when it is sure.
class WordLanguage {
  /// How common a word is in Spanish and in English: 100 x (10 x zipf) of the first + the second.
  final Map<String, int> _common;

  /// Common words of Portuguese, Italian, French and Catalan that neither of the two has.
  final Set<String> _other;
  WordLanguage(this._common, this._other);

  factory WordLanguage.fromJson(Map<String, dynamic> d) =>
      WordLanguage((d['w'] as Map<String, dynamic>).map((k, v) => MapEntry(k, (v as num).toInt())), {for (final x in d['x'] as List) x as String});

  static final _word = RegExp(r"[a-zà-öø-ÿœ]+(?:'[a-z]+)*", caseSensitive: false);
  static final _spanishOnly = RegExp('[ñ¿¡]', caseSensitive: false);
  static final _accent = RegExp('[áéíóú]');
  static final _foreign = RegExp('[àâãäåæçèêëìîïòôõöøùûýÿœß]');

  static const _sounds = {'la', 'na', 'da', 'ba', 'pa', 'ra', 'ta', 'du', 'do', 'oh', 'ooh', 'ah', 'eh', 'uh', 'ay', 'ey', 'hey', 'yeah', 'woah', 'mm', 'hmm'};

  static List<String> _tokens(String text) =>
      [for (final m in _word.allMatches(text.toLowerCase().replaceAll('’', "'"))) m[0]!];

  /// How much one word speaks for Spanish (above 0) or English (below), at most 2.5 either way: the
  /// tenfold difference in how common it is.
  double _lean(String w) {
    final c = _common[w];
    if (c != null) return ((c ~/ 100 - c % 100) / 10).clamp(-2.5, 2.5);
    if (w.contains('ñ')) return 2.5;
    if (_accent.hasMatch(w)) return 1;
    if (RegExp("(ing|n't|'s|'re|'ll|'ve|'d|'m)\$").hasMatch(w)) return -1;
    return 0;
  }

  /// The sum over the different words of [text]: "no, no, no" counts once.
  double _score(String text) {
    var sum = _spanishOnly.hasMatch(text) ? 2.0 : 0.0;
    final words = _tokens(text).toSet();
    // "la la la", "na na, hey": sounds, not the Spanish article
    if (words.every(_sounds.contains)) return sum;
    for (final w in words) {
      sum += _lean(w);
    }
    return sum;
  }

  final _songs = <int, String?>{};

  /// The song's language when it is clearly one: 'es', 'en', or another one's code, in which there
  /// are no Spanish cards. Null for a song that mixes, or too short to tell.
  String? song(Iterable<String> lines) {
    final key = Object.hashAll(lines);
    if (_songs.containsKey(key)) return _songs[key];
    if (_songs.length > 20) _songs.clear();
    return _songs[key] = _song(lines);
  }

  String? _song(Iterable<String> lines) {
    final text = lines.join('\n');
    final words = _tokens(text);
    if (words.isEmpty) return null;
    // Portuguese and Italian share many words with Spanish: their own common words tell them
    final set = words.toSet();
    final foreign = set.where((w) => _other.contains(w) || _foreign.hasMatch(w)).length;
    final spanish = set.where((w) => _lean(w) >= 1.5 && !_other.contains(w)).length;
    if (foreign >= 3 && foreign * 3 > spanish) return 'other';
    final sure = LanguageGuess.songLanguage(lines);
    if (sure == 'es') return _mostly(lines, 'es') ? 'es' : null;
    if (sure == 'en') return _mostly(lines, 'en') ? 'en' : null;
    if (sure == 'de' || sure == 'fr' || sure == 'tr') return sure;
    if (words.length < 4) return null;
    return _mostly(lines, 'es') ? 'es' : (_mostly(lines, 'en') ? 'en' : null);
  }

  /// Whether nearly all of the lines that tell are in [code].
  bool _mostly(Iterable<String> lines, String code) {
    var es = 0, en = 0;
    for (final l in lines.toSet()) {
      final s = _score(l);
      if (s >= 1.2) es++;
      if (s <= -1.2) en++;
    }
    final n = code == 'es' ? es : en;
    return n > 0 && n >= (es + en) * 0.85;
  }

  /// The line's language: 'es' or 'en'. A line that can't tell goes with the song, and one that
  /// speaks against its song has to be surer. In a song that mixes the two, a line that can't tell goes
  /// with the nearest one of [around] (the song's lines) that can, the one before it first.
  String line(String text, {required String? song, List<String> around = const []}) {
    if (song != null && song != 'es' && song != 'en') return 'en';
    final s = _score(text);
    final against = song == null ? 1.2 : 2.4;
    if (s >= (song == 'es' ? 0 : against)) return 'es';
    if (s <= (song == 'en' ? 0 : -against)) return 'en';
    return song ?? _beside(text, around) ?? 'en';
  }

  String? _beside(String text, List<String> around) {
    String same(String s) => _tokens(s).join(' ');
    final me = same(text);
    final at = around.indexWhere((l) => same(l) == me);
    if (at < 0) return null;
    for (var d = 1; d <= 4; d++) {
      for (final i in [at - d, at + d]) {
        if (i < 0 || i >= around.length) continue;
        final s = _score(around[i]);
        if (s.abs() >= 1.2) return s > 0 ? 'es' : 'en';
      }
    }
    return null;
  }

  /// The word's language in its line: the line's, but for a piece of the other language inside it
  /// ("I need you, mi amor"). A word both languages use (once, pie, sin) stays with the line.
  String word(String word, {required String line, required String? song, List<String> around = const []}) {
    final lang = this.line(line, song: song, around: around);
    if (song != null && song != 'es' && song != 'en') return 'en';
    final toks = _tokens(line);
    final w = _tokens(word).firstOrNull;
    if (w == null) return lang;
    double against(String t) => lang == 'es' ? -_lean(t) : _lean(t);
    final c = _common[w];
    final here = c == null ? 0 : (lang == 'es' ? c ~/ 100 : c % 100);
    if (against(w) < 1 || here > 42) return lang;
    final other = lang == 'es' ? 'en' : 'es';
    if (against(w) >= 2 && here < 32) return other;
    final i = toks.indexOf(w);
    final beside = [if (i > 0) toks[i - 1], if (i >= 0 && i + 1 < toks.length) toks[i + 1]];
    return beside.any((t) => against(t) >= 1) ? other : lang;
  }
}
