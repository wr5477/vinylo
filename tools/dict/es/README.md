# 스페인어 → 한국어 사전 (QA #129) — 초안, 검수 전

앱에 아직 연결되지 않았어요. 출처와 검수 방법은 확인을 기다리는 중이에요.

- 원본: npm `@langle/es` 2026.1214.0, `@langle/es-ko` 2026.1219.1 (CC BY-SA 4.0). 위키낱말사전(영어·스페인어·한국어판),
  FrequencyWords, Leipzig Corpora, UD AnCora/GSD, Tatoeba에서 만든 데이터이고, 뜻의 많은 부분은 AI(Claude)가 쓰거나 손봤어요.
- `wordfreq` (데이터 CC BY-SA 4.0): 레벨 순서, 스페인어/영어 구분용 단어 빈도.
- `curated.txt`: 이 앱을 위해 AI(Claude)가 쓴 뜻. 사전에서 가져온 것이 아니에요.
- 사전 항목의 `s`: 2 = 이 앱을 위해 AI가 씀, 1 = 원본 패키지에서 AI가 쓰거나 손봄, 없음 = 위키낱말사전.
- 결과 파일(`app/assets/dict/es_*.json.gz`)도 CC BY-SA 4.0이에요.

만들기: 두 패키지를 `<폴더>/es`, `<폴더>/es-ko`에 풀고 `python3 tools/dict/es/build_es_dict.py <폴더>`
