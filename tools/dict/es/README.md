# 스페인어 → 한국어 사전 (QA #129)

만들기: npm `@langle/es` 2026.1214.0과 `@langle/es-ko` 2026.1219.1을 `<폴더>/es`, `<폴더>/es-ko`에 풀고,
`pip install wordfreq` 한 뒤 `python3 tools/dict/es/build_es_dict.py <폴더>`

| 파일 | 하는 일 |
|---|---|
| `build_es_dict.py` | 원본을 합쳐 `app/assets/dict/es_ko`, `es_levels`, `es_en_words` (.json.gz)를 만들어요 |
| `conjugate.py` | 활용형에 한국어 이름을 붙여요 (quiero → 현재 · 나) |
| `curated.txt` | 이 앱을 위해 AI(Claude)가 쓴 뜻 |
| `reviewed.txt` | AI 검수에서 바뀐 뜻과 뺀 항목. `curated.txt`보다 우선해요 |
| `readings.json` | 겹치는 꼴의 순서, 구어 줄임(pa' → para), 먼저 띄우지 않을 숙어 |

## 출처와 라이선스

- `@langle/es`, `@langle/es-ko` (CC BY-SA 4.0): 위키낱말사전(영어·스페인어·한국어판), FrequencyWords, Leipzig Corpora,
  UD AnCora·GSD, Tatoeba에서 만든 데이터. 한국어 뜻의 많은 부분은 AI(Claude)가 쓰거나 손본 것이에요.
- `wordfreq` (데이터 CC BY-SA 4.0): 레벨 순서, 스페인어·영어 구분용 빈도.
- 사전 항목의 `s`: 2 = 이 앱을 위해 AI가 쓰거나 고침, 1 = 원본 패키지에서 AI가 쓰거나 손봄, 없음 = 위키낱말사전.
- 만들어진 사전 파일도 CC BY-SA 4.0이에요. 앱의 오픈소스 라이선스 화면에 출처가 있어요.

## AI 검수 (2026-12-23)

- 자주 쓰는 단어 1,497개, 숙어 2,884개: Claude Opus. 그다음 6,578개(Lv.20까지): Claude Haiku, 바뀐 것은 Opus가 다시 확인.
- 나머지 드문 단어 13,125개: Claude Haiku, 바뀐 것은 Opus가 다시 확인 (2026-12-24).
- 사람(스페인어 가능자)의 확인은 받지 않았어요.

## 레벨

빈도만으로 매겨요 (한국어·영어와 달리 등급 목록이 없어요). 노래에 흔한 말(perreo)은 `readings.json`의
`level`로 낮췄어요. 숙어는 얼마나 일찍 배우는지와 뜻을 짐작하기 어려운 정도로 AI가 매겼어요 (`phrase_levels.tsv`).
