"""Cards found by a written pattern (cards.tsv, column find), on top of cards2. Pattern: alternatives ' | ', then slots split
by spaces; a slot is words split by '|', '^' = clause start, '*N' = up to N words between, '~X' = a word class."""
import re, cards as C, cards2 as D2
from cards2 import *
from cards2 import subj_at
X=[l.split('\t') for l in open(C.HERE+'/cards.tsv',encoding='utf-8').read().strip().split('\n')[1:]]
PAT={r[0]:[a.split(' ') for a in r[9].split(' | ')] for r in X if r[9] not in ('rule','later') and not r[9].startswith('from ')}
# as if and like are found by one rule and are two cards: a card 'from <card> <expression>' takes the place of that one where
# the words found fit. Tried in the order of cards.tsv.
SPLIT={}
for r in X:
    if r[9].startswith('from '): SPLIT.setdefault(r[9].split(' ')[1],[]).append((r[0],r[9].split(' ',2)[2]))
# cards the reader is sent to from each other, on top of the ones split
ALIKE=['have_to gotta had_to need_to must','each_other one_another','though even_though despite in_spite_of','as_soon_as the_moment no_sooner hardly_when','used_to be_used_to','kinda sorta','no_other nobody_like']
def related():
    g=[[a,*(i for i,_ in b)] for a,b in SPLIT.items()]+[a.split() for a in ALIKE]; out={}
    for ids in g:
        for a in ids: out.setdefault(a,[]).extend(b for b in ids if b!=a and b not in out.get(a,[]))
    return out
def split(i,t,a,b):
    """the card of the words found: like_cl for as_if at 'like I'. A word before them tells where they lack it: could never have"""
    for k in (a,max(0,a-2)):
        for v,rx in SPLIT.get(i,()):
            if re.search(rx,' '.join(t[k:b+1])): return v
        if i not in ('should_have','must_have') or re.match('should|must',t[a]): break
    return i
PU=set(',.?!;:()"')
ER_NO=set('ever never over other after together another forever under water number whether river'.split())
# plurals made by a rule: the end of the word, and the end of its base
PLURAL={'ES':(r'(s|x|z|ch|sh)es$',r'(s|x|z|ch|sh)$'),'IES':(r'ies$',r'[^aeiou]y$'),'VES':(r'ves$',r'fe?$'),'OES':(r'oes$',r'o$')}
NOT_N=set('he she it who'.split())
OF_N=set("the a an my your his her its our their these those some any no of all both two three four five six seven many few more other thousand million hundred and with like in autumn".split())
BOTH=set('kisses wishes leaves lives matches dresses touches bosses stitches lashes watches'.split())
def plural(c,t,k):
    w=t[k]; end,base=PLURAL[c]; f,b,_=forms(w); before=t[k-1] if k else ''
    if not re.search(end,w) or not re.search(base,b) or before in NOT_N: return False
    # a verb as well: kisses, he leaves
    if w in BOTH: return not takes_obj(t,k) and before in OF_N or adj(before) or ing(before)
    return '복수형' in f
# he leaves: a word in -s right after its subject, or one that is only a verb and has no noun's place
# my baby leaves me: words that are a noun as well, with somebody after them
def takes_obj(t,k):
    before=t[k-1] if k else ''
    return t[k] in BOTH and k+1<len(t) and t[k+1] in ('me','you','him','her','us','them') and before not in DET_N and not adj(before) and not ing(before)
DET_N=OF_N-set('and all both other more like in'.split())
NOUN_S=set('ties signs rides moves cues rounds promises amends thanks waves lies cuddles counters trades bows kicks compliments smiles waters upsets hopes dreams cares winds sounds senses honors keeps'.split())
NOT_BEFORE=set('me us them him you ya for up to at by on from make makes made say said'.split())
def third_s(t,k):
    w=t[k]; f,b,_=forms(w); before=t[k-1] if k else ''; after=t[k+1] if k+1<len(t) else ''
    if not w.endswith('s') or b==w or w in ('does','has','is','was',"'s"): return False
    if before in ('he','she','it','who','everybody','everyone','somebody','someone','nobody','everything','nothing','something'): return '3인칭' in f or '복수형' in f
    if before in ('never','always','just','really','still','only') and k>1 and t[k-2] in ('he','she','it','who'): return '3인칭' in f or '복수형' in f
    if takes_obj(t,k): return True
    return f.startswith('3인칭') and before not in DET_N and not adj(before) and not ing(before) and not (pp(before) or verb(before) and '명사' not in forms(before)[2]) and w not in BOTH and w not in NOUN_S and before not in NOT_BEFORE and after!='of'
def cls(c,t,k):
    w=t[k]
    if w in PU: return False
    if c=='V': return verb(w)
    if c=='ING': return ing(w)
    if c=='PP': return pp(w) and w not in C.ADJPP
    if c=='PPA': return pp(w)
    if c=='ADJ': return adj(w)
    if c=='PAST': return past(w)
    if c=='SUP': return forms(w)[0]=='최상급' or w in ('best','worst','most')
    if c=='ER': return forms(w)[0]=='비교급' and w not in ER_NO or w in ('better','worse','more','less','later')
    if c=='NOUN': return noun(w) and w not in ('one','more','matter','way','good','doubt')
    if c in PLURAL: return plural(c,t,k)
    if c=='THIRD': return third_s(t,k)
    if c=='ANY': return True
    raise ValueError(c)
def match(p,t,i):
    """last token of the match of p at i, or None"""
    def go(a,k):
        if a==len(p): return k-1
        s=p[a]
        if s=='^': return go(a+1,k) if k==0 or t[k-1] in PU or t[k-1] in ('and','but','so','oh','cause',"'cause") else None
        if s=='$': return go(a+1,k) if k>=len(t) or t[k] in PU else None
        if s[0]=='!': return None if k<len(t) and t[k] in s[1:].split('|') else go(a+1,k)
        if s[0]=='*':
            for m in range(int(s[1:])+1):
                if any(z in PU for z in t[k:k+m]) or k+m>len(t): return None
                r=go(a+1,k+m)
                if r is not None: return r
            return None
        if k>=len(t): return None
        for o in s.split('|'):
            if o=='~S':
                v=subj_at(t,k)
                if v is not None and v<=len(t):
                    r=go(a+1,v)
                    if r is not None: return r
            elif o[0]=='~' and cls(o[1:],t,k) or o==t[k]:
                r=go(a+1,k+1)
                if r is not None: return r
        return None
    return go(0,i)
DROP={'feel_like':'as_if','no_longer':'compar','it_seems':'as_if','no_sooner':'hardly inv_neg past_perf','subj_wish':'what_obj','to_be_pp':'passive modal_pass','no_ing':'there_is','nothing_like':'there_is','cant_but':'cant_stop can','because_of':'because','ever_since':'since_cl','had_to':'have_to','mean_to':'to_adj','be_likely':'to_adj','cant_wait':'can','cant_be':'can','could_never':'could','mustnt':'must must_be','request':'can could will would','why_dont':'','were_not_for':'past_perf passive inv_if','its_not_that':'that_noun','such_that':'such_a','only_if':'if_real','its_time':'','twice_as':'as_as','as_adj_as_can':'as_as','were_to':'if_past if_real','should_inv':'inv_if should','who_would':'should_have would','not_only':'','get_er':'compar','whom':'','all_of_which':'rel_prep whom','suggest_that':'that_noun','would_that':'would','thing_adj':'','one_of':'superl','ever_q':'perf','be_gone':'passive','being_pp':'passive','may_well':'might','if_ever':'if_real','to_think':'to_purp','wont_ref':'will would','how_could':'could','whats_the_point':'what_obj','tired_of':'ger_prep','remember_ing':'ger_obj','not_even':'','come_to_v':'','either':'nor','be_to':'','end_up':'ger_prep','for_to':'','prep_inv':'','so_much_for':'','hath':'','the_last_time':'time_cl','someone_else':'','nothing_but':'','as_it_were':'','cant_without':'can','would_like':'would'}
KEEP={'rel_prep':{'whom'},'all_of_which':{'whom'},'be_used_to':{'refl'},'by_self':{'refl'}}
_find2=D2.find
def find(line,prev=''):
    t=toks(line); h=_find2(line,prev)
    for k,ps in PAT.items():
        for i in range(len(t)):
            e=next((m for m in (match(p,t,i) for p in ps) if m is not None),None)
            if e is not None: h[k]=(i,min(e,len(t)-1)); break
    for a in list(h):
        for b in DROP.get(a,'').split(): h.pop(b,None)
        for b in KEEP.get(a,()): h.pop(b,None)
    if 'had_to' in h and 'be_to' in h: h.pop('be_to')
    return {split(k,t,*v[:2]):v for k,v in h.items()}
