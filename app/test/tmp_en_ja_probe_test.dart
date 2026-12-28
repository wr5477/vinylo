import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:lyrics_translator/core/dictionary.dart';
import 'package:lyrics_translator/core/en_japanese.dart';
import 'package:lyrics_translator/core/japanese.dart';
import 'package:lyrics_translator/core/japanese_meaning.dart';

// Temporary: how many words of made-up lines have their meaning marked in the translation.
const _pairs = '''
I can't stop thinking about you|君のことを考えずにはいられない
You broke my heart in the summer|夏に君は私の心を壊した
Tell me that you love me|愛してると言って
We could run away tonight|今夜二人で逃げ出せる
I was lost until you found me|君が見つけてくれるまで迷子だった
Hold me close and don't let go|強く抱きしめて離さないで
The city lights are shining bright|街の明かりがまぶしく輝いている
I keep your picture by my bed|君の写真をベッドのそばに置いている
She's walking down an empty street|彼女は誰もいない通りを歩いている
Every time I close my eyes I see your face|目を閉じるたびに君の顔が見える
Nothing's gonna change my mind|何があっても気持ちは変わらない
Wake me up before you leave|出て行く前に起こして
We're never getting back together|私たちはもう二度とよりを戻さない
I need a little more time|もう少し時間が必要だ
You make me feel alive|君といると生きている気がする
Don't be afraid of the dark|暗闇を怖がらないで
My mama told me not to cry|ママは泣くなと言った
I'm falling in love again|また恋に落ちている
Turn the music up and dance|音楽の音を上げて踊ろう
The night is young and so are we|夜はまだ始まったばかりで僕らも若い
I'm so tired of being alone|一人でいるのはもううんざりだ
Break the chains and set me free|鎖を壊して自由にして
Your smile is like the morning sun|君の笑顔は朝の太陽みたいだ
I'd give you everything I have|持っているものは全部君にあげる
Baby, what are you waiting for|ベイビー、何を待っているの
I hear you calling my name|君が僕の名前を呼ぶ声が聞こえる
We used to dream about the future|昔は未来を夢見ていた
Tears are rolling down my cheeks|涙が頬を伝って流れる
I wish you were here with me|君がここにいてくれたらいいのに
The stars are falling from the sky|空から星が降ってくる
You said forever but you lied|永遠だと言ったのに嘘だった
I'm burning up, I can't breathe|体が燃えるようで息ができない
Take my hand and follow me|手を取ってついてきて
Money can't buy happiness|お金で幸せは買えない
She got a brand new car|彼女は新車を手に入れた
Remember when we were kids|子供の頃を覚えてる
I will wait for you at the station|駅で君を待っている
Your voice is in my head all day|一日中君の声が頭の中で響く
It's getting cold outside|外は寒くなってきた
Leave your worries at the door|悩みはドアのところに置いてきて
I just wanna hold your hand|ただ君の手を握りたい
We were too young to know|知るには若すぎた
The truth is hard to believe|真実は信じがたい
Come home, the rain is over|帰っておいで、雨はもうやんだ
I'm strong enough to stand alone|一人で立てるくらい強い
Forgive me for all my mistakes|すべての過ちを許して
You're the only one I want|欲しいのは君だけ
Slowly the memories fade away|思い出がゆっくり消えていく
I lost my way in the storm|嵐の中で道に迷った
Kiss me under the moonlight|月明かりの下でキスして
Look at the ocean, it's so blue|海を見て、とても青いよ
My friends all say I'm crazy|友達はみんな僕がおかしいと言う
I'm ready to fight for us|二人のために戦う覚悟はできている
Life is short so live it well|人生は短いから大切に生きて
Pour me another drink|もう一杯注いで
We made a promise long ago|ずっと前に約束をした
The world keeps spinning around|世界は回り続ける
You're beautiful when you laugh|笑っている君は美しい
I'm sorry I hurt you|傷つけてごめんね
Winter came and took you away|冬が来て君を連れ去った
Sing with me until we fall asleep|眠りに落ちるまで一緒に歌って
There's a fire inside my soul|魂の中に炎がある
Drive all night to see you|君に会うために一晩中運転する
I can't live without your touch|君に触れられずには生きていけない
Open the window and let the light in|窓を開けて光を入れて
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
