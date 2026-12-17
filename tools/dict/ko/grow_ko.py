"""Pick everyday 우리말샘 words to grow the Korean card dictionary, the most used first.

    python grow_ko.py <ko_en.json.gz> <urimal_index.json.gz> <ko_full.txt> <target headwords> <out.tsv>

Candidates: 우리말샘 single words the dictionary lacks and does not already read as other words,
standard senses outside special fields (no 의학, 화학 ... label). How much each is used comes from OpenSubtitles word forms (ko_full.txt,
"form count"): a form counts for a noun it starts with when particles follow (콩떡을 -> 콩떡), and for
a verb or adjective whose stem it starts with (씰룩거렸어 -> 씰룩거리다). Writes lemma, pos, uses,
English (when 우리말샘 has it) and the Korean definition, until the dictionary would reach <target>.
"""
import collections, gzip, json, os, re, sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from hangul import jamo, compose
from ko_analyze import KoDict

dct, um_path, subs, target, out = sys.argv[1:6]
sys.stdout.reconfigure(encoding='utf-8')
kd = KoDict(dct)
um = json.load(gzip.open(um_path, 'rt', encoding='utf-8'))
cand = {}
for w, hs in um.items():
    if w in kd.e or len(w) < 2:
        continue
    hs = [h for h in hs if not h[3]]
    if not hs:
        continue
    # a word the dictionary already reads another way is not missing (내가 = 나 + 가, 거야 = 거 + 이다)
    a = kd.analyze(w) if not (hs[0][0] in ('v', 'adj') and w.endswith('다')) else kd.analyze(w[:-1] + '고')
    if a and a[0]['lemma'] != w:
        continue
    cand[w] = hs[0]
stems = {jamo(w[:-1]): w for w, h in cand.items() if h[0] in ('v', 'adj') and w.endswith('다')}
rest_n = set(kd.r['n']) | set(kd.r['k']) | set(kd.r['kv'])
used = collections.Counter()
for line in open(subs, encoding='utf-8'):
    form, _, c = line.rstrip('\n').rpartition(' ')
    if not re.fullmatch(r'[가-힣]+', form):
        continue
    c = int(c)
    for k in range(2, len(form) + 1):
        h = cand.get(form[:k])
        if h and h[0] not in ('v', 'adj') and (k == len(form) or jamo(form[k:]) in rest_n):
            used[form[:k]] += c
    jf = jamo(form)
    for j in range(2, len(jf) + 1):
        w = stems.get(jf[:j])
        if w:
            used[w] += c
room = int(target) - len(kd.e)
pick = [w for w, _ in used.most_common() if used[w] >= 3][:room]
with open(out, 'w', encoding='utf-8') as f:
    for w in pick:
        pos, en, df, _ = cand[w]
        f.write(f'{w}\t{pos}\t{used[w]}\t{"; ".join(en)}\t{df}\n')
print(f'{len(cand)} everyday candidates, {len(used)} seen in subtitles, wrote {len(pick)} (room {room}); '
      f'{sum(1 for w in pick if cand[w][1])} have English')
