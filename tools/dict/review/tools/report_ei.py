"""Step 7: English idioms report vs app (en_ko.json.gz p=='숙어'). Writes report/en_idioms.tsv."""
import collections, glob, gzip, json
R = 'D:/dev/dict_sources/review'
en = json.load(gzip.open('D:/dev/swe_2026-2/app/assets/dict/en_ko.json.gz', 'rt', encoding='utf-8'))
now = {w: e for w, e in en.items() if isinstance(e, dict) and e.get('p') == '숙어'}
lv = {l.split('\t')[0]: l.split('\t')[3] for l in list(open(f'{R}/levels/en_idioms_levels.tsv', encoding='utf-8'))[1:]}
rows, verd, seen = [], collections.Counter(), set()
for f in sorted(glob.glob(f'{R}/out/en_idioms/batch_*.json')):
    for it in json.load(open(f, encoding='utf-8')):
        v = it.get('verdict'); verd[v] += 1
        name = it.get('written') or it['idiom']; seen |= {name, it['idiom']}
        app = now.get(it['idiom']) or now.get(name)
        m_now = '/'.join(app.get('m', [])) if app else ''
        if v == '숙어':
            st = 'kept' if app else 'new'
            rows.append((st, name, m_now, '/'.join(it.get('meanings', [])), ' '.join(it.get('x', [])), it.get('level', ''), it.get('used', ''), lv.get(name, ''), it.get('note', '')))
        elif app:
            rows.append(('removed', it['idiom'], m_now, '', '', v, it.get('used', ''), '', it.get('note', '')))
for w, e in now.items():
    if w not in seen:
        rows.append(('not reviewed', w, '/'.join(e.get('m', [])), '', '', '', '', '', ''))
order = {'removed': 0, 'new': 1, 'kept': 2, 'not reviewed': 3}
with open(f'{R}/report/en_idioms.tsv', 'w', encoding='utf-8') as f:
    f.write('status\tidiom\tmeanings_now\tmeanings_new\tx_block_words\tband_or_verdict\tused_in_lines\tnew_level\tnote\n')
    for r in sorted(rows, key=lambda r: (order[r[0]], r[1])):
        f.write('\t'.join(str(x).replace('\t', ' ') for x in r) + '\n')
st = collections.Counter(r[0] for r in rows)
bands = collections.Counter(r[5] for r in rows if r[0] in ('kept', 'new'))
print(dict(verd), dict(st), dict(bands), 'app now', len(now))
