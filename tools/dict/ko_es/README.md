# 한국어 → 스페인어 사전 (QA #129)

스페인어로 번역한 곡에서 한국어 단어를 누르면 나오는 카드의 뜻이에요. 단어·조사·어미·숙어·레벨은 `ko_en.json.gz`,
`ko_levels.json.gz`를 그대로 쓰고, `app/assets/dict/ko_es.json.gz`에는 영어 뜻 하나하나에 맞춘 스페인어 뜻만 있어요.
**`ko_en.json.gz`가 바뀌면 다시 만들어야 해요** (빠지거나 뜻 개수가 달라진 단어는 스크립트가 알려줘요).

만들기: `python3 tools/dict/ko_es/build_ko_es_dict.py`

| 파일 | 하는 일 |
|---|---|
| `reviewed.txt` | AI(Claude Sonnet) 검수에서 고친 줄. 가장 우선해요 |
| `written_common.txt` | AI가 쓴 뜻: 숙어와 Lv.15까지 Claude Opus, Lv.16~25 Claude Sonnet. 기초사전 뜻을 옆에 두고 썼어요 |
| `written_rare.txt` | 기초사전에 스페인어 뜻이 없는 드문 단어. AI(Claude Haiku)가 썼고, 앞쪽 7,200개는 Sonnet이 다시 봤어요 |
| `krdict.txt` | 국립국어원 한국어기초사전(2026-12-19자)의 스페인어 뜻 |
| `PROMPT.md`, `REVIEW.md`, `check.py` | AI에게 준 지시문과 검사 스크립트 |

- 출처: 한국어기초사전, 국립국어원, CC BY-SA 2.0 KR. 이 사전도 같은 라이선스예요. 앱의 라이선스 화면에 적혀 있어요.
- `ko_es.json.gz`에서 뜻 앞의 숫자: 2 = 이 앱을 위해 AI가 쓰거나 고침, 0 = 기초사전.
- 스페인어를 하는 사람의 확인은 받지 않았어요.
- 숙어의 스페인어는 `../ko/song_idioms.tsv`에 영어와 같이 있어요. 숙어를 더하면 `../ko/add_song_idioms.py` 다음에 이 사전을 다시 만들어요.
