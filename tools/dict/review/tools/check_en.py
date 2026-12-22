"""Check an English word review result against its batch (prompt_en_words.md).

  python -I -X utf8 check_en.py <batch.json> <result.json>

Prints OK, or one line per problem.
"""
import json
import re
import sys

TAGS = {'핵심', '흔함', '드묾', '군더더기', '틀림'}


def problems(batch, result):
    if not isinstance(result, list):
        return ['the file must hold a JSON list']
    want = [b['word'] for b in batch]
    if [r.get('word') if isinstance(r, dict) else None for r in result] != want:
        return ['the list must hold one object per word, words in the batch order: ' + ', '.join(want)]
    out = []
    for b, r in zip(batch, result):
        w = b['word']
        ids = {m['id'] for m in b['meanings']}
        tags = r.get('tags')
        if not isinstance(tags, dict) or set(tags) != ids:
            miss = sorted(ids - set(tags or {}))[:8]
            extra = sorted(set(tags or {}) - ids)[:8]
            out.append(f'{w}: tags must name every meaning id once (missing {miss}, unknown {extra})')
            tags = tags if isinstance(tags, dict) else {}
        bad = {k: v for k, v in tags.items() if v not in TAGS}
        if bad:
            out.append(f'{w}: unknown tags {bad}; use one of {sorted(TAGS)}')
        new = r.get('new', [])
        if not isinstance(new, list):
            out.append(f'{w}: new must be a list')
            new = []
        lines = {x['line'] for x in b['lines']}
        keys = set()
        for n in new:
            if not isinstance(n, dict) or not n.get('key') or not n.get('gloss'):
                out.append(f'{w}: each new meaning needs key and gloss')
                continue
            keys.add(n['key'])
            if n.get('evidence') not in lines:
                out.append(f'{w}: new meaning {n["key"]} needs an exact line from lines as evidence')
        keep = r.get('keep')
        if not isinstance(keep, list) or not keep:
            out.append(f'{w}: keep must be a non-empty list')
            continue
        if len(keep) > 6 or len(set(keep)) != len(keep):
            out.append(f'{w}: keep holds at most 6 different ids')
        for k in keep:
            if k not in ids and k not in keys:
                out.append(f'{w}: keep names {k}, not a meaning id or new key')
            elif k in ids and tags.get(k) not in ('핵심', '흔함'):
                out.append(f'{w}: keep {k} is tagged {tags.get(k)}; keep only 핵심 or 흔함')
        if keep[0] in ids and tags.get(keep[0]) != '핵심':
            out.append(f'{w}: the first kept meaning must be tagged 핵심')
        gloss = r.get('gloss')
        gloss = gloss if isinstance(gloss, dict) else {}
        for n in new:
            if isinstance(n, dict) and n.get('key') in keep:
                gloss.setdefault(n['key'], n.get('gloss'))
        seen = set()
        for k in keep:
            g = gloss.get(k)
            if not isinstance(g, str) or not g.strip():
                out.append(f'{w}: gloss missing for {k}')
                continue
            if re.search(r'[()\[\]/;,A-Za-z]|또는', g) or len(g.split()) > 4:
                out.append(f'{w}: gloss "{g}" ({k}) must be 1-4 plain Korean words, '
                           'no 또는/brackets/slash/semicolon/comma/English letters')
            if g.strip() in seen:
                out.append(f'{w}: gloss "{g}" repeats')
            seen.add(g.strip())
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
