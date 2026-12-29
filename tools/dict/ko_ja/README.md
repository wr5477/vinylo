# 한국어 → 일본어 사전 (QA #129)

일본어로 번역한 곡에서 한국어 단어를 누르면 나오는 카드의 뜻이에요. `../ko_es`와 같은 구조예요: 단어·조사·어미·숙어·레벨은
`ko_en.json.gz`, `ko_levels.json.gz`를 그대로 쓰고, `app/assets/dict/ko_ja.json.gz`에는 영어 뜻 하나하나에 맞춘 일본어 뜻만 있어요.
**`ko_en.json.gz`가 바뀌면 다시 만들어야 해요** (빠지거나 뜻 개수가 달라진 단어는 스크립트가 알려줘요).

만들기: `python3 tools/dict/ko_ja/build_ko_ja_dict.py`

| 파일 | 하는 일 |
|---|---|
| `reviewed.txt` | 다시 보고 고친 줄. 가장 우선해요 |
| `idioms.txt` | 숙어 1,125개와, 숙어 안에서만 쓰는 동사 뜻(`안다#assume`). Claude Opus가 썼어요 |
| `written_common.txt` | Lv.15까지는 Claude Opus, Lv.16~25는 Claude Sonnet이 썼어요 |
| `written_rare.txt` | Lv.26~30과 레벨 없는 단어. Claude Sonnet이 썼어요 |
| `PROMPT.md`, `check.py`, `old_kanji.txt` | AI에게 준 지시문과 검사 스크립트 (옛 한자, 한글, 뜻 개수, 사전형, 일본에 없는 한자어) |

- **뜻은 모두 AI(Claude)가 썼어요.** 국립국어원 한국어기초사전의 일본어 뜻이 아니에요. 기초사전(krdict.korean.go.kr)은 클라우드에서
  막혀 있어서 받지 못했어요. 구하면 `../ko_es`의 `krdict.txt`처럼 견주어 볼 수 있어요.
- 힌트로 옆에 둔 것: 영어·스페인어 뜻, 한자(`@langle/ko`), 위키낱말사전의 일본어(`@langle/ko-ja`), 일→한 사전을 거꾸로 찾은 것.
  힌트는 저장소에 넣지 않았어요. 표제어와 영어 뜻이 기초사전에서 왔으므로 이 사전도 CC BY-SA예요. 앱의 라이선스 화면에 적혀 있어요.
- 어미와 조사의 일본어 설명(지만 = 〜けど)은 `app/lib/core/ko_endings_ja.dart`에 있어요.
- 검사: 옛 한자·한글·뜻 개수·사전형은 스크립트로, 많이 쓰는 단어 약 420개와 숙어 전부는 Opus가 한 번 더 읽었어요. 위키낱말사전 힌트가 있는
  19,813개 가운데 18,923개(95.5%)가 힌트와 겹쳤고, 나머지 890개 가운데 자주 쓰는 순서로 약 750개를 읽고 틀린 것만 `reviewed.txt`에서 고쳤어요.
  드문 단어(Lv.26~)의 다른 줄은 두 번 읽지 않았어요.
- 방전은 영어 뜻이 square paddy field로 되어 있던 것을 2026-12-29에 영어·스페인어·일본어 모두 고쳤어요 (dead battery / electrical discharge).
- 일본어를 하는 사람의 확인은 받지 않았어요.
