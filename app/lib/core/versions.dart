/// Which kind of recording a title or album names: "하루하루 (Acoustic Ver.)", "Love Story (Taylor's
/// Version)", "Live at the Royal Albert Hall". The music services list these next to the original
/// under the same name, and title matching drops the brackets, so the app compares these tags to
/// play the recording the user chose (#86, #105, 하루하루 played acoustic).
class VersionTags {
  static final _patterns = <String, RegExp>{
    'acoustic': RegExp(r'acoustic|unplugged|어쿠스틱', caseSensitive: false),
    'live': RegExp(r'\blive\b|라이브|\bconcert\b|콘서트', caseSensitive: false),
    'remix': RegExp(r'\bre-?mix(es|ed)?\b|\b(club|extended|dance|edm|house) mix\b|리믹스', caseSensitive: false),
    'inst': RegExp(r'\binst\b|instrumental|\bmr\b|반주|off[ -]?vocal', caseSensitive: false),
    'karaoke': RegExp(r'karaoke|노래방|originally performed|in the style of|made famous', caseSensitive: false),
    'version': RegExp(r'\bver\b|\bversion\b|버전', caseSensitive: false),
    'remaster': RegExp(r'remaster|리마스터', caseSensitive: false),
    'speed': RegExp(r'sped[ -]?up|speed[ -]?up|slowed|nightcore|\b8d\b|reverb', caseSensitive: false),
    'demo': RegExp(r'\bdemo\b', caseSensitive: false),
    'acappella': RegExp(r'a ?cappella|acapella', caseSensitive: false),
    'arranged': RegExp(r'\bpiano\b|피아노|orchestra|오케스트라|\bsymphonic\b', caseSensitive: false),
  };

  /// Albums that gather songs from other records ("BIGBANG Best Collection"); the original album
  /// comes before them.
  static final _compilation = RegExp(r'best of|\bbest\b|greatest hits|\bhits\b|collection|anthology|essentials|베스트', caseSensitive: false);

  static final _bracketed = RegExp(r'[\(\[\{]([^\)\]\}]*)[\)\]\}]');
  static final _dashed = RegExp(r'\s[-–—]\s(.*)$');

  /// The tags of a title, read only in its brackets and after " - ": "하루하루 (Acoustic Ver.)" →
  /// {acoustic, version}, "Song - Live" → {live}. The title's own words do not count: "Live While
  /// We're Young" and "Mr. Simple" are originals.
  static Set<String> ofTitle(String title) => of([
        for (final m in _bracketed.allMatches(title)) m[1]!,
        if (_dashed.firstMatch(title) case final m?) m[1]!,
      ].join(' / '));

  /// The tags [text] has anywhere in it.
  static Set<String> of(String? text) {
    if (text == null || text.isEmpty) return const {};
    return {for (final e in _patterns.entries) if (e.value.hasMatch(text)) e.key};
  }

  /// The tags of an album name, compilations included.
  static Set<String> ofAlbum(String? album) => {...of(album), if (album != null && _compilation.hasMatch(album)) 'compilation'};

  /// How far [got] is from the recording [want] asks for, 0 when it is the same kind: each tag
  /// [want] has and [got] lacks weighs more than any number of tags [got] adds, so "하루하루
  /// (Acoustic)" finds "하루하루 (Acoustic Ver.)" before the original.
  static int distance(Set<String> want, Set<String> got) => want.difference(got).length * 100 + got.difference(want).length;
}
