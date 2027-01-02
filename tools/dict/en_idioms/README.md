# 영어 숙어·구동사·슬랭 카드 늘리기 (Jun, 2027-01-02)

만들기: `python3 tools/dict/en_idioms/build_en_idioms.py` (다시 돌려도 같은 결과)

| 파일 | 하는 일 |
|---|---|
| `written.tsv` | 가사에 자주 나오는 것부터 AI(Claude)가 직접 쓴 뜻: 한국어, 스페인어, 일본어, 난이도(1~3), `x`(뒤에 오면 숙어가 아닌 말) |
| `build_en_idioms.py` | 모든 `*.tsv`를 `en_ko`, `en_es`, `en_ja`, `en_levels`에 넣어요. 이미 있던 숙어는 건드리지 않아요 |
| `added.txt` | 이 스크립트가 넣은 숙어 목록 |

- 숙어 목록은 npm `@langle/en` 2026.1224.2의 `phrases.json`(영어 위키낱말사전, CC BY-SA 4.0)과 AI가 적은 슬랭에서 골랐고,
  LRCLIB 가사에 몇 팀이 썼는지 세어 순서를 정했어요. 가사 원문은 저장소에 없어요.
- 영·스·일 모두 사람의 확인은 받지 않았어요.
- `words.txt`: 사전에 없던 슬랭 단어. `senses.txt`: 이미 있던 단어에 더한 슬랭 뜻(`first`는 카드 전체를 바꿈, `add`는 뒤에 덧붙임).
