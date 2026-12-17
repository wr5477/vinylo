"""How many lyric words the word-card dictionaries find, and the most frequent ones they miss.

    python lyrics_coverage.py <lyrics dir> <dict dir> <out dir>

Reads <lyrics dir>/en.jsonl and ko.jsonl (lyrics_fetch.py), the app's en_ko.json.gz / ko_en.json.gz,
and writes <out dir>/{en,ko}_counts.json (every word and how often it appears) and
{en,ko}_missing.tsv (missed words, most frequent first, with a guessed kind). Lyrics are not copied
out: only word counts. English lookup follows EnDict.key() in app/lib/core/dictionary.dart; Korean
uses ko/ko_analyze.py.
"""
import collections, glob, gzip, json, os, re, sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), 'ko'))
from ko_analyze import KoDict

lyr, dct, out = sys.argv[1:4]
os.makedirs(out, exist_ok=True)
sys.stdout.reconfigure(encoding='utf-8')

HANGUL = re.compile(r'[가-힣]')
LATIN = re.compile(r'[A-Za-z]')


def songs(lang):
    """Unique songs of one language: lyrics, de-duplicated by their opening."""
    seen, res = set(), []
    lines = [l for p in sorted(glob.glob(f'{lyr}/{lang}.jsonl') + glob.glob(f'{lyr}/{lang}_*.jsonl'))
             for l in open(p, encoding='utf-8')]
    for line in lines:
        try:
            j = json.loads(line)
        except ValueError:
            continue
        t = j.get('lyrics') or ''
        h, l = len(HANGUL.findall(t)), len(LATIN.findall(t))
        if lang == 'ko' and (h < 100 or h < 0.3 * (h + l)):
            continue
        if lang == 'en' and (l < 200 or h > 0):
            continue
        key = re.sub(r'\W+', '', t.lower())[:300]
        if key in seen:
            continue
        seen.add(key)
        res.append(t)
    return res


# ---- English: EnDict.key() --------------------------------------------------
CLITICS = ["n't", "'re", "'ll", "'ve", "'d", "'m", "'s"]


def en_key(entries, word):
    w = re.sub(r"[^a-z']", '', word.lower().replace('’', "'"))
    w = re.sub(r"^'+", '', w)
    if not w:
        return None, None
    if w in entries:
        return w, w
    if w.endswith("in'") and w[:-1] + 'g' in entries:
        return w, w[:-1] + 'g'
    bare = re.sub(r"'+$", '', w)
    if bare in entries:
        return w, bare
    for c in CLITICS:
        if w.endswith(c) and w[:-len(c)] in entries:
            return w, w[:-len(c)]
    return w, None


INTJ = re.compile(r"^(?:o+h*|a+h*|u+h+|u+m+|m+|h+m+|(?:la)+|(?:na)+|(?:da)+|(?:ya)+|ye+a*h*|ye+|a+y+e*|w(?:h)?o+a+h*|w+o+|o+o+h*|e+h+|hey+|ha(?:ha)+|he(?:he)+|sh+|ss+|bra+|skr+t*|bo+m+|uh+|huh+|ooh+|aah+|mm+|hmm+|ugh+|whoo+|wo+ah*|doo+|du+|di+|ba+|bo+|pa+|ra+|ta+|tu+|lo+|li+|le+)$")
SLANG = set('''wanna gonna gotta ya yah tryna lemme gimme cuz coz cos em imma ima finna kinda sorta outta lotta
gotcha betcha dunno ain't y'all ya'll aint ok okay nah naw yo yup yep nope mama mamma da dat dis dem tha thang
wit lil til till tho thru u ur ya'll bout 'bout 'cause cause yall shawty shorty nigga niggas niggaz bitches hoes ho
gon wassup whassup sup'''.split())


def en_kind(w, entries, caps):
    if INTJ.match(w):
        return '의성어·감탄사'
    if w in SLANG or "'" in w or (w.endswith('in') and w[:-2] + 'ing' in entries) or w.endswith('in\''):
        return '줄임말·구어체'
    for suf, rep in (('ies', 'y'), ('es', ''), ('s', ''), ('ed', ''), ('ed', 'e'), ('d', ''), ('ing', ''), ('ing', 'e'),
                     ('er', ''), ('est', ''), ('ier', 'y'), ('iest', 'y'), ('ly', ''), ('in', ''), ('in', 'e')):
        if w.endswith(suf) and len(w) - len(suf) >= 2:
            b = w[:-len(suf)] + rep
            if b in entries or (len(b) > 2 and b[-1] == b[-2] and b[:-1] in entries):
                return '활용형'
    if caps >= 0.8:
        return '고유명사'
    return '기타'


def measure_en():
    entries = json.load(gzip.open(f'{dct}/en_ko.json.gz', 'rt', encoding='utf-8'))
    counts, caps, total, hit = collections.Counter(), collections.Counter(), 0, 0
    found = {}
    ss = songs('en')
    for t in ss:
        for line in t.splitlines():
          for i, tok in enumerate(line.split()):
            w, k = en_key(entries, tok)
            if not w:
                continue
            total += 1
            counts[w] += 1
            if i and tok.lstrip('("\'')[:1].isupper():
                caps[w] += 1
            if k:
                hit += 1
                found[w] = k
    return entries, ss, counts, caps, total, hit, found


def measure_ko():
    kd = KoDict(f'{dct}/ko_en.json.gz')
    counts, total, hit = collections.Counter(), 0, 0
    ok = {}
    ss = songs('ko')
    for t in ss:
        for tok in t.split():
            w = ''.join(HANGUL.findall(tok))
            if not w:
                continue
            total += 1
            counts[w] += 1
    for w in counts:
        ok[w] = bool(kd.analyze(w))
    hit = sum(c for w, c in counts.items() if ok[w])
    return kd, ss, counts, total, hit, ok


if __name__ == '__main__':
    langs = sys.argv[4:] or ['en', 'ko']
    if 'en' in langs:
        entries, ss, counts, caps, total, hit, found = measure_en()
        miss = [(w, c) for w, c in counts.most_common() if w not in found]
        json.dump(dict(counts.most_common()), open(f'{out}/en_counts.json', 'w', encoding='utf-8'), ensure_ascii=False)
        kinds = collections.Counter()
        with open(f'{out}/en_missing.tsv', 'w', encoding='utf-8') as f:
            for w, c in miss:
                k = en_kind(w, entries, caps[w] / c)
                kinds[k] += c
                f.write(f'{w}\t{c}\t{k}\n')
        print(f'EN {len(ss)} songs, {total} words ({len(counts)} kinds): found {hit / total:.2%} of words, '
              f'{1 - len(miss) / len(counts):.2%} of kinds; missed {len(miss)} kinds')
        for k, c in kinds.most_common():
            print(f'  {k}: {c} ({c / total:.2%})')
    if 'ko' in langs:
        kd, ss, counts, total, hit, ok = measure_ko()
        miss = [(w, c) for w, c in counts.most_common() if not ok[w]]
        json.dump(dict(counts.most_common()), open(f'{out}/ko_counts.json', 'w', encoding='utf-8'), ensure_ascii=False)
        with open(f'{out}/ko_missing.tsv', 'w', encoding='utf-8') as f:
            for w, c in miss:
                f.write(f'{w}\t{c}\n')
        print(f'KO {len(ss)} songs, {total} words ({len(counts)} kinds): found {hit / total:.2%} of words, '
              f'{1 - len(miss) / len(counts):.2%} of kinds; missed {len(miss)} kinds')
