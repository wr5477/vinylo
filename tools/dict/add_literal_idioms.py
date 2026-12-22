"""Adds the Korean idioms that keep their form (그래 봤자, 낮이나 밤이나) to the app's dictionary.

The dictionary review found 71 idioms the app could never show: it finds an idiom as a noun and
the verb after it (기대를 걸다), and these are not built that way. Those with meanings in
tools/dict/review/levels/ko_idioms_levels.tsv go into assets/dict/ko_en.json.gz under "ki" (their
meanings) and "kl" (the list of them); KoDict finds a "kl" idiom when the line has its text as
written, spaces aside, the last 다 of a verb free to change (그저 그렇다: "그저 그렇던").

The list is apply_stats.json's ko_idioms_unreachable. Run it again after the dictionary is built
anew (tools/dict/ko/build), which does not know these.

    python tools/dict/add_literal_idioms.py
"""
import csv, gzip, json, os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
REVIEW = os.path.join(ROOT, 'tools', 'dict', 'review')
ASSET = os.path.join(ROOT, 'app', 'assets', 'dict', 'ko_en.json.gz')


def main():
    unreachable = json.load(open(os.path.join(REVIEW, 'report', 'apply_stats.json'), encoding='utf-8'))['ko_idioms_unreachable']
    with open(os.path.join(REVIEW, 'levels', 'ko_idioms_levels.tsv'), encoding='utf-8') as f:
        meanings = {r['idiom']: r['meanings'] for r in csv.DictReader(f, delimiter='\t')}
    d = json.load(gzip.open(ASSET, 'rt', encoding='utf-8'))
    literal = []
    for idiom in unreachable:
        m = [x.strip() for x in meanings.get(idiom, '').split('/') if x.strip()]
        if not m or '[' in idiom or '(' in idiom:
            continue
        d['ki'][idiom] = m
        literal.append(idiom)
    d['kl'] = sorted(literal)
    with gzip.GzipFile(ASSET, 'wb', mtime=0) as g:
        g.write(json.dumps(d, ensure_ascii=False, separators=(',', ':')).encode('utf-8'))
    print(len(literal), 'idioms found as written; left out (no meanings):', ', '.join(i for i in unreachable if i not in literal))


if __name__ == '__main__':
    main()
