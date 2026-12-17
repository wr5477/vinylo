"""Turn ai_fill.py answers into word lists the dictionary builds read.

    python ai_merge.py en <en_ai.json> <en_ko.json.gz> <out lyrics_words_en_ai.json>
    python ai_merge.py ko <ko_ai.json> <ko_en.json.gz built without it> <krdict zip> <en_ko.json.gz> <out lyrics_words_ai.json>

English: an answer whose base the dictionary lacks keeps only its own meanings.
Korean: a new dictionary form (괜하다, 해피엔딩) is added as a word; when that still does not
explain the lyric word (words written together, such as 있는게 or 바라볼때면), the lyric word itself is
added with the phrase meaning. Output has the lyrics_words.json format {lemma: [pos, [meanings], "AI"]}.
"""
import gzip, json, os, re, subprocess, sys, tempfile

lang = sys.argv[1]
sys.stdout.reconfigure(encoding='utf-8')
here = os.path.dirname(os.path.abspath(__file__))

if lang == 'en':
    ai, dict_path, out_path = sys.argv[2:5]
    d = json.load(gzip.open(dict_path, 'rt', encoding='utf-8'))
    ans = json.load(open(ai, encoding='utf-8'))
    out = {}
    for w, e in ans.items():
        if not isinstance(e, dict) or w in d:
            continue
        m = [str(x).strip() for x in e.get('m') or [] if str(x).strip()][:3]
        b = (e.get('b') or '').strip().lower()
        entry = {}
        if b and b != w and b in d and (d[b].get('m') or d.get(d[b].get('b', ''), {}).get('m')):
            entry['b'] = b if d[b].get('m') else d[b]['b']
            if e.get('f'):
                entry['f'] = e['f']
        if e.get('p'):
            entry['p'] = e['p']
        if m:
            entry['m'] = m
        if 'm' in entry or 'b' in entry:
            out[w] = entry
    json.dump(out, open(out_path, 'w', encoding='utf-8'), ensure_ascii=False, indent=0, sort_keys=True)
    print(len(out), 'English words')
    sys.exit()

ai, dict_path, krdict, en_card, out_path = sys.argv[2:7]
sys.path.insert(0, os.path.join(here, 'ko'))
from ko_analyze import KoDict

kd = KoDict(dict_path)
ans = {w: e for w, e in json.load(open(ai, encoding='utf-8')).items() if isinstance(e, dict) and e.get('m')}
POS = {'n', 'v', 'adj', 'adv', 'int', 'pn', 'det', ''}


def clean(e):
    pos = e.get('pos') if e.get('pos') in POS else ''
    return pos, [str(x).strip() for x in e['m'] if str(x).strip()][:3]


# 1. new dictionary forms
lemmas = {}
for w, e in ans.items():
    lemma = (e.get('lemma') or '').strip()
    pos, ms = clean(e)
    # one-syllable words and one-syllable verb stems (없, 노다) are what 한국어기초사전 already has, or a mistake
    if len(lemma) < 2 or (pos in ('v', 'adj') and len(lemma) < 3):
        continue
    if (lemma and re.fullmatch(r'[가-힣]+', lemma) and lemma not in kd.e and lemma != w
            and (pos in ('v', 'adj') and lemma.endswith('다') or pos in ('n', 'adv', 'int'))):
        lemmas.setdefault(lemma, [pos, ms, 'AI'])
# 2. build with them, then add the lyric words still not explained
tmp = tempfile.mkdtemp()
first = os.path.join(tmp, 'lw_ai.json')
json.dump(lemmas, open(first, 'w', encoding='utf-8'), ensure_ascii=False)
env = dict(os.environ, LYRICS_WORDS_AI=first)
subprocess.run([sys.executable, '-I', os.path.join(here, 'ko', 'build_ko_dict.py'), krdict, os.path.join(tmp, 'ko.json.gz'), en_card],
               env=env, check=True, stdout=subprocess.DEVNULL)
kd2 = KoDict(os.path.join(tmp, 'ko.json.gz'))
# a new form must not take over a lyric word the dictionary already read (꿈이었으면 is 꿈 + 이다, not 꿈이다)
counts = json.load(open(os.path.join(os.path.dirname(os.path.abspath(ai)), '..', 'coverage', 'ko_counts.json'), encoding='utf-8'))
for w in counts:
    a = kd.analyze(w)
    if not a:
        continue
    b = kd2.analyze(w)
    if b and b[0]['lemma'] != a[0]['lemma'] and b[0]['lemma'] in lemmas:
        print('  dropped', b[0]['lemma'], '(took over', w + ')')
        del lemmas[b[0]['lemma']]
out = dict(lemmas)
surface = 0
for w, e in ans.items():
    if kd2.analyze(w):
        continue
    pos, ms = clean(e)
    out[w] = [pos if pos in ('n', 'adv', 'int') else '', ms, 'AI']
    surface += 1
json.dump(out, open(out_path, 'w', encoding='utf-8'), ensure_ascii=False, indent=0, sort_keys=True)
print(f'{len(lemmas)} new dictionary forms, {surface} lyric words added as written')
