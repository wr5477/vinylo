import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/lyrics.dart';
import '../core/song_level.dart';

/// The levels of the songs in the collection, worked out on the phone when a song is first shown
/// and kept, so the dictionaries are not read again. Outside the collection file, like the quiz.
/// Also those of search results ([readHit]): only the number is kept, never the lyrics.
class SongLevelStore {
  static const _key = 'song.levels.v1';
  final SharedPreferences prefs;

  /// Called when levels of songs in the collection have been worked out.
  final VoidCallback onReady;
  SongLevelStore(this.prefs, this.onReady);

  /// Song id -> [what it was worked out from, level, language]. No level (null) is kept too.
  late final Map<String, (String, int?, String?)> _known = () {
    try {
      final raw = jsonDecode(prefs.getString(_key) ?? '{}') as Map;
      return {for (final e in raw.entries) e.key as String: ((e.value as List)[0] as String, (e.value as List)[1] as int?, (e.value as List).elementAtOrNull(2) as String?)};
    } catch (_) {
      return <String, (String, int?, String?)>{};
    }
  }();
  final _waiting = <String, (String, String, List<String>)>{}; // id -> (from, target, lines)
  final _failed = <String>{};
  bool _busy = false;

  Future<void> _save() => prefs.setString(_key, jsonEncode({for (final e in _known.entries) e.key: [e.value.$1, e.value.$2, e.value.$3]}));

  /// What a level depends on: the rules, the reader's language and the lyrics.
  static String _from(List<String> lines, String target) {
    var h = 0x811c9dc5;
    for (final c in lines.join('\n').codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xffffffff;
    }
    return '${SongLevels.version}:$target:${h.toRadixString(16)}';
  }

  /// The level of a song, or null while it is worked out (then [onReady]) and for a song without one.
  int? level(String id, List<String> lines, String target) {
    if (lines.isEmpty) return null;
    final from = _from(lines, target);
    final known = _known[id];
    if (known != null && known.$1 == from) return known.$2;
    if (!_failed.contains(from)) {
      _waiting[id] = (from, target, lines);
      if (!_busy) {
        _busy = true;
        Future.microtask(_work);
      }
    }
    return null;
  }

  /// The language the level of a song is about, once worked out; see [SongLevels.languageFor].
  String? language(String id) => _known[id]?.$3;

  Future<void> _work() async {
    try {
      while (_waiting.isNotEmpty) {
        final target = _waiting.values.first.$2;
        final batch = {for (final e in _waiting.entries) if (e.value.$2 == target) e.key: e.value};
        _waiting.removeWhere((id, _) => batch.containsKey(id));
        final songs = {for (final e in batch.entries) e.key: e.value.$3};
        final left = {...batch};
        try {
          final languages = await _languages(songs, target);
          for (final language in languages.values.toSet()) {
            final these = {for (final e in songs.entries) if (languages[e.key] == language) e.key: e.value};
            final found = await _measure(language, target, these);
            for (final id in these.keys) {
              _known[id] = (batch[id]!.$1, found[id], language);
              left.remove(id);
            }
            await _save();
            onReady();
          }
        } catch (e) {
          // Without a level the song is as before; not tried again until the next start.
          debugPrint('song levels: $e');
          _failed.addAll([for (final b in left.values) b.$1]);
        }
      }
    } finally {
      _busy = false;
      _rest();
    }
  }

  static Future<Map<String, String?>> _languages(Map<String, List<String>> songs, String target) =>
      Isolate.run(() => {for (final e in songs.entries) e.key: SongLevels.languageFor(e.value, target)});

  // ── Search results ──

  /// How many lyrics are asked for at the same time, and how many levels of results are kept.
  static const _atOnce = 4, _hitsKept = 500;
  static const _hit = 'lrclib:';
  final _turns = <Completer<void>>[];
  int _reading = 0;

  String _hitFrom(String target) => '${SongLevels.version}:$target';

  /// Whether the level of LRCLIB upload [id] is known, and the level (null: it has none).
  (bool, int?) hit(int id, String target) {
    final known = _known['$_hit$id'];
    return known != null && known.$1 == _hitFrom(target) ? (true, known.$2) : (false, null);
  }

  /// The level of LRCLIB upload [id] by its [lyrics], which are read for this and dropped. Null
  /// when it has none, cannot be read, or is no longer [wanted] when its turn comes.
  Future<int?> readHit(int id, String target, Future<String?> Function() lyrics, {required bool Function() wanted}) async {
    if (_reading >= _atOnce) {
      final turn = Completer<void>();
      _turns.add(turn);
      await turn.future;
    } else {
      _reading++;
    }
    final String? text;
    try {
      final (known, level) = hit(id, target);
      if (known || !wanted()) return level;
      text = await lyrics();
    } finally {
      // The turn goes to the next one waiting.
      if (_turns.isEmpty) {
        _reading--;
      } else {
        _turns.removeAt(0).complete();
      }
    }
    if (text == null) return null;
    final lines = [for (final l in LRCParser.parse(text).lines) l.text];
    final String? language;
    final int? level;
    try {
      language = (await _languages({'': lines}, target))[''];
      level = (await _measure(language, target, {'': lines}))[''];
    } catch (e) {
      debugPrint('song levels: $e');
      return null;
    } finally {
      _rest();
    }
    _known.remove('$_hit$id');
    _known['$_hit$id'] = (_hitFrom(target), level, language);
    final hits = [for (final k in _known.keys) if (k.startsWith(_hit)) k];
    hits.take(hits.length > _hitsKept ? hits.length - _hitsKept : 0).toList().forEach(_known.remove);
    await _save();
    return level;
  }

  // ── The isolate that reads ──

  final _meters = <String, Future<_Meter>>{};
  int _held = 0, _using = 0;

  /// While the search is open the dictionaries stay read, from the start, so that levels come with
  /// the results; [release] when it closes.
  void hold(String target) {
    _held++;
    _meter(target == 'ko' ? 'en' : 'ko').then<void>((_) {}, onError: (Object e) => debugPrint('song levels: $e'));
  }

  void release() {
    _held--;
    _rest();
  }

  Future<_Meter> _meter(String language) => _meters[language] ??= _Meter.start(language)
    ..then<void>((_) {}, onError: (Object _) {
      _meters.remove(language);
    });

  Future<Map<String, int?>> _measure(String? language, String target, Map<String, List<String>> songs) async {
    if (language == null) return const {};
    if (language == target) return {for (final id in songs.keys) id: 0}; // all in the reader's own
    _using++;
    try {
      return await (await _meter(language)).measure(songs);
    } finally {
      _using--;
    }
  }

  /// Lets the dictionaries go when nothing needs them.
  void _rest() {
    if (_held > 0 || _using > 0 || _busy) return;
    for (final m in _meters.values) {
      m.then<void>((m) => m.stop(), onError: (Object _) {});
    }
    _meters.clear();
  }
}

/// [SongLevels] of one language in an isolate of its own: reading the dictionaries takes a second.
class _Meter {
  final Isolate _isolate;
  final SendPort _to;
  final ReceivePort _from;
  final _asked = <int, Completer<Map<String, int?>>>{};
  int _next = 0;
  _Meter._(this._isolate, this._to, this._from);

  static Future<_Meter> start(String language) async {
    final files = <String, Uint8List>{};
    for (final name in SongLevels.files(language)) {
      final d = await rootBundle.load('assets/dict/$name.json.gz');
      files[name] = d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes);
    }
    final from = ReceivePort();
    final ready = Completer<SendPort>();
    _Meter? meter;
    from.listen((m) {
      if (m is SendPort) {
        ready.complete(m);
      } else if (m case (final int n, final Map<String, int?> found)) {
        meter?._asked.remove(n)?.complete(found);
      } else {
        // An error of the isolate: [error, stack].
        final e = StateError('$m');
        if (!ready.isCompleted) ready.completeError(e);
        for (final c in [...?meter?._asked.values]) {
          c.completeError(e);
        }
        meter?._asked.clear();
      }
    });
    try {
      final isolate = await Isolate.spawn(_run, (from.sendPort, language, files), onError: from.sendPort);
      return meter = _Meter._(isolate, await ready.future, from);
    } catch (_) {
      from.close();
      rethrow;
    }
  }

  static void _run((SendPort, String, Map<String, Uint8List>) m) {
    final (to, language, files) = m;
    final meter = SongLevels.from(language, (name) => files[name]!);
    final from = ReceivePort();
    to.send(from.sendPort);
    from.listen((m) {
      final (n, songs) = m as (int, Map<String, List<String>>);
      to.send((n, {for (final e in songs.entries) e.key: meter.measure(e.value)}));
    });
  }

  Future<Map<String, int?>> measure(Map<String, List<String>> songs) {
    final done = _asked[_next] = Completer<Map<String, int?>>();
    _to.send((_next++, songs));
    return done.future;
  }

  void stop() {
    _isolate.kill();
    _from.close();
  }
}
