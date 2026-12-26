"""Builds the English -> Spanish word cards: app/assets/dict/en_es.json.gz (CC BY-SA 4.0). See README.md.

  python3 tools/dict/en_es/build_en_es_dict.py <folder with the unpacked npm package en-es/>

The English side (words, their forms, phrases, levels) is that of en_ko.json.gz and en_levels.json.gz; this file
only holds the Spanish meanings, so it grows with them and no English is shipped twice:
  m: word -> [meaning, ..., who wrote them]; the last is 2: AI for this app, 1: AI in the source package, left out:
     Wiktionary, or a name as it is written. A form (held) is left out when it means what its base (hold) does.
  f: the Korean names of forms (과거형) -> Spanish
"""
import gzip
import json
import re
import sys
from collections import Counter
from pathlib import Path

HERE = Path(__file__).parent
sys.path.insert(0, str(HERE))
from check import problems, read  # noqa: E402

DICT = HERE.parents[2] / 'app/assets/dict'

# Forms whose card shows the base word's meanings.
SAME = {'복수형', '-ing형', '과거·과거분사', '3인칭 단수형', '과거형', '과거분사', '소유격', '비교급', '최상급', '명사 소유격', '명사의 소유격',
        '복수형/3인칭 단수형', '단수 소유격', '반복', '늘인 꼴', '구어 (-ing)', '철자 오류', '오타', '철자오류', '고유명사 소유격',
        '3인칭 단수형·복수형', '3인칭 단수형 / 복수형', '과거'}
# What a form is called, by what its Korean name holds: the first that fits, more than one for a mixed name.
FORMS = [('1인칭', 'primera persona'), ('2인칭', 'segunda persona'), ('3인칭', '3.ª persona del singular'), ('과거분사', 'participio'), ('과거', 'pasado'),
         ('소유대명사', 'pronombre posesivo'), ('소유격', 'posesivo'), ('비교급', 'comparativo'), ('최상급', 'superlativo'),
         ('부사', 'adverbio'), ('형용사', 'adjetivo'), ('부정형', 'negativo'), ('조동사', 'verbo auxiliar'), ('복수', 'plural'),
         ('ing', 'forma en -ing'), ('-ed', 'forma en -ed'), ('-er', 'forma en -er'), ('-ly', 'adverbio en -ly'), ('you', 'con "you"'),
         ('반복', 'repetición'), ('늘인', 'forma alargada'), ('축약', 'contracción'), ('줄임', 'forma corta'), ('생략', 'forma corta'),
         ('약어', 'abreviatura'), ('방언', 'dialecto'), ('비속어', 'vulgar'), ('속어', 'jerga'), ('슬랭', 'jerga'), ('구어', 'coloquial'),
         ('비격식', 'coloquial'), ('비표준', 'no estándar'), ('고어', 'antiguo'), ('시적', 'poético'), ('강조', 'énfasis'), ('애칭', 'apodo'),
         ('오타', 'error de escritura'), ('오기', 'error de escritura'), ('철자 오류', 'error de escritura'), ('철자오류', 'error de escritura'),
         ('맞춤법', 'error de escritura'), ('철자', 'otra ortografía'), ('스펠링', 'otra ortografía'), ('변이', 'variante'), ('변형', 'variante'),
         ('고유명사', 'nombre propio'), ('명사', 'sustantivo'), ('단수', 'singular'), ('관용구', 'expresión'), ('기타', 'variante'), ('kind', 'variante')]
VERBAL = ('과거', '-ing', '3인칭', 'ing형')
INFINITIVE = re.compile(r'^(?:no |hacer |ser |estar )?[a-záéíóúüñ]*(?:ar|er|ir|ír)(?:se|le|les|lo|la|me)?\b')
NOT_VERBS = {'mujer', 'lugar', 'mar', 'bar', 'par', 'hogar', 'ayer', 'alquiler', 'taller', 'azar', 'collar', 'dólar', 'militar', 'popular', 'familiar',
             'particular', 'similar', 'regular', 'singular', 'solar', 'lunar', 'celular', 'escolar', 'peor', 'placer', 'cáncer', 'líder', 'polar', 'dispar',
             'pulgar', 'pilar', 'manjar', 'auxiliar', 'titular', 'muscular', 'nuclear', 'altar', 'póster', 'suéter', 'carácter', 'éter', 'pionner', 'antier'}


def form_name(ko):
    out, left = [], ko
    for key, es in FORMS:
        if key in left:
            left = left.replace(key, '').replace('단수', '') if key in ('1인칭', '2인칭', '3인칭') else left.replace(key, '')
            if es not in out:
                out.append(es)
    return ' · '.join(out[:3]) or 'variante'


def is_verb(m):
    first = re.split(r'[\s,(]', m)[0]
    return bool(INFINITIVE.match(m)) and first not in NOT_VERBS


def tidy(m):
    """A Wiktionary meaning as a card shows it, or None when it is a note and not a meaning."""
    if re.search(r'participio|pasado simple|[Pp]retérito|[Pp]lural de|[Tt]ercera persona|gerundio|[Cc]ontracción|[Aa]breviatura de|[Ss]iglas de|'
                 r'forma de|[Vv]ariante de|<|\{|\[|\bgrafía|verbo \(to\)|Úsase|utiliza', m):
        return None
    m = re.sub(r'^\((?:to|a|an|the)\) ', '', re.sub(r'\s+', ' ', m)).strip(' .;:')
    m = m.replace(' / ', ', ').replace('ordenador', 'computadora')
    parts = [x.strip() for x in m.split(',')]
    if '(' not in m and len(parts) > 3:
        m = ', '.join(parts[:3])
    # a definition, not a translation
    if not m or len(m) > 48 or problems('', [m]):
        return None
    return m


def main(src):
    app = json.load(gzip.open(DICT / 'en_ko.json.gz'))
    raw, capital = {}, {}
    for p in sorted((Path(src) / 'en-es/package').glob('*.json')):
        if p.name.startswith('dict-'):
            raw.update(json.loads(p.read_text(encoding='utf-8')))
        elif p.name.startswith('capital'):
            for w, x in json.loads(p.read_text(encoding='utf-8')).items():
                capital.setdefault(w.lower(), (w, x))
    wikt = {}
    for line in (HERE / 'wiktionary.tsv').read_text(encoding='utf-8').splitlines():
        w, written, kinds, ms = line.split('\t')
        wikt[w] = (written, [k for k in kinds.split(',') if k], [m for m in ms.split(' | ') if m])
    ai = {**read(HERE / 'written_rare.txt'), **read(HERE / 'written_common.txt'), **read(HERE / 'fixes.txt')}
    for w, ms in ai.items():
        assert w in app, w
        assert not problems(w, ms), (w, ms)

    def base_of(w):
        b = app[w].get('b')
        return b if b in app and b != w else None

    def source(w):
        """[meanings], who wrote them; from the sources in order."""
        if w in ai:
            return ai[w], 2
        pos = app[w].get('p')
        got = raw.get(w) or (capital[w][1] if w in capital else None)
        if got:
            want = {'명사': 'noun', '동사': 'verb', '형용사': 'adjective', '부사': 'adverb'}.get(pos)
            senses = sorted(got[0], key=lambda s: s[0] != want) if want else got[0]
            ms = list(dict.fromkeys(m for m in (tidy(s[1]) for s in senses) if m))
            if pos != '고유명사':
                ms = [m[0].lower() + m[1:] if m[1:2].islower() and w not in capital else m for m in ms]
            elif got[1] in (0, 2):
                # "localidad de Inglaterra": a description, where the card wants the name
                ms = [m for m in ms if m[0].isupper() and not re.search(r'^(Apellido|Nombre|Localidad|Ciudad|Que)', m)][:1]
            seen, out = set(), []
            for m in ms:  # "ajustable, regulable" and then "ajustable" again
                words = {x.strip() for x in m.split(',')}
                if not words <= seen:
                    out.append(m)
                seen |= words
            if out:
                return out[:3], 1 if got[1] == 3 else 0
        written, kinds, ms = wikt.get(w, ('', [], []))
        ms = [m for m in (tidy(m) for m in ms) if m]
        if pos not in ('고유명사', '약어'):
            return (ms[:3], 0) if ms else (None, 0)
        ko = ' '.join(app[w].get('m') or [])
        kinds = kinds or [k for k, r in (('apellido', '성씨|성$'), ('nombre', '이름|애칭')) if re.search(r, ko)]
        name = written or (w.upper() if pos == '약어' else re.sub(r"(^|[\s-])(\w)", lambda m: m[1] + m[2].upper(), w))
        if ms and 'lugar' in kinds:
            name = ms[0]
        elif ms and ms[0] != name:
            return [f'{ms[0]}' + (f' ({kinds[0]})' if kinds else '')], 0
        kind = ', '.join(kinds[:2]) or ('siglas' if pos == '약어' or name.isupper() else 'nombre propio')
        return [f'{name} ({kind})'], 0

    out, count, missing = {}, Counter(), []

    def meanings(w, depth=0):
        """What the card of [w] shows once the app has read the file."""
        if w in out:
            return out[w][0]
        b = base_of(w)
        return meanings(b, depth + 1) if b and depth < 4 else None

    # words first, then the forms, which may need nothing of their own
    for w, v in app.items():
        if base_of(w) is None or v.get('f') not in SAME or w in ai:
            ms, who = source(w)
            if ms:
                out[w] = (ms, who)
    for w, v in app.items():
        if w in out:
            continue
        b = base_of(w)
        ms = meanings(b) if b else None
        if ms is None:
            ms2, who = source(w)
            if ms2:
                out[w] = (ms2, who)
            elif v.get('m') or (b and app[b].get('m')):
                missing.append(w)
            continue
        # dances in "she dances": bailar first, though the base card begins with the noun
        verb = v.get('p') == '동사' and any(x in (v.get('f') or '') for x in VERBAL)
        noun = v.get('p') == '명사' and '복수' in (v.get('f') or '') and '3인칭' not in v['f']
        if verb and not is_verb(ms[0]) or noun and is_verb(ms[0]):
            ms2 = sorted(ms, key=lambda m: is_verb(m) != verb)
            if ms2 != ms:
                out[w] = (ms2, out[b][1] if b in out else 0)
        elif depth_missing(app, w):
            out[w] = (ms, 0)
    for w, v in app.items():
        if meanings(w) and (v.get('m') or w in out):
            count[' ' in w, out[w][1] if w in out else 'base'] += 1
    forms = {f: form_name(f) for f in sorted({v['f'] for v in app.values() if v.get('f')})}
    data = {'v': 1, 'm': {w: [*ms, who] if who else ms for w, (ms, who) in out.items()}, 'f': forms}
    gz = gzip.compress(json.dumps(data, ensure_ascii=False, separators=(',', ':')).encode(), 9, mtime=0)
    (DICT / 'en_es.json.gz').write_bytes(gz)
    ko = [w for w in app if app[w].get('m') or (base_of(w) and app[base_of(w)].get('m'))]
    ok = [w for w in ko if meanings(w)]
    print(f'en_es {len(gz) / 1024:.0f} KB; the Korean card opens {len(ko)} words, the Spanish one {len(ok)} of them')
    print(f'words {len([w for w in ok if " " not in w])}, phrases {len([w for w in ok if " " in w])}; own meanings {len(out)}')
    print('who wrote them (2 AI for this app, 1 AI in the package, 0 Wiktionary or a name):', Counter(x[1] for x in out.values()))
    print('missing', len(missing), missing[:40])
    Path('/tmp/w/missing.txt').write_text('\n'.join(missing))


def depth_missing(app, w):
    """The app looks one base up: a form of a form needs the meanings on itself."""
    b = app[w].get('b')
    return b in app and not app[b].get('m') and bool(app[b].get('b'))


if __name__ == '__main__':
    main(sys.argv[1])
