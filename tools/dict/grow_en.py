"""Grow the English card dictionary to <target> words, the most common missing words first.

    python grow_en.py <en_ko.json.gz> <work dir> <target>

Candidates are wordfreq's commonest words (subtitles, web, books) that the dictionary lacks and
Wiktionary knows. Without AI: an inflection of a dictionary word links to it (incised -> incise),
a word 한국어기초사전 (read backwards) or Wiktionary gives Korean for gets those meanings. The rest
go to <work>/more/ for refine.py (Gemini), in frequency order.

Writes <work>/grow_en.json (the no-AI entries) and <work>/more/en_ko_50000.json.gz (the word order
refine.py reads; the name is refine.py's) with the two indexes refine.py needs copied beside it.
build_card_dict.py adds grow_en.json and more/refined.jsonl.
"""
import gzip, json, os, shutil, sys

from wordfreq import top_n_list

dict_path, work, target = sys.argv[1], sys.argv[2], int(sys.argv[3])
sys.stdout.reconfigure(encoding='utf-8')
d = json.load(gzip.open(dict_path, 'rt', encoding='utf-8'))
wk = json.load(gzip.open(f'{work}/wikt_en_index.json.gz', 'rt', encoding='utf-8'))
kr = json.load(gzip.open(f'{work}/krdict_rev.json.gz', 'rt', encoding='utf-8'))
POS = {'noun': '명사', 'verb': '동사', 'adj': '형용사', 'adv': '부사', 'intj': '감탄사', 'pron': '대명사', 'prep': '전치사',
       'conj': '접속사', 'det': '한정사', 'num': '수사', 'name': '고유명사'}
SUF = (('ies', '복수형'), ('es', '복수형'), ('s', '복수형'), ('ied', '과거·과거분사'), ('ed', '과거·과거분사'),
       ('d', '과거·과거분사'), ('ing', '-ing형'), ('ier', '비교급'), ('er', '비교급'), ('iest', '최상급'), ('est', '최상급'), ("'s", '소유격'))

room = target - len(d)
grow, ai = {}, []
for w in top_n_list('en', 400000):
    if len(grow) + len(ai) >= room:
        break
    if w in d or not w.replace("'", '').isalpha() or len(w) < 2:
        continue
    e = wk.get(w) or {}
    lem = [l for l in e.get('lemmas', []) if l in d and (d[l].get('m') or d.get(d[l].get('b', ''), {}).get('m'))]
    if lem:
        b = lem[0] if d[lem[0]].get('m') else d[lem[0]]['b']
        f = next((lab for suf, lab in SUF if w.endswith(suf)), '')
        if f == '복수형' and d[b].get('p') == '동사':
            f = '3인칭 단수형'
        entry = {'b': b}
        if f:
            entry['f'] = f
        if d[b].get('p'):
            entry['p'] = d[b]['p']
        grow[w] = entry
        continue
    if not e.get('en'):
        continue
    ms = []
    for lv, si, ko, pos in kr.get(w, []):
        if ko not in ms:
            ms.append(ko)
    for ko in e.get('ko', []):
        if ko not in ms:
            ms.append(ko)
    if ms:
        entry = {'m': ms[:3]}
        ps = [POS[p] for p in e.get('pos', []) if p in POS]
        if ps:
            entry['p'] = ps[0]
        grow[w] = entry
    else:
        ai.append(w)

json.dump(grow, open(f'{work}/grow_en.json', 'w', encoding='utf-8'), ensure_ascii=False)
os.makedirs(f'{work}/more', exist_ok=True)
json.dump({w: {} for w in ai}, gzip.open(f'{work}/more/en_ko_50000.json.gz', 'wt', encoding='utf-8'), ensure_ascii=False)
for name in ('wikt_en_index.json.gz', 'krdict_rev.json.gz'):
    if not os.path.exists(f'{work}/more/{name}'):
        shutil.copy(f'{work}/{name}', f'{work}/more/{name}')
print(f'{len(grow)} words without AI, {len(ai)} for refine.py (room {room})')
