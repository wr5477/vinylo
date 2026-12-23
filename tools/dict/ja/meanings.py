"""Cleans the Korean meanings of the Japanese-Korean source for a small card: short, no notes, no repeats."""
import re

POS = {'noun': 'n', 'pronoun': 'pn', 'numeral': 'nu', 'verb': 'v', 'adjective': 'adj', 'adverb': 'adv', 'determiner': 'det',
       'interjection': 'int', 'particle': 'pt', 'auxiliary': '조동사', 'conjunction': '접속사', 'prefix': '접두사', 'suffix': '접미사',
       'phrase': '표현', 'preposition': '표현'}

_note = re.compile(r'\([^()]*\)|\[[^\[\]]*\]|«[^»]*»|<[^>]*>|（[^）]*）|「[^」]*」')
_explains = re.compile(r'(나타냄|나타내는.*|쓰는 말|이르는 말|데 씀|단위|의 하나|만듦|준말|변한말|줄임말|높임말|겸양어|표현|접두사|접미사|약어|약자|축약형|들을 때|꼴|가리킴|가리키는 말)$')
# the North's spelling beside the South's: 리용 | 이용, 련락 | 연락
_north = {'리': '이', '련': '연', '력': '역', '료': '요', '류': '유', '륙': '육', '량': '양', '례': '예', '려': '여', '녀': '여', '년': '연',
          '로': '노', '론': '논', '락': '낙', '란': '난', '래': '내', '랭': '냉', '뉴': '유', '니': '이', '렬': '열', '령': '영', '룡': '용',
          '림': '임', '립': '입', '린': '인', '륜': '윤', '률': '율', '렴': '염', '렵': '엽', '련': '연', '뢰': '뇌', '루': '누', '릉': '능'}


def parts_of(text):
    for _ in range(3):
        text = _note.sub(' ', text)
    text = re.sub(r"[()\[\]'‘’\"“”「」«»<>]", '', text)
    out = []
    for p in re.split(r'[,;/·・:。]|\.(?:\s|$)', text):
        p = re.sub(r'\s+', ' ', p).strip(' .…-!')
        if not p or len(p) > 16 or _explains.search(p) or re.search(r'[ぁ-んァ-ヶ一-龯A-Za-zㄱ-ㅎㅏ-ㅣ]', p) or p in ('는', '은', '을', '를'):
            continue
        out.append(p)
    return out


def tidy(m, pos):
    m = re.sub(r'(?<=[가-힣]{2}) (하다|되다|한)$', r'\1', m)     # 유일 하다
    if pos == 'adjective':
        m = re.sub(r'한$', '하다', re.sub(r'스러운$', '스럽다', m)) if not m.startswith('~') else m
    return m


def clean(senses, most=3):
    """[pos, 'a, b', english?] senses, commonest first -> up to `most` short meanings."""
    per = [[tidy(p, s[0]) for p in parts_of(s[1])] for s in senses]
    order = [p[0] for p in per if p] + [x for p in per for x in p[1:]]
    everything = set(order)
    seen, out = set(), []
    for m in order:
        k = re.sub(r'[\s~]', '', m)
        if any(m[i] in _north and m[:i] + _north[m[i]] + m[i + 1:] in everything for i in range(len(m))):
            continue
        if not k or k in seen:
            continue
        # 청소 | 청소하다, 신중 | 신중한: once is enough
        if any(m.endswith(e) and m[:-len(e)].strip() in everything for e in ('하다', '한', '이다', '되다')) and per[0] and m != per[0][0]:
            continue
        seen.add(k)
        out.append(m)
    return out[:most]
