"""Compact index of the 우리말샘 JSON download (CC BY-SA 2.0 KR): word -> [[pos, [English], definition, special field 0/1]].

    python -I urimal_index.py <우리말샘 json zip> <out.json.gz>

Single words (어휘) only, standard or 신어 senses (dialect, North Korean and archaic ones are left
out). Most senses have no English: the Korean definition is kept so that '‘째까닥’의 준말' can lead
to a word the dictionary has.
"""
import gzip, json, re, sys, zipfile

src, dst = sys.argv[1:3]
POS = {'명사': 'n', '대명사': 'pn', '수사': 'nu', '의존 명사': 'bn', '동사': 'v', '형용사': 'adj', '부사': 'adv',
       '관형사': 'det', '감탄사': 'int', '보조 동사': 'av', '보조 형용사': 'aa'}
idx, n = {}, 0
z = zipfile.ZipFile(src)
for name in z.namelist():
    for it in json.loads(z.read(name))['channel']['item']:
        wi, si = it.get('wordinfo') or {}, it.get('senseinfo') or {}
        if wi.get('word_unit') != '어휘' or si.get('type') not in ('일반어', '신어', None):
            continue
        w = re.sub(r'[\^\-\d ]', '', wi.get('word') or '')
        pos = POS.get(si.get('pos'))
        if not re.fullmatch(r'[가-힣]+', w) or not pos:
            continue
        en = [t['translation'].strip() for t in si.get('translation_info') or [] if t.get('language_type') == '영어']
        en = [re.sub(r'\s*\([^)]*\)', '', e).strip() for e in en if e.strip()]
        en = [e for e in en if e and len(e) <= 40]
        n += 1
        for h in idx.setdefault(w, []):
            if h[0] == pos:
                h[1] += [e for e in en if e not in h[1]][:3 - len(h[1])]
                break
        else:
            # 4th field: 1 when the sense belongs to a special field (의학, 화학 ...), not everyday words
            idx[w].append([pos, en[:3], (si.get('definition') or '')[:80], 1 if si.get('cat_info') else 0])
json.dump(idx, gzip.open(dst, 'wt', encoding='utf-8'), ensure_ascii=False)
print(len(idx), 'words from', n, 'senses')
