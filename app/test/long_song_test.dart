import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/llm.dart';
import 'package:lyrics_translator/core/models.dart';

/// Answers every line it is asked for; the part at [failsAt] is refused for the minute's limit.
class _Engine extends CloudChatEngine {
  final int? failsAt;
  final asked = <String>[];
  _Engine({this.failsAt}) : super('k', 'm', null);
  @override
  String get id => 'test';
  @override
  EngineKind get kind => EngineKind.gemini;
  @override
  Future<String> complete({required String system, required String user, required int maxTokens}) async {
    if (asked.length == failsAt) throw const LLMError(LLMErrorKind.invalidKey);
    asked.add(user);
    return jsonEncode({
      'lines': [for (final m in RegExp(r'^(\d+)\t', multiLine: true).allMatches(user)) {'i': int.parse(m[1]!), 't': '줄 ${m[1]}'}],
    });
  }
}

/// A light model translates a hundred lines of rap worse than thirty (Jun 1/2): a long song goes in parts.
void main() {
  List<LyricLine> song(int n, [int width = 40]) => [for (var i = 0; i < n; i++) LyricLine(songID: 's', index: i, text: '$i '.padRight(width, 'a'))];

  test('a usual song is asked for at once, a long one in even parts', () {
    expect(CloudChatEngine.parts(song(45)).length, 1);
    final long = CloudChatEngine.parts(song(105));
    expect([for (final p in long) p.length], everyElement(inInclusiveRange(22, 30)));
    expect([for (final p in long) for (final l in p) l.index], [for (var i = 0; i < 105; i++) i]);
    // few lines, but full ones
    expect(CloudChatEngine.parts(song(48, 90)).length, greaterThan(2));
    expect(CloudChatEngine.parts(const []), [isEmpty]);
  });

  test('each part has the whole song to read, and every line comes once', () async {
    final e = _Engine(), lines = song(105);
    final got = await e.translateSong(lines, Language.korean).toList();
    expect([for (final r in got) r.index], [for (var i = 0; i < 105; i++) i]);
    expect(got, everyElement(isA<Translated>()));
    expect(e.asked.length, CloudChatEngine.parts(lines).length);
    expect(e.asked, everyElement(contains(lines.last.text)));
    final short = _Engine();
    await short.translateSong(song(20), Language.korean).toList();
    expect(short.asked.single, isNot(contains('whole song')));
  });

  test('a part that fails ends the job with what has arrived', () async {
    final got = <int>[];
    await expectLater(() async {
      await for (final r in _Engine(failsAt: 2).translateSong(song(105), Language.korean)) {
        got.add(r.index);
      }
    }(), throwsA(isA<LLMError>()));
    expect(got.length, inInclusiveRange(44, 60));
  });
}
