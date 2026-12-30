"""More cards on top of cards.py. find(line) -> {card id: (first token, last token)}; tokens from cards.toks."""
import re
import cards as C
from cards import *
from cards import CARDS, card, toks, forms, pp, pponly, past, ing, verb, ADV, SUBJ, OBJ, BE, BEP, WHS
for x in ('rel_who', 'rel_omit', 'what_cl', 'to_purpose', 'see_do'): CARDS.pop(x)
N = {}  # id -> group
def c(g, i, t, m, lv, how='rule'): card(i, t, m, lv, how); N[i] = g
g='that'
c(g,'that_noun','동사 + that절 (명사절)','~라는 것을, ~라고',8)
c(g,'that_drop','think / know + (that) 생략','that 없이 바로 이어지는 "~라고"',8)
c(g,'that_adj','glad / sure + (that)절','~해서 기쁜, ~라고 확신하는',11)
c(g,'that_fact','the fact that (동격)','~라는 사실',17)
c(g,'it_cleft','It\'s ~ that (강조구문)','~한 건 바로 ~야',18,'rule+')
c(g,'so_that2','so (that) + 주어 + can','~할 수 있게',14,'rule+')
c(g,'now_that','now that','이제 ~니까',14,'list')
g='rel'
c(g,'rel_subj','관계대명사 주격 (who / that + 동사)','~하는 (사람, 것)',9)
c(g,'rel_obj','관계대명사 목적격 (that + 주어 + 동사)','~가 ~하는 (사람, 것)',12)
c(g,'rel_omit','관계대명사 생략','that이 빠진 "~가 ~하는"',13,'rule+')
c(g,'rel_which','관계대명사 which','~하는 (것)',14)
c(g,'rel_whose','관계대명사 whose','~의 ~가 ~하는',17)
c(g,'rel_prep','전치사 + whom / which','~와 함께 ~하는, ~에서 ~하는',20)
c(g,'rel_where','관계부사 where','~하는 곳',12)
c(g,'rel_when','관계부사 when','~하는 때',12)
c(g,'rel_why','the reason (why)','~하는 이유',12)
c(g,'the_way','the way + 주어 + 동사','~하는 방식, ~하는 모습',10)
g='what'
c(g,'what_be','be + what절 (That\'s what ~)','그게 바로 ~하는 것',11)
c(g,'what_obj','동사·전치사 + what절','~하는 것을, 무엇을 ~하는지',11)
c(g,'what_subj','What + 주어 + 동사 + is','~하는 것은',14)
c(g,'what_cl','what + 주어 + 동사 (~하는 것)','~하는 것',11)
c(g,'what_ex','What a ~! (감탄문)','정말 ~하다!',9)
c(g,'how_ex','How + 형용사 (감탄문)','얼마나 ~한지!',13)
c(g,'indir_q','간접의문문 (know why / how / where ~)','왜·어떻게·어디서 ~하는지',10)
c(g,'if_whether','wonder / know if, whether','~인지 아닌지',12)
c(g,'wh_to','what / how / where to + 동사','무엇을·어떻게 ~할지',10)
c(g,'what_if','what if','~하면 어쩌지?',10,'list')
c(g,'how_come','how come','어째서 ~야?',13,'list')
g='inv'
c(g,'inv_neg','부정어 도치 (Never have I ~)','"절대, 한 번도"를 앞에 놓아 강조',20)
c(g,'inv_only','Only 도치 (Only then did I ~)','그제서야 ~했다',22)
c(g,'inv_so','So do I / Neither do I','나도 그래 / 나도 안 그래',14)
c(g,'inv_here','장소 도치 (Here comes ~, There goes ~)','저기 ~가 온다',12)
c(g,'inv_if','if 생략 도치 (Had I known, Were I)','(그때) ~했더라면, ~라면',22)
c(g,'inv_may','May + 주어 + 동사 (기원)','~하기를',18)
c(g,'inv_aint','Ain\'t nobody / Don\'t nobody + 동사','아무도 ~ 안 해 (구어 도치)',16)
c(g,'front_obj','목적어를 앞으로 (강조)','"~를" 먼저 말하기',19,'ai')
g='it'
c(g,'it_to','It\'s + 형용사 + to (가주어)','~하는 건 ~해',10)
c(g,'it_that','It\'s + 형용사 + that절 (가주어)','~라는 건 ~해',14)
c(g,'make_it_to','make / find it + 형용사 + to (가목적어)','~하는 걸 ~하게 만들다',18)
c(g,'it_takes','it takes + 시간/것 + to','~하는 데 ~가 필요해',14)
c(g,'it_seems','it seems / looks like','~인 것 같아',11)
g='to'
c(g,'to_noun','명사 + to + 동사','~할 (것, 시간, 이유)',9)
c(g,'to_adj','ready / glad + to + 동사','~할 준비가 된, ~해서 기쁜',8)
c(g,'to_purp','to + 동사 (목적)','~하려고',9,'rule+')
c(g,'to_seem','seem / turn out to','~인 것 같다',13)
c(g,'enough_to','enough to','~할 만큼 충분히',12)
c(g,'about_to','be about to','막 ~하려는 참',12,'list')
c(g,'to_have','to have p.p.','(전에) ~했던 것',21)
c(g,'not_to','not to + 동사','~하지 않으려고, ~하지 말라고',11)
g='ing'
c(g,'ger_subj','-ing 주어 (Loving you is ~)','~하는 것은',12)
c(g,'ger_obj','stop / love / miss + -ing','~하는 것을',9)
c(g,'ger_prep','전치사 + -ing (without trying)','~하는 것 없이, ~함으로써',11)
c(g,'n_ing','명사 + -ing (뒤에서 꾸미기)','~하고 있는 (사람, 것)',14,'ai')
c(g,'n_pp','명사 + p.p. (뒤에서 꾸미기)','~된 (것)',15,'rule+')
c(g,'pc_ing','분사구문 (-ing ~, 문장)','~하면서, ~해서',16,'rule+')
c(g,'pc_pp','분사구문 (p.p. ~, 문장)','~된 채로',18,'rule+')
c(g,'with_o','with + 명사 + -ing / p.p.','~가 ~한 채로',18)
c(g,'having_pp','having p.p.','~하고 나서',22)
CARDS.pop('part_ing')
g='obj'
c(g,'see_ing','see / hear / feel + 사람 + -ing','~가 ~하고 있는 걸 보다',14)
c(g,'see_do','see / hear / feel + 사람 + 동사','~가 ~하는 걸 보다',14)
c(g,'help_do','help + 사람 + 동사','~가 ~하게 돕다',10)
c(g,'get_to','get + 사람 + to','~가 ~하게 만들다',15)
c(g,'have_pp','get / have + 명사 + p.p.','~를 ~되게 하다, ~당하다',18)
c(g,'make_adj','make / keep + 사람 + 형용사','~를 ~하게 만들다',9)
c(g,'give_oo','give / show + 사람 + 것 (4형식)','~에게 ~를 주다',7)
c(g,'link_adj','feel / look / sound + 형용사','~하게 느끼다, ~해 보이다',6)
g='tense'
c(g,'will_ing','will be + -ing','~하고 있을 거야',13)
c(g,'will_have','will have p.p.','(그때쯤) ~해 있을 거야',21)
c(g,'had_ing','had been + -ing','(그때까지) ~하고 있었어',19)
c(g,'have_been_pp','have been p.p.','~되어 왔어',15)
c(g,'modal_pass','조동사 + be p.p.','~될 거야, ~될 수 있어',13)
c(g,'have_got','have got (I\'ve got)','가지고 있어',7,'list')
g='modal'
c(g,'need_to','need to','~해야 해',7,'list')
c(g,'not_have_to','don\'t have to','~ 안 해도 돼',9,'list')
c(g,'able_to','be able to','~할 수 있다',10,'list')
c(g,'would_like','would like / would love to','~하고 싶어',9,'list')
c(g,'shall','shall','~할까요?, ~하리라',14,'list')
c(g,'ought','ought to','~해야 해',17,'list')
c(g,'as_well','may as well / might as well','~하는 편이 낫겠어',20,'list')
c(g,'must_be','must be','~인 게 분명해',12,'list')
g='if'
c(g,'if_only','if only','~하기만 하면 좋을 텐데',18,'list')
c(g,'unless','unless','~하지 않는 한',14,'list')
c(g,'if_werent','if it wasn\'t for / weren\'t for','~가 없다면',20,'list')
g='conj'
c(g,'while_cl','while + 문장','~하는 동안',10)
c(g,'since_cl','since + 문장','~한 이후로, ~니까',12)
c(g,'before_cl','before / after + 문장','~하기 전에 / 한 후에',7)
c(g,'time_cl','every time / the moment + 문장','~할 때마다, ~하는 순간',11)
c(g,'though','though / although','~이지만',13,'list')
c(g,'as_cl','as + 주어 + 동사','~하면서, ~할 때, ~듯이',14,'rule+')
c(g,'once_cl','once + 문장','일단 ~하면',15)
c(g,'by_time','by the time','~할 때쯤엔',17,'list')
c(g,'either','either ~ or / neither ~ nor','둘 중 하나 / 둘 다 아닌',16)
c(g,'not_only','not only ~ but (also)','~뿐 아니라 ~도',18)
c(g,'imp_and','명령문 + and / or','~해, 그러면 / 안 그러면',15,'rule+')
g='comp'
c(g,'much_er','much / even / so much + 비교급','훨씬 더 ~한',11)
c(g,'er_er','비교급 and 비교급','점점 더 ~한',13)
c(g,'best_ever','최상급 + (that) I\'ve ever','내가 ~한 것 중 가장',14)
c(g,'than_ever','than ever','그 어느 때보다 더',13,'list')
c(g,'such_a','such a','정말 ~한, 그런 ~',11,'list')
g='neg'
c(g,'no_longer','no more / no longer / anymore','더 이상 ~ 않는',9,'list')
c(g,'nothing_but','nothing but','오직 ~뿐',14,'list')
c(g,'hardly','hardly / barely','거의 ~ 않는',14,'list')
c(g,'not_all','not all / not every (부분 부정)','모두 ~인 건 아닌',14)
c(g,'cant_without','can\'t ~ without','~ 없이는 ~할 수 없는',14)
c(g,'nor','nor','~도 아니다',17,'list')
g='talk'
c(g,'been_drop','I been (have 생략)','have를 뺀 현재완료',12)
c(g,'where_at','where you at','너 어디야 (be 생략)',12)
c(g,'was_we','you was / we was','were 대신 쓰는 was',12)
c(g,'got_have','I got = I have','have 대신 쓰는 got',8,'rule+')

THINK = set("think thinks thought know knows knew say says said tell heard hear hears believe believed swear swore hope hoped guess guessed feel felt see saw wish mean means meant bet pray prayed promise promised realize realized realise realised understand understood remember remembered forget forgot show showed prove proved proven learn learned found find figure figured dream dreamed dreamt pretend pretended wonder imagine admit noticed notice seen shown thinking saying hoping praying knowing pretending believing thinkin' sayin' hopin' knowin' prayin' explain decided suppose fear feared agree confirm confirmed suggest suggested claim claims claimed ensure assume assumed told indicate indicated argue argued report reports reported announce announced state stated note noted explained add added charge charging realizing hear heard knowing telling telling sayin wishing request requested asking demand insist thinks figured bet complain say".split())
TELL = set('tell told show showed promise promised remind reminded teach taught convince convinced assure assured'.split())
ADJT = set("glad sure happy sad sorry afraid scared proud lucky certain aware so grateful thankful amazed surprised convinced mad angry worried positive confident".split())
ITADJ = set('true clear funny strange crazy important unfortunate obvious sad weird amazing possible impossible unfair shame pity good bad okay ok alright likely great time nice hard easy'.split())
TOADJ = set("ready glad happy sorry afraid scared sure able free proud lucky dying willing nice born bound quick slow tired easy hard likely sad about made meant desperate set eager ashamed".split()) - {'about', 'able'}
TONOUN = set("time reason way ways something nothing anything everything someone somebody anyone nobody no-one place chance right things thing words song lot much more somewhere nowhere heart love power one need ability strength courage night day right plan world people friends hand shoulder story dream money room moment life reasons places".split())
GERV = set("stop stops stopped love loves loved like likes liked hate hates hated enjoy miss missed mind start starts started finish finished quit imagine imagining remember remembered regret avoid consider tried".split())
PREP = set("without by for of about from after before in at on instead with than like while when through into".split())
LINK = set("feel feels felt look looks looked sound sounds sounded seem seems seemed get gets got getting become becomes became turn turned taste tastes smell stay stayed feeling feelin' lookin' looking gettin' go goes went gone going goin'".split())
AUXS = set("am is are was were 'm 're 's have has had 've 'd 'll will would can could should may might must do does did ai wo ca ain't shall".split())
NEGW = set('never nowhere seldom rarely hardly little nothing not'.split())
SENSE = set("see saw seen seeing seein' hear heard hearing hearin' feel felt feeling feelin' watch watched watching watchin'".split())
NOUNP = set('noun'.split())
def adj(w): return ('형용사' in forms(w)[2] and w not in ('like', 'all', 'no', 'so', 'just', 'one', 'my', 'that', 'this', 'what', 'back', 'out', 'up', 'down', 'over', 'on', 'off', 'in', 'enough', 'home', 'to', 'away', 'through', 'more', 'some', 'any')) or w in ADJX
ADJX = set('alone alive lonely crazy free good bad right wrong happy sad sorry better blue high low cold hot warm sick tired scared weak strong young old lost beautiful real safe closer complete whole numb proud sure insane mad afraid ashamed'.split())
DET = set("the a an my your his her its our their this that these those some every each no any another".split())
def noun(w): return ('명사' in forms(w)[2] and '대명사' not in forms(w)[2]) or ('복수형' in forms(w)[0])
def fin(w):  # can follow a subject as its verb
    return w in AUXS or w in ("n't",) or verb(w) or past(w) or '3인칭' in forms(w)[0] or w in ("gonna", "gotta", "wanna", "ever", "never", "always", "really", "just", "still", "used", "only", "been", 'both', 'once') or (w in ADV)
SUBN = SUBJ | set("everybody everyone somebody someone nobody people y'all this there everything nothing love life god".split())
def end(t, i):
    """last token of the clause starting at i"""
    j = i
    while j + 1 < len(t) and t[j + 1] not in ',.?!;:()"': j += 1
    return j
def subj_at(t, i):
    """A subject and its verb start at i: index of the verb, else None."""
    n = len(t); at = lambda k: t[k] if 0 <= k < n else ''
    if at(i) in SUBJ or at(i) in SUBN and at(i) not in ('this', 'there', 'love', 'life'):
        return i + 1 if fin(at(i + 1)) else (i + 3 if at(i + 1) == 'and' and at(i + 2) in SUBJ | {'me', 'i'} and fin(at(i + 3)) else None)
    if at(i) in ('this', 'there', 'love', 'life', 'that') and (at(i + 1) in AUXS): return i + 1
    if at(i) in DET and at(i) != 'that' or at(i) in ('my', 'your'):
        for k in (i + 2, i + 3):
            if noun(at(k - 1)) and (at(k) in AUXS or '3인칭' in forms(at(k))[0] or (past(at(k)) and k > i + 1) or (at(k - 1).endswith('s') and verb(at(k)))): return k
    return None

P2 = set(',.?!;:()"')
def that_use(t, i):
    """What 'that' at i does: noun, adj, fact, cleft, rel_subj, rel_obj, so, now, dem, or '?'"""
    n = len(t); at = lambda k: t[k] if 0 <= k < n else ''
    p, x = at(i - 1), at(i + 1); pp2 = at(i - 2)
    if x in ("'s", "'ll", "'d") and not (p in PEOPLE2 or noun(p)): return 'dem'
    if x in ('', ',', '.', '?', '!', ')', ';', ':'): return 'dem'
    if p == 'so': return 'dem' if x in AUXS else 'so2'
    if p == 'now': return 'noun' if any(z in THINK for z in t[max(0, i - 4):i]) else 'now'
    if any(at(k) == 'so' for k in (i - 2, i - 3, i - 4)) and p not in PEOPLE2 and p not in THINK and subj_at(t, i + 1): return 'so'
    v = subj_at(t, i + 1)
    if v is None and x not in AUXS and x not in P2:   # a longer subject: that the whole world is ...
        e = end(t, i)
        for k in range(i + 2, e + 1):
            if at(k) in AUXS and at(k) not in ("'s",) or '3인칭' in forms(at(k))[0] and not noun(at(k)) or (past(at(k)) and at(k - 1) not in DET and k > i + 2 and '과거분사' not in forms(at(k))[0]) or at(k) == "'s" and k > i + 2 and (at(k+1) in DET | {'not','so','all'} or adj(at(k + 1)) or ing(at(k + 1))): v = k; break
        if v and (x in PREP or fin(x) and not noun(x) and not adj(x)): v = None
        long = v is not None
    else: long = False
    if p in ('fact', 'idea', 'feeling', 'sense', 'thought', 'chance', 'news', 'proof', 'doubt', 'sign', 'belief', 'hope', 'truth', 'promise') and v and pp2 in DET | {'no', 'any', 'good', 'bad', 'funny', 'strange'} : 
        e = end(t, i); return 'fact' if at(e) not in ('to', 'for', 'with', 'about', 'see', 'know', 'need', 'want', 'have', 'hide', 'tell', 'had', 'made', 'gave', 'said', 'told', 'feel') and not (at(v) in ("'ve", 'had', 'have') and e - v <= 1) else 'rel_obj'
    if p in ADJT and v: return 'adj'
    if p in ITADJ and v and 'it' in t[max(0, i - 5):i]: return 'it_that'
    if v and (p in THINK or (p in OBJ | SUBJ and any(z in TELL for z in t[max(0, i - 3):i - 1]) ) or (p in ('me', 'you', 'myself', 'him', 'her', 'them', 'us') and pp2 in TELL)): return 'noun'
    cleft = next((k for k in range(max(0, i - 6), i) if at(k) == 'it' and at(k + 1) in ("'s", 'is', 'was', 'ai', "ain't")), None)
    if cleft is not None and p in ('you', 'me', 'him', 'her', 'us', 'them', 'only', 'love', 'here', 'there', 'then', 'today', 'tonight', 'yesterday') and i - cleft <= 5: return 'cleft'
    if long and p in ('', ',', '.', '(', '"', '?', '!', ':', ';', 'and', 'but', 'or', 'cause', "'cause", 'because', 'if', 'when', 'so') or long and p in PREP: return 'dem'
    if long and x in PEOPLE2 | {'way', 'time', 'day', 'night'} and p in THINK: return '?'
    if p in ('mind', 'care', 'matter') and any(z in ("n't", 'not', 'never') for z in t[max(0, i - 4):i]) and v: return 'noun'
    isn = p in PEOPLE2 or (noun(p) and p not in THINK) or p in ('all', 'one', 'ones', 'only') or (noun(p) and pp2 in DET)
    if isn:
        if v and not (long and not noun(p)): return 'rel_obj'
        if v is None and x in AUXS or past(x) or '3인칭' in forms(x)[0] or (verb(x) and x != 'way') or x in ("n't", 'never', 'always', 'just', 'really', 'still', 'only', 'ever', 'gonna', 'keep'): return 'rel_subj'
    if p in ('', ',', '.', '(', '"', '?', '!', ':', ';') and not v: return 'dem'
    if v is None:
        if x in AUXS or noun(x) and (i + 2 >= n or at(i + 2) in P2 or not fin(at(i+2))) or verb(p) or p in PREP or p in AUXS or p in ('and','but','or','cause',"'cause",'because','if','when','all','like','not',"n't",'just'): return 'dem'
        return '?'
    if p in ('and','but','or','if','when','because',"'cause"): return 'dem' if long or x in AUXS else '?'
    if p in ('is', "'s", 'was') : return 'noun'
    if p in ('mind', 'care', 'matter') and any(z in ("n't", 'not', 'never') for z in t[max(0, i - 4):i]): return 'noun'
    return '?'
PEOPLE2 = set("else one ones girl boy man woman someone somebody anyone anybody everyone everybody people girls boys guy guys friend friends things thing something nothing anything everything all those love heart way place".split())

def what_use(t, i):
    n = len(t); at = lambda k: t[k] if 0 <= k < n else ''
    p, x = at(i - 1), at(i + 1)
    if x in ('if',): return 'what_if'
    if (x == 'a' or x == 'an') and not (at(i + 3) not in SUBJ and ('3인칭' in forms(at(i + 3))[0] or verb(at(i + 3)) and i + 3 == end(t, i) or at(i + 3) in AUXS) or p in ('do', 'of')): return 'ex' if at(i+2) and '?' not in t else '-'
    if x == 'to' and verb(at(i + 2)): return 'to'
    inv = x in AUXS and x not in () and (at(i + 2) in SUBJ | {"n't", 'the', 'my', 'your', 'this', 'that', 'it'} or at(i + 2) in OBJ)
    v = subj_at(t, i + 1)
    s = p in ('', ',', '.', '(', '"', '?', '!', ':', ';', 'and', 'but', 'so', 'oh', 'or', 'baby')
    if '?' in t[i:] and s: return 'q'
    if s:
        if v and at(v) not in ("'s", 'is'):
            for k in range(v + 1, n if at(end(t, i) + 1) == ',' and at(end(t, i) + 2) in ('is', "'s", 'has', 'was') else end(t, i) + 1):
                if at(k) in ('is', "'s", 'was', 'are', 'ai', "ain't", 'makes', 'hurts', 'matters', 'keeps', 'means') : return 'subj'
            return 'frag'
        if x in ('matters', 'happens', 'happened', 'hurts', 'makes', 'goes', 'comes') and any(at(k) in ('is', "'s", 'in', 'comes', 'stays') for k in range(i + 3, end(t, i) + 1)): return 'subj'
        return 'q'
    if v is None and not inv and x not in P2 and x and x not in ('about', 'else', 'for') and (p in THINK | PREP or p in ('see', 'do')) and end(t, i) - i >= 2: return 'obj'
    if inv and not v: return 'q' if x not in ("'s", 'is', 'was') else 'obj'
    if p in ("'s", 'is', 'was', "ain't", 'are', "'re", 'be') or (p in ("n't", 'not', 'just', 'exactly', 'really', 'all') and at(i - 2) in ("'s", 'is', 'was', 'are')): return 'be' if (v or fin(x) or '3인칭' in forms(x)[0]) else '-'
    if v or x in AUXS or past(x) or '3인칭' in forms(x)[0]: return 'obj'
    return '-'

def find(line, prev=''):
    """prev: the lyric line before; a line that opens with 'that' or 'what' often goes on from it."""
    t = toks(line)
    if prev and t and t[0] in ('that', 'what') and len(t) > 2 and not re.search(r'[.?!]\s*$', prev):
        q = toks(prev)[-6:]
        while q and q[-1] in ',;:': q.pop()
        u = (that_use if t[0] == 'that' else what_use)(q + t, len(q))
        m = {'noun': 'that_noun', 'adj': 'that_adj', 'fact': 'that_fact', 'rel_subj': 'rel_subj', 'rel_obj': 'rel_obj', 'obj': 'what_obj', 'be': 'what_be'}.get(u)
        if m and (t[0] == 'what' or that_use(t, 0) in ('?', 'dem') and t[1] not in ("'s", 'is')) and len(q) > 1:
            h = find(line); h.pop('what_cl', None); h[m] = (0, end(t, 0)); return h
    n = len(t); hit = C.find(line)
    for k in ('rel_who', 'rel_omit', 'what_cl', 'see_do'): hit.pop(k, None)
    at = lambda k: t[k] if 0 <= k < n else ''
    skip = lambda k: next((z for z in range(k, n) if t[z] not in ADV and t[z] != "n't" and not (t[z].endswith('ly') and len(t[z]) > 4 and '부사' in forms(t[z])[2])), n)
    P = ',.?!;:()"'
    def add(i, a, b): hit.setdefault(i, (a, max(a, min(b, n - 1))))
    for i, w in enumerate(t):
        p, x, y = at(i - 1), at(i + 1), at(i + 2); s = p == '' or p in P; e = end(t, i)
        s2 = s or p in ('and', 'but', 'so', 'oh', 'baby', 'yeah', "'cause", 'because')
        v1 = subj_at(t, i + 1)
        if w == 'that':
            u = that_use(t, i); m = {'noun': 'that_noun', 'adj': 'that_adj', 'fact': 'that_fact', 'cleft': 'it_cleft', 'rel_subj': 'rel_subj', 'rel_obj': 'rel_obj', 'so2': 'so_that2', 'so': 'so_that', 'now': 'now_that', 'it_that': 'it_that'}.get(u)
            if u == 'rel_obj' and p == 'way': m = 'the_way'
            if m and not (m in ('so_that2', 'now_that') and not v1): add(m, i, e)
        if w == 'what':
            u = what_use(t, i); m = {'ex': 'what_ex', 'to': 'wh_to', 'what_if': 'what_if', 'subj': 'what_subj', 'be': 'what_be', 'obj': 'what_obj', 'frag': 'what_cl'}.get(u)
            if m: add(m, i, e)
        # that left out
        if w in THINK - {'tell', 'show', 'find', 'found', 'remember', 'explain', 'see', 'saw', 'seen', 'hear', 'wish', 'forget', 'forgot', 'told'} and v1 and v1 < n and p not in ('to', "'s") + (() if w not in ('thought','dream','hope','promise') else ('the', 'a', 'my', 'your', 'no')) and x not in ('that', 'this', 'your') and not (x == 'you' and w in ('feel','felt','show')) and at(v1) not in ("n't",) : add('that_drop', i, e)
        if w in ('tell', 'told') and x in OBJ and subj_at(t, i + 2) and at(i + 2) in SUBJ and not s2: add('that_drop', i, e)
        if w in ADJT and w != 'so' and x in SUBJ and v1 and (p in BE | BEP | {"'s"} or p in ADV): add('that_adj', i, e)
        # relatives
        if w == 'who' and p and p not in P and (p in PEOPLE2 or noun(p)) and p not in THINK and p not in ('oh', 'baby', 'god'):
            add('rel_obj' if v1 and x in SUBJ else 'rel_subj', i, e)
        if w == 'which' and p and p not in P and noun(p) and not v1 is False: add('rel_which', i, e)
        if w == 'whose' and p and (noun(p) or p in PEOPLE2 or p == ','): add('rel_whose', i, e)
        if w in ('whom', 'which') and p in ('with', 'to', 'for', 'in', 'on', 'of', 'from', 'by', 'at') and i > 1: add('rel_prep', i - 1, e); hit.pop('rel_which', None)
        if w == 'where' and v1 and (p in ('place', 'places', 'world', 'land', 'room', 'house', 'home', 'town', 'city', 'point', 'street', 'part', 'somewhere', 'there', 'here', 'sky', 'dream')): add('rel_where', i, e)
        if w == 'when' and v1 and p in ('time', 'times', 'day', 'days', 'night', 'nights', 'moment', 'year', 'summer'): add('rel_when', i, e); 
        if w in ('reason', 'reasons') and (x == 'why' or v1 and x in SUBJ): add('rel_why', i, e)
        if w == 'way' and p in ('the', 'that', 'this') and x in SUBN | {'my', 'your'} and v1: add('the_way', i, e)
        if (w in ('everything', 'all', 'anything', 'nothing', 'something', 'one', 'only', 'things', 'thing', 'somebody', 'someone', 'words', 'place', 'promises', 'man', 'girl', 'woman', 'boy', 'song', 'person', 'friend', 'part', 'love', 'life', 'night', 'things') or (noun(w) and p in DET - {'that','no'} and w not in ('time', 'way', 'moment', 'reason','day', 'night', 'fact', 'more') and w not in THINK)) and x in SUBJ and v1 and i + 2 < n:
            q = at(i - 2)
            ok = p in DET | {'only', 'of', 'to', 'is', "'s", 'many', 'other', 'good', 'best', 'little', '', 'not', 'for', 'than', 'got', 'have', 'do', 'about', 'one', 'these', 'those', 'bad', 'first', 'last'} or w in ('everything', 'anything', 'something', 'nothing', 'someone', 'somebody')
            if w == 'all' and p not in ('', 'is', "'s", ',', 'of', 'that', 'not', 'for', 'and', "'cause"): ok = False
            if w == 'only' and p != 'the' or w == 'one' and p not in ('the', 'only', 'no'): ok = False
            # "in my heart I know": a phrase then a sentence of its own
            if noun(w) and w not in ('things', 'thing', 'girl', 'man', 'boy', 'woman', 'person', 'words', 'promises', 'all', 'one') and any(z in ('in', 'at', 'on', 'if', 'when', 'like', 'by', 'with', 'for', 'from', 'to', 'through', 'all', 'every', 'into') for z in t[max(0, i - 3):i - 1]): ok = False
            if ok and not hit.get('time_cl'): add('rel_omit', i, e)
        # indirect questions
        if w in ('why', 'how', 'where', 'who', 'when') and p and p not in P and (v1 or (w == 'who' and fin(x) and x not in ('do', 'does', 'did', 'the')) or (w == 'how' and at(i + 2) and (adj(x) or x in ('much', 'many', 'long', 'far', 'hard', 'deep')) and subj_at(t, i + 2))):
            if p in THINK | {'of', 'about', 'see', 'ask', 'asked', 'matter', "'s", 'is', 'care', 'learn', 'me', 'you', 'wondering', "wonderin'", 'understand'} and p != 'matter' and not (p in ("'s", 'is') and w in ('when',)) and not (p in ('me', 'you') and at(i - 2) not in TELL | {'ask', 'asked', 'asking'}) and not (w == 'when' and p not in ('know', 'knows', 'tell', 'me', 'say', 'knew', 'wonder', 'ask')) and not (w == 'when' and p == 'me'):
                add('indir_q', i, e)
        if w in ('if', 'whether') and (p in ('wonder', 'wondering', "wonderin'", 'know', 'knows', 'knew', 'see', 'ask', 'asked', 'sure', 'tell', 'care', 'matter') or p in OBJ and at(i - 2) in ('ask', 'asked', 'tell', 'asking')) and v1: add('if_whether', i, e); hit.pop('if_real', None)
        elif w == 'whether': add('if_whether', i, e)
        if w in ('how', 'where', 'who', 'when') and x == 'to' and verb(y): add('wh_to', i, i + 2)
        if w == 'how' and s and (adj(x) or x in ('much','sweet')) and '?' not in t and (e == i + 1 or at(i + 2) in SUBJ | DET): add('how_ex', i, e)
        if w == 'how' and x == 'come' and y and y not in P: add('how_come', i, i + 1)
        # inversion
        if s2 and w in ('never', 'seldom', 'rarely', 'hardly', 'nowhere', 'little', 'not') and '?' not in t[i:]:
            for k in range(i + 1, min(n, i + 5)):
                if at(k) in P: break
                if at(k) in ('have', 'has', 'had', 'did', 'do', 'does', 'was', 'were', 'will', 'would', 'could', 'can', 'should', 'is', 'am') and at(k + 1) in SUBJ | {'the', 'my'} and (w != 'not' or at(i + 1) in ('once', 'a', 'since', 'until', 'only', 'one')) and k - i <= (1 if w not in ('not','never') else 4): add('inv_neg', i, k + 1); break
                if at(k) in SUBJ: break
        if s2 and w == 'only':
            for k in range(i + 1, min(n - 1, i + 7)):
                if at(k) in ('did', 'do', 'does', 'can', 'could', 'will', 'would', 'was', 'have') and at(k + 1) in SUBJ and at(i + 1) in ('then', 'when', 'now', 'after', 'if', 'by', 'in', 'once'): add('inv_only', i, k + 1); break
        if w in ('so', 'neither', 'nor') and x in AUXS - {"'s", "'m", "'re", "'ll", "'d", "'ve"} and y in SUBJ | {'the', 'my'} and '?' not in t[i:] and (w != 'so' or at(i + 3) in P + '' or i + 3 >= n): add('inv_so', i, i + 2)
        if s2 and w in ('here', 'there') and x in ('comes', 'come', 'goes', 'go', 'stands', 'lies') and y not in ('for', '') or s2 and w in ('down', 'up', 'out', 'in', 'away', 'along', 'off') and x in ('came', 'comes', 'goes', 'went', 'falls', 'fell') and y in DET | SUBJ: add('inv_here', i, i + 2)
        if s and w == 'had' and x in SUBJ and pp(at(skip(i + 2))) and '?' not in t[i:] or s and w == 'were' and x in SUBJ and '?' not in t[i:] and n > 3 and y in ('to','a','the','not','in') or s and w == 'should' and x in SUBJ and verb(y) and '?' not in t[i:] and ',' in t[i:]: add('inv_if', i, i + 2)
        if s2 and w == 'may' and (x in SUBJ | {'the', 'your', 'my', 'god', 'all'}) and '?' not in t[i:]: add('inv_may', i, e); hit.pop('might', None)
        if s2 and (w == "ain't" or w == 'do' and x == "n't") :
            k = i + (1 if w == "ain't" else 2)
            if at(k) in ('nobody', 'no', 'nothing') and (at(k) == 'no' and at(k + 1) in ('one',) or at(k) == 'nobody') and at(k + 1): add('inv_aint', i, k)
        # it
        if w == 'it' and x in ("'s", 'is', 'was', "'ll", "ain't", 'will', 'would', "'d", 'gets', 'feels', 'seems', 'be'):
            k = i + 2
            while at(k) in ADV | {'be', 'so', 'too', 'much', 'pretty', 'kinda', 'very', 'getting', "gettin'", 'a', 'such'}: k += 1
            if (adj(at(k)) or at(k) in ITADJ or at(k) in ('easy', 'hard', 'time')) and at(k) not in ('about','meant'):
                if at(k + 1) == 'to' and verb(at(k + 2)) or at(k + 1) == 'for' and at(k + 3) == 'to': 
                    if 'too_to' not in hit: add('it_to', i, k + 2)
                elif at(k + 1) in SUBJ and subj_at(t, k + 1) and at(k) in ITADJ - {'time'}: add('it_that', i, e)
        if w in ('make', 'makes', 'made', 'making', 'find', 'found', "makin'") and x == 'it':
            k = skip(i + 2)
            while at(k) in ('so', 'too', 'very', 'real'): k += 1
            if adj(at(k)) and (at(k + 1) == 'to' and verb(at(k+2)) or at(k + 1) == 'for'): add('make_it_to', i, k + 2)
        if w == 'it' and (x in ('takes', 'took') or x in ("'ll", "'d", 'will', 'would', "ain't", 'do') and (y == 'take' or at(i+3)=='take')) and 'to' in t[i + 2:e + 1]: add('it_takes', i, e)
        if w == 'it' and p not in ('all', 'what', 'than', 'as') and (x in ('seems', 'seemed') or x in ('looks', 'sounds') and y == 'like') or s and w in ('seems','looks') and x in ('like','that'): add('it_seems', i, i + 2)
        # to + verb
        if w == 'to' and verb(x) and forms(x)[2] != '명사' and p:
            if p in TOADJ and not (hit.get('it_to') or hit.get('too_to')): add('to_adj', i - 1, i + 1)
            elif p == 'enough' or at(i - 2) == 'enough': add('enough_to', i - 1, i + 1)
            elif p == 'about' and at(i-2) in BE | BEP | {"'s"} | ADV: add('about_to', i - 1, i + 1)
            elif p == 'not': add('not_to', i - 1, i + 1)
            elif p in ('seem', 'seems', 'seemed', 'appear') or p == 'out' and at(i - 2) in ('turned', 'turns'): add('to_seem', i - 1, i + 1)
            elif (p in TONOUN or noun(p) and at(i - 2) in DET - {'that'} and p not in THINK) and p not in ('need', 'love', 'like') and not (p in OBJ | {'one', 'someone', 'somebody'} and at(i - 2) in ('want', 'need', 'tell', 'ask', 'get', 'wants', 'needs')) and not hit.get('it_takes'): add('to_noun', i - 1, i + 1)
            elif any(z in ('go', 'went', 'come', 'came', 'here', 'stay', 'live', 'back', 'fight', 'run', 'try') for z in (p, at(i - 2))) and p not in ('try', 'used') : add('to_purp', i, e)
        if w == 'to' and x == 'have' and pp(y) and y not in ('hurt',) and p not in ('used', 'going'): add('to_have', i, i + 2)
        # -ing
        if ing(w):
            if s2 and p not in ('so',) :
                ob = end(t, i); vb = next((k for k in range(i + 1, ob + 1) if (at(k) != "'s" or at(k - 1) in OBJ and k > i + 1) and not any(z in ('when','if','that','who','while','where') for z in t[i:k]) and at(k) in ('is', "'s", 'was', 'makes', 'feels', 'ai', "ain't") and (at(k-1) not in (SUBJ - ({'you', 'it'} if at(k) != 'ai' and k - 1 == i + 1 else set())) | {'that', 'what', 'who', 'there', 'where'})), None)
                if vb and vb - i <= 6: add('ger_subj', i, vb)
                elif at(ob + 1) == ',' and subj_at(t, ob + 2) and x and w not in ('going', "goin'"): hit.pop('ger_subj', None); add('pc_ing', i, ob)
            elif p in GERV and p not in ('like',) or p == 'like' and at(i - 2) in SUBJ | {"n't", 'really'}: add('ger_obj', i - 1, i)
            elif p in PREP - {'like', 'when', 'while', 'in', 'on', 'at', 'with'} or p in ('in', 'at', 'on', 'with') and x in OBJ | DET and p != 'on': add('ger_prep', i - 1, i)
            elif p in ('while', 'when'): add('pc_ing', i - 1, i)
            elif p in OBJ and at(i - 2) in SENSE: pass
            elif noun(p) and at(i - 2) in DET | {'the', 'of'} and p not in ('time',) and at(i - 3) not in ('with',) and at(i-3) not in SENSE | {'got', 'keep', 'get'} and not any(z in ('is', 'are', "'s") for z in t[max(0, i - 3):i]): add('n_ing', i - 1, e)
            if at(i - 3) == 'with' and at(i - 2) in DET and noun(p): add('with_o', i - 3, i)
        if pp(w) and (w in IRR or w in ('made','lost','left','built','caught','found','held','torn','closed','filled','called','covered','painted','wrapped','locked','buried','written','crossed','tied')) and noun(p) and at(i - 2) in DET | {'of', 'full'} and x in ('in', 'by', 'of', 'from', 'on', 'with', 'for', 'to', 'up', 'down', 'like', 'inside') and at(i-3) != 'with' and not past(w): add('n_pp', i - 1, e)
        if w == 'with' and x in DET and noun(y) and (pp(at(i + 3)) and at(i+3) not in ('had','said','come','put') or at(i + 3) in ('open', 'down', 'up', 'on', 'out', 'off', 'wide')): add('with_o', i, i + 3)
        if s and pp(w) and not (past(w) and not (w.endswith('ed') or w in ('lost','caught','left','stuck','made','held','torn'))) and x in ('in', 'by', 'on', 'with', 'from', 'up', 'between', 'to', 'like', 'inside', 'down', 'out') and w not in ('come', 'run', 'put', 'been', 'gone', 'cut', 'let', 'hit', 'shut', 'set', 'got', 'used'):
            ob = end(t, i)
            if at(ob + 1) == ',' and subj_at(t, ob + 2): add('pc_pp', i, ob)
        if w == 'having' and pp(at(skip(i + 1))) and x not in ('a',): add('having_pp', i, i + 1)
        # verb + somebody + ...
        if w in SENSE and (x in OBJ or x in DET - {'that'} and noun(y)):
            k = i + 2 if x in OBJ else i + 3
            if ing(at(k)): add('see_ing', i, k)
            elif verb(at(k)) and forms(at(k))[2] == '동사' and x not in ('it',) : add('see_do', i, k)
        if w in ('help', 'helps', 'helped') and x in OBJ and (verb(y) or y == 'to'): add('help_do', i, i + 2)
        if w in ('get', 'got', 'gets') and x in OBJ and not x.startswith(('some', 'any', 'every', 'no')) and y == 'to' and verb(at(i + 3)): add('get_to', i, i + 3)
        if w in ('get', 'got', 'have', 'had', 'getting') and (x in DET - {'that', 'no'} and noun(y) and pp(at(i + 3)) and at(i + 3) not in ('left', 'made', 'put','had') and at(i+3) not in SUBJ): add('have_pp', i, i + 3)
        if w in ('make', 'makes', 'made', 'making', "makin'", 'keep', 'keeps', 'kept', 'drive', 'drives', 'driving', 'leave', 'left', 'turn', 'set') and (x in OBJ) and (adj(at(skip(i + 2))) or at(i + 2) in ('so',) and adj(at(i + 3))) and 'make_do' not in hit and 'make_it_to' not in hit and at(i + 2) not in ('my','one','back'): add('make_adj', i, i + 2)
        if w in ('give', 'gave', 'gives', 'show', 'showed', 'tell', 'told', 'bring', 'brought', 'buy', 'bought', 'send', 'sent', 'giving', "givin'", 'teach', 'lend') and x in OBJ - {'it'} and (y in DET - {'that'} or y in ('something', 'everything', 'love', 'one', 'all', 'more', 'nothing', 'anything', 'time') or noun(y) and not verb(y)): add('give_oo', i, i + 2)
        if w in LINK and p not in ('the', 'a', 'to' if w == 'like' else '') and (adj(x) or x in ('so', 'too', 'a') and adj(y) and x != 'a') and 'get_pp' not in hit and x not in ('back', 'right', 'one', 'like', 'ready' if w == 'x' else '', 'down') and not (w in ('go', 'goes', 'going', "goin'", 'went', 'turn', 'turned', 'gone') and x not in ('crazy', 'insane', 'mad', 'wrong', 'cold', 'blind', 'blue', 'red', 'wild')) and not (w in ('got', 'get') and noun(at(i + 2)) and w == 'got'): add('link_adj', i, i + 1)
        # tense
        if w in ('will', "'ll", 'would', "'d", 'could', 'should', 'might', 'must', 'may', 'can', 'gonna'):
            k = skip(i + 1); k = k + 1 if at(k) in SUBJ else k; k = skip(k)
            if at(k) == 'be':
                j = skip(k + 1)
                if ing(at(j)) and w in ('will', "'ll", 'gonna') and at(j) not in C.ADJING: add('will_ing', i, j)
                elif pp(at(j)) and at(j) not in C.ADJPP and at(j) not in ('there', 'come', 'read', 'set', 'let'): add('modal_pass', i, j); hit.pop('passive', None)
            if at(k) == 'have' and pp(at(skip(k + 1))) and w in ('will', "'ll"): add('will_have', i, k + 1)
            if w == 'must' and at(k) == 'be' and not (pp(at(k + 1)) and at(k + 1) not in C.ADJPP): add('must_be', i, k); hit.pop('must', None)
        if w in ('had', "'d") and at(skip(i + 1)) == 'been' and ing(at(skip(i + 1) + 1)): add('had_ing', i, skip(i + 1) + 1); hit.pop('past_perf', None)
        if w in ('have', 'has', "'ve") and at(skip(i + 1)) == 'been':
            j = skip(skip(i + 1) + 1)
            if pp(at(j)) and at(j) not in C.ADJPP: add('have_been_pp', i, j); hit.pop('passive', None)
        if w in ("'ve", 'have', 'has', "'s") and x == 'got' and y not in ('to',) and not (w == "'s" and p not in SUBJ): add('have_got', i, i + 1)
        # modals and lists
        if w in ('need', 'needs', 'needed') and x == 'to': add('need_to', i, i + 1)
        if w in ('do', 'does', 'did') and x == "n't" and y == 'have' and at(i + 3) == 'to': add('not_have_to', i, i + 3); hit.pop('have_to', None)
        if w == 'able' and x == 'to': add('able_to', i, i + 1)
        if w in ("'d", 'would') and x in ('like', 'love') and y == 'to': add('would_like', i, i + 2); hit.pop('would', None)
        if w == 'shall': add('shall', i, i)
        if w == 'ought' or w == 'oughta': add('ought', i, i + 1)
        if w in ('may', 'might') and x == 'as' and y == 'well': add('as_well', i, i + 2); hit.pop('might', None)
        if w == 'if' and x == 'only' and y not in ('in', 'for', ''): add('if_only', i, i + 1)
        if w == 'unless': add('unless', i, e)
        if w == 'if' and x == 'it' and y in ('was', 'were') and at(i + 3) in ("n't", 'not') and at(i + 4) == 'for': add('if_werent', i, i + 4)
        # conjunctions
        if w == 'while' and p not in ('a', 'little', 'long', 'the') and v1: add('while_cl', i, e)
        if w == 'since' and v1: add('since_cl', i, e)
        if w in ('before', 'after') and v1 and p not in BE: add('before_cl', i, e)
        if (w == 'time' and p in ('every', 'each', 'next', 'last', 'first') or w in ('moment', 'minute', 'second', 'day', 'night') and p in ('the', 'every')) and x in SUBJ and v1 and not (p == 'the' and at(i-2) in ('for', 'to', 'of')): add('time_cl', i - 1, e); hit.pop('rel_omit', None)
        if w in ('though', 'although') and p not in ('even', 'as') and x and x not in P: add('though', i, i)
        if w == 'as' and p not in ('long', 'much', 'soon', 'far', 'good', 'well', 'same', 'such') and x in SUBN | {'the', 'my', 'your'} and v1 and not any(z == 'as' for z in t[max(0, i - 4):i]) and at(e) not in ('be', 'can') and not adj(p): add('as_cl', i, e)
        if w == 'once' and v1 and p not in ('at', 'only', 'more', 'for', 'was') and (s2 or n > 5 and at(i-1) not in SUBJ | AUXS): add('once_cl', i, e)
        if w == 'by' and x == 'the' and y == 'time': add('by_time', i, i + 2)
        if w == 'either' and 'or' in t[i:e + 1] or w == 'neither' and 'nor' in t[i:]: add('either', i, e)
        if w == 'not' and x in ('only', 'just') and 'but' in t[i:]: add('not_only', i, n - 1)
        if s and verb(w) and w in C.VB | {'hold', 'open', 'pick'} and w not in ('love', 'baby', 'dream','do', 'fight', 'need', 'want', 'know') and ('and' in t[i:] or 'or' in t[i:]):
            k = next(k for k in range(i, n) if t[k] in ('and', 'or'))
            if at(k + 1) in SUBJ and at(k + 2) in ("'ll", 'will', 'might', 'can'): add('imp_and', i, k + 2)
        # comparison
        er = lambda z: forms(z)[0] == '비교급' or z in ('better', 'more', 'less', 'worse', 'later')
        if w in ('much', 'even', 'far', 'way') and er(x) and not (x == 'more' and w == 'much' and at(i+2) in ('', 'to') and False) and p not in ('how',): add('much_er', i, i + 1)
        if er(w) and x == 'and' and y == w: add('er_er', i, i + 2)
        if (forms(w)[0] == '최상급' or w in ('best', 'worst', 'most', 'first', 'only')) and x != 'ever' and any(at(k) == 'ever' and any(z in SUBJ for z in t[max(i, k - 3):k]) for k in range(i, e + 1)) : add('best_ever', i, e)
        if w == 'than' and x == 'ever': add('than_ever', i, i + 1)
        if w == 'such' and x in ('a', 'an'): add('such_a', i, i + 1)
        # negation
        if w == 'anymore' or w == 'no' and x == 'longer' or w == 'any' and x == 'more' and y in P + '' or w == 'no' and x == 'more' and (y == '' or y in P) and any(z in ("n't", 'not', "ain't", 'never') or z in SUBJ for z in t[:i]): add('no_longer', i, i + 1)
        if w == 'nothing' and x == 'but': add('nothing_but', i, i + 1)
        if w in ('hardly', 'barely', 'scarcely'): add('hardly', i, i)
        if w in ('not', "n't") and x in ('all', 'every', 'everybody', 'everyone', 'everything', 'always') and not (x == 'all' and y in ('that','the') and False): add('not_all', i, i + 1)
        if w == 'without' and any(at(k) in ('can', 'could') and "n't" in t[k:i] for k in range(i)): add('cant_without', 0, e)
        if w == 'nor': add('nor', i, i)
        # spoken
        if w == 'been' and p in SUBJ and p not in ('it',) and at(i - 2) not in AUXS and '?' not in t: add('been_drop', i - 1, i)
        if w == 'at' and p in SUBJ and at(i - 2) == 'where': add('where_at', i - 2, i)
        if w == 'was' and p in ('you', 'we', 'they') and at(i - 2) not in ('of', 'between', 'with', 'for', 'to', 'and'): add('was_we', i - 1, i)
        if w == 'got' and p in SUBJ and (x in ('a', 'an', 'no', 'the', 'my', 'your', 'this', 'nothing', 'something', 'everything', 'that', 'all', 'so', 'you') and not (x in ('that','all') )) and at(i+2) not in ('feeling',"feelin'"): add('got_have', i, i)
    if 'best_ever' in hit: [hit.pop(k, None) for k in ('superl', 'rel_omit', 'rel_obj')]
    if 'rel_when' in hit: hit.pop('when_cl', None)
    if 'much_er' in hit or 'er_er' in hit: hit.pop('compar', None)
    if 'have_been_pp' in hit: hit.pop('perf', None); hit.pop('passive', None)
    if 'what_if' in hit: hit.pop('if_real', None)
    if 'even_if' in hit: hit.pop('though', None)
    if 'inv_aint' in hit: hit.pop('dbl_neg', None); hit.pop('aint', None)
    if 'inv_may' in hit: hit.pop('might', None)
    if 'cant_stop' in hit: hit.pop('ger_obj', None)
    if 'if_only' in hit: hit.pop('if_real', None); hit.pop('if_past', None)
    if 'must_be' in hit: hit.pop('must', None)
    if 'see_ing' in hit: hit.pop('see_do', None)
    return hit
