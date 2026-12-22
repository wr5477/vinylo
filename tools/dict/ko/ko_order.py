"""Order the senses of the Korean words lyrics use most, commonest first, with Gemini.

Gemini gets 한국어기초사전's own senses (Korean definition, English equivalents, "구" examples) and the
pairs lyrics use the word in most (ko_senses.py: 손을 잡다 ×363, 눈을 감다 ×335). It names the
sense each pair uses, may only reorder the dictionary's senses, writes each a short English gloss,
and names homonyms a learner almost never meets (걸다 'fertile'), which leave the dictionary.
Every answer is checked: the same senses, each once, nothing made up.

Gemini's first KEEP senses stay first (they are the core ones: give, come, live). Then the lyrics
decide where they say enough: a sense whose pairs lyrics use at least EVIDENCE times comes next,
most used first, if they are SHARE of the word's uses; Gemini's order decides the rest and ties.

  python -I ko_order.py <ko_senses.json.gz> <key file>[,...] <out sense_order.json> [top | @word,word]

Writes {lemma: {"groups": [[pos, level, [gloss, ...], [sense id, ...]], ...], "drop": [homonym id, ...],
                "pairs": [[noun, role, verb, count, sense id], ...], "homs": [[pos, homonym number], ...]}}
where a sense id is h<homonym>.<sense> as 한국어기초사전 numbers them, each group is one part of
speech with its senses in order, and a pair is a noun + particle role + verb lyrics use (role:
o object, s subject, e place, t topic, b bare). build_ko_dict.py reads it.
"""
import gzip
import json
import os
import re
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from gemini import Gemini  # noqa: E402

POS_KO = {'n': '명사', 'pn': '대명사', 'nu': '수사', 'bn': '의존 명사', 'v': '동사', 'adj': '형용사',
          'av': '보조 동사', 'aa': '보조 형용사', 'adv': '부사', 'det': '관형사', 'int': '감탄사', 'pt': '조사', '': '품사 없음'}
PRED = {'v', 'adj', 'av', 'aa'}
GRAMMAR = {'av', 'aa', 'bn', 'pt'}  # never dropped: the analyzer reads auxiliaries and particles with them

# Gemini's first KEEP senses stay first; after them a sense whose lyric pairs are at least EVIDENCE
# uses and SHARE of the word's goes up (담배를 하다 ×30 is not 하다's)
KEEP = 3
EVIDENCE = 10
SHARE = 0.05
PAIRS = 14  # lyric pairs shown per word
PAIR_MIN = 3

SYSTEM = '''You order the senses of Korean words for a pocket Korean-English dictionary in a song lyrics app.
A learner taps a word in a lyric and sees its senses as a numbered list, the commonest first.
For each input word you get its homonyms (h1, h2 ...) and their senses (h1.1, h1.2 ...) from the National Institute of Korean Language's Basic Korean Dictionary: Korean definition, the dictionary's English equivalents and example phrases. Then the phrases song lyrics use the word in most, numbered p1, p2 ..., with how often.
Return for each word:
"pairs": for every lyric phrase p1, p2 ...: the sense id the word has in it, or "none" when the phrase is not a real phrase (a misreading) or fits no sense.
"drop": homonym ids only (h2, never a sense id like h1.3): the homonyms a learner almost never meets in modern Korean or in song lyrics: literary, technical, dialectal, old-fashioned or rare words that only share the spelling (걸다 the adjective 'fertile (soil)', 걷다 'clear away (of fog)'). Never drop the commonest homonym. Keep a homonym that everyday Korean uses (배 'pear', 배 'boat', 배 'belly' all stay). Usually [].
"order": every sense id of the homonyms you keep, each exactly once, commonest in everyday Korean and song lyrics first.
"gloss": for every sense id in "order", the one short English gloss a learner understands at once, the way a pocket dictionary writes it: usually one word, at most 4, verbs without "to", may use one's / someone / something (call, sing, hang, bet, put one's hopes on, fall asleep, talk to). One gloss only: never "A or B", no slashes, no brackets, no Korean. Translate the Korean definition; do not add meanings it lacks. Two senses may not share a gloss.
Respond only with JSON: {"word": {"pairs": {"p1": "h1.1", ...}, "drop": [], "order": ["h1.2", ...], "gloss": {"h1.2": "...", ...}}, ...} with every input word as a key.'''


def batchim(w):
    c = ord(w[-1]) - 0xAC00
    return 0 <= c < 11172 and c % 28 != 0


def josa(noun, role):
    """The particle a role is written with after this noun: 손을, 노래를, 눈이, 맘에."""
    b = batchim(noun)
    return {'o': '을' if b else '를', 's': '이' if b else '가', 'e': '에', 't': '은' if b else '는', 'b': ''}[role]


def phrase(noun, role, verb):
    return f'{noun}{josa(noun, role)} {verb}'


def lyric_pairs(lemma, homs, d):
    """The pairs lyrics use the word in, most used first: [(noun, role, verb, count)]. A bare noun
    (손 잡아) and a topic one (손은 잡아) count with the object or subject form when there is one."""
    raw = {}
    if any(h[0] in PRED for h in homs):
        for k, n in d['pairs'].get(lemma, {}).items():
            noun, role = k.split('|')
            raw[(noun, role, lemma)] = n
    if any(h[0] in ('n', 'pn', 'nu', 'bn') for h in homs):
        for k, n in d['npairs'].get(lemma, {}).items():
            role, verb = k.split('|')
            raw[(lemma, role, verb)] = raw.get((lemma, role, verb), 0) + n
    merged = {}
    for (noun, role, verb), n in raw.items():
        if role in ('b', 't'):
            for r in ('o', 's'):
                if (noun, r, verb) in raw:
                    role = r
                    break
            else:
                role = 'o' if role == 'b' else role
        merged[(noun, role, verb)] = merged.get((noun, role, verb), 0) + n
    out = sorted(((*k, n) for k, n in merged.items() if n >= PAIR_MIN and len(k[0]) >= 1), key=lambda x: -x[3])
    return out[:PAIRS]


def describe(lemma, n, homs, pairs):
    out = [f'{lemma} (sung {n} times)']
    for k, (pos, lv, hom, ss) in enumerate(homs):
        out.append(f'  h{k + 1} {POS_KO.get(pos, pos)}' + (f' level {lv}' if lv else ''))
        for i, s in enumerate(ss):
            ex = ', '.join(a + josa(a, r) for a, r in s['phr'][:6])
            out.append(f"    h{k + 1}.{i + 1} {s['ko'][:80]} | {s['en'][:60]}" + (f' | {ex}' if ex else ''))
    if pairs:
        out.append('  lyrics: ' + ', '.join(f'p{i + 1} {phrase(a, r, v)} ×{c}' for i, (a, r, v, c) in enumerate(pairs)))
    return '\n'.join(out)


def ids(homs):
    return {f'h{k + 1}.{i + 1}' for k, h in enumerate(homs) for i in range(len(h[3]))}


def sense(homs, x):
    k, i = (int(y) for y in x[1:].split('.'))
    return homs[k - 1][3][i - 1]


def krdict_gloss(homs, x):
    """The dictionary's first English equivalent: 'call for' of 'call for; call out for; gesture'."""
    return re.split(r'[;,]', sense(homs, x)['en'])[0].strip() or '?'


def tidy(t):
    """One gloss: 'clear or lift' -> 'clear'; no brackets, no slashes, nothing Korean."""
    t = re.sub(r'\([^)]*\)', '', t).split(' or ')[0].split('/')[0].split(';')[0].strip(' .,')
    return '' if re.search('[가-힣]', t) or len(t) > 40 else re.sub(r'\s+', ' ', t)


def by_evidence(order, used, keep=KEEP, least=EVIDENCE):
    """Gemini's first `keep` senses stay first: put first by pair counts alone, a sense one big pair
    uses (상처를 주다 'inflict', 비가 오다 'fall') went ahead of the core one (give, come), whose uses
    spread over many small pairs. After them the senses lyrics use (`used`: sense id -> count, at
    least `least`), most used first; then Gemini's order for the rest."""
    head = order[:keep]
    rest = order[keep:]
    rank = {x: i for i, x in enumerate(rest)}
    return head + sorted(rest, key=lambda x: (-used.get(x, 0) if used.get(x, 0) >= least else 0, rank[x]))


def main(src, keys, out, top='800'):
    d = json.load(gzip.open(src, 'rt', encoding='utf-8'))
    senses, freq = d['senses'], d['freq']
    if top.startswith('@'):  # a trial: @걸다,부르다
        words = top[1:].split(',')
    else:
        words = [w for w in freq if w in senses and sum(len(h[3]) for h in senses[w]) >= 2][:int(top)]
    pairs = {w: lyric_pairs(w, senses[w], d) for w in words}
    g = Gemini(keys, out + '.cache.jsonl')
    # requests of at most 6 words and about 45 senses: long answers come back slowly or broken
    parts, cur, n = [], [], 0
    for w in words:
        k = sum(len(h[3]) for h in senses[w])
        if cur and (len(cur) >= 6 or n + k > 45):
            parts.append(cur)
            cur, n = [], 0
        cur.append(w)
        n += k
    if cur:
        parts.append(cur)
    done = [0]

    def run(part):
        prompt = '\n\n'.join(describe(w, freq.get(w, 0), senses[w], pairs[w]) for w in part)

        def check(ans):
            if not isinstance(ans, dict):
                return 'not a JSON object'
            for w in part:
                a = ans.get(w)
                if not isinstance(a, dict):
                    return f'missing {w}'
                homs = senses[w]
                # a sense id in drop is a rare sense: it goes last, not away (homonyms alone leave)
                drop = [x for x in a.get('drop') or [] if isinstance(x, str) and '.' not in x]
                rare = [x for x in a.get('drop') or [] if isinstance(x, str) and '.' in x]
                if not all(re.fullmatch(r'h[0-9]+', x) and int(x[1:]) <= len(homs) for x in drop) or len(drop) >= len(homs):
                    return f'{w}: bad drop {drop}: list homonym ids such as h2'
                drop = [x for x in drop if homs[int(x[1:]) - 1][0] not in GRAMMAR]
                want = {x for x in ids(homs) if x.split('.')[0] not in drop}
                order = [x for x in a.get('order') or [] if x in want]
                order = list(dict.fromkeys(order))
                order += [x for x in sorted(want - set(order), key=lambda x: [int(y) for y in x[1:].split('.')]) if x in rare]
                a['order'], a['drop'] = order, drop
                if set(order) != want:
                    return f'{w}: order must list each of {sorted(want - set(order))[:20]} too'
                gl = a.get('gloss')
                if not isinstance(gl, dict) or not all(isinstance(gl.get(x), str) and gl[x].strip() for x in order):
                    return f'{w}: give a gloss for every sense id in order'
                for x in order:
                    gl[x] = tidy(gl[x]) or krdict_gloss(homs, x)
                # two senses with one gloss: the later one keeps the dictionary's own English
                seen = set()
                for x in order:
                    if gl[x].lower() in seen:
                        gl[x] = krdict_gloss(homs, x)
                    seen.add(gl[x].lower())
                ps = a.get('pairs') if isinstance(a.get('pairs'), dict) else {}
                a['pairs'] = {f'p{i + 1}': (ps.get(f'p{i + 1}') if ps.get(f'p{i + 1}') in want else None) for i in range(len(pairs[w]))}
            return None
        ans = g.ask(SYSTEM, prompt, check)
        done[0] += len(part)
        print(f'{done[0]}/{len(words)}  asked {g.asked}' + ('' if ans else f'  gave up on {part}'), file=sys.stderr, flush=True)
        return ans

    result = {}
    for part, ans in zip(parts, g.map(run, parts)):
        if ans is None:
            continue
        for w in part:
            a, homs = ans[w], senses[w]
            ps = [[*p, a['pairs'].get(f'p{i + 1}')] for i, p in enumerate(pairs[w])]
            # a verb's pairs tell its senses apart; a noun's pairs (눈을 감다) tell the noun's
            used = {}
            for noun, role, verb, c, x in ps:
                if x and (verb == w or noun == w):
                    used[x] = used.get(x, 0) + c
            groups = []
            for x in by_evidence(a['order'], used, least=max(EVIDENCE, SHARE * freq.get(w, 0))):
                k, i = (int(y) for y in x[1:].split('.'))
                pos, lv = homs[k - 1][0], homs[k - 1][1]
                grp = next((gr for gr in groups if gr[0] == pos), None)
                if grp is None:
                    grp = [pos, lv, [], []]
                    groups.append(grp)
                grp[1] = min([v for v in (grp[1], lv) if v] or [0])
                grp[2].append(a['gloss'][x])
                grp[3].append(x)
            result[w] = {'groups': groups, 'drop': a['drop'], 'pairs': ps, 'homs': [[h[0], h[2]] for h in homs]}
    json.dump(result, open(out, 'w', encoding='utf-8'), ensure_ascii=False, indent=0, sort_keys=True)
    print(f'{len(result)} of {len(words)} words ordered')


if __name__ == '__main__':
    main(*sys.argv[1:5])
