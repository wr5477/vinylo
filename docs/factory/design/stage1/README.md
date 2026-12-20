# 1단계 시안 · 문장저장함 (QA 96, 76)

> **2026-12-20: 시각 디자인은 v3로 대체됨** → `docs/factory/design/v3-yellow-vintage/README.md` (스펙 08). 이 문서는 기능 흐름 참고용.


스펙: `/mnt/project-files/factory/specs/01-phrase-box.md`
원본 PNG(3x, 1170×2532 / 카드 1080×1920): `/mnt/project-files/factory/design/stage1/`
여기 JPG는 절반 크기 미리보기.

## 코딩 봇이 쓸 위젯 (이미 앱 코드, 모델만 연결하면 됨)

| 파일 | 위젯 | 용도 |
|---|---|---|
| `app/lib/ui/phrase/caption_widgets.dart` | `CaptionData` | 문장 한 줄 데이터 (Phrase + line + translation + reading + song) |
| | `CaptionLine` | 캡션형 행: 2px 브랜드 바 · 원문 17 w600 · 독음 12.5 · 번역 14 회색 · ☆. `showSong` = 최신순에서 곡명 표시 |
| | `SongGroupHeader` | 곡별 그룹 헤더: 커버 44 · 제목 15 w700 · 아티스트 · "N문장" 칩 · 회전 chevron. 정복곡은 금색 테두리 |
| | `DateDivider` + `DateDivider.labelFor()` | 최신순 구분선 (오늘/어제/이번 주/N월/YYYY.MM) |
| | `ViewToggle` | 곡별 ⇄ 최신순 pill 토글 |
| | `pickTodayLines()` | 오늘의 문장 5개 (날짜 시드, lastSeen 오래된 순), 3개 미만이면 빈 리스트 |
| | `TodayLinesStrip` / `FilmStillCard` | 오늘의 문장 가로 스트립 (300×188 영화 스틸 카드, 레터박스, 흰 원문 + 노란 번역) |
| | `PhraseActionSheet` | 행 길게 누르기 시트: 이미지로 공유 / 해설 보기 / 이 줄부터 듣기 / 저장 취소 |
| `app/lib/ui/phrase/phrase_share_card.dart` | `PhraseShareCard` + `ShareCardStyle` | 9:16 공유 카드 360×640 논리 → `pixelRatio: 3` 으로 1080×1920 PNG. 스타일 3종 album / caption / paper |
| | `PhraseShareSheet` | 공유 시트 본문 (미리보기 60%, 스타일 칩, 번역·발음 토글, 사진 저장 / 인스타 스토리 / 더보기). Stateless: 상태는 호출부가 들고 있음 |
| | `coverTone(bytes)` / `seedTone(songID)` | 앨범색: 커버 24×24 디코드 평균색, 생성 커버는 첫 디스크 색 |
| | `shareMaxLines = 4` | 연속 최대 4줄 (저작권) |

i18n: 새 `tr()` 문구 18개 en/zh/ja 추가 완료 (`i18n_test` 통과).

## 화면 적용 방법 (`phrase_box.dart`)

1. `_statsCard` 제거 (3단계 마이페이지로 이동).
2. 맨 위 `TodayLinesStrip(lines: pickTodayLines(all, DateTime.now()), toneOf: …)` — ListView 좌우 패딩 0으로 두고 스트립만 풀폭, 아래 콘텐츠는 20 패딩.
3. 세그먼트: 기존 채운 세그먼트 대신 **텍스트 탭 + 2px 밑줄** (`문장 8` / `단어·표현 18`, 숫자는 brandInk 13 w600) + 오른쪽 `ViewToggle`. 시안 `PhraseBoxMock._segment` 참고 (`test/design/stage1_phrase_box_test.dart`).
4. 곡별(기본): `SongGroupHeader` → 펼치면 `CaptionLine` 들을 left 22 들여쓰기 → 그룹 사이 Divider(stroke). 접힘 상태는 `Set<String>` 으로 세션 동안 유지.
5. 최신순: savedAt 내림차순 + `DateDivider` + `CaptionLine(showSong: true)`.
6. 행 탭 = 기존 `showLineDetail`, 길게 누르기 = `PhraseActionSheet`, ☆ = 기존 toggleSaved + 실행 취소 스낵바. 행에 공유 아이콘은 일부러 안 둠 (아이콘 반복이 메모장 느낌의 원인) → 공유는 길게 누르기 / 오늘의 문장 카드 / 해설 시트에서.
7. 빈 상태: `FilmStillCard` 260×150 예시 카드("마음에 드는 가사 한 줄 / 여기에 자막처럼 모여요") + 기존 문구.
8. 공유: `RepaintBoundary(key)` 로 `PhraseShareCard` 를 오프스크린 렌더 → `toImage(pixelRatio: 3)` (기존 `share_card.dart` `_share` 경로 그대로). 앨범색은 `CoverStore.file(path).readAsBytes()` → `coverTone`.
9. 단어·표현 탭도 같은 곡별 그룹 구조 적용 (공유는 문장만).

## 피드백 봇 1차 반영 (v2)

- 예시를 한국곡(한글 + 로마자 독음 + 영어 뜻)으로 교체. 지원 언어쌍 = 영어곡→한국어, 한국곡→영어 (J-pop 없음).
- 빈 상태 예시 카드: 버튼·곡명 숨김(`FilmStillCard(showSong: false)`, onPlay/onShare null이면 버튼 안 그림) + CTA "노래 열고 ☆ 눌러보기".
- 앱바 우상단 = 공유 대신 **문장 검색**. 오늘의 문장 헤더 오른쪽에 "퀴즈로 굳히기 ›" (`TodayLinesStrip.onQuiz`, 2단계 저장 문장 퀴즈 연결 전엔 null로 숨김).
- 공유 발견성: 첫 방문 1회 `CoachBubble('길게 누르면 이미지로 공유할 수 있어요')` 첫 행 아래 (닫으면 prefs에 저장).
- 카드 안 "1 / 5" 중복 제거. 공유 카드 텍스트·로고를 인스타 스토리 안전영역(위아래 약 90 논리px) 안으로.
- 앨범색 카드: 커버가 무채색(채도 < 0.15)이면 딥 블루바이올렛 #4B4FA8 로 대체.

## 시안 목록

| 파일 | 내용 |
|---|---|
| 01_by_song_dark / light | 곡별 기본 보기 + 오늘의 문장 |
| 02_newest_dark / light | 최신순 + 날짜 구분선 |
| 03_by_song_collapsed_dark | 그룹 접힘 |
| 04_empty_light | 빈 상태 |
| 05_by_song_dark_yellow_accent | 강조색 노랑에서도 확인 |
| 06_long_press_actions_dark | 길게 누르기 액션 시트 (한국곡 로마자 독음 포함) |
| 10~12_share_sheet_* | 공유 시트: 앨범색(다크) / 영화 자막+발음(라이트) / 종이 2줄(다크) |
| 20_card_{album,caption,paper}_{1line,2lines,jp_reading} | 1080×1920 실제 출력 카드 9장 |

## 렌더 다시 하기

```bash
cd app && flutter test test/design/stage1_phrase_box_test.dart   # → build/design/stage1_phrase_box/*.png
```
SUIT 폰트 + (테스트에서만) wqy-zenhei CJK 폴백. 폰에서는 시스템 폰트가 일본어를 채움.
