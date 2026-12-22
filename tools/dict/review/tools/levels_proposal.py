"""Step 6: level redesign PROPOSAL (no app change). Writes review/levels/.

Inputs (read only): app ko_levels/en_levels (old level; inside a learner band it is ordered by
subtitle frequency, so it stands in for "everyday frequency" - the subtitle/wordfreq sources are not
on this PC), review/ko_words.tsv + en_words.tsv (lyric counts), out/*_idioms (reviewed idioms).

New order: score = geometric mean of lyric rank and everyday rank (a word missing from lyrics gets
lyric rank = 3x its everyday rank). Levels = slices of that order that grow per level (geometric,
Lv1 = first 100 words ... cumulative ~20k at Lv29, the rest Lv30). Learner list bands work as a
CEILING on easiness loss only: an old NIKL-A / CEFR-A word never goes above Lv10, B never above Lv20
(so basic words stay basic even when rare in lyrics).
Idiom level = max(word levels) + 2, clamped into the reviewer band (초급 1-10, 중급 11-20, 고급 21-30).

    python -I -X utf8 tools/levels_proposal.py
"""
import collections, gzip, json, glob, math, os, re

A = 'D:/dev/swe_2026-2/app/assets/dict'
R = 'D:/dev/dict_sources/review'
OUT = f'{R}/levels'
os.makedirs(OUT, exist_ok=True)

N1, NTOP, TOPLV = 100, 20000, 29  # Lv1 slice size; cumulative size at Lv29


def cum_sizes():
    # slice sizes grow geometrically: Lv1 = N1 words, sum of Lv1..Lv29 = NTOP
    lo, hi = 1.0001, 2.0
    for _ in range(60):
        g = (lo + hi) / 2
        lo, hi = (g, hi) if N1 * (g ** TOPLV - 1) / (g - 1) < NTOP else (lo, g)
    cum, t = [], 0
    for l in range(TOPLV):
        t += N1 * g ** l
        cum.append(round(t))
    return cum


CUM = cum_sizes()


SPREAD_FROM = 25  # v3: words past the Lv24 slice are split evenly over Lv25-30 (was: all past Lv29 -> Lv30)


def level_of_pos(i, total):  # i = 0-based position in the learning order
    for l, c in enumerate(CUM[:SPREAD_FROM - 1], 1):
        if i < c:
            return l
    # Lv25-30: slices keep growing geometrically from the Lv24 slice size until the whole list is used
    start = CUM[SPREAD_FROM - 2]
    a = CUM[SPREAD_FROM - 2] - CUM[SPREAD_FROM - 3]
    k = 31 - SPREAD_FROM
    lo, hi = 1.0001, 4.0
    for _ in range(60):
        g = (lo + hi) / 2
        lo, hi = (g, hi) if a * g * (g ** k - 1) / (g - 1) < total - start else (lo, g)
    c = start
    for j in range(1, k):
        c += a * g ** j
        if i < c:
            return SPREAD_FROM + j - 1
    return 30


def lyric_counts(path):
    c = {}
    for row in list(open(path, encoding='utf-8'))[1:]:
        f = row.rstrip('\n').split('\t')
        if len(f) >= 3:
            c[f[1]] = int(f[2])
    return c


def review_discount(lang, lyr):
    """2nd review: words dropped as JUNK get no lyric weight; analyzer misreads keep 10%."""
    ov = json.load(open(f'{R}/report/overrides.json', encoding='utf-8')).get(f'{lang}_words', {})
    notes = {}
    p = f'{R}/report/{lang}_words_all.tsv'
    if os.path.exists(p):
        for row in list(open(p, encoding='utf-8'))[1:]:
            f = row.rstrip('\n').split('\t')
            notes[f[2]] = f[-1]
    out, n0, n1 = {}, 0, 0
    for w, n in lyr.items():
        if ov.get(w, {}).get('action') == 'drop_card':
            n0 += 1
            continue
        if re.search(r'misread|analy[sz]er|오분석', notes.get(w, ''), re.I):
            n, n1 = n // 10, n1 + 1
        out[w] = n
    print(lang, 'review discount: dropped', n0, 'misread', n1)
    return out


def redesign(old, lyr, band):
    # everyday rank from old level (ties broken by lyric count): position in sorted order
    daily = sorted(old, key=lambda w: (old[w], -lyr.get(w, 0), w))
    drank = {w: i + 1 for i, w in enumerate(daily)}
    lrank = {w: i + 1 for i, w in enumerate(sorted(lyr, key=lambda w: -lyr[w]))}
    def score(w):
        d = drank[w]
        l = lrank.get(w, 3 * d)
        return math.sqrt(d * l)
    order = sorted(old, key=lambda w: (score(w), w))
    new = {}
    for i, w in enumerate(order):
        floor, cap = band(old[w])
        new[w] = min(max(level_of_pos(i, len(order)), floor), cap)
    return new


def band_ko(o):  # old KO: 1-6 NIKL A, 7-12 B, 13-18 C, 19+ not on the list -> (floor, cap)
    return (1, 12) if o <= 6 else (5, 20) if o <= 12 else (9, 30) if o <= 18 else (13, 30)


def band_en(o):  # old EN: 1-5 A1, 6-10 A2, 11-15 B1, 16-20 B2, 21+ C1/C2 or unlisted
    return (1, 12) if o <= 5 else (3, 15) if o <= 10 else (6, 20) if o <= 15 else (9, 24) if o <= 20 else (13, 30)


def dist(lv):
    c = collections.Counter(lv.values())
    return [c[k] for k in range(1, 31)]


def tok_weighted(lv, lyr):
    c = collections.Counter()
    for w, n in lyr.items():
        if w in lv:
            c[lv[w]] += n
    t = sum(c.values()) or 1
    return [round(100 * c[k] / t, 1) for k in range(1, 31)]


KO_P = re.compile(r'(에서|으로|에게|한테|까지|부터|처럼|만큼|을|를|이|가|에|은|는|도|의|로|과|와|만)$')


def ko_idiom_words(s, lv):
    ws = []
    for t in s.replace('(', ' ').replace(')', ' ').split():
        for cand in (t, KO_P.sub('', t), t + '다'):
            if cand in lv:
                ws.append(cand)
                break
    return ws


def en_idiom_words(s, lv):
    return [t for t in re.findall(r"[a-z']+", s.lower()) if t in lv and t not in ("one's", 'someone', 'something', 'sb', 'sth')]


BAND = {'초급': (1, 10), '중급': (11, 20), '고급': (21, 30)}


def idioms(task, lv, splitter):
    ov = json.load(open(f'{R}/report/overrides.json', encoding='utf-8')).get(task, {})
    rows = []
    for f in sorted(glob.glob(f'{R}/out/{task}/batch_*.json')):
        for it in json.load(open(f, encoding='utf-8')):
            if it.get('verdict') != '숙어':
                continue
            name = it.get('written') or it['idiom']
            ws = splitter(name, lv)
            base = max((lv[w] for w in ws), default=10) + 2
            lo, hi = BAND.get(it.get('level'), (1, 30))
            rows.append((name, it.get('level', ''), ' '.join(f'{w}:{lv[w]}' for w in ws), min(max(base, lo), hi),
                         '/'.join(it.get('meanings', [])), it.get('used', ''), ov.get(name, {}).get('action', '')))
    return rows


def main():
    ko_old = json.load(gzip.open(f'{A}/ko_levels.json.gz', 'rt', encoding='utf-8'))
    en_old = json.load(gzip.open(f'{A}/en_levels.json.gz', 'rt', encoding='utf-8'))
    ko_lyr_raw = lyric_counts(f'{R}/ko_words.tsv')
    en_lyr_raw = lyric_counts(f'{R}/en_words.tsv')
    ko_lyr = review_discount('ko', ko_lyr_raw)
    en_lyr = review_discount('en', en_lyr_raw)
    # English: inflected forms take the base word's level; their lyric counts go to the base word
    en = json.load(gzip.open(f'{A}/en_ko.json.gz', 'rt', encoding='utf-8'))
    base = {w: e['b'] for w, e in en.items() if isinstance(e, dict) and e.get('b') and e['b'] in en_old}
    def root(w):
        seen = set()
        while w in base and w not in seen:
            seen.add(w)
            w = base[w]
        return w
    base = {w: root(w) for w in base}
    base = {w: b for w, b in base.items() if b not in base and b != w}
    en_lyr_all = dict(en_lyr)
    en_lyr = collections.Counter()
    for w, n in en_lyr_all.items():
        en_lyr[base.get(w, w)] += n
    en_heads = {w: l for w, l in en_old.items() if w not in base}
    out = {}
    for lang, old, lyr, band in (('ko', ko_old, ko_lyr, band_ko), ('en', en_heads, en_lyr, band_en)):
        new = redesign(old, lyr, band)
        lyr = ko_lyr_raw
        if lang == 'en':
            new.update({w: new[b] for w, b in base.items()})
            old, lyr = en_old, en_lyr_raw
        out[lang] = new
        json.dump(new, open(f'{OUT}/{lang}_levels_new.json', 'w', encoding='utf-8'), ensure_ascii=False)
        do, dn = dist(old), dist(new)
        to, tn = tok_weighted(old, lyr), tok_weighted(new, lyr)
        lo_seen = collections.Counter(old[w] for w in lyr if w in old)
        ln_seen = collections.Counter(new[w] for w in lyr if w in new)
        with open(f'{OUT}/{lang}_counts.tsv', 'w', encoding='utf-8') as f:
            f.write('level\told_words\tnew_words\told_lyric_words\tnew_lyric_words\told_token%\tnew_token%\n')
            for k in range(30):
                f.write(f'{k+1}\t{do[k]}\t{dn[k]}\t{lo_seen[k+1]}\t{ln_seen[k+1]}\t{to[k]}\t{tn[k]}\n')
        # examples per new level: most frequent lyric words first
        with open(f'{OUT}/{lang}_examples.tsv', 'w', encoding='utf-8') as f:
            f.write('new_level\texamples (word old→new, lyric count)\n')
            by = collections.defaultdict(list)
            for w in sorted(new, key=lambda w: -lyr.get(w, 0)):
                if len(by[new[w]]) < 12:
                    by[new[w]].append(f'{w} {old[w]}→{new[w]} ({lyr.get(w, 0)})')
            for k in range(1, 31):
                f.write(f'{k}\t' + ', '.join(by[k]) + '\n')
        # biggest moves among words that appear in lyrics
        moves = sorted((w for w in lyr if w in old), key=lambda w: -(abs(new[w] - old[w]) * math.log(1 + lyr[w])))
        with open(f'{OUT}/{lang}_moves.tsv', 'w', encoding='utf-8') as f:
            f.write('word\tlyric_count\told\tnew\n')
            for w in moves[:300]:
                f.write(f'{w}\t{lyr[w]}\t{old[w]}\t{new[w]}\n')
    for task, lang, sp in (('ko_idioms', 'ko', ko_idiom_words), ('en_idioms', 'en', en_idiom_words)):
        rows = idioms(task, out[lang], sp)
        with open(f'{OUT}/{task}_levels.tsv', 'w', encoding='utf-8') as f:
            f.write('idiom\tband\twords:new_level\tidiom_level\tmeanings\tused_in_lines\toverride\n')
            for r in sorted(rows, key=lambda r: (r[3], r[0])):
                f.write('\t'.join(map(str, r)) + '\n')
        print(task, len(rows), 'idioms; by band', collections.Counter(r[1] for r in rows))
    print('slice ends (cumulative words):', CUM)
    for lang in ('ko', 'en'):
        print(lang, open(f'{OUT}/{lang}_counts.tsv', encoding='utf-8').read())


main()
