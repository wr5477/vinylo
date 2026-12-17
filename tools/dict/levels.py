"""Word levels (Lv.1 easy .. Lv.30 hard) for the word card dictionaries (QA #124).

One level per word, no AI. How common a word is sets its order; a learner word list, where it
has the word, sets the range the level must stay in:

  English: frequency from wordfreq (subtitles, web, books; CC BY-SA 4.0), range from the
           CEFR-J Wordlist 1.5 (A1-B2) and the Octanove Vocabulary Profile (C1/C2).
  Korean:  frequency from OpenSubtitles 2018 (hermitdave/FrequencyWords, CC BY-SA 4.0) with each
           word form traced to its dictionary word by ko_analyze, range from 국립국어원
           한국어 학습용 어휘 목록 (A/B/C) and else the 한국어기초사전 grade (초급/중급/고급).

    python -I levels.py <app assets/dict> <sources dir> <out dir>

<sources dir> holds cefrj/cefrj-1.5.csv, cefrj/octanove-c1c2.csv, subs/ko_full.txt and
nikl/learn_vocab.utf8.txt (the NIKL list converted from CP949). Writes <out>/en_levels.json,
<out>/ko_levels.json (word -> level) and <out>/levels_sample.tsv to look over.
The app ships them gzipped as assets/dict/en_levels.json.gz and ko_levels.json.gz:
{"time": 1, "hour": 2, ...} (English keys as in en_ko.json.gz, Korean keys as ko_en.json.gz 'e').
Every word has a level, names too.
"""
import collections
import csv
import gzip
import json
import math
import os
import re
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), 'ko'))
from ko_analyze import KoDict  # noqa: E402

from wordfreq import zipf_frequency  # noqa: E402

assets, src, out = sys.argv[1:4]
sys.stdout.reconfigure(encoding='utf-8')
os.makedirs(out, exist_ok=True)

def spread_in(words, rank, lo, hi):
    """Levels lo..hi over words, the most common first, in equal shares; unseen words last."""
    order = sorted(words, key=lambda w: (rank.get(w) is None, rank.get(w) or 0, w))
    n = len(order)
    return {w: lo + min(hi - lo, i * (hi - lo + 1) // n) for i, w in enumerate(order)}


# ───────────────────────────── English ─────────────────────────────

CEFR_RANGE = {'A1': (1, 5), 'A2': (6, 10), 'B1': (11, 15), 'B2': (16, 20), 'C1': (21, 25), 'C2': (26, 30)}
cefr = {}
for name in ('cefrj-1.5.csv', 'octanove-c1c2.csv'):
    for row in csv.DictReader(open(f'{src}/cefrj/{name}', encoding='utf-8')):
        lvl = row['CEFR'].strip()
        if lvl not in CEFR_RANGE:
            continue
        for w in row['headword'].split('/'):
            w = w.strip().lower()
            if w and (w not in cefr or lvl < cefr[w]):
                cefr[w] = lvl

en = json.load(gzip.open(f'{assets}/en_ko.json.gz', 'rt', encoding='utf-8'))
zipf = {w: zipf_frequency(w, 'en') for w in en}
ranked = sorted((w for w in en if zipf[w] > 0), key=lambda w: -zipf[w])
en_rank = {w: i + 1 for i, w in enumerate(ranked)}

heads = [w for w, e in en.items() if e.get('p') != '고유명사' and not e.get('b')]
names = [w for w, e in en.items() if e.get('p') == '고유명사']
en_lv = {}
for band, (lo, hi) in CEFR_RANGE.items():
    en_lv.update(spread_in([w for w in heads if cefr.get(w) == band], en_rank, lo, hi))
# A word the lists leave out gets the level listed words of the same frequency have.
listed = sorted((en_rank[w], en_lv[w]) for w in en_lv if w in en_rank)
step = max(1, len(listed) // 200)
curve = []  # (rank, level), level never going down as rank grows
for i in range(0, len(listed), step):
    chunk = sorted(l for _, l in listed[i:i + step])
    lv = chunk[len(chunk) // 2]
    curve.append((listed[i][0], max(lv, curve[-1][1] if curve else 1)))


def by_curve(r):
    return max(lv for cr, lv in curve if cr <= r) if r >= curve[0][0] else 1


unlisted = [w for w in heads if w not in en_lv]
rare = []  # rarer than the C1 words: spread over Lv.21-30 by frequency
for w in unlisted:
    r = en_rank.get(w)
    lv = by_curve(r) if r is not None and r <= curve[-1][0] else 30
    if lv >= 21:
        rare.append(w)
    else:
        en_lv[w] = lv
en_lv.update(spread_in(rare, en_rank, 21, 30))
# Names are on no list: a common one gets the level of listed words as common, the rest Lv.21-30.
rare_names = []
for w in names:
    r = en_rank.get(w)
    lv = by_curve(r) if r is not None and r <= curve[-1][0] else 30
    if lv >= 21:
        rare_names.append(w)
    else:
        en_lv[w] = lv
en_lv.update(spread_in(rare_names, en_rank, 21, 30))
for w, e in en.items():  # an inflected form takes its base word's level (held -> hold)
    if e.get('p') != '고유명사' and e.get('b'):
        r = en_rank.get(w)
        en_lv[w] = en_lv.get(e['b']) or (by_curve(r) if r is not None and r <= curve[-1][0] else 30)

# ───────────────────────────── Korean ─────────────────────────────

kd = KoDict(f'{assets}/ko_en.json.gz')
counts = collections.Counter()
for line in open(f'{src}/subs/ko_full.txt', encoding='utf-8'):
    form, _, n = line.rstrip('\n').rpartition(' ')
    n = int(n)
    cands = kd.analyze(form)
    if cands:
        counts[cands[0]['lemma']] += n
ko_rank = {w: i + 1 for i, (w, _) in enumerate(counts.most_common())}

NIKL_RANGE = {'A': (1, 6), 'B': (7, 12), 'C': (13, 18)}
KRDICT_RANGE = {1: (5, 12), 2: (13, 21), 3: (19, 30), 0: (22, 30)}
nikl = {}
lines = open(f'{src}/nikl/learn_vocab.utf8.txt', encoding='utf-8').read().splitlines()
for row in lines[1:]:
    f = row.split('\t')
    if len(f) < 5 or f[4].strip() not in NIKL_RANGE:
        continue
    w = re.sub(r'\d+$', '', f[1].strip())
    g = f[4].strip()
    if w not in nikl or g < nikl[w]:
        nikl[w] = g

groups = collections.defaultdict(list)
for w, hs in kd.e.items():
    grades = [h[1] for h in hs if h[1]]
    groups[('nikl', nikl[w]) if w in nikl else ('krdict', min(grades) if grades else 0)].append(w)
ko_lv = {}
for (kind, g), ws in groups.items():
    lo, hi = (NIKL_RANGE if kind == 'nikl' else KRDICT_RANGE)[g]
    ko_lv.update(spread_in(ws, ko_rank, lo, hi))

json.dump(en_lv, open(f'{out}/en_levels.json', 'w', encoding='utf-8'), ensure_ascii=False)
json.dump(ko_lv, open(f'{out}/ko_levels.json', 'w', encoding='utf-8'), ensure_ascii=False)


def spread(lv):
    c = collections.Counter(lv.values())
    return ' '.join(f'{k}:{c[k]}' for k in range(1, 31))


print(f'en {len(en_lv)} words, {sum(1 for w in en_lv if w in cefr)} with CEFR, {len(rare)} spread over Lv.21-30')
print('  ' + spread(en_lv))
print(f'ko {len(ko_lv)} words, {len(ko_rank)} seen in subtitles, {sum(1 for w in ko_lv if w in nikl)} in the NIKL list')
print('  ' + spread(ko_lv))

EN_SAMPLE = ('time love hour heart baby night shine wisdom darkness flavor artificial disrupt withdrawal casket '
             'whisper pillar crown forever tonight dream lonely fade broken reckless swear yearn cherish oblivion '
             'gonna ain\'t vibe crush ghost').split()
KO_SAMPLE = ('사랑 시간 마음 눈물 하늘 사람 기억 그리움 설레다 아프다 꿈 별 운명 추억 외롭다 '
             '그대 빛나다 망설이다 애틋하다 서성이다 아련하다 흩날리다 숨 노을 첫눈 '
             '안녕 미치다 심장 영원 약속').split()
with open(f'{out}/levels_sample.tsv', 'w', encoding='utf-8') as f:
    f.write('lang\tword\tlevel\tfreq_rank\tlist\n')
    for w in EN_SAMPLE:
        f.write(f"en\t{w}\t{en_lv.get(w, '-')}\t{en_rank.get(w, '-')}\t{cefr.get(w, '')}\n")
    for w in KO_SAMPLE:
        hs = kd.e.get(w, [])
        grade = nikl.get(w) or ('krdict ' + '/'.join(str(h[1]) for h in hs) if hs else '')
        f.write(f"ko\t{w}\t{ko_lv.get(w, '-')}\t{ko_rank.get(w, '-')}\t{grade}\n")
print(open(f'{out}/levels_sample.tsv', encoding='utf-8').read())
