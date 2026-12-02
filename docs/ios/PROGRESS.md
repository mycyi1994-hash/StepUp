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
