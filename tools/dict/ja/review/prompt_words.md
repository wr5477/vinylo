# Review of the Japanese → Korean word cards

A music app shows a small card when a Korean listener taps a word of a Japanese song: headword, reading,
part of speech and 1–3 short Korean meanings. You check the meanings by reading every row yourself (no
script that decides meanings, no web).

Input rows (TSV): key, reading, current part of speech, current meanings split by `/`, English (JMdict; senses split by ` | `).

Write one output row for EVERY input row, same order, TSV:
- fine as it is: `key<TAB>=`
- to change: `key<TAB>pos<TAB>meaning/meaning/meaning`
- not worth a card (a stray letter, a number with a unit, a fragment that is not a word): `key<TAB>-`

pos is one of: n pn nu v adj adv det int pt 조동사 접속사 접두사 접미사 표현

Rules
1. The first meaning is the one a listener needs most often, in songs and daily speech (not a rare, technical or company sense).
2. 1–3 meanings, each a different sense; `,` joins two near-synonyms in one (`만나다, 뵙다`), at most 2. One meaning is fine.
3. Natural South Korean dictionary style: verbs and adjectives end in 다 (な-adjectives too: 静か 조용하다), nouns are nouns.
   A する-noun gets the noun only (掃除 청소). Short: at most about 14 characters a meaning, no explanations,
   no English, no Japanese. A short ( ) note only where the meaning is unclear without it: `(비가) 내리다`.
4. Drop wrong senses, translationese, North Korean or archaic Korean, and repeats of the same sense.
   A mistake to look for: the Korean fits a different sense or homonym than the English says.
5. Particles and endings are written with ~ : `~부터`.
6. Leave good rows alone (`=`); change only what makes the card better.
