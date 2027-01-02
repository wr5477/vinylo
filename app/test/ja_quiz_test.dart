import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/app/app_model.dart';
import 'package:lyrics_translator/app/dictionaries.dart';
import 'package:lyrics_translator/app/listening.dart';
import 'package:lyrics_translator/app/quiz_words.dart';
import 'package:lyrics_translator/core/collection.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/japanese.dart';
import 'package:lyrics_translator/core/japanese_quiz.dart';
import 'package:lyrics_translator/core/models.dart';
import 'package:lyrics_translator/core/quiz.dart';
import 'package:lyrics_translator/ui/quiz_session.dart';
import 'package:lyrics_translator/ui/say_button.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The quiz of a Japanese song (QA #129): every kind, as in English. The lines were written for this.
const _song = [
  ('夜空に小さな星が光ってる', '밤하늘에 작은 별이 빛나고 있어'),
  ('冷たい風が窓を叩いた', '차가운 바람이 창문을 두드렸어'),
  ('君の声が聞きたくなる', '네 목소리가 듣고 싶어져'),
  ('答えがずっと気になっている', '대답이 계속 신경 쓰여'),
  ('雨の街を二人で歩いた', '비 오는 거리를 둘이서 걸었어'),
  ('白い花が静かに揺れてる', '하얀 꽃이 조용히 흔들려'),
  ('夜空に小さな星が光ってる', '밤하늘에 작은 별이 빛나고 있어'),
  ('昨日の約束を忘れないで', '어제의 약속을 잊지 마'),
  ('涙が出るほど笑った日', '눈물이 날 만큼 웃은 날'),
  ('Baby 朝が来るまで踊ろう', '베이비 아침이 올 때까지 춤추자'),
  ('古い写真を机に置いた', '낡은 사진을 책상에 두었어'),
  ('海へ続く長い道を走る', '바다로 이어지는 긴 길을 달려'),
  ('胸を張って前へ進もう', '당당하게 가슴을 펴고 앞으로 나아가자'),
  ('永遠', '영원'),
];

class _Ear implements Listening {
  OnHeard? _heard;
  String? language;
  @override
  final level = ValueNotifier<double>(0);
  @override
  Future<bool> start(String line, {String? language, List<String> hints = const [], required OnHeard onHeard, required VoidCallback onLost}) async {
    this.language = language;
    _heard = onHeard;
    return true;
  }

  void say(String all, {bool settled = false}) => _heard?.call([all], settled);
  @override
  void rest() => _heard = null;
  @override
  void stop() => _heard = null;
}

void main() {
  late JaDict dict;
  late JaQuiz ja;
  late EnDict en;
  late Map<String, int> levels;
  late List<LyricLine> lines;
  late QuizLookup lookup;
  final translations = {for (final (i, l) in _song.indexed) i: l.$2};
  final written = {for (final l in _song) l.$1};

  List<LyricLine> source([String song = 's']) => [for (final (i, l) in _song.indexed) LyricLine(songID: song, index: i, text: l.$1)];

  setUpAll(() async {
    Map<String, dynamic> read(String name) => decodeDictionary(File('assets/dict/$name.json.gz').readAsBytesSync());
    dict = JaDict.fromJson(read('ja_ko'), JaMorph.fromJson(read('ja_morph')));
    ja = JaQuiz(dict);
    en = EnDict(read('en_ko'));
    levels = read('ja_levels').cast<String, int>();
    QuizBuilder.japanese = (words: ja.pieces, sound: ja.sound);
    lines = [for (final l in source()) LyricLine(songID: 's', index: l.index, text: ja.line(l.text))];
    lookup = (w, t, [before, after]) => hasJapaneseLetters(w) ? ja.lookup(w, t, before, after, level: (h) => levels[h]) : null;
  });

  test('a line is parted into words with their particles, and shown as written', () {
    expect(ja.pieces('君に会いたくて走った'), ['君に', '会いたくて', '走った']);
    expect(ja.pieces('「ねえ、聞こえる？」と君が笑う'), ['「ねえ、', '聞こえる？」と', '君が', '笑う']);
    expect(ja.pieces('Baby 朝が来るまで'), ['Baby', '朝が', '来るまで']);
    for (final (text, _) in _song) {
      expect(QuizToken.shown(ja.line(text)), text);
      expect(QuizToken.shown(QuizToken.join(QuizToken.split(ja.line(text)))), text);
    }
  });

  test('발음 goes word by word', () {
    expect(ja.reading(ja.line('君に会いたくて走った')), '키미니 아이타쿠테 하싯타');
    expect(ja.reading(ja.line('二人は東京へ行く')), '후타리와 토쿄에 이쿠');
    expect(ja.reading(ja.line('朝が来るまで思う')), '아사가 쿠루마데 오모우');
    expect(kanaToHangul('がっこう'), '각코');
    expect(kanaToHangul('さんぽ'), '삼포');
    expect(kanaToHangul('コーヒー'), '코히');
  });

  test('a word is looked up in its line: meaning, level, reading, idiom', () {
    final w = lookup('風が', '차가운 바람이', '冷たい${QuizToken.glue}', '窓を${QuizToken.glue}叩いた')!;
    expect((w.headword, w.reading, w.content), ('風', 'かぜ', true));
    expect(w.meanings.first, '바람');
    expect(w.level, isNotNull);
    final ki = lookup('気に', null, '答えが${QuizToken.glue}ずっと${QuizToken.glue}', 'なっている')!;
    expect(ki.idiom?.key, '気になる');
    expect(ki.idiom?.span, [0, 1]);
    expect(lookup('した', null, '恋を${QuizToken.glue}', '')?.content, isFalse); // する is too light to ask
  });

  test('every kind of question can be asked, and answered', () {
    final bands = QuizBuilder.bands(lines: lines, translations: translations, lookup: lookup);
    expect(bands.keys.toSet(), practiceKinds);
    for (final kind in practiceKinds) {
      var asked = 0;
      for (var band = 0; band < 3; band++) {
        for (final q in QuizBuilder.practice(lines: lines, translations: translations, lookup: lookup, kind: kind, band: band, rng: Random(band))) {
          asked++;
          for (final s in [q.line, ...q.chips, ...q.options, ...q.before, q.prompt, for (final p in q.pairs) ...[p.$1, p.$2]]) {
            expect(s, isNot(contains(QuizToken.glue)), reason: '$kind');
          }
          if (q.lineIndex >= 0) expect(written, contains(q.line));
          if (q.isFill) {
            expect(q.checkWords([for (final i in q.answerChips) q.chips[i]]), isTrue);
            // Other choices are Japanese words of the song.
            for (final c in q.chips) {
              expect(hasJapaneseLetters(c) || c == 'baby', isTrue, reason: c);
            }
          }
          if (kind == QuizKind.meaning) {
            expect(q.options.toSet(), hasLength(4));
            expect(q.options.where(q.checkOption), hasLength(1));
          }
        }
      }
      expect(asked, greaterThan(0), reason: '$kind');
    }
  });

  test('the stages are full, with and without 발음', () {
    final readings = {for (final l in lines) l.index: ?ja.reading(l.text)};
    expect(readings, hasLength(lines.length));
    for (final r in [const <int, String>{}, readings]) {
      for (var level = 1; level <= 3; level++) {
        for (var seed = 0; seed < 8; seed++) {
          final qs = QuizBuilder.build(lines: lines, translations: translations, readings: r, lookup: lookup, canSpeak: true, level: level, rng: Random(seed));
          expect(qs.length, greaterThanOrEqualTo(8), reason: 'stage $level');
          expect({for (final q in qs) q.kind}.length, greaterThanOrEqualTo(5));
        }
      }
    }
  });

  test('what is said counts by its sound: kanji, kana, no spaces', () {
    final q = QuizQuestion(
      kind: QuizKind.build,
      lineIndex: 0,
      tokens: QuizToken.split(ja.line('君の声が聞きたくなる')),
      slots: const [0, 1, 2],
      chips: const ['声が', '聞きたく', '君の'],
    );
    expect(q.hear('君の声が聞きたくなる').right, isTrue);
    expect(q.hear('きみのこえがききたくなる').right, isTrue);
    expect([for (final i in q.hear('君の声').chips) q.chips[i]].first, '君の');
    expect(q.hear('明日は雨').near, isFalse);
    expect(q.sungIn('きみのこえが'), containsAll([0, 1]));
    expect(QuizBuilder.heardIn(['二人で'], '2人で'), [0]);
    expect(QuizQuestion.saidAfter('君の', '君の声が聞きたい'), '声が聞きたい');
  });

  test('a Japanese song can be quizzed before it is parted; other songs as before', () {
    expect(QuizBuilder.canQuiz(source()), isTrue);
    expect(QuizBuilder.canQuiz(source().take(2).toList()), isFalse);
    expect(QuizBuilder.canQuiz([for (var i = 0; i < 9; i++) LyricLine(songID: 's', index: i, text: '我們一直走在很長的路上$i')]), isFalse);
  });

  test('quizText leaves other songs alone', () async {
    Dictionaries.instance.useForTests(ja: dict, jaLevels: levels);
    final english = [LyricLine(songID: 's', index: 0, text: 'Hold the silver moon')];
    final same = await quizText(english, const {0: '홀드 더 실버 문'}, 'ko');
    expect(same.lines, english);
    expect(same.readings, {0: '홀드 더 실버 문'});
    final text = await quizText(source(), const {2: '키미노코에가 키키타쿠나루'}, 'ko');
    expect(text.readings, {2: '키미노 코에가 키키타쿠 나루'});
  });

  group('on screen', () {
    late _Ear ear;
    late AppModel model;

    Future<dynamic> open(WidgetTester t, QuizKind kind, {int band = 1, int seed = 3}) async {
      t.view.physicalSize = const Size(1080, 2400);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final real = Listening.instance;
      Listening.instance = ear = _Ear();
      addTearDown(() => Listening.instance = real);
      SharedPreferences.setMockInitialValues({});
      Dictionaries.instance.useForTests(ja: dict, en: en, jaLevels: levels);
      final song = Song(title: '夜の道', artist: 'Test', lyricsType: LyricsType.plain, sourceProvider: 'manual');
      model = AppModel.test(
        collection: CollectionSnapshot()
          ..songs.add(song)
          ..lines.addAll(source(song.id)),
        settings: AppSettings()..hasOnboarded = true,
        prefs: await SharedPreferences.getInstance(),
        baseDir: Directory.systemTemp.createTempSync(),
      );
      await t.pumpWidget(AppScope(
        model: model,
        child: MaterialApp(
          home: QuizSessionView(
            songID: song.id,
            level: band + 1,
            kind: kind,
            words: (_, _) async => (w, tr, [before, after]) => hasJapaneseLetters(w) ? lookup(w, tr, before, after) : null,
            rng: Random(seed),
          ),
        ),
      ));
      for (var i = 0; i < 6; i++) {
        await t.pump();
      }
      return t.state(find.byType(QuizSessionView));
    }

    Future<void> close(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    }

    for (final kind in practiceKinds) {
      testWidgets('${kind.name}: shown without gaps in the text, right when answered right', (t) async {
        final state = await open(t, kind);
        final q = state.q as QuizQuestion;
        expect(q.kind, kind);
        for (final w in t.widgetList<Text>(find.byType(Text))) {
          expect('${w.data ?? ''}${w.textSpan?.toPlainText() ?? ''}', isNot(contains(QuizToken.glue)));
        }
        for (final b in t.widgetList<SayButton>(find.byType(SayButton))) {
          expect(b.language, 'ja');
        }
        if (q.isFill) {
          for (final i in q.answerChips) {
            await t.tap(find.text(q.chips[i]).last);
            await t.pump();
          }
          expect(state.right, isTrue);
        } else if (kind == QuizKind.meaning) {
          await t.tap(find.text(q.answer).last);
          await t.pump();
          expect(state.right, isTrue);
          expect(find.byTooltip('단어장에 저장'), findsOneWidget);
        } else if (speakingKinds.contains(kind)) {
          // L reads its line first; the microphone waits for it (QA #147).
          await t.pump(const Duration(seconds: 9));
          await t.pump();
          // 듣고 따라 말하기 listens only once its button is pressed (QA 12/29).
          if (kind == QuizKind.echo) {
            await t.tap(find.byIcon(Icons.mic_none_rounded));
            await t.pump();
          }
          expect(ear.language, 'ja');
          ear.say(ja.sound(q.line)); // heard in kana only
          await t.pump();
          expect(state.right, isTrue);
        } else if (kind == QuizKind.next) {
          await t.pump(const Duration(seconds: 9));
          await t.pump();
          await t.tap(find.text(q.answer).last);
          await t.pump();
          expect(state.right, isNull); // then it is said
          ear.say(q.line);
          await t.pump();
          expect(state.right, isTrue);
        }
        await t.pump(const Duration(seconds: 1));
        expect(t.takeException(), isNull);
        await close(t);
      });
    }

    testWidgets('a word of the line opens its Japanese card', (t) async {
      final state = await open(t, QuizKind.blank);
      final q = state.q as QuizQuestion;
      final i = [for (var i = 0; i < q.tokens.length; i++) i].firstWhere((i) => !q.slots.contains(i) && hasJapaneseLetters(q.tokens[i].word));
      await t.tap(find.text(q.tokens[i].raw).first);
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
      final own = lookup(q.tokens[i].word, null, QuizQuestion.textUpTo(q.tokens, i), QuizQuestion.textAfter(q.tokens, i))!;
      expect(find.text(own.headword), findsWidgets);
      expect(find.byIcon(Icons.star_outline_rounded), findsWidgets);
      expect(t.takeException(), isNull);
      await close(t);
    });
  });

}
