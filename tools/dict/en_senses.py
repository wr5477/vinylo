"""More Korean meanings, commonest first, for the English words lyrics use most.

en_ko.json.gz has at most 3 meanings a word, not always in the order learners need. For the `top`
words of the lyrics (by base form), Gemini gets Wiktionary's English senses of the word, numbered,
and the card's meanings; it returns up to 8 short Korean meanings, commonest in song lyrics first,
each tied to the Wiktionary sense it translates, so it cannot add a sense Wiktionary lacks.

  python -I en_senses.py <en_freq.json> <wikt_phrases.json.gz> <en_ko.json.gz> <key file>[,...] <out.json> [top]

<en_freq.json> is [[base word, count], ...] from the lyrics. Writes {word: [meaning, ...]};
en_dict_add.py puts them into en_ko.json.gz.
"""
import gzip
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from gemini import Gemini  # noqa: E402

SYSTEM = '''You write the Korean meanings of English words for a pocket English-Korean dictionary in a song lyrics app for Korean learners.
A learner taps a word in a lyric and sees its meanings as a numbered list: the first four on the card, the rest under "more".
For each input word you get its English senses from Wiktionary, numbered s1, s2 ..., and the meanings the card shows now.
Return for each word up to 8 meanings, the sense commonest in song lyrics and everyday English first, as [sense number, Korean meaning] pairs.
Rules:
- Each meaning translates the Wiktionary sense you name. Do not add senses Wiktionary lacks. Skip archaic, obsolete, technical and rare senses.
- One meaning per sense, short, the way a Korean learner's dictionary writes it (떠나다, 남기다, 왼쪽의). A verb ends in 다. No sentences, no English, no brackets.
- Two meanings may not be the same Korean word.
- A function word (the, to, of, and) gets 1 to 3 meanings.
Respond only with JSON: {"word": [["s2", "..."], ["s1", "..."]], ...} with every input word as a key.'''

SKIP_TAGS = {'archaic', 'obsolete', 'rare', 'dated', 'dialectal'}


def main(freq_path, wikt, en_path, keys, out, top='3000'):
    freq = json.load(open(freq_path, encoding='utf-8'))
    words = json.load(gzip.open(wikt, 'rt', encoding='utf-8'))['words']
    en = json.load(gzip.open(en_path, 'rt', encoding='utf-8'))
    todo = []
    for w, _ in freq:
        if len(todo) >= int(top):
            break
        e = en.get(w)
        if not e or e.get('b') or not words.get(w) or not re.fullmatch(r"[a-z][a-z']*", w):
            continue
        todo.append(w)

    def senses(w):
        out = []
        for r in words[w]:
            for gloss, tags in r['senses']:
                if SKIP_TAGS & set(tags):
                    continue
                out.append(f"{r['pos']}: {gloss[:120]}")
        return out[:14]

    g = Gemini(keys, out + '.cache.jsonl')
    parts = [todo[i:i + 40] for i in range(0, len(todo), 40)]
    done = [0]

    def run(part):
        lines = []
        for w in part:
            lines.append(f'{w}  (card now: {", ".join(en[w].get("m", []))})')
            lines += [f'  s{i + 1} {s}' for i, s in enumerate(senses(w))]

        def check(ans):
            if not isinstance(ans, dict):
                return 'not a JSON object'
            for w in part:
                a = ans.get(w)
                if not isinstance(a, list):
                    return f'missing {w}'
                n = len(senses(w))
                ok, seen = [], set()
                for x in a:
                    if not (isinstance(x, list) and len(x) == 2 and isinstance(x[0], str) and isinstance(x[1], str)):
                        continue
                    m = re.sub(r'\([^)]*\)', '', x[1]).strip()
                    if not re.fullmatch(r's\d+', x[0]) or not 1 <= int(x[0][1:]) <= n:
                        continue  # a sense Wiktionary does not list: not taken
                    if not m or not re.search('[가-힣]', m) or re.search('[A-Za-z]', m) or len(m) > 20 or m in seen:
                        continue
                    seen.add(m)
                    ok.append(m)
                ans[w] = ok[:8]  # none: the card keeps its meanings (ain't)
            if sum(1 for w in part if not ans[w]) > len(part) // 4:
                return 'most words need at least one meaning from their Wiktionary senses'
            return None
        ans = g.ask(SYSTEM, '\n'.join(lines), check)
        done[0] += len(part)
        print(f'{done[0]}/{len(todo)}  asked {g.asked}' + ('' if ans else '  gave up'), file=sys.stderr, flush=True)
        return ans

    result = json.load(open(out, encoding='utf-8')) if os.path.exists(out) else {}
    for part, ans in zip(parts, g.map(run, parts)):
        if ans:
            for w in part:
                if ans[w]:
                    result[w] = ans[w]
    json.dump(result, open(out, 'w', encoding='utf-8'), ensure_ascii=False, indent=0, sort_keys=True)
    print(f'{len(result)} words')


if __name__ == '__main__':
    main(*sys.argv[1:7])
