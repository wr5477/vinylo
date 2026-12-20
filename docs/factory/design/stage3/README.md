# 3단계 시안 · 마이페이지 (QA 82, 40, 120, 37, 131)

스펙: `/mnt/project-files/factory/specs/03-my-page.md`
원본 PNG: `/mnt/project-files/factory/design/stage3/`

## 위젯 (`app/lib/ui/my/my_page_widgets.dart`)

| 위젯 | QA | 내용 |
|---|---|---|
| `ProfileHeaderCard` | 37 | 로그인: 이니셜 아바타(브랜드 그라데이션) · 이름 19 w800 · "Google로 로그인됨" · 🔥N일 칩. 비로그인: 민트 마커 카드 "로그인하고 컬렉션 지키기" + 설명 + [Apple로 계속하기](iOS만, 위) [Google로 계속하기] |
| `MyStatTiles` | - | 모은 노래 / 정복(금색 타일+메달) / 저장 문장 / 단어. 1단계 저장함 통계가 여기로 이동 |
| `CoverCalendar` + `CalendarDay` | 120 | 큰 월 숫자 52 w800 + DECEMBER + "이번 달 N곡 · 정복 M", ‹ › 공유. 칸 = 커버 꽉 채움(라운드 4) + 좌하단 날짜, 여러 곡 "+N", 정복일 금테 1.5, 퀴즈한 날 아래 점, 오늘 브랜드 링, 미래 연하게, 일요일 S 빨강 |
| `ConquerShowcase` + `GoldDisc` | 82 | 금빛 LP(레이블에 커버) 가로 스크롤. 금 LP는 여기와 증서에만 (홈은 차분하게) |
| `CertificateCard` | 82 | 정복 증서: 크림 종이, 이중 금테, CERTIFICATE OF MASTERY, No.002, 금 LP, 곡/아티스트, 문구, 저장 문장 수, 날짜, Vinylo 서명 + 빨간 인장. 바텀시트/풀스크린 + [증서 공유] |
| `EngineOptionTile` + `EngineOption` | 40 | 엔진 카드: 라디오 + 아이콘 + 제목 + 설명, 사용 중 = 마커 배경 + 브랜드 테두리 + "사용 중" 칩. 온디바이스 미설치면 카드 안 "모델을 받아야 써요 (0.98GB) [받기]". 별도 '사용 중' 행 삭제 |
| `InfoSection` + `defaultInfoLinks()` + `VinyloLinks` | 131 | 고객지원 / 이용약관 / 개인정보처리방침 / 저작권 문의 / 계정 삭제 안내 (↗ 외부) / 오픈소스 라이선스 (›, `showLicensePage`) / 버전. URL 상수는 `VinyloLinks` 한 곳 (노션 공개 페이지, 비로그인으로 열리는지 확인 필요) |
| `MySectionTitle` | - | 섹션 제목 16 w800 + 오른쪽 액션 |

## 적용 방법

1. `settings.dart` `MyPageView` 순서: `ProfileHeaderCard` → `MyStatTiles` → 달력 → 정복 진열장(정복 0이면 숨김) → 쿠폰/실험중(기존) → `InfoSection`.
   - 헤더: `model.account` 있으면 이름/제공자, 없으면 로그인 카드 (`Platform.isIOS` 일 때 `showApple`). 탭하면 설정 > 계정.
2. `calendar.dart` `CollectionCalendar` 내부를 `CoverCalendar` 로 교체 (byDay, quiz.days, conqueredAt 으로 `CalendarDay` 생성). 좌우 스와이프 = `GestureDetector(onHorizontalDragEnd)` 로 onPrev/onNext. 공유 = 1단계 공유 시트 종이 스타일 또는 달력 캡처.
3. 설정 > 번역 엔진 그룹: `_radio` + '사용 중' `_row` 대신 `EngineOptionTile` 3개. 탭 → `model.updateSettings` + `HapticFeedback.lightImpact()`. Gemini 카드 `onDetail` = API 키 입력, 게이트웨이 = 게이트웨이 설정.
4. 설정 > 계정 맨 아래: 빨간 "계정 삭제"(기존) + "웹에서 계정 삭제 요청" 링크(`VinyloLinks.accountDeletion`).
5. 링크는 인앱 브라우저 (기존 webview 또는 `url_launcher` in-app). 5단계 #97 약관 동의도 `VinyloLinks` 사용.

## 시안 목록

| 파일 | 내용 |
|---|---|
| 01_my_signed_in_dark / light | 로그인 상태 마이페이지 상단 (헤더, 통계, 달력) |
| 02_my_signed_out_dark / light | 비로그인 (로그인 유도 카드) |
| 03_engine_dark / light | 엔진 목록 (Gemini 사용 중) |
| 04_engine_needs_download_dark | 온디바이스 선택 + 모델 미설치 |
| 05_certificate | 정복 증서 |
| 06_my_bottom_light | 스크롤 아래: 정복 진열장 + 정보 섹션 |

렌더: `cd app && flutter test test/design/stage3_my_page_test.dart`
