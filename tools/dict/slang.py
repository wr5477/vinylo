"""Slang and new words young Koreans (MZ) and English speakers use, for the word cards.

    python -I slang.py <ko_en.json.gz> <en_ko.json.gz> <wikt_ko_index.json.gz> <key file>[,...] <work dir>

Korean: every Wiktionary word tagged slang / Internet / neologism the dictionary lacks (no AI), then
Gemini is asked for current slang by topic (K-pop fandom, SNS, 줄임말, feelings, food, dating,
school and work, games). English: Gemini lists Gen Z slang; new words are added, and a slang sense
is added to a word the dictionary has (slay, cap, tea) when its meanings miss it.

Writes ko/slang_words.json ({lemma: [pos, [English], source]}, read by ko/build_ko_dict.py) and
slang_words_en.json ({word: entry}, read by build_card_dict.py) next to this script. Answers are
kept in <work>/slang_*.jsonl so a rerun asks only what is missing. Keys are never printed.
"""
import gzip, json, os, re, sys, time, urllib.error, urllib.request

ko_path, en_path, wikt_path, key_files, work = sys.argv[1:6]
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(here, 'ko'))
from ko_analyze import KoDict

sys.stdout.reconfigure(encoding='utf-8')
KEYS = [open(k, encoding='utf-8').read().strip() for k in key_files.split(',')]
MODEL = 'gemini-3.5-flash-lite'
kd = KoDict(ko_path)
en = json.load(gzip.open(en_path, 'rt', encoding='utf-8'))
wk = json.load(gzip.open(wikt_path, 'rt', encoding='utf-8'))


def ask(system, prompt):
    body = {'systemInstruction': {'parts': [{'text': system}]},
            'contents': [{'role': 'user', 'parts': [{'text': prompt}]}],
            'generationConfig': {'maxOutputTokens': 20000, 'responseMimeType': 'application/json',
                                 'thinkingConfig': {'thinkingLevel': 'low'}}}
    for attempt in range(8):
        key = KEYS[attempt % len(KEYS)]
        req = urllib.request.Request(f'https://generativelanguage.googleapis.com/v1beta/models/{MODEL}:generateContent',
                                     data=json.dumps(body).encode(), headers={'x-goog-api-key': key, 'content-type': 'application/json'})
        try:
            with urllib.request.urlopen(req, timeout=180) as r:
                j = json.load(r)
            return json.loads(''.join(p.get('text', '') for p in j['candidates'][0]['content']['parts']))
        except urllib.error.HTTPError as e:
            print(f'  HTTP {e.code}, retrying', flush=True)
            time.sleep(10 if e.code != 429 else 30)
        except Exception as e:
            print(f'  {type(e).__name__}, retrying', flush=True)
            time.sleep(5)
    return {}


def cached(name, system, prompt):
    path = f'{work}/slang_{name}.json'
    if os.path.exists(path):
        return json.load(open(path, encoding='utf-8'))
    got = ask(system, prompt)
    if got:  # an empty answer (the model was busy) is asked again next run
        json.dump(got, open(path, 'w', encoding='utf-8'), ensure_ascii=False, indent=0)
    return got


# ---- Korean -------------------------------------------------------------------
ko = {}
for w, es in wk.items():
    if w in kd.e:
        continue
    for pos, gl, form_of, tags in es:
        if set(tags) & {'slang', 'Internet', 'neologism'} and gl and pos in ('noun', 'verb', 'adj', 'adv', 'intj'):
            p = {'noun': 'n', 'verb': 'v', 'adj': 'adj', 'adv': 'adv', 'intj': 'int'}[pos]
            if p in ('v', 'adj') and not w.endswith('다'):
                continue
            ms = [g for g in gl if not re.search(r'(?i)\bof\b.*\b(form|spelling|contraction|short)\b|^(alternative|short|contraction)', g)][:3]
            if ms:
                ko[w] = [p, ms, 'Wiktionary']
                break
n_wikt = len(ko)

KO_SYSTEM = '''You list Korean slang and new words for a Korean-English learner's dictionary used with K-pop lyrics and Korean social media.
Return only real words people in their teens to thirties (MZ generation) actually use in 2015-2026, in Hangul (no 초성 abbreviations like ㅇㅈ, no English letters).
For each give the dictionary form: verbs and adjectives end in 다 (킹받다, 웃프다), nouns as they are.
Respond only with JSON: {"word": {"pos": "n|v|adj|adv|int", "m": ["1 to 3 short English meanings"]}, ...}.'''
TOPICS = ['K-pop fandom and idol culture (최애, 입덕, 덕질, 직캠, 본진, 성덕, 컴백, 막내온탑)',
          'internet and SNS slang (인싸, 아싸, 짤, 핵인싸, 어그로, 플렉스)',
          'shortened words and acronyms written in Hangul (알잘딱깔센, 중꺾마, 갑분싸, 별다줄, 스불재, 점메추)',
          'feelings and reactions (킹받다, 현타, 억까, 오지다, 찢었다, 실화냐 as words)',
          'food, cafes and shopping (존맛탱, 단짠, 꿀조합, 내돈내산, 가성비, 가심비)',
          'dating and friendship (썸, 썸타다, 밀당, 남사친, 금사빠, 모솔, 환승연애)',
          'school, work and lifestyle (갓생, 월루, 칼퇴, 소확행, 워라밸, 꾸안꾸, 오운완)',
          'games and streaming (버프, 너프, 캐리, 트롤, 고인물, 뉴비, 국룰)',
          'appearance and style (얼짱, 존잘, 존예, 꾸꾸꾸, 힙하다, 댕청하다)',
          'praise, insults and exaggeration used jokingly (개이득, 개꿀, 레전드, 역대급, 띵작, 극혐)']
# well-known words the topic lists may miss: asked by name
MUST = '''억까 오운완 댕댕이 썸타다 최애 차애 본진 덕후 성덕 탈덕 덕메 꾸꾸꾸 존버 존버하다 핵노잼 노잼 꿀잼 개꿀잼 혼밥 혼술 혼코노
갓성비 TMI 짤 짤방 움짤 인증샷 셀카 셀피 먹방 쿡방 겜방 브이로그 손절 손절하다 읽씹 안읽씹 갠톡 단톡 단톡방 프사 상메 카톡
어쩔티비 저쩔티비 킹정 인정 킹갓 갓벽 레게노 오지다 지리다 쩐다 찢었다 미쳤다 실화냐 에바 에바하다 뇌절 뇌절하다 어그로 관종
인싸 아싸 핵인싸 마상 멘탈 쿠크다스멘탈 유리멘탈 금쪽이 킹받네 개웃기다 웃프다 할많하않 알빠노 너만아는 뉴비 고인물 국룰
점심메뉴 MBTI 엠비티아이 극I 극E 파워J 파워P 대문자 소문자 잼민이 급식 급식체 아재 아재개그 꼰대 라떼 라떼는 젊꼰 MZ 엠지
얼죽아 얼죽코 맵부심 맵찔이 단짠단짠 겉바속촉 꾸덕꾸덕 존맛 JMT 혜자 혜자롭다 창렬 창렬하다 오마카세 소확행 탕진잼 시발비용
월급루팡 칼퇴근 워라밸 퇴사각 출근각 각 각이다 핵심 팩폭 팩트폭력 사이다 고구마 답정너 별다줄 비담 비주얼 센터 막내 맏형
리즈 리즈시절 흑역사 역주행 음방 음원 차트인 1위 초동 굿즈 포카 앨포 폴꾸 다꾸 탑꾸 응원봉 팬싸 영통팬싸 팬미팅 콘서트
덕밍아웃 일코 머글 입덕부정기 스밍 총공 조공 서포트 홈마 직찍 짤줍 떡밥 떡상 떡락 존잘 존예 훈남 훈녀 냉미남 여신 남신'''.split()
ask_these = [w for w in MUST if re.fullmatch(r'[\uac00-\ud7a3]+', w) and w not in kd.e]
got = cached('ko_must', KO_SYSTEM, 'Give entries for exactly these words (skip any that is not slang or a new word): ' + ' '.join(ask_these))
for w, e in (got or {}).items():
    if isinstance(e, dict) and e.get('m') and w not in kd.e and re.fullmatch(r'[\uac00-\ud7a3]{1,10}', w):
        p = e.get('pos') if e.get('pos') in ('n', 'v', 'adj', 'adv', 'int') else 'n'
        if p in ('v', 'adj') and not w.endswith('다'):
            p = 'n'
        ko.setdefault(w, [p, [str(m).strip() for m in e['m'] if str(m).strip()][:3], 'AI'])
for i, topic in enumerate(TOPICS):
    got = cached(f'ko_{i}', KO_SYSTEM, f'List 120 different Korean slang words about: {topic}. Include the examples if they fit.')
    for w, e in (got or {}).items():
        if not isinstance(e, dict) or not re.fullmatch(r'[가-힣]{1,10}', w) or not e.get('m'):
            continue
        p = e.get('pos') if e.get('pos') in ('n', 'v', 'adj', 'adv', 'int') else 'n'
        if p in ('v', 'adj') and not w.endswith('다'):
            p = 'n'
        if w in kd.e or w in ko:
            continue
        ko[w] = [p, [str(m).strip() for m in e['m'] if str(m).strip()][:3], 'AI']
json.dump(ko, open(os.path.join(here, 'ko', 'slang_words.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=0, sort_keys=True)
print(f'Korean: {n_wikt} from Wiktionary, {len(ko) - n_wikt} from AI')

# ---- English ------------------------------------------------------------------
EN_SYSTEM = '''You list English slang for an English-Korean learner's dictionary used with pop songs, TikTok and social media.
Return real slang words people use in 2015-2026 (Gen Z and millennial slang, internet slang, hip-hop slang), one word each, lowercase, letters and apostrophes only (no spaces).
For each give its slang sense in Korean.
Respond only with JSON: {"word": {"p": "명사|동사|형용사|부사|감탄사", "m": ["1 to 2 short Korean meanings of the slang sense"]}, ...}.'''
EN_TOPICS = ['Gen Z and TikTok slang (rizz, delulu, slay, bussin, sus, mid, ate, gyat, situationship)',
             'hip-hop and rap slang (drip, opps, bands, plug, goat, cap)',
             'internet slang and acronyms people say as words (lol, smh, fomo, yolo, stan, simp)',
             'dating, friends and feelings slang (ghost, bae, bestie, salty, extra, lowkey, highkey)']
en_out = {}
for i, topic in enumerate(EN_TOPICS):
    got = cached(f'en_{i}', EN_SYSTEM, f'List 100 different English slang words about: {topic}. Include the examples.')
    if i == len(EN_TOPICS) - 1:
        must = [w for w in 'sus opps bestie fomo yolo smh lol lmao bae finna periodt slay ate rizz delulu gyat mid ick ghosting vibe vibes vibing stan simp lit fire goat cap nocap bet facts tea spill shade extra basic salty lowkey highkey bussin drip sauce flex clout hater haters savage boujee bougie thicc snack woke cringe yeet ong deadass fr istg tbh ngl iykyk'.split() if w not in en]
        got = dict(got or {}, **(cached('en_must', EN_SYSTEM, 'Give entries for exactly these words: ' + ' '.join(must)) or {}))
    for w, e in (got or {}).items():
        w = w.lower()
        if not isinstance(e, dict) or not re.fullmatch(r"[a-z']{2,15}", w) or not e.get('m'):
            continue
        ms = [str(m).strip() for m in e['m'] if str(m).strip()][:2]
        if w in en:
            old = en[w].get('m') or []
            if old and not any(m in old for m in ms):
                en_out[w] = dict(en[w], m=(old[:2] + [ms[0] + ' (속어)']))
        else:
            en_out[w] = {'p': e.get('p') or '명사', 'm': ms}
json.dump(en_out, open(os.path.join(here, 'slang_words_en.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=0, sort_keys=True)
print(f'English: {sum(1 for w in en_out if w not in en)} new words, {sum(1 for w in en_out if w in en)} with a slang sense added')
