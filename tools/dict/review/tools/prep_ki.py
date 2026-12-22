"""Materials for reviewing Korean idioms (step 2 of HANDOFF.md).

  python -I -X utf8 prep_ki.py <ko_en.json.gz> <ko_idioms.tsv> <out/ko_words dir> <ko.jsonl> <review dir>

Candidates, merged by written form:
  (a) idioms the app has now (key `ki` of ko_en.json.gz) with their meanings
  (b) krdict idioms met in lyrics (ko_idioms.tsv)
  (c) noun-verb pairs a word review judged "숙어 짝: <english>" (out/ko_words/*.json)
Each item gets up to 6 lyric lines (different songs) where its words meet, and the line count.
Writes <review dir>/ko_idioms/batch_NNNN.json (25 items each).
"""
import collections
import glob
import gzip
import json
import os
import re
import sys

sys.dont_write_bytecode = True  # never write into the app repository
sys.path.insert(0, r'D:\dev\swe_2026-2\tools\dict\ko')
from ko_analyze import KoDict  # noqa: E402

BATCH = 25
HANGUL = re.compile('[\uac00-\ud7a3]+')
PARTICLE = re.compile('(을|를|이|가|에|에서|의|도|는|은|으로|로|와|과|까지|부터|이랑|랑)$')


def has_final(s):
    c = ord(s[-1]) - 0xAC00
    return 0 <= c < 11172 and c % 28 != 0


def written(noun, role, verb):
    if role == 'o':
        return f'{noun}{"을" if has_final(noun) else "를"} {verb}'
    if role == 's':
        return f'{noun}{"이" if has_final(noun) else "가"} {verb}'
    if role == 'e':
        return f'{noun}에 {verb}'
    if role == 't':
        return f'{noun}{"은" if has_final(noun) else "는"} {verb}'
    return f'{noun} {verb}'


def main(dict_path, tsv, words_dir, lyrics_path, out):
    kd = KoDict(dict_path)
    items = collections.OrderedDict()

    def item(form):
        return items.setdefault(form, {'idiom': form, 'sources': [], 'app_now': None, 'krdict': None,
                                       'word_review': []})

    for form, ms in kd.idioms.items():
        it = item(form)
        it['sources'].append('app')
        it['app_now'] = ms
    for row in list(open(tsv, encoding='utf-8'))[1:]:
        p = row.rstrip('\n').split('\t')
        if len(p) < 4:
            continue
        it = item(p[0])
        it['sources'].append('krdict')
        it['krdict'] = {'en': p[2], 'meaning_ko': p[3]}
    for f in sorted(glob.glob(os.path.join(words_dir, '*.json'))):
        for r in json.load(open(f, encoding='utf-8')):
            for k, v in (r.get('pairs') or {}).items():
                if not v.startswith('숙어 짝'):
                    continue
                m = re.match(r'^(\S+) \((\w)\)$', k)
                if not m:
                    continue
                form = written(m.group(1), m.group(2), r['lemma'])
                it = item(form)
                if 'pair' not in it['sources']:
                    it['sources'].append('pair')
                it['word_review'].append(v.split(':', 1)[1].strip())

    # lyric lines once, each token's lemmas
    lines, seen = [], set()
    for row in open(lyrics_path, encoding='utf-8'):
        s = json.loads(row)
        song = f"{s.get('artist', '')} - {s.get('track', '')}"
        for ln in (s.get('lyrics') or '').split('\n'):
            ln = ln.strip()
            if ln and HANGUL.search(ln) and ln not in seen:
                seen.add(ln)
                lines.append((ln, song))
    lem_cache = {}

    def lemmas(tok):
        w = ''.join(HANGUL.findall(tok))
        if w not in lem_cache:
            lem_cache[w] = {c['lemma'] for c in kd.analyze(w)[:3]} if w else set()
        return w, lem_cache[w]

    toks = [[lemmas(t) for t in ln.split()] for ln, _ in lines]
    by_syll = collections.defaultdict(set)
    for n, (ln, _) in enumerate(lines):
        for ch in set(ln):
            by_syll[ch].add(n)

    def parts_of(form):
        form = re.sub(r'\([^)]*\)', '', form)
        out = []
        for p in form.split():
            p = ''.join(HANGUL.findall(p))
            if not p:
                continue
            if p.endswith('다') and len(p) >= 2:
                out.append(('v', p, p[:-1]))
            else:
                base = PARTICLE.sub('', p) if len(p) > 1 else p
                out.append(('n', base or p, base or p))
        return out

    def matches(part, tok):
        kind, lemma, base = part
        w, lems = tok
        if not w:
            return False
        if kind == 'v':
            return lemma in lems or (len(base) >= 2 and w.startswith(base))
        return lemma in lems or w.startswith(base)

    for form, it in items.items():
        parts = parts_of(form)
        if not parts:
            it['lyric_lines'], it['lines'] = 0, []
            continue
        cand = by_syll.get(parts[0][2][0], set())
        hits = []
        for n in sorted(cand):
            ts = toks[n]
            ok = False
            for i, t in enumerate(ts):
                if not matches(parts[0], t):
                    continue
                j, good = i, True
                for p in parts[1:]:
                    for k in range(j + 1, min(j + 4, len(ts))):
                        if matches(p, ts[k]):
                            j = k
                            break
                    else:
                        good = False
                        break
                if good:
                    ok = True
                    break
            if ok:
                hits.append(n)
        it['lyric_lines'] = len(hits)
        picked, songs = [], set()
        for n in hits:
            if lines[n][1] not in songs:
                songs.add(lines[n][1])
                picked.append({'line': lines[n][0], 'song': lines[n][1]})
            if len(picked) == 6:
                break
        it['lines'] = picked
        it['word_review'] = sorted(set(it['word_review']))

    all_items = sorted(items.values(), key=lambda x: (-x['lyric_lines'], x['idiom']))
    bdir = os.path.join(out, 'ko_idioms')
    os.makedirs(bdir, exist_ok=True)
    for b in range(0, len(all_items), BATCH):
        with open(os.path.join(bdir, f'batch_{b // BATCH + 1:04d}.json'), 'w', encoding='utf-8') as f:
            json.dump(all_items[b:b + BATCH], f, ensure_ascii=False, indent=1)
    src = collections.Counter(s for it in all_items for s in it['sources'])
    print(f'{len(all_items)} items, {(len(all_items) + BATCH - 1) // BATCH} batches; sources {dict(src)}; '
          f'no lyric line: {sum(1 for x in all_items if not x["lyric_lines"])}')


if __name__ == '__main__':
    main(*sys.argv[1:])
