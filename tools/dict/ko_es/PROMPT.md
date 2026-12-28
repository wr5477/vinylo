# Spanish meanings for Korean word cards (K-pop lyrics)

Spanish speakers learning Korean tap a word in a K-pop lyric and see a small card with its meanings. The card
exists in English; you give each English meaning in Spanish, one for one.

An input line: `word ¦ part of speech ¦ English meanings, parted by " | " ¦ krdict: Spanish of the Korean Learners'
Dictionary for each of them ("?" = none; often stiff or wrong) ¦ the word's Korean definition (sometimes)`.
A word with more than one part of speech has groups parted by " // " in every column.
Parts of speech: n noun, pn pronoun, nu numeral, bn dependent noun, v verb, adj adjective, av/aa auxiliary, adv, det, int, pt particle.

An output line for each input line, same order, the word copied exactly, with **exactly as many groups and
meanings as the English has, in the same order** (the app pairs them by place):

    걸다 = colgar | llamar | iniciar | arriesgar | arrancar | lanzar un hechizo
    시간 = tiempo | tiempo libre // hora
    사랑하다 = amar, querer | adorar | tener cariño

Rules
1. Translate the Korean word in that sense, not the bare English gloss: 눈 "look" is mirada, 보다 "check" is revisar.
   The English is ambiguous on its own (run, light, bank, date): the Korean word and its definition decide.
   If an English gloss is plainly wrong for the Korean word, write what the Korean means.
2. Short: 1-4 words, a translation and not a definition, at most 45 characters. Two near-synonyms may share one
   meaning with a comma. An English definition (long, cut with "…") becomes a short name plus a hint in
   parentheses: 첨성대 = observatorio astronómico antiguo; 김치 = kimchi.
3. When a meaning would only repeat an earlier one of the same group in Spanish, write `=` in its place (the app drops
   it), rather than force a synonym. Never `=` for the first.
4. Verbs in the infinitive. Adjectives in the masculine singular, without "ser" (예쁘다 = bonito, lindo). Nouns in the
   singular, without article unless the gender decides the sense (la orden / el orden). Endings and particles: the
   Spanish that does the same (조차 = ni siquiera; 까지 = hasta).
5. Neutral Spanish understood in all of Latin America and Spain: computadora, auto, celular, enojado, tomar/agarrar
   (never coger), jugo; never vosotros forms; no word of one country only.
6. Slang, fan words and swear words get their real meaning with the register: (jerga), (vulgar), (ofensivo),
   (coloquial). Words Spanish-speaking K-pop fans use as they are may stay with an explanation: 오빠 = oppa (hermano
   mayor de una mujer).
7. Idioms (words with spaces): what one would say in Spanish, not word for word. A key like `안다#assume` is that verb
   in the phrases named: one meaning, for that sense only.
8. Correct spelling with accents and ñ, small letters except names. No Korean, no English (unless Spanish uses the word),
   no final full stop, never "(No hay expresión equivalente)".

Write only the output lines, no headers. Write them yourself: no scripts or services that translate. Then run the
checker you are given and fix what it reports until it prints OK. Read your lines once more before you finish: a
wrong meaning is worse than a plain one.
