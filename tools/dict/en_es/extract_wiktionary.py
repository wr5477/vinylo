"""Reads the kaikki.org extracts of English and Spanish Wiktionary for what @langle/en-es leaves out and writes
wiktionary.tsv (CC BY-SA 4.0): word, how it is written, what a name is, Spanish meanings.

  curl -s https://kaikki.org/dictionary/English/kaikki.org-dictionary-English.jsonl \\
    | python3 extract_wiktionary.py <@langle/en-es package folder> <kaikki eswiktionary Inglés .jsonl>
"""
import gzip
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).parent
KINDS = [('apellido', r'\bsurname\b'), ('nombre', r'given name|diminutive of (the )?.*name|pet form|nickname'),
         ('lugar', r'\b(city|town|village|county|state|province|region|district|municipality|river|island|suburb|parish|borough|hamlet|'
                   r'locality|settlement|capital|country|mountain|lake|community|commune|neighbou?rhood|census-designated|township)\b')]


def main(package, spanish):
    app = json.load(gzip.open(HERE.parents[2] / 'app/assets/dict/en_ko.json.gz'))
    known = set()
    for p in Path(package).glob('*.json'):
        if p.name.startswith(('dict-', 'capital')):
            known |= {w.lower() for w in json.loads(p.read_text(encoding='utf-8'))}
    out = {}
    for line in sys.stdin.buffer:
        o = json.loads(line)
        w = (o.get('word') or '').lower()
        if w not in app or ' ' in w:
            continue
        row = out.setdefault(w, {'as': [], 'kind': [], 'm': []})
        glosses = [s['glosses'][-1] for s in o.get('senses', []) if s.get('glosses')]
        if o.get('pos') == 'name':
            row['as'].append(o['word'])
            for g in glosses[:3]:
                k = next((k for k, r in KINDS if re.search(r, g, re.I)), None)
                if k and k not in row['kind']:
                    row['kind'].append(k)
        if w not in known:
            tables = list(o.get('translations', [])) + [t for s in o.get('senses', []) for t in s.get('translations') or []]
            for t in tables:
                if (t.get('code') or t.get('lang_code')) == 'es' and t.get('word') and t['word'] not in row['m']:
                    row['m'].append(t['word'])
    for line in open(spanish, encoding='utf-8'):
        o = json.loads(line)
        w = o['word'].lower()
        if w in app and w not in known and ' ' not in w and not out.get(w, {}).get('m'):
            row = out.setdefault(w, {'as': [], 'kind': [], 'm': []})
            row['m'] += [g.rstrip('.') for s in o.get('senses', [])[:3] for g in s.get('glosses', [])[:1]
                         if len(g) < 46 and not re.search(r'[Ff]orma del|[Pp]articipio|[Pp]asado|[Pp]lural|[Aa]pellido|[Nn]ombre|Hipoc|[Cc]ontracci', g)]
    rows = []
    for w, r in sorted(out.items()):
        if app[w].get('p') in ('고유명사', '약어') or r['m']:
            if r['as'] or r['m']:
                rows.append('\t'.join([w, r['as'][0] if r['as'] else '', ','.join(r['kind'][:2]), ' | '.join(r['m'][:3])]))
    (HERE / 'wiktionary.tsv').write_text('\n'.join(rows) + '\n', encoding='utf-8')
    print(len(rows), 'words')


if __name__ == '__main__':
    main(*sys.argv[1:])
