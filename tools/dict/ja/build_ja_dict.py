"""Builds the Japanese → Korean word cards: app/assets/dict/ja_ko.json.gz and ja_levels.json.gz.

    python build_ja_dict.py <@langle/ja-ko package> <@langle/ja package> <ja_morph.json.gz> <out folder>

Sources (npm packages, CC BY-SA 4.0): @langle/ja-ko has the Korean meanings (Wiktionary, and AI where it has none; the
number after an entry's senses tells which), @langle/ja the readings, parts of speech, spellings and frequency order (JMdict).
Over them, in this order: ja_added.tsv (words song lyrics use that the package lacked, 2026-12-27), ja_reviewed.tsv (all words checked by AI, 2026-12-23), ja_fixes.tsv (common and grammar words,
by AI), ja_idioms.tsv (phrases of JMdict, Korean by AI), ja_lyrics.tsv (what 9,000 songs showed missing or wrong, by AI, 2026-12-29).

ja_ko.json.gz: {"e": {word: [reading or "", part of speech, "meaning/meaning", kinds, 1 if AI wrote it]},
  "s": {other spelling or reading: "word word"}, "i": [[phrase, reading, 숙어 or 표현, "meaning/meaning", tokens], …]}
kinds: letters of what the word can be (n v a d p o), to choose between words written the same.
A phrase's tokens are the splitter's words as written, the last one in its base form, or with = as written: "気 に なる", "で =なきゃ".
ja_levels.json.gz: {word: level}: see tools/dict/song_levels.py; song_counts.tsv is made by lyrics_check.py.
"""
import collections, glob, gzip, json, os, re, sys

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import ja_analyze
import song_levels
from meanings import POS, clean

jako, ja, morph, out = sys.argv[1:5]
here = os.path.dirname(os.path.abspath(__file__))
load = lambda p: json.load(open(p, encoding='utf-8'))


def merged(pattern):
    d = {}
    for f in sorted(glob.glob(pattern)):
        d.update(load(f))
    return d


def rows(name):
    for line in open(f'{here}/{name}', encoding='utf-8'):
        if line.strip() and not line.startswith('# '):
            yield line.rstrip('\n').split('\t')


korean, entries, spell = merged(f'{jako}/dict-*.json'), merged(f'{ja}/entries/dict-*.json'), merged(f'{ja}/spellings/dict-*.json')
freq = load(f'{ja}/freq.json')
rank = {}
for i, w in enumerate(freq):
    rank.setdefault(w, i)
m = ja_analyze.load(morph)

KIND = [('v', re.compile(r'^v(?!s$)|^vs-')), ('a', re.compile(r'^adj-(i|ix|na)')), ('d', re.compile(r'^adv|^int|^conj|^adj-pn')),
        ('p', re.compile(r'^prt|^aux|^cop')), ('n', re.compile(r'^n(?!-pref)|^pn|^num|^ctr|^suf|^pref|^vs$|^adj-no'))]
OF_POS = {'n': 'n', 'pn': 'n', 'nu': 'n', '접두사': 'n', '접미사': 'n', 'v': 'v', 'adj': 'a', 'adv': 'd', 'int': 'd', 'det': 'd',
          '접속사': 'd', 'pt': 'p', '조동사': 'p', '표현': 'o', '숙어': 'o'}


def kinds(word, pos):
    got = {k for k, r in KIND for p in entries.get(word, [0, 0, 0, []])[3] if r.search(p)}
    got.add(OF_POS.get(pos, 'o'))
    return ''.join(k for k in 'nvadpo' if k in got)


e = {}
for w, (senses, source) in korean.items():
    if w in entries and (ms := clean(senses)):
        e[w] = [entries[w][2][0], POS[senses[0][0]], ms, 1 if source == 3 else 0]
own_reading = {}
for w, pos, meaning, reading, by_ai in rows('ja_added.tsv'):
    if w not in e:
        own_reading[w] = reading or (entries[w][2][0] if w in entries else w)
        e[w] = [own_reading[w], pos, meaning.split('/'), int(by_ai)]
dropped = set()
for w, pos, meaning, _ in rows('ja_reviewed.tsv'):
    if meaning == '-':
        e.pop(w, None)
        dropped.add(w)
    elif w in entries:
        old = e.get(w)
        e[w] = [entries[w][2][0], pos or (old[1] if old else 'n'), meaning.split('/'), 1]
for r in rows('ja_fixes.tsv'):
    w, pos, meaning = r[:3]
    reading = r[3] if len(r) > 3 else entries[w][2][0] if w in entries else w
    e[w] = [reading, pos or e[w][1], meaning.split('/'), 1]

# last, what checking 9,000 songs showed (2026-12-29): '-' takes a word out, '=' keeps the meaning and changes the reading only,
# 'x' is no other spelling of anything: しょ is a piece of しょうがない, not 書
off = set()
for w, pos, meaning, reading, *_ in (r + [''] * 4 for r in rows('ja_lyrics.tsv')):
    if meaning == 'x':
        off.add(w)
        continue
    if meaning == '-':
        e.pop(w, None)
        dropped.add(w)
        continue
    old = e.get(w)
    if meaning == '=':
        old[0] = reading
        continue
    reading = reading or (old[0] if old and old[0] != w else entries[w][2][0] if w in entries else w)
    e[w] = [reading, pos or (old[1] if old else 'n'), meaning.split('/'), 1]
    dropped.discard(w)

for w, v in e.items():
    v[2] = v[2][:3]
    if re.search('[㐀-鿿]', v[0]):   # an added word whose reading was left out
        v[0] = ''.join(t[4] if n == len(ts) - 1 else t[3] for ts in [m.tokens(re.sub('（.*', '', w))] for n, t in enumerate(ts)) or v[0]

bare = lambda w: re.sub('（.*', '', w)
# the usual word among those written the same: 振り | ふり
aliases = collections.defaultdict(list)
for s, ws in spell.items():
    for w in ws:
        if w in e and w not in aliases[s]:
            aliases[s].append(w)
for w, v in e.items():
    for s in (bare(w), ja_analyze.hira(v[0])):
        if s != w and w not in aliases[s]:
            aliases[s].append(w)

for s in off:
    aliases.pop(s, None)

# an added word comes after those that were there: あさがた stays 朝型
for ws in aliases.values():
    ws.sort(key=lambda w: w in own_reading)

# phrases: from the list, and entries of the word source that are phrases with a particle inside
idioms = {}
for w, reading, kind, meaning, *other in rows('ja_idioms.tsv'):
    idioms[w] = [reading, kind, meaning, (other[0].split() if other else [])]
for w in list(e):
    toks = m.tokens(bare(w))
    inside = any(t[5].startswith(('助詞', '助動詞')) for t in toks[1:-1] or [])
    if e[w][1] in ('표현', '숙어') and len(toks) > 1 or (inside and len(toks) > 2 and 'exp' in entries.get(w, [0, 0, 0, []])[3]):
        v = e.pop(w)
        idioms.setdefault(bare(w), [v[0], '표현' if v[1] == '표현' else '숙어', '/'.join(v[2]), [s for s in entries.get(w, [[]])[0]]])
ilist = []
for w, (reading, kind, meaning, other) in idioms.items():
    seqs = {}   # each way of writing it is a phrase of its own, so that the card shows the line's
    for form in [w, *other]:
        t = m.tokens(form)
        if len(t) < 2:
            continue
        # one that ends in an inflected form is only that form: といい is not という, でなきゃ not でない
        s = ' '.join([x[0] for x in t[:-1]] + [t[-1][2] if t[-1][0] == t[-1][2] else '=' + t[-1][0]])
        seqs.setdefault(form, s)
    for form, s in seqs.items():
        if form == w or form not in idioms:
            ilist.append([form, '' if reading == form else reading, kind, meaning, s])

# levels: song_levels.py
songs = song_levels.counts(f'{here}/song_counts.tsv')
place = {}
for w in e:
    of = [rank[x] for x in (w, bare(w)) if x in rank]
    # words the frequency list has under another spelling
    of = of or [rank[x] for x in spell.get(bare(w), []) if x in rank]
    place[bare(w)] = min(of + [place.get(bare(w), 10 ** 7)])
levels = song_levels.of_words(list(place), songs['w'], place.get)
GODAN = dict(zip('えけげせてねべめれ', 'うくぐすつぬぶむる'))
for w in e:   # 会える: as 会う; キミ, ココロ: as 君, 心
    base = w[:-2] + GODAN.get(w[-2], '?') if e[w][1] == 'v' and len(w) > 2 else ''
    if base in e and base in levels and '할 수' in e[w][2][0]:
        levels[bare(w)] = levels[base]
    hira = ja_analyze.hira(w)
    if hira != w and not re.search('[ぁ-ん㐀-鿿]', w):
        same = [levels[bare(x)] for x in aliases.get(hira, []) + [hira] if x != w and bare(x) in levels and bare(x) in place and e.get(x) and set(e[x][2]) & set(e[w][2])]
        if same:
            levels[bare(w)] = min(same)


def word_level(t):
    return min([levels[bare(x)] for x in [t, *aliases.get(t, [])] if bare(x) in levels] or [0])


main = {}      # every way to write a phrase has the level of the phrase
for w, (_, _, _, other) in idioms.items():
    for form in [w, *other]:
        main.setdefault(form, w)
hard, sung = {}, collections.Counter()
for form, _, _, _, seq in ilist:
    w = main.get(form, form)
    of = sorted((word_level(t.lstrip('=')) for t in seq.split(' ')), reverse=True)
    h = of[0] + .5 * sum(of[1:3]) + .2 * len(of)
    hard[w] = min(h, hard.get(w, 99))
    sung[w] += songs['p'].get(form, 0)
phrase_levels = song_levels.of_phrases(list(hard), sung, hard.get)
for form, *_ in ilist:
    levels[form] = phrase_levels[main.get(form, form)]

data = {
    'e': {w: ['' if v[0] == w else v[0], v[1], '/'.join(v[2]), kinds(w, v[1]), v[3]] for w, v in sorted(e.items())},
    's': {s: ' '.join(left) for s, ws in sorted(aliases.items()) if (left := [w for w in ws if w in e]) and left != [s]},
    'i': ilist,
}
for name, x in (('ja_ko', data), ('ja_levels', levels)):
    raw = json.dumps(x, ensure_ascii=False, separators=(',', ':')).encode()
    with open(f'{out}/{name}.json.gz', 'wb') as f:
        f.write(gzip.compress(raw, 9, mtime=0))
    print(f'{name}: {len(raw) // 1024} KB raw, {os.path.getsize(f"{out}/{name}.json.gz") // 1024} KB gzip')
print(f'{len(e)} words ({sum(v[3] for v in e.values())} with meanings written or changed by AI), {len(data["s"])} spellings, {len(idioms)} phrases in {len(ilist)} spellings, {len(dropped)} dropped')
print([w for w in freq[:3000] if w in entries and w not in e][:60])
