import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/song_level.dart';

/// The levels of the songs in the collection, worked out on the phone when a song is first shown
/// and kept, so the dictionaries are not read again. Outside the collection file, like the quiz.
class SongLevelStore {
  static const _key = 'song.levels.v1';
  final SharedPreferences prefs;

  /// Called when levels have been worked out.
  final VoidCallback onReady;
  SongLevelStore(this.prefs, this.onReady);

  /// Song id -> [what it was worked out from, level]. No level (null) is kept too.
  late final Map<String, (String, int?)> _known = () {
    try {
      final raw = jsonDecode(prefs.getString(_key) ?? '{}') as Map;
      return {for (final e in raw.entries) e.key as String: ((e.value as List)[0] as String, (e.value as List)[1] as int?)};
    } catch (_) {
      return <String, (String, int?)>{};
    }
  }();
  final _waiting = <String, (String, String, List<String>)>{}; // id -> (from, language, lines)
  final _failed = <String>{};
  bool _busy = false;

  /// What a level depends on: the rules, the language learned and the lyrics.
  static String _from(List<String> lines, String? language) {
    var h = 0x811c9dc5;
    for (final c in lines.join('\n').codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xffffffff;
    }
    return '${SongLevels.version}:$language:${h.toRadixString(16)}';
  }

  /// The level of a song, or null while it is worked out (then [onReady]) and for a song without one.
  int? level(String id, List<String> lines, String target) {
    if (lines.isEmpty) return null;
    final language = SongLevels.languageFor(lines, target), from = _from(lines, language);
    final known = _known[id];
    if (known != null && known.$1 == from) return known.$2;
    if (language != null && !_failed.contains(from)) {
      _waiting[id] = (from, language, lines);
      if (!_busy) {
        _busy = true;
        Future.microtask(_work);
      }
    }
    return null;
  }

  Future<void> _work() async {
    try {
      while (_waiting.isNotEmpty) {
        final language = _waiting.values.first.$2;
        final batch = {for (final e in _waiting.entries) if (e.value.$2 == language) e.key: e.value};
        _waiting.removeWhere((id, _) => batch.containsKey(id));
        try {
          final files = <String, Uint8List>{};
          for (final name in SongLevels.files(language)) {
            final d = await rootBundle.load('assets/dict/$name.json.gz');
            files[name] = d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes);
          }
          final found = await _measure(language, files, {for (final e in batch.entries) e.key: e.value.$3});
          for (final e in batch.entries) {
            _known[e.key] = (e.value.$1, found[e.key]);
          }
          await prefs.setString(_key, jsonEncode({for (final e in _known.entries) e.key: [e.value.$1, e.value.$2]}));
          onReady();
        } catch (e) {
          // Without a level the song is as before; not tried again until the next start.
          debugPrint('song levels: $e');
          _failed.addAll([for (final b in batch.values) b.$1]);
        }
      }
    } finally {
      _busy = false;
    }
  }

  /// Apart, so that the isolate gets only what it needs.
  static Future<Map<String, int?>> _measure(String language, Map<String, Uint8List> files, Map<String, List<String>> songs) => Isolate.run(() {
        final meter = SongLevels.from(language, (name) => files[name]!);
        return {for (final e in songs.entries) e.key: meter.measure(e.value)};
      });

}
