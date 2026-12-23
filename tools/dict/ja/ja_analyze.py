"""The Japanese word splitter, as app/lib/core/japanese.dart does it: keep the two in step.

    python ja_analyze.py <ja_morph.json.gz> "明日また会えたらいいな"

A small MeCab: the cheapest path through the words of the lexicon (word costs + connection costs of
mecab-ipadic). The file is built by build_ja_morph.py, which explains its format.
"""
import base64, gzip, json, struct, sys

KATA = {c: chr(ord(c) - 0x60) for c in map(chr, range(0x30A1, 0x30F7))}


def hira(s):
    return ''.join(KATA.get(c, c) for c in s)


def kind(c):
    """The class of a character, for words the lexicon doesn't have (char.def)."""
    o = ord(c)
    if c.isspace():
        return 'space'
    if 0x3041 <= o <= 0x309F:
        return 'hira'
    if 0x30A1 <= o <= 0x30FA or 0x30FC <= o <= 0x30FF or 0xFF66 <= o <= 0xFF9F:
        return 'kata'
    if 0x3400 <= o <= 0x9FFF or 0xF900 <= o <= 0xFAFF or c in '々〇':
        return 'kanji'
    if '0' <= c <= '9' or '０' <= c <= '９':
        return 'num'
    if c.isalpha():
        return 'alpha'
    return 'sym'


class Morph:
    def __init__(self, d):
        self.ids = d['ids']          # id -> feature "動詞,自立,一段,連用形"
        self.classes = d['c']        # class -> [[ending, its reading, id, cost added], …]; the first is the base form
        self.n = len(self.ids)
        self.steps = d['t']
        self.matrix = base64.b64decode(d['m'])   # left id * n + right id -> place in steps
        self.unk = d['u']            # kind -> [[id, cost], …]
        self.words = {}
        for line in d['w'].split('\n'):
            stem, reading, rest = line.split('\t')
            nums = [int(x) for x in rest.split(' ')]
            self.words.setdefault(stem, []).extend(('' if reading == '-' else reading or stem, nums[i], nums[i + 1]) for i in range(0, len(nums), 2))
        self.longest = max(map(len, self.words))

    def conn(self, a, b):
        return self.steps[self.matrix[a * self.n + b]]

    def tokens(self, text):
        """[(surface, start, base form, reading of the surface, reading of the base, feature)]"""
        n = len(text)
        ends = [[] for _ in range(n + 1)]   # nodes (total cost, id, previous node, token)
        ends[0].append((0, 0, None, None))
        for i in range(n):
            if not ends[i]:
                continue
            if kind(text[i]) == 'space':
                ends[i + 1].extend(ends[i])
                continue
            found = []
            for k in range(0, min(self.longest, n - i) + 1):
                stem = text[i:i + k]
                for reading, cls, cost in self.words.get(stem, ()):
                    forms = self.classes[cls]
                    for end, er, fid, add in forms:
                        if k + len(end) and text.startswith(end, i + k):
                            found.append((i + k + len(end), fid, cost + add,
                                          (stem + end, i, stem + forms[0][0], reading + er, reading + forms[0][1], self.ids[fid])))
            c = kind(text[i])
            if not found or c in ('kata', 'alpha', 'num', 'sym'):
                j = i + 1
                while j < n and kind(text[j]) == c:
                    j += 1
                lens = {j} if c not in ('kanji',) else set()
                if c in ('kanji', 'hira', 'kata'):
                    lens |= {x for x in (i + 1, i + 2) if x <= j}
                for e in lens:
                    s = text[i:e]
                    for fid, cost in self.unk[c]:
                        found.append((e, fid, cost, (s, i, s, '', '', self.ids[fid])))
            for e, fid, cost, tok in found:
                best = min(ends[i], key=lambda p: p[0] + self.conn(p[1], fid))
                ends[e].append((best[0] + self.conn(best[1], fid) + cost, fid, best, tok))
        if not ends[n]:
            return []
        node = min(ends[n], key=lambda p: p[0] + self.conn(p[1], 0))
        out = []
        while node[3]:
            out.append(node[3])
            node = node[2]
        return out[::-1]


def load(path):
    return Morph(json.loads(gzip.open(path, 'rb').read()))


if __name__ == '__main__':
    m = load(sys.argv[1])
    for t in sys.argv[2:]:
        for x in m.tokens(t):
            print(x)
