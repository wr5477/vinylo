"""Turn the refined batches into the small en->ko file the word card reads.

    python build_card_dict.py <work dir>

Reads <work>/refined.jsonl (from refine.py), <work>/more/refined.jsonl and <work>/grow_en.json
(grow_en.py) when there, and writes <work>/en_ko_card.json.gz:
{"held": {"b": "hold", "f": "과거·과거분사", "p": "동사", "m": ["잡다", "쥐다", "유지하다"]}, ...}
Empty fields are left out, meanings are capped at 3 and trimmed. Words from lyrics_words_en.json
(next to this script) are added after.
"""
import gzip, json, os, sys

work = sys.argv[1]
sys.stdout.reconfigure(encoding='utf-8')
out = {}
# refined.jsonl: the first 50,000 words; more/refined.jsonl: the words grow_en.py added (2026-12-17)
paths = [f'{work}/refined.jsonl'] + ([f'{work}/more/refined.jsonl'] if os.path.exists(f'{work}/more/refined.jsonl') else [])
for line in (l for p in paths for l in open(p, encoding='utf-8')):
    for w, e in json.loads(line).items():
        if w in out:
            continue
        if not isinstance(e, dict):
            continue
        m = [str(x).strip() for x in (e.get('m') or []) if str(x).strip()][:3]
        entry = {k: str(e.get(k) or '').strip() for k in ('b', 'f', 'p')}
        if entry['b'] == w:
            entry['b'] = entry['f'] = ''
        entry = {k: v for k, v in entry.items() if v}
        if m:
            entry['m'] = m
        if entry:
            out[w] = entry

# words lyrics use that the refined list missed, filled without AI (lyrics_words_en.py)
# then the AI-written ones (ai_fill.py, ai_merge.py) for what no free dictionary explains
added = 0
for name in ('lyrics_words_en.json', 'lyrics_words_en_ai.json'):
    extra = os.path.join(os.path.dirname(os.path.abspath(__file__)), name)
    if os.path.exists(extra):
        for w, e in json.load(open(extra, encoding='utf-8')).items():
            if w not in out:
                out[w] = e
                added += 1
# words grow_en.py filled without AI (inflections, free Korean meanings)
if os.path.exists(f'{work}/grow_en.json'):
    for w, e in json.load(open(f'{work}/grow_en.json', encoding='utf-8')).items():
        if w not in out:
            out[w] = e
            added += 1
# slang (slang.py): new words, and a slang sense for words the dictionary has (slay, cap)
if os.path.exists(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'slang_words_en.json')):
    for w, e in json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'slang_words_en.json'), encoding='utf-8')).items():
        if w not in out:
            added += 1
        out[w] = e
# la and na in lyrics are mostly singing, not Los Angeles or "not applicable"
for w in ('la', 'na'):
    if w in out:
        out[w]['p'] = '감탄사'
        out[w]['m'] = ['(흥얼거리는 소리)'] + [m for m in out[w].get('m', []) if m != '(흥얼거리는 소리)'][:2]
print(f'{added} words from lyrics_words_en*.json')

text = json.dumps(out, ensure_ascii=False, separators=(',', ':'))
path = f'{work}/en_ko_card.json.gz'
with gzip.open(path, 'wt', encoding='utf-8') as f:
    f.write(text)
no_m = sum(1 for e in out.values() if 'm' not in e and 'b' not in e)
print(f'{len(out)} words, {len(text.encode()) // 1024} KB raw, {os.path.getsize(path) // 1024} KB gzip, {no_m} with no meaning and no base')
