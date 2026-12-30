"""cards.tsv -> app/assets/dict/en_grammar_ko.json.gz, and what the rules find in lines written for the check
-> app/test/fixtures_en_grammar.json. python tools/dict/en_grammar/build_en_grammar.py"""
import gzip, json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cards3 as Z
APP = Z.C.APP
later = {r[0] for r in Z.X if r[9] == 'later'}  # no rule finds these yet, so the app does not have them
rel = Z.related()
fills = dict(l.rstrip('\n').split('\t') for l in open(os.path.join(Z.C.HERE, 'fills.tsv'), encoding='utf-8'))  # the note with the line's own words in it
cards = [dict(id=r[0], level=int(r[2]), title=r[4], meaning=r[5], note=r[6], example=r[7], translation=r[8], **({'related': rel[r[0]]} if r[0] in rel else {}), **({'fill': fills[r[0]]} if r[0] in fills else {})) for r in Z.X if r[0] not in later]
have = {c['id'] for c in cards}
assert len(have) == len(cards) and all(1 <= c['level'] <= 30 and all(c.values()) for c in cards)
hide = dict(Z.DROP)
for a, bs in Z.KEEP.items(): hide[a] = ' '.join([hide.get(a, ''), *sorted(bs)]).strip()
hide = {k: v for k, v in hide.items() if v}
unknown = {x for k, v in hide.items() for x in [k, *v.split()]} - {r[0] for r in Z.X}
assert not unknown, unknown
assert not set(fills) - have
assert not {x for k, v in rel.items() for x in [k, *v]} - have
words = {}  # a word that is a grammar of its own -> its card; with ? only where the line uses it so
for l in open(os.path.join(Z.C.HERE, 'words.tsv'), encoding='utf-8'):
    if l.strip() and l[0] != '#':
        card, ws = l.rstrip('\n').split('\t')
        assert card in have, card
        for w in ws.split('|'):
            assert w.rstrip('?') not in words, w
            words[w.rstrip('?')] = card + '?' * w.endswith('?')
def ids(line, prev=''): return {k: v for k, v in Z.find(line, prev).items() if k in have}
bad = [(c['id'], list(ids(c['example']))) for c in cards if c['id'] not in ids(c['example'])]
assert not bad, bad  # every card is found in its own example
j = dict(cards=cards, patterns={k: ' | '.join(' '.join(a) for a in v) for k, v in Z.PAT.items()}, hide=hide, split=Z.SPLIT, words=words)
with open(os.path.join(APP, 'assets/dict/en_grammar_ko.json.gz'), 'wb') as f:
    f.write(gzip.compress(json.dumps(j, ensure_ascii=False, separators=(',', ':')).encode(), 9, mtime=0))
lines = [('', c['example']) for c in cards] + [('', l) for l in open(os.path.join(Z.C.HERE, 'check_lines.txt'), encoding='utf-8').read().splitlines()]
lines += [('I never knew', 'that you were mine'), ('I gave you', 'what you wanted'), ('It was over.', 'That is all')]
with open(os.path.join(APP, 'test/fixtures_en_grammar.json'), 'w', encoding='utf-8') as f:
    f.write('[\n' + ',\n'.join(json.dumps([p, l, {k: list(v) for k, v in sorted(ids(l, p).items())}], ensure_ascii=False) for p, l in lines) + '\n]\n')
print(len(cards), 'cards,', len(lines), 'lines')
