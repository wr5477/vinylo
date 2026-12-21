"""Stream the kaikki.org English Wiktionary extract (gzip JSONL on stdin) and keep what the word
cards need from it, without writing the extract to disk:

  - every multi-word English entry of 2 to 4 words (phrasal verbs, idioms): its part of speech,
    its first glosses and their tags (idiomatic, informal, literal ...)
  - the glosses of the single words listed in <words.json> ([[word, count], ...]), as grounding
    for the Korean meanings Gemini writes (en_senses.py)

  curl -sL https://kaikki.org/dictionary/English/kaikki.org-dictionary-English.jsonl.gz |
    python -I wikt_phrases.py <words.json> <out.json.gz>
"""
import gzip
import json
import re
import sys

words = {w for w, _ in json.load(open(sys.argv[1], encoding='utf-8'))}
PHRASE = re.compile(r"[a-z']+(?: [a-z']+){1,3}")
SKIP_POS = {'name', 'proverb', 'abbrev', 'symbol', 'character', 'suffix', 'prefix', 'infix'}

phrases, singles = {}, {}
n = 0
for raw in gzip.open(sys.stdin.buffer, 'rb'):
    n += 1
    if n % 200000 == 0:
        print(n, len(phrases), len(singles), file=sys.stderr, flush=True)
    try:
        e = json.loads(raw)
    except ValueError:
        continue
    if e.get('lang_code') != 'en':
        continue
    w = (e.get('word') or '').lower().replace('’', "'")
    pos = e.get('pos') or ''
    if pos in SKIP_POS:
        continue
    is_phrase = ' ' in w and PHRASE.fullmatch(w)
    if not is_phrase and w not in words:
        continue
    senses = []
    for s in e.get('senses') or []:
        if s.get('form_of') or s.get('alt_of'):
            continue
        g = (s.get('glosses') or [''])[-1].strip()
        if g:
            senses.append([g[:160], [t for t in s.get('tags') or [] if t in (
                'idiomatic', 'informal', 'slang', 'literally', 'figuratively', 'transitive', 'intransitive',
                'archaic', 'obsolete', 'rare', 'dated', 'dialectal', 'vulgar', 'colloquial')]])
    if not senses:
        continue
    rec = (phrases if is_phrase else singles).setdefault(w, [])
    rec.append({'pos': pos, 'senses': senses[:8 if is_phrase else 12]})

with gzip.open(sys.argv[2], 'wt', encoding='utf-8') as fh:
    json.dump({'phrases': phrases, 'words': singles}, fh, ensure_ascii=False)
print('lines', n, 'phrases', len(phrases), 'words', len(singles), file=sys.stderr)
