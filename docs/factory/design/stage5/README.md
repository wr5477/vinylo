# 5단계 온보딩 시안 (QA 95, 97, 8)

스펙: `/mnt/project-files/factory/specs/05-onboarding.md`. 위젯: `app/lib/ui/onboarding/onboarding_widgets.dart` (모델 없음, `onboarding.dart`가 연결).
렌더: `cd app && flutter test test/design/stage5_onboarding_test.dart` → `build/design/stage5_onboarding/`

## 핵심 결정

- **가치 먼저**: 질문 5개 → 데모 곡 → 해설 → 저장 → 미니 퀴즈 → 첫 곡 정복 → 연속 목표 → 알림 → 홈. 로그인·키는 그 뒤.
- 질문 화면은 전부 같은 틀 `OnboardingQuestion`: 상단 진행 바(브랜드색 6px) + 뒤로 + **건너뛰기 상시**, 제목 25 w800, 부제 14.5. 고르면 바로 다음(0.3초 페이드), 버튼은 아티스트·목표 화면만.
- 선택 카드 `ChoiceCard`: 고르면 마커 배경 + 브랜드 테두리 + 체크 (마이페이지 엔진 카드와 같은 언어).
- 국기 이모지 대신 `DirectionBadge` "EN → 한" (이모지는 기기마다 깨짐).
- 데모 곡은 팀이 쓴 가사 `Porch Light`(저작권 없음). 탭할 줄만 밝고 나머지 32% 흐림 + 코치마크. 해설 시트는 3줄(표현/말장난/발음) + 펄스하는 별 + "마음에 들면 별을 눌러 저장해보세요".
- 첫 곡 정복 = 금빛 LP 230 + 금빛 반짝이 + "갤러리에 걸었어요" "LP 코인 +1" 칩. 금색은 정복에만 씀(3단계 규칙 유지).
- 연속 목표: 7/14/30 카드에 날 수만큼 점 + 보상 미리보기, 하단 "목표는 마이페이지에서 언제든 바꿀 수 있어요". **"바꿀 수 없어요" 문구 삭제**. 보상 내용은 임시(TODO 기획).
- 알림: 잠금화면 알림 미리보기 카드 + 알림 시간 + "하루 최대 1번". [좋아요]만 시스템 팝업 호출, [나중에 할게요]는 아무것도 안 띄움.
- 키 흐름 A~E는 **내 곡을 처음 추가할 때만**. 상단 진행 바 5칸 + 건너뛰기(= 나중에).

## 위젯 → 화면

| 위젯 | 흐름 # | 내용 |
|---|---|---|
| `OnboardingHeader`, `OnboardingQuestion` | 1~5, 8~9 | 공통 틀 |
| `ChoiceCard`, `DirectionBadge` | 1 방향 | 영어 노래(EN→한) / K-pop(한→EN, "앱도 영어로 바뀌어요") |
| `ReferralGrid` + `referralOptions` | 2 유입 | 2열 칩 7개 (인스타·틱톡·유튜브·에브리타임·친구·스토어·기타) |
| `ChoiceCard` + `LevelMeter` | 3 실력 | 막대 1~3. "거의 못 읽어요" → 발음 ON 기본 |
| `ArtistGrid` + `ArtistPick`, `PickCountButton` | 4 취향 | 3열 원형 사진, 고르면 브랜드 링 + 체크. 버튼 "N명 더 골라주세요" → "다음 (N명 선택)". 사진 없으면 GeneratedCover |
| `MusicAppList` + `musicAppChoices` | 5 음악 앱 (#95) | YTM > Spotify > 멜론 > Apple Music > 지니 > FLO > 기타. 로고 대신 색 + 이니셜 (실제 로고 쓰려면 각 사 가이드 확인) |
| `DemoLyricsView` + `DemoLine` | 6 데모 곡 | 체험용 데모 곡 배지, 스포트라이트 줄 + `CoachBubble` |
| `DemoDetailSheet` + `DemoNote` | 6 해설 | 3줄 노트 + 저장 별(펄스 링) |
| `FirstConquerView` | 8 정복 | 금 LP + 보상 칩 + [계속하기] |
| `StreakGoalPicker` + `streakGoalOptions` | 9 목표 (#95) | 7 가볍게 / 14 꾸준히 / 30 제대로 |
| `NotificationPrePrompt` | 10 알림 | 알림 미리보기 + 시간 + [좋아요]/[나중에 할게요] |
| `KeyFlowScaffold` | 12 | 키 흐름 공통 틀 |
| `KeyWhyView` | 12-A (#8) | "처음 한 번만 하면 돼요!" + 체크 3줄 + [키 만들러 가기 (1분)] + "키 없이 쓰기 ▾" 펼치면 기기 안 AI [받기] / Vinylo AI 곧 나와요 [알림 받기] (fake door, 기존 `알려주세요` 로직) |
| `KeyConsentView` | 12-B (#97) | 모두 동의 + (필수) 3개: 만 18세 / 가사 전송·무료 키 데이터 활용 [자세히] / Gemini API 약관 [보기]. 셋 다 체크 전 [다음] 비활성. "18세 미만이에요" → 키 경로 닫고 키 없이 쓰기 안내 |
| `KeyGuideSteps` | 12-C | 3컷 미니 브라우저(구글 아트워크 없음): 로그인 → 'API 키 만들기' → 복사 아이콘. [Google AI Studio 열기] → `https://aistudio.google.com/app/apikey` 외부 브라우저 |
| `KeyEntryView` | 12-D | 복귀 시 클립보드 `^AIza[0-9A-Za-z_\-]{35}$` 이면 "복사한 키를 찾았어요" 카드 + [붙여넣기]. iOS는 `Clipboard.hasStrings()` 로 확인만 하고 시스템 붙여넣기 버튼 사용(팝업 회피). "키는 이 폰의 보안 저장소에만" |
| `KeyResultView` + `KeyResult` | 12-E/F | ok: 민트 체크 + "연결됐어요" + 모델 칩 `gemini-3.5-flash-lite`(llm.dart defaultModel) + 마스킹 키 + ['곡 제목' 이어서 추가하기]. 실패 4종 별 문구·액션: format(다시 붙여넣기), invalid(AI Studio 열기), region(기기 안 AI로 쓰기), network(다시 시도, 키는 저장해 둠) |

## 적용 방법 (코딩 봇)

1. `onboarding.dart` 의 `OnboardingFlow` 단계 배열을 위 순서로 교체. 기존 `MusicApp` 화면 → `MusicAppList`, `StreakGoal` → `StreakGoalPicker` ("한 번 정한 목표는 바꿀 수 없어요" 삭제, 마이페이지에 목표 변경 추가).
2. 답변은 `AppSettings`에 로컬 저장: `studyDirection`, `referral`, `readingLevel`, `favoriteArtists`, `musicApp`, `streakGoal`. 로그인 시 PATCH.
3. 데모 곡 JSON: `assets/onboarding/demo_en.json`, `demo_ko.json` (가사·번역·발음·노트 3줄·퀴즈 3문제). 이 테스트의 `demoLines`/`demoNotes`가 영어 데모 초안. 한→영 사용자용 한국어 데모 곡은 팀이 따로 작성.
4. 미니 퀴즈는 기존 퀴즈 위젯 재사용, 문제 고정. 정복 후 `FirstConquerView` → 갤러리에 데모 LP 1장.
5. 알림: `NotificationPrePrompt` [좋아요] 에서만 `permission_handler`/`flutter_local_notifications` 요청.
6. 키 흐름: 곡 추가 진입점에서 `hasGeminiKey == false && engine == gemini` 이면 `KeyFlowScaffold` 단계 A→E. 동의 저장 `geminiTermsAgreedAt`, `age18Confirmed`. 검증 = `GET https://generativelanguage.googleapis.com/v1beta/models?key=…` (무료). 실패 매핑: 400 API_KEY_INVALID → invalid, 403 + "User location is not supported" → region, SocketException/timeout → network, 정규식 불일치 → format.
7. 약관 링크는 `VinyloLinks`(3단계) + Gemini 약관 `https://ai.google.dev/gemini-api/terms`.
8. i18n: 새 문구 en/zh/ja 추가 완료 (`i18n_test` 통과). 질문 문구도 사전에 넣어 둠(테스트에만 쓰이고 있음).

## 시안 목록

| 파일 | 내용 |
|---|---|
| 01_direction_dark / light | 1 방향 |
| 02_referral_dark | 2 유입 경로 |
| 03_level_dark | 3 실력 |
| 04_artists_dark | 4 아티스트 (2명 고른 상태, 버튼 비활성) |
| 05_music_app_dark | 5 음악 앱 |
| 06_demo_coach_dark / light | 6 데모 곡 코치마크 |
| 07_demo_detail_dark | 6 해설 시트 + 저장 유도 |
| 08_first_conquer | 8 첫 곡 정복 |
| 09_streak_goal_dark / light | 9 연속 목표 |
| 10_notification_dark | 10 알림 사전 안내 |
| 11_key_a_why_(collapsed_)dark / light | A 왜 필요 (키 없이 쓰기 펼침/접힘) |
| 12_key_b_consent_dark / light | B 동의 (2/3 체크, 다음 비활성) |
| 13_key_c_guide_dark | C 발급 가이드 3컷 |
| 14_key_d_clipboard_dark | D 클립보드 감지 |
| 15_key_e_ok_dark / light | E 성공 + 원래 곡으로 복귀 |
| 16_key_e_fail_{format,invalid,region,network}_dark | E 실패 4종 |
| 17_en_direction, 18_en_consent | 영어 앱 언어 (외국인 페르소나) |

## 남은 질문 (기획)

- 연속 목표 보상(은빛 테두리 / 코인 3 / 금빛 턴테이블 스킨)은 임시. 코인 경제 확정되면 교체.
- 영어 앱 언어 사용자는 1번에서 K-pop 카드를 위로 올릴지 (지금은 순서 고정).
