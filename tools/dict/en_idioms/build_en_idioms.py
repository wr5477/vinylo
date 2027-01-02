"""Adds English idioms, phrasal verbs and slang phrases to the English dictionaries (Jun, 1/2 2027: many more idiom cards).

    python3 tools/dict/en_idioms/build_en_idioms.py

Reads every *.tsv next to this file (idiom, ko, es, ja: meanings split by "/"; band 1 easy, 2 middle, 3 hard;
x: words after which it is read literally) and writes
  en_ko.json.gz          {idiom: {p: 숙어, m, h?, x?}}
  en_es, en_ja.json.gz   the same idioms' meanings, ending in 2 (written by AI for this app)
  en_levels.json.gz      a level, spread evenly over the band's ten as idiom_levels.py does
An idiom the dictionary already had is left as it is (added.txt lists ours, so that a rerun updates them).
"someone" or "something" inside an idiom is left out of the key, as the app lets short words stand there; the card
still shows it (h). See README.md.
"""
import csv, glob, gzip, json, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.dirname(HERE))
from en_phrases import phrase_words  # noqa: E402

DICT = os.path.join(HERE, '..', '..', '..', 'app', 'assets', 'dict')
ADDED = os.path.join(HERE, 'added.txt')


def read(name):
    return json.load(gzip.open(os.path.join(DICT, name + '.json.gz'), 'rt', encoding='utf-8'))


def write(name, d):
    with gzip.GzipFile(os.path.join(DICT, name + '.json.gz'), 'wb', mtime=0) as g:
        g.write(json.dumps(d, ensure_ascii=False, separators=(',', ':')).encode('utf-8'))


def meanings(s):
    return list(dict.fromkeys(m.strip() for m in s.split('/') if m.strip()))[:3]


def table(name):
    return csv.DictReader(open(os.path.join(HERE, name), encoding='utf-8'), delimiter='\t', quoting=csv.QUOTE_NONE)


def slang(ko, es, ja, levels):
    """words.txt: slang words the dictionary lacked. senses.txt: slang senses of words it has; "first" gives the
    whole card, "add" puts the sense after the word's own."""
    for r in table('words.txt'):
        for d in (ko, es, ja, levels):
            d.pop(r['word'], None)  # always last, so that a rerun writes the same files
        ko[r['word']] = {'p': r['pos'], 'm': meanings(r['ko'])}
        es[r['word']], ja[r['word']] = [*meanings(r['es']), 2], [*meanings(r['ja']), 2]
        levels[r['word']] = int(r['level'])
    for r in table('senses.txt'):
        w = r['word']
        if r['how'] == 'first':
            if w in ('leng', 'merk'):  # read as forms of other words
                ko[w].pop('b', None)
            ko[w]['m'] = meanings(r['ko'])
            es[w], ja[w] = [*meanings(r['es']), 2], [*meanings(r['ja']), 2]
            continue
        for d, n in ((es, 'es'), (ja, 'ja')):
            old = [m for m in d.get(w, []) if isinstance(m, str)]
            if r[n] not in old:
                d[w] = [*old[:2], r[n], 2]
        if r['ko'] not in ko[w]['m']:
            ko[w]['m'] = [*ko[w]['m'], r['ko']]


def rules(ko):
    """rules.tsv: where an idiom's words only mean what they say. a: one of the words has to stand right before it; v: none
    may; n: forms of its words that don't count; c: it opens (s) or ends (e) a clause; x: as in the other files, added."""
    for k, e in ko.items():
        if ' ' in k:
            for f in 'avnc':
                e.pop(f, None)
    for r in table('rules.tsv'):
        e = ko[r['idiom']]
        if r['rule'] == 'c':
            e['c'] = r['words']
        else:
            e[r['rule']] = list(dict.fromkeys([*(e.get('x', []) if r['rule'] == 'x' else []), *r['words'].split(',')]))


def main():
    ko, es, ja, levels = (read(n) for n in ('en_ko', 'en_es', 'en_ja', 'en_levels'))
    for k in (open(ADDED, encoding='utf-8').read().split('\n') if os.path.exists(ADDED) else []):
        h = ko.pop(k, {}).get('h')
        es['m'].pop(k, None), ja['m'].pop(k, None), levels.pop(k, None), levels.pop(h, None)
    rows = {}
    # written.tsv, by hand, before the others
    for path in sorted((p for p in glob.glob(os.path.join(HERE, '*.tsv')) if not p.endswith('rules.tsv')), key=lambda p: (not p.endswith('written.tsv'), p)):
        for r in csv.DictReader(open(path, encoding='utf-8'), delimiter='\t', quoting=csv.QUOTE_NONE):
            ws = phrase_words(r['idiom'])
            if ws and ' '.join(ws) not in ko:
                rows.setdefault(' '.join(ws), r)
    hangul = re.compile('[ㄱ-ㅎ가-힣]')
    for k, r in rows.items():
        m = {n: meanings(r[n]) for n in ('ko', 'es', 'ja')}
        if not all(m.values()) or hangul.search(r['es'] + r['ja']):
            sys.exit(f'{k}: {m}')
        ko[k] = {'p': '숙어', 'm': m['ko'], **({'h': r['idiom']} if r['idiom'] != k else {}), **({'x': r['x'].split(',')} if r['x'] else {})}
        es['m'][k], ja['m'][k] = [*m['es'], 2], [*m['ja'], 2]
    for band in '123':
        ks = [k for k in rows if rows[k]['band'] == band]
        hard = {k: sorted((levels.get(w, 30) for w in k.split()), reverse=True) for k in ks}
        for i, k in enumerate(sorted(ks, key=lambda k: (hard[k], k))):
            levels[k] = levels[rows[k]['idiom']] = (int(band) - 1) * 10 + 1 + i * 10 // len(ks)
    slang(ko, es['m'], ja['m'], levels)
    rules(ko)
    for n, d in (('en_ko', ko), ('en_es', es), ('en_ja', ja), ('en_levels', levels)):
        write(n, d)
    open(ADDED, 'w', encoding='utf-8').write('\n'.join(sorted(rows)) + '\n')
    print(len(rows), 'added;', sum(' ' in k for k in ko), 'idioms in all')


if __name__ == '__main__':
    main()
