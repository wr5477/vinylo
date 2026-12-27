"""Names Spanish verb forms in Korean (quiero -> 현재 · 나). Regular endings go on every stem a verb of
that spelling could have (quer-, quier-, quis-…); only the forms the word list knows as the verb's own
are kept, so a wrong guess never gets in. The few verbs with no pattern are written out."""
import re

TENSE = {1: '현재', 2: '과거', 3: '과거(~하곤 했다)', 4: '미래', 5: '~할 텐데', 6: '접속법', 7: '접속법 과거', 8: '명령'}
PERSON = {1: '나', 2: '너', 3: '그·당신', 4: '우리', 5: '너희', 6: '그들·여러분'}
PART, PART2, GER = 90, 91, 92

AR = {1: 'o as a amos áis an', 2: 'é aste ó amos asteis aron', 3: 'aba abas aba ábamos abais aban', 6: 'e es e emos éis en'}
ER = {1: 'o es e emos éis en', 2: 'í iste ió imos isteis ieron', 3: 'ía ías ía íamos íais ían', 6: 'a as a amos áis an'}
IR = {**ER, 1: 'o es e imos ís en'}
FUT = 'é ás á emos éis án'.split()
COND = 'ía ías ía íamos íais ían'.split()
STRONG = {'tener': 'tuv', 'estar': 'estuv', 'andar': 'anduv', 'poder': 'pud', 'poner': 'pus', 'saber': 'sup', 'caber': 'cup',
          'querer': 'quis', 'hacer': 'hic', 'venir': 'vin', 'decir': 'dij', 'traer': 'traj', 'haber': 'hub', 'ducir': 'duj'}
FUTSTEM = {'tener': 'tendr', 'poner': 'pondr', 'venir': 'vendr', 'salir': 'saldr', 'valer': 'valdr', 'poder': 'podr', 'saber': 'sabr',
           'caber': 'cabr', 'haber': 'habr', 'querer': 'querr', 'hacer': 'har', 'decir': 'dir'}
SPECIAL = {
    'ser': {1: 'soy eres es somos sois son', 2: 'fui fuiste fue fuimos fuisteis fueron', 3: 'era eras era éramos erais eran',
            6: 'sea seas sea seamos seáis sean', 7: 'fuera fueras fuera fuéramos fuerais fueran', 8: '- sé sea seamos sed sean'},
    'ir': {1: 'voy vas va vamos vais van', 2: 'fui fuiste fue fuimos fuisteis fueron', 3: 'iba ibas iba íbamos ibais iban',
           6: 'vaya vayas vaya vayamos vayáis vayan', 7: 'fuera fueras fuera fuéramos fuerais fueran', 8: '- ve vaya vamos id vayan'},
    'dar': {1: 'doy das da damos dais dan', 2: 'di diste dio dimos disteis dieron', 6: 'dé des dé demos deis den',
            7: 'diera dieras diera diéramos dierais dieran', 8: '- da dé demos dad den'},
    'ver': {1: 'veo ves ve vemos veis ven', 2: 'vi viste vio vimos visteis vieron', 3: 'veía veías veía veíamos veíais veían',
            6: 'vea veas vea veamos veáis vean', 8: '- ve vea veamos ved vean'},
    'estar': {1: 'estoy estás está estamos estáis están', 6: 'esté estés esté estemos estéis estén', 8: '- está esté estemos estad estén'},
    'haber': {1: 'he has ha hemos habéis han', 6: 'haya hayas haya hayamos hayáis hayan'},
    'saber': {1: 'sé sabes sabe sabemos sabéis saben', 6: 'sepa sepas sepa sepamos sepáis sepan'},
}
EXTRA = {'hay': ('haber', '있다 (현재)'), 'hizo': ('hacer', '과거 · 그·당신')}
ACC = str.maketrans('aeiou', 'áéíóú')


def variants(s, cls):
    """Stems the verb may use besides its own."""
    out = {s}
    for _ in range(2):
        for x in list(out):
            # the u of segu-, distingu-, delinqu- is only written: the vowel that changes is before it
            m = re.match(r'(.*)([eoiu])([^aeiouáéíóú]*[gq]u)$', x) or re.match(r'(.*)([eoiu])([^aeiouáéíóú]*)$', x)
            if m:
                a, v, b = m.groups()
                for n in {'e': ('ie', 'i'), 'o': ('ue', 'u', 'hue'), 'i': ('ie', 'í'), 'u': ('ue', 'ú')}[v]:
                    out.add(a + n + b)
            for end, new in (('c', 'qu'), ('g', 'gu'), ('z', 'c'), ('gu', 'gü')) if cls == 'ar' else \
                    (('c', 'z'), ('c', 'zc'), ('c', 'g'), ('g', 'j'), ('gu', 'g'), ('qu', 'c')):
                if x.endswith(end):
                    out.add(x[:-len(end)] + new)
            if cls != 'ar':
                out |= {x + 'g', x + 'ig', x + 'y'}
    return out


def paradigm(verb, known):
    """form -> label codes (tense * 10 + person, or a participle), for the forms in [known]."""
    v = verb.replace('ír', 'ir')
    s, cls = v[:-2], v[-2:]
    got = {}

    def put(form, code):
        if form in known and form != verb:
            got.setdefault(form, [])
            if code not in got[form]:
                got[form].append(code)

    sp = SPECIAL.get(verb, {})
    stems = variants(s, cls)
    base = {'ar': AR, 'er': ER, 'ir': IR}[cls]
    for t in (1, 2, 3, 6):
        if t in sp:
            continue
        for i, e in enumerate(base[t].split()):
            for x in stems:
                put(x + e, t * 10 + i + 1)
                if t == 2 and e in ('ió', 'ieron'):  # leyó, dijo has its own stem
                    put(x + e.replace('i', 'y', 1), t * 10 + i + 1)
                    put(x + e[1:], t * 10 + i + 1)
                if e[0] == 'i':
                    put(x + 'í' + e[1:], t * 10 + i + 1)
    for tail, st in STRONG.items():
        if v.endswith(tail) and 2 not in sp:
            x = v[:-len(tail)] + st if tail != 'ducir' else v[:-5] + 'duj'
            for i, e in enumerate('e iste o imos isteis ieron'.split()):
                put(x + e, 21 + i)
                put(x + e.replace('ie', 'e'), 21 + i)
    fut = {v}
    for tail, st in FUTSTEM.items():
        if v.endswith(tail):
            fut.add(v[:-len(tail)] + st)
    for x in fut:
        for i in range(6):
            put(x + FUT[i], 41 + i)
            put(x + COND[i], 51 + i)
    # past subjunctive: from "they" of the past (tuvieron -> tuviera, tuviese)
    for f in [f for f, c in got.items() if 26 in c] + (['dieron'] if verb == 'dar' else ['fueron'] if verb in ('ser', 'ir') else ['vieron'] if verb == 'ver' else []):
        if not f.endswith('ron'):
            continue
        b = f[:-3]
        for r in ('ra', 'se'):
            for i, e in enumerate(('', 's', '', 'mos', 'is', 'n')):
                put((b[:-1] + b[-1].translate(ACC) if i == 3 else b) + r + e, 71 + i)
    for t, forms in sp.items():
        for i, f in enumerate(forms.split()):
            put(f, t * 10 + i + 1)
    if 8 not in sp:
        for f, c in list(got.items()):
            if 13 in c:
                put(f, 82)
            if 63 in c:
                put(f, 83)
        for tail, f in {'tener': 'ten', 'venir': 'ven', 'poner': 'pon', 'salir': 'sal', 'hacer': 'haz', 'decir': 'di'}.items():
            if v.endswith(tail):
                put(v[:-len(tail)] + f, 82)
                put(v[:-len(tail)] + f.replace('en', 'én').replace('on', 'ón'), 82)
        put(s + {'ar': 'ad', 'er': 'ed', 'ir': 'id'}[cls], 85)
    # participles
    irregular = {'hecho', 'dicho', 'puesto', 'visto', 'escrito', 'roto', 'muerto', 'vuelto', 'scrito', 'scripto', 'abierto', 'cubierto', 'suelto', 'frito', 'impreso', 'resuelto'}
    parts = [s + ('ado' if cls == 'ar' else 'ido'), s + 'ído'] + [f for f in known if any(f.endswith(x) for x in irregular)]
    for p in parts:
        put(p, PART)
        for e in ('a', 'os', 'as'):
            put(p[:-1] + e, PART2)
    for x in stems:
        for e in ('ando',) if cls == 'ar' else ('iendo', 'yendo', 'endo'):
            put(x + e, GER)
    if verb == 'ir':
        put('yendo', GER)
    # vos (Argentina …): tenés, mirá. Only a form that is nothing else, so sentí stays the past
    for e, code in {'ar': (('ás', 12), ('á', 82)), 'er': (('és', 12), ('é', 82)), 'ir': (('ís', 12), ('í', 82))}[cls]:
        if s + e not in got:
            put(s + e, code)
    # accents of old spelling: fué, dió, vió
    for old, new in {'fué': 'fue', 'fuí': 'fui', 'dió': 'dio', 'vió': 'vio', 'ví': 'vi'}.items():
        if new in got and old not in got:
            for code in got[new]:
                put(old, code)
    return got


def regular(verb):
    """Every form of a regular verb, for the sung verbs the word list lacks: perrear, stalkear, janguear."""
    s, cls = verb[:-2], verb[-2:]
    base = {'ar': AR, 'er': ER, 'ir': IR}[cls]
    soft = s
    if cls == 'ar':
        for end, new in (('c', 'qu'), ('gu', 'gü'), ('g', 'gu'), ('z', 'c')):
            if s.endswith(end):
                soft = s[:-len(end)] + new
                break
    out = set()
    for t in (1, 2, 3, 6):
        out |= {(soft if e[0] in 'eé' and cls == 'ar' else s) + e for e in base[t].split()}
    out |= {verb + e for e in FUT + COND}
    they = s + ('aron' if cls == 'ar' else 'ieron')
    out |= {they[:-3] + 'ra' + e for e in ('', 's', 'n')} | {they[:-4] + they[-4].translate(ACC) + 'ramos'}
    part = s + ('ado' if cls == 'ar' else 'ido')
    out |= {part, part[:-1] + 'a', part + 's', part[:-1] + 'as', s + ('ando' if cls == 'ar' else 'iendo')}
    out |= {s + e for e in {'ar': ('ás', 'á'), 'er': ('és', 'é'), 'ir': ('ís', 'í')}[cls]}
    return out - {verb}


def label(codes):
    """[13, 82] -> 현재 · 그·당신 / 명령 · 너. At most two readings."""
    out, seen = [], {}
    for c in codes:
        if c in (PART, PART2):
            out.append('과거분사')
        elif c == GER:
            out.append('~하면서, ~하는 중')
        else:
            seen.setdefault(c // 10, []).append(PERSON[c % 10])
            if len(seen[c // 10]) == 1:
                out.append(c // 10)
    text = [x if isinstance(x, str) else f"{TENSE[x]} · {'·'.join(dict.fromkeys('·'.join(seen[x]).split('·')))}" for x in out]
    return ' / '.join(dict.fromkeys(text[:2]))
