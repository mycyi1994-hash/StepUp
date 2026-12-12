# iOS 화면 캡처

안드로이드 `app/src/test/java/com/stepup/android/shots/*ShotsTest.kt`(Robolectric)의 iOS 판. 서버 없이 화면 그림(`…Content`)에 가짜 값을 넣어
PNG 로 굽고, 안드로이드 캡처(`/home/user/StepUp/build/shots/` — `<장면>_<light|dark>_393.png`)와 나란히 놓고 다른 곳을 고친다. 통과 · 실패를 보지 않는다.

## 만드는 법

- 틀: `ios/StepUpTests/Shots/ShotKit.swift` — `ShotTestCase` 를 이어받아 `shotBoth("이름") { 화면 }`(밝게 · 어둡게) 또는 `shot("이름", dark:) { … }`.
  390 × 844pt @2x 고정, 한국어(`-testLanguage ko`), 앱 창 장면에 붙인 창에 그려 `drawHierarchy`(스크롤 · 글 칸 · 스위치까지).
- 파일 이름: `<장면>_<light|dark>_390.png`. **장면 이름은 안드로이드 캡처와 같게**(예 `PROFILE_06_settings`) — 안드로이드는 `_393` 이 붙는다.
- `STEPUP_SHOTS=1` 일 때만 돈다(아니면 `XCTSkip` — 평소 검사에서 빠진다). xcodebuild 에서는 `TEST_RUNNER_STEPUP_SHOTS=1`.
- 화면은 `AppModel` 없이 그린다 — 위치 · 백그라운드 일꾼을 켜기 때문. 화면마다 상태 없는 `…Content`(값과 동작을 받는 그림)를 두고, 겉 화면이 서버 값을 붙인다.
- 그림 · 글꼴은 앱 묶음 것(검사는 앱 안에서 돈다).

## CI

`.github/workflows/ios.yml` 의 build-test 뒤 "Screen shots" 단계가 `test-without-building` 으로 다시 돌리고(`STEPUP_SHOTS_DIR=ios/build/shots`),
폴더가 비었으면 `xcresulttool export attachments` 로 xcresult 첨부에서 꺼낸다. 아티팩트 이름 **`ios-shots`**(14일).

## 받는 법

```sh
# 브랜치 머리의 iOS 실행 찾기
gh api "repos/mycyi1994-hash/StepUp/actions/workflows/ios.yml/runs?branch=claude/ios-app&per_page=1" --jq '.workflow_runs[0].id'
# 그 실행의 아티팩트
gh api repos/mycyi1994-hash/StepUp/actions/runs/<run_id>/artifacts --jq '.artifacts[] | select(.name=="ios-shots") | .archive_download_url'
# 받기(zip)
gh api <archive_download_url> > ios-shots.zip && unzip -o ios-shots.zip -d ios-shots
```

## 장면

| 묶음 | 장면 | 안드로이드 |
|---|---|---|
| 내 정보 · 설정 | `PROFILE_01_home` · `01b_home_picked` · `02_level` · `03_edit` · `04_sup_history`(안드로이드 `04_wallet`) · `04b_wallet_address` · `04c_wallet_address_gift` · `04d_wallet_linked_gift` · `04e_wallet_linked`(지갑 주소 연결 — iOS 만) · `05_achievements` · `06_settings` · `07_goal` · `08_notif_settings` · `09_privacy` · `10_sound` · `11_theme` · `12_language` · `13_accounts` · `14_support` · `14b_guide`(iOS 만) · `15_patch_notes` · `17_beta_codes` | `ProfileV3ShotsTest` 같은 이름 · 같은 값 |
| 시작 | `ENTRY_01_login` · `01b_login_offline` · `01c_login_verifying` · `02_access_code` · `03_update_required` · `04_launch` | 안드로이드 캡처 없음(이름은 iOS 가 정함) |
| 신발 · 뽑기 · 아이템 | `SHOES_A_01_mine` · `02_detail` · `02b_detail_worn` · `09_rename` · `10_luck` · `13_dex` · `SHOEB_03_draw` · `03b_draw_premium_empty` · `03c_draw_premium_linked_empty` · `04_boxes` · `05_odds` · `05b_odds_link_gift` · `17_history` · `SHOE_C_08_forge` · `11_bottle` · `FORGE_DONE_ko_level` · `_xp` · `_many` · `SHOE_C_07_repair` · `07b_repair_free` · `SHOEB_14_result` · `14c` · `14e` · `14l` · `SHOEB_15_ten` · `SHOEB_16_shop` · `ITEMS_01_tab` · `05_used` · `06_box_open` · `07_box_result` | `ShoesV3AShotsTest` · `ShoesDrawShotsTest` · `ShoeCareV3ShotsTest` · `ForgeResultShotsTest` · `ItemsV3ShotsTest` 와 같은 이름 · 같은 견본 값(`ShoesItemsShotsTests.swift`). 포인트 장면은 아직 없다 |
| 첫 설정 | `EDITION_chooser` · `EDITION_lite_soon` | 같은 이름(안드로이드는 테스트 판이라 "나중에 바꿀 수 있어요" 줄이 있다 — 스토어 판 iOS 는 없다) |

다른 묶음(러닝 · 함께 뛰기 · 신발 · 아이템)은 각 일꾼이 같은 틀로 `ios/StepUpTests/Shots/<묶음>ShotsTests.swift` 에 안드로이드 장면 이름 그대로 더한다.
