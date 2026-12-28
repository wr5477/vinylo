# 영어 → 일본어 사전 (QA #129)

일본어로 번역한 곡에서 영어 단어를 누르면 나오는 카드의 뜻이에요. 영어 쪽(단어, 활용형, 숙어, 레벨)은
`en_ko.json.gz`, `en_levels.json.gz`를 그대로 쓰고, `app/assets/dict/en_ja.json.gz`에는 일본어 뜻만 있어요.
**`en_ko.json.gz`에 단어를 더하거나 지우면 이 사전도 다시 만들어야 해요** (빠진 단어는 스크립트가 알려줘요).

만들기: npm `@langle/en-ja` 2026.1224.1을 `<폴더>/en-ja`에 풀고 `python3 tools/dict/en_ja/build_en_ja_dict.py <폴더>`

| 파일 | 하는 일 |
|---|---|
| `build_en_ja_dict.py`, `ejdict.py` | 아래를 합쳐 `en_ja.json.gz`를 만들어요. `ejdict.py`는 EJDict의 글을 카드에 맞게 줄여요 |
| `fixes.txt` | 만들어진 카드를 읽고 고친 뜻 (Claude Opus). 가장 우선해요 |
| `reviewed.txt` | AI(Claude Sonnet)가 EJDict에서 온 드문 단어를 모두 보고 고친 뜻 |
| `written_common.txt` | AI가 쓴 뜻: 숙어와 Lv.15까지는 Claude Opus, Lv.24까지는 Claude Sonnet |
| `written_rare.txt` | EJDict에 없는 드문 단어와 약어. AI(Claude Sonnet)가 썼어요 |
| `names.txt` | 드문 이름을 가타카나로. AI(Claude Haiku)가 썼고 표본만 다시 봤어요. 姓·名前·地名 표시는 `../en_es/wiktionary.tsv`에서 와요 |
| `PROMPT.md`, `REVIEW.md`, `NAMES.md`, `check.py` | AI에게 준 지시문과 검사 스크립트 |

## 규칙

- 뜻은 1~3개, 가사에서 많이 쓰는 뜻 먼저. 동사·형용사는 사전형.
- 가타카나로만 옮긴 뜻은 배울 게 없어서 일본어를 먼저 써요 (heart → 心). 일본에서도 그 말만 쓰는 것(ピアノ)은 그대로예요.
- 활용형은 기본형의 뜻을 보여줘요 (held → hold). 품사에 따라 순서만 바뀌고, 뜻이 따로 있으면 따로 적어요.

## 출처와 라이선스

- `@langle/en-ja` (CC BY-SA 4.0): EJDict-hand(kujirahand, 퍼블릭 도메인), 영어 위키낱말사전(kaikki.org, CC BY-SA 4.0), Wikidata(CC0), 일부는 AI.
- AI가 뜻을 쓸 때 위 사전과 JMdict(CC BY-SA 4.0, 일→영을 거꾸로 찾은 것)의 뜻을 참고로 봤어요. 거꾸로 찾은 뜻은 순서와 뉘앙스가 자주 틀려서 그대로 넣지 않았어요.
- `en_ja.json.gz`에서 뜻 목록 끝의 숫자 2 = 이 앱을 위해 AI가 씀, 없음 = `@langle/en-ja`에서 옴(대부분 EJDict. 이 패키지는 AI가 쓴 일부를 따로 표시하지 않아요).
- 만들어진 사전도 CC BY-SA 4.0이고, 앱의 오픈소스 라이선스 화면에 출처와 AI 사용이 적혀 있어요.
- 일본어를 하는 사람의 확인은 받지 않았어요.
