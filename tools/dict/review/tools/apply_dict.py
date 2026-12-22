"""Step 4: build a reviewed dictionary OUTSIDE the app repo.

    python -I -X utf8 tools/apply_dict.py

Reads (read only): the app's dictionary files (D:/dev/swe_2026-2/app/assets/dict/*.json.gz),
review results out/{ko_words,en_words,ko_idioms,en_idioms}, report/overrides.json and
levels/{ko,en}_levels_new.json. Writes D:/dev/dict_sources/work/build_reviewed/:
ko_en.json.gz, en_ko.json.gz, ko_levels.json.gz, en_levels.json.gz (same format as the app's),
plus apply_stats.json and changes_{ko,en}.tsv (before/after cards) for the report.

Korean cards: e[lemma] = [[pos, level, [meanings]], ...] grouped by part of speech, in the
reviewed order, 6 meanings at most. Korean idioms: the app finds an idiom only through a `co` row
(noun, role, verb) with show=true whose pair_text is a `ki` key, so a reviewed idiom (or a variant
the reviewer marked "같은 숙어") becomes a card only when such a row exists; the others are listed in
apply_stats.json as unreachable. English idioms: entries {p: 숙어, m, h, x}, key = the matched words.
"""
import collections, gzip, json, os, re

A = 'D:/dev/swe_2026-2/app/assets/dict'
R = 'D:/dev/dict_sources/review'
OUT = 'D:/dev/dict_sources/work/build_reviewed'
CARD = 6
os.makedirs(OUT, exist_ok=True)


def load_gz(name):
    return json.load(gzip.open(f'{A}/{name}', 'rt', encoding='utf-8'))


def save_gz(name, data):
    raw = json.dumps(data, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
    with open(f'{OUT}/{name}', 'wb') as f, gzip.GzipFile(fileobj=f, mode='wb', compresslevel=9, mtime=0) as z:
        z.write(raw)
    return len(raw)


def batches(task):
    for name in sorted(os.listdir(f'{R}/out/{task}')):
        if name.endswith('.json'):
            src = f'{R}/{task}/{name}'
            yield (json.load(open(src, encoding='utf-8')) if os.path.exists(src) else None,
                   json.load(open(f'{R}/out/{task}/{name}', encoding='utf-8')))


ov = json.load(open(f'{R}/report/overrides.json', encoding='utf-8'))
stats = collections.OrderedDict()


def josa(noun, role):  # as ko_analyze.josa in the app tools
    c = ord(noun[-1]) - 0xAC00
    b = 0 <= c < 11172 and c % 28 != 0
    if role == 's':
        return '이' if b else '가'
    if role == 'e':
        return '에'
    return '을' if b else '를'


def pair_text(noun, role, verb):
    return f'{noun}{josa(noun, role)} {verb}'


def flat_ko(groups):
    return [m for g in groups for m in g[2]]


# ───────────────────────── Korean ─────────────────────────
ko = load_gz('ko_en.json.gz')
E = ko['e']
ko_changes = []
lyr_ko = {}
c = collections.Counter()
ovk = ov.get('ko_words', {})
for src, res in batches('ko_words'):
    by = {x['lemma']: x for x in src}
    for r in res:
        lemma = r['lemma']
        b = by.get(lemma, {})
        lyr_ko[lemma] = b.get('lyric_count', 0)
        c['reviewed'] += 1
        if lemma not in E:
            c['not_in_dict'] += 1
            continue
        before = [list(g) for g in E[lemma]]
        o = ovk.get(lemma)
        if o and o['action'] == 'drop_card':
            if any(g[0] == 'pt' for g in before):
                c['drop_skipped_particle'] += 1  # the analyzer needs particles (결국엔 = 결국 + 에는)
                continue
            del E[lemma]
            c['dropped'] += 1
            ko_changes.append((lemma, lyr_ko[lemma], ' | '.join(flat_ko(before)), '(카드 없음)', 'drop'))
            continue
        senses = {s['id']: s for s in b.get('senses', [])}
        newk = {x['key']: x for x in r.get('new', [])}
        lv_now = {g[0]: g[1] for g in before}
        items = []  # (pos, gloss, level)
        for k in r.get('keep', []):
            if k in newk:
                pos, g, lv = newk[k].get('pos') or (before[0][0] if before else 'n'), newk[k].get('gloss', ''), 0
            else:
                s = senses.get(k, {})
                pos = s.get('pos') or (before[0][0] if before else 'n')
                g = r.get('gloss', {}).get(k) or s.get('en', '')
                lv = s.get('level', 0) or 0
            g = (g or '').strip()
            if not g or g.startswith('(no equivalent'):
                continue
            items.append((pos, g, lv))
        if o and o['action'] == 'set':
            where = {m.lower(): p for p, m, _ in items}
            where.update({m.lower(): g[0] for g in before for m in g[2] if m.lower() not in where})
            first = items[0][0] if items else (before[0][0] if before else 'n')
            items = [(where.get(m.lower(), first), m, 0) for m in o['card']]
            c['override_set'] += 1
        groups, seen, n = [], set(), 0
        for pos, g, lv in items:
            if g.lower() in seen or n >= CARD:
                continue
            seen.add(g.lower())
            n += 1
            grp = next((x for x in groups if x[0] == pos), None)
            if grp is None:
                grp = [pos, lv_now.get(pos, lv if isinstance(lv, int) else 0), []]
                groups.append(grp)
            grp[2].append(g)
        if not groups:
            c['empty_kept_old'] += 1
            continue
        # each part of speech keeps one meaning at least, as the app's build_ko_dict.py does: the
        # analyzer reads a word by its parts of speech (결국엔 needs the noun 결국 to take 에는)
        for g in before:
            if not any(x[0] == g[0] for x in groups):
                while sum(len(x[2]) for x in groups) >= CARD and len(groups[-1][2]) > 1:
                    groups[-1][2].pop()
                groups.append([g[0], g[1], [m for m in g[2][:1] if m.lower() not in seen] or g[2][:1]])
                c['pos_group_kept'] += 1
        E[lemma] = groups
        if flat_ko(groups) != flat_ko(before):
            c['changed'] += 1
            ko_changes.append((lemma, lyr_ko[lemma], ' | '.join(flat_ko(before)), ' | '.join(flat_ko(groups)),
                               'set' if o else ''))
stats['ko_words'] = dict(c)

# Korean idioms
ki_old = dict(ko.get('ki', {}))
M, variant, removed, held_ko = {}, {}, set(), []
for _, res in batches('ko_idioms'):
    for it in res:
        v = it.get('verdict')
        if v == '숙어' and it.get('used') == 'no' and it['idiom'] not in ki_old and (it.get('written') or '') not in ki_old:
            held_ko.append(it.get('written') or it['idiom'])  # lines use it literally: no card (as en hold)
            continue
        if v == '숙어':
            M[it.get('written') or it['idiom']] = it.get('meanings', [])[:3]
            M.setdefault(it['idiom'], it.get('meanings', [])[:3])
        elif v == '같은 숙어' and it.get('same_as'):
            variant[it['idiom']] = it['same_as']
        else:
            removed.add(it['idiom'])


def idiom_meanings(key):
    if key in M:
        return M[key]
    seen = set()
    while key in variant and key not in seen:
        seen.add(key)
        key = variant[key]
        if key in M:
            return M[key]
    return None


ki_new, reached = {}, set()
c = collections.Counter()
# reviewed idioms shaped "noun+particle verb" that no co row holds: add the row (show=true)
PART = {'을': 'o', '를': 'o', '이': 's', '가': 's', '에': 'e'}
have = {pair_text(n, row[0], row[1]) for n, rows in ko['co'].items() for row in rows}
alias = {}  # reviewed name -> the app key it is reached by
SKIP_PAIR = {'밀고 당기다', '물 베다'}  # 밀고 is the verb 밀다 here; 물 베기 is a saying, not a pair
for name in list(M) + list(variant):
    base = re.sub(r'\[.*?\]|\(.*?\)', '', name).strip()
    ws = base.split()
    if len(ws) != 2 or not re.fullmatch('[가-힣]+', ws[0] + ws[1]):
        continue
    n, verb = ws
    role = None
    if base in SKIP_PAIR:
        continue
    if n in E and any(g[0] == 'n' for g in E[n]):
        role = 'b'  # the whole word is a noun (멍에 벗다): do not split 멍 + 에
    elif n[-1] in PART and n[:-1] in E and josa(n[:-1], PART[n[-1]]) == n[-1] and any(g[0] in ('n', 'bn', 'pn') for g in E[n[:-1]]):
        n, role = n[:-1], PART[n[-1]]
    elif n in E and any(g[0] == 'n' for g in E[n]):
        role = 'b'  # only a real noun: 다시 (adverb) in 다시 보이다 would cut 기대를 ... 걸어
    if not role or verb not in E or not any(g[0] in ('v', 'adj') for g in E[verb]):
        continue
    key = pair_text(n, role, verb)
    ms = idiom_meanings(name)
    if not ms:
        continue
    if key in have:
        alias[name] = key
        continue
    if not idiom_meanings(key):
        M[key] = ms  # 잠 들다 / 간판(을) 내리다 read as 잠을 들다 / 간판을 내리다 in the app's key
    alias[name] = key
    ko['co'].setdefault(n, []).append([role, verb, ms[0], '', True])
    have.add(key)
    c['co_rows_added'] += 1
for noun, rows in ko['co'].items():
    for row in rows:
        role, verb = row[0], row[1]
        key = pair_text(noun, role, verb)
        ms = idiom_meanings(key)
        if ms:
            if not row[4]:
                c['co_rows_turned_on'] += 1
            row[4] = True
            ki_new[key] = ms
            reached.add(key)
        elif key in removed and row[4]:
            row[4] = False
            c['co_rows_turned_off'] += 1
        elif row[4] and key in ki_old and key not in removed:
            ki_new[key] = ki_old[key]  # shown now, not reviewed as anything else: keep
            c['kept_unreviewed'] += 1
for k, v in ki_old.items():  # idioms the co table does not hold (none expected): keep unless removed
    if k not in ki_new and k not in removed and k not in variant:
        ki_new[k] = idiom_meanings(k) or v
ko['ki'] = ki_new
real = [k for k in M if k in reached or any(idiom_meanings(x) == M[k] for x in reached)]
got = set(reached) | {n for n, k in alias.items() if k in reached}
got |= {variant[x] for x in got if x in variant}
unreach = sorted(k for k in set(M) - set(alias.values()) if k not in got)
c.update({'ki_before': len(ki_old), 'ki_after': len(ki_new), 'reviewed_real': len({tuple(v) for v in M.values()}),
          'unreachable': len(unreach)})
stats['ko_idioms'] = dict(c)
stats['ko_idioms_unreachable'] = unreach
stats['ko_idioms_held'] = held_ko
stats['ko_idioms_added'] = sorted(k for k in ki_new if k not in ki_old)
stats['ko_idioms_removed'] = sorted(k for k in ki_old if k not in ki_new)
ko_bytes = save_gz('ko_en.json.gz', ko)

# ───────────────────────── English ─────────────────────────
en = load_gz('en_ko.json.gz')
en_changes = []
c = collections.Counter()
ove = ov.get('en_words', {})
for src, res in batches('en_words'):
    by = {x['word']: x for x in src}
    for r in res:
        w = r['word']
        b = by.get(w, {})
        lc = b.get('lyric_count', 0)
        c['reviewed'] += 1
        e = en.get(w)
        if not isinstance(e, dict) or e.get('p') == '숙어':
            c['not_in_dict'] += 1
            continue
        before = list(e.get('m', []))
        o = ove.get(w)
        if o and o['action'] == 'drop_card':
            del en[w]
            c['dropped'] += 1
            en_changes.append((w, lc, ' | '.join(before), '(카드 없음)', 'drop'))
            continue
        mean = {s['id']: s for s in b.get('meanings', [])}
        newg = {x.get('key'): x.get('gloss', '') for x in r.get('new', [])}
        ms = []
        for k in r.get('keep', []):
            g = (r.get('gloss', {}).get(k) or newg.get(k) or mean.get(k, {}).get('ko') or '').strip()
            if g and g not in ms:
                ms.append(g)
        if o and o['action'] == 'set':
            ms = list(o['card'])
            c['override_set'] += 1
        ms = ms[:CARD]
        if not ms:
            c['empty_kept_old'] += 1
            continue
        e['m'] = ms
        if ms != before:
            c['changed'] += 1
            en_changes.append((w, lc, ' | '.join(before), ' | '.join(ms), 'set' if o else ''))
stats['en_words'] = dict(c)

# English idioms (matched words as in en_phrases.phrase_words of the app tools)
SLOT = {'someone', 'something', 'somebody', 'sb', 'sth'}
PLACE = {"one's", 'oneself', "someone's"}


def phrase_key(p):
    ws = p.lower().replace('’', "'").split()
    ws = [x for i, x in enumerate(ws) if not (x in SLOT and 0 < i < len(ws) - 1)]
    while ws and (ws[-1] in SLOT or ws[-1] in PLACE):
        ws = ws[:-1]
    if len(ws) < 2 or ws[0] in SLOT or ws[0] in PLACE:
        return None
    return ' '.join(ws)


ovi = ov.get('en_idioms', {})
c = collections.Counter()
old_ids = {k for k, e in en.items() if isinstance(e, dict) and e.get('p') == '숙어'}
c['before'] = len(old_ids)
no_key, held, to_review = [], [], []
for _, res in batches('en_idioms'):
    for it in res:
        name = it.get('written') or it['idiom']
        key = it['idiom'].lower() if it['idiom'].lower() in old_ids else phrase_key(it['idiom']) or phrase_key(name)
        act = (ovi.get(name) or ovi.get(it['idiom']) or {}).get('action')
        if it.get('verdict') != '숙어' or act == 'drop_card':
            if key in old_ids and key in en:
                del en[key]
                c['removed'] += 1
            continue
        if not key:
            no_key.append(name)
            continue
        if act == 'hold' and key not in old_ids:
            held.append(name)
            continue
        if key in en and en[key].get('p') != '숙어':
            no_key.append(name + ' (word key)')
            continue
        e = {'p': '숙어', 'm': [m for m in it.get('meanings', []) if m][:4]}
        if not e['m']:
            continue
        if name.lower() != key:
            e['h'] = name
        elif key in old_ids and en[key].get('h'):
            e['h'] = en[key]['h']
        x = it.get('x') or (en.get(key, {}).get('x') if key in old_ids else None)
        if act == 'set_x':
            x = (ovi.get(name) or ovi.get(it['idiom']))['x']
            c['x_set'] += 1
        if x:
            e['x'] = x
        c['kept' if key in old_ids else 'added'] += 1
        if act == 'review':
            to_review.append(name)
        en[key] = e
c['after'] = sum(1 for e in en.values() if isinstance(e, dict) and e.get('p') == '숙어')
stats['en_idioms'] = dict(c)
stats['en_idioms_no_key'] = no_key
stats['en_idioms_held'] = len(held)
stats['en_idioms_review'] = to_review
en_bytes = save_gz('en_ko.json.gz', en)

# ───────────────────────── Levels ─────────────────────────
for lang in ('ko', 'en'):
    old = load_gz(f'{lang}_levels.json.gz')
    new = json.load(open(f'{R}/levels/{lang}_levels_new.json', encoding='utf-8'))
    out = {w: int(new.get(w, l)) for w, l in old.items()}
    save_gz(f'{lang}_levels.json.gz', out)
    stats[f'{lang}_levels'] = {'words': len(out), 'moved': sum(out[w] != old[w] for w in old)}

stats['sizes_kb_raw'] = {'ko_en': ko_bytes // 1024, 'en_ko': en_bytes // 1024}
json.dump(stats, open(f'{OUT}/apply_stats.json', 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
for lang, rows in (('ko', ko_changes), ('en', en_changes)):
    with open(f'{OUT}/changes_{lang}.tsv', 'w', encoding='utf-8') as f:
        f.write('word\tlyric_count\tbefore\tafter\tnote\n')
        for row in sorted(rows, key=lambda r: -r[1]):
            f.write('\t'.join(str(x) for x in row) + '\n')
print(json.dumps({k: v for k, v in stats.items() if not isinstance(v, list)}, ensure_ascii=False, indent=1))
print('ko idioms unreachable', len(unreach), unreach[:15])
print('en idioms no key', no_key[:10])
