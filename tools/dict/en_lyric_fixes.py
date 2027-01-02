"""Hand additions to the English -> Korean dictionary from wrong quiz questions (Jun 1/2 2027):
expressions it lacked and a meaning a word was missing. The Spanish and Japanese
cards get the same expressions, as every Korean card has one. Run it again after the dictionary is built anew.

    python tools/dict/en_lyric_fixes.py
"""
import gzip, json, os

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DICT = os.path.join(ROOT, 'app', 'assets', 'dict')

IDIOMS = {
    'courtesy of': ['~ 덕분에', '~ 제공'],
    'fold up': ['접다', '굴복하다', '무너지다'],
}
OTHER = {
    'es': {'courtesy of': ['gracias a', 'cortesía de'], 'fold up': ['doblar, plegar', 'rendirse', 'derrumbarse']},
    'ja': {'courtesy of': ['〜のおかげで', '〜の提供で'], 'fold up': ['折りたたむ', '屈する', '崩れる']},
}
KIND = 2  # the number that ends an idiom's list, as give up has
# word -> meanings added after its own
MEANINGS = {
    'subs': ['서브레딧'],
}


def read(name):
    return json.load(gzip.open(os.path.join(DICT, name), 'rt', encoding='utf-8'))


def write(name, d):
    with gzip.GzipFile(os.path.join(DICT, name), 'wb', mtime=0) as g:
        g.write(json.dumps(d, ensure_ascii=False, separators=(',', ':')).encode('utf-8'))


def main():
    d = read('en_ko.json.gz')
    for k, m in IDIOMS.items():
        d.setdefault(k, {'p': '숙어', 'm': m})
    for k, add in MEANINGS.items():
        d[k]['m'] += [m for m in add if m not in d[k]['m']]
    write('en_ko.json.gz', d)
    for language, idioms in OTHER.items():
        d = read(f'en_{language}.json.gz')
        for k, m in idioms.items():
            d['m'].setdefault(k, [*m, KIND])
        write(f'en_{language}.json.gz', d)


if __name__ == '__main__':
    main()
