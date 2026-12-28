import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart' hide Route;
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/app/dictionaries.dart';
import 'package:lyrics_translator/app/theme.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/en_japanese.dart';
import 'package:lyrics_translator/core/es_dictionary.dart';
import 'package:lyrics_translator/core/japanese.dart';
import 'package:lyrics_translator/core/japanese_meaning.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/word_language.dart';
import 'package:lyrics_translator/main.dart';
import 'package:lyrics_translator/ui/say_button.dart';
import 'package:lyrics_translator/ui/word_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The word card of an English word in a song translated into Japanese (QA #129), with the app in
/// Japanese. The lines were written for the test.

const _en = ['I will never give you up tonight', 'She held my hand in the rain', 'We were lovin\' every minute', 'Dancing slowly with the lights down'];
const _es = ['Camino solo por la calle mojada', 'I need you, mi amor', 'La luna mira desde el balcón', 'Baby, no me dejes esta noche'];
const _ko = ['너를 기다리는 밤', 'Baby come back to me', '비가 내리는 거리'];
const _ja = ['Baby, 君にLoveをあげる', '夜空に星がひとつ', 'もう少しだけそばにいて'];

void main() {
  late EnDict en, enJapanese;
  late EsDict es;
  late WordLanguage guess;
  late Map<String, int> levels;

  setUpAll(() {
    Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
    en = EnDict(read('en_ko'));
    enJapanese = enDictInJapanese(read('en_ko'), read('en_ja'));
    JapaneseMeaning.morph = JaMorph.fromJson(read('ja_morph'));
    es = EsDict.fromJson(read('es_ko'));
    guess = WordLanguage.fromJson(read('es_en_words'));
    levels = read('en_levels').map((k, v) => MapEntry(k, (v as num).toInt()));
  });

  List<LyricLine> lines(String id, List<String> text) => [for (final (i, t) in text.indexed) LyricLine(songID: id, index: i, text: t)];

  Future<AppModel> app(WidgetTester t, {String target = 'ja'}) async {
    Dictionaries.instance.useForTests(en: en, enJapanese: enJapanese, es: es, guess: guess, enLevels: levels);
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({});
    final m = AppModel.test(
      collection: CollectionSnapshot(lines: [...lines('en', _en), ...lines('es', _es), ...lines('ko', _ko), ...lines('ja', _ja)]),
      settings: AppSettings()
        ..hasOnboarded = true
        ..uiLanguage = target
        ..targetLanguage = target,
      prefs: await SharedPreferences.getInstance(),
      baseDir: Directory.systemTemp.createTempSync(),
    );
    await t.pumpWidget(LyricsTranslatorApp(model: m));
    await t.pumpAndSettle();
    return m;
  }

  Future<void> open(WidgetTester t, String song, int index, String word, {String? translation, String target = 'ja'}) async {
    final text = {'en': _en, 'es': _es, 'ko': _ko, 'ja': _ja}[song]![index];
    final at = text.indexOf(word);
    showWordCard(t.element(find.byType(Scaffold).first),
        at: const Offset(195, 200), word: word, target: target, translation: translation, songID: song, index: index,
        before: text.substring(0, at), after: text.substring(at + word.length));
    await t.pumpAndSettle();
  }

  Future<void> close(WidgetTester t) async {
    await t.tapAt(const Offset(195, 800));
    await t.pumpAndSettle();
  }

  /// Nothing on the open card is in Korean.
  void noKorean(WidgetTester t) {
    for (final w in t.widgetList<RichText>(find.descendant(of: find.byType(Dialog).evaluate().isEmpty ? find.byType(Overlay).last : find.byType(Dialog), matching: find.byType(RichText)))) {
      expect(RegExp('[가-힣]').hasMatch(w.text.toPlainText()), isFalse, reason: w.text.toPlainText());
    }
  }

  final more = find.byKey(const ValueKey('word-card-more'));

  testWidgets('a form: its base word, its name in Japanese, the marked meaning, the level, the voice, the word book', (t) async {
    final m = await app(t);
    await open(t, 'en', 1, 'held', translation: '彼女は雨の中で私の手をつかんだ');
    expect(find.text('hold'), findsOneWidget);
    expect(find.text('動詞'), findsOneWidget);
    expect(find.text('held → hold · 過去形・過去分詞'), findsOneWidget);
    final marked = t.widgetList<Text>(find.byType(Text)).where((w) => w.style?.decoration == TextDecoration.underline && w.style?.fontWeight == FontWeight.w700);
    expect(marked.single.data, contains('つかむ'));
    expect(find.text('Lv.${levels['hold']}'), findsWidgets);
    expect(t.widget<SayButton>(find.byType(SayButton).last).language, isNull); // the English voice
    noKorean(t);
    await t.tap(find.byIcon(Icons.star_outline_rounded).last);
    await t.pumpAndSettle();
    final saved = m.collection.words.single;
    expect((saved.text, saved.lang), ('hold', 'en'));
    expect(saved.meaning, enJapanese.card('held')!.meanings.take(2).join('、'));
  });

  testWidgets('a phrase lights its words; the word itself under more, opening its own Japanese card', (t) async {
    await app(t);
    await open(t, 'en', 0, 'give', translation: '今夜は君を諦めない');
    expect(find.text('give up'), findsOneWidget);
    expect(find.text('熟語'), findsOneWidget);
    expect(find.textContaining('諦める'), findsWidgets);
    await t.tap(more);
    await t.pumpAndSettle();
    noKorean(t);
    await t.tap(find.byKey(const ValueKey('word-card-open-give')));
    await t.pumpAndSettle();
    expect(find.text('give'), findsOneWidget);
    expect(find.textContaining('与える'), findsWidgets);
    noKorean(t);
  });

  testWidgets('the line: English words tap, Spanish and Japanese ones do not', (t) async {
    await app(t);
    Future<List<String>> tappable(String song, int index) async {
      final text = {'en': _en, 'es': _es, 'ko': _ko, 'ja': _ja}[song]![index];
      final key = GlobalKey();
      final overlay = Navigator.of(t.element(find.byType(Scaffold).first), rootNavigator: true).overlay!;
      final entry = OverlayEntry(
          builder: (_) => Material(key: key, child: TappableLine(text: text, style: const TextStyle(fontSize: 18), target: 'ja', translation: null, songID: song, index: index)));
      overlay.insert(entry);
      await t.pumpAndSettle();
      final out = <String>[];
      for (final r in t.widgetList<RichText>(find.descendant(of: find.byKey(key), matching: find.byType(RichText)))) {
        r.text.visitChildren((s) {
          if (s is TextSpan && s.recognizer is TapGestureRecognizer) out.add(s.text!);
          return true;
        });
      }
      entry.remove();
      await t.pumpAndSettle();
      return out;
    }

    expect(await tappable('en', 0), ['I', 'will', 'never', 'give', 'you', 'up', 'tonight']);
    expect(await tappable('es', 0), isEmpty);
    expect(await tappable('es', 1), containsAll(['need', 'you,']));
    expect(await tappable('es', 1), isNot(contains('amor')));
    expect(await tappable('ja', 0), ['Baby,', 'Love']);
    expect(await tappable('ja', 1), isEmpty);
    expect(await tappable('ko', 1), ['Baby', 'come', 'back', 'to', 'me']);
  });

  testWidgets('an English word in a Spanish song has no switch to a Korean card', (t) async {
    await app(t);
    await open(t, 'es', 1, 'need');
    expect(find.textContaining('必要とする'), findsOneWidget);
    expect(find.byKey(const ValueKey('word-card-language')), findsNothing);
    noKorean(t);
  });

  testWidgets('read in Korean the card is as before', (t) async {
    await app(t, target: 'ko');
    await open(t, 'en', 1, 'held', translation: '그녀가 내 손을 잡았어', target: 'ko');
    expect(find.text('held → hold · 과거·과거분사'), findsOneWidget);
    expect(find.text('동사'), findsOneWidget);
    await close(t);
  });
}
