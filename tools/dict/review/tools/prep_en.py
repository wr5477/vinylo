"""Materials for reviewing the English word cards (Korean meanings), most frequent in lyrics first.

  python -I -X utf8 prep_en.py <en_ko.json.gz> <en_freq.json> <en_senses.json> <out dir> <lyrics.jsonl> [...]

Writes <out>/en_words.tsv and <out>/en_words/batch_NNNN.json (20 words a batch): the card's meanings
now (ids c1..), other meanings suggested earlier (s1..), forms that point to the word, 3 lyric lines.
"""
import collections
import gzip
import json
import os
import re
import sys

BATCH = 20
WORD = re.compile(r"[A-Za-z][A-Za-z'’]*")


def main(dict_path, freq_path, senses_path, out, *lyrics):
    d = json.load(gzip.open(dict_path, 'rt', encoding='utf-8'))
    freq = json.load(open(freq_path, encoding='utf-8'))
    sug = json.load(open(senses_path, encoding='utf-8'))
    base = lambda w: d[w]['b'] if w in d and 'b' in d[w] else w  # noqa: E731
    forms = collections.defaultdict(list)
    for k, v in d.items():
        if 'b' in v and ' ' not in k:
            forms[v['b']].append(f"{k} ({v.get('f', '')})")
    lines, seen = [], set()
    for path in lyrics:
        for row in open(path, encoding='utf-8'):
            s = json.loads(row)
            song = f"{s.get('artist', '')} - {s.get('track', '')}"
            for ln in (s.get('lyrics') or '').split('\n'):
                ln = ln.strip()
                if ln and ln not in seen and WORD.search(ln):
                    seen.add(ln)
                    lines.append((ln, song))
    ex = collections.defaultdict(list)
    for ln, song in lines:
        for tok in set(WORD.findall(ln)):
            t = tok.lower().replace('’', "'")
            b = base(t)
            e = ex[b]
            if len(e) < 3 and all(x['song'] != song for x in e):
                e.append({'line': ln, 'word': tok, 'song': song})
    words = [w for w, _ in freq if ' ' not in w and w in d and 'm' in d[w]]
    count = dict(freq)
    os.makedirs(os.path.join(out, 'en_words'), exist_ok=True)
    with open(os.path.join(out, 'en_words.tsv'), 'w', encoding='utf-8') as f:
        f.write('rank\tword\tcount\n')
        for i, w in enumerate(words):
            f.write(f'{i + 1}\t{w}\t{count[w]}\n')
    for b in range(0, len(words), BATCH):
        items = []
        for w in words[b:b + BATCH]:
            now = d[w]['m']
            extra = [m for m in sug.get(w, []) if m not in now]
            items.append({'rank': b + len(items) + 1, 'word': w, 'lyric_count': count[w], 'pos': d[w].get('p', ''),
                          'meanings': [{'id': f'c{i + 1}', 'ko': m, 'on_card_now': True} for i, m in enumerate(now)]
                          + [{'id': f's{i + 1}', 'ko': m, 'on_card_now': False} for i, m in enumerate(extra)],
                          'forms': forms.get(w, [])[:8], 'lines': ex.get(w, [])})
        json.dump(items, open(os.path.join(out, 'en_words', f'batch_{b // BATCH + 1:04d}.json'), 'w', encoding='utf-8'),
                  ensure_ascii=False, indent=1)
    print(f'{len(lines)} lines, {len(words)} words, {(len(words) + BATCH - 1) // BATCH} batches')


if __name__ == '__main__':
    main(*sys.argv[1:])
