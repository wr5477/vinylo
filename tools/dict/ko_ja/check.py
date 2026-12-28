"""Checks AI-written Japanese against the input's shape and for what is not Japanese:
python3 check.py <input.txt> <output.txt> [--some] [--words <file>].

--some: words may be missing. --words: a list of Japanese words, one a line (JMdict's, not kept here); kanji words that are
not on it are shown to be looked at again, as they are mostly hanja carried over (便紙 for 手紙).
"""
import re
import sys
from pathlib import Path

HERE = Path(__file__).parent
OLD = dict(zip(*(HERE / 'old_kanji.txt').read_text(encoding='utf-8').split()))
VERB_END = 'うくぐすつぬぶむる'


def groups(text):
    return [[m.strip() for m in g.split(' | ')] for g in text.split(' // ')]


def bare(m):
    """The near-synonyms of a meaning, without notes."""
    return [p for p in (x.strip(' 〜～') for x in re.sub(r'（[^）]*）', '', m).split('、')) if p]


def problems(got, shape=None, kinds=None):
    out = []
    if shape is not None and [len(g) for g in got] != shape:
        out.append(f'{[len(g) for g in got]} meanings, the English has {shape}')
    for n, g in enumerate(got):
        kind = kinds[n] if kinds and n < len(kinds) else ''
        if g[0] == '=':
            out.append('"=" in the first place')
        for i, m in enumerate(g):
            if m == '=':
                continue
            if not m:
                out.append('an empty meaning')
                continue
            if m in g[:i]:
                out.append(f'{m} twice: write "="')
            if re.search('[가-힣ㄱ-ㅣ]', m):
                out.append(f'Hangul: {m}')
            if re.search(r'[a-zà-ÿ]{2,}', m):
                out.append(f'Latin letters: {m}')
            if not re.search(r'[ぁ-ゖァ-ヺ一-鿿々A-Z0-9０-９Ａ-Ｚ]', m):
                out.append(f'no word: {m}')
            if re.search(r'[()|/,，;；。~～"“”]', m):
                out.append(f'use （ ）, 、, 〜 and no 。: {m}')
            if m.count('（') != m.count('）'):
                out.append(f'brackets: {m}')
            if len(m) > 32:
                out.append(f'too long ({len(m)}): {m}')
            if old := [c for c in m if c in OLD]:
                out.append(f"old characters {''.join(old)} ({''.join(OLD[c] for c in old)}): {m}")
            else:
                odd = []
                for c in re.sub('[〜—–·・♡]', '', m):
                    try:
                        c.encode('cp932')
                    except UnicodeEncodeError:
                        odd.append(c)
                if odd:
                    out.append(f"not Japanese characters {''.join(odd)}: {m}")
            for p in bare(m):
                if kind == 'v' and p[-1] not in VERB_END + 'いただ':
                    out.append(f'a verb in the dictionary form: {p}')
    return out


def read(path):
    out = {}
    for n, line in enumerate(open(path, encoding='utf-8'), 1):
        line = line.rstrip('\n')
        if not line.strip() or line.startswith('# '):
            continue
        if ' = ' not in line:
            raise SystemExit(f'line {n} has no " = ": {line}')
        w, ms = line.split(' = ', 1)
        if w in out:
            raise SystemExit(f'line {n}: {w} twice')
        out[w] = groups(ms)
    return out


def unknown(got, words):
    """Nouns and する-verbs of kanji that no Japanese dictionary has."""
    out = []
    for g in got:
        for m in g:
            for p in bare(m):
                stem = re.sub(r'(する|される|になる|だ|な|に|の|的)$', '', p)
                if re.fullmatch('[一-鿿々]{2,6}', stem) and stem not in words and p not in words:
                    # 学校生活: two words of the dictionary make a plain compound
                    if not any(stem[:i] in words and stem[i:] in words for i in range(2, len(stem) - 1)):
                        out.append(p)
    return out


if __name__ == '__main__':
    args = sys.argv[1:]
    words = set(open(args[args.index('--words') + 1], encoding='utf-8').read().split('\n')) if '--words' in args else None
    want = {}
    for l in open(args[0], encoding='utf-8').read().splitlines():
        x = l.split(' ¦ ')
        if len(x) > 2:
            want[x[0]] = ([len(g) for g in groups(x[2])], x[1].split(' // '))
    got = read(args[1])
    bad = [] if '--some' in args else [f'missing: {w}' for w in want if w not in got]
    bad += [f'not asked: {w}' for w in got if w not in want]
    bad += [f'{w}: {p}' for w, g in got.items() if w in want for p in problems(g, *want[w])]
    print('\n'.join(bad[:60]) if bad else 'OK', *([f'({len(bad)} problems)'] if bad else []))
    if words:
        for w, g in got.items():
            if u := unknown(g, words):
                print(f"look again: {w}: {' '.join(u)}")
