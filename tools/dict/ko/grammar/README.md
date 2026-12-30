# 한국어 문법 카드 (영어 사용자용, QA #129)

가사 한 줄의 문법을 AI 없이 규칙으로 찾아요. 단어 분석기(`ko_analyze.py` / `KoDict`)가 줄을 `V:기다리다+었+지만` 같은 토큰으로 바꾸고, 카드마다 있는 규칙이 토큰에 맞는지 봐요.

- `cards.txt`: 카드. 레벨이 q1처럼 q로 시작하면 조용한 문법(은/는 등)이라 가사 아래 카드로는 안 뜨고, 단어 카드에서만 나와요.
- `endings.txt`: 단어 카드 아래 조각 줄. 오랜만이네 = 오랜만 + 이다 + 네 에서 이다, 네가 한 줄씩 나오고, 마지막 칸이 열리는 카드예요.
- `check_lines.txt`: 확인용 문장. 직접 쓴 문장이고 실제 가사가 아니에요.
- `joins.txt`, `joins.py`: 붙는 규칙. `cards.txt`의 join 칸(`a:서`, `eu:면`, `p:은/는`)으로 예시(받다 → 받아서)를 만들어요. 누른 단어가 왜 그 모양인지는 앱이 그때그때 찾아요 (`app/lib/core/ko_join.dart`). 어긋나 버린처럼 두 단어가 한 문법이면 `next` 줄이 카드를 정해요.
- `glosses.txt`: 붙이는 예시의 해석 (가다 → 가니까 = go → because I go). 단어의 영어 꼴과 카드마다의 틀 `because I {v}`로 만들고, 틀에 안 맞는 단어만 따로 적어요. 해석이 빠진 예시가 있으면 빌드가 멈춰요.
- 뜻은 같고 모양이 다른 카드(안 / -지 않다)는 `build_ko_grammar.py`의 `TWINS`에 적으면 더보기에서 서로 이어져요.
- 만들기: `python -I tools/dict/ko/grammar/build_ko_grammar.py` → `app/assets/dict/ko_grammar.json.gz`, `app/test/fixtures_ko_grammar.json`
- 앱: `app/lib/core/ko_grammar.dart`(찾기), `app/lib/core/grammar.dart`(언어 공용), `app/lib/ui/grammar_section.dart`(화면)

`ko_en.json.gz`나 분석기를 바꾸면 이 파일도 다시 만들어야 해요.

레벨은 단어와 같은 눈금이에요. TOPIK 1~2급 문법은 Lv.1~6, 3~4급은 7~12, 5~6급은 13~18이고, 그 안에서는 가사에 많이 나오는 순서예요. 급수는 공개된 TOPIK 문법 목록들을 참고해 Claude가 나눴고, 설명과 예문도 Claude가 썼어요.
국립국어원 문법표현 등급 데이터(공공누리 4유형)는 상업 이용과 변경이 금지라 쓰지 않았어요.
