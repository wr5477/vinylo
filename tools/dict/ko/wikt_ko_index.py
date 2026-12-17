"""Compact index of the kaikki.org Korean Wiktionary extract (CC BY-SA): Hangul word -> entries.

    python -I wikt_ko_index.py <kaikki-Korean.jsonl.gz> <out.json.gz>

Each entry: [pos, [short English glosses], form_of or "", [tags]]. Hanja pages and entries with
no gloss are left out.
"""
import gzip, json, re, sys

src, dst = sys.argv[1:3]
idx = {}
for raw in gzip.open(src, 'rb'):
    e = json.loads(raw)
    w = e.get('word') or ''
    if not re.fullmatch(r'[가-힣]+', w) or e.get('pos') in ('character', 'syllable', 'romanization'):
        continue
    gl, form_of, tags = [], '', set()
    for s in e.get('senses') or []:
        tags.update(s.get('tags') or [])
        for f in s.get('form_of') or s.get('alt_of') or []:
            if not form_of and re.fullmatch(r'[가-힣]+', f.get('word') or ''):
                form_of = f['word']
        for g in s.get('glosses') or []:
            g = re.sub(r'\s*\([^)]*\)', '', g).strip().rstrip('.;')
            if g and len(g) <= 60 and g not in gl:
                gl.append(g)
    if not gl and not form_of:
        continue
    idx.setdefault(w, []).append([e.get('pos') or '', gl[:4], form_of, sorted(tags & {
        'slang', 'colloquial', 'onomatopoeic', 'informal', 'vulgar', 'neologism', 'Internet', 'abbreviation',
        'contraction', 'nonstandard', 'dialectal', 'mimetic', 'archaic', 'poetic', 'proper-noun', 'alt-of', 'form-of'})])
json.dump(idx, gzip.open(dst, 'wt', encoding='utf-8'), ensure_ascii=False)
print(len(idx), 'words')
