"""Adds to the English word card dictionary (en_ko): fuller meanings of the words lyrics use most,
and the idioms lyrics sing (give up, hold on). Does not rebuild it: build_card_dict.py stays as it
was, and this reads its output.

  python -I -X utf8 en_dict_add.py <en_ko_card.json.gz> <en_senses.json> <en_idioms_judged.json> <wikt_phrases.json.gz> <out en_ko.json.gz> [idioms=400]

en_senses.json (en_senses.py): word -> Korean meanings from Wiktionary's senses; added after the
  card's own meanings, which keep their order.
  Its forms (gave -> give) drop their own meanings, so a word and its forms show one card.
en_idioms_judged.json (en_phrases.py judge): phrase -> {keep, literal, ko, songs}. Kept are the
  idioms lyrics seldom sing with their plain meaning, most sung first; NOT_BEFORE marks plain
  uses of the rest (look up | at the sky), and DROP takes out ones read wrong too often.
An idiom entry: key = its words (give up, lose one's mind), {p: 숙어, m: meanings, x: words that
may not follow it}. The app finds them in a line the way en_phrases.Matcher does.
"""
import gzip
import json
import re
import sys

from en_phrases import phrase_words

MAX_MEANINGS = 6  # four on the card, two under "more"

# Idioms whose words are often sung plainly; kept only when not followed by these words.
NOT_BEFORE = {
    'look up': ['at', 'to', 'into', 'and', 'from'],
    'come back': [],
    'get up': [],
    'go down': ['the', 'to', 'on'],
    'come up': ['the', 'to'],
    'pick up': ['the', 'my', 'your'],
    'turn up': ['the'],
    'hold up': ['the', 'my', 'your'],
    'run away': [],
}
# Idioms the judge kept but lyrics mostly sing as plain words (in my eye, to let, your boy).
DROP = {
    'my eye', 'my foot', 'to let', 'catch me', 'hand up', 'see in', 'like like', 'in that', 'be to', 'is all',
    'and everything', 'up on', 'up and', 'do for', 'with it', 'call it', 'hit it', 'keep in', 'say what', 'tell all',
    'you what', 'what the', 'what it is', 'your boy', 'oh so', 'sit in', 'make for', 'you get that', 'what say',
    'be gone', 'the hell', 'roll with', 'and how', 'make good', 'get with', 'hop in', 'go nowhere', 'if ever',
    'put it down', "it's on", 'bring it', 'kick it', 'up to', 'all in', 'on it', 'out there', 'look in', 'for all',
    'ride with', 'take to', 'come to', 'turn to', 'wait on', 'of all', 'have it', 'be on', 'and all', 'do what',
    'that is', 'good and', 'nice and', 'light on', 'light down', 'have in', 'stand in', 'lie in', 'work in', 'do in', 'love away', 'and change',
    'can it', 'if that', 'have done', 'eat it', 'buy it', "isn't it", 'in the right', 'be a man', 'step to', 'hold in', 'hand on', "don't got",
    'more like', 'lay in', 'but for', 'make of', 'keep from', 'look to', 'to think that', 'every second', 'what about', 'be around', 'let ride', 'run back',
    'love on', 'play on', 'where you at', 'walk on', 'ride on', 'live on', 'roll in', 'roll on', 'jump on', 'step on', 'stay on', 'in the wind',
    'work it', 'on the block',
}
# from the review of the 400 picked (2026-12-18): plain words, or a meaning lyrics do not use
DROP |= {"at someone's door", 'stay out', 'look you', 'a la', 'run down', 'stick up', 'stand on', 'leave on', 'call on',
         'run up', 'drink in', 'come right', 'lock in', 'look on', 'i ask you', 'put through', 'down with'}
# Korean meanings fixed by hand
KO = {'make do': ['그럭저럭 때우다'], 'get by': ['그럭저럭 지내다'], 'rest in peace': ['편히 잠들다'],
      'give it up': ['포기하다', '박수를 보내다']}
# Sung plainly now and then, but worth their card: the card's meaning reads right either way.
KEEP_SOMETIMES = {
    'let go', 'make it', 'feel like', 'kind of', 'no more', 'no way', 'about to', 'as long as', 'nothing but',
    'make sure', 'so far', 'for sure', 'deal with', 'all the way', "take one's time", "on one's knees",
    'brand new', "in someone's eyes", "in one's head", 'be there', 'see you', 'so long', 'believe me',
    'get it', 'go crazy', 'drive crazy', 'say goodbye', 'in the middle of', 'on fire', "that's right",
    'let me see', 'you tell me', "don't you know", 'turn into', 'take away', 'look back', "on one's way",
    'in the world', 'good thing', 'mess up', 'shake it', 'let in', 'nothing but', 'close to',
    'you see', 'get to', 'be with',
}
# A phrasal verb ending in one of these keeps its card even when sung plainly (wake up, hold on):
# the plain meaning is among the card's.
PARTICLES = {'up', 'down', 'on', 'off', 'out', 'in', 'away', 'back', 'over', 'around', 'through', 'by'}
# How a key is written on the card when Wiktionary writes it otherwise.
WRITTEN = {'use to': 'used to', 'let know': 'let someone know', 'let be': 'let it be'}


def bare(m):
    """A meaning as compared for repeats: 할 수 있다 = 할수있다 = ...할 수 있다 = ~할 수 있다."""
    return re.sub(r'[\s.~\-…()]', '', m)


def run_on(m):
    """A meaning Gemini wrote without its spaces (균형을잡다, 가만히있는): left out."""
    return bool(re.fullmatch('[가-힣]{5,}', m) and re.search('[을를에게이히고][가-힣]{2,}', m)
                or re.fullmatch('[가-힣]+[을를][가-힣]{2,}', m))


def pick_idioms(judged, top):
    out = []
    for p, a in sorted(judged.items(), key=lambda kv: -kv[1]['songs']):
        if not a['keep'] or not a['ko'] or p in DROP or ' ' not in p:
            continue
        if a['literal'] == 'often' and p not in NOT_BEFORE:
            continue
        verb = a.get('pos') == 'verb' and p.split()[-1] in PARTICLES
        if a['literal'] == 'sometimes' and p not in NOT_BEFORE and p not in KEEP_SOMETIMES and not verb:
            continue
        out.append(p)
    return out[:top]


def main(card, senses_path, judged_path, wikt, out, top='400'):
    en = json.load(gzip.open(card, 'rt', encoding='utf-8'))
    senses = json.load(open(senses_path, encoding='utf-8'))
    judged = json.load(open(judged_path, encoding='utf-8'))
    written = {}
    for orig in json.load(gzip.open(wikt, 'rt', encoding='utf-8'))['phrases']:
        ws = phrase_words(orig)
        if ws and orig != ' '.join(ws):
            written.setdefault(' '.join(ws), orig)  # drive crazy -> drive someone crazy
    changed = 0
    for w, ms in senses.items():
        if w not in en:
            continue
        # the card's meanings keep their order (Gemini's order was often off: right = 오른 first);
        # Gemini's other meanings follow them, mostly under "more"
        have = list(en[w].get('m', []))
        seen = {bare(m) for m in have}
        for m in ms:
            if isinstance(m, str) and re.search('[가-힣]', m) and not run_on(m) and bare(m) not in seen:
                have.append(m)
                seen.add(bare(m))
        ms = have
        ms = ms[:MAX_MEANINGS]
        if ms and en[w].get('m') != ms:
            en[w]['m'] = ms
            changed += 1
    forms = 0
    for w, e in en.items():
        if e.get('b') in senses and e.get('m'):
            del e['m']  # the form shows its base's meanings
            forms += 1
    idioms = pick_idioms(judged, int(top))
    for p in idioms:
        e = {'p': '숙어', 'm': KO.get(p, judged[p]['ko'])[:4]}
        h = WRITTEN.get(p) or written.get(p)
        if h:
            e['h'] = h
        if NOT_BEFORE.get(p):
            e['x'] = NOT_BEFORE[p]
        en[p] = e
    raw = json.dumps(en, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
    with open(out, 'wb') as f, gzip.GzipFile(fileobj=f, mode='wb', compresslevel=9, mtime=0) as z:
        z.write(raw)
    print(f'{changed} words got new meanings, {forms} forms share their base, {len(idioms)} idioms; '
          f'{len(en)} entries, {len(raw) // 1024} KB raw')


if __name__ == '__main__':
    main(*sys.argv[1:])
