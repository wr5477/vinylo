# Review of the rare words' Spanish meanings

Read PROMPT.md first: the rules for a meaning are there. Each line of the input is
`word ¦ part of speech ¦ Korean meanings on the Korean card ¦ Spanish meanings from Wiktionary, as built`.
Read every line and write an output line `word = meaning | meaning` ONLY when the Spanish must change:

- a wrong translation, or a sense so odd that the common one (see the Korean) is missing or comes later
- a definition or note instead of a translation, a wrong part of speech in the first place, English left in
- a word only used in one country, archaic or rare where a common neutral word exists
- a misspelling; near-duplicates (avergonzado, avergonzada → avergonzado); the feminine beside the masculine

Leave good lines alone (don't rewrite for style): expect to change about one in ten. Then run the checker with
`--some`, which accepts missing words, and fix until it prints OK.
