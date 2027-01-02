import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/llm.dart';
import '../core/models.dart';
import '../core/quiz_check.dart';

/// The words of each song as the AI checked them for the quiz and the word cards, a small file a song. Asked once; again
/// only when the lyrics, the translation, the language or the prompt has changed.
class QuizCheckStore {
  final Directory dir;
  QuizCheckStore(Directory base) : dir = Directory('${base.path}/QuizChecks');

  final _known = <String, (String, QuizCheck?)>{};
  final _asking = <String, Future<QuizCheck?>>{};

  /// A song the AI failed for is left alone for a while, so a key at its limit is not pressed.
  static const rest = Duration(minutes: 5);
  final _failed = <String, DateTime>{};

  File _file(String songID) => File('${dir.path}/${songID.replaceAll(RegExp('[^A-Za-z0-9-]'), '_')}.json');

  static String _from(List<LyricLine> lines, Map<int, String> translations, String target) {
    // by its letters: the quiz parts Japanese lines into words
    var h = 0x811c9dc5;
    for (final l in lines) {
      for (final c in '${QuizCheck.squash(l.text)}\n${translations[l.index] ?? ''}\n'.codeUnits) {
        h = ((h ^ c) * 0x01000193) & 0xffffffff;
      }
    }
    return '${QuizCheck.version}:$target:${h.toRadixString(16)}';
  }

  /// What is kept for the song as it is now, or null.
  QuizCheck? known(String songID, List<LyricLine> lines, Map<int, String> translations, String target) {
    final from = _from(lines, translations, target);
    final now = _known[songID] ??= _read(songID);
    return now.$1 == from ? now.$2 : null;
  }

  (String, QuizCheck?) _read(String songID) {
    try {
      final f = _file(songID);
      if (!f.existsSync()) return ('', null);
      final j = jsonDecode(f.readAsStringSync()) as Map;
      return (j['from'] as String, QuizCheck({...(j['wrong'] as List).cast<String>()}));
    } catch (_) {
      return ('', null);
    }
  }

  /// Asks [engine] about the song, unless it is being asked already or has just failed. Null when nothing came.
  Future<QuizCheck?> ask(String songID, List<LyricLine> lines, Map<int, String> translations, Language target, CloudChatEngine engine, FutureOr<List<CheckLine>> Function() words) {
    final from = _from(lines, translations, target.code), at = '$songID $from';
    if (_failed[at] case final at? when DateTime.now().difference(at) < rest) return Future.value();
    return _asking[at] ??= () async {
      try {
        final asked = await words();
        final check = asked.every((l) => l.items.isEmpty) ? const QuizCheck({}) : await engine.checkWords(asked, target);
        _keep(songID, from, check);
        return check;
      } catch (e) {
        // The quiz goes by the dictionary, as before.
        debugPrint('quiz check: $e');
        _failed[at] = DateTime.now();
        return null;
      } finally {
        unawaited(_asking.remove(at));
      }
    }();
  }

  /// Keeps [check] for the song with one of its lines translated anew: the words were judged by the line itself, so
  /// a single line is no reason to ask about the whole song again.
  void carry(String songID, QuizCheck check, List<LyricLine> lines, Map<int, String> translations, String target) =>
      _keep(songID, _from(lines, translations, target), check);

  void _keep(String songID, String from, QuizCheck check) {
    _known[songID] = (from, check);
    try {
      dir.createSync(recursive: true);
      _file(songID).writeAsStringSync(jsonEncode({'from': from, 'wrong': check.wrong.toList()}));
    } on FileSystemException catch (e) {
      debugPrint('quiz check not kept: ${e.message}');
    }
  }

  void forget(String songID) {
    _known.remove(songID);
    try {
      final f = _file(songID);
      if (f.existsSync()) f.deleteSync();
    } on FileSystemException catch (_) {}
  }
}
