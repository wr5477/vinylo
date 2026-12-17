"""Sort the Korean lyric words the dictionary still misses into rough kinds (a guess, for the report).

    python missing_kinds.py <ko_missing.tsv> <ko_en.json.gz> <out.tsv>
"""
import collections, os, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ko_analyze import KoDict

miss, dct, out = sys.argv[1:4]
sys.stdout.reconfigure(encoding='utf-8')
kd = KoDict(dct)
SOUND = set('라나다오우워아야뚜빠따타짜삐붐슝랄리루두디빰빵쿵짠딴땃뿅뽀롱룰릴헤호후하히예에으음흠어이와왜얍쨘콩쿵딩동둥칙폭팡펑뿜쾅')


def kind(w):
    syl = list(w)
    if (len(syl) >= 2 and len(set(syl)) <= max(1, len(syl) // 2)) or all(s in SOUND for s in syl):
        return '의성어·감탄사'
    for i in range(1, len(w)):
        if kd.analyze(w[:i]) and kd.analyze(w[i:]):
            return '띄어쓰기 붙음'
    for i in range(len(w) - 1, 0, -1):
        if kd.analyze(w[:i]):
            return '활용형·조사 (표에 없는 꼴)'
    return '고유명사·빈 단어'


kinds, rows = collections.Counter(), []
for line in open(miss, encoding='utf-8'):
    w, c = line.rstrip('\n').split('\t')[:2]
    k = kind(w)
    kinds[k] += int(c)
    rows.append(f'{w}\t{c}\t{k}')
open(out, 'w', encoding='utf-8').write('\n'.join(rows) + '\n')
for k, c in kinds.most_common():
    print(f'{k}\t{c}')
