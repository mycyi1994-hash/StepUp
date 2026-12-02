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
