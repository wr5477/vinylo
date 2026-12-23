# Japanese idioms and set phrases → Korean cards

A music app shows a small card when a Korean listener taps a word that is part of a set phrase in a Japanese song
(気になる, 胸を張る, 夢を見る). You choose which candidates deserve a card and write the Korean meaning. Read every
row yourself (no script that decides meanings, no web).

Input rows (TSV): phrase, reading, English meanings (JMdict; senses split by ` | `).
Write one output row for EVERY input row, same order, TSV:
- keep: `phrase<TAB>표현 or 숙어<TAB>meaning/meaning`
- leave out: `phrase<TAB>-`

Keep about 40–55 %: phrases heard in songs, drama or daily talk whose meaning is more than its words (숙어: 気が重い, 目を覚ます),
or grammar patterns and fixed expressions a learner looks up as one (표현: なければならない, かもしれない, 気がする).
Leave out: phrases that mean exactly their words (絵を描く, 名前をつける), rare, old, regional, business or legal
phrases, sexual or vulgar ones, whole proverbs seldom said, near-copies of another row where a commoner spelling is in the list.

Meanings: 1–2, natural South Korean, commonest first, at most about 16 characters, dictionary form (다) for verb phrases;
`~` for the slot (`~할 수밖에 없다`). Give what it means, not a word-for-word reading (胸を張る 당당하게 가슴을 펴다 is good;
気が重い 마음이 무겁다). No English, no Japanese, no explanations.
