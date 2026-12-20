# 2단계 시안 · 갤러리 구체화 (QA 140)

> **2026-12-20: 시각 디자인은 v3로 대체됨** → `docs/factory/design/v3-yellow-vintage/README.md` (스펙 08). 이 문서는 기능 흐름 참고용.


스펙: `/mnt/project-files/factory/specs/02-gallery-study.md`
원본 PNG: `/mnt/project-files/factory/design/stage2/` (3x). 여기 JPG는 절반 크기.

## 위젯 (`app/lib/ui/gallery/gallery_styles.dart`, 모델 독립)

| 위젯 | 내용 |
|---|---|
| `GalleryEntry` | 정복곡 1개 (songID, title, artist, conqueredAt, cover, tone, savedLines). tone = `coverTone()` / `seedTone()` (1단계 파일) |
| `GalleryStyle` + `GalleryStylePicker` | offered = [shelf, stage], locked = [wall] (탭 → '곧 열려요' 안내). 설정에 저장 (`AppSettings.galleryStyle`, 기본 shelf) |
| `ShelfGallery` (B) | 벽 #EFE8DC + 나무 선반. 1칸 = LP 10장. 책등 17px = 앨범색 그라데이션 + 금띠 + 세로 제목, 칸의 마지막(최신) LP는 정면으로 기대 세움 + NEW 태그 + 금빛 LP 삐져나옴. 빈 칸 점선 책등. 마지막에 "선반 늘리기" (보관함 판매 연결 지점, 지금은 탭 시 안내만) |
| `WallGallery` + `WallpaperBackground` (C) | 줄무늬 벽지, 6개 단위 콜라주(큰 금액자 1 + 흰/검/나무 액자), 끈·못, 박물관 라벨 "No.N 제목". 1번째·7번째…는 금액자 + 왕관. 드래그 편집은 P1 |
| `StageMapGallery` (D) | 10곡 = 1구역 (동네→도시→바다→우주), 구불길 + 금테 원형 노드 + 번호, 다음 칸은 흰 ▶ "다음", 잠긴 구역은 어둡게 + "N곡 더 정복하면 열려요" |
| `GalleryLpSheet` | LP 탭 바텀시트: 커버 + 금빛 LP, "No.N · 정복" 칩, 정복일·저장 문장 수, [복습 퀴즈(강조)] [상장 보기] [공유], 가사 보기 |
| `HangInGalleryCard` | 정복 축하 화면 하단: 금빛 LP + 커버 + 왕관, "정복 완료!", "갤러리에 걸 자리가 준비됐어요 · 선반 2 · 1번째 칸", 금색 "갤러리에 걸기" + 나중에 |

i18n 28개 추가 (en/zh/ja), `i18n_test` 통과. 이모지 대신 Material 아이콘 (기기별 이모지 차이 방지).

## 피드백 봇 1차 반영 (v2)

- **기본 = LP 선반**, 보조 = 스테이지 맵. 액자 벽은 🔒 잠긴 칩(나중에 유료/해금 스킨 후보). 루트맵(A)은 코드는 남기고 피커에서 뺌. 칩은 전부 아이콘+라벨.
- "선반 늘리기"는 마지막 선반이 8/10 이상일 때만.
- NEW 태그는 전체에서 가장 최근 1장만.
- `GalleryEntry.dusty` (마지막 복습 14일+): 책등·정면 LP에 먼지막 + "복습할 때예요". 복습하면 해제.
- 한글 책등은 눕히지 않고 세로쓰기(글자 쌓기), 영문만 90° 회전.
- 정복 축하: [갤러리에 걸기] [자랑하기] + "나중에 걸게요 → 갤러리 맨 위 '걸 LP'에 보관돼요".
- 스테이지 노드 간격 74 → 88 (1·2번 겹침 해결).
- P2(밤 선반 다크, 자랑 캡처 숫자 배지)는 다음 라운드.

## 적용 방법

1. `gallery.dart`: 기존 `_Route` 는 A안으로 그대로 두고, 상단 러닝헤드 아래에 `GalleryStylePicker`. 본문을 `switch (style)` 로 A/B/C/D. 각 안 배경색은 고정 팔레트 (`ShelfPalette.wall`, `WallPalette.wall`+`WallpaperBackground`, 스테이지 #F4F1E8, 루트 #F6F3EC). AppBar 배경도 같은 색.
2. 러닝헤드 오른쪽 목표 문구: shelf = "선반 N · k/10", stage = "다음 구역까지 N곡", 나머지 = "LP N장".
3. LP 탭 → `GalleryLpSheet` (기존 바로 플레이어 이동 대신). 복습 퀴즈 = 기존 복습 퀴즈 진입, 상장 = #82 상장(3단계), 공유 = 1단계 공유 시트(앨범색 카드에 커버 크게) 또는 갤러리 전체 캡처.
4. 정복 축하(quiz_session.dart 3단계 통과 화면) 하단을 `HangInGalleryCard` 로. "갤러리에 걸기" → `model.selectTab(AppTab.gallery)` + 새 LP drop 모션(saved.dart `_drop` 재사용, 0.6s, `disableAnimations` 존중) + `HapticFeedback.mediumImpact()`.
5. 빈 상태(05_empty_shelf): 선택된 안의 빈 모습(55% 투명) + "첫 LP를 정복하면 여기 꽂혀요" + 진행률 가장 높은 곡 이어하기 카드(3칸 금색 진행바 + 이어하기 버튼 → 그 곡 퀴즈).
6. 우상단 공유(자랑하기): 현재 안 그대로 캡처 → 9:16 PNG.

## 시안 목록

| 파일 | 내용 |
|---|---|
| 01_shelf_7 / 18 | B 선반 (7곡 / 18곡: 선반 1 가득, 선반 2 8/10 → 선반 늘리기 노출, 먼지 LP 2장) |
| 02_wall_7 / 18 | C 액자 벽 |
| 03_stage_7 / 18 | D 스테이지 맵 (2구역 도시) |
| 05_empty_shelf | 빈 상태 + 이어하기 |
| 10/11_conquer_hang | 정복 축하 → 갤러리에 걸기 (다크/라이트) |
| 12/13_lp_sheet | LP 탭 바텀시트 (다크/라이트) |

렌더: `cd app && flutter test test/design/stage2_gallery_test.dart`
