"""Count, in Korean lyrics, which sense of a word is used, from the noun before a verb.

한국어기초사전 lists "구" examples under each sense (노래를 부르다 under 부르다 'sing'). Lyrics show
which noun comes before which verb (노래를 불러). Joined, they say how often each sense is sung,
and which noun + verb pairs lyrics use.

  python -I ko_senses.py <krdict_json.zip> <ko_en.json.gz> <lyrics dir> <out.json.gz>

Writes {senses: {lemma: [[pos, level, hom, [sense, ...]], ...]}, freq: {lemma: count},
        pairs: {verb: {noun|role: count}}, npairs: {noun: {role|verb: count}}, idioms: [[phrase, en, ko def], ...]}
where a sense is {en, endef, ko, phr: [[noun, role], ...], n}: n is how often lyrics use its pairs.
Only counts leave the lyrics: no line is written.
"""
import collections
import glob
import gzip
import html
import json
import os
import re
import sys
import zipfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ko_analyze import KoDict, NOUNISH, PRED  # noqa: E402
from collocations import SKIP  # noqa: E402

POS = {'명사': 'n', '대명사': 'pn', '수사': 'nu', '의존 명사': 'bn', '동사': 'v', '형용사': 'adj',
       '보조 동사': 'av', '보조 형용사': 'aa', '부사': 'adv', '관형사': 'det', '감탄사': 'int', '조사': 'pt'}
LEVEL = {'초급': 1, '중급': 2, '고급': 3}
SKIP_WORDS = set(SKIP)


def L(x):
    return x if isinstance(x, list) else [x]


def feats(fs):
    d = collections.defaultdict(list)
    for f in L(fs):
        if isinstance(f, dict) and 'att' in f and 'val' in f:
            d[f['att']].append(f['val'])
    return d


def role(label):
    """The particle a noun carries, by what it says about the verb after it."""
    first = (label or '').split(' + ')[0]
    if first in ('을', '를', 'ㄹ'):
        return 'o'
    if first in ('이', '가'):
        return 's'
    if first in ('은', '는', 'ㄴ', '도', '만', '까지', '조차', '마저'):
        return 't'  # either: 노래는 불러, 힘은 들어
    if first in ('에', '에서', '에게', '한테', '께', '로', '으로', '에다', '에다가', '속에', '엔', '에선'):
        return 'e'
    if first == '':
        return 'b'
    return None


class Nouns:
    """A lyric word read as noun + particle: 노래를 -> (노래, o)."""

    def __init__(self, kd):
        self.kd, self.memo = kd, {}

    def __call__(self, w):
        if w not in self.memo:
            got = None
            for c in self.kd.analyze(w)[:2]:
                if any(h[0] in ('n', 'pn', 'nu') for h in c['entries']) and len(c['parts']) <= 2:
                    r = role(c['parts'][1] if len(c['parts']) == 2 else '')
                    if r and len(c['lemma']) >= 1:
                        got = (c['lemma'], r)
                        break
            self.memo[w] = got
        return self.memo[w]


def read_krdict(src):
    z = zipfile.ZipFile(src)
    entries, idioms = [], []
    for name in sorted(z.namelist()):
        if not name.endswith('.json'):
            continue
        for e in L(json.load(z.open(name))['LexicalResource']['Lexicon']['LexicalEntry']):
            f = feats(e.get('feat', []))
            unit = f.get('lexicalUnit', [''])[0]
            lemma = feats([x for lm in L(e['Lemma']) for x in L(lm.get('feat', []))])['writtenForm'][0].strip()
            senses = []
            for s in L(e.get('Sense', [])):
                sf = feats(s.get('feat', []))
                en = endef = ''
                for q in L(s.get('Equivalent', [])):
                    qf = feats(q.get('feat', []))
                    if qf.get('language', [''])[0] == '영어':
                        en = html.unescape((qf.get('lemma') or [''])[0]).strip()
                        endef = html.unescape((qf.get('definition') or [''])[0]).strip()
                phr = [feats(x.get('feat', [])).get('example', [''])[0] for x in L(s.get('SenseExample', []))
                       if feats(x.get('feat', [])).get('type', [''])[0] == '구']
                senses.append({'en': en, 'endef': endef, 'ko': (sf.get('definition') or [''])[0].strip(), 'ex': phr})
            if unit == '단어':
                pos = POS.get(f.get('partOfSpeech', [''])[0], '')
                lv = LEVEL.get(f.get('vocabularyLevel', [''])[0], 0)
                hom = int((f.get('homonym_number') or ['0'])[0] or 0)
                entries.append((lemma, pos, lv, hom, senses))
            elif unit in ('관용구', '구') and senses:
                idioms.append([lemma, senses[0]['en'], senses[0]['ko']])
    return entries, idioms


def main(src, dict_path, lyr, out):
    kd = KoDict(dict_path)
    nouns = Nouns(kd)
    entries, idioms = read_krdict(src)

    # lyrics: how often each word is sung, and which noun comes before which verb
    freq, pairs = collections.Counter(), collections.defaultdict(collections.Counter)
    npairs = collections.defaultdict(collections.Counter)  # noun -> role|verb after it: 눈 -> o|감다
    memo = {}
    for p in sorted(glob.glob(f'{lyr}/ko.jsonl') + glob.glob(f'{lyr}/ko_*.jsonl')):
        for raw in open(p, encoding='utf-8'):
            for line in json.loads(raw)['lyrics'].splitlines():
                ws = re.findall('[가-힣]+', line)
                for i, w in enumerate(ws):
                    if w not in memo:
                        memo[w] = kd.analyze(w)[:3]
                    cands = memo[w]
                    if not cands:
                        continue
                    freq[cands[0]['lemma']] += 1
                    preds = {c['lemma'] for c in cands if any(h[0] in PRED for h in c['entries'])}
                    if not preds:
                        continue
                    j = i - 1
                    while j >= 0 and ws[j] in SKIP_WORDS and j > i - 3:
                        j -= 1
                    got = nouns(ws[j]) if j >= 0 else None
                    if got:
                        for lemma in preds:
                            pairs[lemma][f'{got[0]}|{got[1]}'] += 1
                        if j == i - 1:
                            npairs[got[0]][f'{got[1]}|{cands[0]["lemma"]}'] += 1

    # krdict senses with their pairs, counted
    senses = collections.defaultdict(list)
    for lemma, pos, lv, hom, ss in entries:
        out_ss = []
        for s in ss:
            phr = []
            for ex in s['ex']:
                ws = ex.strip(' .').split()
                if len(ws) >= 2 and ws[-1] == lemma:
                    got = nouns(ws[-2])
                    if got and got not in phr:
                        phr.append(got)
            seen = pairs.get(lemma, {})
            n = sum(seen.get(f'{a}|{r}', 0) + (seen.get(f'{a}|t', 0) if r in ('o', 's') else 0) for a, r in phr)
            out_ss.append({'en': s['en'], 'endef': s['endef'], 'ko': s['ko'], 'phr': [list(x) for x in phr], 'n': n})
        senses[lemma].append([pos, lv, hom, out_ss])
    with gzip.open(out, 'wt', encoding='utf-8') as fh:
        json.dump({'senses': senses, 'freq': dict(freq.most_common()),
                   'pairs': {k: dict(v.most_common()) for k, v in pairs.items()},
                   'npairs': {k: dict(v.most_common(40)) for k, v in npairs.items()}, 'idioms': idioms}, fh, ensure_ascii=False)
    print(f'{len(senses)} lemmas, {sum(freq.values())} lyric words, {sum(len(v) for v in pairs.values())} pairs, {len(idioms)} idioms')


if __name__ == '__main__':
    main(*sys.argv[1:5])
