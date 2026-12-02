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

## 내 정보 · 설정 · 푸시 · 링크(일꾼 D)

| 묶음 | 파일 | 무엇 |
|---|---|---|
| 내 정보 | `Features/Profile/ProfileView.swift` · `ProfileModel.swift` · `ProfileEditView.swift` · `RunnerLevelSheet.swift` | 사진(이 폰에만 — Application Support/profile) · 이름(이 폰 + `profile_name_set`, 폰이 비면 `profiles.display_name` 을 받아 옴, 못 보낸 이름은 다시) · 러너 레벨 칩 · 막대 · 시트(`runner_me` — 없으면 숨김, 다음 보상은 서버 `rewards` 로만) · 누적 카드(이 폰의 이 계정 러닝, 무효 빼고 · 이번 주는 월요일부터) · 잔고(`sup_balances`, 못 읽으면 "—") · 최근 러닝 셋("전체 보기" · 줄은 `LinkRouter` 의 `.records` — 러닝 탭이 기록 화면을 열 자리) |
| 설정 | `Features/Settings/*` | 알림(이 폰 먼저 · `notify_prefs_set`, 못 보내면 다시 반영하기 · 휴대폰에서 꺼져 있으면 설정 열기) · 개인정보(휴대폰 설정 · 처리방침 · 약관 주소) · 언어(휴대폰의 앱 설정) · 화면 테마(기기 따르기 · 밝게 · 어둡게 — `stepUpThemed`) · 소리, 진동, 동작(값만 — 버튼 누름 소리 기본 끔) · 연결된 계정(로그아웃 · 계정 삭제) · 베타 초대 코드(`access_status` 의 can_issue 일 때만 — `access_code_issue_v2` · `my_access_codes`, 보내기는 ShareLink) · 메일 문의 · 업데이트 내역 · StepUp 평가하기 |
| 계정 삭제 | `ConnectedAccountsView.swift` · `Data/Account/AccountAPI.swift` | 확인 → Apple 로그인 계정이면 Apple 재인증(authorizationCode) → Edge Function `apple-revoke`(실패해도 이어 감) → `account_delete` → 서버가 지웠다고 답한 뒤에만 이 폰 정리. 응답을 잃으면 "모름"(다시 보내지 않고 문의) |
| 푸시 | `Core/Push/PushManager.swift` · `StepUpAppDelegate.swift` · `AccountBoot.swift` | Firebase Messaging(SPM `firebase-ios-sdk` 12.8.0 — FirebaseMessaging 만) → FCM 토큰 → `push_register(p_token, p_locale, p_platform 'ios')`(예전 서버면 인자 둘로 한 번 더). `GoogleService-Info.plist` 가 없으면 Firebase 를 켜지 않고 푸시만 꺼짐(저장소 · CI 에 없다 — `.gitignore`). 아래 탭이 뜰 때 권한을 묻고 올림(계정 · 토큰이 바뀔 때만). 로그아웃 · 삭제 때 `push_unregister`(3초까지). 앞에 있어도 배너 |
| 링크 | `Core/Links/AppLink.swift` · `LinkRouter.swift` | 푸시 link(`post/<id>` · `flash/<id>` · `room/<크루>/<방>` · `crew/<id>` · `crew/<id>/requests` · `crew-chat/<id>` · `bag` · `run` · `shoes` · `draw`) · Universal Links(`stepupcrew.com/c/<uuid>` · `/f/<id>`) — 안드로이드와 같은 모양만. 탭은 바로 고르고(`requestedTab`), 그 안 자리는 `pending` 으로 들고 있다 — 각 탭 화면이 열고 `consume()` |
| 검사 | `StepUpTests/AccountTests.swift` | 링크 모양 · 러너 레벨 읽기 · 베타 코드 한도 · 서버 시각 · 삭제 결과 셋 · 리뷰 요청 때(안드로이드 값) · 누적 |

안드로이드와 다른 곳 · 남은 것
- 리뷰 요청: 우리 팝업 없음(5.6.1). 때 규칙은 `ReviewRequest.shouldAskAfterRun` · `shouldAskOnHome` 에 있고, 러닝 결과 · 러닝 홈이 `@Environment(\.requestReview)` 를 부른 뒤 `markShown()` 하면 된다(아직 아무 화면도 부르지 않는다). 설정 줄은 App Store 번호가 있으면 리뷰 쓰기 주소, 없으면 시스템 요청.
- 업적 · 알림함 · 지갑 상세 · 하루 러닝 목표 · 도움말(자주 묻는 질문) · 개인정보 화면의 권한 상태 칩 · 알림 기록 지우기는 아직 없다. 기본 이미지(이모지) · 신은 신발 얼굴도 없다(사진 · 빈 원만).
- 소리 · 진동 설정은 값만 둔다 — iOS 에 효과음 · 진동을 내는 곳이 생기면 `AccountPrefs.sounds` · `tapSounds` · `haptics` 를 읽는다.
- Apple 로 처음 로그인할 때 받은 이름을 `profile_name_set` 으로 보내는 일은 로그인 화면(`LoginView`) 몫으로 남겼다.
- 로그아웃은 달리는 중에 막는다(안드로이드는 러닝을 끝내고 나간다).

서버 · 운영에 필요한 것
- `push_register` 3-인자 판(0139) · `push-send` 의 `apns` 묶음(sound · thread-id) · Firebase 프로젝트에 APNs 키(.p8) · 앱 번들의 `GoogleService-Info.plist`(빌드 때 넣는다).
- Universal Links: `https://stepupcrew.com/.well-known/apple-app-site-association` 에 팀 ID.번들 ID 와 `/c/*` · `/f/*`.
- Edge Function `apple-revoke`(코디네이터가 만듦) — Apple 클라이언트 비밀은 서버에만.
- `x-stepup-platform: ios` 는 이미 모든 요청에 붙는다(`AppVersion.headers`). 플랫폼별 최소 판(`app_min_version_code_ios`)은 서버가 이 머리글을 읽어야 한다.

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
