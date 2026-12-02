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

- 출발 신발(`p_sneaker`)은 러닝 홈이 읽어 둔 신은 신발(`my_sneakers`), 없으면 시작 뒤 `my_economy` 의 `equipped_id`(못 받으면 0 — 서버가 올릴 때 신은 신발로).
- 코스 기록은 없다(코스 메뉴가 잠겨 있다).

## 러닝 탭 보강(일꾼 C, 2026-12-02)

| 무엇 | 파일 |
|---|---|
| 러닝 홈(C1): 러너 레벨(`runner_me`) · 오늘 적립 남은 시간(`my_economy` 남은 에너지 × 600 ÷ 착화감 ÷ 분당 165) · 오늘 걸음(보상 걸음) · 오늘의 보상 막대(`box_status` 눈금 · 확인 중 걸음 · 다음 보상 · 연속) · 지금 신은 신발(이름 · 등급 · Lv · 신발 수명 %, 수리 → 신발 탭) · 걸음 상자 알림 | `Features/Run/RunHomeView.swift` · `RunHomeModel.swift` · `Data/Run/RunHomeAPI.swift` |
| 러닝 시작 메뉴(혼자 러닝만 열림 · 챌린지 · 코스 · 다이어트는 자물쇠 "준비 중") → 출발 전 신발 확인(남은 내구도 · 적립 분은 신발과 오늘 에너지 중 먼저 끝나는 쪽 · 닳았으면 수리 먼저) → "출발할까요?" → 기록 시작 → 3 · 2 · 1 · 0 · StepUP! 연출(누르면 걷힘, 기록은 출발을 누른 순간) | `Features/Run/RunStartFlow.swift` · `RunTabView.swift` |
| 달리는 중: MapKit 지도(지금 자리 따라가기 · 경로 선 · 두 손가락 확대만), 1km 구간(소리 · 진동 · 지난 구간 페이스 줄), 신발 수명 % 미리보기(1분마다 5) · 20 · 10% · 다 씀 알림 · 다 씀 띠, "위치 신호 약함" 띠(30초 · 40걸음) | `Features/Run/RunMapView.swift` · `RunningView.swift` · `Core/Run/RunEngine.swift` |
| 잠금화면 · 다이내믹 아일랜드 현황(Live Activity — 시간(스스로 흐름) · 거리 · 페이스 · 일시정지) | `ios/StepUpLiveActivity/`(위젯 확장 타깃) · `Features/Run/RunSystem.swift` |
| 내 기록 목록 · 상세(서버 확인 금액 · 판정 까닭 · 1km 구간 · 경로 지도) — 이 폰에 남은 이 계정 러닝 | `Features/Run/RunHistoryView.swift` |
| 하루 걸음 올리기(`steps_sync` — CMPedometer 어제 · 오늘, 바뀐 날만) → 걸음 상자(`step_box_claim`) · 업로드 보조 `BGProcessingTask`(번들 ID + `.upload`) | `RunHomeModel.swift`(`DailyStepsSync`) · `RunSystem.swift` |
| `record_session` 의 `p_boost_bps` · `p_faction` = 올릴 때 신은 신발(안드로이드 `equippedBoostBps` · `Faction.of`) | `RunController.swift` · `RunServerAPI.swift` |
| 규칙 검사 | `StepUpTests/RunHomeRulesTests.swift` |

안드로이드와 다른 곳:
- 효과음: 안드로이드 `res/raw/*.ogg` 는 iOS 가 바로 틀지 못한다(이 컨테이너에 `afconvert` 가 없다) — 1km · 경고는 iOS 시스템 소리(1057 · 1005)와 진동으로 낸다. 버튼 누름 소리는 없다(안드로이드 기본 끔).
  **남은 것**: ogg 를 caf/m4a 로 바꿔 `Resources/Sounds` 에 넣고 `RunFeedback` 이 배치표 이름(`sfx_*`)으로 틀기.
- 신발 수명 · 적립 분은 효율 포인트의 닳음 · 에너지 배수(0119 `wear_mult` · `energy_mult`)를 셈하지 않는다(1분마다 5, 착화감만). 포인트를 많이 넣은 신발은 실제보다 조금 길게 보일 수 있다 — 끝난 뒤 값은 서버 값.
- 신발 이름은 도감 키(`shoe_<모델>`)가 있으면 그것, 없으면 등급 이름(신발 별명 `ShoeNickname` · 신발 그림은 신발 탭 일꾼 몫).
- 출발 전 확인에 신발 바꾸기 · 배터리 안내는 없다(신발 바꾸기는 신발 탭). 수리 · 신발 고르기는 신발 탭을 연다(`Notification.Name.stepUpOpenTab`).
- Live Activity 에는 일시정지 버튼이 없다(App Intents 를 더할 때). 잠금화면 위 러닝 화면(안드로이드 `LockRunHost`)은 iOS 에 없다 — Live Activity 가 대신한다.
- 걸음 상자를 받았을 때 푸시 대신 러닝 홈 한 줄(로컬 알림 권한을 아직 묻지 않는다).
- 메뉴의 크루 · 번개 칸 · 이번 주 순위는 두지 않았다(크루 · 번개는 함께 뛰기 탭).

남은 것:
- 러닝 아이템: 출발 전 아이템 고르기 · `run_items_use`(record_session 전에) — 신발 일꾼의 `ItemsStore` 가 들어오면 `RunUploader` 차례 ②와 `RunShoeCheckSheet` 에 잇는다.
- 오늘의 활동 시트(목표 바꾸기 · 이번 주 · 연속 상세) · 러너 레벨 설명 시트 · 레벨업 알림.
- 효과음 파일(위) · 위치 꺼짐 · 대략 위치 띠(러닝 중 권한이 바뀐 경우).

서버에 필요한 것: 없음(모두 지금 있는 함수 — `runner_me` · `box_status` · `my_economy` · `my_sneakers` · `shoe_rules_v4` · `steps_sync` · `step_box_claim`).
