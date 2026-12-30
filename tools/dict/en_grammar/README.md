# 영어 문법 카드 (한국어 사용자용, QA #129)

가사 한 줄의 문법을 AI 없이 규칙으로 찾아요. 줄을 토큰으로 나누고(can't = can + n't), 영한사전의 품사·활용형을 보면서 규칙에 맞는지 봐요.

- `cards.tsv`: 카드 349줄 (앱에는 345장). `find` 칸이 찾는 방법이에요.
  - `from <카드> <정규식>`: 그 카드의 규칙으로 찾은 말 중 정규식에 맞는 것만 이 카드 (have to에서 gotta). 이렇게 나뉜 카드는 더보기에서 서로 이어져요.
  - `rule`: 코드에 있는 규칙 (`cards.py`, `cards2.py`)
  - `later`: 아직 규칙으로 못 찾는 카드 4장. 앱에는 안 들어가요.
  - 나머지: 패턴. `|`는 "또는", `^`는 절의 시작, `$`는 절의 끝, `*3`은 사이에 단어 3개까지, `!단어`는 그 단어가 아님, `~V ~ING ~PP ~ADJ ~S`는 동사·-ing·p.p.·형용사·주어, `~ES ~IES ~VES ~OES`는 그렇게 끝나는 복수 명사, `~THIRD`는 he/she/it 뒤의 -s 동사 (`cards3.py`)
- `check_lines.txt`: 확인용 문장. 직접 쓴 문장이고 실제 가사가 아니에요.
- 만들기: `python tools/dict/en_grammar/build_en_grammar.py` → `app/assets/dict/en_grammar_ko.json.gz`, `app/test/fixtures_en_grammar.json`
- `words.tsv`: should, feel like처럼 말 하나가 곧 문법인 것. 누르면 단어 카드 대신 문법 카드가 나오고 레벨도 카드 것이에요. if, like처럼 뜻이 여럿인 말은 단어 카드 밑에 그 줄의 문법 카드가 붙어요 (`EnGrammar.of`).
- `fills.tsv`: 가사 속 말을 넣어 쓰는 설명 틀 ("God'll hand me"가 앞의 "blessings"를 꾸며요). 자리는 `app/lib/core/grammar.dart`의 `GrammarHit.fill`에 있고, 확실하지 않으면 보통 설명이 나와요.
- 앱: `app/lib/core/en_grammar.dart`(찾기). 규칙을 바꾸면 Python과 Dart를 같이 바꿔요. 패턴·설명·레벨은 `cards.tsv`만 고치면 돼요.

`en_ko.json.gz`를 바꾸면 이 파일도 다시 만들어야 해요.

레벨은 단어와 같은 눈금이에요 (A1 1~5, A2 6~10, B1 11~15, B2 16~20, C1 21~25, C2 26~30). TOEFL은 공식 문법 목록이 없어서, TOEFL 점수가 맞춰진 CEFR 등급으로 Claude가 카드를 나눴고, 그 안에서는 팝송 562곡에 많이 나오는 순서로 매겼어요. 단어 레벨이 있는 표현(unless, as long as)은 그 레벨 쪽으로 당겼어요. 설명과 예문도 Claude가 썼어요.
