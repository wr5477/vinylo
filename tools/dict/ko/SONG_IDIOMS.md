# Choosing Korean idioms for the word cards (K-pop lyrics)

A learner taps a word of a Korean lyric. When it is part of an idiom the app knows, a card for the whole idiom opens
(사랑에 빠지다: fall in love). You choose which expressions get such a card and write their English and Spanish.

Keep an expression only if all of these hold:
1. It could well be sung in K-pop, ballads or hip-hop, or said every day by young people. Not: proverbs-like, bookish,
   business, politics, old customs.
2. Its meaning is not plain from its words (보고 싶다 is not "want to see", 어쩔 수 없다, 눈이 부시다), or learners need it as
   one unit. Not: 손을 잡다, 밥을 먹다.
3. Its words together nearly always mean the idiom. Not one that is as often literal (문을 닫다, 손을 씻다): the quiz asks it as
   the idiom.

Write one line for each kept one, tab-separated, five columns:

    key<TAB>kind<TAB>English<TAB>Spanish<TAB>band

- key: the plain dictionary form with its usual particle and spaces, no brackets: 눈에 밟히다. Choose the commonest variant.
- kind: `pair noun/role/verb` when it is just one noun and one verb or adjective, with role o (을/를), s (이/가) or e (에):
  `pair 눈/e/밟히다`. The particle in the key must be the role's (o 을/를, s 이/가, e 에). Everything else (more words, 도, 만,
  (으)로, adverbs, no verb): `text`.
- English, Spanish: 1-3 short meanings each, the same number and order in both, parted by " / ". The commonest in songs
  first. Verbs as a bare verb in English (miss someone), infinitive in Spanish (extrañar a alguien). 1-5 words, natural, never
  word for word. Neutral Latin American Spanish, correct accents; never coger or vosotros forms.
- band: 초급 (beginners meet it early), 중급 or 고급.

No header, no blank lines. Then run the checker you are given and fix what it reports until it prints OK.
