"""Builds the Korean -> Japanese word cards: app/assets/dict/ko_ja.json.gz (CC BY-SA). See README.md.

  python3 tools/dict/ko_ja/build_ko_ja_dict.py

As ../ko_es/build_ko_es_dict.py: the Korean side (words, endings, idioms, levels) is that of ko_en.json.gz; this file
only holds a Japanese meaning for each English one, paired by place:
  e: word -> "2愛する|=//時間": who wrote them (2: AI for this app), then the word's groups of meanings; "=" where a
     meaning would repeat an earlier one of its group
  i: idiom -> the same with one group
  x: "안다#assume" -> the verb's sense in a set phrase, for the ones its own entry lacks
"""
import gzip
import json
from pathlib import Path

import check

HERE = Path(__file__).parent
DICT = HERE.parents[2] / 'app/assets/dict'
# the later file wins
FILES = ['written_rare.txt', 'written_common.txt', 'idioms.txt', 'reviewed.txt']


def main():
    app = json.load(gzip.open(DICT / 'ko_en.json.gz'))
    got = {}
    for f in FILES:
        if (HERE / f).exists():
            got.update(check.read(HERE / f))
    missing, wrong = [], []

    def text(key, shape):
        groups = got.pop(key, None)
        if groups is None:
            missing.append(key)
            return None
        if [len(g) for g in groups] != shape or check.problems(groups):
            wrong.append(key)
            return None
        return '2' + '//'.join('|'.join(g) for g in groups)

    e = {w: text(w, [len(h[2]) for h in hs]) for w, hs in app['e'].items()}
    i = {k: text(k, [len(ms)]) for k, ms in app['ki'].items()}
    known = {(w, m) for w, hs in app['e'].items() for h in hs for m in h[2]}
    extra = {f'{l}#{m}' for rows in app['co'].values() for _, l, m, _, show in rows if m and not show and (l, m) not in known}
    x = {k: text(k, [1]) for k in sorted(extra)}
    print('missing', len(missing), missing[:40], '\nanother shape or not Japanese', len(wrong), wrong[:40], '\nnot in the app', len(got), list(got)[:20])
    data = {'v': 1, 'e': {k: v for k, v in e.items() if v}, 'i': {k: v for k, v in i.items() if v}, 'x': {k: v for k, v in x.items() if v}}
    gz = gzip.compress(json.dumps(data, ensure_ascii=False, separators=(',', ':')).encode(), 9, mtime=0)
    (DICT / 'ko_ja.json.gz').write_bytes(gz)
    print(f"ko_ja {len(gz) / 1024:.0f} KB; words {len(data['e'])} of {len(app['e'])}, idioms {len(data['i'])} of {len(app['ki'])}")


if __name__ == '__main__':
    main()
