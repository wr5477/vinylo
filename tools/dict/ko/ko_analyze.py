"""Find dictionary words in a Korean lyric word, using ko_en.json.gz.

Mirrors app/lib/core/dictionary.dart; keep the two in step.

  python -I ko_analyze.py <ko_en.json.gz> <word> [<word> ...]
  python -I ko_analyze.py <ko_en.json.gz> @cases.txt      (word<TAB>translation per line)
"""
import gzip
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from hangul import jamo, compose

NOUNISH = {'n', 'pn', 'nu', 'bn'}
PRED = {'v', 'adj', 'av', 'aa'}
OTHER = {'adv', 'det', 'int', 'pt', ''}  # pt: a particle written apart (조차)
POS_RANK = {'pn': 0, 'n': 1, 'v': 1, 'adj': 1, 'adv': 2, 'nu': 2, 'bn': 4, 'av': 5, 'aa': 5, 'det': 3, 'int': 3, '': 6}


class KoDict:
    def __init__(self, path):
        d = json.load(gzip.open(path, 'rt', encoding='utf-8'))
        self.e, self.b, self.r, self.aux = d['e'], d['b'], d['r'], set(d['aux'])
        self.sp = d.get('sp', {})
        self.co, self.skip, self.prefer = d.get('co', {}), set(d.get('cs', ())), set(d.get('pf', ()))
        self.yields = d.get('yd', {})  # 가늘다 -> 가다
        self.roles = {r: set(ps) for r, ps in d.get('cr', {}).items()}
        self.idioms = d.get('ki', {})  # 기대를 걸다 -> meanings

    def _pred(self, j, aux_only=False):
        """Every way j is a predicate base + ending: (lemma, base_len, label)."""
        out = []
        for k in range(1, len(j) + 1):
            for lemma, cls in self.b.get(j[:k], ()):
                if aux_only and lemma not in self.aux:
                    continue
                lab = self.r[cls].get(j[k:])
                if lab is not None:
                    out.append((lemma, k, lab, cls))
        return out

    def _syllable_end(self, j, k):
        # prefix j[:k] must end on a vowel or final, and the rest must not start with a vowel
        if k == 0 or not ('\u1161' <= j[k - 1] <= '\u11c2'):
            return False
        return k == len(j) or not ('\u1161' <= j[k] <= '\u1175')

    def context(self, before):
        """What the words before say the next verb is: 기대 -> {걸다: {m: put hope in, ...}}.
        m is the sense's meaning on the card, en the pair's own English ('' when the same), show
        whether the pair is an idiom (기대를 걸다), noun and role how it is written, back how many
        words of the line (split at spaces) the noun is before the verb."""
        spans = [(m.group(), m.start()) for m in re.finditer('[가-힣]+', before or '')]
        ws = [w for w, _ in spans]
        for i in range(len(ws) - 1, max(len(ws) - 4, -1), -1):
            at = i
            out = self._noun(ws[i])
            if not out and i:
                out, at = self._noun(ws[i - 1] + ws[i]), i - 1  # 모든 걸 = 모든걸
            if out:
                back = len(before[spans[at][1]:].split())
                return {k: dict(v, back=back) for k, v in out.items()}
            if ws[i] not in self.skip:
                break
        return {}

    def idiom(self, word, before='', after=''):
        """The idiom the tapped word is part of, from either of its words: (기대를 걸다, word places
        counted from the tapped one, as the line splits at spaces), or None. The verb is found by
        the noun before it; the noun by the verb after it, with at most two words between."""
        ctx = self.context(before)
        cands = in_context(self.analyze(word), ctx, '')
        r = ctx.get(cands[0]['lemma']) if cands else None
        if r and r['show']:
            key = pair_text(r['noun'], r['role'], cands[0]['lemma'])
            if key in self.idioms:
                return key, [-r['back'], 0]
        w = re.sub('[^가-힣]', '', word)
        rows = self._noun(w)
        if not rows:
            return None
        for t, tok in enumerate((after or '').split()[:3]):
            nxt = re.sub('[^가-힣]', '', tok)
            for c in self.analyze(nxt)[:3]:
                r = rows.get(c['lemma'])
                if r and r['show'] and not (r['role'] == 'b' and c['lemma'] in ('것', '거')):
                    key = pair_text(r['noun'], r['role'], c['lemma'])
                    if key in self.idioms:
                        return key, [0, t + 1]
            if nxt not in self.skip:
                break
        return None

    def _noun(self, w):
        if w:
            j = jamo(w)
            for k in range(len(j), 0, -1):
                rows = self.co.get(compose(j[:k]), ()) if self._syllable_end(j, k) else ()
                out = {}
                for role, lemma, m, en, show in rows:
                    if j[k:] in self.roles[role]:
                        out.setdefault(lemma, {'m': m, 'en': en, 'show': show, 'noun': compose(j[:k]), 'role': role})
                if out:
                    return out
        return {}

    def read(self, word, translation='', before=''):
        """Readings of a word in its line, best first."""
        return in_context(pick(self.analyze(word), translation), self.context(before), translation)

    def analyze(self, word):
        """Candidates, best first: dicts with lemma, parts (for display) and score."""
        w = re.sub(r'[^\uac00-\ud7a3]', '', word)
        if not w:
            return []
        j = jamo(w)
        found = {}

        def add(lemma, score, parts, kinds):
            hs = [h for h in self.e.get(lemma, []) if h[0] in kinds]
            if kinds is PRED:
                hs = [h for h in hs if h[0] in ('v', 'adj')] or hs  # the main verb, not its auxiliary use
            if len(parts) == 2 and parts[1] == '다':
                parts = parts[:1]  # the dictionary form itself
            if not hs:
                return
            level = min((h[1] or 4) for h in hs)
            score -= 3 * (level - 1)
            if any(h[0] == 'pn' for h in hs):
                score += 2
            cur = found.get(lemma)
            if cur is None:
                found[lemma] = {'lemma': lemma, 'score': score, 'parts': parts, 'entries': hs}
                return
            # one headword read two ways (참 the noun and 참 the adverb): keep every sense
            if score > cur['score']:
                cur.update(score=score, parts=parts)
            merged = cur['entries'] + [h for h in hs if h not in cur['entries']]
            order = self.e[lemma]
            cur['entries'] = sorted(merged, key=lambda h: next(i for i, x in enumerate(order) if x is h))

        if w in self.sp:
            noun, part = self.sp[w]
            add(noun, 100, [noun] + ([part] if part else []), NOUNISH)
        # verbs / adjectives, with an auxiliary chain such as 써 + 봤지만
        for lemma, k, lab, cls in self._pred(j):
            # 음 makes a noun of the verb (참 = 차 + ㅁ, 품에 = 풀 + ㅁ에): a real noun goes first
            add(lemma, k * 2 + (-5 if lab.startswith('음') else 2 if lab else 0), [lemma] + ([lab] if lab else []), PRED)
        for k in range(1, len(j)):
            for lemma, cls in self.b.get(j[:k], ()):
                tail = None
                if cls == 'a':
                    tail = j[k:]
                elif cls == 'c':
                    for link in ('고', '게', '지'):
                        if j[k:].startswith(jamo(link)):
                            tail = j[k + len(jamo(link)):]
                            break
                if not tail:
                    continue
                for aux, k2, lab, _ in self._pred(tail, aux_only=True):
                    if aux == lemma:
                        continue
                    add(lemma, k * 2 + k2 - 1, [lemma, aux] + ([lab] if lab else []), PRED)
        # nouns with particles or the copula, and other words
        for k in range(1, len(j) + 1):
            if not self._syllable_end(j, k):
                continue
            head, rest = compose(j[:k]), j[k:]
            if head not in self.e:
                continue
            if rest in self.r['n']:
                lab = self.r['n'][rest]
                add(head, k * 2 + (1 if rest else 0), [head] + ([lab] if lab else []), NOUNISH)
            if rest in self.r['k']:
                add(head, k * 2 - 1, [head, self.r['k'][rest]], NOUNISH)
            vowel_end = '\u1161' <= j[k - 1] <= '\u1175'
            if vowel_end and rest in self.r['kv']:
                add(head, k * 2 - 2, [head, self.r['kv'][rest]], NOUNISH)
            if rest in self.r['o']:
                add(head, k * 2, [head] + ([self.r['o'][rest]] if rest else []), OTHER)

        if not found:
            self._compound(j, add)

        def rank(c):
            best = min(c['entries'], key=lambda h: (h[1] or 9, POS_RANK.get(h[0], 6)))
            return (-c['score'], len(c['parts']), best[1] or 9, POS_RANK.get(best[0], 6), c['lemma'] not in self.prefer)
        out = sorted(found.values(), key=rank)
        # a word that gives way to a commoner one of the same form goes right after it
        for low, high in self.yields.items():
            if low in found and high in found:
                a, b = out.index(found[low]), out.index(found[high])
                if a < b:
                    out.insert(b, out.pop(a))
        return out

    def _compound(self, j, add):
        """A compound noun the dictionary lacks, read as two nouns, maybe with particles:
        가죽바지 = 가죽 + 바지, 입꼬린 = 입 + 꼬리 + ㄴ."""
        for k in range(len(j), 0, -1):
            if not self._syllable_end(j, k):
                continue
            lab = self.r['n'].get(j[k:])
            head = compose(j[:k])
            if lab is None or len(head) < 3 or head in self.e:
                continue
            for i in range(len(head) - 2, 0, -1):
                a, b = head[:i], head[i:]
                ma = [h for h in self.e.get(a, []) if h[0] == 'n']
                mb = [h for h in self.e.get(b, []) if h[0] == 'n']
                if ma and mb:
                    self.e[head] = [['n', 0, [ma[0][2][0] + ' + ' + mb[0][2][0]]]]
                    add(head, 0, [a, b] + ([lab] if lab else []), NOUNISH)
                    del self.e[head]
                    return


EN_STOP = set('the a an to of and or be is are was were it i you he she we they my your me him her us them in on at for with as by'.split())


def stem(t):
    """Crude English stem so 'lifted' meets 'lift' and 'coming' meets 'come'."""
    if t in ('goes', 'going', 'gone', 'went'):
        return 'go'  # too short for the rules below
    for suf, rep in (('ies', 'y'), ('ing', ''), ('ed', ''), ('es', ''), ('s', '')):
        if t.endswith(suf) and len(t) - len(suf) >= (2 if suf == 'ies' else 3) and not (suf == 's' and t.endswith('ss')):
            t = t[:len(t) - len(suf)] + rep
            if rep == '' and suf in ('ing', 'ed') and len(t) >= 3 and t[-1] == t[-2] and t[-1] not in 'aeiouls':
                t = t[:-1]
            break
    return t[:-1] if len(t) > 3 and t.endswith('e') else t


EN_TOKEN = re.compile(r"[a-z']+")


# the small word of a phrasal verb: "hopes up" is not "roll up"
EN_PARTICLES = {'up', 'down', 'out', 'off', 'away', 'back', 'over'}


def hitter(translation):
    words = {stem(t) for t in EN_TOKEN.findall((translation or '').lower()) if t not in EN_STOP}

    def hits(m):
        if len(EN_TOKEN.findall(m.lower())) > 4:
            return False  # a long definition, not a gloss: its words match by chance
        ts = [t for t in EN_TOKEN.findall(m.lower()) if t not in EN_STOP]
        ts = [t for t in ts if t not in EN_PARTICLES] or ts
        return any(stem(t) in words for t in ts)
    return hits


def josa(noun, role):
    """The particle a pair is written with: 기대를, 잠이, 맘에 (role as in collocations.py)."""
    c = ord(noun[-1]) - 0xAC00
    b = 0 <= c < 11172 and c % 28 != 0
    if role == 's':
        return '이' if b else '가'
    if role == 'e':
        return '에'
    return '을' if b else '를'


def pair_text(noun, role, verb):
    return f'{noun}{josa(noun, role)} {verb}'


def in_context(cands, ctx, translation):
    """Put the reading the word before calls for first, unless a longer verb fits better (들어올리다),
    and mark the sense the pair uses. The senses keep their order: the card marks, never moves."""
    for i, c in enumerate(cands):
        if c['lemma'] not in ctx:
            continue
        r = ctx[c['lemma']]
        if r['role'] == 'b' and cands[0]['lemma'] in ('것', '거'):
            continue
        if any(len(x['lemma']) > len(c['lemma']) and x['score'] > c['score'] for x in cands):
            continue
        if not r['m']:  # an idiom that names no sense of its verb
            return [c] + cands[:i] + cands[i + 1:]
        hs = list(c['entries'])
        hi = next((k for k, h in enumerate(hs) if r['m'] in h[2]), None)
        if hi is None:
            hi = next((k for k, h in enumerate(hs) if h[0] == 'v'), 0)
            # a sense the card leaves out (정이 들다 'grow fond'): on this line only, at the end,
            # which the card shows in the fourth place
            if r['m'] and not r['show'] and hs:
                hs[hi] = [hs[hi][0], hs[hi][1], hs[hi][2] + [r['m']]]
        line = hs[hi][2].index(r['m']) if hs and r['m'] in hs[hi][2] else None
        h = hs.pop(hi)
        c = dict(c, entries=[h] + hs, matched=line is not None, line=line)
        return [c] + cands[:i] + cands[i + 1:]
    return cands


def pick(cands, translation):
    """Move the candidate that the line's English translation uses to the top, its sense group
    first, and mark the meaning it uses (line: its index; the meanings keep their order)."""
    if not translation:
        return cands
    hits = hitter(translation)
    out = []
    for i, c in enumerate(cands):
        best = None
        for hi, h in enumerate(c['entries']):
            for mi, m in enumerate(h[2]):
                if hits(m):
                    best = (hi, mi)
                    break
            if best:
                break
        # 걸 = 것 + 을, 내 = 나 + 의: fixed readings a chance match does not move
        out.append((0 if best or c['score'] > 50 else 1, i, c, best))
    out.sort(key=lambda x: (x[0], x[1]))
    res = []
    for _, _, c, best in out:
        c = dict(c)
        if best:
            hi, mi = best
            hs = list(c['entries'])
            h = hs.pop(hi)
            c['entries'] = [h] + hs
            c['matched'] = True
            c['line'] = mi
        res.append(c)
    return res


def show(c, n=2):
    hs = '; '.join(f"{h[0]} {'/'.join(('*' + m + '*') if k == 0 and i == c.get('line') else m for i, m in enumerate(h[2][:6]))}"
                   for k, h in enumerate(c['entries'][:n]))
    return f"{' + '.join(c['parts'])}  [{hs}]" + ('  ✓' if c.get('matched') else '')


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    kd = KoDict(sys.argv[1])
    args = sys.argv[2:]
    rows = []
    for a in args:
        if a.startswith('@'):
            for line in open(a[1:], encoding='utf-8'):
                line = line.rstrip('\n')
                if line and not line.startswith('#'):
                    w, _, t = line.partition('\t')
                    rows.append((w, t))
        else:
            rows.append((a, ''))
    for w, t in rows:
        cands = pick(kd.analyze(w), t)
        print(f'{w}' + (f'   ({t})' if t else ''))
        if not cands:
            print('   (없음)')
        for c in cands[:3]:
            print('   ' + show(c))
