"""Step 7: report/overrides.json, English words part (JUNK drops + manual fixes). Agent outputs untouched.

    python -I -X utf8 tools/make_overrides_en.py      (after tools/report_en.py)
"""
import csv, json, os
R = 'D:/dev/dict_sources/review'
p = f'{R}/report/overrides.json'
ov = json.load(open(p, encoding='utf-8')) if os.path.exists(p) else {}

# JUNK-flagged words whose card is still useful to an English learner: keep the reviewed card.
KEEP_JUNK = {'con', 'ahh', 'ohh', 'oooh', 'whoo', 'mmh', 'mmmm', 'yai', 'dum', 'ie', 'viva',
             'rushin', 'weddin', 'likin', 'usin', 'boi', 'daytrip', 'stickwitu', 'bah', 'har'}
en = {}
for row in csv.DictReader(open(f'{R}/report/en_words_all.tsv', encoding='utf-8'), delimiter='\t'):
    if 'JUNK' in (row['note'] or '') and row['word'] not in KEEP_JUNK:
        en[row['word']] = {'action': 'drop_card', 'why': 'JUNK: ' + row['note'][:120], 'batch': row['batch']}
S = lambda card, why: {'action': 'set', 'card': card, 'why': why}  # noqa: E731
MAN = {
    # JUNK-flagged but a real meaning in lyrics
    'u': S(['너'], 'u = you in lyrics; flagged JUNK but the card is useful'),
    'ta': S(['고마워'], 'British "thanks"'),
    'git': S(['멍청이'], 'British slang; real meaning'),
    'tha': S(['그'], 'tha = the'),
    'sup': S(['안녕', '무슨 일이야'], "sup = what's up"),
    'nev': S(['절대 ~않다'], 'nev = never'),
    'cu': S(['나중에 봐'], 'cu = see you'),
    'meh': S(['별로인'], 'English interjection; "나의" is wrong'),
    # first meaning / wording fixes
    'hoe': S(['헤픈 여자', '괭이'], 'lyrics: slang for a woman (insult); "여자" alone hides that it is an insult'),
    'goodbye': S(['안녕', '작별 인사'], 'basic greeting meaning was dropped'),
    'block': S(['막다', '구역', '덩어리', '방해하다'], '"덩어리" first is not the basic meaning in lyrics'),
    'track': S(['노래', '길', '자국', '추적하다'], 'lyrics: track = song; "자국" first is odd'),
    'flex': S(['뽐내다', '몸을 풀다'], 'lyrics use flex = show off'),
    'g': S(['친구', '갱스터', '알파벳 지'], 'lyrics: "my G" = friend; "진짜 사나이" is odd'),
    'below': S(['아래에'], 'duplicate gloss (~ 아래에 / 아래에)'),
    'oooo': S(['오'], 'gloss was the grammar label 감탄사'),
    'fag': S(['동성애자 비하어', '담배'], 'lyrics use it as a slur; card showed only 담배'),
    'faggot': S(['동성애자 비하어'], 'gloss too long'),
    'takin': S(['가져가다', '잡다'], "takin' = taking; show the verb"),
    'actin': S(['행동하다', '연기하다'], "actin' = acting; show the verb"),
    'askin': S(['묻다', '부탁하다'], "askin' = asking; show the verb"),
    'checkin': S(['확인하다', '체크인'], "checkin' = checking"),
}
en.update(MAN)
ov['en_words'] = en
# en_idioms: fixes found by running the phrase matcher (en_phrases.py export) on the reviewed dictionary
ei = ov.setdefault('en_idioms', {})
ei['call on'] = {'action': 'hold', 'why': 'matches "call me on my cell phone"; lines mostly literal (reviewer note)'}
ei['look up'] = {'action': 'set_x', 'x': ['at', 'to', 'into', 'and', 'from'],
                 'why': '"in" blocked "look it up in the book" (찾아보다)'}
ei['by the way'] = {'action': 'set_x', 'x': ['she', 'he', 'they', 'it', 'the', 'his', 'her'],
                    'why': 'the comma is not seen: "By the way, I love you" was blocked by "i"'}
json.dump(ov, open(p, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
print(len(en), 'en_words overrides', sum(v['action'] == 'drop_card' for v in en.values()), 'drops')
