"""Builds the Spanish -> Korean word cards (QA #129): app/assets/dict/es_ko.json.gz, es_levels.json.gz and
es_en_words.json.gz, all under CC BY-SA 4.0. See README.md for the sources.

  python3 tools/dict/es/build_es_dict.py <folder with the unpacked npm packages es/ and es-ko/>
(needs: pip install wordfreq)
"""
import gzip
import json
import re
import sys
from collections import Counter
from pathlib import Path

HERE = Path(__file__).parent
sys.path.insert(0, str(HERE))
import conjugate  # noqa: E402
from wordfreq import top_n_list, zipf_frequency  # noqa: E402

OUT = HERE.parents[2] / 'app/assets/dict'
POS = {'noun': 'n', 'verb': 'v', 'reflexive': 'v', 'adjective': 'a', 'adverb': 'd', 'pronoun': 'pn', 'preposition': 'p',
       'conjunction': 'c', 'determiner': 'dt', 'numeral': 'nu', 'interjection': 'i', 'proper noun': 'np', 'particle': 'p'}
KO = {'n': '명사', 'v': '동사', 'a': '형용사', 'd': '부사', 'pn': '대명사', 'p': '전치사', 'c': '접속사', 'dt': '한정사',
      'nu': '수사', 'i': '감탄사', 'np': '고유명사'}
# Feminine nouns said with "el" (el agua): they begin with a stressed a.
EL_FEM = set('agua alma arma águila ala alba área arca arpa aula ave habla hacha hada hambre ancla ansia asma ama'.split())

# regular verbs of songs that other writing hardly has
SUNG = set('perrear janguear guayar frontear menear besuquear coquetear tatuar'.split())


def read(p):
    return json.loads(Path(p).read_text(encoding='utf-8'))


def tidy(m):
    m = re.sub(r'\([^()]*(부록|Capacidad|Que está|Propio de|Proteger|Aplicar|Forma del)[^()]*(\([^()]*\))?[^()]*\)', '', m)
    m = re.sub(r'<[^>]*>|\[[^\]]*\]|\(\+[^)]*\)', '', m).replace('...', '~').replace('…', '~').replace('∼', '~')
    m = re.sub(r"\s+", ' ', re.sub(r'\s*[;；]\s*', ', ', m)).strip(" .,:'")
    # a long list of near-synonyms: the first three
    if '(' not in m and m.count(',') > 2:
        m = ', '.join(x.strip() for x in m.split(',')[:3])
    return m


def written(name):
    """The lines of curated.txt or reviewed.txt: word -> [(pos, meanings)], or None for DROP."""
    out = {}
    for line in (HERE / name).read_text(encoding='utf-8').splitlines():
        if not line.strip() or line[0] == '#':
            continue
        w, rest = line.split(' = ', 1)
        assert w not in out, w
        if rest == 'DROP':
            out[w] = None
            continue
        senses = []
        for part in rest.split(' ; '):
            pos, ms = part.split(': ', 1)
            assert pos in KO or pos == 'ph', line
            senses.append((pos, [m.strip() for m in ms.split(' | ')]))
        out[w] = senses
    return out


def added():
    """added.tsv: word -> (Korean senses, English meanings, level or None, who wrote it)."""
    out = {}
    for line in (HERE / 'added.tsv').read_text(encoding='utf-8').splitlines():
        if not line or line[0] == '#':
            continue
        w, ko, en, level, s = line.split('\t')
        assert w not in out, w
        senses = [(pos, ms.split(' | ')) for pos, ms in (x.split(': ', 1) for x in ko.split(' ; '))]
        out[w] = (senses, en.split(' | ') if en else [], int(level) if level else None, int(s))
    return out


def bent(w, poss):
    """The forms of an added word the word list doesn't have: perrear -> perreaste, turro -> turras."""
    if 'v' in poss and re.search('(ar|er|ir)$', w):
        return conjugate.regular(w)
    if not poss & {'n', 'a'} or not re.search('[a-zñ]$', w):
        return set()
    plural = w[:-1] + 'ces' if w.endswith('z') else w[:-2] + 'ones' if w.endswith('ón') else w + 'es' if w[-1] in 'dlrnj' else w + 's' if w[-1] in 'aeiou' else None
    out = {plural} if plural else set()
    if w.endswith('o') and ('a' in poss or w.endswith('ero')):
        out |= {w[:-1] + 'a', w[:-1] + 'as'}
    if w.endswith('ón'):
        out |= {w[:-2] + 'ona', w[:-2] + 'onas'}
    return out


def modifier(m):
    """An adjective as it stands before a noun, as the reviewed ones do: 가볍다 -> 가벼운."""
    def one(x):
        irregular = {'짧다': '짧은', '가볍다': '가벼운', '무겁다': '무거운', '크다': '큰', '작다': '작은', '좋다': '좋은', '넓다': '넓은', '좁다': '좁은',
                     '깊다': '깊은', '높다': '높은', '낮다': '낮은', '쓰다': '쓴', '짜다': '짠', '달다': '단', '길다': '긴', '있다': '있는', '없다': '없는'}
        if x in irregular:
            return irregular[x]
        if x.endswith('하다'):
            return x[:-2] + '한'
        if x.endswith(('있다', '없다')):
            return x[:-1] + '는'
        return x
    return ', '.join(one(x.strip()) for x in m.split(',')) if '(' not in m else m


def senses_of(entry):
    """[[pos, meanings]] in the data's order; a repeated meaning is dropped."""
    out, seen = {}, set()
    for s in entry[0]:
        m = tidy(s[1])
        words = [x.strip() for x in m.split(',')]
        # a page that asks for a meaning instead of giving one
        if '{{' in s[1] or '뜻풀이' in s[1]:
            continue
        if not m or not re.search('[가-힣]', m) or len(m) > 60 or all(x in seen for x in words):
            continue
        seen.update(words)
        p = POS.get(s[0], '')
        out.setdefault(p, []).append(modifier(m) if p == 'a' else m)
    return list(out.items())


def main(src):
    es, esko = Path(src) / 'es/package', Path(src) / 'es-ko/package'
    raw, more = read(esko / 'dict-1.json'), added()
    cur = {**{w: x[0] for w, x in more.items()}, **written('curated.txt'), **written('reviewed.txt')}
    for w in more:
        raw.setdefault(w, [[], None])
    freq = {w: i for i, w in enumerate(read(es / 'freq.json'))}
    gender = {w: g for g, ws in read(es / 'gender.json').items() for w in ws}
    pos_of = read(es / 'pos.json')
    lemmas = {}
    for p in sorted((es / 'lemmas').glob('dict-*.json')):
        lemmas.update(read(p))
    fixes = read(HERE / 'readings.json')
    dropped = set(fixes['drop']) | {w for w, x in cur.items() if x is None}
    cur = {w: x for w, x in cur.items() if x}

    # ── entries
    entries, count = {}, Counter()
    for w in sorted(set(raw) | set(cur)):
        if w in dropped or (len(w) == 1 and w not in cur):
            continue
        senses = cur.get(w) or senses_of(raw[w])
        # "busca = 찾기 ; v: 찾다 (buscar)": the app itself shows the verb a form belongs to
        ls = lemmas.get(w) or []
        if any(re.search('(ar|er|ir|ír)$', l) and l != w for l in (ls if isinstance(ls, list) else [ls])) and not re.search('(ar|er|ir|ír)$', w):
            senses = [x for x in senses if x[0] != 'v'] or senses
        if not senses:
            continue
        # the data often leaves out the part of speech: the Spanish word list has it
        known = [POS[p] for p in pos_of.get(w, []) if p in POS]
        senses = [(p or next((k for k in known), ''), ms) for p, ms in senses]
        poss = list(dict.fromkeys(p for p, _ in senses if p))[:2]
        meanings = list(dict.fromkeys(m for _, ms in senses for m in ms))[:6]
        if ' ' in w:
            label = '숙어'
        else:
            label = '/'.join(KO[p] for p in poss)
        e = {'p': label, 'm': meanings}
        if ' ' not in w and 'n' in poss:
            g = gender.get(w)
            if g:
                e['g'] = 'el (여성)' if w in EL_FEM else {'m': 'el', 'f': 'la', 'mf': 'el/la', 'fm': 'la/el'}[g]
        # who wrote the meaning: 2 AI for this app, 1 AI in the source package (or AI put it in order), none a Wiktionary
        s = more[w][3] if w in more else 2 if w in cur else 1 if raw[w][1] == 3 else 0
        if s:
            e['s'] = s
        count[s] += 1
        entries[w] = e

    # ── forms -> base forms
    by_lemma = {}
    for f, ls in lemmas.items():
        for l in ls if isinstance(ls, list) else [ls]:
            if l in entries and f != l:
                by_lemma.setdefault(l, []).append(f)
    sung = set(more)
    for w, (senses, *_) in more.items():
        if ' ' in w or w not in entries:
            continue
        made = bent(w, {p for p, _ in senses})
        if len(by_lemma.get(w, [])) < 4 or (len(made) > 20 and set(by_lemma[w]) <= made):  # perrear: some of its forms were there
            by_lemma[w] = sorted({*by_lemma.get(w, []), *made} - {w})
    # verbs written for this app earlier, whose forms the word list lacks as well (janguear)
    for w in entries:
        if ' ' not in w and '동사' in entries[w]['p'] and re.search('(ar|er|ir)$', w) and (len(by_lemma.get(w, [])) < 4 or w in SUNG):
            by_lemma[w] = sorted({*by_lemma.get(w, []), *conjugate.regular(w)})
            sung.add(w)
    clitic = re.compile(r'(?:me|te|se|nos|os|lo|la|los|las|le|les)$')
    labels, forms, total = [], {}, 0
    index = {}

    def lab(text):
        if text not in index:
            index[text] = len(labels)
            labels.append(text)
        return index[text]

    lab('')
    # the commoner word first: the app reads a form two words share (luces) that way
    for l, fs in sorted(by_lemma.items(), key=lambda x: (freq.get(x[0], 99999), x[0])):
        verb = re.search('(ar|er|ir|ír)$', l) and ('verb' in pos_of.get(l, []) or 'v' in [p for p, _ in cur.get(l, [])])
        names = conjugate.paradigm(l, set(fs)) if verb else {}
        row = []
        for f in sorted(fs):
            if ' ' in f or f in fixes['drop']:
                continue
            if f in names:
                t = conjugate.label(names[f])
            elif f in conjugate.EXTRA and conjugate.EXTRA[f][0] == l:
                t = conjugate.EXTRA[f][1]
            elif verb:
                if clitic.search(f) and f not in entries:
                    continue  # dámelo: the app takes the pronouns off itself (EsDict)
                t = ''
            elif f in (l + 's', l + 'es') or (l.endswith('z') and f == l[:-1] + 'ces') or f.translate(str.maketrans('áéíóú', 'aeiou')) == l.translate(str.maketrans('áéíóú', 'aeiou')) + 'es':
                t = '복수'
            elif l.endswith('o') and f == l[:-1] + 'a':
                t = '여성'
            elif l.endswith('o') and f == l[:-1] + 'as':
                t = '여성 복수'
            elif re.search(r'(it|cit|ill)[oa]s?$', f):
                t = '작고 귀여운 말'
            elif re.search(r'ísim[oa]s?$', f):
                t = '아주 ~한'
            else:
                t = ''
            # rare words' rare forms stay out: the phone keeps the whole list in memory
            # (but a song says te ilusionaste: of verbs only the forms nobody sings, -ais, -are, -ase)
            rare = not verb or freq.get(l, 99999) > 12000 or re.search('([aeáé]is|[ai]e?re[sn]?|[áé]remos|[ae]se[sn]?|[áé]semos)$', f)
            if l not in sung and freq.get(l, 99999) > 4000 and rare and f not in entries and zipf_frequency(f, 'es', wordlist='large') == 0:
                continue
            row.append(f'{f} {lab(t)}' if t else f)
        if row:
            total += len(row)
            forms[l] = ','.join(row)

    # a rare word that is also a form of a common verb is read as the verb first (abra, enseña)
    verbs = set(fixes['verb'])
    for l, row in forms.items():
        if re.search('(ar|er|ir|ír)$', l):
            for f in (x.split(' ')[0] for x in row.split(',')):
                if f in entries and freq.get(l, 99999) * 12 < freq.get(f, 99999) and f not in fixes['noun']:
                    verbs.add(f)
    fixes['verb'] = sorted(verbs)
    dic = {'v': 1, 'e': entries, 'f': forms, 'l': labels, 'first': fixes['first'], 'verb': fixes['verb'], 'sung': fixes['sung'], 'weak': [w for w in fixes['weak'] if w in entries]}
    write('es_ko', dic)

    # ── levels: only by how often the word is used (the mean place in speech/news and in wordfreq)
    words = [w for w in entries if ' ' not in w]
    wf = {w: i for i, w in enumerate(top_n_list('es', 60000, wordlist='large'))}

    def place(w):
        a, b = freq.get(w), wf.get(w)
        if a is None and b is None:
            return 90000
        a, b = 40000 if a is None else a, 60000 if b is None else b
        return (a * a * b) ** (1 / 3)  # freq counts all forms of a word together: it weighs double

    steps = [(1000, 1), (2200, 6), (4500, 11), (8000, 16), (13500, 21), (len(words), 26)]
    levels, start = {}, 0
    ranked = sorted(words, key=lambda w: (place(w), w))
    for end, lv in steps:
        for i, w in enumerate(ranked[start:end]):
            levels[w] = lv + i * 5 // max(1, len(ranked[start:end]))
        start = end
    for f, ls in ((f, l) for l in fixes['same_level'] for f in fixes['same_level'][l]):
        if f in levels and ls in levels:
            levels[f] = levels[ls]
    for w, (_, _, level, _) in more.items():
        if level and w in entries:
            levels[w] = level
    # words songs use far more than other writing does (perreo)
    for w, l in fixes['level'].items():
        if w in entries:
            levels[w] = l
    # phrases by how early a learner meets them and how hard they are to guess (AI's judgment): easy words
    # don't make an easy idiom (hasta más no poder). One not judged yet: a little above its hardest word
    judged = dict(l.split('\t') for l in (HERE / 'phrase_levels.tsv').read_text(encoding='utf-8').splitlines())
    base = {}
    for l, row in forms.items():
        for f in row.split(','):
            base.setdefault(f.split(' ')[0], l)
    for w in entries:
        if ' ' in w and w not in fixes['level'] and not (w in more and more[w][2]):
            levels[w] = int(judged[w]) if w in judged else min(30, 3 + max(levels.get(x) or levels.get(base.get(x, ''), 8) for x in w.split()))
    write('es_levels', levels)

    # ── words that tell Spanish from English: how common each is in both (zipf x 10)
    guess = {}
    for lang in ('es', 'en'):
        for w in top_n_list(lang, 12000, wordlist='large'):
            if re.fullmatch(r"[a-záéíóúüñ']+", w):
                a, b = (round(10 * zipf_frequency(w, x, wordlist='large')) for x in ('es', 'en'))
                if abs(a - b) >= 3 or max(a, b) >= 45:
                    guess[w] = a * 100 + b
    # common words of the languages Spanish is mistaken for
    other = set()
    for lang in ('pt', 'it', 'fr', 'ca'):
        for w in top_n_list(lang, 250):
            if len(w) > 1 and zipf_frequency(w, 'es') < 4.6 and zipf_frequency(w, 'en') < 4.6 and zipf_frequency(w, lang) >= 5:
                other.add(w)
    write('es_en_words', {'w': guess, 'x': sorted(other)})

    single = [w for w in entries if ' ' not in w]
    print(f'words {len(single)}, phrases {len(entries) - len(single)}, forms {total}, labels {len(labels)}')
    print(f'meanings: AI for this app {count[2]}, AI in the package {count[1]}, Wiktionary {count[0]}')
    print(f'guess words {len(guess)}, other languages {len(other)}')
    for n in (1000, 3000, 5000, 10000):
        ws = [w for w in top_n_list('es', n, wordlist='large') if re.fullmatch('[a-záéíóúüñ]+', w)]
        hit = [w for w in ws if w in entries or w in base]
        print(f'top {n} written forms covered: {len(hit) / len(ws):.1%}', [w for w in ws if w not in entries and w not in base][:40] if n < 5000 else '')


def write(name, obj):
    data = gzip.compress(json.dumps(obj, ensure_ascii=False, separators=(',', ':')).encode(), 9, mtime=0)
    (OUT / f'{name}.json.gz').write_bytes(data)
    print(name, len(data) // 1024, 'KB')


if __name__ == '__main__':
    main(sys.argv[1])
