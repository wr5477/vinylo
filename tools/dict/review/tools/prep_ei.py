"""Materials for reviewing English idioms / phrasal verbs (step 4 of HANDOFF.md).

  python -I -X utf8 prep_ei.py <en_ko.json.gz> <en_idioms_judged.json> <review dir> <lyrics.jsonl> [...]

Candidates: entries with p == "숙어" in en_ko.json.gz (app now: m meanings, h written form, x
not-before words) + Gemini judgments in en_idioms_judged.json (keep=true, or keep=false with
songs >= 20). Each gets up to 8 lyric lines (different songs) where its words meet (inflected
first word; up to 2 words between, as in "let it go"), the words that follow the match most often,
and the match count. Most songs first. Writes <review dir>/en_idioms/batch_NNNN.json (25 items).
"""
import collections
import gzip
import json
import os
import re
import sys

BATCH = 25
WORD = re.compile(r"[a-z][a-z']*")


def main(dict_path, judged_path, out, *lyrics):
    d = json.load(gzip.open(dict_path, 'rt', encoding='utf-8'))
    judged = json.load(open(judged_path, encoding='utf-8'))
    base = lambda w: d[w]['b'] if w in d and 'b' in d[w] else w  # noqa: E731

    items = {}
    for k, v in d.items():
        if v.get('p') == '숙어':
            items[k] = {'idiom': k, 'app_now': {x: v[x] for x in ('m', 'h', 'x') if x in v}, 'judged': None}
    for k, v in judged.items():
        if v.get('keep') or v.get('songs', 0) >= 20:
            it = items.setdefault(k, {'idiom': k, 'app_now': None, 'judged': None})
            it['judged'] = {x: v[x] for x in ('keep', 'literal', 'ko', 'songs', 'pos') if x in v}

    lines, seen = [], set()
    for path in lyrics:
        for row in open(path, encoding='utf-8'):
            s = json.loads(row)
            song = f"{s.get('artist', '')} - {s.get('track', '')}"
            for ln in (s.get('lyrics') or '').split('\n'):
                ln = ln.strip()
                if ln and ln not in seen and WORD.search(ln.lower()):
                    seen.add(ln)
                    lines.append((ln, song))
    toks = []
    index = collections.defaultdict(set)
    for n, (ln, _) in enumerate(lines):
        ts = [base(t) for t in WORD.findall(ln.lower().replace('’', "'"))]
        toks.append(ts)
        for t in set(ts):
            index[t].add(n)

    for k, it in items.items():
        want = [base(w) for w in WORD.findall(k.lower())]
        hits, after = [], collections.Counter()
        if want:
            cand = set.intersection(*[index.get(w, set()) for w in set(want)])
            for n in sorted(cand):
                ts = toks[n]
                for i, t in enumerate(ts):
                    if t != want[0]:
                        continue
                    j, good = i, True
                    for w in want[1:]:
                        gap = 3 if len(want) == 2 else 1  # "let it go", "pick me up"
                        for m in range(j + 1, min(j + 1 + gap, len(ts))):
                            if ts[m] == w:
                                j = m
                                break
                        else:
                            good = False
                            break
                    if good:
                        hits.append(n)
                        if j + 1 < len(ts):
                            after[ts[j + 1]] += 1
                        break
        it['lyric_lines'] = len(hits)
        it['next_words'] = [f'{w} x{c}' for w, c in after.most_common(8)]
        picked, songs = [], set()
        for n in hits:
            if lines[n][1] not in songs:
                songs.add(lines[n][1])
                picked.append({'line': lines[n][0], 'song': lines[n][1]})
            if len(picked) == 8:
                break
        it['lines'] = picked

    order = sorted(items.values(), key=lambda x: (-((x['judged'] or {}).get('songs') or 0), -x['lyric_lines'], x['idiom']))
    bdir = os.path.join(out, 'en_idioms')
    os.makedirs(bdir, exist_ok=True)
    for b in range(0, len(order), BATCH):
        with open(os.path.join(bdir, f'batch_{b // BATCH + 1:04d}.json'), 'w', encoding='utf-8') as f:
            json.dump(order[b:b + BATCH], f, ensure_ascii=False, indent=1)
    print(f'{len(order)} items, {(len(order) + BATCH - 1) // BATCH} batches; app {sum(1 for x in order if x["app_now"])}; '
          f'no lyric line {sum(1 for x in order if not x["lines"])}')


if __name__ == '__main__':
    main(*sys.argv[1:])
