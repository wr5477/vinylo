"""Build app/assets/dict/ko_grammar.json.gz from cards.txt and endings.txt, and check it.

    python -I tools/dict/ko/grammar/build_ko_grammar.py

The Dart side is app/lib/core/ko_grammar.dart: it writes a line as the same tokens and runs the same
expressions. The check lines and what they give are kept in app/test/fixtures_ko_grammar.json.
"""
import gzip
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
APP = os.path.join(HERE, '..', '..', '..', '..', 'app')
sys.path.insert(0, os.path.join(HERE, '..'))
sys.path.insert(1, HERE)
from ko_analyze import KoDict
from joins import forms, meanings, read_glosses

# A card that says it all hides the smaller ones inside it: 좋겠어 after -(으)면 is "I wish", not "if" and "will".
HIDE = {'wish':{'if','gess'},'no_way':{'not'},'afraid':{'shall'},'i_guess':{'ask','or_not'},'can':{'not','thing'},'before':{'noun_gi'},
 'seem':{'thing'},'nothing_but':{'not','can'},'ask':{'since_so'},'suppose':{'if'},'would':{'background','since_so'},'hope':{'noun_gi'},
 'make':{'adv'},'end_up':{'adv'},'after':{'and','from_in'},'end_go':{'and'},'might':{'whether'},'no_choice':{'nothing_but','can'},'dont_and':{'dont','and'},
 'only_does':{'noun_gi'},'if_keep':{'if','plain','ask','since_so','midway'},'in_order_gi':{'noun_gi'},'despite':{'background'},'or_not':{'ask'},
 'if_only':{'even_if','plain'},'no_matter':{'even_if'},'how_much':{'whether'},'as_if_seem':{'like'},'not_only':{'just'},'try_effort':{'try','lets'},
 'ask_do':{'for_me','said'},'had_to':{'must'},'nobody':{'not','cant','is_not'},'become_n':{'become'},'the_more':{'more_more'},'may':{'even_if'},'because_gi':{'because_of','noun_gi'},'easy_hard':{'noun_gi'},'also_does':{'noun_gi'},'enough':{'if'},'other_than':{'dont_and','and'},
 'he_wants':{'want'},'hoping':{'if'},'then_have':{'and'},'about_to':{'in_order'},'bound_to':{'noun_gi'},'and_yet':{'while'},'barely':{'seem','as_if'},
 'whether_do':{'shall'},'just_because':{'said','so'},'must_not':{'no_way','not','so'},'admit_but':{'but','background','noun_gi'},'from_until':{'when','until'},'even_as':{'more_more'},
 'is_not':{'ask'},'extremely':{'noun_gi'},'at_times':{'or_not','if'},'not_as_good':{'cant'},'wonder_if':{'or_not','ask','shall','want'},'decide':set(),'habit':set(),'as_is':set(),'know_how':{'thought'}}

# Cards that were one: what holds for the first holds for the rest too. The app sends the reader from each to the others.
TWINS = ['even even_last', 'not not_long', 'cant cant_long', 'ask ask_polite', 'keep_to keep_from', 'keep_done keep_done2', 'would would_so', 'after after_n',
         'please_formal lets_formal', 'easy_hard hard_to hate_to nice_to', 'to_person to_person2', 'with with_rang with_hago', 'from_to_person from_to_person2']
RELATED = {}
for ids in map(str.split, TWINS):
    for i in ids:
        RELATED[i] = [x for x in ids if x != i]
        if i != ids[0] and ids[0] in HIDE:
            HIDE[i] = set(HIDE[ids[0]])
    for hidden in HIDE.values():
        if ids[0] in hidden:
            hidden.update(ids)


def expression(rule):
    """cards.txt shorthand -> a regular expression over the tokens of [tokens].
    P(은|는): a noun with that particle at its end; V(지만): a verb, or a noun with 이다, with that ending."""
    rule = re.sub(r'(?<![\w가-힣])P\(([^)]*)\)', lambda m: rf'(?:N:[^ +]+(?:\+[^ +]+)*\+(?:{m[1]})(?=[ +]|$))', rule)
    return re.sub(r'(?<![\w가-힣])V\(([^)]*)\)', lambda m: r'(?:\+었(?=[ +]|$))' if m[1] == '었' else
                  rf'(?:(?:V:[^ ]+?|N:[^ ]*이다)\+(?:[^ ]*\+)?(?:{m[1]})(?=[ ]|$))', rule)


def tokens(kd, line, translation=''):
    """기다렸지만 안 와 -> V:기다리다+었+지만 X:안 V:오다+어. U: a word the analyzer can't read."""
    out, ws = [], line.split()
    for i, w in enumerate(ws):
        bare = re.sub('[^가-힣]', '', w)
        if not bare:
            continue
        if bare in ('안', '못'):
            out.append('X:' + bare)
            continue
        c = kd.read(w, translation, ' '.join(ws[:i]))
        if not c:
            out.append('U:' + bare)
            continue
        c = c[0]
        verb = c['lemma'].endswith('다') and c['entries'][0][0] in ('v', 'adj', 'av', 'aa')
        out.append(('V:' if verb else 'N:') + '+'.join(p.replace(' + ', '+').replace(' ', '') for p in c['parts']))
    return ' '.join(out)


def cards_in(cards, toks):
    ids = [c['id'] for c in cards if re.search(c['rx'], toks)]
    hidden = {h for i in ids for h in HIDE.get(i, ())}
    return [i for i in ids if i not in hidden]


def main():
    sys.stdout.reconfigure(encoding='utf-8')
    kd = KoDict(os.path.join(APP, 'assets/dict/ko_en.json.gz'))
    joins, after = {'label': {}, 'why': {}}, {}
    for l in open(os.path.join(HERE, 'joins.txt'), encoding='utf-8'):
        if l.strip() and l[0] != '#':
            kind, a, b, *card = l.rstrip('\n').split('|')
            if kind != 'next':
                joins[kind][a] = b
                continue
            for x in a.split():
                for y in b.split():
                    after.setdefault(x, {})[y] = card[0]
    said = read_glosses(os.path.join(HERE, 'glosses.txt'))
    cards = []
    for l in open(os.path.join(HERE, 'cards.txt'), encoding='utf-8'):
        if l.strip() and l[0] != '#':
            i, title, level, meaning, note, ex, tr, how, rule = l.rstrip('\n').split('|', 8)
            cards.append({'id': i, 'title': title, 'level': int(level.lstrip('q')), **({'quiet': True} if level[0] == 'q' else {}), 'meaning': meaning, 'note': note, 'example': ex, 'translation': tr, 'forms': [[at, x, meanings(i, x, said)] for at, x in forms(how, joins['label'])] if how else [], **({'related': RELATED[i]} if i in RELATED else {}), 'rx': expression(rule) if rule else '(?!)'})
    ids = [c['id'] for c in cards]
    assert len(ids) == len(set(ids)), 'an id twice'
    assert not set(said['c']) - set(ids), set(said['c']) - set(ids)
    assert not {c for m in after.values() for c in m.values()} - set(ids)
    assert all(when for c in cards for when, *_ in c['forms'])
    assert not {x for i, v in RELATED.items() for x in (i, *v)} - set(ids)
    assert not {h for k, v in HIDE.items() for h in (k, *v)} - set(ids), {h for k, v in HIDE.items() for h in (k, *v)} - set(ids)
    notes, opens = {'V': {}, 'A': {}, 'H': {}, 'N': {}}, {'V': {}, 'A': {}, 'H': {}, 'N': {}}
    for l in open(os.path.join(HERE, 'endings.txt'), encoding='utf-8'):
        if l.strip() and l[0] != '#':
            kind, labels, text, card = l.rstrip('\n').split('|')
            assert card in ids, card
            for x in labels.split():
                notes[kind].setdefault(x, text)
                opens[kind].setdefault(x, card)
    bad, fixtures = 0, []
    for c in cards:
        if c['rx'] == '(?!)':
            continue
        # every card must find its own example
        t = tokens(kd, c['example'].split(' = ')[0], c['translation'])
        got = cards_in(cards, t)
        if c['id'] not in got:
            bad += 1
            print('own example not found:', c['id'], c['example'], t, got)
        fixtures.append([c['example'].split(' = ')[0], c['translation'], t, got])
    for l in open(os.path.join(HERE, 'check_lines.txt'), encoding='utf-8'):
        line, tr = l.rstrip('\n').split('\t')
        t = tokens(kd, line, tr)
        fixtures.append([line, tr, t, cards_in(cards, t)])
    data = {'v': 1, 'cards': cards, 'hide': {k: sorted(v) for k, v in HIDE.items() if v}, 'notes': notes, 'opens': opens, 'why': joins['why'], 'next': after}
    raw = json.dumps(data, ensure_ascii=False, separators=(',', ':')).encode()
    with open(os.path.join(APP, 'assets/dict/ko_grammar.json.gz'), 'wb') as f:
        f.write(gzip.compress(raw, 9, mtime=0))
    with open(os.path.join(APP, 'test/fixtures_ko_grammar.json'), 'w', encoding='utf-8') as f:
        json.dump(fixtures, f, ensure_ascii=False, indent=0)
    print(sum('quiet' not in c for c in cards), 'cards,', sum('quiet' in c for c in cards), 'quiet,', bad, 'examples not found')
    sys.exit(bad > 0)


if __name__ == '__main__':
    main()
