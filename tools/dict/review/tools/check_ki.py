"""Check a Korean idiom review result against its batch (prompt_ko_idioms.md).

  python -I -X utf8 check_ki.py <batch.json> <result.json>

Prints OK, or one line per problem.
"""
import json
import re
import sys

VERDICTS = {'숙어', '일반 짝', '문법', '같은 숙어', '잘못 읽음'}
LEVELS = {'초급', '중급', '고급'}


def problems(batch, result):
    if not isinstance(result, list):
        return ['the file must hold a JSON list']
    want = [b['idiom'] for b in batch]
    if [r.get('idiom') if isinstance(r, dict) else None for r in result] != want:
        return ['the list must hold one object per item, idiom keys in the batch order: ' + ', '.join(want)]
    out = []
    for b, r in zip(batch, result):
        k = b['idiom']
        v = r.get('verdict')
        if v not in VERDICTS:
            out.append(f'{k}: verdict must be one of {sorted(VERDICTS)}')
            continue
        used = r.get('used')
        if used not in ('yes', 'no', 'none'):
            out.append(f'{k}: used must be yes, no or none')
        elif (used == 'none') != (not b['lines']):
            out.append(f'{k}: used is none exactly when lines is empty')
        if v == '같은 숙어':
            if not isinstance(r.get('same_as'), str) or not re.fullmatch('[가-힣 ]+', r['same_as'] or '') \
                    or r['same_as'] == k:
                out.append(f'{k}: 같은 숙어 needs same_as: the main form (Hangul and spaces, not itself)')
        if v != '숙어':
            continue
        w = r.get('written')
        if not isinstance(w, str) or not re.fullmatch('[가-힣]+( [가-힣]+)+', w):
            out.append(f'{k}: written must be Hangul words with spaces, at least two words, no brackets')
        ms = r.get('meanings')
        if not isinstance(ms, list) or not 1 <= len(ms) <= 3:
            out.append(f'{k}: meanings must be a list of 1-3 English meanings')
            ms = ms if isinstance(ms, list) else []
        seen = set()
        for m in ms:
            if not isinstance(m, str) or not m.strip():
                out.append(f'{k}: empty meaning')
                continue
            if re.search(r'[()\[\]/;가-힣]|\bor\b', m) or len(m.split()) > 5:
                out.append(f'{k}: meaning "{m}" must be 1-5 plain English words, no or/brackets/slash/semicolon/Korean')
            if m.lower().strip() in seen:
                out.append(f'{k}: meaning "{m}" repeats')
            seen.add(m.lower().strip())
        if r.get('level') not in LEVELS:
            out.append(f'{k}: level must be one of {sorted(LEVELS)}')
    return out


def main(batch_path, result_path):
    batch = json.load(open(batch_path, encoding='utf-8'))
    try:
        result = json.load(open(result_path, encoding='utf-8'))
    except (OSError, ValueError) as e:
        print(f'cannot read the result as JSON: {e}')
        return 1
    ps = problems(batch, result)
    print('\n'.join(ps) if ps else 'OK')
    return 1 if ps else 0


if __name__ == '__main__':
    sys.exit(main(*sys.argv[1:]))
