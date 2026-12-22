# Review Korean word cards for a lyrics-learning app

You review one batch file of Korean words. Learners tap a word in a K-pop lyric and see a small
card: the word's dictionary form and at most 6 short English meanings, numbered, most useful first
(4 shown, 2 more under "more"). Your job: decide which meanings the card keeps, in what order, and
in what words.

Read the batch file given to you. It is a JSON list; each item is one word (`lemma`) with:
- `senses`: every sense of the Korean learners' dictionary (krdict), each with an `id`
  (h<homonym>.<sense>, e.g. h1.14), part of speech, `en` (the dictionary's English), `def`
  (its English definition), `lyric_pairs` (how often lyric noun pairs pointed to it)
- `card_now`: what the app shows now
- `lines`: 3 lyric lines that use the word, `lyric_count`: how often lyrics use it
- `noun_pairs`: nouns met with a verb in lyrics, with role (o object, s subject, e 에, b before,
  t topic) and count
- `wiktionary` (sometimes): Wiktionary's English glosses — for comparison only, never a source of ids

## Steps, for every word, in this order

1. **Tag every sense** with exactly one tag:
   - `핵심` core: the word's basic meaning a learner must know
   - `흔함` common: often used in everyday Korean or in lyrics
   - `드묾` rare: real but seldom met
   - `군더더기` redundant: only the core meaning with a particular object or setting, understood
     from the core meaning anyway (하다 "smoke" = 담배를 하다, which is just "do")
   - `틀림` wrong for this word or a grammar note, not a meaning
   Grammar uses are not card meanings: a particle's function ("subject marker", "topic
   marker"), an ending, or a sense that only lives inside a fixed pattern of another word
   (수 in -ㄹ 수 있다 "can", 줄 in -ㄹ 줄 알다 "know how to", 있다 in -고 있다 "be doing").
   Tag those `틀림`, except a pattern so common in lyrics that learners meet it all the time:
   then tag it `흔함` and keep it **after** the word's basic meanings (있다: there is, have, …,
   can). A contracted form the word stands for in lyrics (날 = 나를 "me", 널 = 너를 "you",
   내 = 나의 "my") is a real meaning: tag it `흔함` or `핵심` by how often lyrics use it.
2. **Missing senses**: if a lyric line in `lines` clearly uses the word in a sense no krdict sense
   covers, add it under `new` with that exact line as evidence. Never add a sense without such a line.
3. **Select**: only senses tagged 핵심 or 흔함, and new senses.
4. **Order**: the first meaning is the word's most basic meaning, the one a dictionary for
   beginners gives first (있다: there is; 없다: there is no; 하다: do; 알다: know) — never a
   pattern meaning (can, impossible, know how). After it: most common in lyrics first, then most
   common in everyday Korean. The first must be tagged 핵심. At most 6; fewer is better when the
   rest are rare. Proper nouns and names: only the name.
5. **Gloss** each kept sense: plain English a learner understands at once, 1–4 words, one meaning
   per sense. No "or", no brackets, no slash, no semicolon, no Korean, no two kept senses with the
   same gloss. Verbs as bare verbs (walk, not "to walk"); adjectives as adjectives (pretty) or
   "be ..." when English needs it.
6. **Pairs**: judge each entry of `noun_pairs` (key exactly as written, e.g. "전화 (o)"):
   - `숙어 짝: <english>`: an idiom a learner cannot understand from the two words' meanings
     (기대를 걸다 = put hope in, 맘에 들다 = like, 잠이 들다 = fall asleep)
   - `일반 짝`: understood from the meanings (손을 잡다, 노래를 부르다, 전화를 걸다)
   - `잘못 읽음`: not a real pair (the analyzer misread a word)
   Nouns that are not nouns (하, 되, 많은, 내 …) are `잘못 읽음`.
7. **Self-check** before writing: every sense tagged; `keep` ≤ 6, first is 핵심; glosses follow
   step 5; nothing invented without a lyric line; no grammar note kept; compare with
   `card_now` — if your list is worse for a learner than the card now, fix it.

## Output

Write a JSON file (the path you are given) holding a list, one object per word, same order:

```json
[
  {
    "lemma": "걸다",
    "tags": {"h1.1": "핵심", "h1.2": "흔함", "h1.3": "드묾"},
    "new": [{"key": "new1", "pos": "v", "gloss": "...", "evidence": "<exact line from lines>"}],
    "keep": ["h1.1", "h1.14", "h1.12"],
    "gloss": {"h1.1": "hang", "h1.14": "call", "h1.12": "risk"},
    "pairs": {"전화 (o)": "일반 짝", "말 (o)": "숙어 짝: talk to", "하 (o)": "잘못 읽음"},
    "note": ""
  }
]
```

`new` is usually `[]`. `keep` holds sense ids or new keys. `note` is optional and short. Write only
the file — valid JSON, no comments. Then run the checker you are given and fix every error it
reports until it prints OK. Reply with one line: the number of words done.
