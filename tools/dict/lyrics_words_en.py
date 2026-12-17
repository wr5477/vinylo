"""English words lyrics use that the card dictionary misses, filled without AI.

    python lyrics_words_en.py <en_missing.tsv> <en_ko.json.gz> <work dir> <out.json> [min count]

<en_missing.tsv> comes from lyrics_coverage.py (word, count, kind). <work dir> holds
wikt_en_index.json.gz (Wiktionary) and krdict_rev.json.gz (한국어기초사전 read backwards).
Each word is tried, in order, as
  a repeat or a stutter of a word the dictionary has   ohoh -> oh, chchcherish -> cherish
  a stretched spelling                                 yeahhh -> yeah, sooo -> so
  a spoken spelling                                    lovin -> loving, killa -> killer
  an inflection Wiktionary lists                       cowgirls -> cowgirl
  a word with Korean meanings in 한국어기초사전 or Wiktionary
and written as a card entry {"b", "f", "p", "m"} like build_card_dict.py's. Proper nouns and
words of other languages are left out. build_card_dict.py adds the file to the dictionary.
"""
import collections, gzip, json, re, sys

miss_path, dict_path, work, out_path = sys.argv[1:5]
min_count = int(sys.argv[5]) if len(sys.argv) > 5 else 2
sys.stdout.reconfigure(encoding='utf-8')
d = json.load(gzip.open(dict_path, 'rt', encoding='utf-8'))
wk = json.load(gzip.open(f'{work}/wikt_en_index.json.gz', 'rt', encoding='utf-8'))
kr = json.load(gzip.open(f'{work}/krdict_rev.json.gz', 'rt', encoding='utf-8'))
squashed = {}
for k in wk:
    if re.search(r"[ \-']", k):
        squashed.setdefault(re.sub(r"[^a-z]", '', k), k)
try:
    from wordfreq import zipf_frequency
except ImportError:
    zipf_frequency = None

INTJ_SOUND = {'p': '감탄사', 'm': ['(흥얼거리는 소리)']}
SOUNDS = {'la', 'na', 'da', 'doo', 'du', 'ba', 'pa', 'ra', 'ta', 'dum', 'di', 'bam', 'pam', 'sha', 'shoo', 'lo', 'li'}
# spoken spellings with no rule to find them: word -> dictionary word
SPOKEN = {'killa': 'killer', 'killas': 'killers', 'shawty': 'shorty', 'hunnid': 'hundred', 'hunnids': 'hundreds',
          'choppa': 'chopper', 'choppas': 'choppers', 'finna': 'fixing', 'gangsta': 'gangster', 'gangstas': 'gangsters',
          'nothin': 'nothing', 'somethin': 'something', 'nuthin': 'nothing', 'bih': 'bitch', 'lil': 'little',
          'bout': 'about', 'cuz': 'because', 'coz': 'because', 'cos': 'because', 'tho': 'though', 'thru': 'through',
          'ya': 'you', 'yah': 'yeah', 'yuh': 'yeah', 'ur': 'your', 'u': 'you', 'dat': 'that', 'dis': 'this',
          'dem': 'them', 'tha': 'the', 'thang': 'thing', 'wit': 'with', 'mo': 'more', 'luv': 'love', 'iz': 'is',
          'outta': 'out of', 'oughta': 'ought to', 'kinda': 'kind of', 'sorta': 'sort of', 'lotta': 'lot of',
          'gotcha': 'got', 'betcha': 'bet', 'dunno': 'know', 'whatcha': 'what', 'wassup': "what's up",
          'whassup': "what's up", 'sup': "what's up", 'cause': 'because', 'til': 'until', 'till': 'until',
          'em': 'them', 'ima': "i'm", 'imma': "i'm", "i'mma": "i'm", 'rari': 'ferrari', 'likey': 'like',
          'yall': "y'all", 'ya\'ll': "y'all", 'mama': 'mother', 'mamma': 'mother', 'nah': 'no', 'naw': 'no', 'yup': 'yes',
          'yep': 'yes', 'nope': 'no', 'gon': 'going', 'bae': 'baby', 'shorty': 'girl'}


# common lyric slang no dictionary here gives Korean for (meanings written by hand, short)
SLANG = {"y'all": {'p': '대명사', 'm': ['너희들', '여러분']}, 'yall': {'p': '대명사', 'm': ['너희들', '여러분']},
         'finna': {'p': '조동사', 'm': ['~하려고 하다']}, 'skrrt': {'p': '감탄사', 'm': ['끼익 (타이어 소리)']},
         'skrt': {'p': '감탄사', 'm': ['끼익 (타이어 소리)']}, 'wifey': {'p': '명사', 'm': ['아내', '여자친구']},
         'turnt': {'p': '형용사', 'm': ['신난', '흥분한', '취한']}, 'gyal': {'p': '명사', 'm': ['여자', '아가씨']},
         'mmhmm': {'p': '감탄사', 'm': ['응', '그래']}, 'mhm': {'p': '감탄사', 'm': ['응', '그래']}, 'mmhm': {'p': '감탄사', 'm': ['응', '그래']},
         'uhhuh': {'p': '감탄사', 'm': ['응', '그래']}, 'uhuh': {'p': '감탄사', 'm': ['아니', '응']}, 'uhoh': {'p': '감탄사', 'm': ['이런', '어머']},
         'ayo': {'p': '감탄사', 'm': ['야', '이봐']}, 'iykyk': {'p': '약어', 'm': ['아는 사람은 안다']},
         'brokenhearted': {'p': '형용사', 'm': ['상심한', '비탄에 잠긴']}, 'dingdong': {'p': '감탄사', 'm': ['딩동']},
         'jiggy': {'p': '형용사', 'm': ['신나는', '멋진']}, 'crunk': {'p': '형용사', 'm': ['신나는', '취한']},
         'bae': {'p': '명사', 'm': ['자기', '애인']}, 'lit': {'p': '형용사', 'm': ['신나는', '끝내주는']},
         'likey': {'p': '동사', 'm': ['좋아하다']}, 'wassup': {'p': '감탄사', 'm': ['무슨 일이야', '안녕']},
         'whassup': {'p': '감탄사', 'm': ['무슨 일이야', '안녕']}, 'nuttin': {'b': 'nothing', 'f': '구어', 'p': '대명사'},
         "nuttin'": {'b': 'nothing', 'f': '구어', 'p': '대명사'}, "wildin'": {'b': 'wild', 'f': '구어', 'p': '형용사'},
         'wildin': {'b': 'wild', 'f': '구어', 'p': '형용사'}, 'shawty': {'p': '명사', 'm': ['여자친구', '예쁜 여자']}}


def resolve(b, names=False):
    """The dictionary word whose meanings a card for b shows (one hop: held -> hold).
    Names and abbreviations only when asked: ber, arun and gu are no base of a lyric word."""
    e = d.get(b)
    if e is None or (not names and e.get('p') in ('고유명사', '약어', '기타')):
        return None
    if e.get('m'):
        return b
    nb = e.get('b')
    return nb if nb and d.get(nb, {}).get('m') else None


def link(w, base, f):
    t = resolve(base)
    if not t:
        return None
    e = {'b': t, 'f': f}
    if d[t].get('p'):
        e['p'] = d[t]['p']
    return e


def repeat(w):
    """ohoh -> oh, byebye -> bye, chchcherish -> cherish, oohwhoa -> ooh."""
    for n in range(1, len(w) // 2 + 1):
        u = w[:n]
        if len(w) % n == 0 and u * (len(w) // n) == w:
            if u in SOUNDS:
                return INTJ_SOUND
            if resolve(u):
                return link(w, u, '반복')
    for k in range(len(w) - 3, 0, -1):
        word, pre = w[k:], w[:k]
        if not resolve(word) or len(word) < 3:
            continue
        i = 0
        while i < len(pre):
            for j in range(min(len(word), len(pre) - i), 0, -1):
                if pre[i:i + j] == word[:j]:
                    i += j
                    break
            else:
                break
        if i == len(pre):
            return link(w, word, '반복')
    # a run of interjections: ohwhoaoh, ahahahuh
    parts, i = [], 0
    while i < len(w):
        for j in range(len(w), i + 1, -1):
            p = w[i:j]
            if d.get(p, {}).get('p') == '감탄사' or p in SOUNDS:
                parts.append(p)
                i = j
                break
        else:
            return None
    if len(parts) >= 2:
        if any(p in SOUNDS for p in parts):
            return INTJ_SOUND
        return link(w, next(p for p in parts if p not in SOUNDS), '반복')
    return None


def stretched(w):
    if not re.search(r'(.)\1\1', w):
        return None  # yeahhh, sooo: a letter held three times or more
    for x in (re.sub(r'(.)\1{2,}', r'\1\1', w), re.sub(r'(.)\1+', r'\1', w), re.sub(r'(.)\1{2,}', r'\1', w),
              re.sub(r'h+$', '', re.sub(r'(.)\1+', r'\1', w))):
        if x != w and resolve(x):
            return link(w, x, '늘인 꼴')
    return None


def spoken(w):
    if w in SPOKEN:
        t = SPOKEN[w]
        if resolve(t):
            return link(w, t, '구어')
    if w.endswith('in') and resolve(w + 'g'):
        return link(w, w + 'g', '구어 (-ing)')
    if w.endswith("in'") and resolve(w[:-1] + 'g'):
        return link(w, w[:-1] + 'g', '구어 (-ing)')
    for suf in ("'cha", 'tcha', 'cha', "'chu", 'chu'):  # getcha, wit'cha, what'chu: + you
        if w.endswith(suf) and len(w) > len(suf) + 1:
            for base in (w[:-len(suf)], w[:-len(suf)] + 't', w[:-len(suf)] + 'h'):
                if resolve(base):
                    return link(w, base, '구어 (+ you)')
    if w.startswith("e'ry") and resolve('every' + w[4:]):
        return link(w, 'every' + w[4:], '구어')
    if w.endswith('a') and resolve(w[:-1] + 'or'):
        return link(w, w[:-1] + 'or', '구어')  # flava
    if w.endswith('a') and resolve(w[:-1] + 'er'):
        return link(w, w[:-1] + 'er', '구어')  # killa, gangsta
    if w.endswith('as') and resolve(w[:-2] + 'ers'):
        return link(w, w[:-2] + 'ers', '구어')
    if w.endswith("'") and resolve(w[:-1]):
        return link(w, w[:-1], '구어')
    return None


FORMS = (('ies', 'y', '복수형'), ('es', '', '복수형'), ('s', '', '복수형'), ('ied', 'y', '과거·과거분사'), ('ed', '', '과거·과거분사'),
         ('ed', 'e', '과거·과거분사'), ('d', '', '과거·과거분사'), ('ing', '', '-ing형'), ('ing', 'e', '-ing형'),
         ('ier', 'y', '비교급'), ('er', '', '비교급'), ('er', 'e', '비교급'), ('iest', 'y', '최상급'), ('est', '', '최상급'), ('est', 'e', '최상급'))


def form(base, f):
    """The form's name as the base's part of speech allows; None when it cannot be one."""
    p = d.get(resolve(base) or '', {}).get('p', '')
    if f == '복수형' and p == '동사':
        return '3인칭 단수형'
    if f in ('비교급', '최상급') and p not in ('형용사', '부사'):
        return None
    if f in ('과거·과거분사', '-ing형') and p not in ('동사', ''):
        return None if p in ('명사',) and f == '과거·과거분사' else f
    return f


def inflected(w):
    tries = []
    for lem in (wk.get(w) or {}).get('lemmas', []):
        for suf, rep, f in FORMS:
            if w.endswith(suf) and (lem == w[:-len(suf)] + rep or (lem == w[:-len(suf) - 1] and w[-len(suf) - 1] == w[-len(suf) - 2])):
                tries.append((lem, f))
    for suf, rep, f in FORMS:
        if w.endswith(suf) and len(w) - len(suf) >= 3:
            b = w[:-len(suf)] + rep
            if b in wk:
                tries.append((b, f))
            if len(b) > 3 and b[-1] == b[-2]:
                tries.append((b[:-1], f))
    for b, f in tries:
        f = form(b, f) if resolve(b) else None
        if f:
            return link(w, b, f)
    return None


POS = {'noun': '명사', 'verb': '동사', 'adj': '형용사', 'adv': '부사', 'intj': '감탄사', 'pron': '대명사', 'prep': '전치사',
       'conj': '접속사', 'det': '한정사', 'num': '수사'}


def meanings(w):
    key = squashed.get(w, w)
    ms = []
    for lv, si, ko, pos in kr.get(key, []):
        if ko not in ms:
            ms.append(ko)
    for ko in (wk.get(key) or {}).get('ko', []):
        if ko not in ms:
            ms.append(ko)
    if not ms:
        return None
    e = {'m': ms[:3]}
    pos = [POS[p] for p in (wk.get(key) or {}).get('pos', []) if p in POS]
    if pos:
        e['p'] = pos[0]
    return e


def foreign(w):
    if zipf_frequency is None:
        return False
    en = zipf_frequency(w, 'en')
    return max(zipf_frequency(w, l) for l in ('es', 'pt', 'fr', 'it', 'de')) > en + 1


out, kinds, left = {}, collections.Counter(), []
for line in open(miss_path, encoding='utf-8'):
    w, c, kind = line.rstrip('\n').split('\t')
    if int(c) < min_count:
        break
    if w in SLANG:
        out[w] = SLANG[w]
        kinds['줄임말·구어체'] += int(c)
        continue
    if foreign(w) and not repeat(w):
        left.append((w, c, '외국어'))
        continue
    for name, fn in (('늘인 꼴', stretched), ('반복·더듬기', repeat), ('줄임말·구어체', spoken), ('활용형', inflected)):
        e = fn(w)
        if e:
            break
    else:
        name = '빈 단어 (사전에서 뜻 찾음)'
        e = None if kind == '고유명사' or foreign(w) else meanings(w)
    if e:
        out[w] = e
        kinds[name] += int(c)
    else:
        left.append((w, c, '고유명사' if kind == '고유명사' else '외국어' if foreign(w) else kind))
json.dump(out, open(out_path, 'w', encoding='utf-8'), ensure_ascii=False, indent=0, sort_keys=True)
print(f'{len(out)} words')
for k, c in kinds.most_common():
    print(f'  {k}: {c}')
with open(out_path.replace('.json', '_left.tsv'), 'w', encoding='utf-8') as f:
    for row in left:
        f.write('\t'.join(row) + '\n')
