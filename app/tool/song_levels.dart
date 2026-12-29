import 'dart:convert';
import 'dart:io';

import 'package:lyrics_translator/core/song_level.dart';

/// The levels of songs, for tools/fill_shelves.mjs. Reads one JSON a line from stdin, {"lang", "lyrics"},
/// and writes the level (or null) a line, by the same rules as the app:
///
///   dart run tool/song_levels.dart < songs.jsonl      (in app/)
void main() {
  final meters = <String, SongLevels>{};
  for (String? row; (row = stdin.readLineSync(encoding: utf8)) != null;) {
    final j = jsonDecode(row!) as Map;
    final lang = j['lang'] as String;
    final meter = meters[lang] ??= SongLevels.from(lang, (name) => File('assets/dict/$name.json.gz').readAsBytesSync());
    stdout.writeln(meter.measure(const LineSplitter().convert(j['lyrics'] as String)));
  }
}
