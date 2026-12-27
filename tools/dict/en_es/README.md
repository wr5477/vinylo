# 영어 → 스페인어 사전 (QA #129, 5번)

스페인어로 번역한 곡에서 영어 단어를 누르면 나오는 카드의 뜻이에요. 영어 쪽(단어, 활용형, 숙어, 레벨)은
`en_ko.json.gz`, `en_levels.json.gz`를 그대로 쓰고, `app/assets/dict/en_es.json.gz`에는 스페인어 뜻만 있어요.
**`en_ko.json.gz`에 단어를 더하거나 지우면 이 사전도 다시 만들어야 해요** (빠진 단어는 스크립트가 알려줘요).

만들기: npm `@langle/en-es` 2026.1224.1을 `<폴더>/en-es`에 풀고 `python3 tools/dict/en_es/build_en_es_dict.py <폴더>`

| 파일 | 하는 일 |
|---|---|
| `build_en_es_dict.py` | 아래를 합쳐 `en_es.json.gz`를 만들어요 |
| `reviewed.txt` | AI(Claude Sonnet) 검수에서 고친 뜻. 가장 우선해요 |
| `written_common.txt` | AI가 쓴 뜻: 숙어와 Lv.15까지는 Claude Opus, 그 밖의 자주 쓰는 단어는 Claude Sonnet |
| `written_rare.txt` | 위키낱말사전에 스페인어 뜻이 없는 드문 단어와 약어. AI(Claude Haiku)가 썼고 표본만 다시 봤어요 |
| `wiktionary.tsv` | `extract_wiktionary.py`로 위키낱말사전에서 뽑은 이름의 종류와 빠진 뜻 |
| `PROMPT.md`, `REVIEW.md`, `check.py` | AI에게 준 지시문과 검사 스크립트 |

## 규칙

- 뜻은 1~3개, 가사에서 많이 쓰는 뜻 먼저. 중남미와 스페인에서 다 통하는 말 (computadora, auto, celular).
- 성은 헷갈릴 때만 보여줘요 (la orden / el orden). 읽는 사람이 스페인어 사용자라서 나머지는 필요 없어요.
- 활용형은 기본형의 뜻을 보여줘요 (held → hold). 품사에 따라 순서만 바뀌고, 뜻이 따로 있으면 따로 적어요 (olympics).

## 출처와 라이선스

- `@langle/en-es` (CC BY-SA 4.0): 영어·스페인어 위키낱말사전, Wikidata(CC0), 일부는 AI. kaikki.org의 위키낱말사전 추출본(CC BY-SA 4.0).
- `en_es.json.gz`에서 뜻 목록 끝의 숫자: 2 = 이 앱을 위해 AI가 씀, 1 = 원본 패키지에서 AI가 씀, 없음 = 위키낱말사전이나 이름 그대로.
- 만들어진 사전도 CC BY-SA 4.0이고, 앱의 오픈소스 라이선스 화면에 출처와 AI 사용이 적혀 있어요.
- 스페인어를 하는 사람의 확인은 받지 않았어요.
