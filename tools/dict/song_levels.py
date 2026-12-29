"""Levels 1 (easy) to 30 for the Japanese and Spanish word cards (build_ja_dict.py, build_es_dict.py; QA #129).

  - Words songs use (in SUNG songs or more of the 22,000 checked): ordered by how many songs have them and how common they
    are elsewhere, the same number on each of the 30 levels.
  - Words songs hardly use: by how common they are, spread evenly over the levels RARE to 30 only.
  - Phrases on their own, the same number on each level: by how many songs have them and how hard their words are.

The counts are of songs per word (song_counts.tsv: no lyrics), made by lyrics_check.py counts.
"""
SUNG, RARE, TOP = 3, 21, 30


def counts(path):
    """{kind: {word: songs}}; kind w (word) or p (phrase)."""
    out = {'w': {}, 'p': {}}
    for l in open(path, encoding='utf-8'):
        if l[0] != '#':
            k, w, n = l.rstrip('\n').split('\t')
            out[k][w] = int(n)
    return out


def ranks(words, key):
    """word -> place from 1; words with the same key share the middle place."""
    order, out, i = sorted(words, key=key), {}, 0
    while i < len(order):
        j = i
        while j < len(order) and key(order[j]) == key(order[i]):
            j += 1
        for w in order[i:j]:
            out[w] = (i + j + 1) / 2
        i = j
    return out


def even(order, low, high):
    n = max(1, len(order))
    return {w: low + i * (high - low + 1) // n for i, w in enumerate(order)}


def of_words(words, songs, place, weight=.6):
    """[place]: how common a word is elsewhere, 0 the commonest."""
    sung = [w for w in words if songs.get(w, 0) >= SUNG]
    a, b = ranks(sung, lambda w: -songs[w]), ranks(sung, place)
    out = even(sorted(sung, key=lambda w: (a[w] ** weight * b[w] ** (1 - weight), w)), 1, TOP)
    rest = sorted((w for w in words if w not in out), key=lambda w: (place(w), -songs.get(w, 0), w))
    out.update(even(rest, RARE, TOP))
    return out


def of_phrases(phrases, songs, hard):
    """[hard]: how hard its words or the phrase itself are, any scale."""
    a, b = ranks(phrases, lambda w: -songs.get(w, 0)), ranks(phrases, hard)
    return even(sorted(phrases, key=lambda w: (a[w] + b[w], w)), 1, TOP)
