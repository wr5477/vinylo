"""Puts song_idioms.tsv into the Korean dictionary (ko_en.json.gz) and its levels; run it again after either is built anew,
then tools/dict/ko_es/build_ko_es_dict.py, which takes the Spanish from the same file.

  python3 tools/dict/ko/add_song_idioms.py

A pair (눈/s/부시다) becomes a shown row of "co", so that the app finds it by the noun and the verb in any form; a text
(보고 싶다) goes on the list "kl". 마음 idioms are added with 맘 too. Within a band the levels go up with those of the words.
"""
import gzip
import json
import re
from pathlib import Path

from check_song_idioms import pair_key, problems, rows

HERE = Path(__file__).parent
DICT = HERE.parents[2] / 'app/assets/dict'
BANDS = {'초급': 1, '중급': 11, '고급': 21}


def load():
    """key -> (pair or None, [English], [Spanish], band), with the 맘 variants."""
    out = {}
    for key, kind, en, es, band in rows(HERE / 'song_idioms.tsv'):
        pair = tuple(kind[5:].split('/')) if kind != 'text' else None
        en, es = ([m.strip() for m in x.split(' / ')] for x in (en, es))
        out[key] = (pair, en, es, band)
        if re.search(r'(^| )마음(?=[을이에 ])', key):
            short = re.sub(r'(^| )마음(?=[을이에 ])', r'\1맘', key)
            out.setdefault(short, (('맘', *pair[1:]) if pair else None, en, es, band))
    return out


def write(name, data):
    (DICT / name).write_bytes(gzip.compress(json.dumps(data, ensure_ascii=False, separators=(',', ':')).encode(), 9, mtime=0))


def main():
    d, levels = (json.load(gzip.open(DICT / f'{n}.json.gz')) for n in ('ko_en', 'ko_levels'))
    for r in rows(HERE / 'song_idioms.tsv'):
        assert not problems(r, d['e']), (r, problems(r, d['e']))
    literal, new = set(d['kl']), load()
    for key, (pair, en, _, _) in new.items():
        d['ki'][key] = en
        if pair is None:
            literal.add(key)
            continue
        noun, role, verb = pair
        assert pair_key(*pair) == key
        co = d['co'].setdefault(noun, [])
        same = next((r for r in co if r[0] == role and r[1] == verb), None)
        if same:
            same[4] = True
        else:
            co.insert(0, [role, verb, '', '', True])
    d['kl'] = sorted(literal)
    hard = {k: sum(levels.get(w) or levels.get(re.sub('(을|를|이|가|에|은|는|도)$', '', w)) or 10 for w in k.split()) for k in new}
    for band, first in BANDS.items():
        ks = sorted((k for k, v in new.items() if v[3] == band), key=lambda k: (hard[k], k))
        for i, k in enumerate(ks):
            levels[k] = first + i * 10 // len(ks)
    write('ko_en.json.gz', d)
    write('ko_levels.json.gz', levels)
    print(f"{len(new)} idioms ({sum(v[0] is not None for v in new.values())} pairs); the dictionary now has {len(d['ki'])}")


if __name__ == '__main__':
    main()
