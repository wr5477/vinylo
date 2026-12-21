"""Keep only the senses worth a learner's card for the Korean words lyrics use most, with a
stronger Gemini model than ko_order.py's: four on the card, at most two more under "more".

ko_order.py keeps every sense of 한국어기초사전 in order; a card listing them all is long, and many
are the core meaning with one object (하다 'smoke' is 담배를 하다, just 'do'). For the `top` words
(by lyric count, with at least 3 senses) Gemini gets the senses in their order with their glosses
and Korean definitions, and returns the ones to keep, in order, with plain learner glosses
(있다 be, have; 말하다 say). HAND below wins over Gemini. build_ko_dict.py keeps the rest of the
words to their first senses, and keeps the senses the shown pairs use.

  python -I ko_major.py <sense_order.json> <ko_senses.json.gz> <key file>[,...] <out sense_major.json> [top]

Writes {lemma: {"keep": [sense id, ...], "gloss": {sense id: gloss}}}.
"""
import gzip
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from gemini import Gemini, QuotaSpent  # noqa: E402
from ko_order import POS_KO, sense  # noqa: E402

MAX_KEEP = 6
MODELS = ['gemini-3.5-flash']
# from the review of Gemini's answers (2026-12-18), by gloss: senses to leave out, glosses to rename.
# A repeated gloss is dropped the second time.
HAND = {
    '나': {'drop': ['or', 'even', 'about', 'at least']},
    '있다': {'rename': {'exist': 'be'}},
    '말하다': {'rename': {'speak': 'say'}},
    '그': {'drop': ['the', 'um']},
    '저': {'drop': ['um']},
    '이': {'drop': ['person']},
    '말': {'drop': ['end']},
    '이제': {'drop': ['present']},
    '거': {'drop': ['possession']},
    '때': {'drop': ['meal']},
    '손': {'drop': ['work', 'pair']},
    '채': {'drop': ['counter for houses', 'racket']},
    '걷다': {'drop': ['clear']},
    '날': {'drop': ['blade']},
    '곳': {'drop': ['counter for places']},
    '뜨다': {'rename': {'float': 'rise'}},  # 해가 뜨다
    # past the top 150, set by hand: the card's meanings in order, by gloss
    '걸다': {'keep': ['hang', 'call', 'risk', 'start', 'lock', 'initiate']},
    '알다': {'drop': ['know how to', 'can']},  # 할 줄 알다: an idiom card of its own
    '모르다': {'drop': ['be unable']},
}

SYSTEM = '''You trim the senses of Korean words for a pocket Korean-English dictionary in a song lyrics app for learners of Korean.
A learner taps a word in a lyric and sees at most 4 numbered senses; a "more" button shows at most 2 more.
For each input word you get its senses in their current order (commonest first): id, part of speech, English gloss, Korean definition.
Return for each word:
"keep": the sense ids worth showing, 1 to 6, in order, the meaning a learner meets most in everyday Korean and songs first.
  Leave out: a sense that is only the core meaning with one particular object or subject (하다 'smoke' as in 담배를 하다 is just 'do'; 하다 'wear' as in 목걸이를 하다), rare, technical, literary or old-fashioned senses, and a sense a learner understands from a kept one.
  A word with one main meaning keeps 1 or 2. Keep one sense of each auxiliary (보조) part of speech the word has.
"gloss": for each kept id, the plainest English a learner knows, 1 to 4 words, verbs without "to" (있다 be, have; 말하다 say; 않다 not; 보다 see; 하다 do). Keep the given gloss when it is already plain. One gloss only: no "or", no slashes, no brackets, no Korean. Two kept senses may not share a gloss.
Respond only with JSON: {"word": {"keep": ["h1.1", ...], "gloss": {"h1.1": "...", ...}}, ...} with every input word as a key.'''


def main(order_path, senses_path, keys, out, top='150'):
    order = json.load(open(order_path, encoding='utf-8'))
    d = json.load(gzip.open(senses_path, 'rt', encoding='utf-8'))
    senses, freq = d['senses'], d['freq']
    words = [w for w in sorted(order, key=lambda w: -freq.get(w, 0))
             if sum(len(g[3]) for g in order[w]['groups']) >= 3][:int(top)]
    g = Gemini(keys, out + '.cache.jsonl', models=MODELS)
    parts = [words[i:i + 10] for i in range(0, len(words), 10)]
    done = [0]

    def run(part):
        lines = []
        for w in part:
            lines.append(f'{w} (sung {freq.get(w, 0)} times)')
            for pos, _, gls, xs in order[w]['groups']:
                for gl, x in zip(gls, xs):
                    lines.append(f"  {x} [{POS_KO.get(pos, pos)}] {gl} | {sense(senses[w], x)['ko'][:70]}")

        def check(ans):
            if not isinstance(ans, dict):
                return 'not a JSON object'
            for w in part:
                a = ans.get(w)
                if not isinstance(a, dict):
                    return f'missing {w}'
                have = [x for grp in order[w]['groups'] for x in grp[3]]
                keep = list(dict.fromkeys(x for x in a.get('keep') or [] if x in have))[:MAX_KEEP]
                if not keep:
                    return f'{w}: keep at least one of its sense ids'
                gl = a.get('gloss') if isinstance(a.get('gloss'), dict) else {}
                clean, seen = {}, set()
                for x in keep:
                    t = gl.get(x)
                    t = re.sub(r'\([^)]*\)', '', t).split(' or ')[0].split('/')[0].strip(' .,') if isinstance(t, str) else ''
                    if t and not re.search('[가-힣]', t) and len(t) <= 40 and t.lower() not in seen:
                        clean[x] = t
                        seen.add(t.lower())
                a['keep'], a['gloss'] = keep, clean
            return None
        try:
            ans = g.ask(SYSTEM, '\n'.join(lines), check)
        except QuotaSpent:
            ans = None
        done[0] += len(part)
        print(f'{done[0]}/{len(words)}  asked {g.asked}' + ('' if ans else f'  gave up on {part}'), file=sys.stderr, flush=True)
        return ans

    result = {}
    for part, ans in zip(parts, g.map(run, parts, workers=2)):
        if ans:
            for w in part:
                result[w] = {'keep': ans[w]['keep'], 'gloss': ans[w]['gloss']}
    for w, h in HAND.items():
        if 'keep' in h and w in order:
            by = {g: x for grp in order[w]['groups'] for g, x in zip(grp[2], grp[3])}
            result[w] = {'keep': [by[g] for g in h['keep']], 'gloss': {}}
        if w not in result:
            continue
        gl = {x: g for grp in order[w]['groups'] for g, x in zip(grp[2], grp[3])}
        gl.update(result[w]['gloss'])
        keep, seen = [], set()
        for x in result[w]['keep']:
            g = h.get('rename', {}).get(gl[x], gl[x])
            if g in h.get('drop', []) or g.lower() in seen:
                continue
            keep.append(x)
            seen.add(g.lower())
            result[w]['gloss'][x] = g
        result[w]['keep'] = keep
    json.dump(result, open(out, 'w', encoding='utf-8'), ensure_ascii=False, indent=0, sort_keys=True)
    print(f'{len(result)} of {len(words)} words trimmed')


if __name__ == '__main__':
    main(*sys.argv[1:])
