import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/dictionary.dart';

/// The word-card dictionaries in assets/dict, read on first use and kept (QA #124).
class Dictionaries {
  static final instance = Dictionaries._();
  Dictionaries._();

  Future<KoDict>? _ko;
  Future<EnDict>? _en;
  Future<Map<String, int>>? _enLevels, _koLevels;
  Map<String, int>? _enLevelsNow, _koLevelsNow;

  /// Tests hand in dictionaries already read, as the isolate that reads the assets does not run
  /// inside a widget test's fake time.
  @visibleForTesting
  void useForTests({KoDict? ko, EnDict? en}) {
    if (ko != null) _ko = Future.value(ko);
    if (en != null) _en = Future.value(en);
  }

  static final _hangul = RegExp(r'[가-힣]');
  static final _latin = RegExp(r'[A-Za-z]');

  /// Whether a lyric word gets a card when lines are translated into `target` (English or
  /// Korean): Korean words open the Korean-English card, English words the English-Korean one.
  /// Both, whichever way the song is translated: a K-pop line mixes the two, and a learner of
  /// either language wants both words.
  static bool covers(String word, String target) =>
      (target == 'en' || target == 'ko') && (_hangul.hasMatch(word) || _latin.hasMatch(word));

  /// Makes the card for a word once its dictionary is read. The card is made again with more
  /// context (the line's translation, then its explanation) as that arrives; null when no
  /// dictionary covers the word or none has a reading of it. [before] is the line's text up to the
  /// word: it tells 걸다 (기대 걸어) from 걷다 (길을 걸어). With [after], the text after it, an English
  /// word in a phrase (give you up) gets the phrase's card.
  Future<DictCard? Function(String? context)> cardMaker(String word, String target, {String? before, String? after}) async {
    if (!covers(word, target)) return (_) => null;
    if (_hangul.hasMatch(word)) {
      final d = await ko();
      return (c) => d.card(word, translation: c, before: before, after: after);
    }
    final d = await en();
    return (c) => d.card(word, translation: c, before: after == null ? null : before, after: after);
  }

  /// A word's level, Lv.1 (easy) to Lv.30 (hard): Korean words by their dictionary form
  /// (사랑하다), English words as written, lowercased (held has the level of hold). Null for a
  /// word no level file has. An idiom has its own level (see [levelIn]). From
  /// assets/dict/*_levels.json.gz (tools/dict/levels.py, idioms by tools/dict/idiom_levels.py).
  Future<int?> level(String word) async {
    final ko = _hangul.hasMatch(word);
    final map = await (ko ? (_koLevels ??= _loadLevels('ko')) : (_enLevels ??= _loadLevels('en')));
    return levelIn(map, word, korean: ko);
  }

  /// The level when its file has been read already, else null; see [level].
  int? levelNow(String word) {
    final ko = _hangul.hasMatch(word);
    final map = ko ? _koLevelsNow : _enLevelsNow;
    return map == null ? null : levelIn(map, word, korean: ko);
  }

  static int? levelIn(Map<String, int> map, String word, {required bool korean}) {
    final w = word.trim();
    if (w.isEmpty) return null;
    // An idiom (give up, 기대를 걸다) has its own level under its words with spaces; only that
    // exact key is looked up, never its words one by one.
    if (w.contains(RegExp(r'\s'))) {
      final k = w.split(RegExp(r'\s+')).join(' ');
      return map[korean ? k : k.toLowerCase().replaceAll('’', "'")];
    }
    if (korean) return map[w];
    final k = w.toLowerCase().replaceAll('’', "'").replaceAll(RegExp(r"[^a-z']"), '');
    return map[k] ?? map[k.replaceAll(RegExp(r"^'+|'+$"), '')] ?? (k.endsWith("in'") ? map['${k.substring(0, k.length - 1)}g'] : null);
  }

  Future<Map<String, int>> _loadLevels(String lang) async {
    try {
      final b = await _read('assets/dict/${lang}_levels.json.gz');
      final m = await Isolate.run(() => decodeDictionary(b).map((k, v) => MapEntry(k, (v as num).toInt())));
      if (lang == 'ko') {
        _koLevelsNow = m;
      } else {
        _enLevelsNow = m;
      }
      return m;
    } catch (_) {
      if (lang == 'ko') {
        _koLevels = null;
      } else {
        _enLevels = null;
      }
      rethrow;
    }
  }

  Future<KoDict> ko() => _ko ??= _loadKo();
  Future<EnDict> en() => _en ??= _loadEn();

  // A failed read is not kept, so the next tap tries again.
  Future<KoDict> _loadKo() async {
    try {
      final b = await _read('assets/dict/ko_en.json.gz');
      return await Isolate.run(() => KoDict.fromJson(decodeDictionary(b)));
    } catch (_) {
      _ko = null;
      rethrow;
    }
  }

  Future<EnDict> _loadEn() async {
    try {
      final b = await _read('assets/dict/en_ko.json.gz');
      return await Isolate.run(() => EnDict(decodeDictionary(b)));
    } catch (_) {
      _en = null;
      rethrow;
    }
  }

  static Future<Uint8List> _read(String path) async {
    final data = await rootBundle.load(path);
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }
}
