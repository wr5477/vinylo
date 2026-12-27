"""Checks AI-written meanings: python3 check.py <input.txt> <output.txt>. Prints OK or what is wrong."""
import re
import sys


def problems(word, meanings):
    out = []
    if not 1 <= len(meanings) <= 3:
        out.append(f'{len(meanings)} meanings')
    if len(set(meanings)) < len(meanings):
        out.append('the same meaning twice')
    for m in meanings:
        if not m or m != m.strip() or len(m) > 60:
            out.append(f'empty or too long: {m!r}')
        elif re.search(r'[^\w\s(),.;:/\'’"¡!¿?…+\-–&%°ªº]', m) or re.search('[가-힣぀-ヿ一-鿿_]', m):
            out.append(f'odd letters: {m!r}')
        elif m.count('(') != m.count(')') or re.search(r'\w\.$', m) and len(m) > 12:
            out.append(f'brackets or a final stop: {m!r}')
        if re.search(r'\b(pasado|participio|plural|gerundio|contracción|forma) (simple |del? |pasado |verbal )', m, re.I):
            out.append(f'grammar, not a meaning: {m!r}')
        if re.search(r'\b(coger|vosotros|vuestr[oa]s?|ordenador(es)?|the|of|to be)\b', m) and word not in ('the',):
            out.append(f'not neutral Spanish: {m!r}')
    return out


def read(path):
    out = {}
    for n, line in enumerate(open(path, encoding='utf-8'), 1):
        line = line.rstrip('\n')
        if not line.strip() or line[0] == '#':
            continue
        if ' = ' not in line:
            raise SystemExit(f'line {n} has no " = ": {line}')
        w, ms = line.split(' = ', 1)
        if w in out:
            print(f'line {n}: {w!r} twice')
        out[w] = [m.strip() for m in ms.split('|')]
    return out


if __name__ == '__main__':
    want = [l.split(' ¦ ')[0] for l in open(sys.argv[1], encoding='utf-8').read().splitlines() if l.strip()]
    got = read(sys.argv[2])
    some = '--some' in sys.argv  # a review holds only the changed lines
    bad = [f'missing: {w}' for w in want if w not in got and not some] + [f'not asked: {w}' for w in got if w not in want]
    bad += [f'{w}: {p}' for w, ms in got.items() for p in problems(w, ms)]
    print('\n'.join(bad[:60]) if bad else 'OK', *([f'({len(bad)} problems)'] if bad else []))
