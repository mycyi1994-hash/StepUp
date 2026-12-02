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

## 함께 뛰기 (일꾼 B)

| 묶음 | 파일 | 무엇 |
|---|---|---|
| 규칙 · 줄 | `Core/Together/TogetherModels.swift` · `TogetherRules.swift` | 서버 줄(`post_feed` · `crew_feed` · `party_state` · `party_rooms` · `crew_run_*`) · 서버 시각 읽기 · 번개 목록(안드로이드 `TogetherList.flashes` · `Post.lobbyOpen` 60분) · 출발 시각(서버 시각 기준) · 출발 2분 안(`startIsFresh`) · 크루 결과는 확정 뒤에만 · 거절 글 |
| 서버 | `Data/Together/TogetherServer.swift` | `party_*` · `flash_open_quick` · `join_flash` · `crew_join` · `crew_leave` · `crew_roster` · `crew_run_today` · `crew_run_beat` · `crew_run_result` · `crew_run_release` · `post_create`(요청 번호) · `post_set_like` · `comment_create`(요청 번호) · `content_report` · `user_block` — 모두 `SupabaseService.send` 를 지난다 |
| 대기실 · 출발 | `Features/Together/PartyStore.swift`(`AppModel.together`) | 대기실 2초 · 서버가 출발시키면 출발 시각에 러닝 탭으로 넘어가 `RunController.start(group:)`. 앱이 뒤면 돌아올 때까지, 2분 넘으면 그 방에서 나오고 크루 러닝을 돌려받는다. 달리는 중 5초마다 `party_ping`(30초 안의 위치만) · 크루면 `crew_run_beat`(서버가 끝내면 적립 끝 시각에 멈춤). 끝나면 ENDED · 진행자 `party_finish` / 나머지 `party_leave` · 크루 결과는 5초마다 3분까지 |
| 화면 | `Features/Together/*View*.swift` | 위 탭 번개러닝 / 크루 / 커뮤니티 · 번개 목록 · 번개러닝 열기 · 번개 모집 글쓰기 · 내 크루 · 크루 찾기(가입 · 신청) · 크루 홈(오늘 크루 체력 · 열린 대기실 · 크루원 · 게시판 · 나가기) · 크루 달리기 열기(만나서 / 랜선 · 장소 · 시각 · 정원) · 대기실(남은 시간 · 언제 · 어디 · 사람 · 거리 · 준비 · 진행자 출발 · 나가기) · 크루 결과 카드 · 글 상세(좋아요 · 댓글 · 신고 · 차단 · 내 글 지우기) |
| 러닝 연결 | `RunController` · `RunStore` · `RunServerAPI` | 러닝 · 체크포인트 · 저장본에 `RunGroupTag`(예전 저장본도 읽힘) · `record_session` 의 `p_party_size` = 함께 출발한 인원 · 기록된 뒤 `session_tag_crew` |
| 검사 | `StepUpTests/TogetherRulesTests.swift` | 서버 시각 · 번개 목록 · 출발 시각 · 2분 · 서버가 끝낸 크루 러닝 · 결과 확정 · 거절 글 · 방 차례 · 보내는 인자 · 예전 체크포인트 |

안드로이드와 다른 곳 · 남은 것:
- 대기실은 모달이 아니라 함께 뛰기 탭 자리를 채운다(러닝 탭의 러닝 화면과 겹쳐 띄우지 않게). 크루 결과는 러닝 결과 화면이 아니라 함께 뛰기 탭 위 카드.
- 출발 연출(`CrewLaunchOverlay` 3 · 2 · 1) · 대기실 듀얼 레일 · 사진 터널 · 지도 · 참가자 격자 모양은 없다(목록 모양).
- 번개러닝 열기의 제목은 보내지 않는다(서버가 지은 기본 제목 — 안드로이드는 `flash_title_templates` 배열에서 골라 보낸다. 문자열 배열은 아직 옮기지 않았다). 번개 모집 글의 기본 제목은 "번개러닝 모집".
- 크루 대기실 코스(고르기 · 그리기 · 바꾸기)는 없다 — 늘 자유 코스. 신발 고르기(`party_pick_shoe`) · 위치 공유(`party_share` · `party_live`) · 진행자 내보내기 · 크루에 알리기 · 공유 링크 없음.
- `session_tag_crew` 는 기록된 그때 한 번만 보낸다(안드로이드는 끊기면 다시 낸다).
- 크루 채팅 · 크루 명함(23길) · 크루 만들기 · 크루 관리(신청 검토 · 크루장) · 동네 이야기(장소 · 지도) · 땅따먹기 · 크루 순위는 아직 없다.
- 혼자 남아 서버가 끝낸 크루 러닝의 1분 알림(소리 · 진동 · 로컬 알림)은 없다 — 적립 끝 시각에 러닝을 멈추고 한 줄만.
- 앱이 죽었다 되살린 모임 러닝은 모임 표시(인원 · 크루)를 지닌 채 올라가지만 대기실 · 박동은 다시 잇지 않는다(서버는 30초 무소식으로 본다).

서버에 필요한 것: 없음(지금 함수 그대로).
