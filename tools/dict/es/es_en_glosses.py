"""Makes card meanings out of the Wiktionary glosses in @langle/es-en: short, at most three, verbs with
one "to" (to throw, toss, cast (to release an object …) -> to throw, toss). See build_es_en_dict.py."""
import re

POS = {'noun': 'n', 'verb': 'v', 'reflexive': 'v', 'adjective': 'a', 'adverb': 'd', 'pronoun': 'pn', 'preposition': 'p',
       'conjunction': 'c', 'determiner': 'dt', 'numeral': 'nu', 'interjection': 'i', 'proper noun': 'np', 'particle': 'p', 'article': 'dt'}
# notes about a word, not a meaning of it
NOTE = re.compile(r'\b(alternative|obsolete|archaic|dated|nonstandard|misspelling|pronunciation|abbreviation|initialism|acronym|contraction|clipping|ellipsis|'
                  r'diminutive|augmentative|superlative|equivalent|synonym|plural|feminine|masculine|dative|accusative|form|spelling|apocopic|participle|short) (form |spelling )?(of|for|used)\b'
                  r'|^(used|indicates|expresses|introduces|expressing|indicating|the name of|a surname|a male|a female|only used)\b|[=+]|\.\.\.|…|:', re.I)


def bare(s):
    """Without the notes in parentheses, however deep."""
    for _ in range(4):
        s = re.sub(r'\s*\([^()]*\)', '', s)
    return s if '(' not in s and ')' not in s else ''


def pieces(gloss, verb):
    """The gloss's near-synonyms, each a few words, or nothing for a definition."""
    out, gloss = [], gloss.replace('’', "'")
    for part in bare(re.sub(r'\[[^\]]*\]', '', gloss)).split(';'):
        if NOTE.search(part):
            continue
        for x in part.split(','):
            x = re.sub(r'\s+', ' ', x).strip(' .!¡“”"')
            x = re.sub(r'^(or|and|also|especially|usually|i\.e\.|e\.g\.) ', '', x)
            if verb:
                x = re.sub(r'^to ', '', x)
            elif re.match(r'(an?|the) \S+$', x):
                x = x.split(' ', 1)[1]
            if x and x not in out:
                out.append(x)
    return out


def meanings(raw, order, phrase=False):
    """([meanings], clean): the entry's meanings, those of the parts of speech in [order] first. Not clean:
    there was more to it than short words, so somebody has to look."""
    groups, clean, seen = [], True, set()
    for n, (pos, gloss, *_) in enumerate(raw):
        p = POS.get(pos, '')
        ps = pieces(gloss, p == 'v')
        good = [x for x in ps if len(x) <= (48 if phrase else 32) and x.count(' ') <= (8 if phrase else 4)]
        if not good or len(good) < len(ps):
            clean = clean and n > 1
        good = [x for x in good if x.lower() not in seen][:2]
        if not good:
            continue
        seen.update(x.lower() for x in good)
        groups.append((order.index(p) if p in order else 9, n, ('to ' if p == 'v' else '') + ', '.join(good)))
    groups.sort()
    return [g[2] for g in groups if g[0] < 9 or groups[0][0] == 9][:3], clean and bool(groups)
