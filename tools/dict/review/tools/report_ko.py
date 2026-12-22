"""Step 7 (Korean): compare reviewed ko_words / ko_idioms with the app now; write report/ tables.

    python -I -X utf8 tools/report_ko.py
Reads only review/ files and the app's ko_en.json.gz (read only). Writes report/ko_*.tsv and
report/ko_summary.json.
"""
import collections, glob, gzip, json, os, re

R = 'D:/dev/dict_sources/review'
A = 'D:/dev/swe_2026-2/app/assets/dict'
OUT = f'{R}/report'
os.makedirs(OUT, exist_ok=True)

# who reviewed each batch
gem = set(re.findall(r'done batch_(\d{4})', open(f'{R}/gemini_ko_words.log', encoding='utf-8').read()))
OPUS = {f'{i:04d}' for i in range(1, 16)} | {'0163', '0168'}


def who(n):
    return 'opus' if n in OPUS else 'gemini' if n in gem else 'haiku'


HANGUL = re.compile(r'[가-힣]')
GRAMMAR = re.compile(r'\b(marker|particle|ending|suffix|postposition|honorific form|connective)\b', re.I)
STOP = {'be', 'to', 'a', 'an', 'the', 'of', 'one', "one's", 'someone', 'something', 'do', 'make', 'get', 'up', 'out'}


def words(s):
    return {w for w in re.findall(r"[a-z']+", s.lower()) if w not in STOP}


def gloss_problems(g):
    p = []
    if re.search(r'\bor\b|/|\(|\)|;|\[', g):
        p.append('or/slash/bracket')
    if HANGUL.search(g):
        p.append('korean')
    if g.lower().startswith('to '):
        p.append('to-verb')
    if GRAMMAR.search(g):
        p.append('grammar gloss')
    if len(g.split()) > 5:
        p.append('long')
    return p


rows, susp, drops, newsenses, pairs_idiom = [], [], [], [], []
count = collections.Counter()
for f in sorted(glob.glob(f'{R}/out/ko_words/batch_*.json')):
    n = re.search(r'(\d{4})', os.path.basename(f)).group(1)
    src = {x['lemma']: x for x in json.load(open(f'{R}/ko_words/batch_{n}.json', encoding='utf-8'))}
    for r in json.load(open(f, encoding='utf-8')):
        b = src.get(r['lemma'], {})
        m = who(n)
        senses = {s['id']: s for s in b.get('senses', [])}
        now = [g for c in b.get('card_now', []) for g in c.get('meanings', [])]
        new = [r['gloss'].get(k, '?') for k in r.get('keep', [])]
        lc = b.get('lyric_count', 0)
        note = r.get('note', '') or ''
        changed = [x.lower() for x in now] != [x.lower() for x in new]
        first_changed = bool(now and new and now[0].lower() != new[0].lower()
                             and not (words(now[0]) & words(new[0])))
        count['words'] += 1
        count['changed'] += changed
        count['first_changed'] += first_changed
        rows.append((n, m, r['lemma'], lc, ' | '.join(now), ' | '.join(new), 'Y' if changed else '',
                     'Y' if first_changed else '', note))
        for x in r.get('new', []):
            newsenses.append((n, m, r['lemma'], lc, x.get('gloss', ''), x.get('evidence', '')))
            count['new_senses'] += 1
        nw = set().union(*[words(g) for g in new]) if new else set()
        for g in now:
            if not (words(g) & nw) and words(g):
                drops.append((n, m, r['lemma'], lc, g, ' | '.join(new)))
                count['dropped'] += 1
        for k, v in (r.get('pairs') or {}).items():
            if v.startswith('숙어 짝'):
                pairs_idiom.append((n, m, r['lemma'], k, v))
        # suspicious
        why = []
        if 'JUNK' in note:
            why.append('JUNK (drop card?)')
        if re.search(r'misread|analy[sz]er|오분석|really ', note, re.I):
            why.append('analyzer misread')
        for k, g in r.get('gloss', {}).items():
            if k in r.get('keep', []):
                for p in gloss_problems(g):
                    why.append(f'{p}: {g}')
        if len({g.lower() for g in new}) < len(new):
            why.append('duplicate gloss')
        keep = r.get('keep', [])
        if keep and not keep[0].startswith('new') and r['tags'].get(keep[0]) != '핵심':
            why.append('first not 핵심')
        if keep and keep[0].startswith('new'):
            why.append(f'first is a new sense: {new[0]}')
        for sid, t in r.get('tags', {}).items():
            s = senses.get(sid, {})
            if t == '틀림' and s.get('lyric_pairs', 0) >= 20:
                why.append(f"틀림 on frequent {sid} {s.get('en', '')} (lyric_pairs {s.get('lyric_pairs', 0)}, level {s.get('level')})")
        if r['lemma'] in ('날', '널', '내', '넌', '난') and not any(g.lower() in ('me', 'you', 'my') for g in new):
            why.append('contracted pronoun meaning missing')
        if m != 'opus' and first_changed and lc >= 50:
            why.append(f'{m}: first meaning changed on a frequent word ({now[0]} → {new[0]})')
        if why:
            count['suspicious'] += 1
            susp.append((n, m, r['lemma'], lc, '; '.join(why), ' | '.join(now), ' | '.join(new), note))


def write(name, head, data, key=None):
    if key:
        data = sorted(data, key=key)
    with open(f'{OUT}/{name}', 'w', encoding='utf-8') as f:
        f.write('\t'.join(head) + '\n')
        for d in data:
            f.write('\t'.join(str(x).replace('\t', ' ').replace('\n', ' ') for x in d) + '\n')


byfreq = lambda d: -d[3]
write('ko_words_all.tsv', ['batch', 'by', 'word', 'lyric_count', 'card_now', 'card_new', 'changed', 'first_changed', 'note'], rows, byfreq)
write('ko_words_changed.tsv', ['batch', 'by', 'word', 'lyric_count', 'card_now', 'card_new', 'changed', 'first_changed', 'note'], [r for r in rows if r[6]], byfreq)
write('ko_words_first_changed.tsv', ['batch', 'by', 'word', 'lyric_count', 'card_now', 'card_new', 'changed', 'first_changed', 'note'], [r for r in rows if r[7]], byfreq)
write('ko_words_new_senses.tsv', ['batch', 'by', 'word', 'lyric_count', 'gloss', 'evidence'], newsenses, byfreq)
write('ko_words_dropped.tsv', ['batch', 'by', 'word', 'lyric_count', 'dropped_meaning', 'card_new'], drops, byfreq)
write('ko_words_suspicious.tsv', ['batch', 'by', 'word', 'lyric_count', 'why', 'card_now', 'card_new', 'note'], susp, byfreq)
write('ko_pairs_idiom.tsv', ['batch', 'by', 'word', 'pair', 'judgment'], pairs_idiom)

# ── idioms ──
ko = json.load(gzip.open(f'{A}/ko_en.json.gz', 'rt', encoding='utf-8'))
ki_now = ko.get('ki', {})
lv = {}
p = f'{R}/levels/ko_idioms_levels.tsv'
if os.path.exists(p):
    for line in list(open(p, encoding='utf-8'))[1:]:
        f = line.rstrip('\n').split('\t')
        lv[f[0]] = f[3]
ki_rows, verdicts = [], collections.Counter()
kept = {}
for f in sorted(glob.glob(f'{R}/out/ko_idioms/batch_*.json')):
    for it in json.load(open(f, encoding='utf-8')):
        verdicts[it.get('verdict')] += 1
        if it.get('verdict') == '숙어':
            name = it.get('written') or it['idiom']
            kept[name] = it
        elif it['idiom'] in ki_now:
            ki_rows.append(('removed', it['idiom'], '/'.join(ki_now[it['idiom']]), '', it.get('verdict'), it.get('used', ''), '', it.get('note', '')))
for name, it in kept.items():
    status = 'kept' if name in ki_now or it['idiom'] in ki_now else 'new'
    now = ki_now.get(name) or ki_now.get(it['idiom']) or []
    ki_rows.append((status, name, '/'.join(now), '/'.join(it.get('meanings', [])), it.get('level', ''), it.get('used', ''), lv.get(name, ''), it.get('note', '')))
reviewed = {it['idiom'] for f in glob.glob(f'{R}/out/ko_idioms/batch_*.json') for it in json.load(open(f, encoding='utf-8'))}
reviewed |= set(kept)
for k, v in ki_now.items():
    if k not in reviewed:
        ki_rows.append(('not reviewed', k, '/'.join(v), '', '', '', '', ''))
order = {'removed': 0, 'new': 1, 'kept': 2, 'not reviewed': 3}
write('ko_idioms.tsv', ['status', 'idiom', 'meanings_now', 'meanings_new', 'band_or_verdict', 'used_in_lines', 'new_level', 'note'], ki_rows, lambda r: (order[r[0]], r[1]))
st = collections.Counter(r[0] for r in ki_rows)
summary = {'ko_words': dict(count), 'by_model': dict(collections.Counter(r[1] for r in rows)),
           'ko_idioms': {'verdicts': dict(verdicts), 'status': dict(st), 'app_now': len(ki_now)}}
json.dump(summary, open(f'{OUT}/ko_summary.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
print(json.dumps(summary, ensure_ascii=False, indent=1))
