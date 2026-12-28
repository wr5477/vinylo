"""Checks AI-written meanings against the input's shape: python3 check.py <input.txt> <output.txt> [--some]."""
import importlib.util
import sys
from pathlib import Path

_spec = importlib.util.spec_from_file_location('en_es_check', Path(__file__).parents[1] / 'en_es/check.py')
_en = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_en)


def groups(text):
    return [[m.strip() for m in g.split(' | ')] for g in text.split(' // ')]


def problems(got, shape):
    out = []
    if [len(g) for g in got] != shape:
        out.append(f'{[len(g) for g in got]} meanings, the English has {shape}')
    for g in got:
        if g[0] == '=':
            out.append('"=" in the first place')
        for m in g:
            if m != '=':
                out += [p for p in _en.problems('', [m]) if not (p.startswith('grammar') and len(m) < 30)]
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
        out[w] = groups(ms)
    return out


if __name__ == '__main__':
    want = {}
    for l in open(sys.argv[1], encoding='utf-8').read().splitlines():
        x = l.split(' ¦ ')
        if len(x) > 2:
            want[x[0]] = [len(g) for g in groups(x[2])]
    got = read(sys.argv[2])
    bad = [] if '--some' in sys.argv else [f'missing: {w}' for w in want if w not in got]
    bad += [f'not asked: {w}' for w in got if w not in want]
    bad += [f'{w}: {p}' for w, g in got.items() if w in want for p in problems(g, want[w])]
    print('\n'.join(bad[:60]) if bad else 'OK', *([f'({len(bad)} problems)'] if bad else []))
