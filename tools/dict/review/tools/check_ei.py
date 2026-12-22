"""Check an English idiom review result against its batch (prompt_en_idioms.md).

  python -I -X utf8 check_ei.py <batch.json> <result.json>

Prints OK, or one line per problem.
"""
import json
import re
import sys

VERDICTS = {'숙어', '일반', '잘못'}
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
        if v != '숙어':
            continue
        w = r.get('written')
        if not isinstance(w, str) or not re.fullmatch(r"[A-Za-z'’-]+( [A-Za-z'’-]+)+", w):
            out.append(f'{k}: written must be English words with spaces, at least two words')
        ms = r.get('meanings')
        if not isinstance(ms, list) or not 1 <= len(ms) <= 3:
            out.append(f'{k}: meanings must be a list of 1-3 Korean meanings')
            ms = ms if isinstance(ms, list) else []
        seen = set()
        for m in ms:
            if not isinstance(m, str) or not m.strip():
                out.append(f'{k}: empty meaning')
                continue
            if re.search(r'[()\[\]/;,A-Za-z]|또는', m) or len(m.split()) > 4:
                out.append(f'{k}: meaning "{m}" must be 1-4 plain Korean words, '
                           'no 또는/brackets/slash/semicolon/comma/English letters')
            if m.strip() in seen:
                out.append(f'{k}: meaning "{m}" repeats')
            seen.add(m.strip())
        x = r.get('x')
        if not isinstance(x, list) or any(not isinstance(t, str) or not re.fullmatch(r"[a-z']+", t) for t in x):
            out.append(f'{k}: x must be a list of lowercase single words ([] when none)')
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
