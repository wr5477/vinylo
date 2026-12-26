# Spanish meanings for English word cards (song lyrics)

Spanish speakers tap an English word in a pop lyric and see a small card with 1-3 short Spanish
meanings. You write those meanings for every line of an input file.

An input line: `word ¦ part of speech ¦ Korean meanings already on the Korean card ¦ Spanish candidates
from Wiktionary (may be wrong, badly ordered or missing) ¦ English gloss (sometimes)`.
The Korean meanings show which senses matter and their rough order: they were checked for lyrics. Use them
as a guide, not as a text to translate word for word; you know English and Spanish better than any of
the columns. If the Korean is plainly wrong, ignore it.

An output line, one for each input line, same order, the word copied exactly:

    give up = rendirse | dejar de hacer algo | abandonar
    capital = capital (ciudad) | capital (dinero)

Rules
1. 1-3 meanings, separated by ` | `. The sense most used in lyrics and everyday speech first. Fewer is
   better: a second or third meaning only when it is really another sense that people meet. Cover both
   the noun and the verb when both are common (love = amor | amar, querer; dance = bailar | baile).
2. Each meaning is a short translation, 1-4 words, not a definition. Two near-synonyms may share one
   meaning with a comma (querer, amar). A short hint in parentheses only to tell senses apart or for
   register: (jerga), (vulgar), (coloquial). At most 45 characters.
3. Verbs in the infinitive (reflexive when natural: rendirse). Nouns in the singular without article.
   Adjectives in the masculine singular. Never "(to) ...", never "pasado de ...", "plural de ...".
4. Neutral Spanish understood in all of Latin America and Spain: computadora, auto, celular, enojado,
   tomar/agarrar (never coger), papa, jugo; never vosotros forms, and no word of one country only
   unless there is no other (then say so: "(Méx.)").
5. When a noun's gender changes its meaning or is easily mistaken, show it with the article:
   "la orden (mandato)", "el orden". Otherwise no gender.
6. Slang, swear words and sung spellings get their real meaning, plainly, with the register:
   bitch = perra, zorra (vulgar) | ... ; shawty = nena, chica (jerga); gonna = ir a (hacer algo).
   Slurs: the meaning and "(ofensivo)".
7. Function words: the plain equivalents (the = el, la, los, las; with = con; would = haría (condicional)).
   A contraction: its Spanish (don't = no (hacer algo); i'm = soy, estoy).
8. Names of places, months, people etc.: the Spanish name (London = Londres, Monday = lunes). A given name or
   surname with no Spanish form stays as it is with what it is: "Jackson (apellido)". Brands: "Nike (marca)".
   Abbreviations: what they mean in Spanish (asap = lo antes posible).
9. Phrases (words with spaces): the idiomatic meaning, as one would say it in Spanish; `one's`/`someone`
   are placeholders. Not a word-for-word rendering.
10. Correct spelling with accents and ñ. No Korean, no English (unless Spanish speakers use the word itself:
    rock, jazz, show). No final full stop. If you don't know a rare word, translate the English gloss or the
    Korean; never leave a line out and never invent a sense.

Write only the output lines, no headers. Write them yourself: no scripts or services that translate. Then run
the checker you are given and fix what it reports until it prints OK. Read your lines once more before you
finish: a wrong meaning is worse than a short card.
