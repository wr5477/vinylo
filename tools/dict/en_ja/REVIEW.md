# Review of the rare words' Japanese meanings

Read PROMPT.md first: the rules for a meaning are there. Each line of the input is
`word ¦ part of speech ¦ Korean meanings on the Korean card ¦ Japanese meanings from EJDict or Wiktionary, as built`.
Read every line and write an output line `word = meaning | meaning` ONLY when the Japanese must change:

- a wrong translation, or a sense so odd that the common one (see the Korean) is missing or comes later
- cut off or meaningless Japanese left by the script that shortened the dictionary's text (an object or a condition is lost)
- a definition instead of a translation, a wrong part of speech in the first place
- old-fashioned words nobody uses now (婦人警官, 気違い, いなか道), odd kana where people write kanji (てい重な) or the other way
- katakana alone where an everyday Japanese word exists

Leave good lines alone (don't rewrite for style): expect to change about one in ten. Then run the checker with
`--some`, which accepts missing words, and fix until it prints OK.
