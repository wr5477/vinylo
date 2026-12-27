"""Builds the English meanings of the Spanish word cards (QA #129, 6): app/assets/dict/es_en.json.gz,
under CC BY-SA 4.0. The Spanish words, forms, phrases and levels are those of es_ko.json.gz and
es_levels.json.gz (build_es_dict.py, run first); this file only holds what each word means in English.
Not to be confused with es_en_words.json.gz, which tells Spanish words from English ones.

  python3 tools/dict/es/build_es_en_dict.py <folder with the unpacked npm package es-en/>

{"v": 1, "m": {word: "0to want|to love"}}: the first letter says who wrote it (0: words of Wiktionary,
picked and put in order by AI where it was reviewed; 1: AI in the source package; 2: AI for this app).
"""
import gzip
import json
import re
import sys
from collections import Counter
from pathlib import Path

HERE = Path(__file__).parent
sys.path.insert(0, str(HERE))
from build_es_dict import added  # noqa: E402
from es_en_glosses import meanings  # noqa: E402

OUT = HERE.parents[2] / 'app/assets/dict'
KO = {'명사': 'n', '동사': 'v', '형용사': 'a', '부사': 'd', '대명사': 'pn', '전치사': 'p', '접속사': 'c', '한정사': 'dt', '수사': 'nu', '감탄사': 'i', '고유명사': 'np'}


def norm(s):
    return ' ' + re.sub(r"[^\w']+", ' ', s.lower()).strip() + ' '


def main(src):
    entries = json.load(gzip.open(OUT / 'es_ko.json.gz'))['e']
    raw = {}
    for f in sorted((Path(src) / 'es-en/package').glob('dict-*.json')):
        raw.update(json.loads(f.read_text(encoding='utf-8')))
    reviewed = {w: en for w, (_, en, _, _) in added().items() if en}
    for line in (HERE / 'es_en_reviewed.txt').read_text(encoding='utf-8').splitlines():
        if line and line[0] != '#':
            w, ms = line.split(' = ', 1)
            reviewed[w] = ms.split(' | ')
    package_ai = set((HERE / 'es_en_package_ai.txt').read_text(encoding='utf-8').splitlines())
    unknown = set(reviewed) - set(entries)
    if unknown:
        print('reviewed, but not in es_ko:', sorted(unknown))

    out, count, bad = {}, Counter(), []
    for w, e in entries.items():
        order = [KO[p] for p in e['p'].split('/') if p in KO]
        ms = reviewed.get(w) or meanings(raw.get(w, []), order, ' ' in w)[0]
        glosses = norm(' '.join(x[1] for x in raw.get(w, [])))
        told = all(norm(re.sub('^to ', '', p.strip())) in glosses for m in ms for p in m.split(','))
        s = 1 if w in package_ai and (w not in reviewed or told) else 0 if told or w not in reviewed else 2
        problem = check(w, e, ms)
        if problem:
            bad.append((w, ms, problem))
        out[w] = f'{s}{"|".join(ms)}'
        count[' ' in w, s] += 1
    for b in bad:
        print('CHECK', *b)
    assert not bad
    data = gzip.compress(json.dumps({'v': 1, 'm': out}, ensure_ascii=False, separators=(',', ':')).encode(), 9, mtime=0)
    (OUT / 'es_en.json.gz').write_bytes(data)
    print(f'words {sum(n for (ph, _), n in count.items() if not ph)}, phrases {sum(n for (ph, _), n in count.items() if ph)}, {len(data) // 1024} KB')
    print({f"{'phrases' if ph else 'words'}, {('Wiktionary', 'AI in the package', 'AI for this app')[s]}": n for (ph, s), n in sorted(count.items())})


def check(w, e, ms):
    if not 1 <= len(ms) <= 3 or len({m.lower() for m in ms}) < len(ms):
        return 'one to three different meanings'
    for m in ms:
        if not m or m != m.strip() or len(m) > (60 if ' ' in w else 45):
            return 'length'
        if re.search(r'[가-힣;|=“”’"]|^to to |^to To ', m) or m.count('(') != m.count(')'):
            return 'letters'
        if m.startswith('to ') and e['p'] == '동사' and ', to ' in m:
            return 'one "to" for each meaning'
    if e['p'] == '동사' and not ms[0].startswith('to ') and w not in ('hay', 'water') and not e['p'].startswith('숙어'):
        return 'a verb without "to"'
    if re.search('속어', ' '.join(e['m'])) and not re.search(r'속어음', ' '.join(e['m'])) and not re.search(r'slang|vulgar|slur|derogatory|offensive|informal|pejorative|colloquial', ' '.join(ms)):
        return 'the Korean says slang'
    return None


if __name__ == '__main__':
    main(sys.argv[1])
