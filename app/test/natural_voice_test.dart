import 'dart:ffi' show DynamicLibrary;
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lyrics_translator/app/natural_voice.dart';
import 'package:lyrics_translator/app/speech.dart';
import 'package:lyrics_translator/ui/say_button.dart';

/// Hands back the voice and the text instead of a sound, and counts.
class _Fake extends NaturalVoice {
  final asked = <(String, Voice, bool)>[];
  bool works = true;
  @override
  bool get ready => true;
  @override
  Future<Uint8List?> make(String text, Voice voice, {bool wanted = false}) async {
    asked.add((text, voice, wanted));
    return works ? Uint8List.fromList([voice.speaker]) : null;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    NaturalVoice.instance = NaturalVoice();
    VoiceModel.baseDir = null;
  });

  test('the sound loses its silence, gets louder and is a right WAV file', () {
    const rate = 1000;
    final s = Float32List(3000);
    for (var i = 1000; i < 2000; i++) {
      s[i] = i.isEven ? 0.3 : -0.3;
    }
    final d = ByteData.sublistView(NaturalVoice.toWav(s, rate));
    expect(d.getUint32(24, Endian.little), rate);
    final n = d.getUint32(40, Endian.little) ~/ 2;
    expect(n, 1000 + 50 + 120);
    expect(d.lengthInBytes, 44 + n * 2);
    expect(d.getInt16(44 + 50 * 2, Endian.little), closeTo(0.9 * 32767, 2));
    NaturalVoice.toWav(Float32List(10), rate); // silence only
  });

  test('a download goes on where it stopped, and a wrong file is not installed', () async {
    final dir = Directory.systemTemp.createTempSync('voice');
    addTearDown(() => dir.deleteSync(recursive: true));
    VoiceModel.baseDir = dir;
    final name = VoiceModel.files.keys.first, size = VoiceModel.files.values.first.$1;
    Directory(VoiceModel.path).createSync();
    File('${VoiceModel.path}/$name.part').writeAsBytesSync(Uint8List(100));
    String? range;
    final web = MockClient((r) async {
      range = r.headers['range'];
      return http.Response.bytes(Uint8List(size - 100), 206);
    });
    await expectLater(VoiceModel.download(client: web), throwsA(isA<FileSystemException>()));
    expect(range, 'bytes=100-');
    expect(Directory(VoiceModel.path).listSync(), isEmpty);
    expect(VoiceModel.isInstalled, isFalse);
    expect(VoiceModel.progress.value, isNull);
  });

  testWidgets('a word card takes turns between the voices, a quiz question keeps one', (tester) async {
    final fake = _Fake();
    NaturalVoice.instance = fake;
    final played = <int>[];
    messenger.setMockMethodCallHandler(const MethodChannel('vinylo/voice'), (c) async {
      if (c.method == 'play') played.add((c.arguments as Uint8List).first);
      return null;
    });
    Future<void> show(Voice? v) => tester.pumpWidget(MaterialApp(home: Scaffold(body: SayButton('love', key: ValueKey(v), voice: v, color: Colors.black))));
    await show(null);
    expect(fake.asked, [('love', Voice.f1, false)]); // made before the tap
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byType(SayButton));
      await tester.pumpAndSettle();
    }
    expect(played, [0, 6, 0]);
    played.clear();
    await show(Voice.m2);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byType(SayButton));
      await tester.pumpAndSettle();
    }
    expect(played, [6, 6]);
    expect(Speech.instance.speaking.value, isFalse);
  });

  testWidgets("the phone's own voice reads when the natural one can't", (tester) async {
    NaturalVoice.instance = _Fake()..works = false;
    final phone = <String>[];
    messenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'), (c) async {
      if (c.method == 'speak') phone.add('$c');
      return 1;
    });
    await Speech.instance.say('love');
    expect(phone, hasLength(1));
    expect(Speech.instance.speaking.value, isFalse);
  });

  // The real model: VOICE_DIR holds a folder "Voice" with its files, VOICE_LIB the native libraries.
  final real = Platform.environment['VOICE_DIR'];
  test('the real model speaks', () async {
    VoiceModel.baseDir = Directory(real!);
    // Windows has an older one of its own, which would be found first.
    if (Platform.isWindows) DynamicLibrary.open('${Platform.environment['VOICE_LIB']}/onnxruntime.dll');
    expect(VoiceModel.isInstalled, isTrue);
    final voice = NaturalVoice(library: Platform.environment['VOICE_LIB']);
    expect(voice.ready, isTrue);
    final ahead = [for (final w in ['하나', '둘', '셋', '넷', '다섯', '여섯']) voice.make(w, Voice.f1)];
    final wanted = await voice.make('너와 함께라면 I feel so alive.', Voice.m2, wanted: true);
    expect(wanted!.length, greaterThan(88200)); // over a second
    File('$real/out.wav').writeAsBytesSync(wanted);
    final made = await Future.wait(ahead);
    expect(made.map((w) => w != null), [true, false, false, true, true, true]); // too far behind
    expect(identical(await voice.make('여섯', Voice.f1), made.last), isTrue); // kept
    voice.reset();
    expect(await voice.make('다시', Voice.f1), isNotNull); // and it starts again
    voice.reset();
  }, skip: real == null ? 'needs the model' : null, timeout: const Timeout(Duration(minutes: 2)));
}
