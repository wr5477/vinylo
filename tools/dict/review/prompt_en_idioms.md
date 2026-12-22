# Review English idiom cards for a lyrics-learning app

Korean learners of English tap a word in a pop lyric and see a card. When the word is part of an
idiom or phrasal verb (give up, let go, make it), the idiom gets its own card from any of its words:
the written form, 1-3 short Korean meanings, and a level. The app finds an idiom by its words in a
line, so a literal use ("look up at the sky" is not 찾아보다) would show the wrong card; words
listed in `x` stop the card when they come right after the idiom.

Read the batch file given to you. It is a JSON list; each item is one candidate with:
- `idiom`: the candidate (key; copy it exactly)
- `app_now`: what the app has now, or null: `m` Korean meanings, `h` written form when it differs
  (let someone go), `x` words after which it is not the idiom
- `judged`: an earlier quick judgment, or null: `keep`, `literal` (how often uses are literal),
  `ko` meanings, `songs` (how many songs hold it), `pos`
- `lyric_lines`: lines where its words meet (found roughly), `lines`: up to 8 of them,
  `next_words`: the words that follow it most often in those lines

## Steps, for every item

1. **Verdict** — exactly one:
   - `숙어`: an idiom or phrasal verb whose meaning is not just its words (give up = 포기하다,
     make it = 해내다, let go = 놓아주다), or a fixed expression learners need as one unit
     (you know = 있잖아). Worth a card.
   - `일반`: understood from its words (i know, look at, go home), or a grammar frame
     (i can't, have to → keep `have to` only if learners need it as a unit: then `숙어`).
   - `잘못`: not an expression (a chance word sequence).
2. **Use in lyrics**: `used`: `yes` if at least one of `lines` uses it as the idiom, `no` if none
   does, `none` if `lines` is empty.
3. For `숙어` only, write the card:
   - `written`: the form a learner sees (give up, let someone go, make it). English only.
   - `meanings`: 1-3 Korean meanings, plain and short (1-4 words; verbs end in -다), most common in
     lyrics first. No "또는", no brackets, no slash, no semicolon, no comma, no English letters,
     no repeats. Compare with `app_now.m` and `judged.ko`; keep what is good, fix what is not.
   - `x`: words that, right after the idiom, show a literal use the card must not catch (look up
     → "at"; go down → "the", "to"). Use `next_words` and `lines` to decide. Lowercase single
     words; `[]` when none is needed. Keep `app_now.x` words unless they are wrong.
   - `level`: `초급` (beginners meet it early: give up, come back), `중급`, or `고급`.
4. `note`: optional, short (e.g. "most lines are literal").

## Output

Write a JSON file (the path you are given) holding a list, one object per item, same order:

```json
[
  {"idiom": "look up", "verdict": "숙어", "used": "yes", "written": "look up",
   "meanings": ["찾아보다", "올려다보다"], "x": ["at", "to"], "level": "중급", "note": ""},
  {"idiom": "i know", "verdict": "일반", "used": "yes", "note": ""}
]
```

Write only the file — valid JSON, no comments. Then run the checker you are given and fix every
error it reports until it prints OK. Reply with one line: items done and how many `숙어`.
