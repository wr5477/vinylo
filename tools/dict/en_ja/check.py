"""Checks AI-written Japanese meanings: python3 check.py <input.txt> <output.txt> [--some]. Prints OK or what is wrong."""
import re
import sys

JA = re.compile(r'[ぁ-ゖァ-ヺ一-鿿々〆]')


def problems(word, meanings):
    out = []
    if not 1 <= len(meanings) <= 3:
        out.append(f'{len(meanings)} meanings')
    if len(set(meanings)) < len(meanings):
        out.append('the same meaning twice')
    for m in meanings:
        if not m or m != m.strip() or len(m) > 32:
            out.append(f'empty or too long: {m!r}')
            continue
        if re.search(r'[^ぁ-ゖァ-ヺー一-鿿々〆〇（）、・〜！？A-Za-zÀ-ÿ0-9０-９Ａ-Ｚａ-ｚ .&+\-/\'’%°α-ωΑ-Ω：＝～「」…―℃]', m):
            out.append(f'odd letters: {m!r}')
        if not JA.search(m) and not re.search(r'[A-Z0-9]', m):
            out.append(f'no Japanese: {m!r}')
        try:
            m.replace('〜', '').encode('cp932')
        except UnicodeEncodeError as e:
            if not re.search('[À-ÿ]', m):
                out.append(f'not a Japanese character: {m[e.start:e.end] if e.start < len(m) else m!r} in {m!r}')
        if m.count('（') != m.count('）') or m.startswith('、') or m.endswith('、') or '、、' in m:
            out.append(f'brackets or commas: {m!r}')
        plain = re.sub(r'（[^）]*）', '', m)
        if re.search(r'(過去形|過去分詞|複数形|現在分詞|三人称|短縮形|縮約形|の略)', m):
            out.append(f'grammar, not a meaning: {m!r}')
        if re.match(r'^〜?[をにがはの](?=[一-鿿])', plain) and not re.match(r'^〜[にがはのを]', plain) or re.match(r'^〜を(?!使|通|求|越|除|含|過)[一-鿿]{1,2}[うくぐすつぬぶむる]$', plain):
            out.append(f'a particle in front: {m!r}')
        if re.search(r'(ます|ました)$', plain) and not re.search(r'(ございます|おめでとうございます|申し上げます|いただきます|願います|ざいました|励ます|騙す|覚ます|冷ます|済ます|ごまます|増ます|悩ます|澄ます|騙ます|だます|なりすます|ごまかします|しています|お願いします|します)$', plain):
            out.append(f'not the dictionary form: {m!r}')
    return out


def read(path):
    out = {}
    for n, line in enumerate(open(path, encoding='utf-8'), 1):
        line = line.rstrip('\n')
        if not line.strip() or line[0] == '#':
            continue
        if ' = ' not in line:
            raise SystemExit(f'line {n} has no " = ": {line}')
        w, ms = line.split(' = ', 1)
        if w in out:
            print(f'line {n}: {w!r} twice')
        out[w] = [m.strip() for m in ms.split('|')]
    return out


if __name__ == '__main__':
    want = [l.split(' ¦ ')[0] for l in open(sys.argv[1], encoding='utf-8').read().splitlines() if l.strip()]
    got = read(sys.argv[2])
    some = '--some' in sys.argv  # a review holds only the changed lines
    asked = set(want)
    bad = [f'missing: {w}' for w in want if w not in got and not some] + [f'not asked: {w}' for w in got if w not in asked]
    bad += [f'{w}: {p}' for w, ms in got.items() for p in problems(w, ms)]
    print('\n'.join(bad[:60]) if bad else 'OK', *([f'({len(bad)} problems)'] if bad else []))
