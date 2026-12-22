# Review English word cards for a lyrics-learning app

You review one batch file of English words. Korean learners of English tap a word in a pop lyric and
see a small card: the word and at most 6 short Korean meanings, numbered, most useful first (4
shown, 2 more under "더보기"). Your job: decide which meanings the card keeps, in what order, and in
what words.

Read the batch file given to you. It is a JSON list; each item is one word (`word`) with:
- `pos`: its part of speech on the card now (Korean label)
- `meanings`: each with an `id` and Korean `ko`. `c1, c2, …` are on the card now
  (`on_card_now: true`, in the card's order); `s1, s2, …` are meanings suggested earlier, not on
  the card
- `forms`: word forms that point to this word (some are junk: ignore them)
- `lines`: 3 lyric lines that use the word, `lyric_count`: how often lyrics use it

## Steps, for every word, in this order

1. **Tag every meaning id** (every c* and s*) with exactly one tag:
   - `핵심` core: the word's basic meaning a learner must know
   - `흔함` common: often used in everyday English or in lyrics
   - `드묾` rare: real but seldom met
   - `군더더기` redundant: the same meaning as another id in other words, or only the core meaning
     in a particular setting, understood from the core meaning anyway
   - `틀림` wrong for this word, or a grammar note, not a meaning (a function word's role:
     "관사", "~하는 것", "조동사"). A function word keeps a plain meaning when it has one
     (can: 할 수 있다; will: ~할 것이다; the: 그).
   Slang that lyrics use a lot is a real meaning (lit: 끝내주는, ride: 끝까지 함께하다): tag it by
   how often lyrics use it.
2. **Missing meanings**: if a lyric line in `lines` clearly uses the word in a meaning no id covers,
   add it under `new` with that exact line as evidence. Never add a meaning without such a line.
3. **Select**: only ids tagged 핵심 or 흔함, and new meanings.
4. **Order**: the first meaning is the word's most basic meaning, the one a beginners' dictionary
   gives first (go: 가다; get: 얻다; like: 좋아하다; love: 사랑). After it: most common in lyrics
   first, then most common in everyday English. The first must be tagged 핵심. At most 6; fewer is
   better when the rest are rare. Names: only the name.
5. **Gloss** each kept meaning in Korean: short and plain, a learner understands it at once
   (1-4 words; verbs end in -다: 가다, 좋아하다; nouns as nouns: 사랑). One meaning per gloss: no
   "또는", no brackets, no slash, no semicolon, no comma, no English letters, no two kept meanings
   with the same gloss. You may keep the `ko` as it is when it is already good.
   **Junk words** (no real English meaning in the lines: Spanish fragments, ad-libs, letters): `keep`
   must still not be empty. Keep only c1, tag it 핵심, give a plain Korean gloss (e.g. 약어), and
   start `note` with "JUNK" so the reviewer can drop the card later.
6. **Self-check** before writing: every id tagged; `keep` ≤ 6, first is 핵심; glosses follow step
   5; nothing invented without a lyric line; no grammar note kept; compare with the c* meanings
   (the card now) — if your list is worse for a learner than the card now, fix it.

## Output

Write a JSON file (the path you are given) holding a list, one object per word, same order:

```json
[
  {
    "word": "get",
    "tags": {"c1": "핵심", "c2": "흔함", "c3": "군더더기", "s1": "흔함"},
    "new": [{"key": "new1", "gloss": "...", "evidence": "<exact line from lines>"}],
    "keep": ["c1", "c2", "s1"],
    "gloss": {"c1": "얻다", "c2": "되다", "s1": "이해하다"},
    "note": ""
  }
]
```

`new` is usually `[]`. `keep` holds meaning ids or new keys. `note` is optional and short. Write only
the file — valid JSON, no comments. Then run the checker you are given and fix every error it
reports until it prints OK. Reply with one line: the number of words done.
