import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/en_japanese.dart';
import 'package:lyrics_translator/core/japanese.dart';
import 'package:lyrics_translator/core/japanese_meaning.dart';

// Temporary: how many words of made-up lines have their meaning marked in the translation.
const _pairs = '''
I never meant to hurt you|君を傷つけるつもりはなかった
Stars are shining over the river|川の上で星が輝いている
You left without a word|君は何も言わずに去った
Dancing in the rain with you|雨の中で君と踊る
I still remember your name|今でも君の名前を覚えている
We're chasing the same dream|僕らは同じ夢を追いかけている
My heart is beating faster|鼓動が速くなる
Wipe away your tears|涙を拭いて
There is no one like you|君みたいな人はいない
The clock keeps ticking|時計は進み続ける
I'd rather be alone|一人でいるほうがましだ
Whisper in my ear|耳元でささやいて
Send me a sign|合図を送って
The winter wind is cold|冬の風は冷たい
We laughed until the sunrise|日の出まで笑い合った
I found a letter in the drawer|引き出しの中に手紙を見つけた
Stay with me tonight|今夜はそばにいて
He's a stranger to me now|彼はもう他人だ
Nobody can stop us|誰にも僕らは止められない
Follow your heart wherever it goes|どこへ行こうと心に従って
I've been waiting all my life|ずっと一生待っていた
Your eyes are like diamonds|君の瞳はダイヤモンドみたいだ
Let's get out of this town|この街を出よう
I'm drowning in your love|君の愛に溺れている
Summer nights by the sea|海辺の夏の夜
She smiled and waved goodbye|彼女は微笑んで手を振ってさよならした
The party is just getting started|パーティーはまだ始まったばかり
I feel the rhythm in my bones|骨の中までリズムを感じる
Trust me one more time|もう一度だけ信じて
We built this house from nothing|何もないところからこの家を建てた
Shadows dance on the wall|壁の上で影が踊る
I'm looking for a reason|理由を探している
Everybody knows the secret|みんな秘密を知っている
You were my first love|君は初恋だった
The bridge is burning behind me|後ろで橋が燃えている
Sweet dreams, my darling|おやすみ、愛しい人
I'm proud of who I am|自分自身を誇りに思う
Count the days till you return|君が帰る日まで日数を数える
Don't break your promise|約束を破らないで
Flowers bloom in the spring|春に花が咲く
I got lost in your eyes|君の瞳に夢中になった
Throw your hands in the air|両手を空に上げて
It hurts to say goodbye|さよならを言うのがつらい
We share the same scars|僕らは同じ傷跡を分け合っている
Tomorrow is another day|明日はまた別の日だ
Hide your pain behind a smile|笑顔の後ろに痛みを隠して
Sail across the ocean|海を渡って航海する
Write your name on my skin|肌に君の名前を書いて
Love is a losing game|愛は負けるゲーム
Give me one good reason|ちゃんとした理由を一つ教えて
''';

void main() {
  Map<String, dynamic> read(String n) => decodeDictionary(File('assets/dict/$n.json.gz').readAsBytesSync());
  test('probe', () {
    final ja = enDictInJapanese(read('en_ko'), read('en_ja'));
    JapaneseMeaning.morph = JaMorph.fromJson(read('ja_morph'));
    const small = {'i', 'the', 'a', 'to', 'my', 'me', 'you', 'your', 'and', 'of', 'is', 'are', 'was', 'were', 'in', 'on', 'for', 'at', 'it', 'be', 'with', 'so', "i'm", "it's", "you're", "we're", 'we', 'that', 'us', 'by', "i'd", 'about', "she's", 'gonna', 'when', 'before', 'until', 'down', 'up', 'around', 'under', 'there\'s', 'from', 'an'};
    var n = 0, hit = 0;
    for (final p in _pairs.trim().split('\n')) {
      final [en, tr] = p.split('|');
      final words = en.split(' ');
      final out = <String>[];
      for (final (i, w) in words.indexed) {
        if (small.contains(EnDict.token(w))) continue;
        final c = ja.card(w, translation: tr, before: words.take(i).map((x) => '$x ').join(), after: words.skip(i + 1).map((x) => ' $x').join());
        n++;
        if (c?.lineIndex != null) {
          hit++;
        } else {
          out.add('$w [${c?.headword}: ${c?.meanings.join(' | ')}]');
        }
      }
      if (out.isNotEmpty) print('PROBE $tr :: ${out.join(' ; ')}');
    }
    print('PROBE $hit of $n');
  });
}
