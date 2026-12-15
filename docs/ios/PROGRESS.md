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
- 소리 · 진동 설정(`AccountPrefs.sounds` · `tapSounds` · `haptics`)은 `SoundPlayer`(Core/Sound — 아래 "효과음")가 읽는다.
- 2차(같은 날): Apple 첫 로그인 이름(`fullName` → `AppleName.of` → `profile_name_set`, 16자, 비면 보내지 않음 — 서버에 막히면 폰에 두고 내 정보가 다시 보냄) ·
  로그아웃 · 삭제는 달리는 중에도 된다(러닝을 끝내 저장 · 대기실이면 나옴 · 로그아웃은 5초까지 올려 보고 나머지는 그 계정으로 다시 들어올 때 — `AccountSession.endRun`) ·
  첫 실행 권한 차례 위치 → 움직임 → 알림(`Core/Push/FirstRunPermissions.swift` — 아래 탭이 처음 뜰 때 한 번, 시스템 창만. 러닝 홈의 걸음 읽기는 그 차례 전에는 기다린다) ·
  로그인 화면은 안드로이드 `LoginContent` 모양(로고 · 제목 · 한 줄 · 버튼 위 안내 칸 — 확인 중 · 끊김 · 실패, 약관 줄 없음) ·
  접속 코드는 로그인 화면 위 가운데 창(`AccessCodeHost` — X 는 창만 닫고 구글 버튼 · Apple 로그인이 다시 연다) ·
  강제 업데이트는 App Store 앱으로(`AppStoreLink` — 앱 번호는 xcconfig `STEPUP_APP_STORE_ID`, 비면 자리 값 `0` 이라 App Store 검색을 연다) ·
  권한 글 네 언어(`Resources/*.lproj/InfoPlist.strings` — 손으로 쓴 파일, import_strings 가 건드리지 않는다) · 개인정보 매니페스트에 사용자 콘텐츠 · 제품 상호작용 · 기기 ID(푸시 주소) ·
  실행 화면 로고(`Assets` 의 `Wordmark` = 안드로이드 `logo_wordmark` · `_on_dark`) · 내 정보 최근 러닝 줄은 러닝 탭의 그 러닝 상세(`AppLink.record`).
- 업적 · 알림함은 만들지 않는다(안드로이드에서 뺐다).
- 마무리(일꾼 D2, 2026-12-02):
  - 지갑(`Features/Profile/WalletView.swift` · `WalletLedger.swift` — 안드로이드 `WalletContent` 3판): 내 정보 지갑 칸 → 파란 빗금 잔액 카드(가진 · 모은 · 쓴 SUP, "SUP 안내 ›" 시트) ·
    지갑 주소 연결 줄(스토어 판 — 연결 · 연결됨만, 로고 셋) · 이용 내역(전체 · 적립 · 사용, 최근순, 30줄씩, 줄 → 내역 상세 시트). 숫자는 서버 원장 `sup_ledger` 그대로
    (모은 · 쓴 것은 안드로이드 `RewardDao.observeTotals` 의 종류만, 10쪽 넘게 길면 맨 앞에 "이전 기록 합계" 한 줄 — `EconomySync.ledgerRows`). 읽기 전엔 자리만, 못 읽으면 다시 불러오기.
  - 지갑 주소 연결(`WalletConnect.swift` — 안드로이드 `WalletConnectSheet` 스토어 판): MetaMask · OKX · Rabby 2 × 2 → `wallet_link_challenge` → 연결 페이지
    (`https://stepupcrew.com/wallet.html?l=계정.번호`)를 그 지갑 앱 안 브라우저로 → 앱으로 돌아오면 `draw_status_v2` 의 wallet_linked 를 다시 묻고 붙었을 때만 "연결했어요" + `my_wallet` 주소(줄임).
    입구는 지갑 화면의 줄 · 설정 › 연결된 계정의 WEB3 지갑 카드(연결 전 · 못 읽음일 때만 누름). 출금 · 체인 · 뽑기 혜택 없음.
  - 앱 사용 안내(`Features/Settings/GuideReplayView.swift` — `GuideReplayScreen`): 도움말과 문의의 둘째 줄 → 세 탭 안내 · "러닝 홈으로"(러닝 탭).
  - 소리, 진동, 동작: 날씨 풍경 스위치(`AccountPrefs.Key.weatherBackground` "weather_background", 기본 끔) · "효과 미리 듣기"(업적 소리 — 효과음이나 진동이 켜져 있을 때만).
    날씨(`Core/Weather/WeatherBackground.swift`): 안드로이드 스토어 판에서 이 설정이 보이는 곳은 번개러닝 상세 사진 포스터의 비 · 눈 효과(`FlashPoster` 의 `WeatherLayer`)뿐이다 —
    같은 식 · 같은 수의 `WeatherLayer` · Open-Meteo 요청(좌표 소수 한 자리 · 30분에 한 번 · 마지막 위치만)을 옮겼고, 번개 상세 화면이 생기면 사진 위에 `CurrentWeatherLayer()` 를 얹는다
    (iOS 에는 아직 번개 상세 포스터가 없다 — 함께 뛰기 묶음).
  - 러너 레벨 시트 "다음 레벨까지 5,800걸음"은 한 줄(390pt 폭에서 넘치면 15pt 로, 그래도 넘치면 두 줄).
  - 안드로이드와 다른 곳: 지갑 앱이 없으면 App Store 검색(안드로이드는 Play 의 그 앱) · OKX 는 `okx://` 를 여는 앱에(안드로이드는 패키지를 정해 보낸다 — iOS 는 앱을 지정할 수 없다,
    MetaMask 는 유니버설 링크라 그 앱이 있을 때만 연다) · Rabby 는 링크를 이 폰에만 · 10분 동안 복사하고 `rabby://` 로 앱을 연다(안 열리면 App Store) ·
    날씨는 효과가 처음 보일 때 묻는다(안드로이드는 러닝 탭에 올 때 — 보일 곳이 없으면 위치를 보내지 않게) · 시트는 iOS 시트.
  - 시작 화면 · 업데이트 필요 화면의 바탕은 장소 사진 부품(`PlacePhoto` — 망원, 밝게 낮 · 어둡게 저녁)으로(`SpotPhotoBackdrop`). 시작 화면은 안드로이드 `LaunchScene` 그대로
    (사진 0.3초에 나타남 · 워드마크 44% 높이에서 왼쪽으로부터 0.5초 · 아래 120 × 2 로딩 선). 안드로이드는 두 화면에 날씨 효과를 얹지 않는다 — 날씨는 번개 상세 포스터 사진 위에만.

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
| 러닝 연결 | `RunController` · `RunStore` · `RunServerAPI` | 러닝 · 체크포인트 · 저장본에 `RunGroupTag`(예전 저장본도 읽힘) · `record_session` 의 `p_party_size` = 함께 출발한 인원 · 기록된 뒤 `session_tag_crew`(2차 — 받을 때까지) |
| 검사 | `StepUpTests/TogetherRulesTests.swift` | 서버 시각 · 번개 목록 · 출발 시각 · 2분 · 서버가 끝낸 크루 러닝 · 결과 확정 · 거절 글 · 방 차례 · 보내는 인자 · 예전 체크포인트 |

2차(같은 날) — 남은 것 채움:

| 묶음 | 파일 | 무엇 |
|---|---|---|
| 코스 · 신발 | `Features/Together/LobbyCrewParts.swift` · `Core/Together/TogetherCrewModels.swift` | 크루 대기실의 지금 코스 · 진행자만 코스 정하기 / 바꾸기 / 빼기(`party_set_course` — 판 + 1, 진행자 뺀 준비 풀림) · 공유 코스(`course_feed`) · 지도에서 직접 그리기(누른 곳을 곧은 줄로 · 300점 · 100km, 출발점으로 잇기 · 되돌리기) · 크루 러닝에 신을 신발(`party_pick_shoe`) |
| 크루 만들기 · 관리 | `Features/Together/CrewManageViews.swift` | 색 넷 · 이름 · 소개 · 가입 방식(`crew_create_card` 요청 번호 + `crew_set_join_policy` 세 번까지 — 안드로이드 `CrewMakeV3`), 크루장: 가입 신청 승인 / 거절 · 크루장 넘기기 · 내보내기 |
| 크루 채팅 | `Features/Together/CrewChatView.swift` | `crew_chat_sync` 4초(바뀐 판만) · 글(요청 번호) · **내 러닝 기록 보내기만**(최근 30개 → 기록 카드 그림 → JPEG base64 180,000자 안, 갤러리 · 카메라 없음) · 읽음 · 지움 / 숨김 · 드나듦 줄 |
| 혼자 남음 · 되살리기 | `PartyStore` | 서버가 혼자 남은 크루 러닝을 끝내면(`reward_until` 앞) 로컬 알림 · 진동 한 번, 그 시각에 멈춤. 되살린 모임 러닝은 함께 뛰기가 이어 받아 `party_ping` · `crew_run_beat` 를 다시 낸다 |
| 출발 연출 | `MainTabView` · `PartyStore.launchOverlayFrom` | 러닝 탭의 `RunCountdownOverlay` 를 앱 맨 위에 — 서버 출발 시각 3.76초 전부터, 끝나는 때 러닝이 켜진다 |
| 크루 적기 | `RunController.tagCrews` · `SavedRun.crewTagged` | `session_tag_crew` 를 기록된 크루 러닝마다 받을 때까지(끊기면 다음 올리기 때) |
| 번개 제목 | `ios/tools/import_strings.py` · `TogetherRules.flashTitles` | 안드로이드 string-array 를 `이름.번호` 키로 옮긴다 — 번개러닝 열기(`flash_open_quick` 의 p_title) · 모집 글의 기본 제목은 열 개 가운데 하나 |
| 검사 | `StepUpTests/TogetherCrewTests.swift` | 경로 글이 서버 형식 · 그린 코스 한도 · 점 줄이기 · 크루 이름 · 색 · 채팅 합치기 · 동기화 줄 · 사진 한도 · 혼자 남음 · 번개 제목 열 개 · 크루 적기 |

안드로이드와 다른 곳 · 남은 것:
- 대기실은 모달이 아니라 함께 뛰기 탭 자리를 채운다(러닝 탭의 러닝 화면과 겹쳐 띄우지 않게). 크루 결과는 러닝 결과 화면이 아니라 함께 뛰기 탭 위 카드.
- 대기실 듀얼 레일 · 사진 터널 · 코스 지도 미리보기 · 참가자 격자 모양은 없다(목록 모양). 코스가 바뀌었다는 창(`crew5_course_updated_*`) 없이 대기실 줄이 바뀐다. 내 코스(폰에 저장한 코스)는 iOS 에 아직 없어 공유 코스 · 그리기만.
- 고른 신발은 서버가 `party_state` 로 돌려주지 않아 이 폰이 기억한다(앱을 다시 열면 "내 신발"은 신은 신발로 보인다 — 서버에는 남아 있다).
- 위치 공유(`party_share` · `party_live`) · 진행자 내보내기 · 크루에 알리기 · 공유 링크 없음.
- 크루 채팅: 답장 · 공지 · 검색 · 신고 · 알림 끄기 · 이전 대화 더 읽기 · 크루장의 숨기기 · 내 메시지 지우기 메뉴는 없다(서버 상태는 그대로 그린다). 채팅 목록 화면 없이 크루 홈에서 들어간다.
- 크루 만들기 뒤 크루 명함(23길) · 소개 고치기 · 모집 설정 · 해산 없음.
- 혼자 남음은 알림 한 번(1분 동안 되풀이하는 소리는 없다) · 러닝 화면의 남은 초 띠 없음.
- 동네 이야기(장소 · 지도) · 땅따먹기 · 크루 순위는 아직 없다.

서버에 필요한 것: 없음(지금 함수 그대로).

### 함께 뛰기 3차 — 크루 · 대기실 · 결과를 라이브 안드로이드 그대로(일꾼 B2, 2026-12-02)

| 무엇 | 파일 | 캡처 |
|---|---|---|
| 크루 탭(`CrewTabV3`) — 내 크루 머리(⌄ 크루 고르기 시트 · 다른 크루 찾기) · 예정 러닝 큰 카드(지도 · 자리 고리 `SeatRing` · 만나서 / 랜선 알약 · 인원 칩) · 방 줄 · 열린 방 없음 / 크루 찾기 띠 · 범위 칩(근처 5km · 전국 · 모집 중) · 크루 줄 | `Features/Together/CrewTabV3.swift` | `C_crew-07_tab` · `C_crew-01_find` |
| 크루 보기(명함 `CrewDetailV3`) — 머리 그림 · 이번 주 숫자 · 소개 + 분위기 칩 · 모이는 곳 지도 · 달리는 때 · 가입 방식 · 크루원 · 아래 큰 버튼(신청 · 바로 가입 · 쉬는 중 · 꽉 참 · 기다림(누르면 신청 취소) · 크루원 · 관리) · 가입 신청 시트(`crew_apply`) | `CrewDetailV3.swift` · `Data/Together/TogetherServer+CrewV3.swift`(`crew_feed?id=` · `crew_home` · `crew_week` · `crew_apply` · `crew_application_cancel`) | `C_crew-02_view` · `03_join_request` · `04_join_waiting` |
| 크루 홈 V3 — 같은 머리 · 이번 주 숫자 · 이번 주 많이 달린 크루원 · 더 보기 줄(채팅 · 다음 모임 · 크루 달리기 · 공지 · 크루원 · 관리) · ⋯ 메뉴(소개 · 크루원 · 게시판 · 같이 달리기 · 관리 / 나가기) | `CrewHomeV3.swift` | `T07_크루홈` |
| 번개 대기실(`FlashLobbyV3`) — 머리 · 전국 지도(내 자리 · 고른 거리, 남의 자리는 서버가 안 보냄) · 파란 남은 시간 카드 · 3분 줄(`FlashEarlyLine`) · 스댕이 트랙 거리 배번 · 준비 마감 막대 · 방에서 나왔어요 창 | `LobbyFlashV3.swift` | `V3_02_번개대기실` · `02b` · `03` |
| 크루 랜선 대기실(`CrewRemoteLobby`) — 머리 "크루, 랜선" · 전국 지도 · 크루원 거리 알약 · 보라 남은 시간 카드 · 배번 · 준비 마감 막대 | `LobbyCrewV3.swift` | `C_crewopen-02_remote` |
| 크루 · 번개 결과(`RunV3Result` Crew · Flash) — 크루 줄 · 만나서 / 랜선 / ⚡번개 알약 · 함께 달린 사람 · 보상 이름과 값 줄 + 받은 SUP(서버 확인 뒤) · 한 문장 · 레벨 업 줄 · 크루는 공유 주 버튼 + 완료 | `ResultTogetherV3.swift`(러닝 탭 `RunTabView` 가 `group != nil` 이면 이것 — 한 줄) | `07_크루러닝결과` · `07b` · `13_번개러닝결과` |
| 지도 투영 — `CrewV3MapBox` 가 앱 `StepUpTileMap` 과 같은 맞춤(가장자리 40 · 연속 배율, `CrewMapProjection`)으로 사람 · 스댕이를 좌표에 그린다. 캡처는 `CrewMapShot.provider`(같은 투영으로 타일을 받아 줄임) | `CrewTabV3.swift` · `StepUpTests/Shots/TogetherCrewShotsTests.swift` | |

B2 2차(같은 날 — "Not done" 끝까지):

| 무엇 | 파일 | 캡처 |
|---|---|---|
| 만나서 방(meet-08 · 09 · 10) · 현장 대기실(13 · 14) · 놓친 출발(16 — 덮는 화면, 혼자 달리기 · 크루 홈) · 진행자가 취소(17 — 가운데 창) · 진행자 바뀜 띠(18) · 방 ⋯ 메뉴(코스 · 명단 · 신발 · 크루에 알리기 · 방 취소 / 나가기) · 명단(진행자 내보내기 `party_kick`) · 확인 시트 · 크루에 알리기(`crew_chat_send`) | `LobbyMeetV3.swift`(`PartyStore` 확장 — `terminal` · `handover` · `kick` · `cancelRoom`) | `C_meet-08` ~ `18` |
| 크루 달리기 열기 나머지 — 만나서 정하기(지도 위 정원 자리 · 장소 · 코스 · 오늘 / 내일 / 주말 / 다른 날 배번 · 달력 · 시각 · 정원) · 장소 고르기(찾기 · 지도를 눌러) · 코스 고르기(그리기 · 크루 코스 · 코스 없이) · 열었어요(공유 · 방으로 가기) — `party_create_v2` 에 좌표 · 코스까지 | `LobbyOpenMeetV3.swift` · `LobbyCrewV3.swift`(`CrewOpenV3Screen`) | `C_crewopen-03_meet` · `C_meet-07_opened` |
| 크루 관리 V3(크루 카드 · 가입 신청 · 멤버 관리 · 모집 설정 `crew_set_recruiting` · 주간 목표 `crew_set_goal` · 운영 설정(해산 `crew_dissolve`)) | `CrewManageV3.swift` | `U3_크루_관리` |
| 크루 결과 공유 = 안드로이드처럼 "크루에 기록 공유"(받는 크루 · 글 미리보기 · 경로 그림 켜기 → 크루 채팅, B1 의 `ChatPhotoEncoder` · `RunRecordCard`) · "더해질 수 있어요"는 서버 규칙(`shoe_rules_v4` together 의 topup_hours) 창 | `ResultTogetherV3.swift` | |
| 근처 칩 = 지금 자리의 동네 이름(`PlaceSearch.areaName`) · 전국 지도는 가장자리 12 로 맞춤(안드로이드처럼 크게) | `CrewTabV3.swift` | |
| 시트가 닫히기 전 대기실을 덮으려다 열리지 않던 것 — 크루 달리기 열기 시트가 다 닫힌 뒤(onDismiss)에만 대기실을 덮는다 · 만나서 방을 연 뒤 "방으로 가기"는 시트를 닫고 연다 | `TogetherTabView.swift` · `LobbyCrewV3.swift` | |
| 크루 · 번개 달리는 중 — 지도 위 왼쪽 위 알약("퇴 퇴근런 크루, 만나서" · "⚡ 번개러닝")을 **러닝 탭 `RunTabView` 의 `RunningView` 위 겹 하나**(`.overlay { TogetherRunningBandV3() }`)로 — 러닝 일꾼 파일에 한 줄 | `ResultTogetherV3.swift` | |

남은 것(B2):
- 크루 · 번개 달리는 중의 보라 기록 카드 · 크루 체력 줄 · "4명 함께" 트랙(R1 · R2 · R4 · R10 ~ R14)은 러닝 화면 안쪽이라 러닝 일꾼(C2) 몫 — 지금은 알약만 덮는다.
- 크루 관리의 크루 소개 수정 · 모임 정보 수정은 크루 보기로 간다(편집 화면 `crew_update_profile` · `crew_update_running` 없음). 가입 신청 · 멤버 관리는 예전 iOS 크루 관리 화면.
- U3 의 크루원 프로필 · 주간 기록 · 모임 · 모임 참석자 · 레벨 화면은 아직 없다(B1 이 채팅 쪽 명함 · 공지를 만들었다).
- 장소 고르기는 지도를 눌러 고른다(안드로이드는 지도를 움직여 가운데 핀) · 크루 결과의 크루 색은 크루 id 로 고른 색.

## 러닝 탭 보강(일꾼 C, 2026-12-02)

| 무엇 | 파일 |
|---|---|
| 러닝 홈(C1): 러너 레벨(`runner_me`) · 오늘 적립 남은 시간(`my_economy` 남은 에너지 × 600 ÷ 착화감 ÷ 분당 165) · 오늘 걸음(보상 걸음) · 오늘의 보상 막대(`box_status` 눈금 · 확인 중 걸음 · 다음 보상 · 연속) · 지금 신은 신발(이름 · 등급 · Lv · 신발 수명 %, 수리 → 신발 탭) · 걸음 상자 알림 | `Features/Run/RunHomeView.swift` · `RunHomeModel.swift` · `Data/Run/RunHomeAPI.swift` |
| 러닝 시작 메뉴(혼자 러닝만 열림 · 챌린지 · 코스 · 다이어트는 자물쇠 "준비 중") → 출발 전 신발 확인(남은 내구도 · 적립 분은 신발과 오늘 에너지 중 먼저 끝나는 쪽 · 닳았으면 수리 먼저) → "출발할까요?" → 기록 시작 → 3 · 2 · 1 · 0 · StepUP! 연출(누르면 걷힘, 기록은 출발을 누른 순간) | `Features/Run/RunStartFlow.swift` · `RunTabView.swift` |
| 달리는 중: MapKit 지도(지금 자리 따라가기 · 경로 선 · 두 손가락 확대만), 1km 구간(소리 · 진동 · 지난 구간 페이스 줄), 신발 수명 % 미리보기(1분마다 5) · 20 · 10% · 다 씀 알림 · 다 씀 띠, "위치 신호 약함" 띠(30초 · 40걸음) | `Features/Run/RunMapView.swift` · `RunningView.swift` · `Core/Run/RunEngine.swift` |
| 잠금화면 · 다이내믹 아일랜드 현황(Live Activity — 시간(스스로 흐름) · 거리 · 페이스 · 일시정지) | `ios/StepUpLiveActivity/`(위젯 확장 타깃) · `Features/Run/RunSystem.swift` |
| 내 기록 목록 · 상세(서버 확인 금액 · 판정 까닭 · 1km 구간 · 경로 지도) — 이 폰에 남은 이 계정 러닝 | `Features/Run/RunHistoryView.swift` |
| 하루 걸음 올리기(`steps_sync` — CMPedometer 어제 · 오늘, 바뀐 날만) → 걸음 상자(`step_box_claim`) · 업로드 보조 `BGProcessingTask`(번들 ID + `.upload`) | `RunHomeModel.swift`(`DailyStepsSync`) · `RunSystem.swift` |
| 러닝 아이템: 출발 전 확인에서 고르기(`ItemsStore` — 가진 것만 · 덮이는 배수는 못 고름) → "출발"에서 `arm()` → 러닝이 켜지면 시작 시각에 묶음 → 올리기 차례 ②(`run_items_use`, 과속 신고 다음 · `record_session` 전, 끊기면 러닝을 보내지 않음) | `RunStartFlow.swift` · `RunController.swift` · `RunUploader.swift` |
| `record_session` 의 `p_boost_bps` · `p_faction` = 올릴 때 신은 신발(안드로이드 `equippedBoostBps` · `Faction.of`) | `RunController.swift` · `RunServerAPI.swift` |
| 규칙 검사 | `StepUpTests/RunHomeRulesTests.swift` |

안드로이드와 다른 곳:
- 효과음: 1km · 경고(과속 · 오래 멈춤 · 신발 다 씀)는 안드로이드와 같은 파일(`sfx_run_km` · `sfx_run_warning`)을 `SoundPlayer.run` 으로 — 앱이 뒤 · 화면 꺼짐이면 시스템 소리로 같은 파일. 신발 20% · 10% 는 진동만.
- 신발 수명 · 적립 분은 효율 포인트의 닳음 · 에너지 배수(0119 `wear_mult` · `energy_mult`)를 셈하지 않는다(1분마다 5, 착화감만). 포인트를 많이 넣은 신발은 실제보다 조금 길게 보일 수 있다 — 끝난 뒤 값은 서버 값.
- 신발 이름은 도감 키(`shoe_<모델>`)가 있으면 그것, 없으면 등급 이름(신발 별명 `ShoeNickname` · 신발 그림은 신발 탭 일꾼 몫).
- 메뉴의 크루 · 번개 칸 · 이번 주 순위는 두지 않았다(크루 · 번개는 함께 뛰기 탭).

남은 것:

서버에 필요한 것: 없음(모두 지금 있는 함수 — `runner_me` · `box_status` · `my_economy` · `my_sneakers` · `shoe_rules_v4` · `steps_sync` · `step_box_claim`).

- `p_boost_bps` 는 0, `p_faction` 은 빈 글자로 보낸다(안드로이드는 신은 신발의 배수 · 속성 — iOS 에 신발 화면이 아직 없다). 서버는 적립을 스스로 셈한다.
- 출발 신발(`p_sneaker`)은 시작 뒤 `my_economy` 의 `equipped_id` 를 물어 채운다(못 받으면 0 — 서버가 올릴 때 신은 신발로).
- 러닝 아이템 묶기(`run_items_use`) · 크루 표시(`session_tag_crew`) · 코스 기록은 없다(혼자 러닝만).
- 1km 랩(코칭) · 신발 내구도 미리보기 · 신발 다 씀 경고 · 잠금화면 현황(Live Activity) · 지도 · 3·2·1 연출 · 출발 전 신발 점검 · 소리 · 진동 · "위치 신호 약함" 띠는 아직 없다.
- 하루 걸음(`steps_sync`) · 걸음 상자 · 업로드 보조 `BGProcessingTask` 는 아직 없다.
- 러닝 기록 목록 · 상세 화면은 아직 없다(결과 화면 한 번만).

(러닝 탭 보강) 2차(같은 날):
- 오늘의 활동 시트(러닝 홈 "오늘 걸음" 칸을 누르면): 오늘 러닝 걸음 · 목표 · 남은 걸음, 러닝 시간 · 오늘의 SUP(서버가 확인한 러닝만), 이번 주(주간 상급 상자 · 스텝 서지) · 연속,
  목표 바꾸기(`profile_set_daily_goal` — 범위 · 단위는 `shoe_rules_v4` 의 goal, 4,000 ~ 20,000 · 500, 오늘 보상 걸음이 있으면 내일부터 — 서버가 정하고 앱은 `goal_next` 로 알린다) — `Features/Run/RunSheets.swift`.
- 러너 레벨 ⓘ → 내 정보 묶음의 `RunnerLevelSheet` 재사용 · 레벨업 / 처음 본 요약 시트(`Core/Run/RunnerLevelNotice.swift` — 안드로이드 `RunnerLevelNotices`, 계정마다 본 값 · 닫아야 본 것,
  러닝 탭 첫 화면에서만 · 러닝 중 · 결과 · 점검 중 아님).
- 달리는 중 위치 꺼짐 · 대략 위치 띠(권한 · 정확도가 바뀌면, 위치가 다시 오면 거둠).
- 출발 전 확인의 "신발 교체" → 내 신발 목록, 1초 꾹 눌러 신음(신발 묶음 `ShoesStore.equip` = `sneaker_equip`), 확인된 뒤 점검으로.
- 신발 수명 · 적립 분 · 달리는 중 닳음은 서버 규칙 그대로: `shoe_rules_v4` 의 등급 `point_rate_bps` · `stats`(wear_per_minute · eff_wear_exp · eff_energy_exp · steps_per_energy)로
  효율 포인트 배수(`RunShoeRules.apply` — 안드로이드 `lifeSecOf` · `energyMultOf`, 5판 신발 · IMPORT · MINT 는 1). `stats` 가 없는 예전 서버는 부작용 없음(LEGACY).
- Live Activity 일시정지 / 다시 달리기 버튼(`LiveActivityIntent` — `RunPauseIntent` · `RunResumeIntent`, 앱 안에서 `RunController.pause/resume`).
- 리뷰 요청: 결과 화면(서버가 확인한 러닝 · 확인된 러닝 3번 이상) · 러닝 홈(내 정보 묶음 `ReviewRequest.shouldAskOnHome`) → `requestReview`(StoreKit) → `markShown`.
- 걸음 상자 도착 로컬 알림(알림을 허용한 사람에게만 · 하루 하나).

남은 것(2차 뒤): 카운트다운 · 일시정지 · 결과 효과음(재생기는 있다 — 아래 "효과음") · 출발 전 배터리 안내(iOS 는 해당 없음) · 손상된 5판 신발 줄.

(러닝 탭) 4차 — 안드로이드 캡처와 맞대기(2026-12-02):
- 혼자 러닝 결과 = 안드로이드 `RunV3Result`(`Features/Run/RunResultView.swift` — 머리 ✕ · 기록 저장됨 · ⋯, 지도 너비 66%, 76 거리 + 혼자 러닝 알약, 시간 · 평균 페이스 · 걸음,
  과속 · 신발 다 씀 빨간 줄, 보상 카드(받은 SUP 는 서버 확인 뒤만 · 확인 전 "예상 보상 · 확인 중" · 무효 "자세히 보기" · 받지 못함 "보상 내역 보기"), 신은 신발 + 수리, 완료).
  ⋯ 시트: 기록 공유(시스템 공유 — 글만) · 내 러닝 기록 보기 · 삭제(이 폰의 기록만, 올리는 중이면 지우지 않음 — 안드로이드 `RecordDeletion`).
- 출발 전 확인의 안쪽을 상태 없는 `RunShoeCheckContent` 로(캡처 solo01 · solo02).
- 내 기록 = 안드로이드 `RecordsScreen`(`Features/Run/RunRecordsView.swift` — 주 · 월 · 전체, 파란 줄무늬 카드, 배번 칸, 기록 줄, 기간 시트). 합계는 무효를 뺀다.
- 크루 순위 = 안드로이드 `CrewRankScreen`(`Features/Run/RunCrewRankView.swift` — `weekly_crew_board`, 트랙 장면 · 순위 목록 · 더 보기). 러닝 시작 메뉴의 순위 링크가 연다.
- 레벨업 · 처음 본 요약 시트는 안드로이드 시트 글(`RunSheetText`) · 확인. 소리: 받은 SUP(`sfx_sup_receive` — 결과에서 확인 전을 본 뒤) · 레벨업(`sfx_achievement`).
- 남은 것: 개인 순위(예전 리더보드 화면 — 크루 순위 머리의 "개인 순위") · 내 기록의 통계 화면("통계 ›") · 러닝 권한 안내 흐름(`RunPermissionFlow` — iOS 는 시스템 창을 곧바로 띄운다) ·
  공유 카드 그림(안드로이드 `RunShareSheet`).

(러닝 탭) 5차(2026-12-02):
- 달리는 중 지도 카드에 ⋯(러닝 정보 시트 — 시간 · 거리 · 목표 · 달성률 · 수정 · 선택한 코스 · 지금 속도 · 내구도 · 측정 까닭 · 멈춘 뒤 저장 없이 종료) ·
  지도 크게 보기(`RunFullMapView`) · 목표 수정 시트(0.5km, 1 ~ 42) · 저장 없이 끝내기(`RunController.discard` — 기록을 남기지 않음). `Features/Run/RunLiveSheets.swift`.
- 내 기록 "통계 ›" → 통계 화면(`Features/Run/RunStatsView.swift` — 주간 · 월간, 이전 · 다음, 막대(눌러 고름), 가장 많이 달린 날, 고른 날 카드, 시간 · 평균 페이스).
- 혼자 러닝 권한 안내 카드(`Features/Run/RunPermissionFlow.swift` — 안드로이드 `RunPermissionFlow(minimal)`, 활동 → 위치 → 알림). iOS 는 거절한 권한을 다시 물을 수 없어 거절은 "설정에서".
- 공유 시트 · 카드(`Design/ShareSheet.swift` — 안드로이드 `StepUpShareSheet` · `ShareCards` 의 runMap · runRecord · runShoe, 9:16 1080 × 1920). 다른 화면도 `StepUpShareSheet(options:text:)` 로 쓴다.
  보낼 곳은 이미지 저장 · 더보기(시스템 공유 창) — iOS 는 인스타그램 · 카카오톡 · X 앱으로 그림을 바로 넘길 수 없다.
- 지도: 달리는 중 · 결과 · 기록 지도를 `RunTileMap`(공용 `StepUpTileOverlay` — MapTiler 타일 · 밝은 색, 흰 테두리 길 · 출발 점 · 끝 화살표 · 지금 자리 · 출처 글)으로.
  캡처는 `StepUpTests/Shots/ShotTiles.swift`(같은 타일을 그 자리에서 받아 붙임).
- 남은 것: 개인 순위(안드로이드 `LeaderboardScreen` — 남색 움직이는 바탕 · 크루 / 개인 판 · 규칙 시트 · 순위 공유)와 크루 순위 머리의 "개인 순위" 줄 · 통계의 "걸음 통계" 줄(예전 걸음 통계 화면) ·
  러닝 정보의 "코스 고르기"(코스 화면 없음).

(러닝 탭) C2 — 코스 · 걸음 통계(2026-12-02):
- 코스 규칙 `Core/Run/RunCourse.swift`(안드로이드 `RunCourse` · `CourseRewards` · `DemoCourses` 판 3 · 이탈 60m / 15초 · 완주 98%) · 검사 `RunCourseTests`.
- 서버 `Data/Run/CourseAPI.swift`(`course_feed` · `course_share` · `course_unshare` · `course_toggle_like` · `course_run_submit` · `course_leaderboard` — 안드로이드 `CourseApi` 같은 인자) ·
  폰의 코스 `Data/Run/CourseStore.swift`(파일 하나 — 기본 공원 코스 다섯을 심음, 고른 코스 · 녹화 표시는 UserDefaults, 게시판 서버 코스는 고를 때 한 벌 받아 둠).
  `record_session` 은 코스 인자를 받지 않는다(핸드오프의 p_course_* 는 크루 방 인자) — 코스 완주는 러닝이 기록된 뒤 `course_run_submit`(`SavedRun.courseTrack`, 끊기면 다음 올리기 때).
- 허브 `Features/Run/RunCourseHubView.swift`(코스 선택 K09 · 만들기 K10 · 게시판 K11 · 순위 K12 · 고르기 / 풀기 K13 · K14 · 올리기 K16 · 빈 K17 · 실패 K18). 입구는 러닝 정보 시트의 "코스 고르기 / 코스 보기".
- 코스 러닝 · 코스 녹화 러닝은 안드로이드처럼 예전 러닝 화면 `Features/Run/RunClassicRun.swift`(`RunLiveContent` — 코스 러닝 제목 · 진행 막대 · 점선 코스 · 이탈 K05 · 자유 러닝으로 K08 · 마칠까요 R04 · 기록 없이 R07)와
  예전 결과(`RunResultContent` — 코스 이름 · "코스를 완주했어요")를, 녹화 러닝은 결과 위에 코스 저장 K15. 러닝 중 코스를 고르면 그 자리에서 코스 러닝으로 바뀐다(안드로이드와 같다).
- 걸음 통계: 하루 걸음을 폰에 쌓는다 `Data/Run/DailyStepStore.swift`(계정마다 · 처음엔 CMPedometer 7일 · 그 뒤 하루 걸음 올리기가 어제 · 오늘을 큰 값으로) →
  `Features/Run/RunAnalyticsView.swift`(주간 / 3개월 — 막대 · 점선 목표선 · 그날 / 그 주 창 · 합계 · 하루 평균 · 최고 · 달성률 · 이달 거리 · 최근 러닝 · 달별 · 러닝 통계) · 기록 지도(`RunHistoryMapView`).
  통계 화면 아래 "걸음 통계와 기록 지도" 줄. 검사 `StepStatsTests`. 캡처 `RunCourseShotsTests`(안드로이드 캡처가 없어 이름은 iOS 가 정함).
- 장소 사진(2차): 안드로이드 `assets/backgrounds`(장소 40곳 × 시간대 넉 장 · 종류 대표 · spots.json, 19.2MB)를 `Resources/Backgrounds/` 로(`ios/tools/import_backgrounds.py` — 다른 묶음에 같은 이름이 있으면 건너뜀) ·
  규칙 `Design/RunBackground.swift`(안드로이드 `RunBackground.kt` 그대로 — 장소 + 시간대 → 장소 기본 + 색보정 → 종류 대표 → 망원 저녁, `kindFor` 는 자바 hashCode) · 그림 `PlacePhoto(place:lat:lng:seed:)`.
  코스 · 게시판 줄에 씀. **다른 묶음이 쓸 자리**(안드로이드 `rememberPlacePhoto` · `rememberSpotPhoto`): 시작 화면(`SplashScreen`) · 업데이트 필요(`UpdateRequiredScreen`) · 크루 상세(`CrewDetailScreen`) · 번개 상세(`FlashRunDetailScreen`) · 지도(`MapScreen`) · 함께 뛰기 첫 화면(`TogetherHome`) · 신발 카드(`ShoeCard`).
  `run_photos`(15장)는 지금 안드로이드 어디서도 그리지 않아 옮기지 않았다.
- 안드로이드와 다른 곳: 코스 만들기의 "마지막 러닝 길"은 이 폰의 마지막 러닝(앱을 다시 켜면 비어 있다 — 안드로이드도 프로세스 안에서만) ·
  CMPedometer 는 7일만 알아 처음 켜기 전 기록은 없다 · 기록 지도의 겹칠수록 밝게(Plus 섞기)는 옅은 선 겹침으로.
- 서버에 필요한 것: 없음.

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

- 2차(2026-12-02)에 더한 것: 가진 SUP 만큼 수리(`PartialRepair` — 안드로이드 `partialRepairOf`) · 수리 창의 안 올라간 러닝 안내(`RunController.pendingUploadCount`) ·
  행운 확률 시트(`luck_odds`, 상세의 행운 줄 ⓘ — 5판만) · 경험치 병(아이템 탭 카드 → 붓기, `xp_bottle_pour`) · 등급 무대(`GradeStage` — `Resources/Grade` 의 뒤 · 앞 효과 · 프레임) ·
  뽑기 결과 카드 뒤집기(모션 줄이기면 바로) · 결과 공유(그림 + 글, `ShareLink`) · 예전 도감 물 · 바람 · 번개 그림 · "러닝으로 상급 뽑기 N회" 알림(계정 · 한국 날짜와 함께 기억 — `DrawMemory.seenRunChances`).
- 상자 열기는 뽑기라 뽑기 연출과 같다(따로 상자 여는 화면은 없다). 10회 결과는 3칸 격자(안드로이드 5칸).
- 신발 카드 넘기기 · 기울기 빛 · 신발 상세 공유는 없다. 수리의 가진 만큼 분은 1분마다 5 로 어림(효율 포인트의 닳음 배수는 셈하지 않는다).
- 확률 강화(`forge_*`, 0118 전 서버 대비)는 만들지 않았다 — 서버에 경험치 강화가 있다.
- 오늘의 보상 막대 · 걸음 상자(`step_box_claim`)는 러닝 탭 몫이다.

### 서버에 필요한 것

- 없음 — 모두 지금 서버 함수(0116 · 0118 · 0119 · 0130 · 0131 · 0137)를 안드로이드와 같은 인자로 부른다.

### 3차(2026-12-02) — 라이브 안드로이드(스토어 판)를 줄 그대로

옮김: 머리(로고 · SUP) · 위 글자 탭 · 내 신발(`MineStage` · `MineListHead` · `MineChips` · `MineRow` · 정렬 시트) · 신발 도감(`SneakerDexContent`) ·
상세 3판(`DetailBodyV3` — 무대 · 레벨 고리 · 능력치 넷 · 네 칸 · ⋯ 신발 관리 · 아래 주 버튼) · 뽑기 메인(`DrawHome` — 무대 · SUP로 상자 사기 · 흰 카드) ·
뽑은 뒤(확인 중 · 상자 열기 · 결과 빵빠레 · 뽑는 중 5칸 뒤집기 · 10회 결과 2열 카드 · 공유) · 아이템 탭(`BagBodyV3` · 자세히 · 쓰기 시트).
공통 조각은 `Features/Shoes/ShoeKit.swift`(ShoeV3Parts · DrawV3Parts · V12ShoeCard · DrawCardBack · SupPill · StepUpTabs 와 같은 값).
안드로이드에 없어 뺀 것: 등급 프레임 그림(라이브 화면이 쓰지 않음) · 스토어 판에서 숨는 "러닝으로 상급 뽑기" 알림.

3차 2묶음(같은 날): 상세 · 뽑기 메인을 상태 없는 그림(`ShoeDetailContent` · `DrawHomeContent`)으로 나눠 캡처 · 수리(`ShoeRepairSheet` 고리 · 비용 카드) · 포인트(`ShoePointsSheet`) ·
이름(`ShoeRenameContent`) · 행운(`LuckOddsContent`) · 경험치 병(`XpBottleContent` — 꽉 찬 화면) · 강화 고르기(`ForgeEditContent` — 경험치 고리 · 넣을 신발 줄) ·
강화 결과(`ForgeDoneContent` — 레벨업 · 세 줄 · 금빛 대성공 칸) · 상자 받는 곳(`BoxSourcesContent` — 걸음 막대 · 연속 칸 · 레벨 5 · 10 · 15 · 20) · 기회 받는 방법(`DrawRulesContent`) ·
기회 내역(`ChanceHistoryContent` — `box_status` 의 recent) · 빵빠레 꽃가루 · 별 · 번쩍임(`DrawFanfare`) · 상자 열기 키프레임(`UnboxingStage` — 안드로이드 값 그대로) ·
아이템 상자 열기 장면 · 다 찼어요(`Features/Items/BoxScene.swift`) · 아이템 · 뽑기 머리의 알림 종(`HeaderBell`).

남은 차이: 거래소 시세판(SHOE_C_18 — 상세 ⋯ 의 "신발 거래소" 줄 · 모델 장, 거래는 멈춤) · 상자 사기 판(SHOEB_16 — 지금은 예전 상자 시트) ·
상자 받는 곳의 하루 걸음 상자 카드(iOS 에 서버 하루 걸음이 없다) · 무료 · 상급 기회 출처 시트(기회 내역 칸 · 무료 안내는 기회 받는 방법으로) ·
강화 결과의 효율 · 착화감 막대 끝(등급 최고값 대신 `ShoeGradeTops.fallback`) · 경험치 병 미리보기(통 크기를 모른다 — `my_shoe_xp` 는 % 만) · 꽃가루 자리(같은 씨앗이지만 난수기가 달라 자리가 다르다).
지갑 연결 시트(SHOEB_19)는 스토어 판 뽑기에 입구가 없어 만들지 않았다.
**2026-12-11: 아래 4차의 신발 거래소(`MarketViews.swift` · `MarketAPI.swift`)와 지갑 주소 연결은 iOS 앱에서 지웠다**(심사 2.5.19 두 번째 반려 — APP-STORE.md 5장). 캡처 `SHOE_C_18_market` · `PROFILE_04b_wallet_connect` 도 없다.

### 4차(2026-12-02, 일꾼 A2) — 거래소 · 상자 사기 · 기회 시트 · 남은 캡처

- 신발 거래소(`Features/Shoes/MarketViews.swift` · `Data/Economy/MarketAPI.swift` — 안드로이드 `MarketBoardScreen` · `MarketModelScreen`): 상세 ⋯ 신발 관리의
  "신발 거래소" 줄 → 시세판(거래 가능 SUP · 거래 멈춤 띠 · 등급 칩 · 모델마다 마지막 거래) → 모델 장(시세 셋 · 매물 · 구매 입찰 · 체결 내역).
  **거래는 멈춘 채**(`MarketFeature.trading = false` — 안드로이드 `MarketFeature.TRADING`): 입찰 · 판매 등록 · 구매 · 판매 버튼은 막혀 있고 보내지 않는다,
  올린 매물 · 입찰은 시세판 아래 "내 거래"에서 거둔다(`market_cancel_listing` · `market_cancel_bid`). 뷰는 REST GET(`SupabaseService.restGet` — 같은 머리글 · 갈래).
  안드로이드와 다른 곳: 모델 번호 없는 장의 그림은 등급 무대 대신 등급 색 칸 · 모델 장의 판매 등록 · 입찰 창은 만들지 않았다(거래 멈춤이라 열리지 않는다).
- 상자 사기 판(`BoxShopView.swift` — 안드로이드 `BoxShopPage` 16): 꽉 찬 화면 · 파랑 빗금 / 보라 점 카드 · 확인 창(`BoxConfirmContent` — 같은 요청 번호로 다시).
  뽑기 메인의 "SUP로 상자 사기" 제목 · "사기" · 상자 받는 곳 링크가 이 판을 연다. 예전 상자 시트(`BoxesSheet`)는 지웠다.
- 기회 시트(`DrawChanceSheets.swift`): 기회 내역의 남은 기회 칸 → 무료 / 상급 기회 시트(스토어 판 `FreeChancesSheet` · `PremiumChancesSheet`),
  무대의 "무료 기회 안내" → `FreeEmptySheet`(상급 칸이 보이면 "상급 뽑기 보기"). `DrawStatus.signupGranted` 를 읽는다.
- 상자 받는 곳의 하루 걸음 상자 카드 — 서버 `step_box_claim` 의 steps(안드로이드와 같이 시트를 열 때 부른다, `RunStepBox.steps` 를 더했다).
- 경험치 병 미리보기 — `my_shoe_xp` 의 xp · need(`ShoesStore.xpTank`). 강화 결과의 효율 · 착화감 막대 끝은 서버 `shoe_rules_v4` 등급 값.
- 수리 시트의 몸을 상태 없는 `ShoeRepairContent` 로 나눴다(캡처). 기회 내역 뒤로는 곧은 화살표.
- 캡처 더: `SHOE_C_18_market` · `SHOEB_16_shop` · `SHOE_C_07_repair` · `07b_repair_free` · `SHOEB_14_result` · `14c` · `14e` · `14l` · `SHOEB_15_ten`.
- 남은 것: 포인트 시트 캡처(`SHOE_C_06` — 시트가 AppModel 을 바로 읽어 상태 없는 몸으로 나눠야 한다) · 상세 ⋯ 의 "신발 기록" 줄(iOS 에 신발 기록 화면이 없다).
- 서버에 필요한 것: 없음.

## 효과음 (일꾼 A 2차)

(2026-12-12 — 아래는 처음 옮길 때의 기록이다. 지금은 배경음 · 스댕이 방 소리가 없고, 소리는 화면이 실제로 내는 22개뿐이다 — 맨 아래 "33.2 둘째 · 셋째" 절.)

- 파일: `ios/tools/import_sounds.py`(ffmpeg) — `app/src/main/res/raw/*.ogg` → `ios/StepUp/Resources/Sounds/`(효과음 `sfx_*.caf` IMA4 · 배경음 `bgm_*.m4a` AAC, 이름 그대로). 소리를 바꾸면 안드로이드 ogg 를 바꾸고 다시 돌린다(`--check` 는 이름만 맞대어 봄).
- 재생: `Core/Sound/FeedbackCue.swift`(안드로이드 `FeedbackCue` · `AmbientScene` 과 1 : 1 이름 · 파일) · `SoundPlayer.swift`. 규칙: 효과음 기본 켬 · 버튼 누름 소리(Tap · Back · PupTap) 기본 끔 ·
  무음 스위치를 따름(오디오 세션 `.ambient`) · 다른 앱 음악은 소리 동안만 줄임(`.duckOthers`, 끝나면 세션을 내려 돌려줌) · 동시에 4개 · 앱이 앞에 있을 때만(러닝 소리는 `run` — 뒤면 시스템 소리) · 진동은 설정 "진동"이 켜져 있으면 함께.
- 화면에서 부르기: `FeedbackCue.drawFlip.play()` · 반복 소리 멈춤 `SoundPlayer.shared.stop(.drawShuffle)` · 스댕이 방 배경음 `SoundPlayer.shared.setAmbient(.pupRoom(stage:))`.
- 단 곳: 뽑기(섞기 반복 · 뒤집기 · 등급 공개) · 강화(기다림 · 성공 / 레벨업 · 거절) · 수리 끝 · 신기 · 포인트(한 칸 · 나누기 끝) · 경험치 병 · 아이템(고르기 · 쓰기) · 상자 사기 · 러닝 1km · 경고.
  다른 탭(러닝 카운트다운 · 일시정지 · 결과 · 함께 뛰기 · 내 정보)은 각 일꾼이 배치표 이름으로 부른다.

3차(2026-12-02 — 사용자 "iOS = 라이브 안드로이드를 그대로 복사"): 러닝 탭 화면을 안드로이드 Compose 를 한 줄씩 따라 다시 짰다.
- 부품: `Design/RunKit.swift`(RunTone · `ktext`(머티리얼 기본 글자) · `runText` · `stepUpRim` · RunSheetPanel · RunDialogPanel · CenterDialog · RunNotice · SmallButton · TextJoin).
- 러닝 홈 C1(HomeLevelCard · HomeShoeSection · PupBanner · PupSoonDialog — `PupFeature.OPEN = false` 그대로), 오늘의 활동(TodayActivity · TodayRewards · RewardTrack · 더 보기),
  하루 러닝 목표(GoalSheetBody), 러닝 시작(RunStartV3Body — 크루 카드 · 열린 번개 · 혼자 러닝 · 내 기록 | 크루 순위, 잠근 메뉴는 자리 없음),
  출발 전 확인(FreeRunShoeCheck · SoloShoeStage · SoloStatCells · SoloItemTiles · SoloStartConfirm · ShoePickV3), 시작 연출(FreeRunStartStage + `Core/Run/FreeRunStartMotion.swift`),
  달리는 중(FreeRunMapLive · RunShoeStrip · HoldEndPill · 잠금). 그림은 drawable-nodpi · assets 원본(`Resources/Run`).
- 안드로이드에 없어 지운 것: 러닝 홈의 걸음 상자 한 줄 · 출발 전 따로 뜨던 신발 고르기 시트 · 시작 연출의 "누르면 건너뛰기"(안드로이드는 터치를 막는다) · 시작 메뉴의 잠긴 칸 셋.
- 플랫폼이 달라 다른 곳: 리뷰 요청은 시스템 창(App Store 5.6.1 — 우리 팝업 대신, 때는 안드로이드 그대로 · 홈 4초 · 결과 2.5초) · 잠금화면은 Live Activity · 아이콘은 SF Symbols.
- 남은 것: 결과(RunV3Result) · 내 기록(RecordsV3) · 크루 순위(리더보드) · 러너 레벨 알림 시트 모양 · 기록 상세 · 권한 안내(RunPermissionFlow) · 소리(신발 묶음 재생기에 잇기).


### 알림 종 · 알림함(내 정보 일꾼 — 다른 탭이 쓰는 것)

- **`HeaderBell(red:unread:action:)`** (`ios/StepUp/Features/Profile/InboxStore.swift`) — 안드로이드 `MainHeader` 의 알림 종 그대로(회색 원 36 · 누르는 곳 48 · 벨 20 · 안 읽은 알림이 있으면 (+9, −10) 자리에 점 8).
  머리 줄 오른쪽에 `HeaderBell()` 를 넣는다 — **러닝 · 아이템 · 뽑기 머리는 파란 점(기본)**, 내 정보만 `HeaderBell(red: true)`. 신발 탭 머리에는 없다(안드로이드와 같게).
  누르면 알림함(`LinkRouter.shared.open(.inbox)` → 내 정보 탭 아래). 캡처에서는 `HeaderBell(unread: 2)` 로 수를 정한다.
- **`InboxStore.shared`** — 이 폰의 알림함(안드로이드 notifications 표). 안드로이드가 알림을 넣는 자리에서 같은 종류로 넣는다:
  크루 가입 `InboxStore.shared.add(type: InboxType.crewJoined, argText: 크루 이름, argExtra: 크루 id)` · 함께 달리다 나간 사람 `InboxType.partyMemberLeft`(argText 이름).
  로그아웃 · 삭제 때 비운다(`AccountSession.forgetOnPhone`). 설정 › 개인정보 "알림 기록 지우기"는 이 폰의 알림함을 비운다(iOS 알림 종류는 이 둘뿐 — 33.2 셋째 절).
- 알림 화면(`InboxView` — 내 알림 / 공지, 공지는 서버 `announcements` 익명 읽기 · 사본) · 공지 상세(`NoticeDetailContent`).

### 공용 지도 타일 · 장소 이름 (일꾼 B, 2026-12-02)

- `ios/StepUp/Design/MapTiles.swift` — 모든 지도가 깐다. 안드로이드 `MapTiles.kt` 와 같은 출처(MapTiler `streets-v2/256` 래스터, 키가 없으면 OSM 공용 타일) ·
  같은 밝은 색(`BrightMapFilter` 행렬을 `CIColorMatrix` 로) · User-Agent · 출처 글(`MapTiles.attribution`). SwiftUI `Map` 에는 타일을 깔 수 없어
  `StepUpTileMap`(MKMapView + `StepUpTileOverlay`, 선 · 핀 · 누른 자리)을 쓴다.
- 키: `ios/Config/Shared.xcconfig` 의 `STEPUP_MAPTILER_KEY`(안드로이드 MAPTILER_KEY 기본값 — 앱에 넣으라고 발급되는 공개 키) → Info.plist `StepUpMapTilerKey`.
- 장소 이름 · 지역 · 동네 이름: `ios/StepUp/Data/Together/PlaceSearch.swift` — 안드로이드 `PlaceSearchApi` 와 같은 MapTiler Geocoding 주소 · 종류 · 120m 시설 규칙.

### 함께 뛰기 B1 — 동네 이야기 나머지 · 크루 채팅 방 (2026-12-02)

| 무엇 | 파일 |
|---|---|
| 규칙(안드로이드 `Stories.kt` · `StoryRuns.kt` 같은 값): 본문 ↔ 제목 · 본문 나누기 · 1,000자(코드포인트) · 3일 붙이기 기간(한국 날짜) · 기록 칸 상황 11가지 · 한 줄 이야기 세 묶음 · 장소 버튼 셋 · 신고 사유 넷(개인정보 = OTHER + PRIVACY) | `Core/Together/StoryRules.swift` · 검사 `StepUpTests/StoryRulesTests.swift` |
| 서버: `story_create`(요청 번호 · 붙인 러닝) · `story_update`(러닝 바꿈 · 뺌 · 그대로) · `story_runs` · `content_report`(메모) · `post_feed` 한 줄 | `Data/Together/StoryServer.swift` |
| 이 폰 상태(계정마다): 숨긴 글 · 쓰다 만 글 · 최근 장소 다섯 · 확인 한 줄(올렸어요 · 고쳤어요 · 지웠어요 · 숨겼어요 + 되돌리기 · 임시저장) · 범위 | `Features/Together/StoriesStore.swift` |
| 목록: 지도 원 버튼 · 아래 주 버튼 "이야기 쓰기"(빈 목록이면 "첫 이야기 남기기") · 이어 쓰기 시트 · 장소 썸네일 → 그 장소 지도 · 숨김 걸러냄 | `StoriesTab.swift` · `StoriesList.swift` |
| 글쓰기: 기록 칸(붙임 · 경로 없음 · 기간 지남 · 붙일 수 없음 · 불러오는 중 · 실패 · 달리는 중 · 확인 전 · 붙이기 · 오래됨 · 처음 · 중립) · 기록 고르기 시트(전체 · 오늘 ~ 3일 전) · 장소(장소 고르기 · 쉽게 고르기 시트 · 위치 없음 시트 · 지도에서 고르기 · 확인) · 한 줄 이야기 · 본문 · 안내 한 줄 · 나갈 때 임시저장 / 계속 / 버리기 | `StoriesComposeModel.swift` · `StoriesComposeView.swift` · `StoriesComposeParts.swift` · `StoriesPlacePicker.swift` |
| 상세: 글쓴이 · 제목 · 본문 · 붙인 러닝 카드 · 장소 카드 · 좋아요(실패면 되돌림 + 한 줄) · 댓글(답글은 들여서) · 댓글 입력(200자 · 요청 번호 · 실패면 재시도) · 내 글 메뉴(고치기 · 지우기 확인) · 남의 글 메뉴(숨기기 · 신고 사유 넷 · 접수) | `StoriesDetail.swift` |
| 지도: 위 지도(장소 알약 · 글 수 · 기준점 · 범위) · 핀을 누르면 그 장소 글 · 전체 장소 · 아래 글 행 | `StoriesMap.swift` · `StoriesKit.swift`(`StoryPinsMap`) |
| 크루 채팅 방: 머리(크루 · 크루원 수 · ⋯) · 고정 공지 → 공지 · 날짜 줄 · 무리의 첫 줄에만 이름 · 크루장 라벨 · 내 메시지 읽지 않은 수 · 길게 눌러 답장 · 복사 · 지우기(서버가 허락한 것만) · 숨기기(크루장) · 신고 사유 셋 · 이전 대화 · 답장 원문으로 옮겨 강조 · 다시 연결 띠 | `Features/Together/CrewChatView.swift` · `Core/Together/ChatRoomModels.swift` · `Data/Together/ChatServer.swift` |
| 채팅방 정보: 공지 목록 · 공지 · 크루원(크루장은 멤버 관리) · 채팅 알림 켜기 / 끄기(`crew_chat_notify_set`) · 대화 검색(`crew_chat_search` → 그 자리로) · 크루 상세 · 크루 나가기 | `Features/Together/ChatInfoViews.swift` |
| 캡처 | `StepUpTests/Shots/StoriesShotsTests.swift` — T03 · T04 · T05 · T12 · T08 · U2_이야기_빈상태 · 쓰기_기록있음 · 기록첨부 · 장소고르기 · 범위시트 |

안드로이드에 입구가 없어 만들지 않은 것: "내 주변"(`StoryLocationScreen` — 안드로이드 목록의 `onOpenLocation` 은 받기만 하고 부르지 않는다. 캡처 U2_이야기_내주변 은 검사가 길로 바로 들어가 찍은 것).

안드로이드와 다른 곳 · 남은 것:
- 채팅 2차(같은 날): 크루장 공지 등록 · 수정 · 지우기 · 이을 모임(`crew_chat_notice_save` · `crew_chat_notice_delete` · `crew_meetings_upcoming`, 초안은 이 폰에) · 메시지를 공지로 · 고정 공지의 "관리" ·
  크루원 명함(07 — 가입한 날 · 이번 주 크루 러닝, 크루장은 내보내기) · 사진 크게 보기 · 혼자인 새 크루(30) · 새 메시지 N개 · 못 보낸 메시지 재전송 / 지우기(같은 요청 번호) ·
  머리 크루 그림(안드로이드 `CrewImage` — 이름 이미지 바탕 넷 · `crew_images` 사진) · 채팅 글자는 안드로이드 `blueText`(자간 없음, `chatText`). `ChatMoreViews.swift`.
  명함의 "공개 프로필 보기"는 iOS 에 공개 프로필 화면이 없어 두지 않았다. 공지의 모임 카드는 크루 달리기 화면으로 간다.
- T01 둘째 줄 얼굴 색: 공용 `faceColor` 는 안드로이드와 같다(자바 hashCode) — 캡처 견본(글 번호 · 연 사람)을 안드로이드 견본(502 현수 · 503 예린)으로 맞췄다.
- 이야기: 주변 지도의 확대 · 축소 · 다시 가운데로(옮긴 뒤에만) 버튼은 있다. 댓글 시각 자리는 안드로이드 weight 두 개와 같게(`StoryHalfSplitRow`). 로그인 만료 뒤 "로그인하고 계속 쓰기"는 임시저장 뒤 로그아웃(로그인 화면으로).
- 시트 높이는 내용만큼(`fitSheet`) — 손맛은 iOS 시트.

서버에 필요한 것: 없음.

## 1.23.1 (33) — 안드로이드 1.23.1 과 기능 맞춤 (2026-12-10)

main(안드로이드 1.23.1 · versionCode 33)을 합치고 iOS 에 없던 것을 옮겼다. 서버는 그대로다.
- 러닝 홈: 오늘의 활동 시트 A안(큰 걸음 / 목표 · 상자 눈금 막대 `RewardTrackA` · 이번 주 · 연속 · 목표 바꾸기, ⓘ 보상 받는 법 `RewardRulesSheet`) ·
  적립 시간 창(`EarnTimeSheet`) · 홈 카드 칸 끝 파란 › · 빈 막대 진하게.
- 큰 주 버튼(`PrimaryButton(large:)` 66 · 글자 20) — 러닝 시작 · 이 신발로 출발 · 수리 · 출발 확인. 혼자 러닝 줄 76. 달리는 중 일시정지 · 정지 반반 72(정지는 "종료" 글자).
- 달리는 중 기록 카드: 시간은 윗줄 혼자, 거리 · 페이스는 아랫줄 반반.
- 업적의 누적 거리는 그 계정의 러닝(무효 빼고).
- SUP 알약 폭 고정(148) · 종 없는 탭도 종 자리를 비움. 모든 번개러닝 목록이 비면 스댕이 카드(`FlashEmptyCard`).
- 번개 대기실 "나가기"(묻고 방에서 나오며 참여도 취소 — `leave_flash`, 내가 연 번개는 글이 남음) · 거리를 고르기 전 준비 못 함 · 준비 마감 막대 지움 ·
  번개 상세 ⋯(좋아요 · 번개 취소 · 참여 취소).
- 함께 달리는 사람 창(`RunTogetherSheet` — 트랙 카드를 누르면, 안드로이드 CR10): 공유를 켠 사람의 거리 · 내 위치 공유 켜기 · 끄기(`party_share` · `party_live`, 기본 끔 · 다음 방에서도).
- 러너 배지 "러너 Lv10"(`RunnerBadges` — 크루원 명단 · 대기실 명단, `runner_badges`).
- 앱 출석 `chain_check_in` · 판 알리기 `app_client_report`(계정 · 한국 날짜에 한 번 — `DailyCheckIn`).
- 업데이트 내역 1.23.1 한 줄(키 `pn_1231_icon`, 글은 `ios/tools/strings_ios.json` 의 iOS 판). 스댕이 키우기 · 라이트 글(`pup_` · `lite_` · `lsh_`)은 옮기지 않는다(`ABSENT_NAMES`).
- 옮기지 않은 것: 스댕이 키우기(스토어 판은 "준비 중") · LITE(테스트 판 전용).
- 상급 뽑기 칸(뽑기 탭 · 기회 받는 방법 · 기회 내역 · 아이템 탭 상자)은 늘 보인다(`DrawPanels.premiumShown` — 안드로이드 `PREMIUM_PANEL_SHOWN`, 2026-12-10 사용자 "상급뽑기가 있어야함"). 예전엔 상급 기회가 있을 때만 보여
  새 계정은 지갑 주소를 처음 연결한 순간 칸이 생겼다("지갑이 상급 뽑기를 연다" — 3.1.1 로 읽힘). 기회가 0 이면 무대 버튼은 "기회 받는 방법"(상급 쪽 — 상급 상자 · 지갑 주소 처음 연결),
  그래서 심사 메모 · 답장의 "Shoes › Draw › How to get chances" 도 새 계정에서 보인다. 안드로이드 스토어 판도 같은 날 늘 보이게 바꿨다(main 따로 PR).
- 뽑기 탭 상급 무대에서 바로 지갑 주소 연결(2026-12-10 사용자 "지갑 연결이 안 되어 있으면 바로 신발 › 뽑기 탭에서"): 상급 기회 0 · 연결한 적 없는 계정은 무대 버튼이
  "지갑 주소 연결하고 10회 받기"(`dv2_action_connect` iOS 글 — 안드로이드 블록체인 판 `PremiumMode.Connect`) → 지갑 고르기 창(`WalletConnectSheet`), 창을 닫으면 뽑기 현황을 다시 읽는다.
  연결한 적 있으면 예전처럼 "기회 받는 방법". 이 버튼은 빌드 33 에 없어 **33.1 로 다시 올려 낸다**.
- 지갑 주소 연결 완료 화면 다시(2026-12-10 사용자 "연결 끝난 뒤 알림창이 너무 허접", 안드로이드도 같게 — main 따로 PR): 글 세 줄 → 지갑 로고 위 파란 체크(튀어나오는 연출 ·
  모션 줄이기면 없음) · "지갑 주소를 연결했어요" · 이름 | 값 카드(지갑 · 주소) · "내 지갑 주소가 맞는지 확인해 주세요" · 받은 선물 카드(보라 점무늬 — 서버의 선물 칸 수가 연결 전보다
  늘어난 만큼만, `WalletLinkAPI.snapshot`) · 선물이 있으면 "상급 뽑기 하러 가기"(내 정보 · 설정에서 열었으면 `AppLink.drawPremium` 으로 신발 › 뽑기 › 상급, 뽑기 탭이면 그 칸) · 확인.
  글 `wc_done_*`(안드로이드 `wallet_connect.xml` 에 함께 — iOS 는 그것을 옮긴다). 알림 링크 `draw` 도 이제 뽑기 칸을 연다(예전엔 신발 탭까지만).

## 1.23.1 (33.2) — 지갑 주소 연결은 그대로 · 묶음에 숨어 있던 셋을 뺌 (2026-12-12)

1.23.1 (33.1) 이 12-11 에 2.5.19("숨겨진 기능 — 암호화폐 지갑")로 다시 반려됐다(두 번째). 반려된 두 빌드(32.1 · 33.1)를 그 커밋에서 다시 지어 묶음 안을 맞대어 보니
앱의 기능이 아닌데 들어 있던 것이 셋이었다 — 그것을 뺀다. **지갑 주소 연결은 남긴다**(사용자 결정 2026-12-12 "지갑 연결은 있어야함" — 화면에 보이고 설명 · 메모에 적는 기능이다.
12-11 에 한 번 통째로 뺐다가 되살렸다 — 커밋 72fe3014 가 뺀 것 가운데 지갑 주소 연결만 33.1 모양으로). 서버 · 안드로이드는 그대로다. 제출 글 · 차례는 APP-STORE.md(3장 · 4-3 · 4-4 · 4-5 · 4-5-1 · 5장).

- **뺀 것 ① Supabase SDK 의 지갑 로그인 코드**: 같은 판(2.55.8)에서 "Sign in with Web3" API 만 지운 사본을 쓴다 — `ios/scripts/ci_supabase.sh`(태그를 받아 커밋을 확인하고
  `ios/patches/supabase-swift-2.55.8-no-web3.patch` 를 댄다, 지우기만 90줄) → `ios/Vendor/supabase-swift`(커밋하지 않는다), `project.yml` 의 Supabase 는 `path`.
  워크플로 넷이 프로젝트를 만들기 전에 돌린다. 판을 올릴 때는 TAG · SHA · 패치를 함께. 반려된 32.1 · 33.1 의 실행 파일에는 `Web3Chain` · `Web3Credentials` · `ethereum` · `solana` ·
  `web3_provider_disabled` · `web3_unsupported_chain` 이 들어 있었다(SDK 2.54.0 부터).
- **뺀 것 ② 꺼 둔 신발 거래소**: `MarketViews.swift` · `MarketAPI.swift` · 신발 상세의 "판매" · "신발 거래소" 줄 · 글 87개. 상자 사기 판의 머리는 `ShopPageHeader`(`BoxShopView.swift`).
- **뺀 것 ③ 쓰지 않는 글**: `import_strings.py` 는 **iOS 코드가 부르는 키만** 싣는다(글자 그대로 쓴 키 + 이어 붙여 만드는 키 모양 — 7,313 → 2,586). 체인 기록 글(`ca_*` 53개)이 여기서 빠졌다.
  원장의 민팅 · 거래 · 맡김 · 체인 줄은 "기타 내역"(`ledger_other`)으로 보인다("쓴 SUP" 합계는 안드로이드와 같다 — `SPEND_MINT` 포함). 신발의 `chainState` → `place`(서버 칸 이름 `chain_state` 는 그대로 읽는다).
  **새 화면에서 키를 변수로 만들어 부르면**(`L(prefix + name)`) 도구가 그 모양을 알아야 싣는다 — `swift_templates()` 가 보간 · 이어 붙이기를 읽는다. 빌드 뒤 화면에 키 이름이 그대로 보이면 이것이다.
- **지갑 주소 연결(있다)**: `Features/Profile/WalletAddressLink.swift`(지갑 고르기 창 `WalletAddressSheet` · 완료 화면 · MetaMask / OKX 링크 · 서버 `wallet_link_challenge` · `my_wallet`) ·
  SUP 내역의 지갑 주소 줄(`WalletAddressRow`) · 연결된 계정의 지갑 주소 카드 · 뽑기 상급 무대의 "지갑 주소 연결하고 N회 받기" · 기회 받는 방법의 "지갑 주소 처음 연결" 줄 · `AppLink.drawPremium`.
  33.1 과 같은 화면 · 같은 글이다. 이름만 고쳤다 — 형 `WalletAddress*`, 글 키 `wl_address*` · `set_wallet_address` · `set_wallet_link`, 화면 표지 `wallet-address-*` · `wl-address`
  (web3 · WalletConnect 는 앱에 없는 기능 · 다른 SDK 의 이름이라 쓰지 않는다 — 낱말 검사가 그 이름을 막는다). 개인정보 매니페스트에 기타 금융 정보(지갑 주소).
- 이름: `WalletView` → `SupHistoryView` · `WalletLedger` → `SupLedger`(SUP 내역 화면의 형은 모두 `Sup*`), 길 `Route.sup`, 캡처 `PROFILE_04_sup_history`. 아이콘은 `s.circle`.
- 글 도구의 규칙: iOS 가 부르는 글에 블록체인 · 거래소 낱말(`CRYPTO_WORDS` · `MARKET_WORDS`)이 있으면 멈춘다. **지갑이라는 말(`WALLET_WORDS`)은 지갑 주소 연결 화면의 키(`WALLET_KEYS`)에서만** —
  다른 화면의 글에 들어오면 멈춘다. `L("…")` 로 부른 키가 없거나 `strings_ios.json` 의 키를 아무도 부르지 않아도 멈춘다. iOS 글 `shoe_rename_body` · `fxp_why_sell_unlocked`(거래소 말 없이).
- 낱말 검사 `ios/scripts/ci_words_scan.py`: 아카이브한 앱 묶음 전체에서 **앱에 없는 기능의 낱말**(web3 · WalletConnect · 이더리움 · 솔라나 · 체인 · NFT · 거래소 · 출금 …)을 찾는다 —
  예행(`ios-release-check.yml` 마지막 단계) · 올리기(`ios-release.yml` 아카이브 직후). `wallet` · `MetaMask` · `OKX` · 「지갑」은 막지 않는다(앱에 있는 기능이다).
  스위프트 소스의 글자도 본다(`--sources` — 15바이트 이하 글자는 실행 파일에 글자로 남지 않는다), 보여야 할 글자(`--expect`)가 안 보이면 통과로 치지 않는다.
  실행 파일은 Mach-O 구역을 읽어 기계어 · 서명은 빼고 본다.

## 1.23.1 (33.2) 둘째 — 숨어 있던 것 전수 조사 (2026-12-12)

사용자 "숨어 있는 기능 전부 조사해서 확실히 이번에 뿌리뽑게". 지갑 주소 연결은 그대로. 방법 둘 — ① 예행이 아카이브한 실행 파일의 글자를 넓은 낱말 목록으로 뽑아(`ios/scripts/ci_words_survey.py`,
예행의 "Words survey" 단계 — 막지 않고 적기만) 걸린 묶음을 하나씩 "앱의 기능인가 · 남의 SDK 인가 · 남은 흔적인가"로 가름 ② 소스에서 앱 진입점(`@main` · 위젯 · 검사)부터 닿는 형 · 함수를 따라가 닿지 않는 것을 찾음.

- **뺀 것**: 스댕이 방(iOS 에 없는 화면)의 소리 23개(`bgm_*.m4a` 4 · `sfx_*` 19)와 `AmbientScene` · `SoundPlayer.setAmbient` — 이제 앱에 든 소리(42개)는 `FeedbackCue` 가 부르는 것과 정확히 같다
  (`import_sounds.py` 가 `FeedbackCue.swift` 에서 이름을 읽고, `EconomyExtrasTests.testEveryCueHasABundledSound` 가 묶음과 맞대어 본다). 닿지 않던 화면 조각 17개 · 함수 5개
  (`CrewTabList` · `CrewRunResultCard` · `RunProblemCard` … · `EconomyAPI.forgeResult` · `StoryServer.commentDelete` …). SUP 내역 · 업적의 예전 종류(`SPEND_MINT` · `TRADE_BUY` · `TRADE_FEE` · `ESCROW_LOCK`).
  **정적 `Set` · 배열의 글자는 짧아도 실행 파일(`__DATA,__data`)에 그대로 보인다** — "15바이트 이하는 안 보인다"는 한 글자씩 쓴 리터럴 이야기다.
- **이름만 바꾼 것**: 도감 `SneakerDexView` → `ShoeGuideView` · 길 `.dex` → `.guide` · 글 키 `dex_*` → `guide_*`(영어 제목 "Shoe Collection") · `vault_*` → `closet_*` · `mintNumber` → `serialNumber` ·
  업적 `MINT` → `DRAW` · `ledger_*` → `supline_*` · `SupLedger` → `SupHistoryRules` · `LedgerStore` → `SupRecordStore` · `SupCoin` → `SupMark` · `DemoCourses` → `ParkCourses` · `fxp_why_sell_unlocked` → `fxp_why_well_run`.
  글 도구의 `IOS_RENAME` 이 안드로이드 키를 iOS 키로 바꾸고, `CRYPTO_NAMES` 가 그런 낱말이 든 키 이름을 막는다.
- **달라진 동작 둘**(예전 시험 계정에만): SUP 내역의 "쓴 것" 합에 예전 거래 · 발행 줄이 들지 않는다(줄은 "기타 내역"으로 보인다) · 뽑기 업적 수에서 "거래로 산 신발"을 빼지 않는다.
  가짜 위치 러닝 안내 글은 iOS 가 하는 대로(`strings_ios.json` 의 `finish_simulated`).
- **낱말 검사**: 막는 낱말을 넓혔다(체인 · 발행 · 코인 · dex · vault · escrow · ledger · trade · sell · market · deposit … 과 한글 「거래 · 판매 · 결제 · 코인 · 토큰 · 테스트 · 데모 …」).
  서버 이름 여섯과 구글 SDK 의 메서드 하나만 `ALLOW` 에 글자 통째로, 까닭과 함께. 새로 걸리면 낱말을 빼지 말고 그 줄을 `ALLOW` 에 적거나(남의 코드 · 서버 약속) 이름을 바꾼다(우리 코드).
- **빼지 않고 심사 메모에 밝혀 적은 것**(APP-STORE.md 4-5 "Also in this build …"): 러닝 코스(혼자 러닝 중 ⋯ › 코스 고르기 — 들어가는 길이 여기뿐) · 서버에서 받는 숫자 ·
  계정마다 켜는 능력치 5판과 러너 레벨 카드 · 하루 한 번 앱 출석(`chain_check_in`) · "준비 중" 자리 둘(스댕이 키우기 배너 · LITE). 이것들이 바뀌면 메모도 함께.
- 앱 밖: 지갑 앱이 여는 `wallet.html?l=` 은 새로 고치면 홈페이지 지갑 페이지(꺼내기 · 넣기)가 된다 — 연결만 하는 페이지로 따로 떼는 일은 main(홈페이지) 몫.

## 1.23.1 (33.2) 셋째 — 숨은 기능 2차 훑기 (2026-12-12)

사용자 "다시 한번 쭉 훑어봐 특히 숨겨진 기능에 대해서". 지갑 주소 연결은 그대로. 본 갈래: 꺼 둔 스위치 · 숨은 손짓 · 지역 / 날짜 갈래 · 웹 화면 · 링크 · 로그인 길 · Info.plist ·
닿지 않는 형 / 함수 / 길(`enum` 의 만들지 않는 갈래) · 저장하는 설정 키 · 실린 자료 · 글 도구의 꼴 · 실행 파일 낱말 조사(둘째 절의 것) — 앞의 것들은 깨끗했고 아래를 찾아 고쳤다.

- **아무 일도 하지 않던 스위치**: 설정 › 소리, 진동, 동작의 「배경음」("스댕이 방에서 배경음을 틀어요") — 둘째 절에서 배경음을 뺐는데 스위치가 남아 있었다. 스위치 · 저장 키(`experience_ambience`) · 글을 뺐다.
- **들어가는 길이 없던 것**: 크루 레벨 화면(`CrewLevelV3` · 길 `.crewLevel` · 서버 함수 `crew_level`) — 안드로이드는 크루 홈에서 들어가지만 iOS 는 누르는 곳이 없었다. 채팅 창의 빈 `ChatRoomSheet.attach`.
- **내는 곳이 없던 소리 21개**(파일 20 — `Back` 은 `Tap` 과 같은 파일): 카운트다운 · 일시정지 · 잠금 · 걸음 상자 · 좋아요 · 채팅 … 앱에 든 소리는 22개.
  `import_sounds.py --check` 가 이제 "`FeedbackCue` 이름마다 내는 곳이 있는지"도 본다(예행 · 올리기의 "Sounds match the code" 단계). 소리를 새로 달 때는 이름과 내는 곳을 함께 더한다.
- **글 도구의 꼴이 넓어 딸려 온 글 27개**: `"item_" + …`(그림 이름)가 `item_` 으로 시작하는 모든 글을, `"shoe_\(번호)"` 가 `shoe_` 로 시작하는 모든 글을 싣고 있었다 —
  "아이템칸 — 곧 열려요"(iOS 에 없는 자리) · 능력치 ⓘ 설명 · 신발 내구도 알림 글. `TEMPLATE_KEYS` 에 그 꼴이 실제로 만드는 키(`shoe_\d+` · 없음)를 적었다. 새 꼴을 쓸 때는 `import_strings.py` 를 돌린 뒤 늘어난 키를 본다.
- **알림함의 안 쓰는 종류 11개**: `InboxType` 은 iOS 가 넣는 둘(크루 가입 · 함께 뛰던 사람이 나감)만. 초대 · 이벤트 보상 · 부스트 … 의 글 · 아이콘 · "댓글이면 그 글로" 갈래를 뺐다.
  "알림 기록 지우기"는 알림함을 비운다(안내의 "답하지 않은 초대와 보상 알림은 남겨요" 줄을 뺐다).
- **iOS 에 없는 것을 말하던 글**: 업데이트 내역의 줄 넷(잠금화면 신발 내구도 막대 · 출발 전 배터리 「제한 없음」 · 능력치 ⓘ · 능력치 지수와 별), 개인정보 안내의 「땅따먹기」(`strings_ios.json`).
- **이름**: 러닝 기록 칸 · 멈춘 러닝 되살리기의 글 키 `lite_run_*` → `run_cell_*` · `run_recovery_*`(실행 파일에 LITE 판 화면 이름이 글자로 남아 있었다). `ABSENT_NAMES`(`lite_` · `market_` · `pup_room_` · `territory_`)로 시작하는 키를 iOS 화면이 부르면 글 도구가 멈춘다.
- 글은 2,579 → 2,526개. 달라진 동작은 없다(없어진 것은 누를 수 없던 화면 · 나지 않던 소리 · 아무 일도 하지 않던 스위치).
- **그대로 둔 것**: 설정의 「버튼 누름 소리」는 iOS 에서 소리가 나는 곳이 한 곳(코스 카드)뿐이다 — 숨은 것은 아니고 안드로이드보다 덜 옮긴 것(누름 소리를 더 달거나 스위치를 빼는 것은 사용자 결정).
  검사만 쓰는 작은 셈 함수 몇 개(`streakNow` · `warmFix` …)는 기능이 아니라 그대로.

## 1.23.1 (33.4) — 지갑 주소 연결은 보상 없음 (2026-12-15, 서버 0148)

사용자 "10회 보상 빼고 33.4로 준비해줘". 두 번째 2.5.19 반려 뒤 — 연결 → 상급 뽑기 10회는 3.1.1(앱의 자체 장치로 기능 열기 · 암호화폐 지갑) 꼴이라 뺐다.
연결 자체는 그대로(내 정보 › SUP 내역 › 지갑 주소 · 내 정보 › 설정 › 연결된 계정 — 서명으로 공개 주소만 확인).
- 앱: 뽑기 상급 무대의 "지갑 주소 연결하고 N회 받기" · 그 창 · 기회 받는 방법의 "지갑 주소 처음 연결" 줄 · 연결 창의 선물 줄 · 완료 화면의 받은 선물 칸 ·
  "상급 뽑기 하러 가기" · 앱 안 링크 `AppLink.drawPremium` · 보이지 않던 "러닝으로 받은 상급 기회" 알림 몫(`runReward` · `runChancesAdded` — iOS 서버는 `run_today` 를 주지 않았다)을 뺐다.
  `DrawStatus` 는 `gift_on_link` · `link_gift_left` · `run_today` 를 읽지 않는다. 연결 창 안내 `wc_profile_scope` 는 "서명해도 지갑에서 아무것도 보내지지 않아요"(4개 언어).
  캡처 `PROFILE_04c` · `04d` · `SHOEB_05b` 를 뺐다.
- 서버 0148(main — 이 브랜치에도 같은 파일): `attester_ios_profile_link` 새 줄 `gift_left` 0 · `ios_draw_status` 의 `gift_on_link` 늘 0(모양 그대로 — 예전 시험판도 선물을 말하지 않는다).
  0145 ~ 0148 사이에 받은 iOS 선물은 그대로 쓰인다. 웹 · Android 첫 연결 GIFT 10 은 그대로 — iOS 에서 먼저 연결한 계정은 그쪽에서도 첫 연결이 아니다(0145 그대로).
  `/link-address` 페이지 · 약관 · 개인정보처리방침의 선물 글도 뺐다.
- 제출 글: [SUBMIT-33.4.md](SUBMIT-33.4.md)(심사 메모 · 답장 — 영어 · 한글) · [APP-STORE.md](APP-STORE.md) 4-4 설명 끝 단락(4개 언어). **0148 이 운영에 올라간 뒤에 낸다.**
- 같은 날 둘째(사용자 "보상을 접속하면 다 주는 거로" → "iOS 접속만" · "같은 계정이 Android · iOS 둘 다 하면 한쪽에서 받았다면 주면 안 된다" · Android 연결 선물은 그대로):
  iOS 앱에 접속한 계정에 상급 뽑기 10회를 한 번(서버 0148 `ios_access_gift` — iOS 머리글일 때만). 탭이 뜬 뒤 계정마다 한 번 묻고(`AccessGift`, 받았거나 이미 받은 계정은 다시 묻지 않음),
  받으면 "선물이 도착했어요" 알림 한 번 · 뽑기 현황 다시 읽기. 자주 묻는 질문의 뽑기 답(`set_faq_a_draw`)에 한 줄. 글 `access_gift_title` · `access_gift_body`(4개 언어).
  계정마다 선물 10회는 한 번(`economy.welcome_gift_given`) — 웹 · Android 지갑 첫 연결 선물을 받은 계정(0148 을 올릴 때 주소를 연결해 둔 계정 포함)은 iOS 접속 선물이 없고,
  iOS 에서 먼저 받은 계정은 웹 · Android 첫 연결 선물이 없다(Android 화면의 "연결하면 10회" 줄도 `draw_status` 의 `gift_on_link` 0 으로 사라진다).
  제출 글(심사 메모 · 답장)에 함께 적었다.
