"""Find Wiktionary's multi-word entries (give up, by the way) in English lyrics, the way the app
does (lib/core/dictionary.dart, EnPhrases): words matched by base form (gave -> give), one or two
short words such as it / you / me allowed between them, the longer phrase winning where two meet.

  python -I en_phrases.py count <wikt_phrases.json.gz> <en_ko.json.gz> <lyrics dir> <counts.json>
      writes [[phrase, songs, times, pos], ...], most sung first. Only counts leave the lyrics.
  python -I en_phrases.py judge <counts.json> <wikt_phrases.json.gz> <key file>[,...] <out.json> [top]
      Gemini keeps the real idioms and phrasal verbs of the `top` most sung (default 1500) and writes
      their Korean meanings from Wiktionary's glosses: {phrase: {keep, literal, ko, songs}}.
  python -I en_phrases.py export <en_ko.json.gz> <lines.txt> <out.json>
      the phrases the matcher finds in each test line with the app's dictionary, for the app's test
      (app/test/fixtures_en_phrases_expected.json): [{line, phrases: [[phrase, [word places]]]}].
The matcher here is the reference for the app's; keep the two in step.
"""
import collections
import glob
import gzip
import json
import re
import sys

# words that may stand inside a phrase: give it up, let me go, pick you up
GAP = {'it', 'you', 'me', 'him', 'her', 'them', 'us', 'this', 'that', 'em', "'em", 'yourself', 'myself',
       'himself', 'herself', 'ourselves', 'themselves', 'one', 'everything', 'something', 'nothing',
       'all', 'ya', 'u', 'y\'all', 'somebody', 'someone', 'anybody', 'anyone', 'everybody'}
MAX_GAP = 2
POSSESSIVE = {'my', 'your', 'his', 'her', 'our', 'their', 'its', 'ya'}
REFLEXIVE = {'myself', 'yourself', 'himself', 'herself', 'ourselves', 'themselves', 'itself', 'yourselves'}
# Wiktionary placeholders: a possessive, a reflexive, or a short object
PLACE = {"one's": POSSESSIVE, 'oneself': REFLEXIVE, "someone's": POSSESSIVE}
SLOT = {'someone', 'something', 'somebody', 'sb', 'sth'}
# words before which a clause may be said to open: oh see you
OPENING = {'oh', 'well', 'and', 'but', 'so', 'yeah', 'okay', 'ok', 'no', 'hey', 'now', 'baby'}
KEEP_POS = {'verb', 'phrase', 'prep_phrase', 'adv', 'adj', 'intj', 'prep', 'conj', 'det', 'pron', 'noun'}
def token(w):
    """A word of the line as phrases are matched (EnDict.token in the app)."""
    return re.sub(r"[^a-z']", '', w.lower().replace('’', "'")).strip("'")


def tokens(line):
    """The line split at spaces, as the app counts its words."""
    return [token(w) for w in line.split()]


def phrase_words(p):
    """The words a phrase is matched by, or None: a placeholder at either end is left off
    (for someone = for, alone), so is one's at the end (get one's). One inside is the short words
    any phrase may hold: let someone go = let go, which matches let me go."""
    ws = p.split()
    ws = [w for i, w in enumerate(ws) if not (w in SLOT and 0 < i < len(ws) - 1)]
    while ws and (ws[-1] in SLOT or ws[-1] in PLACE):
        ws = ws[:-1]
    if len(ws) < 2 or ws[0] in SLOT or ws[0] in PLACE:
        return None
    return ws


class Matcher:
    """Phrases indexed by their first word's base form."""

    def __init__(self, phrases, en, not_before=None, inside=None, rules=None):
        self.en = en
        self.rules = rules or {}  # phrase -> its dictionary entry, whose a, v, n and c say where it is none (en_idioms/rules.tsv)
        self.not_before = not_before or {}  # phrase -> words that may not follow it (look up | at)
        self.inside = inside or {}  # phrase -> words of which one has to stand inside it (do me wrong)
        self.by_first = collections.defaultdict(list)
        for p in phrases:
            ws = phrase_words(p)
            if ws:
                self.by_first[ws[0]].append(ws)
        for v in self.by_first.values():
            v.sort(key=len, reverse=True)

    def base(self, t):
        e = self.en.get(t) or (self.en.get(t + 'g') if len(t) > 4 and t.endswith('in') else None)  # foldin'
        return (e.get('b') or t) if e else t

    def _word_ok(self, want, tok, base):  # noqa: D102
        if want in PLACE:
            return tok in PLACE[want]
        return tok == want or base == want

    def _ruled_out(self, e, toks, idx, ends):
        i, at = idx[0], idx[-1]
        before = toks[i - 1] if i else ''
        c = e.get('c', '')
        return ('a' in e and before not in e['a'] or before in e.get('v', ()) or any(toks[j] in e.get('n', ()) for j in idx)
                or 's' in c and before and before not in OPENING and not ends[i - 1]
                or 'e' in c and at + 1 < len(toks) and not ends[at])

    def match_at(self, toks, bases, i, ends):
        """The longest phrase starting at toks[i]: (phrase, [token indexes]) or None."""
        best = None
        cands = self.by_first.get(bases[i], [])
        if toks[i] != bases[i] and toks[i] in self.by_first:
            cands = sorted(cands + self.by_first[toks[i]], key=len, reverse=True)
        for ws in cands:
            if best and len(ws) <= len(best[0].split()):
                break
            at, idx, ok = i, [i], True
            for want in ws[1:]:
                j, found = at + 1, None
                while j < len(toks) and j <= at + 1 + MAX_GAP:
                    if self._word_ok(want, toks[j], bases[j]):
                        found = j
                        break
                    if toks[j] not in GAP:
                        break
                    j += 1
                if found is None:
                    ok = False
                    break
                idx.append(found)
                at = found
            if not ok:
                continue
            need = self.inside.get(' '.join(ws))
            if need and not any(t in need for t in toks[i:at]):
                continue
            nb = self.not_before.get(' '.join(ws))
            if nb and at + 1 < len(toks) and not ends[at] and toks[at + 1] in nb:
                continue  # read literally: look up | at the sky
            if self._ruled_out(self.rules.get(' '.join(ws), {}), toks, idx, ends):
                continue
            best = (' '.join(ws), idx)
        return best

    def find(self, toks, words=None):
        """Non-overlapping phrases in a line, longer first: [(phrase, [indexes])]. [words] as written tell where a clause ends."""
        ends = [bool(re.search(r'[,.!?;:)]["”’]*$', w)) for w in words] if words else [False] * len(toks)
        bases = [self.base(t) for t in toks]
        cands = []
        for i in range(len(toks)):
            if not toks[i]:
                continue
            m = self.match_at(toks, bases, i, ends)
            if m:
                cands.append(m)
        cands.sort(key=lambda m: (-len(m[1]), m[1][0]))
        used, out = set(), []
        for p, idx in cands:
            if not used & set(range(idx[0], idx[-1] + 1)):
                used |= set(range(idx[0], idx[-1] + 1))
                out.append((p, idx))
        return sorted(out, key=lambda m: m[1][0])


def count(wikt, en_path, lyr, out):
    w = json.load(gzip.open(wikt, 'rt', encoding='utf-8'))
    en = json.load(gzip.open(en_path, 'rt', encoding='utf-8'))
    phrases = {}
    for p, recs in w['phrases'].items():
        pos = [r['pos'] for r in recs if r['pos'] in KEEP_POS]
        if not pos:
            continue
        # a noun phrase counts only when Wiktionary calls it idiomatic (not "ice cream")
        if set(pos) == {'noun'} and not any('idiomatic' in t for r in recs for _, t in r['senses']):
            continue
        if phrase_words(p):
            phrases.setdefault(' '.join(phrase_words(p)), pos[0])
    m = Matcher(phrases, en)
    songs, times = collections.Counter(), collections.Counter()
    for path in sorted(glob.glob(f'{lyr}/en.jsonl') + glob.glob(f'{lyr}/en_*.jsonl')):
        for raw in open(path, encoding='utf-8'):
            seen = set()
            for line in json.loads(raw)['lyrics'].splitlines():
                for p, _ in m.find(tokens(line)):
                    p = ' '.join(phrase_words(p))
                    times[p] += 1
                    seen.add(p)
            songs.update(seen)
    rows = [[p, songs[p], times[p], phrases[p]] for p in sorted(songs, key=lambda p: (-songs[p], -times[p]))]
    json.dump(rows, open(out, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    print(f'{len(phrases)} phrases, {len(rows)} sung')


JUDGE = '''You pick idioms for an English-Korean pocket dictionary in a lyrics app for Korean learners of English.
A learner taps one word of a lyric line. When that word belongs to a phrase listed here, the app shows the phrase's card instead of the word's.
For each input phrase (with its Wiktionary glosses and how many songs use it) decide:
"keep": true only if the phrase means something its words alone do not tell a learner: a phrasal verb (give up, wake up, hold on, let go, figure out, break up), an idiom (fall in love, break someone's heart, by the way, at all, kind of, used to, no way, so what), or a fixed expression a learner would look up as a unit.
  false for word sequences that mean just their words (i know, to the, for you, the same, all night, my friend, in the club, every day, look at, talk to, wait for, think about, a lot) and for pronoun + verb pairs. false for vulgar slang.
"literal": how often lyrics use the same words with their plain, non-idiom meaning: "rare", "sometimes" or "often" (look up at the sky is literal; come on is rarely literal).
"ko": if keep, 1 to 4 short Korean meanings of the phrase, the commonest sense in song lyrics first, as a learner's dictionary writes them (포기하다, 그만두다). Base them on the Wiktionary glosses; do not add senses the glosses lack. No sentences, no brackets. [] if not keep.
Respond only with JSON: {"phrase": {"keep": true, "literal": "rare", "ko": [""]}, ...} with every input phrase as a key.'''


def judge(counts, wikt, keys, out, top='1500'):
    sys.path.insert(0, __import__('os').path.dirname(__import__('os').path.abspath(__file__)))
    from gemini import Gemini
    rows = json.load(open(counts, encoding='utf-8'))[:int(top)]
    w = json.load(gzip.open(wikt, 'rt', encoding='utf-8'))['phrases']
    glosses = collections.defaultdict(list)
    for p, recs in w.items():
        ws = phrase_words(p)
        if ws:
            for r in recs:
                glosses[' '.join(ws)].append((p, r['pos'], r['senses'][:4]))
    g = Gemini(keys, out + '.cache.jsonl')
    parts = [rows[i:i + 25] for i in range(0, len(rows), 25)]
    count_done = [0]

    def run(part):
        lines = []
        for p, songs, times, pos in part:
            gl = '; '.join(f"[{orig}, {ps}] " + ' | '.join(x[0] + (f" ({','.join(x[1])})" if x[1] else '') for x in ss)
                           for orig, ps, ss in glosses[p][:3])
            lines.append(f'{p}\t{songs} songs\t{gl[:700]}')

        def check(ans):
            if not isinstance(ans, dict):
                return 'not a JSON object'
            miss = [p for p, *_ in part if p not in ans]
            if miss:
                return f'missing {miss[:5]}'
            for p, *_ in part:
                a = ans[p]
                if not isinstance(a, dict):
                    return f'bad entry for {p}'
                if a.get('literal') not in ('rare', 'sometimes', 'often'):
                    a['literal'] = 'sometimes'
                ko = [k.strip() for k in a.get('ko') or [] if isinstance(k, str) and re.search('[가-힣]', k) and len(k) <= 30][:4]
                a['ko'] = ko
                if a.get('keep') and not ko:
                    return f'no Korean meaning for {p}'
            return None
        ans = g.ask(JUDGE, '\n'.join(lines), check)
        count_done[0] += len(part)
        print(f'{count_done[0]}/{len(rows)}  asked {g.asked}' + ('' if ans else '  gave up'), file=sys.stderr, flush=True)
        return ans

    done = {}
    for part, ans in zip(parts, g.map(run, parts)):
        if ans is None:
            continue
        for p, songs, times, pos in part:
            a = ans[p]
            done[p] = {'keep': bool(a.get('keep')), 'literal': a['literal'], 'ko': a['ko'], 'songs': songs, 'pos': pos}
    json.dump(done, open(out, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    print(f'{sum(1 for v in done.values() if v["keep"])} kept of {len(done)}')


def export(en_path, lines_path, out):
    en = json.load(gzip.open(en_path, 'rt', encoding='utf-8'))
    phrases = [k for k in en if ' ' in k]
    m = Matcher(phrases, en, {k: set(en[k].get('x', [])) for k in phrases}, {k: set(en[k]['g']) for k in phrases if 'g' in en[k]}, en)
    rows = []
    for line in open(lines_path, encoding='utf-8'):
        line = line.strip()
        if line and not line.startswith('#'):
            rows.append({'line': line, 'phrases': [[p, idx] for p, idx in m.find(tokens(line), line.split())]})
    json.dump(rows, open(out, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    print(f'{len(rows)} lines, {sum(len(r["phrases"]) for r in rows)} phrases')


if __name__ == '__main__':
    if sys.argv[1] == 'count':
        count(*sys.argv[2:6])
    elif sys.argv[1] == 'judge':
        judge(*sys.argv[2:7])
    elif sys.argv[1] == 'export':
        export(*sys.argv[2:5])
