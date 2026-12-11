# StepUp iOS 이식 목록 (안드로이드 스토어 판 기준, 2026-12-02)

이 문서는 SwiftUI 로 iOS 앱을 새로 만드는 사람이 안드로이드 코드를 열지 않고도 무엇을 만들어야 하는지 알 수 있게 쓴 목록이다.
기준은 **안드로이드 스토어 판(release)** 이다. 코드에서 읽은 것만 적었다. 추측은 "확인"이라고 따로 표시했다.
서버(Supabase)는 그대로 쓴다. 서버를 바꿔야 하는 것은 9장에 모았다.

기준 커밋: `origin/claude/stoic-curie-qs7byr` 의 `06105b78`(앱 판 1.23.0 · 스토어 번호 32 · 폰 DB 판 24 · 서버 마이그레이션 0135).
경로는 모두 `app/src/main/java/com/stepup/android/` 아래다(줄여서 `…/`).

## 0. 요약

| 항목 | 값 |
|---|---|
| Kotlin 파일(main) | 510개 |
| 화면 길(route) — 프로 판 전체 | 119개(뿌리 67 · 크루 명함 23 · 크루 홈 12 · 채팅 11 · AI 코칭 6) |
| 그 가운데 스토어 판에서 닫혀 있거나 입구가 없는 길 | 약 15개(코칭 6 · 챌린지 · 코스 · 다이어트 잠금 6 · 스댕이 · 친구 초대 · 예전 크루 입구) — 3.9절 |
| LITE 판 길(스토어 판에 없음) | 20개 |
| 하단 탭 | 5개 — 러닝 · 함께 뛰기 · 신발 · 아이템 · 내 정보 |
| 앱이 부르는 서버 함수(RPC) 이름 | 206개 — 스토어 판이 실제로 쓰는 것 약 153개 + 대비 경로 18 · 닫힌 기능 35(부록 A) |
| REST 로 바로 읽는 표 · 뷰 | 18개(4.4절) |
| Storage 버킷 · Realtime 채널 | 쓰지 않는다(사진은 base64 로 표 · RPC 에, 실시간은 폴링) |
| Edge Function | `push-send` 하나(서버가 부른다, 앱은 부르지 않는다) |
| 폰 DB(Room `strideup.db`) | 판 24 · 표 15개 |
| 설정 저장(DataStore `strideup_prefs` · `stepup_auth`) | 고정 키 91개 + 계정마다 붙는 키 8종류 |
| 화면 글자 | 4개 언어(기본 `values` = 영어 · ko · ja · zh) — 언어마다 문자열 약 6,690개 · 복수형 13 · 배열 3 |
| 효과음 · 배경음 | `res/raw/*.ogg` 65개(효과음 61 · 배경음 4) |
| 글꼴 | Paperlogy 5굵기(한글 · 본문) · Saira Condensed SemiBold(큰 숫자). `res/font` 의 Barlow 2개는 코드에서 부르지 않는다 |
| 그림 | `drawable-nodpi` 236개(27MB) · `assets/backgrounds` 201개(20MB) · `assets/run_photos` 15 · `assets/pup` Lottie 21 |
| 단위 검사 | 158파일 · `@Test` 1,502개 |

가장 큰 위험(자세히는 9장):

1. **Apple 로 로그인**이 필요하다(구글 로그인을 주므로 가이드라인 4.8). 그런데 서버 문지기 `public.access_gate`(0126)와 가입 훅 · 이름 트리거(0126 · 0127)가 **구글 계정만** 들인다 — 서버를 고쳐야 한다. 계정 삭제 때 Apple 토큰 취소도 새로 필요하다.
2. **푸시**: `push-send` 는 FCM HTTP v1 으로 `android` 묶음만 보낸다. iOS 는 Firebase Messaging iOS SDK + APNs 키를 Firebase 에 올리면 같은 길로 갈 수 있지만, `apns` 묶음(소리 · 묶음 id)과 `push_register` 의 플랫폼 값(지금 늘 `android`)을 더해야 한다.
3. **리뷰 요청 팝업**: 안드로이드는 우리 팝업 → Play 스토어로 보낸다. iOS 가이드라인 5.6.1 은 직접 만든 리뷰 요청 창을 막는다 — `SKStoreReviewController` 로 바꿔야 한다.
4. **판 번호 하나로 두 플랫폼을 막는다**: 강제 업데이트 `app_min_version_code` 와 머리글 `x-stepup-version` 은 플랫폼 구분이 없다.
5. **지갑 주소 연결**(`WALLET_LINK`)은 안드로이드 스토어 판에 켜져 있다. iOS 첫 판은 끄는 것을 권한다(가이드라인 3.1.5 · 심사 질문을 줄이려고).
6. **화면이 꺼진 동안의 러닝 기록**: 안드로이드는 전경 서비스(위치 · 건강). iOS 는 백그라운드 위치 모드 + CMPedometer 로 다시 짜야 하고, 잠금화면 현황은 Live Activity 로 옮겨야 한다.

## 1. 스토어 판을 정하는 스위치

`app/build.gradle.kts` 의 `buildConfigField` 와 코드 속 상수다. iOS 도 같은 뜻의 컴파일 상수(또는 xcconfig)를 둔다.

| 스위치 | 스토어 판 값 | 뜻 · 숨기는 것 |
|---|---|---|
| `BuildConfig.WEB3` | false | 지갑 화면의 체인 줄 · 체인 기록 화면(`wallet/chain`) · 웹 지갑 페이지 · 상급 뽑기 안내 · 설정 "GIWA 체인" 줄 · 소식의 체인 예고. 쓰는 파일 24개(`grep BuildConfig.WEB3`) |
| `BuildConfig.WALLET_LINK` · `WALLET_LINK_URL` | true · `https://stepupcrew.com/wallet.html` 류 | 지갑 주소 연결만(지갑 고르기 창 `WalletConnectSheet` → 지갑 앱 안 브라우저 → 서명). **iOS 는 결정 필요(9.5)** |
| `BuildConfig.TEST_TOOLS` | false | 시험 계정 로그인(`login/TestAccountLogin.kt`) · LITE 판(`LiteFeature.AVAILABLE`) · 걸음 흉내 · 스댕이 미리보기. iOS 스토어 판은 모두 없음 |
| `BuildConfig.SELF_UPDATE` | false | 테스트 APK 스스로 업데이트(`src/selfUpdate`). iOS 는 해당 없음(TestFlight) |
| `MarketFeature.TRADING`(`…/domain/MarketFeature.kt`) | false | 거래소 판매 · 입찰 · 즉시 구매 · 즉시 판매 막고 "지금은 거래를 쉬고 있어요". 보기 · 거두기는 됨. 서버도 `market_trading_enabled = false` |
| `PupFeature.OPEN`(`…/ui/screens/pup/PupScreen.kt`) | false | 스댕이 키우기 화면 닫힘. 러닝 홈 배너는 "준비 중" 팝업(`PupSoonDialog`)만, 내 정보 줄은 숨김 |
| `InviteFeature.ENABLED`(`…/ui/screens/settings/SettingsHomeScreen.kt`) | false | 친구 초대 코드 화면 숨김(서버 `invite_enabled = false`) |
| `RunMenuLocks`(`…/ui/screens/walk/RunFlowScreens.kt`) | CHALLENGE · COURSE · DIET · COACHING 모두 true | 러닝 시작 메뉴에서 챌린지 · 추천 코스 · 다이어트 · AI 코칭을 뺐다. 길과 화면은 남아 있다 |
| `ItemSlots` | — | 신발 상세의 아이템 칸은 `V13ItemSlotsRow`(잠긴 칸 표시만, `items/SneakerDetailScreen.kt`) |
| `UserPrefs.edition` | 늘 PRO | `Edition.of(...)` 가 스토어 판에서는 LITE 를 돌려주지 않는다 |
| 데모 모드(`UserPrefs.demoMode`) | 새로 켤 수 없음 | 이미 켠 사람에게만 설정 줄이 보인다. iOS 는 만들지 않는다 |

## 2. 앱 진입 흐름

`…/ui/StepUpRoot.kt` 의 `StepUpRoot()` 가 단계(stage)를 고른다. iOS 도 같은 차례로 뿌리 화면을 바꾼다.

| 단계 | 조건 | 화면 |
|---|---|---|
| 0 | 저장 값을 아직 못 읽음 · 세션 확인 전 | `splash/SplashScreen.kt` |
| 6 | 서버가 426 `update_required` 를 돌려줌(러닝 중 · 저장 중이 아닐 때) | `splash/UpdateRequiredScreen.kt` — 문구 한 줄 · "업데이트하기"(스토어로) |
| 1 | 로그인 안 함 | `login/LoginScreen.kt` — 구글 버튼 하나(스토어 판). 로그인 표시가 있는데 세션이 없으면 "다시 로그인해 주세요" |
| 5 | 로그인 직후 접속 권한 첫 답을 기다림(최대 8초) | `splash/LaunchScene(Loading)` |
| 4 | 접속 코드 문에 막힘(`access_status.blocked`) | `access/AccessScreens.kt` `AccessCodeScreen` — 로그인 화면 위 가운데 모달, X 는 모달만 닫음, "다른 계정으로" |
| 3 | 처음 온 사람(안내 · 첫 설정 둘 다 안 봄) | `setup/S2SetupScreens.kt` `S2SetupFlow` — 모드(라이트 / 러너) 고르기 한 장 |
| 2 | 그 밖 | `MainScaffold` — 하단 탭 · NavHost |

`MainScaffold` 가 하는 일(iOS 도 같은 자리에서):

- 걸음 권한이 있으면 걸음 추적 시작 · 하루 걸음 일꾼 예약.
- 앱이 죽어 멈춘 러닝이 있으면 `RunRecoveryDialog`(이어 달리기 / 저장하고 끝내기). 저장하던 중에 죽었으면 묻지 않고 저장.
- 링크 · 푸시로 들어온 자리 열기(크루 · 채팅 · 글 · 번개 · 대기실 · 탭 — 6.7절).
- 러닝 탭 · 시작 흐름 · 대기실이 화면에 있는 동안 위치 미리 잡기(`core/LocationWarmup.kt`, `AppChromePolicy.warmsLocation`).
- 크루 출발 연출 겹(`walk/CrewLaunch.kt` `CrewLaunchOverlay`)과 크루 출발 담당(`community/PartyRunStartHost.kt`)은 맨 위 겹에 늘 떠 있다.
- 첫 사용 안내 한 장(`FirstGuideSheet`), 업데이트 소식 창(`settings/PatchNotesUi.kt`, 새로 설치한 사람에게는 안 띄움), 리뷰 요청(`review/ReviewPromptDialog.kt`).

## 3. 화면 · 길

길 이름 · 탭 소속 · 머리 모양은 `…/ui/AppChromePolicy.kt` 하나가 정한다(`Destination(route, 탭, Header)`). 하단 탭은 그 파일의 `tabs` 순서다.
아래 파일 경로는 `…/ui/screens/` 기준이다.

### 3.1 하단 탭

| 탭 | 길 | 파일 | 보이는 것 |
|---|---|---|---|
| 러닝 | `home` | `home/HomeScreen.kt` · `HomeShoeCard.kt` · `HomeViewModel.kt` | 제목 · GPS 표시, 가운데 오늘 걸음, 달리는 스댕이 장면, 지금 신은 신발 카드(내구도 · 능력치 · 수리 시트 · 러닝 아이템), 스댕이 배너(준비 중 팝업), 러닝 시작 버튼. 머리 = 로고 · SUP 잔액(→ 지갑) · 알림 종 |
| 함께 뛰기 | `community` | `community/CommunityScreen.kt` · `TogetherV3.kt` · `TogetherRooms.kt` · `CommunityViewModel.kt` | 위 탭 넷: 번개러닝 · 크루 · 커뮤니티(이야기) · 채팅(안 읽은 수). 열린 대기실 + 번개 모집 목록, "함께 뛰기 만들기", 크루 찾기 · 내 크루, 이야기 목록 · 지도, 채팅 목록. 머리는 화면이 직접 그림 |
| 신발 | `customize` | `customize/CustomizeScreen.kt` · `MyShoesV3.kt` · `MyShoesModel.kt` | 위 글자 탭 "내 신발 · 뽑기"(`ShoeSection`). 내 신발 4칸 격자 · 정렬 · 칩, 신발 카드 → 상세. 뽑기 칸은 아래 `mystery-box` 와 같은 화면 |
| 아이템 | `bag` | `items/BagScreen.kt` · `BagV3.kt` | 가방 — 러닝 부스터 · 보상 2배권 · 에너지 드링크(출발 전에 고름), 내구도 초기화권 · 하루 할당량 초기화권(바로 씀) |
| 내 정보 | `profile` | `profile/ProfileScreen.kt` · `ProfileHome.kt` · `RunnerLevelUi.kt` | 프로필 · 러너 레벨 카드 · 거리 카드 · 최근 러닝 · 기록 보기. 머리 = 로고 · 설정 톱니 |

뽑기(`mystery-box`, `gacha/MysteryBoxScreen.kt` · `DrawHome.kt` · `DrawFlowScreens.kt` · `DrawBatchScreens.kt` · `DrawSheets.kt` · `BoxShop*.kt`)는 신발 탭 안 글자 탭으로 열린다(예전 가운데 탭 길 이름을 그대로 쓴다).
무료 뽑기 · 10회 뽑기(한 번 뽑기를 차례로 — `DrawViewModel.drawMany`) · 상자 받는 곳 · SUP 로 상자 사기 · 기회 받는 방법 시트(등급별 확률 `draw_odds`).
요청 · 상자 열기 · 결과 동안은 하단 탭을 걷는다(`AppChromePolicy.immersiveAt`).

### 3.2 러닝 탭 아래

| 길 | 파일 | 하는 일 |
|---|---|---|
| `run-start` | `walk/RunFlowScreens.kt` `RunStartMenuScreen` | 러닝 시작 메뉴 — 혼자 러닝 · 크루(→ 함께 뛰기) · 내 러닝 기록 · 이번 주 순위. 잠긴 카드는 이 화면에서 뺐다 |
| (시트) | `walk/SoloStartV3.kt` · `ShoePickV3.kt` · `RunPermissionFlow.kt` · `RunStartOverlays.kt` | 출발 전 시트(신발 점검 · 신발 교체(1초 꾹) · 아이템 고르기 · 배터리 안내) → 가운데 출발 확인 창 → **"출발"을 누른 순간 기록 시작** → 3·2·1·StepUP! 연출(`FreeRunStart.kt` · `FreeRunStartMotion.kt`, `RECORD_AT = 0`) → 지도 펼침 |
| `run?start={start}` | `walk/WalkScreen.kt` · `RunV3.kt` · `RunLive.kt` · `FreeRunScreens.kt` · `RunV3Result.kt` · `RunV4Lines.kt` | 달리는 중(지도 위 · 2×2 숫자 · 신발 띠 · 일시정지 / 정지(1초 길게) / 화면 잠금) · 결과(서버 확인 전에는 "확인 중") · 공유(`RunShareSheet.kt`) |
| `ranking` · `ranking/personal` | `leaderboard/CrewRankScreen.kt` · `LeaderboardScreen.kt` | 주간 크루 · 개인 순위(`weekly_crew_board` · `weekly_runner_board`), 포인트 판은 숨김 |
| `news` · `events` · `challenge-history` | `events/NewsScreen.kt` · `EventsScreen.kt` · `ChallengeHistoryScreen.kt` · `feed/*` | 러닝 소식(대회 · 뉴스 — 로그인 없이도 읽음) · 챌린지 |
| `courses` | `walk/CourseHubScreen.kt` | 코스 목록(홈의 코스 찾기에서) |
| `notifications` · `notice/{id}` | `notifications/NotificationsScreen.kt` · `NoticeDetailScreen.kt` | 알림함(폰 DB) · 앱 공지(`announcements`) |
| `wallet` | `rewards/RewardsScreen.kt` · `RewardsViewModel.kt` | SUP 잔액 · 이용 내역(`sup_ledger`) · (WALLET_LINK) 지갑 주소 연결 줄 |
| `wallet/chain` | `rewards/ChainActivityScreen.kt` | WEB3 판에만 |
| 잠긴 길 | `run-goals` · `run-goals/history` · `run-course` · `run-diet` · `run-diet/plan` · `run-diet/edit` | `RunMenuLocks` 로 입구 없음 — iOS 첫 판에서 만들지 않아도 된다 |
| 입구 없는 길 | `run-crew` | 예전 크루 입구(`CrewRunEntryScreen`) — 지금은 아무 곳도 이 길로 가지 않는다 |

### 3.3 함께 뛰기 아래

| 길 | 파일 | 하는 일 |
|---|---|---|
| `crew-rooms/{crewId}` | `walk/CrewRooms.kt` · `CrewRoomListV3.kt` | 그 크루의 열린 대기실 목록(보기만 — 골라야 들어간다) |
| `crew-rooms/{crewId}/new` | `walk/CrewOpenV3.kt` · `CrewCourseDraw.kt` | 크루 러닝 만들기(이름 · 같이 / 원격 · 코스(선택 · 지도에서 그리기) · 만나는 곳 · 시각 · 정원 2~20) → `party_create_v2` |
| `lobby/{crewId}?party={party}` | `community/PartyLobbyScreen.kt` · `PartyLobbyViewModel.kt` · `walk/CrewLobbyV3.kt` · `CrewDualRail.kt` | 크루 대기실 — 참가자 격자 · 준비 · 신발 고르기 · 진행자 코스 바꾸기 · 출발(`party_start_rev`). 2초마다 `party_state` |
| `flash/{postId}` · `flash/lobby/{postId}` | `community/FlashRunDetailScreen.kt` · `FlashLobbyV3.kt` | 번개러닝 상세 · 번개 대기실(같은 `PartyLobbyScreen`) |
| `post/compose/{crewId}?flash={flash}` | `community/PostComposeScreen.kt` | 글쓰기 · 번개 모집(제목 기본값 10개 `flash_titles.xml` · 원격 / 같이 · 출발 시각 5분~24시간) |
| `story/{postId}` · `story/compose?…` · `story/map` · `story/location` · `story/region` | `community/stories/*` | 동네 이야기 — 상세 · 댓글(`CommentSheet.kt`) · 쓰기(러닝 기록 붙이기 `story_runs`) · 지도 · 지역 고르기 |
| `map` | `map/MapScreen.kt` | 내 주변 번개 · 코스 · 땅따먹기(`territory_view`) |
| `crew/board/{crewId}` | `community/CrewBoardScreen.kt` | 크루 게시판 |
| `crew/create` | `community/crew/CrewMakeV3.kt` · `CrewCreateScreens.kt`(`CrewDraftRoute`) | 크루 만들기(색 · 이름 · 소개 · 가입 방식) |
| 크루 명함 그래프(23길) `crew/card/{crewId}/…` | `community/crew/CrewNavGraph.kt` | 상세 · 대표 이미지(기본 이미지만) · 크루장 · 명단 · 사람 · 목표 · 목표 고치기 · 가입 신청 · 신청서 · 결과 · 가입됨 · 신고됨 · 관리 · 신청 목록 · 신청 검토 · 결정 · 설정 · 크루장 넘기기 · 만들어짐 · 초안 · 모집 · 방 미리보기 · 지역 |
| 크루 홈 그래프(12길) `crew/home/{crewId}/…` | `community/home/CrewHomeNavGraph.kt` | 크루 홈 · 소개 · 레벨 · 크루원 · 사람 · 모임 · 참석자 · 장소 · 주간 · 러닝 목록 · 러닝 상세 · 끝난 크루 |
| 채팅 그래프(11길) `chat/room/{crewId}/…` | `community/chat/ChatNavGraph.kt` | 방 · 정보 · 사람 · 공지 목록 · 공지 · 공지 쓰기 · 검색 · 사진(내 러닝 기록 카드만 — `ChatRecordPicker.kt`) · 사진 보기 · 신고됨 · 끝난 방. 3초마다 `crew_chat_sync` |

### 3.4 신발 탭 아래

| 길 | 파일 | 하는 일 |
|---|---|---|
| `sneaker/{id}` | `items/SneakerDetailScreen.kt` · `ShoeDetailV3.kt` · `ShoeDetailModel.kt` · `ShoeStatRows.kt` · `ShoeDetailBars.kt` | 신발 상세 — 능력치 줄 · 내구도 · 수리(`ShoeRepairSheet.kt`) · 포인트 나누기(`ShoePointsSheetV5.kt` · `ShoePointsSheet.kt`) · 행운 확률(`LuckOddsSheet.kt`) · 경험치 병(`XpBottle.kt`) · 이름 바꾸기(`ShoeRenameSheet.kt`) · 착용 |
| `sneaker/{id}/upgrade?material=` | `items/ShoeUpgradeScreen.kt` · `ShoeForgeV3.kt` · `ShoeUpgradeViewModel.kt` | 강화 — 경험치 강화(`forge_xp_*`) |
| `items` | `items/ItemsScreen.kt` | 예전 신발 보관함 · 거래소 입구 |
| `runner-market` · `market/{faction}/{rarity}/{variant}?sell=&model=` | `customize/RunnerMarketScreen.kt` · `market/MarketModelScreen.kt` · `MarketV3.kt` | 거래소 — 시세 · 매물 보기만(거래 멈춤) |
| `sneaker/dex` | `items/SneakerDexScreen.kt` | 신발 도감 |

### 3.5 내 정보 아래

| 길 | 파일 | 하는 일 |
|---|---|---|
| `profile/edit` | `profile/ProfileEditScreen.kt` | 사진(기기에만) · 이름(`profile_name_set`) |
| `records` · `records/stats?month=` · `records/run/{id}` · `records/run/{id}/map` | `records/*` | 내 러닝 기록 목록 · 월 통계 · 지난 러닝 상세(행운 줄 `RunLuckV5Lines.kt` · 0 SUP 까닭) · 경로 크게 |
| `analytics` · `analytics/map` | `profile/AnalyticsScreen.kt` · `HistoryMapScreen.kt` | 걸음 통계 · 달린 길 겹친 지도 |
| `achievements` | `profile/AchievementsScreen.kt` | 업적 |
| `settings` | `settings/SettingsHomeScreen.kt` | 하루 목표 · 알림 · 개인정보 · 언어 · 테마 · 소리와 진동 · 모드(라이트 / 러너) · 연결된 계정 · 베타 초대 코드(발행 가능할 때) · 도움말 · 업데이트 내역 · "StepUp 평가하기" · 앱 정보 |
| `settings/notifications` · `privacy` · `support` · `guide` · `connected` · `language` · `experience` · `theme` · `mode` · `updates` | `settings/*` · `setup/S2SetupScreens.kt`(`ModeSettingsScreen`) · `onboarding/OnboardingScreens.kt`(`GuideReplayScreen`) | 각 설정. **계정 삭제 · 로그아웃은 `settings/connected`(`ConnectedAccountsScreen.kt`)** |
| `beta_codes` | `access/AccessScreens.kt` `BetaCodesScreen` | 사용자 베타 초대 코드(일주일에 하나 — `access_code_issue_v2` · `my_access_codes`) |
| `pup` | `pup/PupScreen.kt` | 닫힘 |
| `invite` | `invite/InviteScreen.kt` | 닫힘 |

### 3.6 늘 떠 있는 겹 · 다른 Activity

| 무엇 | 파일 | iOS 대응 |
|---|---|---|
| 잠금 화면 러닝 현황 덮개 | `walk/LockRunPanel.kt` `LockRunHost`(MainActivity 맨 위 겹) · `LockRunActivity.kt`(알림에서 잠금 위로) | Live Activity(잠금화면 · Dynamic Island) — 6.9절 |
| 잠금 덮개가 켜진 동안 창 · 시트를 그리지 않음 | `components/LockCover.kt`(`LockCoverTest`) | iOS 는 해당 없음(잠금 위에 앱을 띄우지 않으므로) |
| 크루 출발 연출 · 출발 담당 | `walk/CrewLaunch.kt` · `community/PartyRunStartHost.kt` | 뿌리 겹으로 |
| 러닝 피드백(소리 · 진동) | `StepUpRoot.kt` `RunFeedback()` · `ui/experience/*` | 6.8절 |

### 3.7 주요 시트 · 창(길이 없는 것)

`RunRecoveryDialog`(멈춘 러닝) · `WalletConnectSheet`(WALLET_LINK) · `ReviewPromptDialog` · `PupSoonDialog` · 업데이트 소식 창 · `FirstGuideSheet` · 러너 레벨 ⓘ · 레벨업 시트 ·
`ShoePointsSheetV5` · `ShoeRepairSheet` · `ShoeRenameSheet` · `LuckOddsSheet` · `XpBottle` · 상자 받는 곳(`gacha/BoxSheets.kt`) · 상자 사기(`BoxShopPage.kt`) · 뽑기 규칙 · 확률(`DrawSheets.kt` · `DrawRules.kt`) ·
공유(`components/ShareSheet.kt` `StepUpShareSheet` · 카드 `ShareCards.kt` · `RunShareCard.kt`) · 댓글(`CommentSheet.kt`) · 크루 시트(`crew/CrewSheets.kt`) · 대기실 시트(`LobbySheetFrame`) ·
출발 전 시트(`SoloStartV3.kt`) · 신발 고르기(`ShoePickV3.kt`) · 권한 안내(`RunPermissionFlow.kt`) · 알림 시트(`NotificationSheets.kt`) · 필터(`components/FilterSheet.kt`).
`fun …Sheet(` · `fun …Dialog(` 로 찾으면 공개 함수만 89개다.

### 3.8 공통 화면 부품

`…/ui/components/StepUpUi.kt`(색 `StepUpUi.colors` · 글꼴 `StepUpUi.type` · 버튼 · 줄 · 둘레 선 `stepUpRim`) · `RunStyle.kt`(러닝 화면) · `S2Parts.kt` · `SettingsKit.kt` ·
`MapTiles.kt` · `RouteMapLive.kt` · `CourseMap.kt`(지도) · `TierDurabilityBar.kt` · `ShoeCard.kt` · `V12ShoeCard.kt` · `TextJoin.kt`(문구 잇기 — 7장).
규칙: 한 화면에 큰 주 버튼 하나, 보이는 글에 "·" · " — " · " | " 로 조각을 잇지 않는다(CLAUDE.md "화면 문구"), 서버가 확인하기 전에 "적립 완료"라고 쓰지 않는다.

### 3.9 스토어 판에서 닫힌 길 정리

AI 코칭 6길(`coaching/*` — 메뉴 잠금) · 챌린지 · 코스 · 다이어트 6길(`RunMenuLocks`) · `pup` · `invite` · `run-crew`(입구 없음) · `wallet/chain`(WEB3).
LITE 20길(`ui/lite/*` · `LiteRunGraph.kt`)은 스토어 판에 들어가지 않는다.

## 4. 서버 호출

### 4.1 요청 방식

라이브러리(supabase-kt) 없이 `HttpURLConnection` 으로 직접 부른다(`…/data/remote/Http.kt` · `StepUpServer.kt`). iOS 도 `URLSession` 으로 같은 모양이면 된다.

- RPC: `POST {SUPABASE_URL}/rest/v1/rpc/<이름>`, 본문은 인자 JSON(`p_` 로 시작). 대답은 JSON(스칼라 · 객체 · 배열).
- 표 읽기: `GET {SUPABASE_URL}/rest/v1/<표>?select=…&열=eq.값`.
- 머리글(로그인 요청 — `StepUpServer.headers`): `apikey: <anon 키>` · `Authorization: Bearer <access_token>` · `Content-Type: application/json` · **`x-stepup-version: <스토어 번호>`**(= versionCode % 1000, `AppVersionHeader`).
- 로그인 없는 요청(`anonHeaders`): `Authorization: Bearer <anon 키>`. 소식 · 대회는 로그인 없이 읽는다(`anonGet` · `openPost`).
- 결과 셋으로 나눈다(`ServerResult`): Ok · Retry(끊김 0 · 401 갱신 · 429 · 5xx · 403 access_required · 426) · Rejected(그 밖 4xx — PostgREST `message`) · SignInRequired.
  앱에 까닭을 보일 거절 코드는 22023 · 23514 · 42501(4xx). `55000` · `P0002` 는 PostgREST 가 500 으로 보내 "다시 시도"로 읽힌다.
- 같은 요청을 다시 보내도 한 번만 되게 많은 함수가 `p_request` · `p_client_key` · `p_key` 요청 번호를 받는다(`data/repo/RequestKeys.kt` — 10분 지난 번호는 버린다).
- 함수가 아직 서버에 없을 때(PGRST202 "Could not find the function") 인자를 빼고 다시 보내는 곳이 있다(`record_session` · `report_overspeed_stop` 의 `p_sneaker`).

### 4.2 로그인

`…/data/remote/SupabaseAuth.kt` · `GoogleSignIn.kt` · `SessionHolder.kt` · `data/repo/PrefsAuthSessionStore.kt`.

1. 안드로이드 Credential Manager 의 "구글로 로그인" 버튼(`GetSignInWithGoogleOption`, 서버 클라이언트 id = `GOOGLE_WEB_CLIENT_ID`)으로 ID 토큰을 받는다. 무작위 nonce 를 만들어 해시를 구글에, 원본을 Supabase 에 보낸다.
2. `POST {SUPABASE_URL}/auth/v1/token?grant_type=id_token` 본문 `{"provider":"google","id_token":…,"nonce":…}` → 세션(access · refresh · expires_in · user).
3. 만료 시각은 **폰 시계 기준**으로 다시 적는다(`withExpiryFilled` — expires_in 우선). 갱신은 `grant_type=refresh_token`.
4. 세션은 DataStore `stepup_auth` 의 `auth_session` 에 둔다 → iOS 는 Keychain.
5. 시험 계정 `grant_type=password` 는 TEST_TOOLS 판에만 — iOS 스토어 판에는 없다(심사용 계정은 9.1).
6. 로그인 뒤: 푸시 토큰 등록 · 접속 권한 확인 · 경제 동기화 · 올리기 일꾼 예약. 로그아웃 · 계정 바뀜이면 이 폰의 사본을 지운다(`settings/ConnectedAccountsScreen.kt` `forgetAccountOnPhone`).

### 4.3 문지기 · 강제 업데이트

서버 `pgrst.db_pre_request = public.access_gate`(마지막 정의 0126). 요청마다 돈다.

| 막힘 | HTTP | 본문 | 앱 처리 |
|---|---|---|---|
| 앱 판이 `app_min_version_code`(스토어 번호, 0 = 끔)보다 낮음 | 426(PT426) · hint `update_required` | `isUpdateRequired()` | 업데이트 화면(단계 6), 5분 동안 보내지 않음(`UPDATE_RECHECK_MS`). `account_delete` · `push_unregister` · `is_admin` 은 막지 않음 |
| 구글이 아닌 로그인(이메일 · 익명 …)이면서 시험 계정 · 워커가 아님 | 403(PT403) · hint `email_not_allowed` | `access_required` 글자 포함 | 접속 문으로 처리 — **Apple 로그인도 여기서 막힌다(9.1)** |
| 접속 모드 CLOSED_BETA · OPEN_BETA 이고 권한 없음 | 403 · `access_required` | | 코드 입력 모달. `access_*` · `account_delete` · `is_admin` 은 지나간다 |

접속 코드 함수: `access_status` · `access_redeem(p_code)` · `access_mode` · `access_code_issue_v2` · `my_access_codes`(`data/remote/AccessApi.kt` · `core/AccessGate.kt` — 권한은 SharedPreferences 에도 적어 둔다).

### 4.4 REST 로 바로 읽는 표 · 뷰

| 표 · 뷰 | 파일 | 무엇 |
|---|---|---|
| `sup_balances` | `StepUpServer.balance` | 잔고(행이 없으면 0) |
| `sup_ledger` | `EconomyApi` · `MarketApi` | 이용 내역(커서 `market_ledger_cursor`) |
| `profiles` | `EconomyApi` | 이름 |
| `draw_grants` · `boosts` | `EconomyApi` | 뽑기 기회(FREE · GIFT …) · 부스터 |
| `news_items` · `running_sources_public` | `StepUpServer` · `RunningFeedApi` | 소식(로그인 없이) |
| `announcements` | `AnnouncementApi` | 앱 공지(파일 캐시 `announcements.json`) |
| `post_feed` · `comment_feed` · `flash_roster` | `CommunityApi` | 글 · 댓글 · 번개 참석자 |
| `crew_feed` · `crew_images` | `CrewApi` | 크루 목록 · 대표 사진(base64 JPEG) |
| `course_feed` | `CourseApi` | 코스 |
| `market_quotes_v2` · `market_asks_v2` · `market_bid_book_v2` · `market_trades` | `MarketApi` | 거래소 시세 · 매물 · 입찰 · 체결 |

### 4.5 Storage · Edge Function · 실시간

- **Storage 버킷 없음.** 크루 대표 사진 · 채팅 사진은 base64 문자열로 RPC 인자(`p_image`)에 실어 보내고 표에서 읽는다. 프로필 사진은 기기에만.
- **Edge Function** 은 `supabase/functions/push-send` 하나 — 서버의 `push_outbox` 를 비우며 FCM 으로 보낸다. 앱은 부르지 않는다.
- **Realtime 없음 — 모두 폴링**: 대기실 `party_state` 2초 · 크루 러닝 중 `crew_run_beat` 5초(공용 체력) · 러닝 중 방 5초 · 채팅 방 3초(실패 시 4초) · 채팅 목록 15초.
- 지금 쓰지 않는 것: `AttesterClient.kt` · `ClaimApi.kt`(예전 온체인 청구 — 주석에 "지금은 쓰이지 않는다").

### 4.6 가장 중요한 호출 — 러닝 올리기

`record_session`(마지막 정의 0123 + 0130 이 v4 본문으로 옮김). 같은 (사람, 시작 시각)을 다시 보내도 서버가 걸러 같은 답을 준다.

- 보내는 것: `p_started_at`(ISO) · `p_ended_at` · `p_steps` · `p_duration_sec`(움직인 시간) · `p_track` · `p_boost_bps` · `p_party_size` · `p_faction` · `p_mock_location` · `p_sneaker`(출발 때 신은 신발 서버 번호, 0 이면 보내지 않음).
- `p_track` 형식: `위도,경도,시각ms;위도,경도,시각ms…` — 좌표 소수 6자리(`domain/RunTrack.kt`). 바꾸면 서버 판정이 조용히 틀어진다.
- 대답(배열의 첫 줄, `SessionRecorded`): `session_id` · `verdict`(OK · FLAGGED · VOID 등) · `points_awarded` · `balance` · `verdict_reason`(앱 글로 바꿈 — `domain/RunVerdictReason.kt`) · `reward_luck`.
- 차례(`sync/SessionUploadWorker.kt` → `data/repo/ClaimRepository.kt` · `ServerSessionRecorder.kt`): ① 과속 멈춤 신고 `report_overspeed_stop`(`OverspeedReporter.flush`) ② 러닝 아이템 묶기 `run_items_use`(`ItemsRepository.flush`) ③ 러닝 `record_session` ④ 크루 표시 `session_tag_crew` · 코스 기록 `course_run_submit`(따로 다시 낸다 — 러닝 확인을 막지 않음). ①②가 못 가면 러닝을 보내지 않고 다시 시도한다(차례가 바뀌면 서버가 금지 시간 · 아이템을 모른다).
- 5판 행운 줄 `run_luck(p_started_at)` 은 기록 상세를 열 때 읽는다(`StatV5Repository.runLuck`).

### 4.7 함수 묶음(전체 표는 부록 A)

| 묶음 | 파일(`data/remote/`) | 대표 함수 |
|---|---|---|
| 경제 · 신발 | `EconomyApi.kt` · `ShoeXpApi.kt` · `ForgeXpApi.kt` · `StatV5Api.kt` · `ShoePointsPreviewApi.kt` | `economy_bootstrap` · `my_economy` · `my_sneakers` · `my_sneakers_v5` · `shoe_rules_v4` · `sneaker_equip` · `sneaker_repair_v2` · `sneaker_points_set_v5` · `forge_xp_*` · `xp_bottle_pour` · `luck_odds` |
| 뽑기 · 상자 | `EconomyApi.kt` · `DailyRewardsApi.kt` · `EventApi.kt` | `draw_status_v2` · `draw_free` · `draw_odds` · `box_status` · `box_buy` · `step_box_claim` |
| 하루 · 목표 · 레벨 | `EconomyApi.kt` · `EventApi.kt` · `RunnerLevelApi.kt` | `profile_set_daily_goal` · `steps_sync` · `chain_check_in` · `runner_me` · `runner_badges` · `app_client_report` |
| 아이템 | `ItemsApi.kt` | `items_me` · `item_use` · `run_items_use` |
| 크루 · 대기실 · 크루 러닝 | `CrewApi.kt` · `CrewHomeApi.kt` · `PartyApi.kt` · `CrewRunApi.kt` | `crew_*` · `party_*` · `crew_run_today` · `crew_run_beat` · `crew_run_result` · `party_pick_shoe` |
| 채팅 | `CrewChatApi.kt` | `crew_chat_*` |
| 커뮤니티 · 이야기 · 코스 · 땅 | `CommunityApi.kt` · `CourseApi.kt` · `TerritoryApi.kt` | `post_create` · `comment_create` · `post_set_like` · `story_*` · `join_flash` · `content_report` · `user_block` · `course_*` · `territory_*` |
| 순위 · 소식 | `LeaderboardApi.kt` · `RunningFeedApi.kt` · `StepUpServer.kt` | `weekly_crew_board` · `weekly_runner_board` · `leaderboard` · `list_running_events` · `list_running_news` |
| 거래소 | `MarketApi.kt` | `market_my_sneakers` · `market_my_bids_v2` · `market_my_trades_v2` · `market_cancel_*`(거래 쪽은 막힘) |
| 푸시 · 계정 · 접속 | `PushApi.kt` · `StepUpServer.kt` · `AccessApi.kt` | `push_register(p_token, p_locale)` · `push_unregister` · `notify_prefs_set` · `account_delete` · `profile_name_set` · `access_*` |

서버 쪽 약속 검사: `supabase/tests/store_app_functions.txt` 는 **예전 스토어 앱(v1.17.1)** 이 부르는 함수 목록이다. iOS 를 내면 iOS 판이 부르는 목록도 같은 방식으로 만들어 서버 검사에 넣는다(함수를 지우거나 모양을 바꿔 iOS 가 깨지지 않게).

## 5. 폰에 남기는 것

### 5.1 Room DB `strideup.db`(판 24, `…/data/local/AppDatabase.kt` · `Entities.kt` · `Daos.kt`)

이름은 바꾸지 않는다는 규칙은 안드로이드 설치본 때문이다. iOS 는 새로 시작하므로 SQLite(GRDB 등) · SwiftData 아무것이나 된다. 열 뜻만 지키면 된다.

| 표 | 쓰임 | iOS 필요 |
|---|---|---|
| `walk_sessions` | 러닝 한 번 — 시작 · 끝 · 걸음 · 시간 · 거리 · 경로(`track`) · 랩(`laps`) · 올리기 상태(`uploadState` PENDING / FAILED / SIGNED / REJECTED · 시도 수 · 오류) · 판정(`verdict` · `verdictReason`) · 받은 SUP · `rewardLuck` · 시작 신발(`sneakerServerId`) · 모임(`partySize` · `crewId`) · 기록 계정(`recordingOwner`) · `edition`(PRO / LITE) · `flashPostId` | 꼭. **올리기 대기열이 이 표다** |
| `daily_steps` | 날짜별 걸음 · 목표 | 꼭 |
| `sneakers` | 서버 신발의 사본(서버 번호 · 등급 · 레벨 · 능력치 bps · 내구도 now / max · 포인트 · 경험치 · 팔 수 없는 까닭 km) | 꼭(오프라인 표시) |
| `rewards` | SUP 원장 사본(서버 확인 전 값이 아님 — 서버 원장에서 받은 것) | 권장 |
| `notifications` | 앱 안 알림함(type + 인자, 보일 때 현지화) | 꼭 |
| `run_settlements` | 러닝 정산 영수증(로컬 — 서버 확인 증거 아님) | 권장 |
| `boosts` · `energy_purchases` · `claimed_events` | 예전 경제의 사본 · 영수증 | 확인 후 생략 가능 |
| `crews` · `crew_memberships` · `posts` · `comments` · `courses` · `news_items` | 예전 로컬 커뮤니티 · 코스 · 소식 캐시(DAO 사용처 1곳씩) | 소식 캐시 외에는 생략 가능(확인) |

**프로 질의는 모두 `edition = 'PRO'`**(`Daos.kt` `PRO_RUNS`). iOS 는 LITE 가 없으니 열을 두지 않아도 되지만, 서버로 보낼 때 판 구분은 필요 없다.

### 5.2 설정 · 가벼운 상태(DataStore `strideup_prefs`, `…/data/prefs/UserPrefs.kt`, 고정 키 91개)

중요한 키(전체 목록은 부록 B):

- 계정: `auth_session`(별도 저장소 `stepup_auth` → iOS Keychain) · `login_method` · `sign_in_again` · `economy_owner` · `runner_uid`.
- 첫 사용: `guide_seen` · `s2_setup_seen` · `run_mode`(라이트 / 러너 모드 — LITE 판과 다른 것) · `patch_notes_seen` · `run_permission_primer_seen` 등 권한 안내.
- 하루 · 목표: `daily_goal` · `goal_rule` · `goal_unsent` · `daily_rewards` · `streak` · `best_streak` · `baseline_*`(걸음 센서 기준점) · `accounted_steps` · `accounted_day`.
- 러닝: `run_ban_until`(과속 10분 금지) · `pending_overspeed_stops` · `pending_run_items` · `selected_course` · `top_speed_kmh` · `shoe_nicknames`(신발 별명 — 이 폰에만).
- 경제 사본: `server_energy_max` · `free_draws_left` · `bonus_draws_left` · `forge_pending` · `market_ledger_cursor`.
- 설정: `language` · `theme_mode` · `experience_*`(소리 · 배경음 · 버튼 누름 소리 기본 끔 · 진동 · 동작 줄이기) · `notify_*`(푸시 · 목표 알림 · 함께 뛰기 · 이벤트) · `weather_background`.
- 리뷰 요청: `review_shown_day` · `review_first_day` · `review_open_days` · `review_last_open_day`.
- 이름: `nickname` · `nickname_synced`(= "계정:이름", 서버에 보냈는지).

따로 쓰는 SharedPreferences: 접속 권한(`core/AccessGate.kt`) · 알림 링크 표(`core/LinkToken.kt`) · 크루 러닝 박동(`CrewRunRepository`) · 달린 방 장부(`CrewRunLedger`) · 돌려받기(`PartyReturns`) · 뽑기 기억(`gacha/DrawMemory.kt`) · 크루 레벨 본 것.
파일: 프로필 사진(`filesDir`) · 크루 초안(`filesDir/crew_drafts`) · 공지 캐시(`announcements.json`) · 지도 타일 캐시(`cacheDir/tiles/<출처>/<줌>/x_y.png`) · 공유 그림(`cacheDir/shared`).

### 5.3 백그라운드 일꾼(WorkManager)

| 일꾼 | 주기 | 하는 일 | iOS 대응 |
|---|---|---|---|
| `sync/SessionUploadWorker.kt` | 한 번(인터넷 연결될 때, `APPEND_OR_REPLACE`) | 4.6절 차례로 올리기 | 앱이 켜질 때 · 러닝 끝 · 인터넷 복귀(`NWPathMonitor`) 때 올리기 + `BGProcessingTask`(보조) |
| `sensor/DailyStepsWorker.kt` | 1시간 | 구글 Play 걸음 기록(Recording API)에서 지난 걸음을 받아 `daily_steps` 에 큰 값만 · 걸음 센서 바닥 올림 | `CMPedometer.queryPedometerData`(최근 7일) — 앱 켤 때. 일꾼 없이 된다 |
| `push/GoalReminderWorker.kt` | 하루 | 목표 알림 · 새로 받은 보상 알림(채널 `reminder` · `daily_rewards`) | 로컬 알림(`UNCalendarNotificationTrigger`) |

인터넷이 다시 되면(`core/NetworkWatch.kt`) 잔고 · 푸시 주소 · 러닝 올리기 · 지도 타일 · 크루 연결을 한 번 다시 한다.

### 5.4 달리는 중 저장(체크포인트)

`service/RunCheckpointStore.kt` — 파일 하나(AtomicFile, 판 6), 5초마다(`CHECKPOINT_EVERY_MS`) 러닝 상태 전체(걸음 · 시간 · 경로 · 랩 · 모임 · 시작 신발 · 판)를 쓴다.
단계는 RECORDING(앱이 죽으면 "이어 달리기 / 저장" 질문 — 그 사이는 일시정지로 본다) · SETTLING(저장 중 죽음 — 묻지 않고 영수증과 맞춰 저장).
읽다 깨지면 "러닝 없음"으로 보지 않고 파일을 옆으로 옮긴다. iOS 도 같은 규칙으로 파일 하나(원자적 쓰기)면 된다.

## 6. 플랫폼 서비스

### 6.1 러닝 서비스 · 위치

- `service/WalkSessionService.kt`(약 1,800줄) — 전경 서비스(`foregroundServiceType="health|location"`). 상태는 `WalkSessionState`(같은 파일 146줄).
- 위치: 구글 위치 서비스 `PRIORITY_HIGH_ACCURACY` 2.5초(최소 1초) · 거리 거름 없음 · 정확한 첫 위치를 기다리지 않음. 15초 조용하면 휴대폰 위치(GPS · 네트워크)도 듣고, 30초면 요청을 다시 건다(`core/LocationEngine.kt`).
- **위치 시각은 잰 시각**(`domain/FixClock.kt` — 화면이 꺼져 묶여 온 위치를 받은 시각으로 쓰면 점 사이 0초가 된다). iOS 는 `CLLocation.timestamp` 를 쓰면 된다.
- 거르기 `domain/TrackFixRule.kt`: 오차 50m 넘으면 지도만, 기준점에서 max(8m, 2 × 큰 오차) 넘게 움직여야 경로 · 거리에 넣음, 훨씬 정확한 위치면 기준점만 옮김(REFINE), 경로가 생긴 뒤 30초는 내 점을 흐린 위치로 옮기지 않음, 미리 잡은 위치는 10초 · 50m 안이면 표시에만.
- 거리 한 기준 `domain/RunDistance.kt`: GPS 100m 전까지는 걸음 × 0.762m, 그 뒤 GPS. 인정 거리 = min(GPS, 걸음 거리 × 3 + 100m).
- 과속 `domain/RunOverspeed.kt`: 25km/h 넘는 구간, 오차 20m 이하 위치만, 사이 10초 넘으면 처음부터, 30초 이어지고 150m 움직였으면 멈춤 → 서버 신고 → 신발 남은 내구도 절반 · 10분 금지.
- 오래 멈춤 `domain/RunStill.kt`: 걸음 · 경로 30초 변화 없음 → 경고(저절로 멈추지 않음).
- 신발 다 씀(`WalkSessionState.shoeWornOut` — 남은 내구도 × 12초) · 20% / 10% 경고(`domain/ShoeLowAlert.kt`, `service/ShoeDurabilityAlerts.kt`).
- 크루 러닝 중 5초마다 `crew_run_beat`(`data/repo/CrewRunRepository.kt`), 혼자 남아 서버가 끝내면 1분 알림(`service/CrewRunAlerts.kt`).
- 권한: 걸음(ACTIVITY_RECOGNITION) · **정확한** 위치 · 알림. **백그라운드 위치 권한은 요청하지 않는다**(전경 서비스로 충분).
- **iOS**: `NSLocationWhenInUseUsageDescription` + `UIBackgroundModes: location` + `allowsBackgroundLocationUpdates = true` · `showsBackgroundLocationIndicator = true` · `activityType = .fitness` · `pausesLocationUpdatesAutomatically = false`. "항상" 권한은 필요 없다(앞에서 시작한 러닝을 이어 받는 것이므로). 정확한 위치 꺼짐(`accuracyAuthorization == .reducedAccuracy`)은 안드로이드의 "대략 위치" 안내와 같이 막는다.

### 6.2 걸음

- 실시간: `sensor/StepTracker.kt` — `TYPE_STEP_COUNTER`(부팅 이후 누적) + 기준점(`baseline_*`). iOS: `CMPedometer.startUpdates(from:)` (`NSMotionUsageDescription`).
- 지난 걸음: `sensor/StepHistory.kt`(Recording API `TYPE_STEP_COUNT_DELTA`) → `StepRepository.mergeHistory`(큰 값만). iOS: `CMPedometer.queryPedometerData`(7일). HealthKit 은 쓰지 않는 것을 권한다(심사 · 개인정보 표가 늘어난다).
- 하루 걸음 올리기 `steps_sync(p_days)`(`data/repo/DailyStepsUploader.kt` — 바뀐 날만, 어제 · 오늘) · 하루 걸음 상자 `step_box_claim`.

### 6.3 알림 채널(안드로이드) → iOS 분류

| 채널 | 쓰임 | iOS |
|---|---|---|
| `run_live`(`service/RunNotification.kt`) | 러닝 중 상시 알림(안드로이드 16 실시간 알림 · 일시정지 / 다시) | Live Activity |
| `walk_session` | 예전 채널 — 앱이 지운다(`deleteNotificationChannel`) | — |
| `run_shoe_alert` | 신발 20% · 10% · 다 씀 | 로컬 알림(시간 민감) + 러닝 소리 |
| `crew_start` | 앱이 뒤에 있을 때 크루 출발 | 로컬 알림 |
| `crew_run_alert` | 혼자 남아 크루 러닝 끝남 | 로컬 알림 |
| `reminder` · `daily_rewards` | 목표 알림 · 새 보상 | 로컬 알림 |
| `community` | 서버 푸시(앱이 앞에 있을 때 앱이 띄움) | 원격 푸시 |

### 6.4 푸시

- 앱: Firebase Messaging. 토큰을 `push_register(p_token, p_locale)` 로 보내고, 로그아웃 때 `push_unregister(p_token)`(`push/PushRegistrar.kt`). 받을 종류는 `notify_prefs_set(p_push, p_goal_reminder, p_party_invite, p_event_news)`.
- 서버 표 `push_tokens(token, user_id, platform 'android' | 'ios', locale)` — `platform` 열은 있지만 **`push_register` 가 플랫폼 인자를 받지 않아 늘 `android`** 로 들어간다.
- `push-send`: FCM HTTP v1, `message = {token, notification{title, body}, data{title, body, link, kind}, android{notification{channel_id:"community", tag?}}}`. 크루 채팅 · 방 알림은 `tag` 로 방마다 하나. 404 · UNREGISTERED 면 토큰을 지운다.
- 푸시 종류(`kind`): COMMENT · REPLY · CREW_CHAT · CREW_DECIDED · CREW_FLASH · CREW_REQUEST · PARTY_OPEN · PARTY_STARTED · PARTY_MISSED · ITEM_GRANTED · REWARD_EVENT · REWARD_RULES · MARKET_RECLAIMED · UPDATE_REWARD · WALLET_LINKED. 글은 서버가 받는 사람 언어로 짓는다.
- 앞에 있을 때 PARTY_STARTED · PARTY_MISSED 는 앱 화면이 대신 알린다(`push/PushService.kt`).
- **APNs 지원**: 함수 안에 APNs 직접 호출은 없다. Firebase iOS SDK 를 쓰고 APNs 인증 키를 Firebase 에 올리면 FCM 토큰으로 같은 함수가 iOS 에도 보낸다(`notification` 은 FCM 이 APNs alert 로 옮긴다). 다만 `apns` 묶음이 없어 소리 · 묶음(`apns-collapse-id` / `thread-id`) · 배지가 없다 → 9.2.

### 6.5 링크(App Links → Universal Links)

- 매니페스트: `https://stepupcrew.com` · `www.stepupcrew.com` 의 `/c/`(크루 초대 — 크루 id UUID) · `/f/`(번개 — 글 번호), `autoVerify`. 웹은 `web/_redirects` 가 둘 다 `invite.html` 로.
- 푸시 · 알림의 `link`(`core/InviteLinks.kt` `pushTargetOf`): `post/<id>` · `flash/<id>` · `room/<크루>/<방>` · `crew/<id>` · `crew/<id>/requests` · `crew-chat/<id>` · `bag` · `run` · `shoes` · `draw`.
  방 링크는 이 폰이 이미 그 방에 있을 때만 바로 열고, 아니면 그 크루의 열린 대기실 목록(보안 점검 2026-11-22).
- 안드로이드는 다른 앱이 같은 인텐트를 흉내 낼 수 있어 우리 알림에만 설치마다 비밀 표(`core/LinkToken.kt`)를 싣는다. iOS 는 알림 `userInfo` 가 우리 앱 것만 오므로 필요 없다.
- **iOS 할 일**: `web/.well-known/apple-app-site-association`(팀 id · 번들 id · `/c/*` · `/f/*`)을 만들고 `web/_headers` 에 `Content-Type: application/json` 을 단다. 지금은 `assetlinks.json` 만 있다.

### 6.6 공유

`components/ShareSheet.kt` `StepUpShareSheet` — 카드 그림(`ShareCards.kt` · `RunShareCard.kt`)을 `cacheDir/shared` 에 PNG 로 만들어 깔린 앱으로 보낸다(카카오 SDK 없음). 보내는 글과 미리보기는 같은 값. iOS: `ImageRenderer` + `ShareLink` / `UIActivityViewController`.
크루 초대 · 번개 링크는 4.5절 주소(`InviteLinks.crewLink` · `flashLink`).

### 6.7 바깥 앱 열기

`core/ExternalIntents.kt` — 앱 설정 · 위치 설정 · 지도 앱으로 장소 · 경로 · 좌표(`geo:` 없으면 `google.com/maps`) · 웹 주소(`core/SafeUrl.kt` 로 걸러서). iOS: `UIApplication.openSettingsURLString` · Apple 지도(`maps.apple.com`) 또는 구글 지도.

### 6.8 소리 · 진동

- `ui/experience/ExperienceFeedback.kt` 의 `FeedbackCue` = 파일과 1 : 1(`res/raw/*.ogg` 65개). 목록 · 배치표는 `design/sound-2026-11-26/`(`placement.pdf` · `sounds.csv`), 검사 `tools/check_experience_assets.py`.
- 규칙(`ui/experience/SoundPolicy.kt` · `SoundPolicyTest`): 효과음 · 배경음 기본 켬, 버튼 누름 소리(`Tap` · `Back` · `PupTap`) 기본 끔, 무음 · 진동 · 방해 금지면 안 냄, 음악이 나오면 끄지 않고 잠깐 낮춤, 동시에 4개, 음량 1.0.
- 1km · 러닝 경고는 러닝 서비스가 낸다(`service/RunSounds.kt` — 화면이 꺼져 있어도). 배경음은 스댕이 방에서만(지금 닫힘).
- **iOS**: AVFoundation 은 ogg(Vorbis)를 재생하지 못한다 → `.caf` / `.m4a` 로 바꿔 넣는다. 화면이 꺼진 러닝 중 소리는 `AVAudioSession` `.playback` + `.duckOthers`(백그라운드 오디오 모드는 위치 모드로 깨어 있는 동안 소리를 낼 수 있게 `UIBackgroundModes: audio` 도 검토).

### 6.9 잠금화면 러닝 현황

안드로이드: 실시간 알림(16+) 또는 남색 알림(로고 · 흐르는 시계 · 거리 · 페이스) + 잠금 위 덮개(`LockRunPanel.kt`) + 알림에서 잠금 위 화면(`LockRunActivity`, `showWhenLocked`). 글은 `domain/RunNotificationText.kt`.
iOS: ActivityKit Live Activity(잠금화면 · Dynamic Island) — 시간은 `Text(timerInterval:)` 로 흐르게, 거리 · 페이스는 몇 초마다 업데이트, 일시정지 / 다시는 App Intents 버튼(iOS 17+).

### 6.10 지도

- 직접 만든 타일 지도(`components/MapTiles.kt` — 256px 타일, 줌 3~18, 메모리 캐시는 바이트로, 디스크 캐시는 출처별). 구글 지도 SDK 를 쓰지 않는다.
- 타일: MapTiler `https://api.maptiler.com/maps/streets-v2/256/{z}/{x}/{y}.png?key=…`, 키가 없으면 OSM `https://tile.openstreetmap.org/{z}/{x}/{y}.png`. 출처 글 "© MapTiler © OpenStreetMap contributors". User-Agent `StepUp/<판> (Android; +https://stepupcrew.com)`.
- 키: `BuildConfig.MAPTILER_KEY` — 비밀이 없으면 `app/build.gradle.kts` 에 박힌 기본 키를 쓴다(저장소가 공개라 이미 공개된 값). iOS 는 MapTiler 에서 따로 키를 만들어 번들 · 출처 제한을 거는 것을 권한다.
- 장소 찾기: MapTiler Geocoding(`data/remote/PlaceSearchApi.kt`).
- 따라가는 지도는 기본 줌 × 1.3(`FOLLOW_MAGNIFY`), 러닝 중 두 손가락 확대 0.25~3배. 러닝 키트 지도는 어두운 테마에서 막을 씌운다(`runTone`), 크루 지도는 늘 밝게.
- iOS: MapKit + `MKTileOverlay`(같은 MapTiler 타일) 또는 SwiftUI 위에 직접 그리기.

### 6.11 날씨 · 바탕 사진

설정에서 켠 사람만(`weather_background`), 홈에 올 때 30분에 한 번까지 Open-Meteo `https://api.open-meteo.com/v1/forecast`(`data/weather/WeatherClient.kt`) → 날씨 코드로 장소 사진 · 비 · 눈 효과(`ui/background/WeatherEffect.kt` · `domain/WeatherScene.kt`).

### 6.12 리뷰 요청

`domain/ReviewPrompt.kt`(`ReviewPromptTest`): 결과 화면은 서버가 확인한 러닝 · 러닝 3번 이상, 홈은 처음 연 날에서 7일 · 서로 다른 3일 넘게 연 사람 · 러닝 중 아님. 한 번 띄우면 30일.
우리 팝업(`review/ReviewPromptDialog.kt`) → `market://details` / Play 웹. **iOS 는 그대로 옮기면 안 된다(9.3).**

### 6.13 분석

Firebase Analytics(`core/Analytics.kt`) — `login` · `run_finish` · `crew_create` · `crew_invite_share` · `flash_join` · `party_start` · `post_create`. 이름 · 글 · 위치는 보내지 않는다. 광고 ID 권한은 매니페스트에서 뺐다.
iOS: Firebase Analytics iOS(IDFA 수집 끔 — `GOOGLE_ANALYTICS_IDFV_COLLECTION_ENABLED` 등 확인), ATT 창은 필요 없다.

## 7. 1 : 1 로 옮길 앱 안 규칙

서버가 정본인 숫자(적립 · 닳음 · 보상)는 앱이 셈하지 않는다. 다만 **미리 보여 주는 값 · 판정 · 문구 규칙**은 앱에 있고 화면이 이것에 기대므로 Swift 에도 같은 값 · 같은 검사가 필요하다.
경로는 `…/domain/` 기준, 검사는 `app/src/test/java/…/` 의 같은 이름 파일이다.

| 파일 | 하는 일 | 검사 |
|---|---|---|
| `RunDistance.kt` | 인정 거리(100m 부터 GPS · 상한) | `RunMechanicsTest` · `RunNotificationTextTest` |
| `RunTrack.kt` | 경로 문자열 encode / decode | `RunTrackTest` · `RunGeometryTest` · `RunJourneyTest` |
| `TrackFixRule.kt` | 위치 거르기 | `TrackFixRuleTest` |
| `FixClock.kt` | 위치 시각 | `FixClockTest` |
| `RunOverspeed.kt` | 과속 멈춤 · 금지 시간 | `RunOverspeedTest` · `RunFeedbackTest` |
| `RunStill.kt` | 30초 멈춤 | `RunStillTest` |
| `RunIntegrity.kt` | 러닝 무결성 판정(앱 쪽) | `RunIntegrityTest` |
| `RunPace.kt` · `RunRecords.kt` · `RunPlan.kt` | 페이스(50m 부터) · 기록 · 계획 | `RunPaceTest` · `RunRecordsTest` · `RunPlanTest` |
| `RunNotificationText.kt` | 잠금 · 알림 글 | `RunNotificationTextTest` |
| `RunVerdictReason.kt` | 서버 까닭 글 → 앱 글(서버 문구와 정확히 맞댐) | `RunVerdictReasonTest` |
| `RewardEconomy.kt` | 걸음 거리(0.762m) · 칼로리 · 신발 수명 · 예상 적립 미리보기 | `RewardEconomyTest` · `EconomyRootsRunTest` |
| `EconomyV4.kt` | `ShoeRules` · `StatRule` · `DailyMaxRule` · `TogetherRule` · 상자 · 지수 · 별 | `EconomyV4RulesTest` · `EconomyV4BoxesTest` · `EconomyRootsShoeTest` · `TogetherBonusTest` |
| `StatV5.kt` · `ShoePointsPreview.kt` · `ShoeForge.kt` · `ShoeDraw.kt` · `ShoeTier.kt` · `Sneaker.kt` · `ShoeCatalog.kt` · `ShoeLowAlert.kt` · `ShoeNickname.kt` | 신발 능력치 · 포인트 미리보기 · 강화 · 뽑기 상태 · 등급 · 도감 · 경고 · 별명 | `StatV5Test` · `ShoePointsModelTest` · `ShoeForgeTest` · `ShoeForgeXpTest` · `ShoeDrawStatusTest` · `ShoeDrawFlowTest` · `DrawOddsTest` · `ShoeCatalogTest` · `ShoeLowAlertTest` · `ShoeNicknameTest` |
| `DailyRewards.kt` · `StreakRules.kt` · `DayClock.kt` | 오늘의 보상 막대 · 연속 · 한국 날짜 | `DailyRewardsTest` · `DailyRewardsFixesTest` · `StreakRulesTest` · `DayClockTest` |
| `RunnerLevel.kt` | 러너 레벨 표시 · 예전 거리 레벨 | `RunnerLevelTest` |
| `ItemKind.kt` · `RunLuck.kt` | 아이템 종류 · 겹침 규칙(`RunItemPicks.covered`) · 운 | `ItemsTest` · `EconomyV4BoxesTest` |
| `CrewRunPool.kt` · `CrewRoom.kt` · `CrewCards.kt` · `CrewHome.kt` · `CrewChat.kt`(`ChatRules`) | 크루 러닝 공용 체력 · 대기실 · 명함 · 홈 · 채팅 규칙 | `CrewRunPoolTest` · `CrewRunBeatsTest` · `CrewRoomsTest` · `CrewCardsTest` · `CrewHomeTest` · `CrewChatTest` |
| `Community.kt` · `Stories.kt` · `StoryRuns.kt` · `PostLimits.kt` · `Territory.kt` · `Leaderboard.kt` | 글 · 이야기 · 길이 제한 · 땅 · 순위 | 같은 이름 `…Test` |
| `ReviewPrompt.kt` | 리뷰 요청 때 | `ReviewPromptTest` |
| `PatchNotes.kt` | 업데이트 내역 · 소식 창 | `PatchNotesTest` |
| `Onboarding.kt` · `RecordingOwner.kt` | 첫 사용 규칙 · 러닝 계정 | `OnboardingRulesTest` · `RecordingOwnershipTest` |
| `MarketShoeLook.kt` · `WalletApps.kt` | 거래소 신발 모양 · 지갑 앱 목록(WALLET_LINK) | `MarketShoeLookTest` · `WalletAppsTest` |

`domain/` 밖의 규칙:

| 파일 | 하는 일 | 검사 |
|---|---|---|
| `ui/components/TextJoin.kt` | `joinShown()`(한 · 영 ", " · 일 「、」 · 중 「，」) · `joinSentences` | (Robolectric 화면 검사에서 간접) — Swift 단위 검사를 새로 |
| `ui/components/SupFormat.kt` | SUP 숫자 모양 | `SupFormatTest` |
| `ui/AppChromePolicy.kt` | 길 → 탭 · 머리 · 하단 탭 보이기 · 위치 미리 잡기 | `AppChromePolicyTest` · `NavTabsTest` |
| `ui/experience/SoundPolicy.kt` | 소리 규칙 | `SoundPolicyTest` |
| `ui/screens/walk/FreeRunStartMotion.kt` | 출발 연출 시간표(`RECORD_AT = 0`) | `FreeRunStartMotionTest` |
| `ui/screens/walk/CrewRunResultRules.kt` | 크루 결과 표시 | `CrewRunTest` |
| `data/repo/RequestKeys.kt` · `RecordedBalances.kt` · `MarketRefusal.kt` | 요청 번호 · 잔고 맞추기 · 거절 글 | `RequestKeysTest` · `RecordedBalancesTest` · `MarketRefusalTest` |
| `core/InviteLinks.kt` · `core/SafeUrl.kt` | 링크 풀기 · 안전한 주소 | `InviteLinksTest` · `SafeUrlTest` |
| `service/WalkSessionService.kt`(상태 계산 부분) | 러닝 상태 기계 | `RunMechanicsTest` · `RunJourneyTest` · `ClaimUploadTest` |

서버와 앱 값을 맞대어 보는 스크립트: `scripts/check-economy-twin.py`(`ShoeRules.FALLBACK` · `StatRule` · `DailyMaxRule` · 강화 · 목표 · 러너 기본값 = 서버). iOS 에도 같은 기본값을 두면 이 스크립트를 Swift 파일까지 읽게 넓힌다.

## 8. 자산

| 종류 | 위치 | 비고 |
|---|---|---|
| 글꼴 | `res/font/` — `paperlogy_4regular` · `5medium` · `6semibold` · `7bold` · `8extrabold`, `saira_condensed_semibold`, `barlow_bold` · `barlow_semibold`(코드에서 안 씀) | 본문 = Paperlogy(`ui/theme/Type.kt` `StepUpSans` — 굵기 매핑: Normal 4 · Medium/SemiBold 5 · Bold 6 · ExtraBold 7 · Black 8), 큰 숫자 = Saira Condensed SemiBold 한 파일(`StepUpNumbers`, 자간 0). 라이선스 `assets/licenses/` |
| 색 | `ui/components/StepUpUi.kt` `DarkBlueUi` · 밝은 쪽 | 어두움: 바탕 #000000 · 카드 #0F1829 · 올림 #152036 · 채움 #172236 · 글 #F6F7FA · 보조 #A7AFBC · 선 #20283D · 주 #3D74FA · 강조 글 #7DA2FF · 라이브 #FF8B9A · 성공 #32D74B. 밝음: 바탕 #F4F5FA · 카드 #FFFFFF · 채움 #E9ECF2 · 글 #10192C · 보조 #606A7B · 선 #DFE3EB · 주 #2458E9 · 라이브 #B12A3E · 성공 #1E8E3E. 테마 기본은 기기 설정 따르기. 원 토큰 `docs/redesign/ui-final-2026-10-25/` |
| 로고 · 아이콘 | `design/brand/`(README 에 바탕별 파일) · `drawable-nodpi/logo_*` · `brand_logo` | 새로 그리지 않는다 |
| 신발 그림 | `drawable-nodpi/shoe_*` 70 · `shoe_grade_*` 34 · `sneaker_{fire,water,wind,lightning}_*` 13씩 | 이름 규칙은 `ui/components/ShoeCatalogRes.kt` · `SneakerArt.kt` |
| 홈 · 스댕이 · 뽑기 · 아이템 · 지갑 로고 | `home_bg_*` 30 · `home_pup_*` · `pup_*` · `draw_box_*` 5 · `item_*` · `wallet_logo_*` 4 | 스댕이 방 그림은 닫힌 기능 |
| 장소 사진 | `assets/backgrounds/<장소 id>/` 42곳 · `spots.json` · `assets/run_photos/` 15 | `ui/background/RunBackground.kt` |
| Lottie | `assets/pup/lv*/`(출발 연출이 `pup/lv4/idle_loop.json` · `touch.json` 을 쓴다) | iOS lottie-ios |
| 소리 | `res/raw/*.ogg` 65 | ogg → caf / m4a 변환 필요(6.8) |
| 화면 글자 | `res/values/`(영어, 기본) · `values-ko` · `values-ja` · `values-zh` — 파일 105개, 언어마다 약 6,690개 + 복수형 13 + 배열 3, 번역 안 하는 것 13 | `Localizable.xcstrings` 로 옮긴다. 형식 `%1$s` · `%,d` 를 iOS 형식으로. 검사 `scripts/check-strings.py` · `scripts/check-copy.py`(서버 · 데모 · 디버그 · 준비 중 금지어) |
| 언어 고르기 | `core/AppLocale.kt` · `xml/locales_config` | iOS 는 앱별 언어 설정(시스템) + 앱 안 언어 화면 |

## 9. iOS 와 App Store 에서 바꿀 것 · 위험

### 9.1 로그인 — Apple 로 로그인(필수)

- 가이드라인 4.8: 구글 같은 제3자 로그인을 주면 같은 급의 개인정보 보호 로그인(Apple 로 로그인)도 줘야 한다.
- Supabase 는 `grant_type=id_token` + `provider: "apple"` 를 받는다(Apple 공급자 켜기 · 서비스 id · 키).
- **서버에서 막히는 곳 셋**:
  1. `public.access_gate`(0126): `app_metadata.providers` 에 `google` 이 없으면 403 `email_not_allowed`. → `google` 또는 `apple` 이면 지나가게 고친다(새 마이그레이션 — 0126 을 복사해 조건만).
  2. `public.hook_before_user_created`(0126, 대시보드에서 켰다면): provider 가 `google` 이 아니면 가입을 막는다. → `apple` 추가.
  3. `public.handle_new_user`(0127): 구글일 때만 `full_name` 으로 이름을 넣는다. Apple 은 이름을 ID 토큰에 주지 않고 첫 로그인 때 앱에만 준다 → 앱이 받은 이름을 `profile_name_set` 으로 보낸다(서버는 '러너' 로 시작).
- 같은 사람이 구글 · Apple 두 번 들어오면 계정이 둘이 될 수 있다(Apple 은 이메일을 가려 줄 수 있다). 계정 잇기 정책이 필요하다(사용자 결정).
- 계정 삭제 때 **Apple 토큰 취소**(가이드라인 5.1.1(v) · Apple 공지): 지금 `account_delete` 는 SQL 함수뿐이다. Apple refresh 토큰을 `https://appleid.apple.com/auth/revoke` 로 취소하는 Edge Function 이 새로 필요하다(Apple 클라이언트 비밀은 서버에만).
- 구글 로그인 iOS: GoogleSignIn iOS SDK 의 ID 토큰을 같은 `grant_type=id_token` 으로. Supabase 구글 공급자의 "허용 클라이언트 id" 에 iOS 클라이언트 id 를 더하고, nonce 를 같은 방식(해시를 구글에, 원본을 Supabase 에)으로 쓸 수 있는지 SDK 판을 확인한다.
- 심사용 접근: 비공개 · 공개 베타 동안은 접속 코드가 필요하다. App Review 메모에 코드(`admin_access_code_named`)와 차례를 적는다. 시험 계정(이메일 로그인)은 iOS 스토어 판에 길이 없으므로, 심사자는 자기 Apple / 구글 계정으로 들어간다 — 신발 · 기록이 빈 새 계정으로 보게 된다(필요하면 심사 전용 계정을 `test_account_seed` 로 채우고 로그인 길을 따로 정한다 — 사용자 결정).

### 9.2 푸시 — APNs

- Firebase iOS SDK + APNs 인증 키(.p8)를 Firebase 프로젝트에 올린다 → 지금 `push-send` 가 그대로 iOS 로도 간다.
- 고칠 것: ① `push_register` 에 `p_platform`(기본 'android')을 더해 `push_tokens.platform` 에 적는다 ② `push-send` 의 FCM 메시지에 `apns: {headers: {"apns-collapse-id": tag}, payload: {aps: {sound: "default", "thread-id": …}}}` 를 더한다(크루 채팅 · 방 묶음은 안드로이드의 `tag` 와 같은 값) ③ 앱이 앞에 있을 때 띄우는 규칙(PARTY_STARTED · PARTY_MISSED)은 `userNotificationCenter(_:willPresent:)` 에서.
- 함수 · 테이블 모양을 바꾸면 예전 안드로이드 판이 계속 되게 인자는 기본값으로만 더한다.

### 9.3 리뷰 요청

가이드라인 5.6.1 — 리뷰는 제공된 API 로만 요청하고 직접 만든 리뷰 요청 창은 쓰지 않는다. iOS 는 `ReviewPrompt` 때 규칙을 그대로 두고 그때 `SKStoreReviewController.requestReview(in:)`(시스템이 1년 3번까지 제한)만 부른다.
설정의 "StepUp 평가하기" 줄은 App Store 리뷰 쓰기 주소(`itms-apps://itunes.apple.com/app/id<앱 id>?action=write-review`)로 열어도 된다.

### 9.4 판 번호 · 강제 업데이트

- 안드로이드: 스토어 versionCode(지금 32) → 머리글 `x-stepup-version` = versionCode % 1000. 서버는 `app_min_version_code` 하나로 막는다.
- iOS 를 같은 숫자 줄에 두면(iOS `CFBundleVersion` 의 마지막 정수를 같은 "스토어 번호"로) 서버를 안 고쳐도 되지만, 한쪽만 올리고 싶을 때 다른 쪽까지 막힌다.
- 권장: 머리글 `x-stepup-platform: ios` 를 더하고 서버에 `app_min_version_code_ios` 를 두어 `access_gate` 가 플랫폼별로 비교(헤더가 없으면 안드로이드). `app_client_report(p_version_code, p_version_name)` 에도 플랫폼을 더한다.
- 업데이트 화면의 버튼은 App Store 주소로.

### 9.5 지갑 주소 연결 · 블록체인

- 안드로이드 스토어 판은 지갑 주소 연결만 켰다(`WALLET_LINK` — 지갑 앱 안 브라우저 → `wallet.html` 서명 → `wallet_link_challenge`). 개인키는 받지 않는다.
- App Store 3.1.5(암호화폐): 지갑 · 거래소 · NFT 관련 기능은 심사에서 따로 묻는다. 지금 iOS 에서 이 기능이 주는 이득(상급 뽑기는 스토어 판에 없음)이 작으므로 **iOS 첫 판은 끄는 것(`WALLET_LINK = false`)을 권한다** — 사용자 결정.
- 서버는 스토어 판 사용자의 활동도 가명으로 공개 블록체인(GIWA 테스트넷)에 올린다(0078 — 앱 출석 `chain_check_in` 은 스토어 판도 하루 한 번 부른다). iOS 개인정보 표 · 개인정보처리방침에 같은 내용을 적는다(9.7).

### 9.6 앱 안 화폐(SUP) · 뽑기 · 상자 · 거래소

- 돈을 받고 파는 것이 없다(결제 라이브러리 없음). SUP 는 걸어서 버는 포인트이고, 상자 · 부스터는 SUP 로만 산다. 그래서 3.1.1 의 인앱결제 의무는 걸리지 않는다.
- 3.1.1 은 무작위 아이템(루트 박스)의 확률 공개를 요구한다(구매 전에). 뽑기 확률은 앱 안(`draw_odds` — 기회 받는 방법 시트)과 약관에 있다. **SUP 로 사는 상자(`box_buy`)에서 무엇이 어떤 확률로 나오는지 사기 화면에서 바로 보이는지 확인**하고, 없으면 상자 사기 판에 확률 링크를 둔다.
- 이용자 간 거래소는 앱 · 서버 모두 멈춰 있다. iOS 도 보기만 두거나 아예 빼는 것을 권한다(가상 재화의 사용자 간 거래는 심사 질문이 된다).
- 앱 설명 · 화면에서 SUP 의 현금 가치 · 출금 · 투자를 말하지 않는다(안드로이드 스토어 판과 같다).

### 9.7 개인정보 — 권한 문구 · 개인정보 표 · 매니페스트

Info.plist 문구(4개 언어):

| 키 | 쓰임 |
|---|---|
| `NSLocationWhenInUseUsageDescription` | 러닝 경로 · 크루 러닝 위치 · 모임 장소 · 이야기 장소 |
| `UIBackgroundModes` = `location`(+ 필요하면 `audio`, `remote-notification`) | 화면이 꺼진 러닝 기록 · 러닝 소리 · 푸시 |
| `NSMotionUsageDescription` | 걸음(CMPedometer) |
| `NSPhotoLibraryAddUsageDescription`(공유 카드를 사진에 저장한다면) | 기록 카드 저장 |
| `NSUserTrackingUsageDescription` | **넣지 않는다**(추적 없음) |

App Store 개인정보 표 — 안드로이드 `docs/PLAY-STORE.md` "데이터 보안" 과 맞춘다:

| Apple 분류 | 항목 | 쓰임 | 나와 연결 |
|---|---|---|---|
| 위치 — 정확한 위치 | 러닝 경로 · 모임 · 이야기 장소 | 앱 기능 | 예 |
| 연락처 정보 — 이름 · 이메일 | 구글 · Apple 계정 | 앱 기능 · 계정 | 예 |
| 건강 및 피트니스 — 피트니스 | 걸음 · 러닝 | 앱 기능 | 예 |
| 사용자 콘텐츠 — 기타 · 사진 | 글 · 댓글 · 채팅 · 코스 · 이야기, 러닝 기록 카드 | 앱 기능 | 예 |
| 식별자 — 사용자 id · 기기 id | 계정 id · 푸시 토큰 · Firebase 설치 id | 앱 기능 · 분석 | 예 |
| 사용 데이터 — 제품 상호작용 | Firebase Analytics 이벤트 7개 | 분석 | 예 |
| 금융 정보 — 기타 | SUP · 거래 내역(지갑 주소는 WALLET_LINK 를 켤 때만) — **iOS 앱은 해당 없음**(2026-12-11 지갑 주소 연결을 뺐다 · App Privacy 에 금융 정보 없음, APP-STORE.md 4-3) | 앱 기능 · 사기 방지 | 예 |
| 추적 | 없음 | | |

- 활동 기록 가명의 공개 블록체인 게시(0078)는 Apple 표에 "공유"라는 칸이 없다 — 개인정보처리방침과 App Review 메모에 밝힌다.
- 개인정보 매니페스트(`PrivacyInfo.xcprivacy`): `UserDefaults`(CA92.1) · 파일 시각(지도 타일 캐시를 날짜로 지운다면 C617.1) · 부팅 시각(걸음 기준점을 부팅 기준으로 둔다면 35F9.1) 등 사용한 "필수 이유 API" 를 적는다. Firebase · Lottie 는 자체 매니페스트를 담은 판을 쓴다.
- 수출 규정: HTTPS 만 쓰므로 `ITSAppUsesNonExemptEncryption = false`.

### 9.8 사용자 생성 콘텐츠(가이드라인 1.2)

있음: 신고(`content_report` · `crew_chat_report`) · 차단(`user_block`) · 신고 5건이면 숨김 · 채팅 사진은 내 러닝 기록 카드만 · 크루 대표 이미지는 기본 이미지만.
더 볼 것: Apple 은 "불쾌한 콘텐츠를 용납하지 않는다"는 약관 동의를 가입 때 받기를 요구한다. 안드로이드는 2026-10-29 에 **로그인 화면의 약관 동의 줄을 뺐다** — iOS 는 로그인 화면이나 첫 설정에 약관 · 개인정보 동의 한 줄(링크)을 다시 두는 것을 권한다. 연락처(`stepupofficial@stepupcrew.com`)는 지원 화면에 있다.

### 9.9 계정 삭제(5.1.1(v))

있다 — 내 정보 › 설정 › 연결된 계정 › 계정 삭제(`account_delete`, 0021 — 프로필 · 러닝 · 원장 · 글 · 코스 · 땅 표시를 지우고 크루장이면 넘김, 응답을 잃으면 다시 보내지 않고 "모름"으로) · 웹 `https://stepupcrew.com/delete-account`.
iOS 에서 더할 것: Apple 로그인 토큰 취소(9.1). 로그아웃은 같은 화면 · `push_unregister` 뒤 이 폰 사본 지우기.

### 9.10 백그라운드 · 배터리

- 안드로이드의 "배터리 최적화 제한 없음" 안내(`CheckBatteryHint`)는 iOS 에 없다. 대신 저전력 모드 · 위치 정확도 감소 · 위치 권한 "사용 안 함"으로 바뀐 경우를 안내한다.
- iOS 는 사용자가 앱을 위로 밀어 끄면 위치 업데이트도 멈춘다 → 다시 열면 체크포인트로 "이어 달리기 / 저장" 질문(안드로이드와 같은 흐름).
- 걸음은 CMPedometer 가 기기에서 계속 세므로 끊긴 시간의 걸음도 다시 받을 수 있다(시작 시각부터 질의).

### 9.11 그 밖

- Open-Meteo 무료 API 는 비상업 용도 조건이다 — 안드로이드도 같은 문제다(상업 출시 전에 유료 · 다른 공급자 검토, 사용자 결정).
- OSM 타일 서버는 앱 대량 사용을 금지한다 — MapTiler 키가 늘 있게 한다(OSM 은 대비로만).
- 나이 등급: 사용자 간 소통 · 위치 공유가 있다(안드로이드는 만 14세 이상 권장). App Store 새 등급 설문에 같은 답.
- 위치기반서비스사업 신고 · SUP · 거래소 법률 검토는 안드로이드와 같은 사용자 몫(`docs/PLAY-STORE.md`).
- 서버 함수 약속: iOS 가 부르는 함수 목록을 `supabase/tests/` 에 하나 더 만들어 서버 검사가 지키게 한다(4.7).

## 부록 A. 앱이 부르는 RPC 전체(206개)

`app/src/main/java` 에서 따옴표로 적힌 이름이 서버 `public` 함수와 같은 것 + `/rpc/<이름>` 을 모았다. 인자는 그 호출부의 `put("p_…")` 를 기계로 모은 것이라
한 파일에 비슷한 함수가 붙어 있으면 이웃 함수의 인자가 섞였을 수 있다 — Swift 로 옮길 때는 같은 이름의 Kotlin 함수를 열어 확인한다.
"앱이 읽는 타입"은 대답을 푸는 Kotlin 클래스다(열 이름은 그 클래스의 `@SerialName`).
"스토어 판" 칸의 "확인"은 둘 다 남은 짝 함수(예: `post_toggle_like` · `post_set_like`) 가운데 지금 화면이 어느 쪽을 부르는지 Kotlin 에서 확인하라는 뜻이다.

| RPC | 보내는 인자(p_*) | 앱이 읽는 타입(Kotlin) | 부르는 파일 | 스토어 판 |
|---|---|---|---|---|
| `access_code_issue` | - | AccessIssueRow | AccessApi | 예전 판 · 대비 경로(새 짝 함수가 있음 — 확인) |
| `access_code_issue_v2` | - | AccessIssueRow | AccessApi | 스토어 판 |
| `access_mode` | - | - | AccessApi | 스토어 판 |
| `access_redeem` | p_code | AccessRedeemRow | AccessApi | 스토어 판 |
| `access_status` | - | AccessStatusRow | AccessApi | 스토어 판 |
| `account_delete` | - | - | StepUpServer | 스토어 판 |
| `app_client_report` | p_version_code, p_version_name | - | EconomyApi | 스토어 판 |
| `boost_buy` | p_kind, p_request | Double | EconomyApi | 예전 규칙 · 서버가 없을 때의 대비(새 iOS 는 안 불러도 됨 — 확인) |
| `box_buy` | p_kind, p_request | Double | EconomyApi | 스토어 판 |
| `box_status` | - | - | DailyRewardsApi, EconomyApi | 스토어 판 |
| `chain_check_in` | - | - | EconomyApi | 스토어 판 |
| `chain_recipient_set` | p_on | Boolean | EconomyApi | WEB3 화면(체인 기록)에서만 |
| `coaching_apply_pace` | p_expected_revision, p_result_id | CoachPrefsSave | CoachingApi | 제외 권장(AI 코칭 잠김 · RunMenuLocks.COACHING) |
| `coaching_apply_plan` | p_expected_revision, p_tz, p_week_start | CoachPlanApply | CoachingApi | 제외 권장(AI 코칭 잠김 · RunMenuLocks.COACHING) |
| `coaching_consent_grant` | p_version | - | CoachingApi | 제외 권장(AI 코칭 잠김 · RunMenuLocks.COACHING) |
| `coaching_consent_withdraw` | p_delete_results | Int | CoachingApi | 제외 권장(AI 코칭 잠김 · RunMenuLocks.COACHING) |
| `coaching_job_retry` | p_job_id | CoachStatus | CoachingApi | 제외 권장(AI 코칭 잠김 · RunMenuLocks.COACHING) |
| `coaching_prefs_save` | p_auto, p_expected_revision, p_goal, p_minutes, p_runs, p_weekly | CoachPrefsSave | CoachingApi | 제외 권장(AI 코칭 잠김 · RunMenuLocks.COACHING) |
| `coaching_recommend` | p_locale, p_request, p_tz | CoachStatus | CoachingApi | 제외 권장(AI 코칭 잠김 · RunMenuLocks.COACHING) |
| `coaching_run` | p_locale, p_request, p_started_at | CoachStatus | CoachingApi | 제외 권장(AI 코칭 잠김 · RunMenuLocks.COACHING) |
| `coaching_splits_put` | p_laps, p_started_at | - | CoachingApi | 제외 권장(AI 코칭 잠김 · RunMenuLocks.COACHING) |
| `coaching_state` | p_tz | CoachServerSnapshot | CoachingApi | 제외 권장(AI 코칭 잠김 · RunMenuLocks.COACHING) |
| `coaching_week` | p_locale, p_request, p_tz, p_week_start | CoachStatus | CoachingApi | 제외 권장(AI 코칭 잠김 · RunMenuLocks.COACHING) |
| `comment_create` | p_body, p_client_key, p_parent, p_post | - | CommunityApi | 스토어 판 |
| `comment_delete` | p_comment | - | CommunityApi | 스토어 판 |
| `content_report` | p_note, p_reason, p_target, p_type | - | CommunityApi, CrewApi | 스토어 판 |
| `course_leaderboard` | p_course_track, p_limit | CourseRankRow | CourseApi | 스토어 판 |
| `course_run_submit` | p_course_track, p_started_at | CourseRunResult | CourseApi | 스토어 판 |
| `course_share` | p_area, p_distance_km, p_elevation_m, p_name, p_track | Long | CourseApi | 스토어 판 |
| `course_toggle_like` | p_course | Boolean | CourseApi | 스토어 판 |
| `course_unshare` | p_track | - | CourseApi | 스토어 판 |
| `crew_application` | p_application | CrewApplicationRow | CrewApi | 스토어 판 |
| `crew_application_cancel` | p_application | CrewStatusRow | CrewApi | 스토어 판 |
| `crew_application_decide` | p_application, p_approve | CrewDecisionRow | CrewApi | 스토어 판 |
| `crew_application_seen` | p_application | - | CrewApi | 스토어 판 |
| `crew_apply` | p_client_key, p_crew, p_message, p_phrases | CrewApplyRow | CrewApi | 스토어 판 |
| `crew_chat_confirm` | p_client_ids, p_crew | ChatMessageRow | CrewChatApi | 스토어 판 |
| `crew_chat_delete` | p_message | ChatMessageRow | CrewChatApi | 스토어 판 |
| `crew_chat_hide` | p_message | ChatMessageRow | CrewChatApi | 스토어 판 |
| `crew_chat_history` | p_before_seq, p_crew, p_limit | ChatMessageRow | CrewChatApi | 스토어 판 |
| `crew_chat_image` | p_message | - | CrewChatApi | 스토어 판 |
| `crew_chat_notice_delete` | p_notice | - | CrewChatApi | 스토어 판 |
| `crew_chat_notice_save` | p_body, p_client_key, p_crew, p_meeting, p_meeting_change, p_notice, p_pinned, p_title | ChatNoticeRow | CrewChatApi | 스토어 판 |
| `crew_chat_notices` | p_crew | ChatNoticeRow | CrewChatApi | 스토어 판 |
| `crew_chat_notify_set` | p_crew, p_on | Boolean | CrewChatApi | 스토어 판 |
| `crew_chat_read` | p_crew, p_seq | Long | CrewChatApi | 스토어 판 |
| `crew_chat_report` | p_message, p_reason | - | CrewChatApi | 스토어 판 |
| `crew_chat_rooms` | - | ChatRoomRow | CrewChatApi | 스토어 판 |
| `crew_chat_search` | p_crew, p_query | ChatMessageRow | CrewChatApi | 스토어 판 |
| `crew_chat_send` | p_body, p_client_id, p_crew, p_image, p_reply_to | ChatMessageRow | CrewChatApi | 스토어 판 |
| `crew_chat_sync` | p_crew, p_since_rev | ChatSyncRow | CrewChatApi | 스토어 판 |
| `crew_create` | p_area, p_join_policy, p_monogram, p_name, p_tagline | - | CrewApi, core/Analytics | 예전 판 · 대비 경로(새 짝 함수가 있음 — 확인) |
| `crew_create_card` | p_area, p_capacity, p_client_key, p_distance, p_goal_km, p_image, p_image_bg, p_lat, p_leader_note, p_lng, p_meet_days, p_meet_time, p_moods, p_name, p_recruiting, p_tagline | - | CrewApi | 스토어 판 |
| `crew_decide` | p_approve, p_crew, p_user | - | CrewApi | 스토어 판 |
| `crew_dissolve` | p_crew | - | CrewApi | 스토어 판 |
| `crew_home` | p_crew | CrewHomeRow | CrewHomeApi | 스토어 판 |
| `crew_join` | p_crew | - | CrewApi | 스토어 판 |
| `crew_leaderboard` | p_period | CrewRankRow | CrewApi | 스토어 판 |
| `crew_leave` | p_crew | - | CrewApi | 스토어 판 |
| `crew_level` | p_crew | CrewLevelRow | CrewApi, CrewRunApi | 스토어 판 |
| `crew_luck_preview` | p_party | - | StatV5Api | 스토어 판 |
| `crew_meeting` | p_post | MeetingRow | CrewHomeApi | 스토어 판 |
| `crew_meeting_attendees` | p_post | AttendeeRow | CrewHomeApi | 스토어 판 |
| `crew_meeting_respond` | p_attend, p_post | MeetingRow | CrewHomeApi | 스토어 판 |
| `crew_meetings_upcoming` | p_crew | MeetingRow | CrewHomeApi | 스토어 판 |
| `crew_member_last_run` | p_crew, p_user | Maybe, RunRow | CrewHomeApi | 스토어 판 |
| `crew_member_remove` | p_crew, p_user | - | CrewApi | 스토어 판 |
| `crew_pending_applications` | p_crew | CrewApplicationRow | CrewApi | 스토어 판 |
| `crew_person` | p_crew, p_user | CrewPersonRow | CrewApi | 스토어 판 |
| `crew_requests` | p_crew | CrewRequestRow | CrewApi | 스토어 판 |
| `crew_roster` | p_crew | CrewMemberRow | CrewApi | 스토어 판 |
| `crew_run` | p_run | RunDetailRow | CrewHomeApi, CrewRunApi | 스토어 판 |
| `crew_run_beat` | p_party, p_state | CrewRunLiveRow | CrewRunApi | 스토어 판 |
| `crew_run_release` | p_party | Boolean | PartyApi | 스토어 판 |
| `crew_run_result` | p_started_at | CrewHomeApi.Maybe, CrewRunResultRow | CrewRunApi | 스토어 판 |
| `crew_run_room` | p_party | CrewRunRoomRow | CrewRunApi | 스토어 판 |
| `crew_run_today` | p_crew | CrewRunTodayRow | CrewRunApi | 스토어 판 |
| `crew_runs` | p_before_at, p_before_id, p_crew, p_day, p_limit, p_user, p_week | RunRow | CrewHomeApi | 스토어 판 |
| `crew_set_goal` | p_crew, p_goal_km | - | CrewApi | 스토어 판 |
| `crew_set_join_policy` | p_crew, p_policy | Int | CrewApi | 스토어 판 |
| `crew_set_recruiting` | p_crew, p_open | - | CrewApi | 스토어 판 |
| `crew_transfer_owner` | p_crew, p_user | - | CrewApi | 스토어 판 |
| `crew_update_profile` | p_crew, p_image, p_image_action, p_image_bg, p_leader_note, p_name, p_tagline | - | CrewApi | 스토어 판 |
| `crew_update_recruit` | p_capacity, p_crew, p_goal_change, p_goal_km, p_recruiting | - | CrewApi | 스토어 판 |
| `crew_update_running` | p_area, p_crew, p_distance, p_lat, p_lng, p_meet_days, p_meet_time, p_moods | - | CrewApi | 스토어 판 |
| `crew_week` | p_crew, p_week | WeekRow | CrewHomeApi | 스토어 판 |
| `draw_free` | - | Long | EconomyApi | 스토어 판 |
| `draw_odds` | - | - | EconomyApi, domain/Sneaker | 스토어 판 |
| `draw_status` | - | DrawStatusRow | EconomyApi | 예전 판 · 대비 경로(새 짝 함수가 있음 — 확인) |
| `draw_status_v2` | - | DrawStatusRow | EconomyApi | 스토어 판 |
| `economy_bootstrap` | - | - | EconomyApi | 스토어 판 |
| `event_claim` | p_event, p_tz | Double | EventApi | 스토어 판 |
| `event_disciplines_of` | p_id | DisciplineRow | RunningFeedApi | 스토어 판 |
| `event_progress` | p_event, p_tz | Double | EventApi | 스토어 판 |
| `flash_open_quick` | p_request, p_title | FlashQuickRow | PartyApi, ui/screens/community/CommunityViewModel | 스토어 판 |
| `forge_materials` | p_target | - | EconomyApi | 예전 규칙 · 서버가 없을 때의 대비(새 iOS 는 안 불러도 됨 — 확인) |
| `forge_quote` | p_materials, p_target | - | EconomyApi | 예전 규칙 · 서버가 없을 때의 대비(새 iOS 는 안 불러도 됨 — 확인) |
| `forge_result` | p_key | - | EconomyApi | 예전 규칙 · 서버가 없을 때의 대비(새 iOS 는 안 불러도 됨 — 확인) |
| `forge_start` | p_key, p_materials, p_quote, p_target | - | EconomyApi | 예전 규칙 · 서버가 없을 때의 대비(새 iOS 는 안 불러도 됨 — 확인) |
| `forge_xp_add` | p_key, p_materials, p_quote, p_target | - | ForgeXpApi | 스토어 판 |
| `forge_xp_materials` | p_target | - | ForgeXpApi | 스토어 판 |
| `forge_xp_quote` | p_materials, p_target | - | ForgeXpApi | 스토어 판 |
| `forge_xp_result` | p_key | - | ForgeXpApi | 스토어 판 |
| `get_running_event` | p_id | EventDetailRow | RunningFeedApi | 스토어 판 |
| `goal_claim` | - | Double | EconomyApi | 예전 규칙 · 서버가 없을 때의 대비(새 iOS 는 안 불러도 됨 — 확인) |
| `goal_claim_day` | p_day | Double | EconomyApi | 예전 규칙 · 서버가 없을 때의 대비(새 iOS 는 안 불러도 됨 — 확인) |
| `invite_list` | - | InviteeRow | InviteApi | 닫힘(InviteFeature.ENABLED=false) |
| `invite_redeem` | p_code | - | InviteApi | 닫힘(InviteFeature.ENABLED=false) |
| `invite_status` | - | InviteStatusRow | InviteApi | 닫힘(InviteFeature.ENABLED=false) |
| `item_use` | p_kind, p_request, p_sneaker | Int, ItemUseRow | ItemsApi | 스토어 판 |
| `items_me` | - | Bag | ItemsApi | 스토어 판 |
| `join_flash` | p_post_id | Int | CommunityApi, LiteRunApi | 스토어 판 |
| `leaderboard` | p_board, p_limit, p_period | LeaderboardRow | StepUpServer, ui/screens/leaderboard/LeaderboardScreen | 스토어 판 |
| `leave_flash` | p_post_id | Int | CommunityApi, LiteRunApi | 스토어 판 |
| `list_running_events` | p_distance, p_event_type, p_from, p_include_past, p_limit, p_offset, p_query, p_region, p_sort, p_status, p_to | EventRow | RunningFeedApi | 스토어 판 |
| `list_running_news` | p_category, p_limit, p_offset, p_publisher, p_query, p_sort | NewsRow | RunningFeedApi | 스토어 판 |
| `lite_account_delete` | - | - | LiteApi | 제외(LITE · TEST_TOOLS) |
| `lite_flash_list` | - | LiteFlashRow | LiteRunApi | 제외(LITE · TEST_TOOLS) |
| `lite_flash_open` | p_lead_min, p_request, p_title | LiteFlashOpened | LiteRunApi | 제외(LITE · TEST_TOOLS) |
| `lite_join` | - | LiteMe | LiteApi, LiteRunApi | 제외(LITE · TEST_TOOLS) |
| `lite_me` | - | LiteMe | LiteApi | 제외(LITE · TEST_TOOLS) |
| `lite_record_run` | (LiteRunApi 참고) | LiteRunRecorded | LiteRunApi | 제외(LITE · TEST_TOOLS) |
| `lite_run` | p_id | LiteRun | LiteApi | 제외(LITE · TEST_TOOLS) |
| `lite_runs` | - | LiteRun | LiteApi | 제외(LITE · TEST_TOOLS) |
| `luck_odds` | p_sneaker | LuckOdds | StatV5Api | 스토어 판 |
| `market_bid` | p_faction, p_min_level, p_model, p_price, p_rarity, p_request, p_variant | Long | MarketApi | 막힘(MarketFeature.TRADING=false · 서버 market_trading_enabled) |
| `market_bid_model` | p_faction, p_min_level, p_model, p_price, p_rarity, p_request, p_variant | Long | MarketApi | 막힘(MarketFeature.TRADING=false · 서버 market_trading_enabled) |
| `market_buy_now` | p_listing_id, p_request | Long | MarketApi | 막힘(MarketFeature.TRADING=false · 서버 market_trading_enabled) |
| `market_cancel_bid` | p_bid_id | - | MarketApi | 스토어 판 |
| `market_cancel_listing` | p_listing_id | - | MarketApi | 스토어 판 |
| `market_import` | p_comfort, p_durability, p_faction, p_level, p_local_id, p_luck, p_rarity, p_variant | Long | MarketApi | 예전 규칙 · 서버가 없을 때의 대비(새 iOS 는 안 불러도 됨 — 확인) |
| `market_list` | p_price, p_request, p_sneaker_id | Long | MarketApi | 막힘(MarketFeature.TRADING=false · 서버 market_trading_enabled) |
| `market_my_bids_v2` | - | MyBidRow | MarketApi | 스토어 판 |
| `market_my_sneakers` | - | MySneakerRow | MarketApi | 스토어 판 |
| `market_my_trades_v2` | p_limit | MyTradeRow | MarketApi | 스토어 판 |
| `market_sell_now` | p_bid_id, p_request, p_sneaker_id | Long | MarketApi | 막힘(MarketFeature.TRADING=false · 서버 market_trading_enabled) |
| `my_access_codes` | - | AccessCodeRow | AccessApi | 스토어 판 |
| `my_chain_activity` | p_limit | ChainActivityRow | EconomyApi | WEB3 화면(체인 기록)에서만 |
| `my_chain_settings` | - | ChainSettingsRow | EconomyApi | WEB3 화면(체인 기록)에서만 |
| `my_economy` | - | EconomyRow | EconomyApi | 스토어 판 |
| `my_forge_successes` | - | Int | EconomyApi | 스토어 판 |
| `my_shoe_xp` | - | ShoeXpRow | ShoeXpApi | 스토어 판 |
| `my_sneaker_dates` | - | Map, SneakerDateRow | EconomyApi | 스토어 판 |
| `my_sneakers` | - | ServerSneakerRow | EconomyApi | 스토어 판 |
| `my_sneakers_v5` | - | StatV5State | StatV5Api | 스토어 판 |
| `my_wallet` | - | MyWalletRow | EconomyApi | WALLET_LINK(스토어 판 켬 — iOS 결정 필요) |
| `notify_prefs_set` | p_event_news, p_goal_reminder, p_party_invite, p_push | - | PushApi | 스토어 판 |
| `party_course` | p_party | PartyCourseRow | PartyApi | 스토어 판 |
| `party_create` | p_course_km, p_course_name, p_course_track, p_crew, p_name, p_request | Long | PartyApi | 예전 판 · 대비 경로(새 짝 함수가 있음 — 확인) |
| `party_create_v2` | p_auto, p_capacity, p_course_km, p_course_name, p_course_track, p_crew, p_meet_lat, p_meet_lng, p_meet_place, p_mode, p_name, p_plan_at, p_request | Long | PartyApi, data/repo/CrewRepository | 스토어 판 |
| `party_finish` | p_party | - | PartyApi | 스토어 판 |
| `party_goal_set` | p_km, p_party | - | PartyApi | 스토어 판 |
| `party_join` | p_party | Long | PartyApi | 스토어 판 |
| `party_kick` | p_party, p_user | - | PartyApi | 스토어 판 |
| `party_leave` | p_party | - | PartyApi | 스토어 판 |
| `party_live` | p_km, p_party | - | PartyApi | 스토어 판 |
| `party_open` | p_crew, p_post | Long | PartyApi | 예전 판 · 대비 경로(새 짝 함수가 있음 — 확인) |
| `party_pick_shoe` | p_party, p_sneaker | - | CrewRunApi | 스토어 판 |
| `party_ping` | p_lat, p_lng, p_party | - | PartyApi | 스토어 판 |
| `party_ready` | p_party, p_ready | - | PartyApi | 스토어 판 |
| `party_rooms` | p_crew | PartyRoomsRow | PartyApi | 스토어 판 |
| `party_set_course` | p_course_km, p_course_name, p_course_track, p_party | Int | PartyApi | 스토어 판 |
| `party_share` | p_party, p_share | - | PartyApi | 스토어 판 |
| `party_start` | p_party | - | PartyApi, core/Analytics | 예전 판 · 대비 경로(새 짝 함수가 있음 — 확인) |
| `party_start_rev` | p_course_rev, p_party | - | PartyApi | 스토어 판 |
| `party_state` | p_party | PartyStateRow | PartyApi | 스토어 판 |
| `post_create` | p_body, p_capacity, p_category, p_client_key, p_crew, p_distance_km, p_lat, p_lng, p_meet_at, p_place, p_run_mode, p_title | - | CommunityApi, core/Analytics | 스토어 판 |
| `post_delete` | p_post | - | CommunityApi | 스토어 판 |
| `post_set_like` | p_liked, p_post | Boolean | CommunityApi | 스토어 판 |
| `post_toggle_like` | p_post | Boolean | CommunityApi | 예전 판 · 대비 경로(새 짝 함수가 있음 — 확인) |
| `premium_draw` | - | Long | EconomyApi | 상급 뽑기 — 스토어 판은 선물(GIFT) 기회가 있을 때만 |
| `profile_name_set` | p_name | - | EconomyApi | 스토어 판 |
| `profile_set_daily_goal` | p_goal | Int | EconomyApi | 스토어 판 |
| `pup_feed` | - | PupFeed | PupApi | 닫힘(PupFeature.OPEN=false) |
| `pup_me` | - | PupState | PupApi | 닫힘(PupFeature.OPEN=false) |
| `push_register` | p_locale, p_token | - | PushApi | 스토어 판 |
| `push_unregister` | p_token | - | PushApi | 스토어 판 |
| `record_session` | p_started_at, p_ended_at, p_steps, p_duration_sec, p_track, p_boost_bps, p_party_size, p_faction, p_mock_location, p_sneaker(0089, 없으면 빼고 다시) | SessionRecorded | StepUpServer | 스토어 판 |
| `report_overspeed_stop` | p_started_at, p_stopped_at, p_sneaker(0110, 없으면 빼고 다시) | - | StepUpServer, data/repo/OverspeedReporter | 스토어 판 |
| `run_items_use` | p_kinds, p_run_started_at | BagRowDto | ItemsApi, data/repo/ItemsRepository | 스토어 판 |
| `run_luck` | p_started_at | RunLuckResult | StatV5Api | 스토어 판 |
| `runner_badges` | p_users | - | RunnerLevelApi | 스토어 판 |
| `runner_me` | - | - | RunnerLevelApi | 스토어 판 |
| `save_event` | p_id, p_on | Boolean | RunningFeedApi | 스토어 판 |
| `save_news` | p_id, p_on | Boolean | RunningFeedApi | 스토어 판 |
| `session_tag_crew` | p_crew, p_started_at | - | StepUpServer | 스토어 판 |
| `shoe_rules_v4` | - | - | EconomyApi | 스토어 판 |
| `sneaker_equip` | p_id | - | EconomyApi | 스토어 판 |
| `sneaker_points_preview` | p_id | - | ShoePointsPreviewApi | 스토어 판 |
| `sneaker_points_set` | p_comfort, p_durability, p_efficiency, p_id, p_request | Int | EconomyApi | 예전 판 · 대비 경로(새 짝 함수가 있음 — 확인) |
| `sneaker_points_set_v5` | p_comfort, p_durability, p_efficiency, p_id, p_luck, p_request | Int | EconomyApi | 스토어 판 |
| `sneaker_repair` | p_id, p_points, p_request | Double | EconomyApi | 예전 판 · 대비 경로(새 짝 함수가 있음 — 확인) |
| `sneaker_repair_v2` | p_expected, p_id, p_points, p_request | - | EconomyApi | 스토어 판 |
| `sneaker_upgrade` | p_id, p_request | Int | EconomyApi | 예전 규칙 · 서버가 없을 때의 대비(새 iOS 는 안 불러도 됨 — 확인) |
| `step_box_claim` | - | StepBox | EventApi | 스토어 판 |
| `steps_sync` | p_days | - | EventApi | 스토어 판 |
| `story_create` | p_client_key, p_run | Long | CommunityApi | 스토어 판 |
| `story_runs` | - | StoryRunsRow | CommunityApi | 스토어 판 |
| `story_update` | p_post, p_run, p_run_change | - | CommunityApi | 스토어 판 |
| `territory_board` | p_limit | TerritoryStanding | TerritoryApi | 스토어 판 |
| `territory_view` | p_max_lat, p_max_lng, p_min_lat, p_min_lng | TerritoryCell | TerritoryApi | 스토어 판 |
| `user_block` | p_user | - | CommunityApi | 스토어 판 |
| `wallet_link_challenge` | - | - | EconomyApi | WALLET_LINK(스토어 판 켬 — iOS 결정 필요) |
| `weekly_crew_board` | p_top | CrewBoardRow | LeaderboardApi | 스토어 판 |
| `weekly_runner_board` | p_top | RunnerBoardRow | LeaderboardApi | 스토어 판 |
| `xp_bottle_pour` | p_sneaker | BottlePour | StatV5Api | 스토어 판 |

## 부록 B. UserPrefs 키(`strideup_prefs` · `stepup_auth`)

`data/prefs/UserPrefs.kt` 에서 `…PreferencesKey("…")` 로 선언된 이름(형):

고정 키 91개:

`account_lifetime_km`(double) · `accounted_day`(long) · `accounted_steps`(long) · `auth_session`(string) · `avatar_id`(int) · `avatar_rev`(int) · `baseline_boot`(int) · `baseline_day`(long) · `baseline_steps`(long) · `battery_hint_seen`(boolean) · `best_streak`(int) · `body_goal_weeks`(int) · `body_goal_weight_kg`(double) · `body_height_cm`(int) · `body_weight_kg`(double) · `bonus_draws_left`(int) · `course_recording`(boolean) · `course_seed_version`(int) · `crew_radius_v2`(int) · `crew_region`(string) · `crew_sort`(string) · `daily_goal`(int) · `daily_rewards`(string) · `demo_mode`(boolean) · `draw_grants_used`(int) · `economy_owner`(string) · `edition`(string) · `energy_cap_level`(int) · `energy_day`(long) · `energy_purchase_receipts`(et) · `energy_remaining`(double) · `exited_parties`(string) · `experience_ambience`(boolean) · `experience_haptics`(boolean) · `experience_reduced_motion`(boolean) · `experience_sounds`(boolean) · `experience_tap_sounds`(boolean) · `forge_pending`(string) · `forge_successes`(int) · `free_draws_left`(int) · `goal_attempts`(string) · `goal_rule_notice`(boolean) · `goal_rule`(int) · `goal_unsent`(string) · `guide_seen`(int) · `hot_featured_ids`(string) · `hot_post_ids`(string) · `hot_rotated_at`(long) · `language`(string) · `last_goal_met_day`(long) · `legacy_economy_imported`(string) · `lite_daily_goal`(int) · `login_method`(string) · `market_ledger_cursor`(long) · `news_fetched_at`(long) · `nickname_synced`(string) · `nickname`(string) · `notify_event_news`(boolean) · `notify_goal_reminder`(boolean) · `notify_party_invite`(boolean) · `notify_push`(boolean) · `party_share_location`(boolean) · `patch_notes_seen`(string) · `pending_course_runs`(string) · `pending_overspeed_stops`(string) · `pending_run_items`(string) · `review_first_day`(long) · `review_last_open_day`(long) · `review_open_days`(int) · `review_shown_day`(long) · `run_activity_request_history`(string) · `run_ban_until`(long) · `run_energy_receipts`(et) · `run_experience`(string) · `run_location_chosen`(boolean) · `run_mode`(string) · `run_notification_chosen`(boolean) · `run_permission_primer_seen`(boolean) · `runner_address`(string) · `runner_uid`(string) · `s2_setup_seen`(boolean) · `selected_course`(long) · `server_energy_max`(double) · `shoe_nicknames`(string) · `sign_in_again`(boolean) · `sneaker_level`(int) · `story_region`(string) · `streak`(int) · `theme_mode`(string) · `top_speed_kmh`(double) · `weather_background`(boolean)

계정마다 붙는 키 8종류:

`daily_rewards_seen:$owner`(long) · `runner_seen:$owner`(string) · `story_draft:$owner`(string) · `story_hidden:$owner`(string) · `story_recent:$owner`(string) · `crew_draft:$owner:$key`(string) · `chat_notice_draft:$owner:$key`(string) · `achievement_best:$owner`(string)

