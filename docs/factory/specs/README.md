# Vinylo 공장 기획서 (기획 봇)

기획 봇이 쓰는 단계별 스펙 모음이에요. 디자이너 봇은 여기서 시안을 만들고, 코딩 봇은 시안 + 이 문서의 **수용 기준(Acceptance Criteria)** 으로 구현해요.

| 단계 | 파일 | QA 번호 | 코드 |
|---|---|---|---|
| 1 | [01-phrase-box.md](01-phrase-box.md) | 96, 76 | 구현 |
| 2 | [02-gallery-study.md](02-gallery-study.md) | 140 (갤러리 구체화) | 구현 |
| 3 | [03-my-page.md](03-my-page.md) | 82, 40, 120, 37, 131 | 구현 |
| 4 | [04-ai-engine-research.md](04-ai-engine-research.md) | 8, 39, 94, 139 | **기획만** |
| 5 | [05-onboarding.md](05-onboarding.md) | 95, 97, 8 | 구현 |
| 6 | [06-recommend.md](06-recommend.md) | 89, 99, 100 | 구현 |
| + | [07-restore.md](07-restore.md) | 기록 복원 (새 폰) | **기획만** |
| + | [08-yellow-vintage.md](08-yellow-vintage.md) | 노랑 빈티지 v3: 문장저장함 이중자막 + 갤러리 디깅 랙 (01·02 시각 방향 대체) | **최신** |

## 공통 규칙

- 앱: Flutter (`app/lib`). 화면은 `ui/`, 로직은 `core/`, 상태는 `app/app_model.dart`.
- 문구는 전부 `tr('…')` 로 감싸고 `app/i18n_strings.dart` 에 영어도 추가 (외국인 페르소나 테스트용).
- 테마 색은 `context.theme` (`t.textPrimary`, `t.surface` …) 만 사용. 하드코딩 색은 갤러리(종이 테마)처럼 의도적일 때만.
- 움직임은 `MediaQuery.disableAnimations` 존중 (기존 패턴 유지).
- 톤: "듀오링고보다 Calm하고 세련되게" (노션 온보딩 피드백). 수집·꾸미기·공유 욕구가 핵심 (노션 핵심 기능 4번).
- 우선순위 표기: **P0** = 이번 초안에 꼭, **P1** = 시간 되면, **P2** = 다음 라운드.
- 노션 QA 시트는 Jun 컨펌 전까지 수정 금지.

## 출처 노션

- QA Sheet, 앱 UI/UX 아이디어, 생각중_원준, 온보딩 (Vinylo 문서함)

## QA 번호 읽는 법 (중요)

노션 "번호" 열 = `번호_수동` 이 있으면 그 값, 없으면 **ID - 1**. 그래서 #131 = ID132(약관 링크), #139 = ID140(진짜 공부 설계), #140 = ID141(갤러리 구체화).
