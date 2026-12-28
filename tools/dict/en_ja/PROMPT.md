# Japanese meanings for English word cards (song lyrics)

Japanese speakers tap an English word in a pop or K-pop lyric and see a small card with 1-3 short Japanese
meanings. You write those meanings for every line of an input file.

An input line: `word ¦ part of speech ¦ Korean meanings already on the Korean card ¦ Japanese candidates from
free dictionaries (EJDict, Wiktionary, JMdict turned round: may be old-fashioned, wrong or badly ordered) ¦
English gloss (sometimes)`. The Korean meanings show which senses matter and their rough order: they were checked
for lyrics. Use them as a guide, not as a text to translate word for word; you know English and Japanese better
than any of the columns. If the Korean is plainly wrong, ignore it.

An output line, one for each input line, same order, the word copied exactly:

    give up = 諦める | やめる、手放す | 降参する
    crush = 片思いの相手 | 押しつぶす
    cool = かっこいい | 涼しい、冷たい | 冷静な

Rules
1. 1-3 meanings, separated by ` | `. The sense most used in lyrics and everyday speech first. Fewer is better: a
   second or third meaning only when it is really another sense that people meet. Cover both the noun and the verb
   when both are common (love = 愛、恋 | 愛する、大好きである; dance = 踊る | 踊り、ダンス).
2. Each meaning is a short translation as a good learner's dictionary gives it, usually 1-10 characters, not a
   definition. Two near-synonyms may share one meaning with 、 (大切な、貴重な). A short hint in （ ） only to tell
   senses apart or for register: （スラング） （口語） （卑語） （差別語）. At most 28 characters in one meaning.
3. Dictionary forms: verbs 愛する, 走る, 諦める (never 〜ます, 〜した, 〜すること); い-adjectives 悲しい; な-adjectives
   with な (静かな); nouns used as adjectives with の (本当の); adverbs as said (静かに、ずっと). No を / に in front of a verb:
   捨てる, not 〜を捨てる. 〜 is for function words and patterns only (with = 〜と一緒に).
4. Words that teach. A katakana copy of the English explains nothing, so a Japanese word comes first: heart = 心 |
   心臓, never ハート first; memory = 思い出、記憶, not メモリー. Katakana is right when it is what Japanese people really call
   the thing and no everyday Japanese word exists (ピアノ、コーヒー、タクシー、ギター). When the loanword means something else in
   Japanese, give the true meaning (smart = 賢い; mansion = 大邸宅).
5. Slang, swear words and sung spellings get their real meaning, plainly, with the register: bitch = クソ女（卑語） | ...;
   shawty = かわいい子、彼女（スラング）; gonna = 〜するつもりだ、〜するだろう. Slurs: the meaning and （差別語）.
6. Function words: the plain equivalents (the = その、あの | （特定のものにつく冠詞）; with = 〜と一緒に | 〜で、〜を使って). A contraction: its
   Japanese (don't = 〜しない | 〜するな; i'm = 私は〜だ). An interjection: what a Japanese speaker would say, or what it is
   （掛け声）.
7. Names: months, days, countries and places by their Japanese name (London = ロンドン, Monday = 月曜日, China = 中国). Given names
   and surnames in the usual katakana with what they are: Jackson = ジャクソン（姓）, Emily = エミリー（女性名）. Brands and groups:
   Nike = ナイキ（ブランド）. Famous spellings win over rules (Beyoncé = ビヨンセ). Names from Japanese, Chinese or Korean: the kanji
   if it is certain (Tokyo = 東京), else katakana.
8. Abbreviations: what they mean in Japanese (asap = できるだけ早く; NASA = アメリカ航空宇宙局; DVD = DVD). Not letters read
   out in katakana.
9. Phrases (words with spaces): the meaning as one would say it in Japanese, in dictionary form; `one's`/`someone` are
   placeholders. Not a word-for-word rendering.
10. Modern standard Japanese as people write it today (諦める, かわいい, できる, すべて), no rare kanji, no Chinese-only
   characters, no romaji, no Korean. Full-width （ ） 、 〜, no 。 and no half-width brackets or commas. Latin letters only for
   what Japanese writes so (CD、DJ、SNS、Tシャツ). If you don't know a rare word, translate the English gloss or the Korean; never
   leave a line out and never invent a sense.

Write only the output lines, no headers. Write them yourself: no scripts, dictionaries or services that translate. Then run the
checker you are given and fix what it reports until it prints OK. Read your lines once more before you finish: a wrong
meaning is worse than a short card.
