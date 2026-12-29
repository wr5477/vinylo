"""Builds the English -> Japanese word cards: app/assets/dict/en_ja.json.gz (CC BY-SA 4.0). See README.md.

  python3 tools/dict/en_ja/build_en_ja_dict.py <folder with the unpacked npm package en-ja/>

The English side (words, their forms, phrases, levels) is that of en_ko.json.gz and en_levels.json.gz; this file
only holds the Japanese meanings, as en_es.json.gz does the Spanish ones:
  m: word -> [meaning, ..., who wrote them]; the last is 2: AI for this app, left out: the package
     (EJDict; it does not mark the few common words whose meanings or order are AI's). A form (held) is left out when it means what its base (hold) does.
  f: the Korean names of forms (과거형) -> Japanese
"""
import gzip
import json
import re
import sys
from collections import Counter
from pathlib import Path

HERE = Path(__file__).parent
sys.path.insert(0, str(HERE))
from check import problems, read  # noqa: E402
from ejdict import meanings as ejdict_meanings  # noqa: E402

DICT = HERE.parents[2] / 'app/assets/dict'

# Forms whose card shows the base word's meanings (the same as in en_es/build_en_es_dict.py).
SAME = {'복수형', '-ing형', '과거·과거분사', '3인칭 단수형', '과거형', '과거분사', '소유격', '비교급', '최상급', '명사 소유격', '명사의 소유격',
        '복수형/3인칭 단수형', '단수 소유격', '반복', '늘인 꼴', '구어 (-ing)', '철자 오류', '오타', '철자오류', '고유명사 소유격',
        '3인칭 단수형·복수형', '3인칭 단수형 / 복수형', '과거'}
# What a form is called, by what its Korean name holds: the first that fits, more than one for a mixed name.
FORMS = [('1인칭', '一人称'), ('2인칭', '二人称'), ('3인칭', '三人称単数'), ('과거분사', '過去分詞'), ('과거', '過去形'),
         ('소유대명사', '所有代名詞'), ('소유격', '所有格'), ('비교급', '比較級'), ('최상급', '最上級'),
         ('부사', '副詞'), ('형용사', '形容詞'), ('부정형', '否定形'), ('조동사', '助動詞'), ('복수', '複数形'),
         ('ing', '-ing形'), ('-ed', '-ed形'), ('-er', '-er形'), ('-ly', '-ly形の副詞'), ('you', 'you付き'),
         ('반복', '繰り返し'), ('늘인', '伸ばした形'), ('축약', '短縮形'), ('줄임', '短縮形'), ('생략', '短縮形'),
         ('약어', '略語'), ('방언', '方言'), ('비속어', '卑語'), ('속어', 'スラング'), ('슬랭', 'スラング'), ('구어', '口語'),
         ('비격식', '口語'), ('비표준', '非標準'), ('고어', '古語'), ('시적', '詩語'), ('강조', '強調'), ('애칭', '愛称'),
         ('오타', 'つづりの誤り'), ('오기', 'つづりの誤り'), ('철자 오류', 'つづりの誤り'), ('철자오류', 'つづりの誤り'),
         ('맞춤법', 'つづりの誤り'), ('철자', '別のつづり'), ('스펠링', '別のつづり'), ('변이', '異形'), ('변형', '異形'),
         ('고유명사', '固有名詞'), ('명사', '名詞'), ('단수', '単数形'), ('관용구', '慣用句'), ('기타', '異形'), ('kind', '異形')]
VERBAL = ('과거', '-ing', '3인칭', 'ing형')
KINDS = {'apellido': '姓', 'nombre': '名前', 'lugar': '地名'}  # as en_es/wiktionary.tsv names them


# adverbs and nouns that end like a verb
NOT_VERBS = re.compile(r'しく$|らく$|^(さる|まる|ひる|よる|よく|もう|とう|早く|速く|遅く|近く|遠く|全く|深く|強く|高く|多く|軽く|すごく|ひどく|うまく|ようやく|とにかく|同じく|ぼく|りす|本当)$')


def form_name(ko):
    out, left = [], ko
    for key, ja in FORMS:
        if key in left:
            left = left.replace(key, '')
            if key in ('1인칭', '2인칭', '3인칭'):
                left = left.replace('단수', '')
            if ja not in out:
                out.append(ja)
    out.sort(key=lambda x: x != '過去形')  # held: 過去形・過去分詞
    return '・'.join(out[:3]) or '異形'


def is_verb(m):
    """愛する, 走る; not 愛 or 悲しい."""
    first = re.split('、', re.sub(r'（[^）]*）', '', m))[0].strip()
    return bool(re.search(r'[うくぐすつぬぶむる]$', first)) and not NOT_VERBS.search(first)


def main(src):
    app = json.load(gzip.open(DICT / 'en_ko.json.gz'))
    raw = {}
    for p in sorted((Path(src) / 'en-ja/package').glob('dict-*.json')):
        raw.update(json.loads(p.read_text(encoding='utf-8')))
    kinds = {}
    for line in (HERE.parent / 'en_es/wiktionary.tsv').read_text(encoding='utf-8').splitlines():
        w, _, ks, _ = line.split('\t')
        kinds[w] = [KINDS[k] for k in ks.split(',') if k in KINDS]
    names = {}
    for w, ms in read(HERE / 'names.txt').items():
        # crispin: クリスピン（名前）; what already says what it is, or is a word, stays
        if len(ms) == 1 and '（' not in ms[0] and re.fullmatch(r'[ァ-ヺー・＝]+', ms[0]):
            if ks := kinds.get(w):
                ms = [f'{ms[0]}（{"・".join(ks[:2])}）']
        names[w] = ms
    ai = {**names, **read(HERE / 'written_rare.txt'), **read(HERE / 'written_common.txt'), **read(HERE / 'reviewed.txt'), **read(HERE / 'fixes.txt')}
    for w, ms in ai.items():
        assert w in app, w
        bad = [p for p in problems(w, ms) if not p.startswith('grammar')]
        if bad:
            print('look at', w, ms, bad)

    def base_of(w):
        b = app[w].get('b')
        return b if b in app and b != w else None

    def source(w):
        """[meanings], who wrote them."""
        if w in ai:
            return ai[w], 2
        if w in raw:
            ms = ejdict_meanings(raw[w])
            if ms:
                return ms, 0
        return None, 0

    out, count, missing = {}, Counter(), []

    def meanings(w, depth=0):
        """What the card of [w] shows once the app has read the file."""
        if w in out:
            return out[w][0]
        b = base_of(w)
        return meanings(b, depth + 1) if b and depth < 4 else None

    # words first, then the forms, which may need nothing of their own
    for w, v in app.items():
        if base_of(w) is None or v.get('f') not in SAME or w in ai:
            ms, who = source(w)
            if ms:
                out[w] = (ms, who)
    for w, v in app.items():
        if w in out:
            continue
        b = base_of(w)
        ms = meanings(b) if b else None
        if ms is None:
            ms2, who = source(w)
            if ms2:
                out[w] = (ms2, who)
            elif v.get('m') or (b and app[b].get('m')):
                missing.append(w)
            continue
        # dances in "she dances": 踊る first, though the base card may begin with the noun
        verb = v.get('p') == '동사' and any(x in (v.get('f') or '') for x in VERBAL)
        noun = v.get('p') == '명사' and '복수' in (v.get('f') or '') and '3인칭' not in v['f']
        if verb and not is_verb(ms[0]) or noun and is_verb(ms[0]):
            ms2 = sorted(ms, key=lambda m: is_verb(m) != verb)
            if ms2 != ms:
                out[w] = (ms2, out[b][1] if b in out else 0)
        if w not in out and b not in out:  # a form of a form: the app looks one base up
            out[w] = (ms, 0)
    forms = {f: form_name(f) for f in sorted({v['f'] for v in app.values() if v.get('f')})}
    data = {'v': 1, 'm': {w: [*ms, who] if who else ms for w, (ms, who) in out.items()}, 'f': forms}
    gz = gzip.compress(json.dumps(data, ensure_ascii=False, separators=(',', ':')).encode(), 9, mtime=0)
    (DICT / 'en_ja.json.gz').write_bytes(gz)
    ko = [w for w in app if app[w].get('m') or (base_of(w) and app[base_of(w)].get('m'))]
    ok = [w for w in ko if meanings(w)]
    print(f'en_ja {len(gz) / 1024:.0f} KB; the Korean card opens {len(ko)} words, the Japanese one {len(ok)} of them')
    print(f'words {len([w for w in ok if " " not in w])}, phrases {len([w for w in ok if " " in w])}; own meanings {len(out)}')
    print('who wrote them (2 AI for this app, 0 EJDict):', Counter(x[1] for x in out.values()))
    print('missing', len(missing), missing[:40])


if __name__ == '__main__':
    main(sys.argv[1])
