"""Step 7: report/overrides.json, Korean part (manual fixes + JUNK drops). Agent outputs untouched."""
import csv, json, os
R = 'D:/dev/dict_sources/review'
p = f'{R}/report/overrides.json'
ov = json.load(open(p, encoding='utf-8')) if os.path.exists(p) else {}
ko = {}
for row in csv.DictReader(open(f'{R}/report/ko_words_all.tsv', encoding='utf-8'), delimiter='\t'):
    if 'JUNK' in (row['note'] or ''):
        ko[row['word']] = {'action': 'drop_card', 'why': 'JUNK: ' + row['note'][:120], 'batch': row['batch']}
MAN = {
    '깊이': {'action': 'set', 'card': ['deeply', 'depth', 'profoundly'], 'why': 'lyrics use the adverb (deeply) far more than the noun'},
    '그리': {'action': 'set', 'card': ['so', 'that way', 'not that', 'there'], 'why': 'basic meaning first; "not that" only in 그리 ~지 않다'},
    '마주치다': {'action': 'set', 'card': ['meet eyes', 'bump into', 'collide', 'encounter'], 'why': 'lyrics: 눈이 마주치다 / run into someone; collide is rare'},
    '개비': {'action': 'set', 'card': ['piece', 'sliver'], 'why': '"Gabby" is a name from one song, not a meaning'},
    '을': {'action': 'drop_card', 'why': 'object particle: grammar, not a card meaning'},
    '를': {'action': 'drop_card', 'why': 'object particle: grammar, not a card meaning'},
    '라고': {'action': 'drop_card', 'why': 'quoting particle: grammar'},
    '에는': {'action': 'drop_card', 'why': 'particle; lyric is 에다 (cut), analyzer misread'},
    '며': {'action': 'drop_card', 'why': 'connective ending -며: grammar (flagged in run 13:50)'},
    '들': {'action': 'set', 'card': ['field'], 'why': 'plural 들 is grammar; analyzer should attach it to the noun'},
    # 2026-12-22: found by running the analyzer tests on the reviewed dictionary
    '기대': {'action': 'set', 'card': ['expectation', 'hope'], 'why': '"hope" is the 기대를 걸다 sense; without it the analyzer reads 기대 as 기대다'},
    '아': {'action': 'set', 'card': ['ah', 'oh', 'wow', 'aha'], 'why': '"oh no" made 안 (not) read as 아 + ㄴ in "말도 안 돼"'},
}
ko.update(MAN)
ov['ko_words'] = ko
ov.setdefault('_readme', 'Fixes on top of out/<task>/ results (agent outputs untouched). action: drop_card | set (card = new meaning list, in order).')
json.dump(ov, open(p, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
print(len(ko), 'ko_words overrides')
