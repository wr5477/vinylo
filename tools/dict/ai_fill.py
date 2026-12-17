"""Ask Gemini for the lyric words no free dictionary explains (the last step, after the no-AI rules).

    python -I ai_fill.py en <words.tsv> <lyrics dir> <en_ko.json.gz> <key file>[,<key file>...] <out.json>
    python -I ai_fill.py ko <words.tsv> <lyrics dir> <urimal_index.json.gz> <key file>[,...] <out.json>
    python -I ai_fill.py kogrow <ko_grow.tsv> - - <key file>[,...] <out.json>    (grow_ko.py's words)

<words.tsv>: word<TAB>count per line (what lyrics_words_en.py / lyrics_coverage.py left). Each word is
sent with one lyric line it appears in, so the answer fits the song. 100 words a request; answered
batches are appended to <out>.jsonl and a stopped run picks up where it left off; <out.json> is the
merged result. Keys are read from the key files and never printed.

English answers: {"word": {"b", "f", "p", "m"}} like the card dictionary (Korean meanings).
Korean answers: {"word": {"lemma", "pos", "m"}} with English meanings; names are left out (the
app's AI explanation covers them).
"""
import glob, gzip, json, os, re, sys, time, urllib.error, urllib.request

lang, words_path, lyr, ref, key_files, out_path = sys.argv[1:7]
sys.stdout.reconfigure(encoding='utf-8')
KEYS = [open(k, encoding='utf-8').read().strip() for k in key_files.split(',')]
MODELS = ['gemini-3.5-flash-lite', 'gemini-3.1-flash-lite', 'gemini-2.5-flash-lite']
BATCH = 100

SYSTEM_EN = '''You write entries for a pocket English-Korean dictionary that pops up when a Korean learner taps a word in song lyrics.
Every input word is a word the dictionary lacks, given with one lyric line it appears in (hyphens and other marks were removed from the word, so "ohoh" was "oh-oh").
For every word return one entry:
"b": the dictionary word it is a form, spelling or slang of (brotha -> brother, twerkin -> twerk, choochoo -> choo-choo is "" because it is its own word), else "".
"f": if "b" is set, what kind of form in Korean: 과거형, 과거분사, -ing형, 복수형, 3인칭 단수형, 비교급, 최상급, 구어, 줄임말, 반복; else "".
"p": part of speech in Korean: 명사, 동사, 형용사, 부사, 대명사, 전치사, 접속사, 감탄사, 한정사, 조동사.
"m": 1 to 3 short Korean meanings, the sense used in the lyric line first (a word or short phrase each, no sentences). For a sound or vocable (doop, shoop, whoomp) give its sound in Korean and the kind in brackets, e.g. "슝 (소리)", "(흥얼거리는 소리)".
For a proper noun (a person, brand, place, title) or a word that is not English, return null for that word.
Respond only with JSON: {"word": {"b": "", "f": "", "p": "", "m": [""]} or null, ...} with every input word as a key.'''

SYSTEM_KO = '''You write entries for a pocket Korean-English dictionary that pops up when a learner taps a word in Korean song lyrics (mostly K-pop).
Every input word is a lyric word (spaces were never removed: the word appears like this in the lyric) the dictionary could not analyze, given with one lyric line it appears in and sometimes a hint from a Korean dictionary (the hint may be a wrong homonym: ignore it when it does not fit the line).
For every word return:
"lemma": the dictionary form to file it under: for a verb or adjective form its 다 form (괜한 -> 괜하다, 일낼라 -> 일내다); for a noun with particles the noun (빌보드에서 -> 빌보드); for a spoken spelling or contraction the word as written (걍, 어딨어); for words written together without the usual space (날봐, 모든게) the word as written.
"pos": n (noun), v (verb), adj (adjective), adv (adverb), int (interjection or sound), pn (pronoun), det, or "" for a written-together phrase.
"m": 1 to 3 short English meanings for the sense in the line, most fitting first (a word or short phrase each). For written-together words give the phrase meaning ("look at me"). For a sound or vocable (나나나, 붐붐, 슝) give e.g. "(humming)", "boom (sound)", "whoosh (sound)".
For a proper noun (a person, group, brand, place, title) return null for that word.
Respond only with JSON: {"word": {"lemma": "", "pos": "", "m": [""]} or null, ...} with every input word as a key.'''

SYSTEM_KOGROW = '''You write entries for a pocket Korean-English dictionary for learners who read Korean song lyrics and subtitles.
Every input line is a Korean dictionary word (part of speech, then its definition from 우리말샘, a Korean dictionary).
For every word return {"pos": n|v|adj|adv|int|det|pn, "m": 1 to 3 short English meanings, the commonest sense first}.
Return null for a word that is not something a learner would meet in everyday Korean (an obsolete or very rare word, a person's name, a fragment that is not a real word).
Respond only with JSON: {"word": {"pos": "", "m": [""]} or null, ...} with every input word as a key.'''

SYSTEM = {'en': SYSTEM_EN, 'ko': SYSTEM_KO, 'kogrow': SYSTEM_KOGROW}[lang]
rows = [l.rstrip('\n').split('\t') for l in open(words_path, encoding='utf-8') if l.strip()]
words = [r[0] for r in rows]

# one lyric line per word, for context
want = set(words)
ctx = {}
HANGUL = re.compile(r'[가-힣]')
for p in (glob.glob(f'{lyr}/{lang}*.jsonl') if lang != 'kogrow' else []):
    for line in open(p, encoding='utf-8'):
        try:
            t = json.loads(line).get('lyrics') or ''
        except ValueError:
            continue
        for row in t.splitlines():
            for tok in row.split():
                k = (re.sub(r"[^a-z']", '', tok.lower().replace('’', "'")).lstrip("'") if lang == 'en'
                     else ''.join(HANGUL.findall(tok)))
                if k in want and k not in ctx:
                    ctx[k] = row.strip()[:120]
hint = {}
if lang == 'kogrow':  # rows: lemma, pos, uses, English, definition (grow_ko.py)
    ctx = {r[0]: f'{r[1]}\t{r[4] if len(r) > 4 else ""}' for r in rows}
if lang == 'ko':
    um = json.load(gzip.open(ref, 'rt', encoding='utf-8'))
    for w in words:
        for k in range(len(w), 0, -1):
            if w[:k] in um:
                h = um[w[:k]][0]
                hint[w] = f'{w[:k]}: {h[2]}'
                break

key_at, model_at, busy = 0, 0, 0


def ask(batch):
    lines = []
    for w in batch:
        lines.append(f'{w}\t{ctx.get(w, "")}' + (f'\t(hint {hint[w]})' if w in hint else ''))
    body = {
        'systemInstruction': {'parts': [{'text': SYSTEM}]},
        'contents': [{'role': 'user', 'parts': [{'text': ('word<TAB>pos<TAB>definition\n' if lang == 'kogrow' else 'word<TAB>lyric line\n') + '\n'.join(lines)}]}],
        'generationConfig': {
            'maxOutputTokens': 16000, 'responseMimeType': 'application/json',
            'thinkingConfig': {'thinkingBudget': 0} if MODELS[model_at].startswith('gemini-2.') else {'thinkingLevel': 'low'},
        },
    }
    req = urllib.request.Request(
        f'https://generativelanguage.googleapis.com/v1beta/models/{MODELS[model_at]}:generateContent',
        data=json.dumps(body).encode(), headers={'x-goog-api-key': KEYS[key_at], 'content-type': 'application/json'})
    with urllib.request.urlopen(req, timeout=180) as r:
        j = json.load(r)
    return json.loads(''.join(p.get('text', '') for p in j['candidates'][0]['content']['parts']))


log = out_path + 'l'
done = {}
if os.path.exists(log):
    for line in open(log, encoding='utf-8'):
        try:
            done.update(json.loads(line))
        except ValueError:
            pass
todo = [w for w in words if w not in done]
print(f'{len(done)} done, {len(todo)} to go', flush=True)
i = 0
while i < len(todo):
    batch = todo[i:i + BATCH]
    try:
        got = ask(batch)
    except urllib.error.HTTPError as e:
        wait = 5
        if e.code == 429:
            key_at = (key_at + 1) % len(KEYS)
            wait = 5 if key_at else 60
        elif e.code in (500, 503, 504, 404):
            busy += 1
            if busy >= 3 or e.code == 404:
                model_at, busy = (model_at + 1) % len(MODELS), 0
        print(f'  HTTP {e.code}, key {key_at + 1}, {MODELS[model_at]}, waiting {wait}s', flush=True)
        time.sleep(wait)
        continue
    except Exception as e:
        print(f'  {type(e).__name__}, retrying', flush=True)
        time.sleep(5)
        continue
    if not isinstance(got, dict):
        time.sleep(2)
        continue
    busy = 0
    keep = {w: got.get(w) for w in batch if w in got}
    with open(log, 'a', encoding='utf-8') as f:
        f.write(json.dumps(keep, ensure_ascii=False) + '\n')
    done.update(keep)
    print(f'  {i + len(batch)}/{len(todo)}: {len(keep)} answered by {MODELS[model_at]}', flush=True)
    i += BATCH
    time.sleep(2)
json.dump({w: v for w, v in done.items() if v}, open(out_path, 'w', encoding='utf-8'), ensure_ascii=False, indent=0, sort_keys=True)
print(len([v for v in done.values() if v]), 'entries,', len([v for v in done.values() if not v]), 'left out (names, other languages)')
