"""Builds the Korean -> Spanish word cards: app/assets/dict/ko_es.json.gz (CC BY-SA). See README.md.

  python3 tools/dict/ko_es/build_ko_es_dict.py

The Korean side (words, endings, idioms, levels) is that of ko_en.json.gz; this file only holds a Spanish meaning for
each English one, paired by place:
  e: word -> "2amar, querer|adorar//hora": who wrote them (2: AI for this app, 0: krdict), then the word's groups of
     meanings; "=" where a meaning would repeat an earlier one of its group
  i: idiom -> the same with one group
  x: "안다#assume" -> the verb's sense in a set phrase, for the ones its own entry lacks
"""
import gzip
import json
import sys
from collections import Counter
from pathlib import Path

import check

HERE = Path(__file__).parent
DICT = HERE.parents[2] / 'app/assets/dict'
sys.path.insert(0, str(HERE.parent / 'ko'))
from add_song_idioms import load  # noqa: E402


def main():
    app = json.load(gzip.open(DICT / 'ko_en.json.gz'))
    krdict = check.read(HERE / 'krdict.txt')
    ai = {**check.read(HERE / 'written_rare.txt'), **check.read(HERE / 'written_common.txt'), **check.read(HERE / 'reviewed.txt')}
    got = {**{w: (g, 0) for w, g in krdict.items()}, **{w: (g, 2) for w, g in ai.items()}}
    got.update({k: ([es], 2) for k, (_, _, es, _) in load().items()})  # the idioms of ko/song_idioms.tsv
    count, missing, wrong = Counter(), [], []

    def text(key, shape):
        if key not in got:
            missing.append(key)
            return None
        groups, who = got.pop(key)
        if [len(g) for g in groups] != shape or any(m == '?' for g in groups for m in g):
            wrong.append(key)
            return None
        count[who] += 1
        return str(who) + '//'.join('|'.join(g) for g in groups)

    e = {w: text(w, [len(h[2]) for h in hs]) for w, hs in app['e'].items()}
    i = {k: text(k, [len(ms)]) for k, ms in app['ki'].items()}
    known = {(w, m) for w, hs in app['e'].items() for h in hs for m in h[2]}
    extra = {f'{l}#{m}' for rows in app['co'].values() for _, l, m, _, show in rows if m and not show and (l, m) not in known}
    x = {k: text(k, [1]) for k in sorted(extra)}
    print('missing', len(missing), missing[:40], '\nanother shape', len(wrong), wrong[:40], '\nnot in the app', len(got), list(got)[:20])
    data = {'v': 1, 'e': {k: v for k, v in e.items() if v}, 'i': {k: v for k, v in i.items() if v}, 'x': {k: v for k, v in x.items() if v}}
    gz = gzip.compress(json.dumps(data, ensure_ascii=False, separators=(',', ':')).encode(), 9, mtime=0)
    (DICT / 'ko_es.json.gz').write_bytes(gz)
    print(f"ko_es {len(gz) / 1024:.0f} KB; words {len(data['e'])} of {len(app['e'])}, idioms {len(data['i'])} of {len(app['ki'])}; 2 AI, 0 krdict: {dict(count)}")


if __name__ == '__main__':
    main()
