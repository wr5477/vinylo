import 'dart:ffi' show DynamicLibrary;
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/platform_services.dart';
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
  Future<Uint8List?> make(String text, Voice voice, {bool wanted = false, String? language, bool slow = false}) async {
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

  test('the files in the app are the ones expected, and are copied once', () async {
    final dir = Directory.systemTemp.createTempSync('voice');
    addTearDown(() => dir.deleteSync(recursive: true));
    VoiceModel.baseDir = dir;
    File('${dir.path}/Voice/0/old').createSync(recursive: true);
    final [path, again] = await Future.wait([VoiceModel.install(), VoiceModel.install()]);
    expect(again, path);
    expect({for (final f in Directory(path).listSync().cast<File>()) f.uri.pathSegments.last: f.lengthSync()}, VoiceModel.files);
    expect(Directory('${dir.path}/Voice').listSync(), hasLength(1));
    final at = File('$path/voice.bin').lastModifiedSync();
    expect(await VoiceModel.install(), path);
    expect(File('$path/voice.bin').lastModifiedSync(), at);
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
    // The next card starts with the voice that wasn't heard last.
    await tester.pumpWidget(const SizedBox());
    await show(null);
    await tester.tap(find.byType(SayButton));
    await tester.pumpAndSettle();
    expect(played, [6]);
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

  // With the ducking option the engine hands the audio back when it has spoken, which starts music again.
  testWidgets("iOS: the phone's own voice leaves music that Vinylo paused alone", (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    OtherAudio.debugSupported = true;
    NaturalVoice.instance = _Fake()..works = false;
    const other = MethodChannel('vinylo/other_audio'), tts = MethodChannel('flutter_tts');
    var holding = true;
    final options = <int>[];
    messenger.setMockMethodCallHandler(other, (c) async => c.method == 'isHolding' && holding);
    messenger.setMockMethodCallHandler(tts, (c) async {
      if (c.method == 'setIosAudioCategory') options.add(((c.arguments as Map)['iosAudioCategoryOptionsKey'] as List).length);
      return 1;
    });
    try {
      await Speech.instance.say('love');
      holding = false;
      await Speech.instance.say('love');
      expect(options, [0, 2]);
    } finally {
      debugDefaultTargetPlatformOverride = null;
      OtherAudio.debugSupported = null;
      messenger.setMockMethodCallHandler(other, null);
    }
  });

  // The real model: VOICE_DIR is a folder to work in, VOICE_LIB the native libraries.
  final real = Platform.environment['VOICE_DIR'];
  test('the real model speaks', () async {
    VoiceModel.baseDir = Directory(real!);
    // Windows has an older one of its own, which would be found first.
    if (Platform.isWindows) DynamicLibrary.open('${Platform.environment['VOICE_LIB']}/onnxruntime.dll');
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
