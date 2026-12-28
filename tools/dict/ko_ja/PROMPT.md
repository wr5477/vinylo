# Japanese meanings for Korean word cards (K-pop lyrics)

Japanese speakers tap a Korean word in a K-pop lyric and see a small card with its meanings. The card exists in English;
you give each English meaning in Japanese, one for one, as a good 韓日辞典 for songs would.

An input line: `word ¦ part of speech ¦ English meanings, parted by " | " ¦ Spanish of each meaning (a hint of the sense) ¦
hanja, when known (may list several homonyms) ¦ Japanese hints from Wiktionary and a reversed dictionary (unordered, sometimes wrong)`.
A word with more than one part of speech has groups parted by " // " in the first columns.
Parts of speech: n noun, pn pronoun, nu numeral, bn dependent noun, v verb, adj adjective, av/aa auxiliary, adv, det, int, pt particle.

An output line for each input line, same order, the word copied exactly, with **exactly as many groups and
meanings as the English has, in the same order** (the app pairs them by place):

    걸다 = かける、つるす | 電話をかける | 始める | 賭ける | エンジンをかける | 魔法をかける
    시간 = 時間 | 暇 // 時間
    사랑하다 = 愛する | 大切にする | 好きだ

Rules
1. Translate the Korean word in that sense, not the English gloss: 눈 "look" is まなざし, 배 "ship" 船 and "belly" お腹. The English
   is ambiguous on its own (run, light, bank, date): the Korean word, hanja and Spanish decide. If the English is plainly wrong
   for the Korean word, write what the Korean means.
2. **Write what Japanese people really say. Never copy the hanja of a Korean word unless Japanese uses that same word in that
   sense**: 공부 勉強 (not 工夫), 약속 約束, 남편 夫 (not 男便), 편지 手紙 (not 便紙), 애인 恋人 (not 愛人), 선물 プレゼント、贈り物 (not 膳物),
   고백 告白, 식구 家族 (not 食口), 기차 列車、汽車, 휴지 ティッシュ (not 休紙), 출구 出口, 친구 友達、友人 (not 親旧), 신경질 いらだち、癇癪.
   Modern Japanese characters only (国 not 國), usual spelling (きれいだ, かわいい, ありがとう in kana).
3. Loanwords as Japanese says them, in katakana: 핸드폰 携帯電話、スマホ; 아르바이트 アルバイト; 노트북 ノートパソコン; 에어컨 エアコン.
4. Short: a translation and not a definition, mostly 1-8 letters, at most 24 with a note. Two near-synonyms may share one meaning
   with "、". A thing Japanese has no word for: its katakana name with a short note in （ ）: 온돌 = オンドル（床暖房）; 김치 = キムチ.
5. When a meaning would only repeat an earlier one of the same group, write `=` in its place (the app drops it), rather than
   force a synonym. Never `=` for the first.
6. Verbs in the dictionary form (愛する, 流れる, 勉強する). Adjectives in the form that ends a sentence: 美しい, きれいだ, 静かだ,
   疲れている. Nouns as nouns. Adverbs as adverbs (ゆっくり, 静かに). Determiners as said before a noun (この, 新しい, あらゆる). A verb
   in -되다/-지다 is passive or intransitive where Japanese is: 시작되다 始まる, 사용되다 使われる. Particles and endings: the Japanese that
   does the same, with 〜 before it (까지 〜まで; 조차 〜さえ).
7. Slang, fan words and swear words get their real meaning with the register in （ ）: （俗語）, （卑語）, （侮辱語）, （話し言葉）. Words
   Japanese K-pop fans use as they are may stay with an explanation: 오빠 = お兄さん、オッパ（女性から）.
8. Idioms (words with spaces): what one would say in Japanese, not word for word; dictionary form. A key like `안다#assume` is that
   verb in the phrases named: one meaning, for that sense only.
9. Names: people and old Korean things in their usual kanji or katakana (세종대왕 世宗大王), places as Japanese news writes them
   (서울 ソウル, 부산 釜山), brands and foreign names in katakana.
10. No Hangul (a Korean letter by its name: 기역 キヨク、ハングルの字母), no English words except abbreviations Japanese writes so (SNS,
    DVD, OK; YouTube is ユーチューブ), notes only in full-width （ ）, no final 。.

Write only the output lines, no headers. Write them yourself, line by line: no scripts or services that translate, no copying of
the hanja or hint columns by script. Then run the checker you are given and fix what it reports until it prints OK. It also prints
"look again" lines: kanji words that are in no Japanese dictionary, which are mostly Korean words in kanji; put real Japanese there,
and leave one only when you are sure Japanese says it. Read your lines once more before you finish: a wrong meaning is worse than
a plain one.
