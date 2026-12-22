"""Spreads idiom levels evenly within their band and writes them into the app's level files.

Reads tools/dict/review/levels/{en,ko}_idioms_levels.tsv (made in the dictionary review). The
review gave each idiom a band (초급 1-10, 중급 11-20, 고급 21-30) and a level of "its hardest word
+ 2", which piles most idioms on a band's first level (622 of 1,011 English ones on Lv.11). Here
the idioms of a band are put in order (that level, then the sum of their words' levels, then the
idiom) and dealt out over the band's ten levels in equal shares.

The level goes in assets/dict/{en,ko}_levels.json.gz under the idiom with its spaces ("give up",
"기대를 걸다"); Dictionaries.levelIn finds a key with spaces only when it matches exactly. The
new level is also written back to the TSV's spread_level column.

    python tools/dict/idiom_levels.py
"""
import csv, gzip, json, os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
REVIEW = os.path.join(ROOT, 'tools', 'dict', 'review', 'levels')
ASSETS = os.path.join(ROOT, 'app', 'assets', 'dict')
BANDS = {'초급': 1, '중급': 11, '고급': 21}


def key(idiom, lang):
    k = ' '.join(idiom.split())
    return k.lower().replace('’', "'") if lang == 'en' else k


def spread(rows):
    by_band = {}
    for r in rows:
        by_band.setdefault(r['band'], []).append(r)
    for band, rs in by_band.items():
        lo = BANDS[band]
        def words(r):
            return sum(int(w.rsplit(':', 1)[1]) for w in r['words:new_level'].split() if ':' in w and w.rsplit(':', 1)[1].isdigit())
        rs.sort(key=lambda r: (int(r['idiom_level']), words(r), r['idiom']))
        for i, r in enumerate(rs):
            r['spread_level'] = str(lo + i * 10 // len(rs))


def main():
    for lang in ('en', 'ko'):
        path = os.path.join(REVIEW, f'{lang}_idioms_levels.tsv')
        with open(path, encoding='utf-8') as f:
            reader = csv.DictReader(f, delimiter='\t')
            fields = [c for c in reader.fieldnames if c != 'spread_level']
            rows = list(reader)
        spread(rows)
        cols = fields[:fields.index('idiom_level') + 1] + ['spread_level'] + fields[fields.index('idiom_level') + 1:]
        with open(path, 'w', encoding='utf-8', newline='') as f:
            w = csv.DictWriter(f, cols, delimiter='\t', lineterminator='\n', extrasaction='ignore')
            w.writeheader()
            w.writerows(rows)
        lp = os.path.join(ASSETS, f'{lang}_levels.json.gz')
        levels = json.load(gzip.open(lp, 'rt', encoding='utf-8'))
        for r in rows:
            levels[key(r['idiom'], lang)] = int(r['spread_level'])
        with gzip.GzipFile(lp, 'wb', mtime=0) as g:
            g.write(json.dumps(levels, ensure_ascii=False, separators=(',', ':')).encode('utf-8'))
        counts = {}
        for r in rows:
            counts[int(r['spread_level'])] = counts.get(int(r['spread_level']), 0) + 1
        print(lang, len(rows), 'idioms;', ' '.join(f'{k}:{counts[k]}' for k in sorted(counts)))


if __name__ == '__main__':
    main()
