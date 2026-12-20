# 4단계 #139 "진짜 공부가 되도록" 공부 카드 시안 (디자인만, 코딩 보류)

스펙: `/mnt/project-files/factory/specs/04-ai-engine-research.md` 7절. 위젯: `app/lib/ui/quiz/study_widgets.dart`.
렌더: `cd app && flutter test test/design/stage4_study_test.dart`
**코딩 보류**: AI 엔진(팀 키/BYOK/온디바이스) 결정 뒤 적용. 위젯은 모델 없이 독립이라 미리 넣어 둬도 앱 동작 변화 없음.

## 설계

| 단계 | 가사 범위 | 공부 카드 | 문제 |
|---|---|---|---|
| 1 익히기 | 앞 절반 (첫 후렴까지) | 핵심 표현 2장 (건너뛰기 가능) | 그 구간 줄만 |
| 2 채우기 | 뒤 절반 | 표현 3장 + 1단계 오답 복습 1장(주황 "지난 단계에서 틀렸어요") | 그 구간 + 1단계 오답 |
| 3 외우기 | 전체 | "이번엔 내가 저장한 문장이 나와요" 미리보기 1장 | 전체, 줄 조립 비중↑ |

- 카드 고르는 순서(AI 없이도 나옴): 내가 저장한 문장(금색 별 배지) → 캐시된 세부 해설(전구) → 사전 빈도 낮은 단어(번역 아이콘).
- 카드 구조: 출처 배지 + 🔊 / 표현 30 w800 / 뜻 17 브랜드색 / 설명 1~2줄 / 노래 줄(표현 하이라이트, 마커색) + 해석.
- 하단 `SegmentListenBar` "이 구간만 듣기" (Android 전체 + iOS Apple Music, 싱크 가사 있는 곡만. 아니면 비활성 + "싱크 가사가 있는 곡만 돼요").
- 곡 퀴즈 페이지 `StudyStagePath`: 세로 경로, 단계마다 가사 범위 바(전체 곡 중 어디인지), 카드 수 · 문제 수, 현재 단계만 [시작하기].

## 위젯

`StudyStage`, `StudyStagePath`, `StudyCardsHeader`(단계명 + 점 진행 + 건너뛰기), `StudyCard` + `StudyCardSource`(saved/detail/word/review), `SegmentListenBar`, `SavedLinesPreview`.

## 적용 (나중에)

1. `quiz.dart` 곡 상세의 `_Stages` 막대 → `StudyStagePath`.
2. `quiz_session.dart` 시작 전 카드 페이지(PageView) 삽입 → 마지막 카드 [문제 풀기].
3. `QuizBuilder` 에 구간(lines 범위) 파라미터 + 2단계 오답 풀 추가.
4. 원가: 팀 키 모드면 AI 카드 생성은 구독자 전용 (스펙 7절).

## 시안

| 파일 | 내용 |
|---|---|
| 01_stage_path_dark / light | 곡 퀴즈 페이지: 1 완료, 2 진행, 3 잠김 |
| 02_card_stage1_dark / light | 1단계 카드 1/2 (세부 해설 출처) |
| 03_card_stage2_review_dark | 2단계 오답 복습 카드 |
| 04_stage3_saved_preview_dark | 3단계 저장 문장 미리보기 |

## v2 피드백 반영 (2026-12-20)

- 구간 재생 안 되는 앱(iOS Spotify·멜론 등) 비활성 상태: 회색 재생 + "iOS Spotify에선 구간 재생이 안 돼요 · 음악 앱에서 직접 틀어주세요" + ⓘ (`SegmentListenBar(available: false, unavailableReason:)`) → 05_segment_unavailable_dark
- 카드 안 "☆ 표현 저장" 칩 (저장되면 금색 "저장됨") (`StudyCard.saved/onSave`)
- 한국어 카드(외국인 K-pop 학습자): 표현 + 로마자(`reading`) + 영어 뜻, 영어 UI → 06_korean_card_en_dark
