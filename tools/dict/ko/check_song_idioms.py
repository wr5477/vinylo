"""Checks lines written after SONG_IDIOMS.md: python3 check_song_idioms.py <file.tsv>. Prints OK or what is wrong."""
import gzip
import json
import re
import sys
from pathlib import Path

ROLES = {'o': ('을', '를'), 's': ('이', '가'), 'e': ('에', '에')}


def pair_key(noun, role, verb):
    batchim = (ord(noun[-1]) - 0xAC00) % 28 != 0
    return f'{noun}{ROLES[role][0 if batchim else 1]} {verb}'


def rows(path):
    return [l.split('\t') for l in Path(path).read_text(encoding='utf-8').splitlines() if l.strip() and not l.startswith('#')]


def problems(r, entries):
    if len(r) != 5:
        return [f'{len(r)} columns']
    key, kind, en, es, band = r
    out = []
    if not re.fullmatch('[가-힣]+( [가-힣]+)*', key):
        out.append('key: only Hangul words')
    if kind != 'text':
        m = re.fullmatch('pair ([가-힣]+)/([ose])/([가-힣]+다)', kind)
        if not m:
            out.append(f'kind: {kind}')
        else:
            if pair_key(*m.groups()) != key:
                out.append(f'the pair reads {pair_key(*m.groups())}')
            if not any(h[0] in ('v', 'adj', 'av', 'aa') for h in entries.get(m[3], [])):
                out.append(f'{m[3]} is no verb of the dictionary: use text')
    a, b = [x.strip() for x in en.split(' / ')], [x.strip() for x in es.split(' / ')]
    if len(a) != len(b) or not 1 <= len(a) <= 3:
        out.append(f'{len(a)} English and {len(b)} Spanish meanings')
    if any(not x or len(x) > 45 or re.search('[가-힣]', x) for x in a + b):
        out.append('a meaning is empty, long or Korean')
    if any(re.search(r'\b(coger|vosotros|vuestr[oa]s?)\b', x) for x in b):
        out.append('not neutral Spanish')
    if band not in ('초급', '중급', '고급'):
        out.append(f'band: {band}')
    return out


if __name__ == '__main__':
    data = json.load(gzip.open(Path(__file__).parents[3] / 'app/assets/dict/ko_en.json.gz'))
    bad, seen = [], set()
    for r in rows(sys.argv[1]):
        bad += [f'{r[0]}: {p}' for p in problems(r, data['e'])]
        if r[0] in seen:
            bad.append(f'{r[0]}: twice')
        seen.add(r[0])
    print('\n'.join(bad) if bad else f'OK {len(seen)}')
