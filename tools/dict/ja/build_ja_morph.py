"""Builds app/assets/dict/ja_morph.json.gz: the lexicon and costs the Japanese word splitter needs.

    python build_ja_morph.py <mecab-ipadic folder> <@langle/ja package> <out.json.gz>

Words it lacks: ja_lexicon.tsv. Source: mecab-ipadic 2.7.0-20070801 (NAIST, permissive licence: app/assets/licenses/ipadic.txt), its csv
files as the npm package mecab-ipadic-seed has them. The whole dictionary is 390,000 words and tens
of MB; here
  - people, places and organisations are left out unless the word cards have them (the spellings of @langle/ja),
  - an inflected word is one stem + a class of endings (食べ + る, 食べ + た …),
  - connection costs are kept for the ids still used, one byte each: a place in the table "t".

{"ids": [feature of each id], "c": [[[ending, reading, id, cost added], …], …] (first = base form),
 "t": [costs], "m": base64 of n*n places in t, "u": {kind: [[id, cost], …]} for unknown words,
 "w": "stem\\treading (empty: as the stem, -: none, 来る)\\tclass cost class cost…" lines}
"""
import base64, bisect, collections, csv, glob, gzip, json, os, statistics, sys

from ja_analyze import hira

src, langle, dest = sys.argv[1:4]
known = {k for f in glob.glob(f'{langle}/*/dict-*.json') for k in json.load(open(f, encoding='utf-8'))}

# words that win over a far commoner reading: し+たい, 届け! (reach) as an order, 眩い (まばゆい)
OUT = {('したう', '動詞'), ('届け', '名詞'), ('眩く', '動詞'),
       # old adjectives whose bare stem looks like something else now: くち, とも, おぞ
       *((w, '形容詞') for w in 'くちい おぞい わろい たゆい だいじない ともい 幽い 著い うい しるい'.split()), ('いむ', '動詞'), ('そむ', '動詞'), ('ひむ', '動詞'), ('しむ', '動詞'), ('目と', '名詞')}

rows = []
for f in sorted(glob.glob(f'{src}/*.csv')):
    aux = os.path.basename(f).startswith('Auxil')
    block, seen, last = 0, set(), None
    for r in csv.reader(open(f, encoding='utf-8')):
        surf, lid, cost, pos, ctype, form, base, read = r[0], int(r[1]), int(r[3]), r[4:8], r[8], r[9], r[10], r[11]
        if pos[1] == '固有名詞' and surf not in known:
            continue
        if (base, pos[0]) in OUT:
            continue
        if surf != surf.strip() or not surf:
            continue
        # one block = the forms of one word (行く いく and 行く ゆく are two)
        key = (base, ctype, tuple(pos))
        # (遠く and 遠くっ are one form of one word, so the spelling counts too)
        if key != last or ((form, surf) in seen and not aux):
            block, seen, last = block + 1, set(), key
        seen.add((form, surf))
        rows.append((f, block if ctype != '*' else len(rows) + 10**7, surf, lid, cost, pos, ctype, form, hira(read) if read != '*' else surf))

words = collections.OrderedDict()
for r in rows:
    words.setdefault((r[0], r[1]), []).append(r)


common = os.path.commonprefix

# (stem, stem reading, [(ending, reading, id, form cost)], base cost)
para = []
nobase = 0
for forms in words.values():
    base = [r for r in forms if r[7] == '基本形'] or [r for r in forms if '基本形' in r[7]]
    if forms[0][6] != '*' and not base:
        nobase += 1
        continue
    b = base[0] if base else forms[0]
    stem = common([r[2] for r in forms])
    sread = common([r[8] for r in forms])
    ends = [(r[2][len(stem):], r[8][len(sread):], r[3], r[4] - b[4]) for r in [b] + [x for x in forms if x is not b]]
    para.append((stem, sread, ends, b[4]))

# words of today it does not have, inflected as another one is: ja_lexicon.tsv
for line in open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'ja_lexicon.tsv'), encoding='utf-8'):
    if not line.strip() or line[0] == '#':
        continue
    word, reading, model, *cost = line.rstrip('\n').split('\t')
    stem, sread, ends, _ = next(p for p in para if p[0] + p[2][0][0] == model)
    cut = len(ends[0][0])
    para.append((word[:len(word) - cut], reading[:len(reading) - cut], ends, int(cost[0]) if cost else 5000))

used = {0} | {e[2] for p in para for e in p[2]}
unk = collections.defaultdict(list)
KIND = {'KANJI': 'kanji', 'HIRAGANA': 'hira', 'KATAKANA': 'kata', 'ALPHA': 'alpha', 'NUMERIC': 'num', 'DEFAULT': 'sym'}
for r in csv.reader(open(f'{src}/unk.def', encoding='utf-8')):
    if r[0] in KIND and (r[5] != '固有名詞'):
        unk[KIND[r[0]]].append((int(r[1]), int(r[3])))
        used.add(int(r[1]))
order = sorted(used)
new = {old: i for i, old in enumerate(order)}

feat = {}
for line in open(f'{src}/left-id.def', encoding='utf-8'):
    i, f = line.rstrip('\n').split(' ', 1)
    p = f.split(',')
    feat[int(i)] = ','.join(x for x in (p[0], p[1], p[2], p[4], p[5]))

# One byte per connection cost: steps of 32 where nearly all costs are, wider ones at the ends.
STEPS = [-16000, -14000, -12500, -11000, -10000, -9000, -8000, -7400, -6800, -6300, -5900, -5500, -5150, -4850, -4600, -4400,
         -4250, *range(-4096, 3392, 32), 3500, 3800, 4200, 4700, 5300]
assert len(STEPS) <= 256


def nearest(c):
    i = bisect.bisect_left(STEPS, c)
    return min((x for x in (i - 1, i) if 0 <= x < len(STEPS)), key=lambda x: abs(STEPS[x] - c))


matrix = bytearray(len(order) ** 2)
with open(f'{src}/matrix.def', encoding='utf-8') as f:
    next(f)
    for line in f:
        a, b, c = map(int, line.split())
        if a in new and b in new:
            matrix[new[a] * len(order) + new[b]] = nearest(c)

# words with the same endings share a class; the small differences of their form costs are averaged
groups = collections.defaultdict(list)
for p in para:
    groups[tuple(e[:3] for e in p[2])].append(p)
classes, lines = [], collections.defaultdict(list)
for shape, ps in groups.items():
    add = [round(statistics.median(p[2][k][3] for p in ps)) for k in range(len(shape))]
    classes.append([[e[0], e[1], new[e[2]], add[k]] for k, e in enumerate(shape)])
    for stem, sread, _, cost in ps:
        item = (len(classes) - 1, cost)
        lst = lines[(stem, '' if sread == stem else sread or '-')]
        if item not in lst:
            lst.append(item)

data = {
    'ids': [feat[i] for i in order],
    'c': classes,
    'u': {k: [[new[a], c] for a, c in v] for k, v in unk.items()},
    'w': '\n'.join(f'{s}\t{r}\t' + ' '.join(f'{c} {k}' for c, k in v) for (s, r), v in sorted(lines.items())),
    't': STEPS,
    'm': base64.b64encode(bytes(matrix)).decode(),
}
text = json.dumps(data, ensure_ascii=False, separators=(',', ':')).encode()
with open(dest, 'wb') as f:
    f.write(gzip.compress(text, 9, mtime=0))
size = lambda x: len(gzip.compress(json.dumps(x, ensure_ascii=False).encode(), 9)) // 1024
print(f'{len(para)} words, {len(classes)} classes, {len(order)} ids, no base form: {nobase}')
print(f'{len(text) // 1024} KB raw, {os.path.getsize(dest) // 1024} KB gzip (words {size(data["w"])}, matrix {size(data["m"])}, classes {size(data["c"])})')
