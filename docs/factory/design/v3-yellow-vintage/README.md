# v3 노랑 빈티지 · 문장저장함(#96·#76) + 갤러리(#140)

스펙: `/mnt/project-files/factory/specs/08-yellow-vintage.md` (기획 커밋 e0db5da 기준).
**stage1 / stage2의 v2 시각 디자인을 대체**한다. 기능 흐름(저장·공유·걸기·복습)은 그대로.
원본 PNG(3x): `/mnt/project-files/factory/design/v3/`. 여기 JPG는 절반 크기.
렌더: `flutter test test/design/stage1v3_cinema_test.dart test/design/stage2v3_crate_test.dart`

## 0. 왜 이렇게 (Jun 노션 근거)

- 문장저장함: QA #96 레퍼런스 tf_02 (어두운 영화 장면 + 노란 한글/영어 자막). "완전 영화 이중자막"이 요구사항이라 장면·레터박스·외곽선 자막·타임코드를 그대로 가져옴.
- 갤러리: 생각중 B안 "보관함 안 — 디깅" (Jun이 직접 그린 시안: 큰 커버 + LP 삐져나옴 + 크레이트 + STUDY MIX 8/10) + 그 아래 붙인 X자 철제 랙 사진 2장. 그래서 선반·액자 벽·스테이지 맵을 버리고 "레코드 가게 디깅 랙" 1종으로.
- 두 화면은 테마와 무관하게 고정 톤: 저장 탭 = 항상 극장 검정, 갤러리 = 항상 종이(다크 테마는 "밤의 레코드숍"). 민트는 두 화면에서 안 씀.

## 1. 에셋 (pubspec 반영 완료, 전부 OFL)

| 패밀리 | 파일 | 용도 |
|---|---|---|
| NanumGothic 400/800 | `NanumGothic-Regular/ExtraBold.ttf` | 자막 (원문 800, 해석 400). 한글 11,172자 전체 + 라틴 |
| CourierPrime 400/700 | `CourierPrime-*.ttf` | 타임코드, 라벨, 날짜 |
| GowunBatang 700 | `GowunBatang-Bold.ttf` | 갤러리 간판, 곡 제목 |
| NanumPenScript | `NanumPenScript-Regular.ttf` | 포스트잇 손글씨 (KS X 1001 2,350자) |

- 라이선스: `assets/fonts/OFL-*.txt` 4개. 설정 > 오픈소스 라이선스에 표기 필요(#131과 같이).
- 폰트 합계 약 9.4MB (SUIT 포함). 스펙 추정(≈5MB)보다 큼. 나눔고딕을 전체 한글로 바꾼 영향. 앱 용량이 문제면 나눔고딕을 2,350자로 줄이고 `fontFamilyFallback: ['SUIT']`에 맡기는 게 다음 선택지.
- 주의: Courier/PenScript엔 ▸ 같은 기호 없음(아이콘으로), PenScript엔 · 없음. Courier 안 한글은 SUIT fallback 지정됨.

## 2. 공통 키트 `lib/ui/vintage/vintage.dart`

- `Vintage.*` 토큰 = 스펙 0절 표(`filmBlack, subYellow, subYellowDim, paper, paperDeep, mustard, burgundy, ink, rackBlack, stickyYellow`) + 폰트 상수 + `nightPaper/nightCard`. 스펙은 `theme.dart`의 `VintageTokens`라고 했지만 두 화면 전용이라 이 파일에 둠(옮겨도 무방).
- 색 필터: `sepia`(장면), `print`(종이 위 커버), `dusty`(회색 탈색).
- 위젯: `SubtitleText`(1.2px 검정 외곽선 + 그림자, Text 2겹), `Grain`, `Vignette`, `LabelTape`(머스터드 테이프), `Tape`, `Sprockets`.
- 블러 0개. `Grain`은 CustomPaint 점찍기라 리스트에선 `RepaintBoundary`로 감싸거나 스펙대로 128px 노이즈 PNG + `ImageRepeat`로 바꿔도 됨.

## 3. 문장저장함 v3 `lib/ui/phrase/cinema_widgets.dart`

| 화면 | 파일 |
|---|---|
| 곡별 + 오늘의 문장 | stage1v3_01_by_song |
| 최신순 (— 2026.12.20 — 구분선) | stage1v3_02_newest |
| 라이트 테마에서도 극장 검정 | stage1v3_03_light_theme_still_dark |
| 빈 상태 | stage1v3_04_empty |
| 한국곡 3줄, 360dp | stage1v3_05_cut_korean_360dp |
| 영어곡 컷 | stage1v3_06_cut_english |
| 공유 "자막 스틸" 1080×1920 | stage1v3_07_share_subtitle_still |
| 단어·표현 탭 | stage1v3_08_words_tab |

![](stage1v3_01_by_song.jpg) ![](stage1v3_05_cut_korean_360dp.jpg) ![](stage1v3_08_words_tab.jpg)

위젯 → 앱 매핑 (기존 `CaptionLine / FilmStillCard / SongGroupHeader` 대체, `CaptionData` 그대로):
- `CinemaMasthead(lines, songs, segment, bySong)`: "문장 저장함" + Courier `NOW SHOWING · n lines from m songs` + [문장][단어·표현] 칩 + 곡별/최신순 + 검색. 우상단 공유 아이콘 없음.
- `TodayScene`: 16:9 컷 + 퍼포레이션 8개 위아래 + `1/5`. PageView로 5장 스와이프.
- `ChapterHeader(chapter, title, artist, count)`: `— CHAPTER 03 ———` + 곡명·가수 + `3줄` + ▾ + ⋯(→ "이 문장들로 퀴즈").
- `CinemaRow` = `CinemaFrame` + 날짜·공유·별 줄. `CinemaFrame`은 최소 132dp, 내용만큼 늘어남, 레터박스 10dp. 원문 2줄·해석 3줄 말줄임(`clampLines`), 탭하면 `clampLines: false`로 펼침.
- 타임코드: `lineTimecode(index)`는 임시값. 앱은 그 줄의 싱크 시간이 있으면 그걸 `00:01:24`로.
- 로마자 줄은 설정 "발음 보기"(기본 켬)일 때만 `showReading: true`.
- `WordCut(source, word, meaning, reading?, timecode)`: 최소 96dp, 탭 → 그 줄 컷으로 스크롤.
- `CinemaEmpty`, `SubtitleStillCard`(토글: 해석/발음/커버, 로고 y≤550 논리px).
- 커버 처리: 앱에선 세피아 변환 결과를 `ResizeImage` 360px로 캐시.

## 4. 갤러리 v3 `lib/ui/gallery/crate_gallery.dart`

| 화면 | 파일 |
|---|---|
| 기본: 간판 + 정면 LP + 포스트잇 + X자 랙 + 테이프 라벨 + 진행바 | stage2v3_01_rack |
| 맨 앞이 먼지 LP (회색 + 먼지 + 시계) | stage2v3_02_front_dusty |
| 다크 테마 = 밤의 레코드숍 (플래티넘 액자 10장 달성) | stage2v3_03_night_shop |
| 랙에 꽂기 애니메이션 중간 프레임 | stage2v3_04_hang_in_dropping |
| 커버 탭 시트 (대표 문장 고르기, 보관 상자로) | stage2v3_05_record_sheet |
| 랙 라벨 탭 시트 (STORAGE, 새 랙 무료) | stage2v3_06_rack_list |
| ▦ 전체 보기: 3열 그리드 + 검색 + 필터 | stage2v3_07_index_grid |
| 빈 상태 (MY FIRST CRATE 0/10) | stage2v3_08_empty |
| 자랑하기 기본 = 랙 전체 샷 / 옵션 = LP 1장 | stage2v3_09_share_rack, stage2v3_10_share_single |
| 정복 화면 버튼 [랙에 꽂기] | stage2v3_11_conquer_rack_it |

![](stage2v3_01_rack.jpg) ![](stage2v3_03_night_shop.jpg) ![](stage2v3_05_record_sheet.jpg)

- 데이터: `RackRecord(GalleryEntry, number, quote, isNew)`, `RackInfo(name, used, capacity=10)`. `GalleryEntry`는 `gallery_styles.dart`에 그대로 두고 **`ShelfGallery / WallGallery / StageMapGallery / GalleryStylePicker`는 삭제**.
- `CrateGallery(records, rack, racks, front, drop)`: 탭 본문 전체. `front` 인덱스가 정면, 나머지는 랙에 기댄 순서(감아돌기). 좌우 스와이프로 `front` ±1 (앞 LP가 앞으로 넘어가는 전환 + 햅틱 light).
- `FrontRecord`: 커버 240 + `GoldDisc` 1/3 삐져나옴 + `StickyNote`(-4°, 정복일 + 대표 문장, 최신 1장만 NEW, 먼지면 "먼지 쌓였어요 / 복습하면 다시 반짝"). `discOut` 0→1 (300ms) = 커버 탭 시 디스크 슬라이드, `drop` 0→1 (600ms) = 랙에 꽂기.
- `DiggingRack`: 띠 24dp, 최대 5장 표시 + 뒤쪽 `+N`. `[+ 새 랙]`은 현재 랙 8/10 이상일 때만, 출시 버전 무료(11번째 LP는 새 랙 자동 생성).
- `RecordDetailSheet`: [가사 다시 보기][복습 퀴즈][공유][보관 상자로]. 보관 상자 = 삭제 아님, `RackListSheet`의 STORAGE 항목.
- `CrateIndex`: 탭 → 그 LP를 `front`로 해서 디깅 화면으로.
- 먼지 = 마지막 복습 14일 경과. 복습 퀴즈 통과 시 `Vintage.dusty` → `print`로 색 복귀 애니메이션.
- 플래티넘 액자: 10/25/50장 달성 시 간판 옆, 탭 → 기존 `CertificateCard` 시트.
- `ConquerCelebration`: 버튼 문구만 [랙에 꽂기] / "나중에 할게요 · 랙에 자동으로 꽂아둘게요" 로 바뀜.

## 5. i18n

새 문구 전부 `tr()` + en/zh/ja 추가 완료(`test/i18n_test.dart` 통과). Courier 장식 문구(`NOW SHOWING …`, `VINYLO RECORDS`, `est. 2026 …`, `CHAPTER`)는 일부러 영어 고정.

## 6. 솔직한 메모

- 스탠드인 사진은 테스트용 그림이라 실제 앨범 커버로 보면 장면 느낌이 더 살아남. 실제 커버로 에뮬레이터 확인 필요.
- 랙의 "비스듬히 기댄" 느낌은 rotateX 18° 원근 + 띠만 보이게 처리. 사진처럼 더 입체적으로 가려면 실제 스와이프 전환 애니메이션에서 앞 LP가 앞으로 넘어가는 모션이 핵심.
- 폰트 용량 9.4MB는 이후 결정 필요(1절).
