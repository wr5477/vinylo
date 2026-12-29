"""Grammar card finder, no AI: tenses, modals, single words. The levels and texts shown are in cards.tsv. find(line) -> [(card id, start word, end word)], card ids in CARDS."""
import gzip, json, re
import os
HERE = os.path.dirname(os.path.abspath(__file__))
APP = os.path.join(HERE, '..', '..', '..', 'app')
D = json.load(gzip.open(os.path.join(APP, 'assets/dict/en_ko.json.gz')))
# id: (title, short meaning, level, how)  how: list / rule / rule+ (rule finds only the clear part, AI may pick the rest) / ai
CARDS = {}
def card(i, t, m, lv, how): CARDS[i] = (t, m, lv, how)
card('be_ing','be + -ing','~하고 있어',3,'rule')
card('will','will / \'ll','~할 거야, ~할게',4,'list')
card('can','can / can\'t','~할 수 있어 / 없어',2,'list')
card('lets','let\'s','~하자',3,'list')
card('dont_cmd','Don\'t / Never + 동사','~하지 마',3,'rule')
card('there_is','there is / are','~가 있어',3,'rule')
card('want_to','want to / wanna','~하고 싶어',4,'list')
card('ing_drop','-in\' (lovin\')','-ing를 줄인 소리',5,'list')
card('gonna','be going to / gonna','~할 거야',6,'list')
card('have_to','have to / gotta','~해야 해',7,'list')
card('gimme','gimme / lemme','give me / let me를 줄인 말',6,'list')
card('compar','비교급 (-er, more)','더 ~한',6,'rule')
card('superl','최상급 (-est, most)','가장 ~한',7,'rule')
card('should','should','~하는 게 좋아',7,'list')
card('when_cl','when + 문장','~할 때',6,'rule')
card('if_real','if + 현재','~하면',8,'rule')
card('because','because / \'cause','~니까',6,'list')
card('was_ing','was / were + -ing','~하고 있었어',8,'rule')
card('could','could','~할 수 있었어, ~할 수도 있어',11,'list')
card('would','would / \'d','~할 텐데, ~하곤 했어',12,'list')
card('might','may / might','~일지도 몰라',11,'list')
card('must','must','~해야 해, ~인 게 분명해',11,'list')
card('perf','have + p.p. (현재완료)','(지금까지) ~했어, ~해 왔어',10,'rule')
card('perf_ing','have been + -ing','계속 ~해 왔어',16,'rule')
card('passive','be + p.p. (수동태)','~되다, ~당하다',10,'rule+')
card('get_pp','get + p.p.','~하게 되다, ~당하다',13,'rule')
card('used_to','used to + 동사','예전엔 ~했었지',11,'list')
card('be_used_to','be / get used to','~에 익숙하다',14,'list')
card('aint','ain\'t','am not, isn\'t, haven\'t의 구어',9,'list')
card('she_dont','she / he don\'t','doesn\'t 대신 쓰는 구어',9,'list')
card('dbl_neg','이중 부정 (don\'t need no)','부정을 두 번 써서 강조',13,'rule')
card('tryna','try to / tryna','~하려고 해',8,'list')
card('make_do','make / let + 사람 + 동사','~하게 만들다, ~하게 두다',9,'rule')
card('see_do','see / hear / feel + 사람 + -ing','~가 ~하는 걸 보다/듣다/느끼다',16,'rule')
card('want_you_to','want / need + 사람 + to','~가 ~해 주면 좋겠어',9,'rule')
card('keep_ing','keep + -ing','계속 ~하다',9,'list')
card('cant_stop','can\'t stop / help + -ing','~하는 걸 멈출 수 없어',12,'list')
card('feel_like','feel like','~하고 싶은 기분, ~인 것 같아',10,'list')
card('emph_do','강조의 do (I do love you)','정말로 ~해',16,'rule')
card('as_as','as ~ as','~만큼 ~한',11,'rule')
card('so_that','so ~ (that)','너무 ~해서 ~하다',12,'rule+')
card('too_to','too ~ to','너무 ~해서 ~할 수 없다',12,'rule')
card('the_the','the 비교급, the 비교급','~할수록 더 ~하다',18,'rule')
card('what_cl','what + 주어 + 동사','~하는 것',12,'rule')
card('wh_ever','whatever / wherever ...','무엇이든, 어디든',14,'list')
card('rel_who','사람 + who / that','~하는 사람',9,'rule+')
card('rel_omit','the way / everything + 주어 + 동사','that이 빠진 "~하는"',13,'rule+')
card('until','until / \'til','~할 때까지',10,'list')
card('even_if','even if / even though','~하더라도, ~인데도',13,'list')
card('no_matter','no matter what / how','아무리 ~해도',15,'list')
card('as_long','as long as','~하는 한',14,'list')
card('as_if','as if / like + 문장','마치 ~인 것처럼',14,'rule+')
card('if_past','if + 과거, would','(실제론 아니지만) ~한다면',14,'rule')
card('wish','I wish + 과거','~라면 좋을 텐데',13,'rule')
card('better','had better / you better','~하는 게 좋을 거야',14,'rule')
card('rather','would rather','차라리 ~할래',17,'list')
card('past_perf','had + p.p. (과거완료)','(그 전에) ~했었어',15,'rule')
card('should_have','should / could / would have p.p.','~했어야 했는데, ~할 수 있었는데',17,'rule')
card('must_have','must / might have p.p.','~했던 게 분명해, ~했을지도 몰라',18,'rule')
card('if_had','if + had p.p.','그때 ~했더라면',19,'rule')
card('supposed','be supposed to','~하기로 되어 있어, ~해야 해',14,'list')
card('been_a_while','it\'s been + 기간','~한 지 ~됐어',12,'rule')
card('part_ing','-ing로 덧붙이기 (분사구문)','~하면서',17,'ai')
card('ask_tag','~, don\'t you? (부가의문문)','그렇지?',13,'rule')
card('to_purpose','to + 동사 (목적)','~하려고',8,'ai')
card('drop_be','be 빠짐 (You crazy)','구어에서 be를 뺀 말',12,'ai')
card('drop_subj','주어 빠짐 (Gotta go)','I, you를 뺀 말',9,'ai')

W = {}
IRR = 'been done gone seen taken given broken chosen fallen forgotten frozen hidden driven written spoken stolen torn worn sworn known shown grown thrown flown drawn blown eaten beaten bitten ridden risen shaken woken awoken gotten forgiven drunk sung rung sunk swum begun'.split()
SAME = 'put cut hit let hurt come become run shut set bet quit cost burst split spread read beat got felt left lost made said told thought bought brought caught taught held kept slept met paid sent spent built heard found had stood understood won led fed bled sold meant dealt'.split()
def forms(w):
    e = D.get(w) or {}
    return e.get('f') or '', e.get('b') or w, e.get('p') or ''
def pp(w): return w in IRR or w in SAME or ('과거분사' in forms(w)[0]) or (w.endswith('ed') and len(w) > 4 and w not in NOTPP)
NOTPP = {'need','indeed','speed','hundred','naked','wicked','sacred'}
def pponly(w): return w in IRR
def past(w): f = forms(w)[0]; return w in ('was','were','had','did','could','would') or ('과거' in f and '과거분사' != f and not pponly(w)) or (w.endswith('ed') and len(w) > 4 and w not in NOTPP)
NOTING = set('thing nothing something anything everything king ring sing bring string spring wing sling swing sting ping during morning evening ceiling darling wedding feeling building meaning beginning'.split())
def ing(w):
    if w in NOTING: return False
    if re.fullmatch(r"[a-z]{2,}in'", w): return bool(D.get(w[:-1] + 'g')) and w[:-1]+'g' not in NOTING
    return w.endswith('ing') and len(w) > 4 and (('ing' in forms(w)[0]) or bool(D.get(w)))
def verb(w):  # base form that can be a verb
    if w in NOTV: return False
    f, b, p = forms(w)
    return w in VB or (b == w and '동사' in p and p not in ('조동사',) and not f)
NOTV = set('the a an i you he she it we they me him her us them my your his its our their to of in on at for with from by and or but not no so too very as if that this these those there here what who when where why how all one can will would could should may might must am is are was were'.split())
VB = set('love dance dream kiss need want walk talk look feel touch turn try hope cry call stay play work rain fight smile sleep drink drive show live lie hold hurt light answer promise change start stop help hate laugh fall run ride break rest wait watch care move know go get be have do say see make take come give find think tell leave let put keep sing die believe breathe forget remember lose win please trust worry mind stand sit bring burn hide listen wake open close shine'.split())
ADV = set("not never always just already ever still really all only also even so been' now gonna' actually truly finally probably definitely nearly almost barely hardly ain't both simply slowly finally".split())
SUBJ = set('i you he she it we they'.split())
OBJ = set("me you him her it us them 'em myself yourself himself herself someone somebody everybody everyone nobody anybody".split())
BE = {'am','is','are',"'m","'re"}; BEP = {'was','were'}
WHS = set('who what where when why how'.split())
UNC = 'gone done finished born'.split()

BARE = {'im': "i'm", 'ive': "i've", 'dont': "don't", 'cant': "can't", 'wont': "won't", 'didnt': "didn't", 'doesnt': "doesn't", 'havent': "haven't", 'isnt': "isn't", 'youre': "you're", 'youve': "you've", 'thats': "that's", 'aint': "ain't", 'couldnt': "couldn't", 'wouldnt': "wouldn't", 'theres': "there's"}
def toks(s):
    s = s.lower().replace('’', "'").replace('‘', "'").replace('`', "'")
    out = []
    raw = re.findall(r"'?[a-z]+(?:'[a-z]+)*'?|[,.?!;:()\"]", s)
    for r in raw:
        r = BARE.get(r, r)
        if re.fullmatch(r"[a-z]+in'", r) or r in ("gon'", "i'ma", "'em", "'cause", "'til", "'bout", "y'all", "ain't", "o'", "let's", "ma'am"): out.append(r); continue
        r = r.strip("'") if not r.startswith(("'m","'re","'ve","'ll","'d","'s")) else r
        if not r: continue
        if r in ('cannot',): out += ['can', "n't"]; continue
        if r == "can't": out += ['can', "n't"]; continue
        if r == "won't": out += ['will', "n't"]; continue
        m = re.fullmatch(r"([a-z]+)n't('ve)?", r)
        if m: out += [m[1], "n't"] + (["'ve"] if m[2] else []); continue
        m = re.fullmatch(r"([a-z]+)('d)('ve)", r)
        if m: out += [m[1], m[2], m[3]]; continue
        m = re.fullmatch(r"([a-z]+)('m|'re|'ve|'ll|'d|'s)", r)
        if m: out += [m[1], m[2]]; continue
        out.append(r)
    return out

def find(line, hint=False):
    t = toks(line); n = len(t); hit = {}
    def add(i, a, b): hit.setdefault(i, (a, b))
    def at(i): return t[i] if 0 <= i < n else ''
    def skip(i, subj=False):
        """past adverbs, n't and, in a question, the subject"""
        k = 0
        while i < n and k < 3 and (t[i] in ADV or t[i] == "n't" or (subj and t[i] in SUBJ) or (t[i].endswith('ly') and len(t[i]) > 4 and '부사' in forms(t[i])[2])): i += 1; k += 1
        return i
    def question(i): return at(i + 1) in SUBJ or (at(i + 1) == "n't" and at(i + 2) in SUBJ)
    for i, w in enumerate(t):
        p, x = at(i - 1), at(i + 1)
        start = i == 0 or p in ',.?!;:("' or p in ('and', 'but', 'so', 'baby', 'please', 'oh', 'just')
        q = question(i)
        # ── word lists ──
        if w in ('gonna', "gon'", 'gon', 'imma', "i'ma", 'finna') or (w in ('going', "goin'") and x == 'to' and verb(at(i + 2))): add('gonna', i, i + 1)
        if w == 'wanna' or (w in ('want', 'wants', 'wanted') and x == 'to'): add('want_to', i, i + 1)
        if w == 'gotta' or (w in ('have', 'has', 'had') and x == 'to' and (verb(at(i + 2)) )) or (w == 'got' and x == 'to' and p in ("'ve", "'s", 'have', 'has')): add('have_to', i, i + 1)
        if w in ('gimme', 'lemme'): add('gimme', i, i)
        if w in ('tryna',) or (w in ('try', 'tries', 'tried', 'trying', "tryin'") and x == 'to'): add('tryna', i, i + 1)
        if w == "ain't": add('aint', i, i)
        if re.fullmatch(r"[a-z]{2,}in'", w) and ing(w): add('ing_drop', i, i)
        if w in ("'cause", 'because', 'cuz', 'coz') or (w == 'cause' and (start or x in SUBJ)): add('because', i, i)
        if w in ("'til", 'until') or (w in ('till', 'til')): add('until', i, i)
        if w == "let's" or (w == 'lets' and start and x not in OBJ): add('lets', i, i)
        if w == 'should': add('should', i, i)
        if w == 'can': add('can', i, i)
        if w == 'could': add('could', i, i)
        if w == 'might' or (w == 'may' and not (q and '?' not in t) and (p in SUBJ or q or verb(at(skip(i+1))))): add('might', i, i)
        if w == 'must': add('must', i, i)
        if w == "'ll" or (w == 'will' and p not in ('the','my','your','his','her','a','free','of','our','their','good') and (q or p in SUBJ or verb(at(skip(i + 1))))): add('will', i, i)
        if w == 'even' and x in ('if', 'though'): add('even_if', i, i + 1)
        if w == 'no' and x == 'matter' and at(i + 2) in WHS: add('no_matter', i, i + 2)
        if w == 'as' and x == 'long' and at(i + 2) == 'as': add('as_long', i, i + 2)
        elif w == 'as' and x and at(i + 2) == 'as' and x not in ('well', 'soon', 'far') and '사' in forms(x)[2]: add('as_as', i, i + 2)
        if w in ('whatever', 'wherever', 'whenever', 'whoever'): add('wh_ever', i, i)
        if w == 'supposed' and x == 'to': add('supposed', i, i + 1)
        if w in ('used', 'use') and x == 'to':
            if p in BE | BEP | {'be', 'get', 'got', 'getting', "gettin'", 'been', "'s"} or at(skip(i-1)) in BE: add('be_used_to', i - 1, i + 1)
            elif w == 'used' and (verb(at(i + 2)) or not at(i + 2)) and p not in ('is','are','was','were','be'): add('used_to', i, i + 1)
        if w in ('keep', 'keeps', 'kept', 'keeping', "keepin'") and (ing(x) or (x == 'on' and ing(at(i + 2)))): add('keep_ing', i, i + 1)
        if w in ('stop', 'help') and at(i - 1) == "n't" and at(i - 2) in ('can', 'could') and (ing(x) or x == 'but'): add('cant_stop', i - 2, i + 1)
        if w in ('feel', 'feels', 'felt', 'feeling', "feelin'") and x == 'like': add('feel_like', i, i + 1)
        if w in ('he', 'she', 'it') and x == 'do' and at(i + 2) == "n't" and at(i-1) not in ('and',) and at(i-2) not in ('do','does','did') and p not in ('make','let','makes','lets'): add('she_dont', i, i + 2)
        if w == 'rather' and (p in ("'d", 'would') or at(i-2) in ('would',"'d")): add('rather', i - 1, i)
        if w == 'better' and (p in ("'d", 'had') or p in ('you', 'we', 'i')) and (verb(at(skip(i + 1))) ) and x not in ('than',): add('better', i - 1, i)
        # ── there is, let's, don't ──
        if w == 'there' and (x in BE | BEP | {"'s", "ain't"} or (x in ('will', "'ll", 'must', 'might','could') and 'be' in t[i + 2:i + 4])) and at(i + 2) not in ('for', ',', '.', '') and p not in ('from', 'out', 'over', 'up', 'down', 'right', 'been'): add('there_is', i, i + 1)
        if w in ('is', 'are', 'was', 'were') and x == 'there' and at(i + 2) in ('a', 'an', 'any', 'anyone', 'anybody', 'anything', 'something', 'someone', 'some', 'no', 'more') and (i == 0 or p in WHS | {',', 'and', 'but', '.'}): add('there_is', i, i + 1)
        if w == 'there' and x in ('has', 'have', "'ve") and at(i + 2) == 'been': add('there_is', i, i + 2)
        if start and ((w == 'do' and x == "n't" and (verb(at(skip(i + 2))) and at(i + 2) not in SUBJ and (i and p in ('please', 'baby') or at(skip(i + 2)) not in STATE))) or (w == 'never' and verb(x) and forms(x)[0] == '')) and '?' not in t[i:]: add('dont_cmd', i, i + 2)
        # ── be / have + forms ──
        if w in BE | BEP | {"'s"} and not (w == "'s" and (p not in SUBJ | WHS | {'that', 'there', 'here', 'everybody', 'everything', 'nobody', 'nothing', 'someone', 'somebody', 'love', 'heart', 'world', 'baby'})):
            j = skip(i + 1, q); v = at(j)
            if v == 'being' and pp(at(j + 1)): add('passive', i, j + 1)
            elif ing(v) and v not in ADJING and not (v in ('going', "goin'") and at(j + 1) == 'to' and verb(at(j + 2))) and p not in ('what',) : add('was_ing' if w in BEP else 'be_ing', i, j)
            elif w == "'s" and v == 'been':
                if at(j + 1) in ('a', 'so', 'too', 'years', 'days', 'hours', 'months', 'forever', 'weeks') and p == 'it': add('been_a_while', i, j + 1)
                elif ing(at(skip(j + 1))): add('perf_ing', i, j + 1)
                else: add('perf', i, j)
            elif w == "'s" and v == 'got': pass
            elif pp(v) and p != 'there' and v not in ('had','come','run','read','set','quit','put','let','left','lost') and not (w == "'s" and v in UNC) and v not in ADJPP:
                add('passive', i, j)
        if w in ('been', 'be', 'being') and pp(x) and x not in ADJPP | {'had','come','run','read','set','quit','put','let','left','lost','got'}: add('passive', i, i + 1)
        if w in ('have', 'has', "'ve") and not (w != "'ve" and p == 'to' and False):
            j = skip(i + 1, q); v = at(j)
            modal = any(m in ('should', 'could', 'would', 'might', 'must', 'may', "'d") for m in t[max(0, i - 3):i]) and (p in ('should', 'could', 'would', 'might', 'must', 'may', "n't", "'d", 'not', 'never') or p in SUBJ or p in ADV)
            if modal and pp(v): add('must_have' if any(m in ('must', 'might', 'may') for m in t[max(0, i - 3):i]) else 'should_have', i - 1, j)
            elif v == 'been' and ing(at(skip(j + 1))): add('perf_ing', i, j + 1)
            elif v == 'got': pass
            elif pp(v) and p not in ('to', 'will', "'ll") and not (at(j) in ('hurt','read','set','cut','run','hit') and w != "'ve"): add('perf', i, j)
        if w in ('should', 'could', 'would', 'might', 'must') and at(skip(i + 1)) in ('of', 'a') and pp(at(skip(i + 1) + 1)): add('must_have' if w in ('might', 'must') else 'should_have', i, i + 2)
        if re.fullmatch('(should|could|would|must|might)a', w) and pp(at(skip(i + 1))): add('must_have' if w[0] == 'm' else 'should_have', i, i + 1)
        if w == 'had' or (w == "'d" and x != 'better'):
            j = skip(i + 1, q and w == 'had'); v = at(j)
            ok = pponly(v) if w == "'d" else (pp(v) and v not in ('hurt','read','set','cut','run','hit','let','to'))
            if ok: add('if_had' if 'if' in t[max(0, i - 4):i] else 'past_perf', i, j)
        if w == 'would' or (w == "'d" and (verb(at(skip(i + 1))) and x not in ('better', 'rather') and not pponly(at(skip(i+1))))): add('would', i, i)
        if w in ('get', 'gets', 'got', 'getting', "gettin'") and (x in GETPP): add('get_pp', i, i + 1)
        # ── verb patterns ──
        if w in ('make', 'makes', 'made', 'making', "makin'", 'let', 'lets') and x in OBJ and p not in ("let's",):
            v = at(skip(i + 2))
            if verb(v) and not (forms(v)[2] == '형용사') and v not in ('right','mine','last','better','clear','real','sure','alright'): add('make_do', i, i + 2)
        if w in ('see', 'saw', 'seen', 'hear', 'heard', 'feel', 'felt', 'watch', 'watched', 'watching', "watchin'", 'seeing', 'hearing','feeling') and x in OBJ and ing(at(i + 2)): add('see_do', i, i + 2)
        if w in ('want', 'wants', 'wanted', 'need', 'needs', 'needed', 'tell', 'told', 'ask', 'asked') and x in OBJ and not (x.startswith(('some', 'any', 'every', 'no')) and w[:4] in ('need', 'want')) and at(i + 2) == 'to' and verb(at(i + 3)): add('want_you_to', i, i + 2)
        if w in ('do', 'does', 'did') and p in SUBJ | {'really'} and (verb(x) and x not in ('it','do')) and not any(z in WHS for z in t[max(0, i - 3):i]) : add('emph_do', i, i + 1)
        if (w in ("n't", "ain't", 'not', 'never')) and any(z in ('no', 'nothing', 'nobody', 'none', 'nowhere') for z in t[i + 1:i + 5]):
            k = next(k for k in range(i + 1, i + 5) if at(k) in ('no', 'nothing', 'nobody', 'none', 'nowhere'))
            if not any(z in ',.?!;:' for z in t[i:k]) and not any(z in ('but','and','if','or') for z in t[i:k]) and at(k + 1) not in (',', 'matter', 'one') : add('dbl_neg', i, k)
        # ── comparison ──
        if (forms(w)[0] == '비교급' and w not in ('better', 'later', 'rather', 'latter', 'former', 'over', 'number', 'lower', 'inner','outer', 'upper', 'other', 'cover')) or (w == 'more' and ('형용사' in forms(x)[2] or x == 'than') and p != 'no' and x not in ('love','time') ) or (w in ('better', 'later','lower') and (x == 'than')) or (w == 'better' and p in ('get','feel','feels','much','even','getting','no','any','a','something','is',"'s")): add('compar', i, i)
        if (forms(w)[0] == '최상급' or (w == 'most' and '형용사' in forms(x)[2])) and w not in ('least', 'interest', 'last', 'first','rest','west','east','test','almost') and not (w == 'most' and x == 'of'): add('superl', i, i)
        if w == 'the' and (forms(x)[0] == '비교급' or x in ('more', 'less', 'better')):
            if any(at(k) == 'the' and (forms(at(k + 1))[0] == '비교급' or at(k + 1) in ('more', 'less', 'better')) for k in range(i + 2, n)): add('the_the', i, i + 1)
        if w == 'too' and x and x not in ('much',',','many') and at(i + 2) == 'to' and verb(at(i + 3)): add('too_to', i, i + 2)
        if w == 'too' and x == 'much' and at(i + 2) == 'to' and verb(at(i + 3)): add('too_to', i, i + 3)
        if w == 'so' and x and any(at(k) == 'that' and at(k + 1) in SUBJ for k in (i + 2, i + 3)) and '형용사' in forms(x)[2] + ('형용사' if x in ('much','hard','bad') else ''): add('so_that', i, i + 2)
        # ── clauses ──
        if w == 'when' and not (x in BE | BEP | {"'s", 'do', 'did', 'does', 'will', 'can', "'ll", 'would'}) and x: add('when_cl', i, i)
        if w == 'if' and p not in ('as', 'even', 'only', 'what'):
            seg = t[i + 1:i + 5]; end = next((k for k, z in enumerate(seg) if z in ',.?!;:'), len(seg)); seg = seg[:end]
            j = skip(i + 2); v = at(j)
            woulds = any(z in ('would', 'could', "'d", 'might') for z in t[:i] + t[i + 3:])
            if 'if_had' in hit or 'had' in seg and pp(at(skip(t.index('had', i) + 1))): add('if_had', i, i + 2)
            elif x in ('i', 'he', 'she', 'it') and v == 'were' or (woulds and (past(v) or v in ('could',))): add('if_past', i, j)
            elif x in SUBJ and not past(v) and v not in ("'d",): add('if_real', i, i)
        if w in ('wish', 'wishing') and p in ('i', 'just', "'m", '', 'really', 'and', 'you', 'we') and x in SUBJ | {'that', 'my', 'the', 'this', 'your', 'there'}: 
            if not (x == 'you' and at(i + 2) not in ('were','was','could','would','had',"'d",'knew','did') and not past(at(i+2))): add('wish', i, i + 1)
        if w == 'what' and x in SUBJ and i > 0 and p in V_WHAT: add('what_cl', i, i + 1)
        elif w == 'what' and i == 0 and x in SUBJ and '?' not in t: add('what_cl', i, i + 1)
        if w in ('who', 'that') and p in PEOPLE and (x not in SUBJ) and x and x not in (',', '.', '?'): add('rel_who', i - 1, i)
        if p in ('way', 'everything', 'all', 'anything', 'nothing', 'something', 'thing', 'things', 'words', 'reason', 'time', 'moment', 'one', 'only') and w in SUBJ and at(i - 2) not in ('no',) and x and (x in ("'ve", "'m", "'re", "'ll", "'d", 'have', 'was', 'were', 'can', 'could') or verb(x) or past(x) or '3인칭' in forms(x)[0] or x in ('do', 'does', 'did', 'ever')) and (p != 'all' or at(i - 2) in ('', 'is', "'s", ',', 'that', 'of', 'not', 'after')) and (p != 'time' or at(i - 2) in ('every', 'last', 'first', 'the', 'next','each')) and (p not in ('one', 'only') or at(i - 2) in ('the', 'only')): add('rel_omit', i - 1, i)
        if w == 'as' and x in ('if', 'though'): add('as_if', i, i + 1)
        if w == 'like' and x in SUBJ and at(i + 2) and p not in ('i', 'you', 'we', 'they', 'would', "'d", "n't", 'do', 'really') and at(i+2) not in ('and',',','.','?','!') and (x != 'you' and x != 'it' or at(i + 2) in ("'re", 'are', "'s", 'is', 'do', 'was', 'were', 'never', 'did')): add('as_if', i, i + 1)
        if w == ',' and x in ('do', 'does', 'did', 'is', 'are', 'was', 'were', 'have', 'has', 'can', 'will', 'would', 'wo', 'ca', "ain't") and (at(i + 2) == "n't" and at(i + 3) in SUBJ and at(i + 4) in ('?', '') and i >= 2 and (n == i + 4 or '?' in t[i:])) : add('ask_tag', i + 1, i + 3)
    if 'must_have' in hit:
        for k in ('must', 'might'): hit.pop(k, None)
    if 'should_have' in hit:
        for k in ('should', 'could', 'would', 'might', 'must'): hit.pop(k, None)
    if 'supposed' in hit: hit.pop('passive', None)
    if 'better' in hit: hit.pop('past_perf', None)
    if 'if_past' in hit or 'if_had' in hit: hit.pop('would', None); hit.pop('past_perf', None)
    if 'even_if' in hit: hit.pop('if_real', None); hit.pop('if_past', None)
    if 'rather' in hit or 'better' in hit: hit.pop('would', None)
    if 'the_the' in hit: hit.pop('compar', None)
    if 'cant_stop' in hit: hit.pop('can', None)
    if 'as_as' in hit and 'compar' in hit: pass
    return hit
ADJING = set('amazing outstanding interesting boring exciting annoying disgusting charming stunning willing missing depressing confusing surprising disappointing refreshing lightning convincing challenging tempting'.split())
ADJPP = set('embarrassed perverted privileged involved ashamed disappointed satisfied frustrated exhausted concerned relaxed prepared addicted limited talented crowded aged tired scared married excited bored worried interested supposed used pleased surprised confused lost gone done born'.split()) - {'born'}
STATE = set('know need want care like love mean wanna think believe see feel understand remember have matter'.split())
GETPP = set('lost caught hurt married stuck broken burned burnt drunk stoned dressed paid played fooled involved tired bored scared excited carried started shot killed hit wasted high'.split()) - {'high'}
V_WHAT = set("know knows knew see saw what do does did is 's was like want need love that believe tell show give remember forget say said of for about to n't understand hear get got mean means just not exactly".split())
PEOPLE = set('one girl boy man woman someone somebody anyone anybody everyone everybody people girls boys guy guys friend friends love heart those thing something nothing anything everything things'.split())
