"""Materials for reviewing the Korean word cards, word by word (most frequent in lyrics first).

  python -I -X utf8 prep_ko.py <ko_senses.json.gz> <ko_en.json.gz> <ko.jsonl> <out dir> [kaikki_ko.jsonl]

Writes, under <out dir>:
  ko_words.tsv        every lyric word the dictionary knows: rank, lemma, lyric count
  missing_words.tsv   lyric words the analyzer cannot read, most frequent first (with a line)
  ko_idioms.tsv       krdict idioms whose words meet in a lyric line, most frequent first
  ko_words/batch_NNNN.json   20 words a batch, each with every krdict sense (id h<homonym>.<sense>),
                      the card as the app shows it now, 3 lyric lines, lyric noun pairs and, when
                      given, Wiktionary's English glosses (for comparison only)
  progress.json       batch -> status, for the review runs
"""
import collections
import gzip
import json
import os
import re
import sys

sys.path.insert(0, r'D:\dev\swe_2026-2\tools\dict\ko')
from ko_analyze import KoDict  # noqa: E402

BATCH = 20
HANGUL = re.compile('[\uac00-\ud7a3]+')


def kaikki_glosses(path, want):
    """{word: [gloss, ...]} for the words in want, from a kaikki.org Korean JSONL."""
    out = collections.defaultdict(list)
    if not path or not os.path.exists(path):
        return out
    with open(path, encoding='utf-8') as f:
        for line in f:
            i = line.find('"word": "')
            if i < 0:
                continue
            w = line[i + 9:line.find('"', i + 9)]
            if w not in want:
                continue
            try:
                e = json.loads(line)
            except ValueError:
                continue
            for s in e.get('senses', ()):
                g = (s.get('glosses') or [''])[-1].rstrip(':').strip()  # the sense itself, not its heading
                t = f"{e.get('pos', '')}: {g}"[:120]
                if g and t not in out[w] and len(out[w]) < 12:
                    out[w].append(t)
    return out


def main(senses_path, dict_path, lyrics_path, out, kaikki=None):
    ks = json.load(gzip.open(senses_path, 'rt', encoding='utf-8'))
    senses, freq, pairs = ks['senses'], ks['freq'], ks['pairs']
    kd = KoDict(dict_path)

    # every lyric line once, with its song
    lines, seen = [], set()
    for row in open(lyrics_path, encoding='utf-8'):
        s = json.loads(row)
        song = f"{s.get('artist', '')} - {s.get('track', '')}"
        for ln in (s.get('lyrics') or '').split('\n'):
            ln = ln.strip()
            if ln and HANGUL.search(ln) and ln not in seen:
                seen.add(ln)
                lines.append((ln, song))

    # each word's top reading, read once
    reading, missing = {}, collections.Counter()
    missing_line = {}
    examples = collections.defaultdict(list)
    for ln, song in lines:
        toks = ln.split()
        for i, tok in enumerate(toks):
            w = ''.join(HANGUL.findall(tok))
            if not w:
                continue
            if w not in reading:
                a = kd.analyze(w)
                reading[w] = a[0]['lemma'] if a else None
            lem = reading[w]
            if lem is None:
                missing[w] += 1
                missing_line.setdefault(w, ln)
                continue
            ex = examples[lem]
            if len(ex) < 3 and all(e['song'] != song for e in ex):
                ex.append({'line': ln, 'word': tok, 'song': song})

    os.makedirs(out, exist_ok=True)
    with open(os.path.join(out, 'missing_words.tsv'), 'w', encoding='utf-8') as f:
        f.write('word\tcount\tline\n')
        for w, c in missing.most_common():
            f.write(f'{w}\t{c}\t{missing_line[w]}\n')

    words = [w for w, _ in sorted(freq.items(), key=lambda x: -x[1]) if w in senses]
    with open(os.path.join(out, 'ko_words.tsv'), 'w', encoding='utf-8') as f:
        f.write('rank\tlemma\tcount\n')
        for i, w in enumerate(words):
            f.write(f'{i + 1}\t{w}\t{freq[w]}\n')

    # krdict idioms whose words all meet in one lyric line (stems, rough), most frequent first
    stem = lambda x: x[:-1] if x.endswith('다') else x  # noqa: E731
    idi = []
    for phrase, en, ko in ks['idioms']:
        parts = [re.sub('[을를이가에의도는은]$', '', p) for p in phrase.split()]
        keys = [stem(p)[:2] for p in parts if p]
        if len(set(keys)) < 2 or min(map(len, keys)) < 2:
            continue
        idi.append((phrase, en, ko, keys))
    count = collections.Counter()
    first = {}
    grams = collections.defaultdict(set)
    for n, (ln, _) in enumerate(lines):
        for i in range(len(ln) - 1):
            grams[ln[i:i + 2]].add(n)
    for phrase, en, ko, keys in idi:
        hit = set.intersection(*[grams.get(k, set()) for k in keys])
        for n in sorted(hit):
            if all(k in lines[n][0] for k in keys):
                count[phrase] += 1
                first.setdefault(phrase, lines[n][0])
    meta = {p: (en, ko) for p, en, ko, _ in idi}
    with open(os.path.join(out, 'ko_idioms.tsv'), 'w', encoding='utf-8') as f:
        f.write('idiom\tlines\tenglish\tmeaning\tline\n')
        for p, c in count.most_common():
            f.write(f'{p}\t{c}\t{meta[p][0]}\t{meta[p][1]}\t{first[p]}\n')

    gl = kaikki_glosses(kaikki, set(words))
    bdir = os.path.join(out, 'ko_words')
    os.makedirs(bdir, exist_ok=True)
    progress = {}
    for b in range(0, len(words), BATCH):
        items = []
        for w in words[b:b + BATCH]:
            sense_list = []
            for k, h in enumerate(senses[w]):
                pos, level = h[0], h[1]
                for i, s in enumerate(h[3]):
                    sense_list.append({'id': f'h{k + 1}.{i + 1}', 'pos': pos, 'level': level, 'en': s['en'][:80],
                                       'def': s['endef'][:110], 'lyric_pairs': s.get('n', 0)})
            card = [{'pos': h[0], 'meanings': h[2]} for h in kd.e.get(w, [])]
            top = sorted(pairs.get(w, {}).items(), key=lambda x: -x[1])[:8]
            item = {'rank': b + len(items) + 1, 'lemma': w, 'lyric_count': freq[w], 'senses': sense_list,
                    'card_now': card, 'lines': examples.get(w, []),
                    'noun_pairs': [f'{k.split("|")[0]} ({k.split("|")[1]}) x{c}' for k, c in top]}
            if gl.get(w):
                item['wiktionary'] = gl[w]
            items.append(item)
        name = f'batch_{b // BATCH + 1:04d}.json'
        json.dump(items, open(os.path.join(bdir, name), 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
        progress[name] = 'todo'
    pp = os.path.join(out, 'progress.json')
    if os.path.exists(pp):
        old = json.load(open(pp, encoding='utf-8'))
        progress.update({k: v for k, v in old.items() if k in progress})
    json.dump(progress, open(pp, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    print(f'{len(lines)} lines, {len(words)} words in {len(progress)} batches, {len(missing)} missing words, '
          f'{len(count)} idioms met, wiktionary for {len(gl)} words')


if __name__ == '__main__':
    main(*sys.argv[1:])
