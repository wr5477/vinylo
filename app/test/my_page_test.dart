import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart' hide Route;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/account.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/app/i18n.dart';
import 'package:lyrics_translator/app/vinylo_links.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/llm.dart';
import 'package:lyrics_translator/core/lyrics.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/main.dart';
import 'package:lyrics_translator/ui/gallery.dart';
import 'package:lyrics_translator/ui/settings.dart';
import 'package:lyrics_translator/ui/onboarding/key_flow.dart';
import 'package:shared_preferences/shared_preferences.dart';

// My page (QA #37, #40, #82, #120, #131).
void main() {
  tearDown(() => I18n.lang = 'ko');

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<AppModel> open(WidgetTester tester, {AccountInfo? account, String lang = 'ko', double text = 1, double width = 390}) async {
    tester.view.physicalSize = Size(width, 2600);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    SharedPreferences.setMockInitialValues({});
    final snap = CollectionSnapshot();
    for (final (title, conquered) in [('별빛 산책', true), ('Morning Train', false)]) {
      snap.addSong(
          Song(
              title: title,
              artist: 'Team 9',
              lyricsType: LyricsType.synced,
              sourceProvider: 'demo',
              status: SongStatus.done,
              conqueredAt: conquered ? DateTime.now() : null),
          LRCParser.parse(DemoContent.lrc));
    }
    final m = AppModel.test(
      collection: snap,
      settings: AppSettings()
        ..hasOnboarded = true
        ..uiLanguage = lang
        ..account = account,
      prefs: await SharedPreferences.getInstance(),
      baseDir: Directory.systemTemp.createTempSync(),
    );
    m.selectTab(AppTab.my);
    await tester.pumpWidget(LyricsTranslatorApp(model: m));
    await settle(tester);
    return m;
  }

  testWidgets('the numbers open what they count', (tester) async {
    final m = await open(tester);
    for (final (label, tab) in [('모은 노래', AppTab.library), ('문장', AppTab.phrases), ('단어', AppTab.phrases)]) {
      await tester.tap(find.text(label));
      await settle(tester);
      expect(m.selectedTab, tab, reason: label);
      if (label == '단어') expect(m.phrasesAsked, isNull);
      m.selectTab(AppTab.my);
      await settle(tester);
    }
  });

  testWidgets('a day of the calendar opens its songs, and a swipe changes the month', (tester) async {
    final m = await open(tester);
    final now = DateTime.now();
    expect(find.text('2곡 추가 · 1곡 정복'), findsOneWidget);
    await tester.tap(find.text('+1'));
    await settle(tester);
    expect(find.text('${now.month}월 ${now.day}일'), findsOneWidget);
    await tester.tap(find.text('Morning Train').last);
    await settle(tester);
    expect(m.selectedTab, AppTab.library);
    m.selectTab(AppTab.my);
    await settle(tester);
    await tester.fling(find.text('퀴즈를 푼 날'), const Offset(200, 0), 1000);
    await settle(tester);
    expect(find.text('0곡 추가 · 0곡 정복'), findsOneWidget);
  });

  testWidgets('the certificate has the name of the account, or the one given', (tester) async {
    final m = await open(tester, account: const AccountInfo(provider: 'google', id: '1', email: 'sample@example.com', name: '홍길동'));
    // The certificate no longer opens from My page; it is opened here as the app would.
    unawaited(showCertificate(tester.element(find.byType(MyPageView)), galleryEntries(m).first));
    await settle(tester);
    expect(find.text('홍길동 님'), findsOneWidget);
    await tester.tap(find.text('이름 바꾸기'));
    await settle(tester);
    await tester.enterText(find.byType(TextField), '  길동이 ');
    await tester.tap(find.text('저장').last);
    await settle(tester);
    expect(m.settings.certificateName, '길동이');
    expect(find.text('길동이 님'), findsOneWidget);
  });

  testWidgets('an engine is in use only when it can translate', (tester) async {
    final m = await open(tester);
    m.openSettings();
    await settle(tester);
    // On-device is chosen from the start, and has no model yet.
    expect(find.text('사용 중'), findsNothing);
    expect(find.text('준비 필요'), findsOneWidget);
    expect(find.text('LLM 게이트웨이'), findsNothing, reason: 'folded under 고급');
    // Choosing Gemini without a key asks for the key and changes nothing.
    await tester.tap(find.text('키 없음 · 눌러서 연결'));
    await settle(tester);
    expect(find.byType(KeyFlow), findsOneWidget);
    expect(m.settings.engine, EngineKind.onDevice);
  });

  testWidgets('the public pages open over the app', (tester) async {
    final opened = <String>[];
    const channel = MethodChannel('vinylo/links');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'openInApp') opened.add((call.arguments as Map)['url'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
    final m = await open(tester);
    m.openSettings();
    await settle(tester);
    for (final label in ['고객지원', '이용약관', '개인정보처리방침', '저작권 문의', '계정 삭제 안내']) {
      await tester.ensureVisible(find.text(label));
      await tester.pump();
      await tester.tap(find.text(label));
      await tester.pump();
    }
    expect(opened, [
      for (final u in [VinyloLinks.support, VinyloLinks.terms, VinyloLinks.privacy, VinyloLinks.copyright, VinyloLinks.accountDeletion]) '$u',
    ]);
  });

  // An overflow fails the test by itself.
  testWidgets('fits a narrow phone in English with large text, the engines and the certificate too', (tester) async {
    final m = await open(tester, lang: 'en', text: 1.5, width: 320, account: const AccountInfo(provider: 'apple', id: '2', email: 'a.very.long.address@example.com'));
    // The certificate no longer opens from My page; it is opened here as the app would.
    unawaited(showCertificate(tester.element(find.byType(MyPageView)), galleryEntries(m).first));
    await settle(tester);
    expect(find.text('byeolbit sanchaek'), findsOneWidget, reason: 'a Korean title is also written in Latin letters');
    await tester.tapAt(const Offset(10, 10));
    await settle(tester);
    m.openSettings();
    await settle(tester);
    expect(find.text('Not ready'), findsOneWidget);
  });

  testWidgets('the settings offer Español, and are in Spanish', (tester) async {
    final m = await open(tester, lang: 'es');
    m.openSettings();
    await settle(tester);
    await tester.scrollUntilVisible(find.text('Idioma'), 80, scrollable: find.byType(Scrollable).hitTestable().first);
    await tester.tap(find.text('Idioma'));
    await settle(tester);
    expect(find.text('Idioma de la app · App language'), findsOneWidget);
  });

  testWidgets('the settings offer Türkçe, and are in Turkish', (tester) async {
    final m = await open(tester, lang: 'tr');
    m.openSettings();
    await settle(tester);
    await tester.scrollUntilVisible(find.text('Dil'), 80, scrollable: find.byType(Scrollable).hitTestable().first);
    await tester.tap(find.text('Dil'));
    await settle(tester);
    expect(find.text('Uygulama dili · App language'), findsOneWidget);
  });
}
