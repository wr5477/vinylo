"""Verbs and adjectives decided by the word before them.

걸어 is both 걷다 (walk) and 걸다 (hang, call, bet): the form alone cannot tell, 기대 or 길을 before it can.
Each row is (lemma, role, nouns, meanings[, shown]). The role is the particles the noun may carry:
  m  object with its particle     b  bare, and not before 것 (말 걸어, but 하지 말 걸)
  o  object:  기대, 기대를, 기댈, 기대도     s  subject:  힘, 힘이, 힘은     e  place:  맘에, 맘엔
The row's sense is the first of its meanings the verb's card has (sense_order.json names them); the
card marks that sense, not moves it, and one the card leaves out goes on that line's card only, in
the fourth place. A row marked True is an idiom (숙어 짝): the words do not tell its meaning, and
tapping either word opens the idiom's own card (기대를 걸다: put hope in), not the word's. These rows
come first; the lyric pairs of ko_pairs.py follow.
build_ko_dict.py writes them into ko_en.json.gz ("co"); the nouns come from counting the words
before such forms in 4,139 songs (2026-12-18).
"""
import sys

ROWS = [
    ('걸다', 'o', '기대 희망', ['put hope in', 'expect'], True),
    ('걸다', 'o', '전화 통화 콜', ['call', 'phone']),
    ('걸다', 'o', '말씀 장난', ['talk to', 'initiate'], True),
    ('걸다', 'm', '말', ['talk to', 'initiate'], True),
    ('걸다', 'b', '말', ['talk to', 'initiate'], True),
    ('걸다', 'o', '시비 싸움 딴지 태클', ['pick a fight', 'provoke', 'initiate']),
    ('걸다', 'o', '주문 마법 최면 저주 마술', ['cast a spell', 'cast']),
    ('걸다', 'o', '목숨 인생 전부 모든것 모든걸 운명 이름 명예 자존심 내기 돈 청춘 미래 승부 사활 생명 전재산 맘 마음',
     ['risk', 'bet', 'stake']),
    ('걸다', 'o', '시동 발동', ['start', 'set in motion']),
    ('걸다', 'o', '브레이크 제동', ['put on', 'stop']),
    ('걸다', 'o', '목걸이 사진 그림 작품 액자 옷 간판 깃발 커튼 귀걸이 체인 메달', ['hang', 'wear']),
    ('걸다', 'o', '손가락 새끼손가락', ['promise', 'hook', 'hang'], True),
    ('걸다', 'o', '문 빗장 자물쇠', ['lock', 'fasten']),
    ('걸다', 'o', '조건', ['specify', 'lay down']),
    ('걸다', 'o', '소송', ['file a suit', 'sue']),
    ('들다', 's', '힘', ['be difficult', 'be hard'], True),
    ('들다', 'e', '맘 마음', ['like', 'be to one\'s liking'], True),
    ('들다', 's', '잠', ['fall asleep', 'sleep'], True),
    ('들다', 'e', '잠', ['fall asleep', 'sleep'], True),
    ('들다', 's', '생각 느낌 기분 예감 의심 의문', ['occur to one', 'come to mind'], True),
    ('들다', 's', '나이 철', ['grow old', 'get old'], True),
    ('들다', 's', '정', ['grow fond'], True),
    ('들다', 's', '멍', ['get bruised']),
    ('들다', 's', '물', ['be dyed', 'be colored'], True),
    ('들다', 's', '병', ['fall ill']),
    ('들다', 's', '햇살 햇빛 햇볕 볕 빛', ['come in', 'shine in']),
    ('들다', 'o', '예', ['give an example'], True),
    ('들다', 'o', '고개 머리 얼굴 눈 손 두손 양손 팔 잔 술잔 발끝 뒤꿈치', ['raise', 'lift', 'hold up']),
    ('들다', 'o', '폰 핸드폰 휴대폰 전화기 수화기 마이크 펜 칼 총 짐 가방 깃발 우산 무기 카메라 책 컵', ['hold', 'pick up', 'carry']),
    ('물다', 'o', '담배 입술 손톱', ['hold in the mouth', 'bite']),
    ('물다', 'e', '입', ['hold in the mouth', 'bite']),
    ('물다', 'o', '꽉', ['bite', 'clench']),
    ('사다', 'o', '옷 꽃 선물 집 차 술 밥 신발 가방 반지 표 티켓 커피 앨범', ['buy', 'purchase']),
    ('끌다', 'o', '시선 관심 발걸음', ['attract attention', 'draw', 'attract'], True),
    ('빌다', 'o', '소원 행복 용서 행운 안녕', ['wish', 'pray', 'beg']),
]
# verbs that share forms (걸어 = 걷다 or 걸다): a lyric pair counted under one of them is often a
# misread of the other (말을 걸어 read as 걷다), so where a row here names one, the other's pair leaves
SAME_FORM = {'걸다': '걷다', '걷다': '걸다', '들다': '듣다', '듣다': '들다', '물다': '묻다', '묻다': '물다',
             '사다': '살다', '살다': '사다', '불다': '붇다', '붇다': '불다'}
# words that may stand between the two: 전화를 다시 걸어
SKIP = '다시 한번 한 번 또 안 못 다 좀 꼭 늘 그냥 더 이제 막 계속 자꾸 먼저 매일 내게 네게 나에게 너에게 너에 나한테 너한테 네게로 모두'.split()
_MARKED = ['을', '를', 'ㄹ', '은', '는', '도', '만', '까지', '들을']
ROLES = {
    'o': [''] + _MARKED,
    'm': _MARKED,
    'b': [''],
    's': ['', '은', '는', 'ㄴ', '도', '만', '이', '가'],
    'e': ['에', '에도', '에만', '에는', '엔', '속에'],
}


def table(jamo, entries=None, pairs=()):
    """(noun -> [[role, lemma, meaning, pair English, shown], ...], role -> [particles as jamo]).

    A row names the sense by its meaning on the card: the first of the row's meanings the verb's
    entry has. The rows here come first; then the lyric pairs of ko_pairs.py ([noun, role, verb,
    sense id, English, shown, count]), whose meaning is the sense's own."""
    entries = entries or {}

    def on_card(lemma, ms):
        have = {m.lower(): m for h in entries.get(lemma, []) for m in h[2]}
        for m in ms:
            if m.lower() in have:
                return have[m.lower()]
        if entries:
            print(f'collocations: no sense of {lemma} reads {ms}', file=sys.stderr)
        return ms[0]

    co = {}
    for row in ROWS:
        lemma, role, nouns, ms = row[:4]
        show = row[4] if len(row) > 4 else False
        m = on_card(lemma, ms)
        for n in nouns.split():
            co.setdefault(n, []).append([role, lemma, m, '' if m == ms[0] else ms[0], show])
    order = {}
    for noun, role, verb, x, en, show, count in pairs:
        order.setdefault(noun, []).append((count, role, verb, x, en, show))
    for noun, rows in order.items():
        for count, role, verb, x, en, show in sorted(rows, key=lambda r: -r[0]):
            if any(r[1] in (verb, SAME_FORM.get(verb)) for r in co.get(noun, ())):
                continue  # a row here says it already, or names the verb it is mistaken for
            m = sense_meaning(entries, verb, x)
            if m:
                co.setdefault(noun, []).append([{'t': 's', 'b': 'o'}.get(role, role), verb, m, en, show])
    return co, {r: [jamo(p) for p in ps] for r, ps in ROLES.items()}


SENSE_IDS = {}  # verb -> {sense id: meaning}, filled by build_ko_dict.py from sense_order.json


def sense_meaning(entries, verb, x):
    return SENSE_IDS.get(verb, {}).get(x)
