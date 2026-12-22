# Review Korean idiom cards for a lyrics-learning app

Learners tap a word in a K-pop lyric and see a card. When the word is part of an idiom
(기대를 걸다, 맘에 들다), the idiom gets its own card from any of its words: the written form, 1-3
short English meanings, and a level. Your job: decide which candidates are real idioms worth a
card, and write that card.

Read the batch file given to you. It is a JSON list; each item is one candidate with:
- `idiom`: the candidate's written form (key; copy it exactly)
- `sources`: where it came from: `app` (the app has it now, meanings in `app_now`), `krdict`
  (the Korean learners' dictionary lists it, `krdict.en` and `krdict.meaning_ko`), `pair` (a word
  review judged this noun-verb pair an idiom; its English in `word_review`)
- `lyric_lines`: how many lyric lines hold its words (found roughly: some are false hits),
  `lines`: up to 6 of them

## Steps, for every item

1. **Verdict** — exactly one:
   - `숙어`: a real idiom: its meaning is not understood from its words' basic meanings
     (기대를 걸다 = put hope in, 맘에 들다 = like, 잠이 들다 = fall asleep, 정신을 차리다 = come to
     one's senses). Fixed expressions learners need as one unit (말도 안 되다) count too.
   - `일반 짝`: understood from the words (손을 잡다, 노래를 부르다, 사랑을 속삭이다).
   - `문법`: a grammar pattern, not an idiom (수 있다 "can", 줄 알다, 거 같다, 적 없다, -ㄹ 수 없다).
     Those belong to grammar notes, not idiom cards.
   - `같은 숙어`: the same idiom as another candidate written differently (수가 없다 / 수 없다,
     맘에 들다 / 마음에 들다). Put the main form's `idiom` key in `same_as` (it may be in another batch;
     then write the form you expect). Fill the card fields only on the main form.
   - `잘못 읽음`: not a real expression (the analyzer misread a word).
2. **Use in lyrics**: `used`: `yes` if at least one of `lines` uses it as the idiom, `no` if none
   does (all false hits or literal uses), `none` if `lines` is empty.
3. For `숙어` only, write the card:
   - `written`: the form a learner sees, dictionary style, with the usual particle
     (기대를 걸다, 마음에 들다, 말도 안 되다). Hangul and spaces only, no brackets.
   - `meanings`: 1-3 English meanings, plain words a learner understands at once, most common
     first, 1-5 words each. No "or", no brackets, no slash, no semicolon, no Korean, no repeats.
     Compare with `app_now`, `krdict.en` and `word_review`; keep what is good, fix what is not
     (krdict English is often word-for-word: "recover one's consciousness" → "come to one's senses").
   - `level`: `초급` (beginners meet it in the first months: 마음에 들다, 잠이 들다),
     `중급`, or `고급` (rare, literary, or hard).
4. `note`: optional, short (e.g. "lines are literal uses", "keep only with 을/를").

## Output

Write a JSON file (the path you are given) holding a list, one object per item, same order:

```json
[
  {"idiom": "기대를 걸다", "verdict": "숙어", "used": "yes", "written": "기대를 걸다",
   "meanings": ["put hope in"], "level": "중급", "note": ""},
  {"idiom": "수 있다", "verdict": "문법", "used": "yes", "note": "can: grammar"},
  {"idiom": "수가 없다", "verdict": "같은 숙어", "same_as": "수 없다", "used": "yes"}
]
```

Write only the file — valid JSON, no comments. Then run the checker you are given and fix every
error it reports until it prints OK. Reply with one line: items done and how many `숙어`.
