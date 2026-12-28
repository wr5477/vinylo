"""Checks the Japanese and Spanish word cards against a lot of real lyrics (docs/dictionary_roadmap.md).

    python lyrics_check.py songs <dir>           # wide.jsonl of lyrics_fetch.py -> es.jsonl, ja.jsonl: one of each song,
                                                 # "set" a (to fill from) or b (to measure with), whole singers in one
    dart compile exe tool/dict_lines.dart -o /tmp/dict_lines && /tmp/dict_lines <dir>      # how the app reads every line (in app/)
    python lyrics_check.py words <dir> [a|b]     # share of words found, the missed ones -> <lang>_missed_<set>.tsv
    python lyrics_check.py groups <dir> [a|b]    # words often sung together that are no phrase yet -> <lang>_groups.tsv
    python lyrics_check.py counts <dir>          # songs per word and phrase -> es|ja/song_counts.tsv, for the levels

Lyrics stay outside the repository: only counts and words are kept.
"""
import collections, gzip, hashlib, json, math, os, re, sys

KANA, KANJI, LETTER = re.compile('[ぁ-ゖァ-ヺ]'), re.compile('[㐀-鿿々]'), re.compile(r'[^\W\d_]')
norm = lambda s: re.sub(r'[\W_]+', '', s.lower())


def songs(d):
    """One copy of every song: another version shares most of its lines."""
    rows = [json.loads(l) for l in open(f'{d}/wide.jsonl', encoding='utf-8')]
    rows = [r for r in rows if 'lyrics' in r]
    rows.sort(key=lambda r: not r['old'])
    for lang in ('es', 'ja'):
        have, titles, out = {}, set(), []
        for r in rows:
            t = r['lyrics']
            if r['lang'] != lang or len(t) < 80:
                continue
            kana, kanji, letters = len(KANA.findall(t)), len(KANJI.findall(t)), len(LETTER.findall(t))
            if lang == 'ja' and (kana < 60 or kana < .15 * (kana + kanji) or kana + kanji < .3 * letters):
                continue
            if lang == 'es' and (kana + kanji > 10 or letters < 150 or not re.search(r'\b(que|el|los|una|para|por|pa)\b', t.lower())):
                continue
            title = norm(re.sub(r'[(\[].*|feat.*| - .*(live|remix|version|ver).*', '', r['track'].lower()))
            lines = {norm(l) for l in t.split('\n')}
            lines = {l for l in lines if len(l) >= (6 if lang == 'ja' else 12)}
            if len(lines) < 5:
                continue
            same = collections.Counter(i for l in lines for i in have.get(l, ()))
            if same and max(same.values()) >= .35 * len(lines):
                continue
            if (norm(r['artist']), title) in titles:
                continue
            titles.add((norm(r['artist']), title))
            for l in lines:
                have.setdefault(l, []).append(len(out))
            half = 'a' if r['genre'] == 'first list' or int(hashlib.md5(norm(r['by']).encode()).hexdigest(), 16) % 100 < 40 else 'b'
            out.append({'id': len(out), 'set': half, 'old': r['old'], 'genre': r['genre'], 'by': r['by'], 'lyrics': t})
        with open(f'{d}/{lang}.jsonl', 'w', encoding='utf-8') as f:
            f.writelines(json.dumps(x, ensure_ascii=False) + '\n' for x in out)
        c = collections.Counter(x['set'] for x in out)
        print(lang, len(out), 'songs', dict(c), 'of the first list', sum(x['old'] for x in out), dict(collections.Counter(x['genre'] for x in out)))


def load(d, lang, half=None):
    about = [json.loads(l) for l in open(f'{d}/{lang}.jsonl', encoding='utf-8')]
    for row in open(f'{d}/{lang}_read.jsonl', encoding='utf-8'):
        r = json.loads(row)
        a = about[r['id']]
        if (half and a['set'] != half) or (lang == 'es' and r['lang'] not in ('es', None)):
            continue
        yield a, r


SOUND = re.compile(r"(?:(?:o+h*|u+h*|a+h*|e+h*|i+h*|h+a+h*|h+e+y*|y+e+a*h*|y+a+h*|l+[aeo]+h*|n+a+h*|d+[au]+h*|wh?o+a*h*|w+[aeiu]*|m+|hm+|a+y+|hu+h|ta|to+|pa|pu|ra|re|ri|ro|ru|tra|sha|bra|rra|chu|bi|di|ti|tu|ba|bo|be|go|br+|pr+|gr+|sk+rr*t*|wu+h*|yu+h*|yi+h*|ja|je|ji|jo|la|le|lo|lai|lei|ley)[-']?)+$")


def words(d, half):
    for lang in ('es', 'ja'):
        found = total = names = foreign = 0
        missed, where = collections.Counter(), collections.defaultdict(set)
        for a, r in load(d, lang, half):
            for text, ws, *_ in r['lines']:
                caps = text == text.upper()
                for w, i, key, head, kind, *_ in ws:
                    if lang == 'es':
                        if not key:
                            continue
                        if kind != 'es':
                            foreign += 1
                            continue
                        if head is None and (SOUND.match(key) or len(key) < 2):
                            continue
                        if head is None and i and w[0] != w[0].lower() and not caps:
                            names += 1
                            continue
                    elif not (KANA.search(w) or KANJI.search(w)) or head is None and re.fullmatch('[ぁぃぅぇぉっァィゥェォッーあいうえおアイウエオらラなナはハやヤわワんンルるパぱダだシャュョ]+', w):
                        continue
                    total += 1
                    if head is None:
                        missed[key.lower()] += 1
                        where[key.lower()].add(a['id'])
                    else:
                        found += 1
        print(f'{lang} {half or "all"}: {100 * found / total:.2f}% of {total} words found; kinds missed {len(missed)}; names {names}, other language {foreign}')
        with open(f'{d}/{lang}_missed_{half or "all"}.tsv', 'w', encoding='utf-8') as f:
            for w, c in sorted(missed.items(), key=lambda x: (-len(where[x[0]]), -x[1])):
                f.write(f'{w}\t{c}\t{len(where[w])}\n')


def assets():
    return os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../app/assets/dict')


def asset(name):
    return json.loads(gzip.open(f'{assets()}/{name}.json.gz').read())


def groups(d, half):
    """Words often next to each other: how many songs, and how much oftener than by chance."""
    for lang in ('es', 'ja'):
        songs_of, one, total = collections.defaultdict(set), collections.Counter(), 0
        inside = collections.Counter()
        entries = asset(f'{lang}_ko')
        known = {k for k in entries['e'] if ' ' in k} if lang == 'es' else {x[4].replace(' ', '') for x in entries['i']} | {x[0] for x in entries['i']} | set(entries['e']) | set(entries['s'])
        verb = {k for k, v in entries['e'].items() if '동사' in v['p']} if lang == 'es' else None
        for a, r in load(d, lang, half):
            for line in r['lines']:
                runs = [[]]
                if lang == 'es':
                    for w, i, key, head, kind, *_ in line[1]:
                        if kind != 'es' or not key:
                            runs.append([])
                            continue
                        x = head if head in verb and re.search('[aei]r$', head) else {'pa': 'para', "pa'": 'para', "to'": 'todo', 'to': 'todo', "na'": 'nada', 'na': 'nada'}.get(key, key)
                        runs[-1].append((key, x, True))
                    # a comma ends a group
                    text, runs2 = line[0].split(), [[]]
                    n = 0
                    for run in runs:
                        for y in run:
                            runs2[-1].append(y)
                        runs2.append([])
                    runs = runs2
                else:
                    at = 0
                    for surface, base, pos, detail in line[3]:
                        k = line[0].find(surface, at)
                        if k > at or pos == '記号':
                            runs.append([])
                        at = k + len(surface)
                        if pos != '記号':
                            runs[-1].append((surface, base, pos not in ('助詞', '助動詞') and detail not in ('非自立', '接尾')))
                for run in runs:
                    for i in range(len(run)):
                        one[run[i][1]] += 1
                        total += 1
                        for n in range(2, 7 if lang == 'ja' else 6):
                            if i + n > len(run):
                                break
                            g = run[i:i + n]
                            if not any(x[2] for x in g):
                                continue
                            key = ' '.join([x[0] for x in g[:-1]] + [g[-1][1]]) if lang == 'ja' else ' '.join(x[1] for x in g)
                            songs_of[key].add(a['id'])
                            inside[key] += 1
        out = []
        for g, ss in songs_of.items():
            ws = g.split(' ')
            if len(ss) < 3 or (g if lang == 'es' else g.replace(' ', '')) in known:
                continue
            chance = sum(math.log((one[w] or 1) / total) for w in ws)
            out.append((len(ss), round(math.log(inside[g] / total) - chance, 1), g))
        out.sort(reverse=True)
        with open(f'{d}/{lang}_groups.tsv', 'w', encoding='utf-8') as f:
            f.writelines(f'{g}\t{n}\t{s}\n' for n, s, g in out)
        print(lang, len(out), 'groups')


def counts(d, half):
    """In how many songs each word and phrase is: es|ja/song_counts.tsv, for song_levels.py."""
    here = os.path.dirname(os.path.abspath(__file__))
    for lang in ('es', 'ja'):
        n, total = {'w': collections.Counter(), 'p': collections.Counter()}, 0
        for a, r in load(d, lang, half):
            total += 1
            n['w'].update({w[3] for l in r['lines'] for w in l[1] if w[3] and (lang == 'ja' or w[4] == 'es')})
            n['p'].update({p[0] for l in r['lines'] for p in l[2]})
        with open(f'{here}/{lang}/song_counts.tsv', 'w', encoding='utf-8') as f:
            f.write(f'# w word or p phrase, the headword, in how many of {total} songs. Made by lyrics_check.py counts\n')
            for k in 'wp':
                f.writelines(f'{k}\t{w}\t{c}\n' for w, c in sorted(n[k].items(), key=lambda x: (-x[1], x[0])))


if __name__ == '__main__':
    what, d = sys.argv[1:3]
    half = sys.argv[3] if len(sys.argv) > 3 else None
    {'songs': lambda: songs(d), 'words': lambda: words(d, half), 'groups': lambda: groups(d, half), 'counts': lambda: counts(d, half)}[what]()
