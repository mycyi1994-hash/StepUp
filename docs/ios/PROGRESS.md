# StepUp iOS 진행 (2026-12-02)

무엇을 만들어야 하는지는 [INVENTORY.md](INVENTORY.md). 여기에는 만든 것 · 남은 것만 짧게 적는다.
빌드 · 검사는 GitHub Actions `iOS` 워크플로(`.github/workflows/ios.yml`, macOS 러너 — 서명 없이 시뮬레이터 빌드 + 단위 검사).

## 만든 것

| 묶음 | 파일 | 무엇 |
|---|---|---|
| 뼈대 | `ios/project.yml` · `App/` · `Core/` · `Auth/` · `Design/` | XcodeGen · 로그인(구글 · Apple) · 접속 코드 문 · 강제 업데이트 · 아래 탭 다섯 · 디자인 토큰 · 안드로이드 문자열 |
| 러닝 규칙 | `Core/Run/RunRules.swift` · `RunGeo.swift` · `RunVerdictReason.swift` | 안드로이드 `FixClock` · `TrackFixRule` · `RunDistance` · `RunIntegrity` · `RunOverspeed` · `RunStill` · `RunPace` · `RunTrack` · `RunVerdictReason` 를 같은 값으로 |
| 러닝 상태 기계 | `Core/Run/RunEngine.swift` | 출발을 누른 순간 기록 · 일시정지 뺀 시간 · 일시정지 중 걸음 안 셈 · 위치 거르기(iOS 위치는 모두 안드로이드의 "위성 GPS 아닌 위치" 갈래) · 과속 경고 · 30초 멈춤 · 30초 멈춰 있음 · 끝낼 때 판정(가짜 위치 · 케이던스 · 튄 구간) |
| 센서 | `Features/Run/RunController.swift` | CoreLocation(백그라운드 위치 · `CLBackgroundActivitySession`, "항상" 권한 없음, 정확한 위치가 꺼져 있으면 시작 안 함) · CMPedometer · 1초 시계 · 5초 체크포인트 · 위치는 잰 시각(`CLLocation.timestamp`) |
| 폰 저장 | `Data/Run/RunStore.swift` | Application Support/runs 의 JSON 파일(러닝 · 체크포인트 · 과속 신고 · 금지 시간) — 원자적 쓰기, 깨진 체크포인트는 옆으로 옮김 |
| 올리기 | `Data/Run/RunUploader.swift` · `RunServerAPI.swift` · `SupabaseService.rpcRaw` | 차례: 과속 신고 `report_overspeed_stop` → `record_session`(안드로이드와 같은 인자, `p_sneaker` 가 없는 서버면 빼고 다시). 끊김 둘이면 멈춤 · "종료 시각이 미래"는 다시 · 강제 업데이트면 시도 횟수 안 올림. 앱 복귀 · 인터넷 복귀(`NWPathMonitor`) · 러닝 끝에 다시 |
| 화면 | `Features/Run/RunTabView.swift` · `RunningView.swift` · `RunResultView.swift` | 러닝 탭 시작 → 달리는 중(시간 · 거리 · 페이스 · 걸음, 일시정지 · 1초 꾹 정지, 과속 · 멈춤 띠) → 결과(서버가 답한 뒤에만 금액 · "적립 완료"). 멈춘 러닝 되살리기 창 |
| 검사 | `ios/StepUpTests/Run*Tests.swift` | 규칙(안드로이드 검사 값) · 상태 기계 · 올리기 차례 · 보내는 인자 모양 |

## 혼자 러닝에서 안드로이드와 다른 곳 · 남은 것

- `p_boost_bps` 는 0, `p_faction` 은 빈 글자로 보낸다(안드로이드는 신은 신발의 배수 · 속성 — iOS 에 신발 화면이 아직 없다). 서버는 적립을 스스로 셈한다.
- 출발 신발(`p_sneaker`)은 시작 뒤 `my_economy` 의 `equipped_id` 를 물어 채운다(못 받으면 0 — 서버가 올릴 때 신은 신발로).
- 러닝 아이템 묶기(`run_items_use`) · 크루 표시(`session_tag_crew`) · 코스 기록은 없다(혼자 러닝만).
- 1km 랩(코칭) · 신발 내구도 미리보기 · 신발 다 씀 경고 · 잠금화면 현황(Live Activity) · 지도 · 3·2·1 연출 · 출발 전 신발 점검 · 소리 · 진동 · "위치 신호 약함" 띠는 아직 없다.
- 하루 걸음(`steps_sync`) · 걸음 상자 · 업로드 보조 `BGProcessingTask` 는 아직 없다.
- 러닝 기록 목록 · 상세 화면은 아직 없다(결과 화면 한 번만).

## 신발 · 뽑기 · 아이템 (일꾼 A)

| 묶음 | 파일 | 무엇 |
|---|---|---|
| 규칙 · 서버 답 | `Core/Economy/EconomyJSON.swift` · `ShoeModels.swift` · `DrawModels.swift` · `ForgeModels.swift` · `ItemModels.swift` | `my_sneakers` · `my_economy` · `my_sneakers_v5` · `sneaker_points_preview` · `sneaker_repair_v2` · `draw_status_v2` · `draw_odds` · `box_status` · `forge_xp_*` · `items_me` 읽기, 안드로이드 `DrawStatus`(스토어 판 — 상급은 선물만) · `judgePending` · `RunItemPicks` · `ShoeNickname` · 도감 그림 · 이름 번호 |
| 아이템 묶기 | `Core/Economy/ItemsStore.swift` | 가방 · 바로 쓰기 · 출발 때 고른 아이템(아래 공개 API) — 안드로이드 `ItemsRepository` 와 같은 규칙 |
| 서버 · 사본 | `Data/Economy/EconomyAPI.swift` · `ShoesStore.swift` · `DrawStore.swift` | 경제 RPC 를 `rpcRaw` 로(같은 인자 이름 · 요청 번호), 신발 · 잔고 · 경험치 % · 5판 · 무료 수리 사본, 뽑기(한 번 · 10회는 한 번씩 차례로 · 보내기 전에 적고 답을 잃으면 서버 목록으로 확인) · 상자 사기 |
| 화면 | `Features/Shoes/*` · `Features/Items/ItemsTabView.swift` | 신발 탭(내 신발 · 뽑기) — 신은 신발 · 2열 격자 · 정렬, 상세(능력치 · 내구도 · 레벨 · 다음 레벨까지 %), 신기, 이름 바꾸기(이 폰에만 — 키 `shoe_nicknames`), 수리(무료 포함 · 견적을 서버와 맞대어 봄), 포인트 나누기(미리보기 · 추천대로 · 다시 나누기), 경험치 강화(재료 3칸 격자 · 남는 신발 넣기 · 아까운 신발 확인 · 견적 · 넣기 · 결과), 뽑기(무료 · 10회 · 선물 상급 · 결과 3칸 격자 · 결과 확인), 확률 시트, 상자 받는 곳 · 사기(확률 표를 같은 시트에). 아이템 탭(바로 쓰는 아이템 쓰기 · 러닝 아이템은 보기만) |
| 그림 | `Resources/Shoes/*.webp` · `Resources/Items/*.webp` | 안드로이드 `drawable-nodpi` 의 도감 신발 70 · 예전 도감 불 속성 13(일반 · 도감 모델 없는 신발) · 아이템 5 |
| 검사 | `StepUpTests/EconomyModelsTests.swift` · `EconomyItemsStoreTests.swift` | 서버 답 읽기 · 스토어 판 상급 · 결과 확인 판정 · 강화 견적 % · 상자 막힘 · 아이템 고르기 · 묶기 차례 |

### 러닝 쪽이 쓰는 공개 API — `AppModel.items`(`ItemsStore`)

1. 출발 전 시트: `await items.refresh()` → `items.bag`(가진 것 · `runPick` 인 것만 고른다) · `items.toggle(kind)` · `items.picks` · `items.isCovered(kind)`(이미 켜진 이벤트 · 부스터 배수로 덮여 고를 까닭이 없음).
2. "출발"을 누른 순간 `items.arm()`. 출발을 그만두면 `items.clearPicks()`.
3. 러닝이 실제로 켜지면(되살린 러닝 아님) `await items.startRun(startedAt: 시작 ms, owner: 기록 계정)` — 폰에 적고 바로 `run_items_use` 로 묶어 본다(못 보내면 남는다).
4. 러닝 올리기: 과속 신고 다음, `record_session` **전에** `await items.flush(currentOwner:)` — false 면 그 차례에 러닝을 보내지 않는다(안드로이드 순서 ①②③).
5. 출발 신발은 `AppModel.shoes.equipped`(서버 `equipped`), 잔고 · 에너지는 `AppModel.shoes.economy`.

### 안드로이드와 다른 곳 · 남은 것

- 그림: 예전 도감은 불 속성 13장만 담았다(0066 뒤 신발은 모두 'NONE' → 불 그림). 물 · 바람 · 번개 예전 신발(들여온 신발)은 이름은 맞고 그림은 불 그림.
- 등급 테두리 그림(`shoe_grade_*`) · 신발 카드 넘기기 · 기울기 빛 · 상자 열기 연출 · 10회 뒤집기 연출 · 공유 시트는 없다(결과는 바로 격자).
- 수리는 한 켤레 가득만(가진 SUP 만큼 고치기 없음 — 모자라면 버튼이 막히고 모자란 SUP 를 보인다). 아직 안 올라간 러닝이 있을 때의 안내 줄도 없다.
- 행운 확률 시트(`luck_odds`) · 경험치 병(`xp_bottle_pour`) · 도감 · 거래소 입구 · 아이템칸(잠긴 칸) 은 없다. 5판이 켜진 계정은 상세에 착화감 +% · 행운 · 손상 줄, 포인트 시트에 행운 칸.
- 확률 강화(`forge_*`, 0118 전 서버 대비)는 만들지 않았다 — 서버에 경험치 강화가 있다.
- 오늘의 보상 막대 · 걸음 상자(`step_box_claim`) · 뽑기 "러닝으로 늘어난 기회" 알림은 없다.

### 서버에 필요한 것

- 없음 — 모두 지금 서버 함수(0116 · 0118 · 0119 · 0130 · 0131 · 0137)를 안드로이드와 같은 인자로 부른다.
