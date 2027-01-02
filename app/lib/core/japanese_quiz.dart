import 'japanese.dart';
import 'quiz.dart';

/// Japanese lines for the quiz (QA #129). The quiz is made of words between spaces; a Japanese line
/// gets them here, one piece for a word with the particles after it (君に 会いたくて), as Korean is
/// written. The spaces are [QuizToken.glue], so the line is still shown and read as it was.
class JaQuiz {
  final JaDict dict;
  const JaQuiz(this.dict);

  static final _closing = RegExp(r'^([？！?!。、…]*[」』）)〉》】\]”’]+)?$');
  static final _opening = RegExp(r'[「『（(〈《【\[“‘]');

  /// [text] with its pieces parted; real spaces stay.
  String line(String text) {
    final cuts = <int>{};
    final words = dict.line(text).words;
    for (final (i, w) in words.indexed) {
      // は, が, です and the like stay with the word before, unless something else is between.
      if (i == 0 || w.kind == 'p' && _closing.hasMatch(text.substring(words[i - 1].end, w.start))) continue;
      var at = w.start;
      while (at > 0 && _opening.hasMatch(text[at - 1])) {
        at--;
      }
      cuts.add(at);
    }
    final out = StringBuffer();
    for (var i = 0; i < text.length; i++) {
      if (cuts.contains(i) && i > 0 && text[i - 1].trim().isNotEmpty && text[i].trim().isNotEmpty) out.write(QuizToken.glue);
      out.write(text[i]);
    }
    return out.toString();
  }

  List<String> pieces(String text) => line(text).split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();

  /// The phone writes 2人 for 二人.
  static const _digits = ['〇', '一', '二', '三', '四', '五', '六', '七', '八', '九'];

  /// How [text] sounds, in hiragana without long marks: the phone may write 君 where the lyric has
  /// きみ, so what was said is held against the line by sound.
  String sound(String text) => [for (final (_, s) in _sounds(text.replaceAllMapped(RegExp('[0-9]'), (m) => _digits[int.parse(m[0]!)]), plain: true)) s].join().replaceAll(RegExp('[ー〜~]'), '');

  /// The parts of [text] with a sound: where each starts, and its kana ([plain]), or its kana with
  /// Hangul where [kanaToHangul] would go wrong. Null for kanji nobody knows how to read.
  List<(int, String?)> _sounds(String text, {bool plain = false}) {
    final l = dict.line(text);
    final whole = <int, (JaWord, String)>{}, inside = <int>{};
    for (final w in l.words) {
      // 二人 is ふたり, not に + にん
      if (w.last == w.first || w.base != w.surface) continue;
      final keys = dict.find(w.surface);
      if (keys.isEmpty || JaDict.shown(keys.first) != w.surface) continue;
      whole[w.first] = (w, katakanaToHiragana(dict.entries[keys.first]!.reading));
      inside.addAll([for (var i = w.first + 1; i <= w.last; i++) i]);
    }
    return [
      for (final (i, t) in l.tokens.indexed)
        if (whole[i] case (final w, final reading)?)
          (w.start, reading)
        else if (!inside.contains(i) && t.pos != '記号')
          (
            t.start,
            t.sound.isEmpty
                ? (!plain && RegExp(r'[㐀-鿿々]').hasMatch(t.surface) ? null : katakanaToHiragana(t.surface))
                : (l.wordAt(t.start)?.base == '降る' && t.surface == '降り' ? 'ふり' : (plain ? t.sound : _spoken(t)))
          ),
    ];
  }

  /// The 발음 of a parted [line], piece by piece: "키미니 아이타쿠테". Null when a word has no reading.
  String? reading(String line) {
    final plain = line.replaceAll(QuizToken.glue, '');
    final out = <String>[];
    final sounds = _sounds(plain);
    var at = 0, k = 0;
    for (final m in RegExp(r'\s+|\S+').allMatches(line)) {
      final piece = m[0]!;
      if (piece == QuizToken.glue) continue;
      final end = at + piece.length;
      if (piece.trim().isNotEmpty) {
        final s = StringBuffer();
        for (; k < sounds.length && sounds[k].$1 < end; k++) {
          final one = sounds[k].$2;
          if (one == null) return null;
          s.write(one);
        }
        out.add(s.isEmpty ? '-' : kanaToHangul(s.toString()));
      }
      at = end;
    }
    return out.join(' ');
  }

  /// A token's kana as said, with what the rules of [kanaToHangul] can't know in Hangul already: the
  /// particles は, へ, を, and the う a verb ends in (思う 오모우, not a long vowel).
  static String _spoken(JaToken t) {
    final s = t.sound;
    if (t.pos == '助詞') return switch (s) { 'は' => '와', 'へ' => '에', 'を' => '오', 'には' => '니와', 'では' => '데와', _ => s };
    // 本当は, では, こんにちは
    if (s.length > 1 && s.endsWith('は') && t.surface.endsWith('は') && t.pos != '動詞' && t.pos != '名詞') return '${s.substring(0, s.length - 1)}와';
    if (t.pos == '動詞' && t.form == '基本形' && s.length > 1 && s.endsWith('う')) return '${s.substring(0, s.length - 1)}우';
    return s;
  }

  // ── The dictionary, for the quiz ──

  /// Everyday words with next to no meaning of their own: not worth a question.
  static const _light = {'する', 'ある', 'いる', 'なる', 'こと', 'もの', 'よう', 'ため', 'まま', 'はず', 'わけ', 'ほう', 'しよう', 'ない', '無い', 'くれる', 'いい'};

  /// A meaning for a choice: 비·눈이 of "(비·눈이) 내리다" and the ~ left out, near-synonyms apart.
  static List<String> _plain(List<String> meanings) {
    final out = <String>[];
    for (final m in meanings) {
      final bare = m.replaceAll(RegExp(r'\([^)]*\)'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
      for (final x in (bare.isEmpty ? m : bare).split(', ')) {
        if (x.trim().isNotEmpty && !out.contains(x.trim())) out.add(x.trim());
      }
    }
    return out;
  }

  /// The quiz's lookup: [before] and [after] are the line around [word], parted.
  QuizWord? lookup(String word, String? translation, String? before, String? after, {required int? Function(String headword) level}) {
    // The line as written, and where each of its pieces starts.
    final parted = '${before ?? ''}$word${(after ?? '').isEmpty ? '' : '${QuizToken.glue}$after'}';
    final text = StringBuffer(), starts = <int>[];
    for (final m in RegExp(r'\s+|\S+').allMatches(parted)) {
      if (m[0]!.trim().isNotEmpty) starts.add(text.length);
      if (m[0] != QuizToken.glue) text.write(m[0]);
    }
    final line = '$text';
    final here = (before ?? '').split(RegExp(r'\s+')).where((p) => p.isNotEmpty).length;
    if (here >= starts.length) return null;
    int pieceAt(int offset) => starts.lastIndexWhere((s) => s <= offset);

    final head = dict.headIn(line, starts[here], starts[here] + word.length);
    if (head == null || head.kind == 'p') return null;
    final card = dict.wordCard(line, head.start, translation: translation);
    if (card == null) return null;
    QuizIdiom? idiom;
    if (dict.phraseAt(line, head.start) case (final phrase, final from, final to)?) {
      final span = [for (var p = pieceAt(from); p <= pieceAt(to - 1); p++) p - here];
      final at = JaDict.lineIndex(phrase.meanings, translation);
      if (span.length > 1) {
        idiom = (key: phrase.text, meanings: _plain(QuizWord.lineFirst(phrase.meanings, at)), span: span, level: level(phrase.text), sure: QuizWord.sureOf(phrase.meanings, at, translation));
      }
    }
    return QuizWord(
      headword: card.headword,
      pos: card.pos,
      meanings: _plain(QuizWord.lineFirst(card.meanings, card.lineIndex)),
      sure: QuizWord.sureOf(card.meanings, card.lineIndex, translation),
      level: level(card.headword),
      content: const {'n', 'v', 'adj', 'adv'}.contains(card.pos) && !_light.contains(card.headword),
      idiom: idiom,
      reading: card.reading == card.headword ? null : card.reading,
      language: 'ja',
    );
  }
}

const _hangulOf = {
  'あ': '아', 'い': '이', 'う': '우', 'え': '에', 'お': '오', 'か': '카', 'き': '키', 'く': '쿠', 'け': '케', 'こ': '코',
  'が': '가', 'ぎ': '기', 'ぐ': '구', 'げ': '게', 'ご': '고', 'さ': '사', 'し': '시', 'す': '스', 'せ': '세', 'そ': '소',
  'ざ': '자', 'じ': '지', 'ず': '즈', 'ぜ': '제', 'ぞ': '조', 'た': '타', 'ち': '치', 'つ': '츠', 'て': '테', 'と': '토',
  'だ': '다', 'ぢ': '지', 'づ': '즈', 'で': '데', 'ど': '도', 'な': '나', 'に': '니', 'ぬ': '누', 'ね': '네', 'の': '노',
  'は': '하', 'ひ': '히', 'ふ': '후', 'へ': '헤', 'ほ': '호', 'ば': '바', 'び': '비', 'ぶ': '부', 'べ': '베', 'ぼ': '보',
  'ぱ': '파', 'ぴ': '피', 'ぷ': '푸', 'ぺ': '페', 'ぽ': '포', 'ま': '마', 'み': '미', 'む': '무', 'め': '메', 'も': '모',
  'や': '야', 'ゆ': '유', 'よ': '요', 'ら': '라', 'り': '리', 'る': '루', 'れ': '레', 'ろ': '로', 'わ': '와', 'を': '오', 'ゔ': '부',
  'ぁ': '아', 'ぃ': '이', 'ぅ': '우', 'ぇ': '에', 'ぉ': '오', 'ゃ': '야', 'ゅ': '유', 'ょ': '요', 'ゎ': '와',
  'きゃ': '캬', 'きゅ': '큐', 'きょ': '쿄', 'ぎゃ': '갸', 'ぎゅ': '규', 'ぎょ': '교', 'しゃ': '샤', 'しゅ': '슈', 'しょ': '쇼', 'しぇ': '셰',
  'じゃ': '자', 'じゅ': '주', 'じょ': '조', 'じぇ': '제', 'ちゃ': '차', 'ちゅ': '추', 'ちょ': '초', 'ちぇ': '체', 'にゃ': '냐', 'にゅ': '뉴', 'にょ': '뇨',
  'ひゃ': '햐', 'ひゅ': '휴', 'ひょ': '효', 'びゃ': '뱌', 'びゅ': '뷰', 'びょ': '뵤', 'ぴゃ': '퍄', 'ぴゅ': '퓨', 'ぴょ': '표',
  'みゃ': '먀', 'みゅ': '뮤', 'みょ': '묘', 'りゃ': '랴', 'りゅ': '류', 'りょ': '료', 'ふぁ': '파', 'ふぃ': '피', 'ふぇ': '페', 'ふぉ': '포',
  'てぃ': '티', 'でぃ': '디', 'とぅ': '투', 'どぅ': '두', 'うぃ': '위', 'うぇ': '웨', 'うぉ': '워', 'つぁ': '차', 'ゔぁ': '바', 'ゔぃ': '비', 'ゔぇ': '베', 'ゔぉ': '보',
};

/// Kana in Hangul, near how it sounds: 会いたくて(あいたくて) 아이타쿠테, 学校(がっこう) 각코.
String kanaToHangul(String kana) {
  final out = <int>[];
  /// Puts a final consonant (its number) under the last syllable; false when it has one or there is none.
  bool under(int end) {
    if (out.isEmpty || out.last < 0xAC00 || out.last > 0xD7A3 || (out.last - 0xAC00) % 28 != 0) return false;
    out.last += end;
    return true;
  }

  final s = katakanaToHiragana(kana);
  for (var i = 0; i < s.length;) {
    final c = s[i], next = i + 1 < s.length ? s[i + 1] : '';
    final two = next.isEmpty ? null : _hangulOf[c + next];
    if (two != null) {
      out.addAll(two.codeUnits);
      i += 2;
      continue;
    }
    i++;
    if (c == 'ん') {
      if (!under('まみむめもばびぶべぼぱぴぷぺぽ'.contains(next) && next.isNotEmpty ? 16 : ('かきくけこがぎぐげご'.contains(next) && next.isNotEmpty ? 21 : 4))) out.addAll('응'.codeUnits);
    } else if (c == 'っ') {
      under('かきくけこ'.contains(next) && next.isNotEmpty ? 1 : 19);
    } else if (c == 'ー') {
      continue;
    } else if (c == 'う' && out.isNotEmpty && out.last >= 0xAC00 && out.last <= 0xD7A3 && const {8, 12, 13, 17}.contains((out.last - 0xAC00) % 588 ~/ 28) && (out.last - 0xAC00) % 28 == 0) {
      continue; // a long o or u: とうきょう 토쿄
    } else {
      out.addAll((_hangulOf[c] ?? c).codeUnits);
    }
  }
  return String.fromCharCodes(out);
}
