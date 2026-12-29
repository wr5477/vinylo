"""EJDict's wording ("〈C〉(感情の中心をなす)『心』,気持ち") as a card shows it (心、気持ち)."""
import re

# notes about grammar or spelling, not meanings
_NOTE = re.compile(r'過去形|過去分詞|現在分詞|の複数|複数形|三人称|3人称|比較級|最上級|縮約|短縮形|の略|略$|[=＝]|の変形|と同じ|つづり|綴り|省略|所有格|の別|副詞\[?句|とも書く')


def _synonyms(m):
    if _NOTE.search(m):
        return []
    for _ in range(3):  # nested notes
        m = re.sub(r'《[^《》]*》|〈[CU]〉|\[[^\[\]]*\]|\([^()]*\)', '', m)
    m = re.sub(r'〈[^〈〉]*〉', '…', m.replace('『', '').replace('』', ''))
    out = []
    for p in re.split(r'[,;，、；]', m):
        p = p.strip(' 。.・:')
        p = re.sub(r'^(…(を|に|が|の|と|から|で|へ|は|について|に対する|に対して)?)+', '', p).strip()
        p = re.sub(r'^(を|が)(?=[一-鿿ァ-ヺ])', '', p)
        if p and not re.search(r'[…A-Za-z〈〉《》()\[\]{}:~～"\d]', p) and re.search(r'[ぁ-ヺ一-鿿]', p) and p not in out:
            out.append(p)
    return out


def senses(entry):
    """An entry of @langle/en-ja, [headline sense, [sense, …]] -> [[synonym, …], …], none said twice."""
    out, seen = [], set()
    for s in [entry[0], *entry[1]]:
        t = [x for x in _synonyms(s) if x not in seen]
        if t:
            seen |= set(t)
            out.append(t)
    return out


def meanings(entry):
    """The first three senses, each with one or two short synonyms."""
    out = []
    for s in senses(entry):
        m = s[0]
        if len(s) > 1 and len(m) + len(s[1]) <= 16:
            m += '、' + s[1]
        if len(m) <= 28:
            out.append(m)
    return out[:3]
