import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/app/i18n.dart';
import 'package:lyrics_translator/app/reminders.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/demo_song.dart';
import 'package:lyrics_translator/core/llm.dart';
import 'package:lyrics_translator/main.dart';
import 'package:lyrics_translator/ui/add_song.dart';
import 'package:lyrics_translator/ui/components.dart';
import 'package:lyrics_translator/ui/onboarding/key_flow.dart';
import 'package:lyrics_translator/ui/onboarding/mini_quiz.dart';
import 'package:lyrics_translator/ui/onboarding/onboarding_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeReminders implements Reminders {
  bool allow = true;
  List<Reminder> plan = const [];
  int asked = 0;

  @override
  Future<bool> ask() async {
    asked++;
    return allow;
  }

  @override
  Future<void> schedule(List<Reminder> p) async => plan = p;
}

/// Gold rims and the key guide move forever, so nothing here waits for them to settle.
Future<void> settle(WidgetTester tester) async {
  // Files and clients answer outside the test's fake time.
  for (var i = 0; i < 12; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

DemoSong demo(String lang) => DemoSong.fromJson(jsonDecode(File('assets/onboarding/demo_$lang.json').readAsStringSync()) as Map<String, dynamic>);

void main() {
  late FakeReminders reminders;
  tearDown(() => I18n.lang = 'ko');

  Future<AppModel> model({bool onboarded = false}) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    reminders = FakeReminders();
    return AppModel.test(
      collection: CollectionSnapshot(),
      settings: AppSettings()..hasOnboarded = onboarded,
      prefs: await SharedPreferences.getInstance(),
      baseDir: Directory.systemTemp.createTempSync(),
    )..reminders = reminders;
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    if (f.evaluate().isEmpty) await tester.scrollUntilVisible(f, 80, scrollable: find.byType(Scrollable).hitTestable().first);
    await tester.ensureVisible(f.first);
    await tester.pump();
    await tester.tap(f.first);
    await settle(tester);
  }

  Future<void> start(WidgetTester tester, AppModel m, {String phone = 'ko', Size size = const Size(390, 844), double text = 1}) async {
    tester.platformDispatcher.localeTestValue = Locale(phone);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    addTearDown(tester.view.reset);
    // The bundled files are read outside the test's fake time.
    await tester.runAsync(() async {
      for (final f in ['artists', 'demo_en', 'demo_ko']) {
        await rootBundle.loadString('assets/onboarding/$f.json');
      }
    });
    await tester.pumpWidget(LyricsTranslatorApp(model: m));
    await settle(tester);
  }

  /// The three questions, wrong at first in the one numbered [miss].
  Future<void> quiz(WidgetTester tester, DemoSong d, {int? miss}) async {
    for (final (i, q) in d.quiz.indexed) {
      if (i == miss) await tap(tester, find.text(keepWords(q.choices.firstWhere((c) => c != q.answer))));
      if (q.kind == DemoKind.pairs) {
        for (final (w, meaning) in q.pairs) {
          await tap(tester, find.text(keepWords(w)));
          await tap(tester, find.text(keepWords(meaning)));
        }
      } else {
        await tap(tester, find.text(keepWords(q.answer)));
      }
      await tap(tester, find.text(tr('다음')));
    }
  }

  testWidgets('first run: questions, demo song, conquered, goal, reminder, home, all without a key', (tester) async {
    final m = await model();
    await start(tester, m);
    await tap(tester, find.text('시작하기'));
    expect(find.text(keepWords('어떤 언어로 앱을 쓸래요?')), findsOneWidget);
    await tap(tester, find.text('한국어'));
    await tap(tester, find.text('다음'));
    expect(find.text(keepWords('어떤 언어를 배울래요?')), findsOneWidget);
    await tap(tester, find.text('거의 못 읽어요'));
    await tap(tester, find.text('다음'));
    expect(m.settings.showReading, isTrue, reason: 'hardly reads English: 발음 is on');

    // One artist is enough; one that is not listed can be added.
    expect(find.text('한 명 이상 골라주세요'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Keane');
    await settle(tester);
    await tap(tester, find.text('Keane 추가하기'));
    await tap(tester, find.text('다음 (1명 선택)'));
    expect(m.settings.favoriteArtists, ['Keane']);

    await tap(tester, find.text('Spotify'));
    await tap(tester, find.text('다음'));
    expect(m.settings.musicService, 'spotify');

    final d = demo('en');
    await tap(tester, find.text(d.lines[d.spotlight].text));
    expect(find.text(keepWords(d.notes.first.body)), findsOneWidget);
    await tap(tester, find.byIcon(Icons.star_outline_rounded));
    expect(find.text('저장됨'), findsOneWidget);
    await tester.tapAt(const Offset(195, 20));
    await settle(tester);
    await tap(tester, find.text('3문제 풀고 첫 곡 정복하기'));
    await quiz(tester, d, miss: 1);

    expect(find.text('첫 곡 정복!'), findsOneWidget);
    expect(find.text('3문제 중 2개를 한 번에 맞혔어요'), findsOneWidget);
    final song = m.collection.songs.single;
    expect((song.title, song.isConquered, song.showReading), (d.title, true, true));
    expect(m.collection.phrases.single.index, d.spotlight);
    expect(m.cachedExplanation(song.id, d.spotlight)!.expressions, hasLength(3));
    expect(m.collection.translationText(song.id, 0, 'ko'), d.lines.first.translation);
    expect((m.wallet.coins, m.streak), (3, 1), reason: 'the demo costs no LP and gives none');

    await tap(tester, find.text('계속하기'));
    await tap(tester, find.text('친구 추천'));
    expect(m.settings.referral, '친구 추천');
    await tap(tester, find.text('꾸준히'));
    expect(m.wallet.streakGoal, 14);
    await tap(tester, find.text('다음'));
    expect(reminders.asked, 0, reason: 'the system asks only after 좋아요');
    await tap(tester, find.text('좋아요'));
    expect((reminders.asked, m.settings.reminderAt), (1, 21 * 60));
    expect(m.settings.hasOnboarded, isTrue);
    expect(find.byType(MainTabView), findsOneWidget);
    // Today is studied already: the plan starts tomorrow.
    expect(reminders.plan.first.at.day, DateTime.now().add(const Duration(days: 1)).day);
    expect(reminders.plan.first.body, '퀴즈 한 단계면 2일 연속이에요.');
  });

  testWidgets('every step can be skipped', (tester) async {
    final m = await model();
    await start(tester, m);
    await tap(tester, find.text('시작하기'));
    for (var i = 0; i < 5; i++) {
      await tap(tester, find.text('건너뛰기').hitTestable());
    }
    // The demo skipped: straight to the goal.
    expect(find.byType(StreakGoalPicker), findsOneWidget);
    await tap(tester, find.text('건너뛰기').hitTestable());
    await tap(tester, find.text('나중에 할게요'));
    expect(find.byType(MainTabView), findsOneWidget);
    expect((m.collection.songs.length, m.settings.reminderAt, reminders.asked), (0, null, 0));
  });

  testWidgets('a phone in English starts in English with K-pop first and the Korean song', (tester) async {
    final m = await model();
    await start(tester, m, phone: 'en');
    await tap(tester, find.text('Get started').evaluate().isEmpty ? find.text(tr('시작하기')) : find.text('Get started'));
    expect(m.settings.uiLanguage, 'en');
    await tap(tester, find.text(tr('다음')));
    expect(tester.getTopLeft(find.text(tr('한국어'))).dy, lessThan(tester.getTopLeft(find.text(tr('영어'))).dy));
    await tap(tester, find.text(tr('다음')));
    expect(m.settings.studiesKorean, isTrue);
    await tap(tester, find.text(tr('건너뛰기')).hitTestable());
    await tap(tester, find.text(tr('건너뛰기')).hitTestable());
    final d = demo('ko');
    await tap(tester, find.text(d.lines[d.spotlight].text));
    await tester.tapAt(const Offset(195, 20));
    await settle(tester);
    await tap(tester, find.text(tr('3문제 풀고 첫 곡 정복하기')));
    await quiz(tester, d);
    expect(m.collection.translationText(m.collection.songs.single.id, 0, 'en'), d.lines.first.translation);
  });

  testWidgets('a phone in Spanish starts in Spanish, and a small one with large text fits it', (tester) async {
    final m = await model();
    await start(tester, m, phone: 'es', size: const Size(320, 568), text: 1.3);
    await tap(tester, find.text('Empezar'));
    expect((m.settings.uiLanguage, m.settings.targetLanguage), ('es', 'es'));
    await tap(tester, find.text('Siguiente'));
    await tap(tester, find.text('Casi nada'));
    await tap(tester, find.text('Siguiente'));
    expect((m.settings.studiesKorean, m.settings.uiLanguage), (true, 'es'));
    await tap(tester, find.text('Omitir').hitTestable());
    await tap(tester, find.text('Omitir').hitTestable());
    final d = demo('ko');
    await tap(tester, find.text(d.lines[d.spotlight].text));
    await tester.tapAt(const Offset(160, 5));
    await settle(tester);
    await tap(tester, find.text('Responde 3 preguntas y conquístala'));
    await quiz(tester, d);
    await tap(tester, find.text('Continuar'));
    await tap(tester, find.text('Omitir').hitTestable());
    await tap(tester, find.text('Omitir').hitTestable());
    await tap(tester, find.text('Quizá después'));
    expect(find.byType(MainTabView), findsOneWidget);
  });

  testWidgets('a phone in Turkish starts in Turkish, and a small one with large text fits it', (tester) async {
    final m = await model();
    await start(tester, m, phone: 'tr', size: const Size(320, 568), text: 1.3);
    await tap(tester, find.text('Başla'));
    expect((m.settings.uiLanguage, m.settings.targetLanguage), ('tr', 'tr'));
    await tap(tester, find.text('İleri'));
    await tap(tester, find.text('Neredeyse hiç'));
    await tap(tester, find.text('İleri'));
    expect((m.settings.studiesKorean, m.settings.uiLanguage), (true, 'tr'));
    await tap(tester, find.text('Atla').hitTestable());
    await tap(tester, find.text('Atla').hitTestable());
    final d = demo('ko');
    await tap(tester, find.text(d.lines[d.spotlight].text));
    await tester.tapAt(const Offset(160, 5));
    await settle(tester);
    await tap(tester, find.text('3 soruyu cevapla, şarkıyı fethet'));
    await quiz(tester, d);
    await tap(tester, find.text('Devam et'));
    await tap(tester, find.text('Atla').hitTestable());
    await tap(tester, find.text('Atla').hitTestable());
    await tap(tester, find.text('Belki sonra'));
    expect(find.byType(MainTabView), findsOneWidget);
  });

  testWidgets('two misses show the answer and the quiz goes on', (tester) async {
    final m = await model();
    final d = demo('en'), q = d.quiz.first;
    int? right;
    await tester.pumpWidget(AppScope(model: m, child: MaterialApp(home: Scaffold(body: MiniQuiz(demo: d, onDone: (r) => right = r)))));
    final wrong = q.choices.where((c) => c != q.answer).toList();
    await tap(tester, find.text(keepWords(wrong[0])));
    await tap(tester, find.text('다음'));
    expect(find.text('1 / 3'), findsOneWidget, reason: 'one miss: try again first');
    await tap(tester, find.text(keepWords(wrong[1])));
    expect(find.text('정답을 보여드릴게요. 다음으로 가요.'), findsOneWidget);
    await tap(tester, find.text('다음'));
    expect(find.text('2 / 3'), findsOneWidget);
    expect(right, isNull);
  });

  for (final (size, text) in [(const Size(320, 568), 1.3), (const Size(360, 640), 1.6)]) {
    testWidgets('small phone $size, text x$text: nothing overflows', (tester) async {
      final m = await model();
      await start(tester, m, size: size, text: text);
      await tap(tester, find.text('시작하기'));
      await tap(tester, find.text('다음'));
      await tap(tester, find.text('거의 못 읽어요'));
      await tap(tester, find.text('다음'));
      await tap(tester, find.text('건너뛰기').hitTestable());
      await tap(tester, find.text('건너뛰기').hitTestable());
      final d = demo('en');
      await tap(tester, find.text(d.lines[d.spotlight].text));
      await tester.tapAt(const Offset(160, 5));
      await settle(tester);
      await tap(tester, find.text('3문제 풀고 첫 곡 정복하기'));
      await quiz(tester, d);
      await tap(tester, find.text('계속하기'));
      await tap(tester, find.text('건너뛰기').hitTestable());
      await tap(tester, find.text('건너뛰기').hitTestable());
      await tap(tester, find.text('나중에 할게요'));
      expect(find.byType(MainTabView), findsOneWidget);
    });
  }

  group('Gemini key', () {
    tearDown(() => KeyFlow.debugClient = null);
    const key = 'AIzaSyTESTTESTTESTTESTTESTTESTTESTTEST1';

    Future<(AppModel, List<KeyOutcome?>)> open(WidgetTester tester, {Size size = const Size(390, 844), double text = 1}) async {
      final m = await model(onboarded: true);
      await start(tester, m, size: size, text: text);
      final out = <KeyOutcome?>[];
      showKeyFlow(tester.element(find.byType(MainTabView)), adding: true).then(out.add);
      await settle(tester);
      return (m, out);
    }

    Future<void> consent(WidgetTester tester) async {
      await tap(tester, find.text('이미 키가 있어요'));
      await tap(tester, find.text('다음'));
      expect(find.text('모두 동의해요'), findsOneWidget, reason: 'nothing agreed yet: 다음 does nothing');
      await tap(tester, find.text('모두 동의해요'));
      await tap(tester, find.text('다음'));
    }

    void answer(int status, Object body) => KeyFlow.debugClient = MockClient((_) async => http.Response(jsonEncode(body), status));

    testWidgets('a first song with no engine goes to the key flow, and is not added when it is closed', (tester) async {
      final m = await model(onboarded: true);
      await start(tester, m);
      expect(m.currentEngine().isAvailable, isFalse);
      final draft = AddSongDraft()
        ..title = 'Test song'
        ..artist = 'Vinylo'
        ..lyrics = 'One line';
      var done = false;
      addToCollection(tester.element(find.byType(MainTabView)), draft).then((_) => done = true);
      await settle(tester);
      expect(find.text('이미 키가 있어요'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(done, isTrue);
      expect(m.collection.songs, isEmpty);
    });

    testWidgets('consents, then a key that works connects and goes back to the song', (tester) async {
      answer(200, {
        'models': [
          {'name': 'models/gemini-3.5-flash-lite', 'supportedGenerationMethods': ['generateContent']},
        ],
      });
      final (m, out) = await open(tester);
      await consent(tester);
      expect(m.settings.keyConsentAt, isNotNull);
      await tester.enterText(find.byType(TextField), key);
      await settle(tester);
      await tap(tester, find.text('연결하기'));
      expect(find.text('연결됐어요'), findsOneWidget);
      expect((m.apiKey(EngineKind.gemini), m.settings.engine), (key, EngineKind.gemini));
      await tap(tester, find.text('노래 이어서 추가하기'));
      expect(out, [KeyOutcome.connected]);
    });

    testWidgets('each failure says what is wrong and keeps the old settings', (tester) async {
      final (m, _) = await open(tester);
      await consent(tester);
      Future<void> connect(String k) async {
        await tester.enterText(find.byType(TextField), k);
        await settle(tester);
        await tap(tester, find.text('연결하기'));
      }

      await connect('not a key');
      expect(find.text('키 모양이 달라요'), findsOneWidget);
      await tap(tester, find.text('다시 붙여넣기'));
      for (final (status, message, title) in [
        (400, 'API key not valid. API_KEY_INVALID', '사용할 수 없는 키예요'),
        (400, 'User location is not supported for the API use.', '이 지역에선 무료 키를 못 써요'),
        (503, 'overloaded', '지금은 확인하지 못했어요'),
      ]) {
        answer(status, {
          'error': {'message': message},
        });
        await connect(key);
        expect(find.text(title), findsOneWidget);
        await tap(tester, find.byTooltip('뒤로').hitTestable());
      }
      KeyFlow.debugClient = MockClient((_) async => throw const SocketException('offline'));
      await connect(key);
      expect(find.text('인터넷 연결을 확인해 주세요'), findsOneWidget);
      expect((m.apiKey(EngineKind.gemini) ?? '', m.settings.engine), ('', EngineKind.onDevice));
    });

    testWidgets('under 18: no key, the ways without one; saving only is possible', (tester) async {
      final (_, out) = await open(tester, size: const Size(320, 568), text: 1.3);
      await tap(tester, find.text('무료 키 만들기'));
      await tap(tester, find.text('18세 미만이에요'));
      expect(find.text('키 없이도 쓸 수 있어요'), findsOneWidget);
      await tap(tester, find.byTooltip('뒤로').hitTestable());
      await tap(tester, find.byTooltip('뒤로').hitTestable());
      await tap(tester, find.text('키 없이 쓰기'));
      await tap(tester, find.text('지금은 저장만 하기'));
      expect(out, [KeyOutcome.saveOnly]);
    });
  });

  test('reminders: one a day, not on a day already studied, none after a week', () {
    final now = DateTime(2026, 12, 30, 20);
    expect(Reminders.times(now, 21 * 60, studiedToday: false), hasLength(7));
    expect(Reminders.times(now, 21 * 60, studiedToday: false).first, DateTime(2026, 12, 30, 21));
    expect(Reminders.times(now, 21 * 60, studiedToday: true).first, DateTime(2026, 12, 31, 21));
    expect(Reminders.times(now, 19 * 60, studiedToday: false).first, DateTime(2026, 12, 31, 19), reason: 'the time has passed today');
  });

  test('a refused reminder stays off; onboarding answers are kept', () async {
    final m = await model();
    reminders.allow = false;
    expect(await m.setReminder(600), isFalse);
    expect(m.settings.reminderAt, isNull);
    m.updateSettings((s) => s
      ..studiesKorean = true
      ..readingLevel = 2
      ..favoriteArtists = ['IU']
      ..keyConsentAt = DateTime(2026));
    final s = AppSettings.fromJson(jsonDecode(jsonEncode(m.settings.toJson())) as Map);
    expect((s.studiesKorean, s.readingLevel, s.favoriteArtists.single, s.keyConsentAt), (true, 2, 'IU', DateTime(2026)));
  });
}
