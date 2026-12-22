"""Hand fixes to Korean meanings that still had slashes or brackets, for words found in lyrics.

The review's report/changes_ko.tsv lists 12 such words with a lyric count (none in English).
Long English glosses ("An abbreviated word for '저를' (me).") become short ones; a slash
splits into two meanings; brackets a meaning needs (you (formal)) stay. The changes are listed
in tools/dict/review/report/lyric_meaning_fixes.tsv. Run it again after the dictionary is
built anew.

    python tools/dict/fix_lyric_meanings.py
"""
import gzip, json, os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ASSET = os.path.join(ROOT, 'app', 'assets', 'dict', 'ko_en.json.gz')
REPORT = os.path.join(ROOT, 'tools', 'dict', 'review', 'report', 'lyric_meaning_fixes.tsv')

# word -> {old meaning: new meanings}; an empty list drops the meaning (and a sense left with none)
FIXES = {
    '먹다': {'end up (badly)': ['end up badly']},
    '네': {"An abbreviated word for '너의' (your).": ['your (short for 너의)']},
    '엔': {'in/at': ['in', 'at']},
    '저런': {"An abbreviated word for '저리한' (a conjugated form of ‘저리하다' (do that))": ['like that (short for 저리한)']},
    '어쩌다가': {"An abbreviated word for '어찌하다가' (a conjugated form of '어찌하다').": []},
    '게다가': {"An abbreviated word for '거기에다가' (there).": ['there (short for 거기에다가)']},
    '그러자': {"An abbreviated word for '그리하자' (a conjugated form of '그리하다' (do so)).": ["let's do so (short for 그리하자)"]},
    '난': {"A shortened word of '나는' (I).": ['I (short for 나는)']},
    '어쨌건': {"An abbreviated word for '어찌하였건' (a conjugated form of '어찌하다').": []},
    '절': {"An abbreviated word for '저를' (me).": ['me (short for 저를)']},
    '냥': {'(archaic) A bound noun that serves as a unit for counting money.': ['nyang (old unit of money)']},
}


def main():
    d = json.load(gzip.open(ASSET, 'rt', encoding='utf-8'))
    rows = ['word\tbefore\tafter']
    for word, fixes in FIXES.items():
        senses = d['e'][word]
        for h in senses:
            out = []
            for m in h[2]:
                if m in fixes:
                    out += fixes[m]
                    rows.append(f"{word}\t{m}\t{' | '.join(fixes[m]) or '(삭제)'}")
                else:
                    out.append(m)
            h[2] = out
        d['e'][word] = [h for h in senses if h[2]]
    with gzip.GzipFile(ASSET, 'wb', mtime=0) as g:
        g.write(json.dumps(d, ensure_ascii=False, separators=(',', ':')).encode('utf-8'))
    with open(REPORT, 'w', encoding='utf-8', newline='\n') as f:
        f.write('\n'.join(rows) + '\n')
    print(len(rows) - 1, 'meanings fixed')


if __name__ == '__main__':
    main()
