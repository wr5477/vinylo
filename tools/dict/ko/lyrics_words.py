"""Pick the Korean words lyrics use that 한국어기초사전 lacks, with meanings from Wiktionary (no AI).

    python lyrics_words.py <ko_missing.tsv> <wikt_ko_index.json.gz> <ko_en.json.gz> <out.json> [min count [urimal_index.json.gz]]

<ko_missing.tsv> is lyrics_coverage.py's list of lyric words the dictionary misses (word, count).
For each, the Wiktionary headword it is made of is looked up: the word itself (케미), a noun plus
particles (빌보드에서 = 빌보드 + 에서) or the base of a verb form (쩔어 = 쩔다). Writes
{lemma: [pos, [English meanings], kind]} or {lemma: "=standard word"} for spellings of a word the
dictionary has (걍 = 그냥). build_ko_dict.py reads the file and adds the words.
Words Wiktionary lacks are looked up in 우리말샘 (urimal_index.py): its English translation, or a
'‘째까닥’의 준말' definition that leads to a word the dictionary has. Words 우리말샘 explains only in
Korean go to <out>_korean_only.tsv (a translation would need AI).
"""
import collections, gzip, json, os, re, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from hangul import jamo, compose
from ko_analyze import KoDict

miss_path, wikt_path, dict_path, out_path = sys.argv[1:5]
min_count = int(sys.argv[5]) if len(sys.argv) > 5 else 2
um = json.load(gzip.open(sys.argv[6], 'rt', encoding='utf-8')) if len(sys.argv) > 6 else {}
SEE = re.compile(r'^‘([^’]+)’(?:의|을|를)? ?(?:준말|본말|잘못|비표준어|센말|큰말|작은말|여린말|거센말|변한말|구어적|예스러운|낮잡아)')
sys.stdout.reconfigure(encoding='utf-8')
wk = json.load(gzip.open(wikt_path, 'rt', encoding='utf-8'))
kd = KoDict(dict_path)

POS = {'noun': 'n', 'name': 'n', 'verb': 'v', 'adj': 'adj', 'adv': 'adv', 'intj': 'int', 'num': 'nu',
       'pron': 'pn', 'det': 'det', 'counter': 'bn'}
FORM = re.compile(r'(?i)\b(?:form|spelling|contraction|abbreviation|short|infinitive|clipping|eye dialect|misspelling)\b.* of\b|^of ')


def usable(entries):
    """Wiktionary entries -> (pos, meanings, kind, alias target); a common word before a name (케미)."""
    for pos, gl, form_of, tags in sorted(entries, key=lambda e: e[0] == 'name'):
        p = POS.get(pos)
        if not p:
            continue
        if form_of and form_of in kd.e:
            return p, [], 'alias', form_of
        ms = [g for g in gl if not FORM.search(g) and re.search(r'[a-zA-Z]', g)]
        if not ms:
            continue
        kind = ('고유명사' if pos == 'name' else
                '신조어' if set(tags) & {'slang', 'Internet', 'neologism', 'vulgar'} else
                '의성어·감탄사' if set(tags) & {'onomatopoeic', 'mimetic'} or pos == 'intj' else
                '줄임말·구어체' if set(tags) & {'contraction', 'abbreviation', 'colloquial', 'informal', 'nonstandard'} else
                '빈 단어')
        return p, ms[:3], kind, None
    return None


def noun_rest(rest):
    return rest == '' or jamo(rest) in kd.r['n'] or jamo(rest) in kd.r['k'] or jamo(rest) in kd.r['kv']


# readings that match a lyric word only by chance (니들 is 너희들, not "needle")
SKIP = set('개리 그위 귀두 버버리 낫질 말레 롤리 빠빠 니들 방탄'.split())
def urimal(w):
    """(lemma, entry) from 우리말샘 for a word, a noun + particles or a verb form; entry may be Korean only."""
    cands = []
    for k in range(len(w), 0, -1):
        if w[:k] in um and noun_rest(w[k:]):
            cands += [(w[:k], h) for h in um[w[:k]] if w[k:] == '' or h[0] in ('n', 'bn', 'pn', 'nu')]
            if cands:
                break
    jw = jamo(w)
    for j in range(len(jw), 0, -1):
        stem = compose(jw[:j])
        if not stem or not re.fullmatch(r'[\uac00-\ud7a3]+', stem):
            continue
        lemma = stem + '다'
        if lemma in um and lemma not in kd.e:
            cands += [(lemma, h) for h in um[lemma] if h[0] in ('v', 'adj')]
            break
    for lemma, (pos, en, df) in cands:
        if lemma in kd.e:
            continue
        m = SEE.match(df)
        if m:
            t = re.sub(r'[\^\-\d ]', '', m.group(1))
            if t in kd.e:
                return lemma, (pos, [], 'alias', t)
        if en:
            return lemma, (pos, en, '빈 단어', None)
    for lemma, (pos, en, df) in cands:
        if lemma not in kd.e:
            return lemma, (pos, [], 'korean', df)
    return None


korean_only = []
out, why = {}, collections.Counter()
for line in open(miss_path, encoding='utf-8'):
    w, c = line.rstrip('\n').split('\t')[:2]
    if int(c) < min_count:
        break
    found = None
    # the word itself, or a noun + particles
    for k in range(len(w), 1, -1):
        head, rest = w[:k], w[k:]
        if head in kd.e or head in SKIP or head not in wk or not noun_rest(rest):
            continue
        u = usable(wk[head])
        if u and (rest == '' or u[0] == 'n'):
            found = (head, u)
            break
    # a verb form whose base Wiktionary has (쩔어 -> 쩔다)
    if not found and w in wk:
        for pos, gl, form_of, tags in wk[w]:
            if form_of.endswith('다') and form_of not in kd.e and form_of in wk:
                u = usable(wk[form_of])
                if u and u[0] in ('v', 'adj'):
                    found = (form_of, u)
                    break
    if not found and um:
        found = urimal(w)
        if found and found[1][2] == 'korean':
            korean_only.append((w, c, found[0], found[1][0], found[1][3]))
            continue
    if not found:
        continue
    lemma, (p, ms, kind, alias) = found
    if lemma in out:
        continue
    out[lemma] = f'={alias}' if alias else [p, ms, kind]
    why['줄임말·구어체' if alias else kind] += 1
json.dump(out, open(out_path, 'w', encoding='utf-8'), ensure_ascii=False, indent=0, sort_keys=True)
print(f'{len(out)} words: {dict(why)}')
if um:
    with open(out_path.replace('.json', '_korean_only.tsv'), 'w', encoding='utf-8') as f:
        for row in korean_only:
            f.write('\t'.join(map(str, row)) + '\n')
    print(f'{len(korean_only)} words 우리말샘 explains only in Korean')
