# Error check of the less common Japanese → Korean word cards

Each card shows a Japanese word and 1–3 short Korean meanings to a Korean listener. About 1 card in 20 teaches the wrong
word. Find those. Read every row yourself and compare the Japanese word, the Korean and the English (no script that decides, no web).

Input rows (TSV): word, reading, part of speech, Korean reading of its kanji (hint, may be empty), Korean meanings split by `/`, English (JMdict; can be cut off or empty).

Write ONLY the rows that need a change: `word<TAB>meaning/meaning` (1–3 meanings, best first), or `word<TAB>-` to drop a card that is not a word.

Change a row when
- the first meaning is wrong, a neighbouring word or the opposite: 分隊 전대 → 분대, 明晩 어제 밤 → 내일 밤, 包囲 공성전 → 포위, 見せかける ㄴ/는 → ~인 척하다;
- the main sense (the first English one) is missing: インタープリター 번역기 → 통역사;
- the everyday Sino-Korean word (the hint) means exactly this and is missing or not first: 覆面 가면 → 복면. Not when that word is unused or means something else in Korean (三倍 is 세 배, 受話 is not 수화);
- there is no meaning at all;
- the Korean is broken, North Korean or misspelled (부부가되다 → 부부가 되다, 춤군 → 춤꾼), or an adjective does not end in 다 (신속한 → 신속하다).
Leave everything else alone: a second sense missing, or a synonym you like better, is no reason. Expect to change roughly 1 row in 8.
Meanings: natural South Korean, at most 14 characters, dictionary form, no explanations, no English or Japanese.
