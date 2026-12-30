"""How each ending and particle is put on a word, with examples made by rule: 받다 -> 받아, 오다 -> 와.

A card of cards.txt says how in its `join` column: type:ending@words^before. The types:
  a   -아/어      a:서 -> 받아서, 먹어서, 말해서        at  -았/었
  eu  -(으)       eu:면 -> 가면, 먹으면                n l m b   -ㄴ/은, -ㄹ/을, -ㅁ/음, -ㅂ/습
  s   as it is    s:고 -> 가고, 먹고
  nd  plain form  nd:다고 -> 간다고, 먹는다고, 예쁘다고   nx  -는/-ㄴ/인    nx:데 -> 가는데, 예쁜데, 봄인데
  na  -나/-ㄴ가    gu  -는구나/-구나
  p   a particle  p:은/는 (after a consonant / a vowel), p:도
  x   written out x:from>to,from>to                   y   the same, at the end of any phrase
The words are the examples; left out, the ones of WORDS. A word not ending in 다 is a noun.
"""
import re

L, V, T = 'ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ', 'ㅏㅐㅑㅒㅓㅔㅕㅖㅗㅘㅙㅚㅛㅜㅝㅞㅟㅠㅡㅢㅣ', ['', *'ㄱㄲㄳㄴㄵㄶㄷㄹㄺㄻㄼㄽㄾㄿㅀㅁㅂㅄㅅㅆㅇㅈㅊㅋㅌㅍㅎ']
IRREGULAR = {'듣다', '걷다', '묻다', '짓다', '낫다', '줍다', '돕다', '춥다', '눕다', '아름답다', '어둡다', '하얗다', '부르다', '빠르다', '흐르다', '조르다', '모르다', '고르다'}
ADJECTIVES = {'예쁘다', '작다', '춥다', '멀다', '하얗다', '조용하다', '슬프다', '비싸다', '흐리다', '젊다', '편하다', '어리다'}
WORDS = {
    'a': '받다,먹다,말하다,가다,오다,마시다,쓰다,듣다,부르다', 'at': '받다,먹다,말하다,가다,오다,마시다,쓰다,듣다,부르다',
    'eu': '가다,살다,먹다,듣다,돕다', 'n': '가다,살다,먹다,듣다,돕다', 'l': '가다,살다,먹다,듣다,돕다', 'm': '가다,살다,먹다,듣다,돕다',
    'b': '가다,살다,먹다', 's': '가다,먹다', 'nd': '가다,살다,먹다,예쁘다,작다', 'nx': '가다,살다,먹다,예쁘다,작다,봄',
    'na': '가다,먹다,예쁘다,작다,봄', 'gu': '가다,먹다,예쁘다,봄', 'p': '밤,노래',
}


def split(c):
    n = ord(c) - 0xAC00
    return L[n // 588], V[n // 28 % 21], T[n % 28]


def join(l, v, t=''):
    return chr(0xAC00 + (L.index(l) * 21 + V.index(v)) * 28 + T.index(t))


def final(s, t):
    """가 + ㄴ -> 간"""
    l, v, _ = split(s[-1])
    return s[:-1] + join(l, v, t)


def with_a(word):
    """The stem with 아/어 on it, and what happened: 어긋나다 -> 어긋나, merged."""
    s = word[:-1]
    l, v, t = split(s[-1])
    bright = v in 'ㅏㅑㅗ'
    if s[-1] == '하' :
        return s[:-1] + '해', 'ha'
    if word in IRREGULAR:
        if t == 'ㄷ':
            return final(s, 'ㄹ') + ('아' if bright else '어'), 'special'
        if t == 'ㅂ':
            return final(s, '') + ('와' if word == '돕다' else '워'), 'special'
        if t == 'ㅅ':
            return final(s, '') + ('아' if bright else '어'), 'special'
        if t == 'ㅎ':
            return s[:-1] + join(l, 'ㅒ' if v == 'ㅑ' else 'ㅐ'), 'special'
        if s[-1] == '르':
            return final(s[:-1], 'ㄹ') + ('라' if split(s[-2])[1] in 'ㅏㅑㅗ' else '러'), 'special'
    if t:
        return s + ('아' if bright else '어'), 'bright' if bright else 'dark'
    if v in 'ㅏㅓㅕㅐㅔ':
        return s, 'merged'
    if v in 'ㅗㅜㅣㅚ' and word != '피다':
        return s[:-1] + join(l, dict(zip('ㅗㅜㅣㅚ', 'ㅘㅝㅕㅙ'))[v]), 'joined'
    if v == 'ㅡ':
        return s[:-1] + join(l, 'ㅏ' if len(s) > 1 and split(s[-2])[1] in 'ㅏㅑㅗ' else 'ㅓ'), 'special'
    return s + '어', 'dark'


def with_eu(word, rest):
    s = word[:-1]
    t = split(s[-1])[2]
    if not t:
        return s + rest, 'vowel'
    if t == 'ㄹ':
        return (final(s, '') if split(rest[0])[0] in 'ㄴㅅㅂ' else s) + rest, 'l'
    if word in IRREGULAR:
        return {'ㄷ': lambda: final(s, 'ㄹ') + '으' + rest, 'ㅂ': lambda: final(s, '') + '우' + rest, 'ㅅ': lambda: final(s, '') + '으' + rest,
                'ㅎ': lambda: final(s, '') + rest}[t](), 'special'
    return s + '으' + rest, 'consonant'


def with_final(word, j, rest):
    """-ㄴ/은, -ㄹ/을, -ㅁ/음, -ㅂ/습"""
    s = word[:-1]
    t = split(s[-1])[2]
    full = {'ㄴ': '은', 'ㄹ': '을', 'ㅁ': '음', 'ㅂ': '습'}[j]
    if not t:
        return final(s, j) + rest, 'vowel'
    if t == 'ㄹ':
        return final(s, 'ㄻ' if j == 'ㅁ' else j) + rest, 'l'
    if word in IRREGULAR and j != 'ㅂ':
        return {'ㄷ': lambda: final(s, 'ㄹ') + full, 'ㅂ': lambda: final(s, '') + join('ㅇ', 'ㅜ', j), 'ㅅ': lambda: final(s, '') + full,
                'ㅎ': lambda: final(s, j)}[t]() + rest, 'special'
    return s + full + rest, 'consonant'


def plain(word, rest):
    s = word[:-1]
    if split(s[-1])[2] == 'ㄹ' and split(rest[0])[0] in 'ㄴㅅㅂ':
        return final(s, '') + rest, 'l_drop'
    return s + rest, 'any'


def form(kind, rest, word):
    noun, adj = not word.endswith('다'), word in ADJECTIVES
    if kind in ('a', 'at'):
        s, k = with_a(word)
        return (final(s, 'ㅆ') if kind == 'at' else s) + rest, k
    if kind == 'bs':  # 갑시다, 먹읍시다
        s, k = with_eu(word, '')
        return final(s, 'ㅂ') + rest, k
    if kind == 'eu':
        return with_eu(word, rest)
    if kind in 'nlmb':
        return with_final(word, {'n': 'ㄴ', 'l': 'ㄹ', 'm': 'ㅁ', 'b': 'ㅂ'}[kind], rest)
    if kind == 's':
        return plain(word, rest)
    if kind == 'nd':
        if adj:
            return word[:-1] + rest, 'adjective'
        s = word[:-1]
        return (final(s, 'ㄴ') if split(s[-1])[2] in ('', 'ㄹ') else s + '는') + rest, 'verb'
    if kind == 'gu':
        return (word + '이구' if noun else word[:-1] + '구' if adj else plain(word, '는구')[0]) + rest, 'noun' if noun else 'adjective' if adj else 'verb'
    if kind in ('nx', 'na'):
        if noun:
            return word + ('인가' if kind == 'na' else '인') + rest, 'noun'
        if adj:
            return with_final(word, 'ㄴ', ('가' if kind == 'na' else '') + rest)[0], 'adjective'
        return plain(word, ('나' if kind == 'na' else '는') + rest)[0], 'verb'
    if kind == 'p':
        if '/' not in rest:
            return word + rest, 'any_noun'
        after_consonant, after_vowel = rest.split('/')
        t = split(word[-1])[2]
        if t == 'ㄹ' and after_consonant.startswith('으로'):
            return word + after_vowel, 'l'
        return word + (after_consonant if t else after_vowel), 'noun_consonant' if t else 'noun_vowel'
    raise ValueError(kind)


def forms(spec, labels):
    """The rows of a card: [when, examples], [['ㅏ, ㅗ: add 아', '받다 → 받아'], ...]."""
    kind, rest = spec.split(':', 1)
    if kind in 'xy':
        return [[labels['set' if kind == 'x' else 'end'], ' · '.join(p.replace('>', ' → ') for p in rest.split(','))]]
    if kind == 'w':
        return [[labels['front'], ' · '.join(p.replace('>', ' → ') for p in rest.split(','))]]
    rest, _, before = rest.partition('^')
    rest, _, words = rest.partition('@')
    rows = {}
    for w in (words or WORDS[kind]).split(','):
        made, group = form(kind, rest, w)
        rows.setdefault(group, []).append(f'{w} → {before}{made}')
    # 았/었 has labels of its own
    return [[labels.get(f'{kind}_{g}', labels.get(g)), ' · '.join(v)] for g, v in rows.items()]


def read_glosses(path):
    """glosses.txt: {'v': {'가다': [go, …]}, 'a': …, 'n': …, 'c': {'since_so': [verb, adjective, noun, {word: gloss}]}}"""
    out = {'v': {}, 'a': {}, 'n': {}, 'c': {}}
    for line in open(path, encoding='utf-8'):
        if line.strip() and line[0] != '#':
            kind, key, *rest = line.rstrip('\n').split('|')
            assert key not in out[kind], key
            if kind == 'c':
                own = rest.pop() if rest and re.search('[가-힣][^|]*=', rest[-1]) else ''
                rest = [*(rest + [''] * 3)[:3], dict(x.split('=', 1) for x in own.split(';') if x)]
            out[kind][key] = rest
    return out


def meanings(card, examples, g):
    """What each of "가다 → 가니까 · 먹다 → 먹으니까" means: ["go → because I go", …]."""
    out = []
    verb, adj, noun, own = g['c'][card]
    for word in (e.split(' → ')[0] for e in examples.split(' · ')):
        kind = next(k for k in 'van' if word in g[k])
        w = g[kind][word]
        places = dict(zip({'v': ('v', 's', 'd', 'n', 'g'), 'a': ('a',), 'n': ('w', 'the', 'an')}[kind], w))
        said = own.get(word) or {'v': verb, 'a': adj, 'n': noun}[kind].format(**places)
        assert said, (card, word)
        out.append(f'{w[0]} → {said}')
    return out
