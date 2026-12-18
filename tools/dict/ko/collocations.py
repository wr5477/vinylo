"""Verbs and adjectives decided by the word before them.

걸어 is both 걷다 (walk) and 걸다 (hang, call, bet): the form alone cannot tell, 기대 or 길을 before it can.
Each row is (lemma, role, nouns, meanings). The role is the particles the noun may carry:
  m  object with its particle     b  bare, and not before 것 (말 걸어, but 하지 말 걸)
  o  object:  기대, 기대를, 기댈, 기대도     s  subject:  힘, 힘이, 힘은     e  place:  맘에, 맘엔
The first meaning the line's translation uses goes first on the card, else the first listed.
build_ko_dict.py writes the rows into ko_en.json.gz ("co"); the nouns come from counting the words
before such forms in 4,139 songs (2026-12-18).
"""
ROWS = [
    ('걸다', 'o', '기대 희망', ['put hope in', 'expect']),
    ('걸다', 'o', '전화 통화 콜', ['call', 'phone']),
    ('걸다', 'o', '말씀 장난', ['start', 'talk to']),
    ('걸다', 'm', '말', ['start', 'talk to']),
    ('걸다', 'b', '말', ['start', 'talk to']),
    ('걸다', 'o', '시비 싸움 딴지 태클', ['provoke', 'pick a fight']),
    ('걸다', 'o', '주문 마법 최면 저주 마술', ['cast', 'put under a spell']),
    ('걸다', 'o', '목숨 인생 전부 모든것 모든걸 운명 이름 명예 자존심 내기 돈 청춘 미래 승부 사활 생명 전재산 맘 마음',
     ['bet', 'risk', 'stake']),
    ('걸다', 'o', '시동 발동', ['start', 'set in motion']),
    ('걸다', 'o', '브레이크 제동', ['put on', 'stop']),
    ('걸다', 'o', '목걸이 사진 그림 작품 액자 옷 간판 깃발 커튼 귀걸이 체인 메달', ['hang', 'wear']),
    ('걸다', 'o', '손가락 새끼손가락', ['hook', 'promise']),
    ('걸다', 'o', '문 빗장 자물쇠', ['lock', 'fasten']),
    ('걸다', 'o', '조건', ['specify', 'lay down']),
    ('걸다', 'o', '소송', ['file a suit']),
    ('들다', 's', '힘', ['take (effort)', 'be hard']),
    ('들다', 'e', '맘 마음', ['be to one\'s liking', 'like']),
    ('들다', 's', '잠', ['fall asleep', 'sleep']),
    ('들다', 'e', '잠', ['fall asleep', 'sleep']),
    ('들다', 's', '생각 느낌 기분 예감 의심 의문', ['come to mind', 'feel']),
    ('들다', 's', '나이 철', ['get old', 'grow up']),
    ('들다', 's', '정', ['grow fond']),
    ('들다', 's', '멍', ['get bruised']),
    ('들다', 's', '물', ['be dyed', 'be colored']),
    ('들다', 's', '병', ['fall ill']),
    ('들다', 's', '햇살 햇빛 햇볕 볕 빛', ['come in', 'shine in']),
    ('들다', 'o', '예', ['give (an example)']),
    ('들다', 'o', '고개 머리 얼굴 눈 손 두손 양손 팔 잔 술잔 발끝 뒤꿈치', ['raise', 'lift', 'hold up']),
    ('들다', 'o', '폰 핸드폰 휴대폰 전화기 수화기 마이크 펜 칼 총 짐 가방 깃발 우산 무기 카메라 책 컵', ['hold', 'pick up', 'carry']),
    ('물다', 'o', '담배 입술 손톱', ['hold in the mouth', 'bite']),
    ('물다', 'e', '입', ['hold in the mouth', 'bite']),
    ('물다', 'o', '꽉', ['bite', 'clench']),
    ('사다', 'o', '옷 꽃 선물 집 차 술 밥 신발 가방 반지 표 티켓 커피 앨범', ['buy', 'purchase']),
    ('끌다', 'o', '시선 관심 발걸음', ['drag', 'draw', 'attract']),
    ('빌다', 'o', '소원 행복 용서 행운 안녕', ['pray', 'wish', 'beg']),
]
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


def table(jamo):
    """(noun -> [[role, lemma, [meaning, ...]], ...], role -> [particles as jamo])"""
    co = {}
    for lemma, role, nouns, meanings in ROWS:
        for n in nouns.split():
            co.setdefault(n, []).append([role, lemma, meanings])
    return co, {r: [jamo(p) for p in ps] for r, ps in ROLES.items()}
