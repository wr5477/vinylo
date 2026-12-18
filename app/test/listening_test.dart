import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/listening.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('one hearing serves several questions, and no words cross over', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const ear = MethodChannel('vinylo/ear');
    final calls = <String>[];
    messenger.setMockMethodCallHandler(const MethodChannel('plugin.csdcorp.com/speech_to_text'), (c) async => c.method == 'initialize' ? true : null);
    messenger.setMockMethodCallHandler(ear, (c) async {
      calls.add(c.method);
      return c.method == 'start' ? true : null;
    });
    Future<void> say(String text, {bool settled = false}) => messenger.handlePlatformMessage(
        'vinylo/ear',
        const StandardMethodCodec().encodeMethodCall(MethodCall('words', {
          'texts': [text],
          'settled': settled,
        })),
        (_) {});

    final first = <String>[], second = <String>[];
    expect(await Listening.instance.start('Hold the moon', onHeard: (t, _) => first.add(t.first), onLost: () {}), isTrue);
    await say('hold the');
    await say('hold the moon', settled: true);
    await say('above');
    expect(first, ['hold the', 'hold the moon', 'hold the moon above']);

    Listening.instance.rest();
    await say('above the city');
    await Listening.instance.start('Paper boats', onHeard: (t, _) => second.add(t.first), onLost: () {});
    await say('above the city'); // said to the question before
    await say('above the city paper');
    await say('above the city paper boats', settled: true);
    await say('again');
    expect(first, hasLength(3));
    expect(second, ['paper', 'paper boats', 'paper boats again']);

    Listening.instance.stop();
    await say('nobody');
    expect(second, hasLength(3));
    expect(calls, ['start', 'start', 'stop']);
  });
}
