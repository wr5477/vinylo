# Review of the rare words' Spanish, taken from the Korean Learners' Dictionary (krdict)

Read PROMPT.md first: the rules for a meaning are there. Each input line is `word ¦ part of speech ¦ English meanings ¦
Spanish as built from krdict`, paired by place. Read every line and write an output line, whole and in PROMPT.md's
format, ONLY when the Spanish must change: a wrong sense or translation, stiff or unknown Spanish where a common word
exists, a definition instead of a word, a list of more than three synonyms, a misspelling, a wrong part of speech, a
capital in the middle of a sentence, a "?" left. Leave good lines alone. Expect to change one in five. Then run the
checker with `--some`, which accepts missing words, and fix until it prints OK.
