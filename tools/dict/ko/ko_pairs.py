"""The noun + verb pairs the Korean word cards use, from the lyric pairs ko_order.py tied to senses.

A pair does two jobs, kept apart here:
  - deciding: the noun before a verb says which verb and which sense it is (길을 걸어 = 걷다 'walk',
    기대 걸어 = 걸다 'put one's hopes on'). Every clean pair lyrics use PAIR_MIN times does this.
  - showing: the card writes the pair by the sense the line uses, "put one's hopes on (기대를 걸다)".
    Only pairs Gemini calls set phrases are shown.
Gemini also writes the pair's own English, where 한국어기초사전's is off (말을 걸다 is not 'provoke'),
for the TOP most used pairs. A sense used mostly through one shown pair (DOMINANT of its uses) takes
that pair's English as its gloss.

  python -I ko_pairs.py <sense_order.json> <ko_senses.json.gz> <key file>[,...] <out pairs.json> [top]

Writes {"pairs": [[noun, role, verb, sense id, english, show, count], ...],
        "gloss": {verb: {sense id: gloss}}}   (the senses whose gloss a pair replaces)
"""
import gzip
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from gemini import Gemini  # noqa: E402
from ko_order import phrase, sense  # noqa: E402

PAIR_MIN = 5
DOMINANT = 0.6
# nouns too general to tell a sense: 나를 걸어, 거를 해
GENERAL = set('나 너 저 우리 그대 당신 자기 그 이 저것 그것 이것 것 거 수 때 데 뭐 무엇 누구 하 되 하나 모두 다 이 여기 거기 저기 오늘 지금 사람 니 내 네 제'.split())

# from the review of Gemini's answers (2026-12-18): pairs plain enough not to write on the card,
# pairs that are misreadings, and better English
PLAIN = set('''품에|안기다 뒤를|돌다 머리가|아프다 모습이|남다 맘을|받다 숨을|참다 맘을|가지다 혼자를|두다
생각을|말다 맘을|보이다 가슴에|남다 마음을|달래다 리듬에|맞추다 혼자가|아니다 곁을|맴돌다 시간을|되돌리다
길을|떠나다 고개를|돌리다 뒤를|돌아보다 눈을|피하다 맘을|녹이다 맘을|열다 마음을|열다 생각에|잠기다'''.split())
BAD = {'코를|묻다', '혼자를|두다'}
EN = {'가슴이|뛰다': 'heart races', '말을|걸다': 'talk to', '눈치를|보다': 'read the room', '꽃길을|걷다': 'have a bright future'}

SYSTEM = '''You check Korean noun + verb pairs for a Korean-English dictionary in a song lyrics app.
A learner taps the verb of a lyric line. When the noun before it makes a known pair, the card shows the verb's senses as a numbered list and marks the sense this line uses.
For each input pair you get: the pair, how often lyrics use it, the verb's sense it uses (its gloss on the card) and the dictionary's English and Korean definition of that sense.
Return for each pair:
"en": the pair's meaning in natural English, the way a learner's dictionary glosses the whole pair, 1 to 4 words, verbs without "to" (전화를 걸다 call, 말을 걸다 talk to, 기대를 걸다 put one's hopes on, 잠이 들다 fall asleep, 맘에 들다 like, 노래를 부르다 sing). Usually the sense gloss itself.
"show": true when the pair is a set phrase a learner should learn as a unit, because the verb's plain meaning would mislead (기대를 걸다, 말을 걸다, 잠이 들다, 맘에 들다, 힘이 들다, 시동을 걸다). false for a verb with its plain object (손을 잡다, 노래를 부르다, 길을 걷다, 밥을 먹다).
"ok": false when the pair is not real Korean usage or the sense given does not fit it.
Respond only with JSON: {"pair": {"en": "", "show": false, "ok": true}, ...} with every input pair as a key.'''


def main(order_path, senses_path, keys, out, top='300'):
    order = json.load(open(order_path, encoding='utf-8'))
    senses = json.load(gzip.open(senses_path, 'rt', encoding='utf-8'))['senses']
    rows = []
    for verb, o in order.items():
        gloss = {x: g for grp in o['groups'] for g, x in zip(grp[2], grp[3])}
        for noun, role, v, count, x in o['pairs']:
            if v != verb or not x or x not in gloss or count < PAIR_MIN or noun in GENERAL or len(noun) < 1:
                continue
            if not re.fullmatch('[가-힣]+', noun):
                continue
            rows.append([noun, role, verb, x, gloss[x], count])
    rows.sort(key=lambda r: -r[5])
    ask = rows[:int(top)]
    g = Gemini(keys, out + '.cache.jsonl')
    parts = [ask[i:i + 30] for i in range(0, len(ask), 30)]

    def label(r):
        return phrase(r[0], r[1], r[2])

    def run(part):
        lines = []
        for r in part:
            s = sense(senses[r[2]], r[3])
            lines.append(f'{label(r)}\t×{r[5]}\tsense gloss: {r[4]}\tdictionary: {s["en"][:60]} / {s["ko"][:60]}')

        def check(ans):
            if not isinstance(ans, dict):
                return 'not a JSON object'
            for r in part:
                a = ans.get(label(r))
                if not isinstance(a, dict):
                    return f'missing {label(r)}'
                en = a.get('en')
                if not isinstance(en, str) or not en.strip() or re.search('[가-힣()/]', en) or len(en) > 40 or ' or ' in en:
                    return f'bad en for {label(r)}: one gloss, no "or", no brackets'
            return None
        return g.ask(SYSTEM, '\n'.join(lines), check)

    checked = {}
    for part, ans in zip(parts, g.map(run, parts)):
        if ans:
            for r in part:
                checked[label(r)] = ans[label(r)]
    pairs, used = [], {}
    for r in rows:
        a = checked.get(label(r))
        key = f'{phrase(r[0], r[1], r[2]).split()[0]}|{r[2]}'
        if a is not None and a.get('ok') is False or key in BAD:
            continue
        en = EN.get(key) or (a['en'].strip() if a else '')
        show = bool(a and a.get('show')) and key not in PLAIN
        pairs.append([r[0], r[1], r[2], r[3], en if en and en.lower() != r[4].lower() else '', show, r[5]])
        used.setdefault((r[2], r[3]), []).append((r[5], en, show))
    # a sense used mostly through one set phrase takes its English: 걸다 'provoke' -> talk to (말을 걸다).
    # Not through a plain pair: 주다 'give' is not "give love", 아프다 not "have a headache".
    fix = {}
    for (verb, x), us in used.items():
        total = sum(c for c, _, _ in us)
        c, en, show = max(us)
        core = [y for grp in order[verb]['groups'] for y in grp[3]][:3]  # 없다 'nonexistent', 보다 'check' stay
        if en and show and c >= DOMINANT * total and x not in core:
            cur = next(g_ for grp in order[verb]['groups'] for g_, y in zip(grp[2], grp[3]) if y == x)
            if en.lower() != cur.lower():
                fix.setdefault(verb, {})[x] = en
    json.dump({'pairs': pairs, 'gloss': fix}, open(out, 'w', encoding='utf-8'), ensure_ascii=False, indent=0, sort_keys=True)
    print(f'{len(pairs)} pairs ({sum(1 for p in pairs if p[5])} shown), {sum(len(v) for v in fix.values())} glosses from pairs')


if __name__ == '__main__':
    main(*sys.argv[1:6])
