# 6단계 추천곡 시안 (QA 89, 99, 100)

스펙: `/mnt/project-files/factory/specs/06-recommend.md`. 위젯: `app/lib/ui/recommend/recommend_widgets.dart`.
렌더: `cd app && flutter test test/design/stage6_recommend_test.dart` (커버는 테스트용 가짜 그림 `FakeArtwork`, 앱에선 iTunes artwork 600x600)

## 핵심 결정

- 카드 112 → **128px 실제 앨범 커버**, 라운드 10. 커버 위 좌하단 선반 태그 칩(쉬움/슬랭/발라드/인기 #N, 반투명 검정), 우상단 북마크(검정 원 30).
- 커버 상태 3종: loaded(사진) / loading(곡 대표색 그라데이션, `tone`) / failed(지금의 `GeneratedCover` + 제목). 번들 선반은 커버 없는 곡을 빌드 때 제외하니 failed는 서버 선반에서만 드묾.
- **#89 이미 추가한 곡**: 추가 순간 체크 오버레이 + 축소 0.75 + 페이드 200ms 후 선반에서 제거 (`RecommendCard.leaving` 0→1). 지금의 "이미 추가됨 체크 표시" 대신 아예 안 보이게.
- 선반마다 아이콘 + "왜 추천했는지" 한 줄: 내 취향("Mellow, Harbor를 좋아해서") → 이 노래가 좋다면("최근 추가한 'Golden Hour'와 비슷해요") → 이번 주 인기("Apple Music 미국 차트 · 싱크 가사 있는 곡만") → 처음 공부하기 좋은. 순서는 스펙 3-3.
- 북마크 = "다음에 배울 곡" 대기열(최대 10). 누르면 토스트 "'곡' 나중에 배울 곡에 담았어요 (3/10) [보기]".
- `NextUpCard`: 정복 축하 화면 / 마이페이지 / 빈 라이브러리에서 대기열 첫 곡 + 나머지 썸네일 스택 + [이 곡 시작하기].

## 위젯

| 위젯 | QA | 내용 |
|---|---|---|
| `RecommendItem` | - | id, title, artist, tag, tone, cover(Image.network), bookmarked |
| `RecommendCard` + `CoverState` | 100, 89 | 128 카드, 3상태, `leaving` 애니메이션 값 |
| `RecommendShelf` | 99 | 제목 17 w800 + 아이콘 + why + 가로 리스트(높이 178) + › 더보기 |
| `QueueToast` | 130 | 북마크 토스트 (다크는 밝은 토스트, 라이트는 어두운 토스트) |
| `NextUpCard` | 130 | 대기열 카드 |

## 적용 방법 (코딩 봇)

1. `library.dart` `RecommendRow` → `RecommendShelf`. `ShelfEntry` 에 `artworkUrl`, `tag`, `tone`(빌드 스크립트가 커버 평균색 저장) 추가. cover = `Image.network(artworkUrl, fit: cover, frameBuilder/errorBuilder)` 로 3상태 결정.
2. owned 판정은 `Recommender.pick` 한 곳 (정규화 강화, 스펙 3-1). 추가 직후 `AnimatedList.removeItem` 또는 `leaving` 을 `TweenAnimationBuilder` 200ms로.
3. 북마크 → `model.queue` (로컬, 로그인 시 서버). 토스트는 기존 스낵바 자리.
4. 정복 축하 화면 하단에 `NextUpCard` (대기열 비면 "이 노래가 좋다면" 첫 곡으로 대체).
5. i18n en/zh/ja 추가 완료 (선반 제목 문구는 기존 키 확인 후 추가 필요).

## 시안

| 파일 | 내용 |
|---|---|
| 01_home_shelves_dark / light | 홈 추천 선반 4개 |
| 02_states_added_loading_failed_toast_dark | Golden Hour 추가 중(사라지는 중), Low Tide 커버 로딩, Neon Rain 커버 실패 폴백, 북마크 토스트 |
| 03_next_up_after_conquer_dark | 정복 후 다음 곡 카드 |
