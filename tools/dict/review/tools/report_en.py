"""Step 7 (English words): compare reviewed en_words with the card now; write report/en_words_*.tsv.

    python -I -X utf8 tools/report_en.py
Reads only review/ files. Writes report/en_words_*.tsv and report/en_summary.json.
"""
import collections, glob, json, os, re

R = 'D:/dev/dict_sources/review'
OUT = f'{R}/report'

gem = set(re.findall(r'done batch_(\d{4})', open(f'{R}/gemini_en_words.log', encoding='utf-8').read()))
OPUS = {f'{i:04d}' for i in range(1, 16)}


def who(n):
    return 'opus' if n in OPUS else 'gemini' if n in gem else 'haiku'


LATIN = re.compile(r'[A-Za-z]')
GRAMMAR = re.compile(r'관사|조동사|접속사|전치사|대명사|접미사|접두사|축약|약어|감탄사|~하는 것|문법|복수형|과거형|형태')


def gloss_problems(g):
    p = []
    if re.search(r'또는|/|\(|\)|;|\[|,', g):
        p.append('or/slash/bracket')
    if LATIN.search(g):
        p.append('english letters')
    if GRAMMAR.search(g):
        p.append('grammar gloss')
    if len(g) > 14:
        p.append('long')
    return p


def norm(s):
    return re.sub(r'[\s~·]', '', s)


rows, susp, drops, newsenses = [], [], [], []
count = collections.Counter()
for f in sorted(glob.glob(f'{R}/out/en_words/batch_*.json')):
    n = re.search(r'(\d{4})', os.path.basename(f)).group(1)
    src = {x['word']: x for x in json.load(open(f'{R}/en_words/batch_{n}.json', encoding='utf-8'))}
    for r in json.load(open(f, encoding='utf-8')):
        b = src.get(r['word'], {})
        m = who(n)
        mean = {s['id']: s for s in b.get('meanings', [])}
        now = [s['ko'] for s in b.get('meanings', []) if s.get('on_card_now')]
        newg = {x.get('key'): x.get('gloss', '') for x in r.get('new', [])}
        G = lambda k: r.get('gloss', {}).get(k) or newg.get(k) or mean.get(k, {}).get('ko') or '?'  # noqa: E731
        new = [G(k) for k in r.get('keep', [])]
        lc = b.get('lyric_count', 0)
        note = r.get('note', '') or ''
        changed = [norm(x) for x in now] != [norm(x) for x in new]
        first_changed = bool(now and new and norm(now[0]) != norm(new[0])
                             and norm(now[0]) not in norm(new[0]) and norm(new[0]) not in norm(now[0]))
        count['words'] += 1
        count['changed'] += changed
        count['first_changed'] += first_changed
        rows.append((n, m, r['word'], lc, b.get('pos', ''), ' | '.join(now), ' | '.join(new),
                     'Y' if changed else '', 'Y' if first_changed else '', note))
        for x in r.get('new', []):
            newsenses.append((n, m, r['word'], lc, x.get('gloss', ''), x.get('evidence', '')))
            count['new_senses'] += 1
        nn = {norm(g) for g in new}
        for g in now:
            if norm(g) not in nn and not any(norm(g) in y or y in norm(g) for y in nn if y):
                drops.append((n, m, r['word'], lc, g, ' | '.join(new)))
                count['dropped'] += 1
        why = []
        if 'JUNK' in note:
            why.append('JUNK (drop card?)')
        keep = r.get('keep', [])
        for k in keep:
            for p in gloss_problems(G(k)):
                why.append(f"{p}: {G(k)}")
        if len({norm(g) for g in new}) < len(new):
            why.append('duplicate gloss')
        if keep and not keep[0].startswith('new') and r['tags'].get(keep[0]) != '핵심':
            why.append('first not 핵심')
        if keep and keep[0].startswith('new'):
            why.append(f'first is a new sense: {new[0]}')
        if now and keep and keep[0] != 'c1' and lc >= 300:
            why.append(f'{m}: first meaning moved on a frequent word ({now[0]} → {new[0]})')
        if now and len(new) < len(now) - 2 and lc >= 300:
            why.append(f'many meanings dropped ({len(now)} → {len(new)})')
        if why:
            count['suspicious'] += 1
            susp.append((n, m, r['word'], lc, '; '.join(why), ' | '.join(now), ' | '.join(new), note))


def write(name, head, data, key=None):
    if key:
        data = sorted(data, key=key)
    with open(f'{OUT}/{name}', 'w', encoding='utf-8') as f:
        f.write('\t'.join(head) + '\n')
        for d in data:
            f.write('\t'.join(str(x).replace('\t', ' ').replace('\n', ' ') for x in d) + '\n')


byfreq = lambda d: -d[3]
H = ['batch', 'by', 'word', 'lyric_count', 'pos', 'card_now', 'card_new', 'changed', 'first_changed', 'note']
write('en_words_all.tsv', H, rows, byfreq)
write('en_words_changed.tsv', H, [r for r in rows if r[7]], byfreq)
write('en_words_first_changed.tsv', H, [r for r in rows if r[8]], byfreq)
write('en_words_new_senses.tsv', ['batch', 'by', 'word', 'lyric_count', 'gloss', 'evidence'], newsenses, byfreq)
write('en_words_dropped.tsv', ['batch', 'by', 'word', 'lyric_count', 'dropped_meaning', 'card_new'], drops, byfreq)
write('en_words_suspicious.tsv', ['batch', 'by', 'word', 'lyric_count', 'why', 'card_now', 'card_new', 'note'], susp, byfreq)
summary = {'en_words': dict(count), 'by_model': dict(collections.Counter(r[1] for r in rows))}
json.dump(summary, open(f'{OUT}/en_summary.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
print(json.dumps(summary, ensure_ascii=False, indent=1))
