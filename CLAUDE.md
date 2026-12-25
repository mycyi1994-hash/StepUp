# StepUp — 작업 메모

## 최신 — 서버 배포는 새 마이그레이션만 (2026-12-25)

0150 을 SQL 창으로 고친 직후 강화가 다시 막혔다(고객 "금방 또 안 되네요") — PR 을 합치자 자동 배포가 setup.sql 전체를 한 트랜잭션으로 다시 올리며
12-25 0시 06분 ~ 28분 표를 잠갔다(교착 세 번 · 넷째에 들어감). 이제 `deploy-sql.yml` 은 `scripts/deploy-migrations.sh` 로 **운영 DB 에 없는 마이그레이션만**
파일 하나 = 트랜잭션 하나로 올린다(잠금 3초 · 잠금 · 연결 문제면 20초 뒤 다시 · SQL 오류면 멈춤). 올린 것은 `economy.schema_migrations`(이름 · 내용 sha256 — 처음 돌 때 0150 까지 올린 것으로 적는다).
- **올린 파일은 고치지 않는다** — 고치면 운영에 다시 올리지 않고 배포가 빨갛게 알린다. 고칠 것은 새 번호로("N 이 마지막 정의다 — 다시 고칠 때 N 을 복사한다" 그대로).
- 전체를 다시 올려야 할 때만 Actions › Deploy server schema › Run workflow 에서 `full`(새벽에). setup.sql 은 새 DB 설치 · 검사용으로 그대로 만든다.
- 검사 `scripts/test-deploy-migrations.sh`(로컬 Postgres · 가짜 마이그레이션 — CI 두 곳).

## 최신 — 강화 화면이 신발 많은 사람에게 열리지 않던 것 (2026-12-24, 서버 0150)

사용자 문의 "신발 강화를 누르면 「강화 정보를 불러오지 못했어요」 · 며칠째". `forge_xp_materials` 의 아까운 재료 표시(TOP_LEVEL · TOP_EFFICIENCY)가 재료마다 가진 신발 전체를
다시 훑어(shoe_effective 3N² 번) 신발 150켤레 2초 · 600켤레 28초 — 요청 시간 한도를 넘겼다. 0150 은 같은 값을 한 번에 센다(150켤레 0.19초 · 600켤레 0.77초, 응답은 글자까지 같다).
**`public.forge_xp_materials` 는 0150 이 마지막 정의다** — 다시 고칠 때 0150 을 복사한다. 앱은 그대로.

## 최신 — iOS 주소 확인은 보상 없음 · 대신 iOS 접속 선물 (2026-12-15, 서버 0148)

App Store 심사(2.5.19 · 3.1.1) — 사용자 "10회 보상 빼고". iOS 지갑 주소 확인(0145 · `/link-address`)은 서명으로 공개 주소만 잇고 **아무것도 주지 않는다**
(`attester_ios_profile_link` 의 새 줄 `gift_left` 0 · `ios_draw_status` 의 `gift_on_link` 늘 0). 0145 ~ 0148 사이에 받은 iOS 선물은 그대로 쓰인다. 웹 페이지 · 약관 · 개인정보의 선물 글도 뺐다.
대신 사용자 "보상을 접속하면 다 주는 거로" · "iOS 접속만" · "같은 계정이 어느 쪽이든 한쪽에서 받았다면 주면 안 된다" · Android 연결 선물 그대로:
- `ios_access_gift()` — iOS 머리글(`x-stepup-platform: ios`)일 때만, 받은 적 없는 계정에 GIFT 10(설정 `ios_access_gift_draws`, 0 이면 끔). iOS 앱 33.4 가 탭이 뜬 뒤 부른다.
- 계정마다 선물 10회는 한 번 — `economy.welcome_gift_given`(접속 선물이든 웹 · Android 지갑 첫 연결 선물이든 먼저 받은 쪽). 올릴 때 한 번(표시 `welcome_gift_seed_0148`) 그 전에
  주소를 연결한 계정(`wallet_history` · `ios_address_history`)은 받은 것으로. `attester_wallet_link` 의 첫 연결 선물은 이 표에 없는 계정만(돌려주는 첫 지갑 값 · 가스는 그대로),
  `draw_status` 의 `gift_on_link` 는 받은 계정이면 0(Android 의 "연결하면 10회" 줄이 사라진다).
- **`attester_ios_profile_link` · `ios_draw_status` · `attester_wallet_link` · `draw_status` 는 0148 이 마지막 정의다** — 다시 고칠 때 0148 을 복사한다.

## 최신 — 긴급 퀘스트: 하루 한 번 저녁 · 3km · 프리미엄 상자 (2026-12-14, 서버 0146)

[docs/urgent-quest-2026-12-14.md](docs/urgent-quest-2026-12-14.md) — 시안(긴급 퀘스트 수정본) + 사용자 규칙: 하루 한 번 19 ~ 22시 무작위로 열림 · 번개러닝 탭 맨 위 · 모집 15 ~ 30분 ·
참여한 사람은 마감 분 00초에 저절로 출발 · 출발 뒤 1시간 안에 3km(걸어도 됨) · 체력(에너지 · 내구도) · SUP 를 쓰지도 주지도 않음 · 러너 경험치 2배 · 완주하면 프리미엄 상자(`QUEST_BOX` — 아이템 + 러너 경험치).
- 켜기 `urgent_quest_rule` OFF(기본) · TEST(시험 계정 + 테스트 APK — 앱이 `BuildConfig.TEST_TOOLS` 면 판 이름 끝에 `-test` 를 붙여 알린다, `ServiceLocator.reportedVersionName`) · ON(스토어 번호 34 이상).
- **`public.record_session` 은 0147 이 마지막 정의다**(0131 껍데기 + `economy.urgent_quest_settle` — 0146 에서 넣고 0147 에서 고침 — 출발 창 안 혼자 러닝이면 에너지 · 내구도 · SUP 되돌림 · `energy_pool 'QUEST'`). 다시 고칠 때 0147 을 복사한다.
- 서버에 cron 이 없다 — 여는 · 출발 푸시는 `economy.urgent_quest_tick`(앱이 물을 때 · 운영자 "지금 열기" · `.github/workflows/urgent-quest-tick.yml` + 비밀 `STATS_KEY`).
- 앱: 카드 `ui/screens/community/UrgentQuestUi.kt` · 출발 · 달리는 중 · 결과 `ui/screens/walk/UrgentQuestRun.kt`(`UrgentQuestStartHost` 는 앱 맨 위) · 출발 알람 `service/UrgentQuestAlert.kt` ·
  값 `data/repo/UrgentQuestStore.kt`(참여한 퀘스트 창을 폰에 — 결과 화면이 서버 답 전에도 안다). 운영자 페이지 "긴급 퀘스트" 탭. 서버 검사 `supabase/tests/urgent_quest_test.sql`.
- 폰 시험 뒤(서버 0147): 참여한 퀘스트가 끝나기 전엔 대기실 · 번개 참가를 서버가 막고(트리거 · 끄기 `urgent_quest_guard` false), 그 반대면 퀘스트 참여를 거절 — **`public.urgent_quest_join` 은 0147 이 마지막 정의다**.
  로그아웃하면 출발 전 참여를 취소 · 참여하면 아래 "참여했어요" 줄 · 출발 뒤 참여자 카드는 "퀘스트 진행 중" + "지금 출발하기"(문서 맨 아래).
- 같은 날 전수 점검(0147 에 함께): **`economy.urgent_quest_settle` · `public.record_session` · `economy.urgent_quest_tick` · `public.ops_urgent_quest_fire` 도 0147 이 마지막 정의다**
  (정산은 한 번 · 완주는 실제 시간 · 푸시 대상은 앱이 알린 판 · 겹치는 "지금 열기" 거절). `public.record_session` 을 다시 고칠 때는 0147 을 복사한다. 앱은 켠 퀘스트 러닝을 기억하고(`markRan`) 출발을 놓치면 "출발 시간을 놓쳤어요".

## 최신 — 이야기 범위 메뉴 · 업적 2판 · 이번 주 챌린지 (2026-12-11, 서버 0144)

시안 두 묶음(이야기 범위 · 긴급 퀘스트 / 챌린지 · 업적 D안 「리스트형」) → 사용자 "긴급 퀘스트 빼고 다 반영 · slop 티 나는 것 싹 지워". 긴급 퀘스트는 하지 않았다.
- 이야기: 범위에 **전체**(`StoryRange.ALL` — 기본값, 메뉴 `MENU` 전체 · 3km · 1km · 500m) · 머리 왼쪽 "전체 ▾" 펼침 메뉴(`StoryRangeMenu` — 기준 줄 · 범위 · 기준 동네 바꾸기 · 지도로 보기)
  · 오른쪽 최신 / 인기(`StorySort` — 인기는 받은 글 안에서 좋아요 → 댓글 → 최신, 서버 정렬 없음). 범위 시트 · 지도 원 버튼은 뺐다.
- 업적 2판(`ui/screens/profile/AchievementsV2.kt`): 육각 메달(등급 색 · 단계 숫자) · 전체 N / 100 · 가장 가까운 다음 업적 한 칸 · 카테고리 줄 → 단계 화면(딴 날 · 다음 단계 진행).
  딴 날은 이 폰에 계정마다(`UserPrefs` `achievement_dates:` — 이 판 전에 딴 것은 날짜 없음), 새 업적 시트(`AchievementNewHost` — 러닝 중 · 러너 레벨 알림 중엔 안 띄움), 내 정보 업적 칸에 최근 메달 셋.
- 챌린지(서버 0144 `challenge_week` · `challenge_join` · `challenge_claim` · `challenge_history`, 끄기 `challenge_rule` "OFF"): 매주 넷(`economy.challenge_defs` — 배포 없이 값),
  **혼자 러닝만**(무효 · 크루 · 번개 · 크루 체력 빼고), 참여 전 이번 주 기록 포함, 달성하면 일반 상자 하나(`box_grant 'CHALLENGE:<주>:<코드>'`) + 배지(받은 줄). 진행은 서버가 셈하고
  앱은 달리는 중 · 끝 미리보기만(`domain/Challenges.kt` `ChallengePreview`). 앱: 러닝 시작의 혼자 러닝 카드 아래 줄(`ChallengeStartLine`) · `Routes.CHALLENGES`(`ui/screens/challenge/`) ·
  달리는 중 신발 칸 아래 한 줄 · 마칠 때 "저장하면 달성". 값은 `data/repo/ChallengeStore`(동기화 때 다시 읽음). 서버 검사 `supabase/tests/challenge_test.sql`.
  예전 러닝 챌린지 카드(10분 · 1km — `RunMenuLocks.CHALLENGE`)와는 다른 것이다.
- 2026-12-15 챌린지 수정본(12장, 사용자 "챌린지 수정본 넣기" — 앱만): 설명 글을 걷어냈다. 러닝 시작 · 달리는 중 줄은 배지 · 이름 · 진행 · 막대만, 상세는 머리글 없이 이름부터 ·
  "이번 주 기록"(오늘 0 km · 시각은 "저녁 8:40" `ch_tod_*`), 연속은 목표 일수만큼 칸(`Challenge.streakWindow`), 달성 · 저장 칸은 "한 주 10 km 달성"(`ch_reach_title`),
  지난 챌린지는 이름만(못 채운 주는 "8.4 / 10 km"), 규칙은 짧은 다섯 줄. 아래 탭 줄은 그대로 안쪽 화면(시안과 다름).

## 최신 — 로그인 멈춤: DB 메모리 부족 · 체인 기록 워커 세션 7만 7천 개 (2026-12-11)

12-11 17:57 ~ 18:00(KST) 로그인 · 데이터 요청이 답하지 않았다 — Supabase 가 Disk IO Budget 소진 메일을 보냈고 컴퓨트 NANO(0.5GB)에 메모리 약속 1.42GB(스왑).
더 키운 것: 체인 기록 워커(`attester`)가 1 · 2분마다 비밀번호로 새로 로그인하고 닫지 않아 그 계정 세션이 77,257개(`auth.sessions` · `refresh_tokens` · `mfa_amr_claims` 67MB).
이제 정기 작업이 끝나면 세션을 닫는다(`attesterLogout` — `/auth/v1/logout?scope=local`). 컴퓨트 올리기 · 쌓인 세션 지우기는 사용자가 대시보드 · SQL 창에서.

## 최신 — 배경 움직임: 홈 카드 · 번개 카드 · 스댕이 배너 · 뽑기 무대 (2026-12-11, 앱만)

사용자 "배경들이 애니메이션이 없어 밋밋하다" → 시안 캔버스(artifact "StepUp 배경 애니메이션 시안")에서 고른 안. 부품은 `ui/components/AmbientFx.kt`
(`ambientOn` = 모션 줄이기 · 앱이 뒤면 끔 · `ambientClock` · `ambientBreath` · `ambientSweep`) — 무한 반복은 `rememberInfiniteTransition` 으로만, 글 · 버튼은 움직이지 않는다.
- 홈 맨 위 카드(`HomeLevelCard`, 시안 1-D): 세 막대 안 빗금이 흐르고 카드 테두리가 보라빛으로 숨 쉰다.
- 번개러닝 파란 카드(`FlashHeroCard`, 2-B + C): 바탕이 파랑 ↔ 보라 · 빛방울이 떠오름 · 들어가기 버튼 아래 점선 길을 참가자 색 동그라미(넷까지)가 달린다(`together-flash-lane`).
- 스댕이 배너 · 준비 중 팝업(`PupSoon.kt`, 3): 구름 흐름 + 빛 훑기, 팝업은 잠든 스댕이 위 Z.
- 뽑기 무대 상자(`StageBox`, 4): 뒤 빛줄기가 돌고 3초마다 덜컹하며 뚜껑 틈 빛(`stageJolt` · `stageLeak`). 흐린 상자는 가만히.

## 최신 — 뽑기 탭에서 바로 지갑 주소 연결 · 연결 완료 화면 다시 (2026-12-10, 앱만)

사용자 "지갑 연결이 안 되어 있으면 바로 신발 › 뽑기 탭에서" · "플레이 판도 똑같이" · "연결 끝난 뒤 알림창이 너무 허접". iOS 와 같다(`claude/ios-app` 쪽).
- 스토어 판(WEB3 false · `WALLET_LINK` true)의 상급 칸: 기회 0 · 연결한 적 없음(`gift_on_link` > 0)이면 버튼이 "지갑 주소 연결하고 N회 받기"(`DrawCardAction.LinkGift` → 지갑 고르기 창).
  연결한 적 있으면 예전처럼 "기회 받는 방법". 블록체인 판은 그대로(`Connect` → 혜택 시트). `dv2_action_connect` 글은 "지갑 주소"로.
- 연결 완료(`WalletLinkedDone` — `WalletConnectSheet` 의 Linked): 지갑 로고 위 체크 · "지갑 주소를 연결했어요" · 지갑 | 주소 카드 · 받은 선물 카드(보라 점무늬 —
  서버의 선물 칸 수 `linkGiftCount` 가 연결 전보다 늘어난 만큼만) · 선물이 있으면 "상급 뽑기 하러 가기"(`DrawTabFocus.premium` → 신발 › 뽑기 › 상급) · 확인. 글 `wc_done_*`.
- 뽑기 화면이 연결 확인 시트(08 `WalletLinkedSheet`)를 한 번 더 띄우던 것은 뺐다(`watchWalletLink` 를 부르지 않는다 — 완료는 고르기 창이 보인다).

## 최신 — 테스터 피드백: 홈 보상 줄 · 큰 버튼 · 러닝 기록 카드 · 업적은 계정 러닝으로 (2026-12-09)

테스터 둘(별이반짝짝 · GOMc). 앱만 — 서버는 그대로.
- 홈 맨 위 카드: 모양은 그대로(사용자 "지금 기본에 오늘 걸음이 눌러지는 걸 알 정도면") — 레벨 줄 · 두 칸 끝에 파란 ›(누를 수 있다는 표시 — 칸은 오늘의 활동 시트, 레벨은 레벨 시트) · 빈 막대를 진하게(9dp). 아래 보상 줄(`RewardsLink`)은 넣었다가 뺐다.
- 큰 주 버튼 `PrimaryButton(large = true)`(높이 66 · 글자 20): 러닝 시작 · 이 신발로 출발 · 수리 · 출발 확인. 혼자 러닝 줄은 76. 달리는 중 일시정지 · 정지는 반반 · 72(정지는 "종료" 글자, 1초 길게 그대로).
- 달리는 중 기록 카드(`RunV3.kt StatCard`): 시간은 윗줄 혼자, 거리 · 페이스는 아랫줄 반반 — 시간이 길면 거리 칸을 덮던 것.
- **업적의 누적 걸음 · 거리는 그 계정의 러닝**(`WalkSessionDao.observeRunStepsFor` · `observeRunTotalsFor`, 무효 빼고) — 예전엔 이 폰의 하루 걸음 전체라 새 계정에도 열렸다. 이미 연 업적은 그대로(최고값).
- 같은 날 셋째(보드 8 A안 · 사용자 "설명 문구 다 지워"): 오늘의 활동 시트는 큰 걸음 / 목표 · 상자 눈금 막대(누르면 말풍선 `RewardTrackA`) · 이번 주 · 연속 두 줄 · 목표 바꾸기만,
  제목 옆 ⓘ = 보상 받는 법(`RewardRulesSheet` — 걸음 | 보상 줄만), 적립 시간 칸 › = 적립 시간 창(`EarnTimeSheet`). 막대 밑 · 시트 안에 설명 문장을 두지 않는다. 글 `home_rewards_sheet.xml`.
- 같은 날 넷째: 모든 번개러닝 목록도 비면 스댕이 카드(`FlashEmptyCard`). 번개 "긴급 퀘스트"는 인터페이스를 받은 뒤(사용자). 이야기 범위 시트 시안(보드 10 — 전체 · 2 × 2 칸)은 넣었다가 뺐다(사용자).
- 같은 날 다섯째(사용자 "SUP 위치 하나로 딱 고정"): 머리의 SUP 알약은 폭 고정(148 — 긴 잔액은 글자만 12) · 종이 없는 신발 탭도 종 자리를 비워 두어 탭마다 같은 자리(`MainHeader` · `SupPill`). 업적 시안 다섯은 캔버스 보드 11(고르는 중).
- 같은 날 둘째(사용자): **오늘의 활동 시트 다시**(`HomeScreen.kt` `TodayRewards` — 큰 걸음 · 막대 · 다음 보상 한 줄 → 묶음 카드 셋 "오늘" · "이번 주" · 목표 바꾸기,
  카드 안은 이름 | 값 줄 `SheetRow`, 지난 7일 · 소식 · 에너지는 "더 보기"로 접음) · **번개 대기실 "나가기"**(머리 글자 알약 → 묻고 방에서 나오며 참여도 취소
  `CommunityRepository.leaveFlashLater`, 내가 연 번개는 글이 남음) · **번개는 거리를 고르기 전 준비 못 함** · 준비 마감 막대(`ReadyDeadlineBar`)는 지웠다(준비 전후로 버튼이 오르내렸다).
  홈 러너 레벨 줄은 서버 `runner_level_rule` 이 켜져야 보인다(운영-배포후-할일 4단계 — 사용자 몫).
- 12-10(사용자 "iOS 에서 고친 것 안드로이드에도 · 둘이 다를 순 없다"): iOS 심사 고침(PR #243 `ios/tools/strings_ios.json`)의 문구 21개를 안드로이드 4개 언어에 그대로 —
  "지갑" 화면 이름은 "SUP 내역" · WEB3 지갑은 "지갑 주소" · 민팅 → 신발 등록 · 체인 기록 → 앱 밖에 보관 중 · 초대 코드 글에서 "베타" 뺌(공유 글의 줄바꿈 · "구글로"는 안드로이드 그대로).
  지갑 주소 첫 연결 선물(서버 `gift_on_link` — 0137 선물 상급 뽑기)은 **스토어 판에도**: SUP 내역 지갑 줄 · 연결된 계정 카드 · 지갑 고르기 창 · 뽑기 기회 받는 방법(상급 칸이 보일 때).
  1.23.1 소식은 iOS 의 한 줄(`pn_1231_today`)을 맨 위에 더하고 새 아이콘 줄은 남겼다. 이 문구를 다시 바꿀 때는 iOS 덮어쓰기와 함께.
  같은 날: **상급 뽑기 칸은 모든 판에서 늘 보인다**(`premiumPanelShown` = true — iOS 33 과 같게, 지갑 연결로 칸이 생기는 것처럼 보이지 않게) · 상급 기회 0 이면 무대 버튼은 "기회 받는 방법"(`DrawCardAction.Spent` → 상급 쪽 규칙 시트) · 아이템 탭 상급 상자 칸도.
- 남은 결정: 함께 뛰기 방이 진행자가 떠난 뒤에도 남는 것(정한 시각이 있는 대기실은 `party_stale` 이 시각 + 30분까지 둔다 · 뒤로 가기는 `stepAway` 로 방에 남음) · 공식 커뮤니티 채널.

## 최신 — 스댕이 키우기 0140 확장판: 미션 · 사료/공 · 7단계 · 졸업 선물 · 꾸미기 · 테마 · 성격 (2026-12-07 ~ 08, 서버 0140 ~ 0143)

대표가 납품받은 상세기획 최종본(12-04, 기획서 31장 · 화면 230상태 · 로티 · 소리 65 · 그림)을 사용자 "홈화면 건드리지 말고 나머지 적용"으로 넣었다. **기획서 원문 · 화면 PNG · 시연 영상은 저장소에 넣지 않는다**(운영 수치 — 납품 묶음은 사용자 Drive).
범위는 기획서 28장 1-a · 1-b · 1-b+(친구 방 구경). 2차 · 3차(같이 놀기 · 하트 · 푸시 · LITE · 옷/발/등 · 신발장 …)는 안 했다. 29장 결정은 모두 추천안.
- 서버: `pup_economy_rule` OFF(= 0129 그대로) · TEST(`economy.test_accounts`) · ON. 그 밖 스위치도 꺼진 채. 응답 모양은 `docs/pup-economy-contract-2026-12.md`.
  예전 앱(`pup_new_app_version` 33 미만)의 `pup_feed` 는 경제 사용자면 출석 · 목표 키를 함께 쓰고 상한 안에서만 · 시즌을 넘기지 않는다(점검 고침). 운영자 페이지 "경제"에 새 설정 다섯.
- 앱: `PupFeature.OPEN` false 그대로(스토어 판은 "준비 중"). 테스트 판은 서버가 economy 를 주면 새 화면(`PupHost` → `PupRoomScreen`), 0140 이 없거나 꺼지면 예전 `PupScreen`. 홈(`ui/screens/home/` · `PupBanner`)은 그대로.
  데이터 `domain/PupEconomy.kt` · `PupLook.kt` · `PupMore.kt`, 화면 `ui/screens/pup/`(방 · 미션 · 단계 · 꾸미기 · 성격 · 테마 · 도장 · 도전 · 앨범 · 친구 방), 로티 · 그림 `ui/screens/pup/anim/`(`PupLottie` · `PupAssetStore`),
  소리 · 진동 `ui/screens/pup/sound/`(기획서 31.19 코드 그대로 + `PupFxEngine`, 화면은 `PupFx` 이름만 — `PupFxBinding`). 방 배경음은 `PupBgm` 하나(`AmbientScene` 을 켜지 않는다).
- 그림: APK 에는 1 · 2단계 · 효과 · 소리 · 방 소품(`assets/pup14/` — 납품 05_개발전달 상대 경로, 로티 그림은 webp 하나로 합침). 3 ~ 7단계 · 성격 · 테마는 내려받기 묶음(원본 `design/pup14/`,
  `tools/pup_assets.py`, 올리기 `.github/workflows/pup-assets.yml` → Supabase Storage `pup-assets` — **아직 한 번도 올리지 않았다**). 검사 `tools/check_pup_assets.py`.
- **2차 보강(2026-12-08, 서버 0143)**: 보충 납품 그림(내 색 · 방 색 · 처음 시작 바구니 · 정지 그림 · 성격 타일 · 메뉴 아이콘 · 말풍선 4개 언어 — 넣기 `tools/pup_assets.py supplement --dir`, `import` 를 다시 돌리면 그 뒤에 함께) ·
  같이 산책 연출 · 밤(달 · 바구니) · 50% 장면(`half` · `pup_half_seen`) · 자라는 길 빈 곳 · 친구 소품 카드 · 내 방에 놓아 보기(`PupFriendProp.kt`) · 방 사진(`pup_photos` — 상태로 방을 다시 그림) ·
  선물 잠금 줄(`gift_options[].locked_until`) · 주간 보상 서버 값(`week.rewards`). **`economy.pup_out` · `public.pup_me` 는 0143 이 마지막 정의다** — 다시 고칠 때 0143 을 복사한다. 「동그란 안경」은 「뿔테 안경」(앱 글만).
- 기기 알림 `push/PupReminderWorker.kt`(기본 꺼짐, 설정 › 알림, 이름 없음). 소리 다섯 개(`bgm_lv*` · `bgm_room_common` · `sfx_pup_tap`)는 출시판으로 바뀌어 예전 0129 방 배경음도 새 곡.

## 최신 — Apple 로 로그인 들이기 (2026-12-02, 서버 0138) · iOS 앱은 `claude/ios-app` 브랜치(PR #234)

사용자 "애플로그인허용" — App Store 는 구글 로그인을 주면 Apple 로그인도 요구한다(4.8). 0126 의 문지기 · 가입 훅 · 0127 의 이름 트리거가 구글만 들이던 것을
**구글 · Apple**(`economy.login_providers()` — 스위치 `apple_login` "ON" / "OFF")로. 이메일 · 익명 · 전화는 그대로 시험 계정 · 워커 계정만.
**`public.access_gate` · `hook_before_user_created` · `handle_new_user` 는 0138 이 마지막 정의다**(0126 · 0127 본문 + Apple) — 다시 고칠 때 0138 을 복사한다.
**0139(iOS 서버 몫)**: 앱은 머리글 `x-stepup-platform: ios` — 강제 업데이트 판은 플랫폼마다(`app_min_version_code_ios`), iOS 는 새 앱 기능 판(`economy.request_app_version`)을
늘 999 로 본다, 푸시는 `push_register(토큰, 언어, 'ios')`(FCM 토큰 — push-send 에 apns 묶음). **`public.access_gate` 는 0139 가 마지막 정의다.**
대시보드에서 Apple 공급자를 켜는 손일 · Apple 토큰 취소(계정 삭제)는 docs/운영-배포후-할일.md. iOS 앱 이식은 main 과 따로 `claude/ios-app`(docs/ios/).

## 최신 — 지갑 보상은 선물 상급 뽑기(GIFT) · 첫 뽑기 에픽 확정 없앰 (2026-12-02, 서버 0137)

운영에서 본 것: 지갑 첫 연결 선물(BONUS 10)과 연결 뒤 1km 러닝 선물(RUN)은 스토어 판(`WEB3` false — 상급 뽑기는 GIFT 만 센다)에서 보이지도 쓰이지도 않았다.
사용자 결정 "지갑 보상은 GIFT 로 · 에픽 확정을 없애 전부".
- `attester_wallet_link` · `economy.premium_run_credit` 은 **GIFT 에 더한다**(첫 연결 · 거리 · 하루 상한 · 연결 뒤 러닝 규칙은 그대로). `premium_draw` · `bonus_draw_request` 는 Genesis 를 쓰지 않는다
  (늘 상급 표, 모양 그대로 — 예전 앱이 부른다). `bonus_draw_request` 도 GIFT 먼저(신발 체인이 꺼져 있으면 예전처럼 막힘). 되돌리는 스위치는 없다.
- 배포 때 한 번(표시 `wallet_draws_gift_0137` — `economy.wallet_draws_gift_0137()`): 안 쓴 BONUS · RUN 을 GIFT 로 옮기고 Genesis 는 쓴 것으로 → `draw_status` 의 gift · run · genesis 는 0,
  모두 `draw_status_v2` 의 reward_left. 앱 웹3 판은 예전 줄을 남아 있을 때만 보이고, 연결 선물 알림은 `DrawStatus.linkGiftCount`, 러닝 알림은 `runToday` 로 센다.
- 0066 의 초기화 함수(BONUS 10 · Genesis 1)는 표시로 한 번만 돌았다 — 다시 부르지 않는다. 서버 검사 "지갑 보상은 선물 상급 뽑기(0137)".

## 최신 — 함께 달리기 보너스 2판: 번개 2 ~ 8% · 크루 랜선 / 만나서 표 · 크루 레벨 · 번개 3분 뒤 출발 (2026-12-02, 서버 0136)

[docs/together-bonus-v2-2026-12-02.md](docs/together-bonus-v2-2026-12-02.md) — 사용자 결정 표 · 경제 어림(랜선 · 번개는 크게 줄고 만나서 작은 무리만 조금 는다).
- 번개 인원 = 함께 달린 사람 수(나 포함) %: 2 · 3 · 4 · 5 · 6명 이상 8(`economy.party_multiplier` → `flash_headcount_bonus`). 크루 인원은 표 둘
  (`crew_headcount_bonus_v2(n, 만나서)` — 랜선 2 ~ 30% · 만나서 6 ~ 80%), 예전 이름 `crew_headcount_bonus` 는 랜선 표. 함께 달린 사람 · 차이만 더함(0120)은 그대로.
- **만나서 표는 곁에 있던 사람만**: 만나서 방에서 출발 무렵 · 2분 뒤 서로 500m 안(`party_near` — 달리는 중 `party_ping`, `economy.crew_near_group`)이던 함께 달린 크루원이
  둘 이상이면 그 인원의 만나서 표, 아니면 랜선 표(큰 쪽). 레벨 SUP 보너스(Lv2 ~ 14 +1% · Lv15 15 ~ Lv20 25)는 랜선이면 30%(`crew_level_remote_share`) —
  크루 러닝 줄에 넣을 때 트리거(`crew_runs_level_v2`)가 30% 로 줄이고(`level_paid` · `level_full`), 곁 판정이 되면 `together_settle` 이 나머지를 더한다(`level_top`).
  공용 체력 보너스는 레벨 × 1%.
- **`together_settle` · `party_auto_tick` 은 0136 이 마지막 정의다**(0122 · 0132 본문 + 위) — 다시 고칠 때 0136 을 복사한다. 표 함수는 설정을 읽어 stable.
- 번개 대기실(저절로 출발하는 방): 연 지 3분(`flash_early_start_sec` 180)이 지나고 남은 사람이 모두 준비했으면 출발 시각 전에 바로 출발(혼자도) — 혼자 달린 번개는 보너스 없음.
  크루 방은 그대로(출발 시각 · 준비 2명). 앱은 3분 전에 한 줄(`FlashLobbyV3` `FlashEarlyLine`).
- 되돌리기 `together_bonus_rule` 'OLD'(표 · 레벨 · 30% 모두 예전) · 3분만 끄기 `flash_early_start_sec` 0. 서버 검사 맨 위와 `tools/together_sim/helpers.sql` 은 예전 값으로 돌고
  "함께 달리기 보너스 2판(0136)" 절이 켠다. 앱 `CrewRunMath` · `RewardEconomy.PARTY_BONUS_*` 는 `check-economy-twin.py` 가 0136 과 맞대어 본다. 글 `together_bonus_v2.xml`.

## 최신 — StepUp LITE 1차: 따로 계정 · 포인트 · 신발 레벨 · 혼자 러닝 · 라이트 번개 (2026-12-01, 서버 0135 · 폰 DB 24)

[docs/redesign/lite-2026-12-01/README.md](docs/redesign/lite-2026-12-01/README.md) — 시안 22장 · 정한 것 · 포인트 셈 · 남은 결정. 사용자 "그것들은 막아놓고 일단 만들어놔".
- **테스트 판(debug · qa)에서만 보인다**(`LiteFeature.AVAILABLE = BuildConfig.TEST_TOOLS`). 판은 `UserPrefs` 의 `edition`(기본 PRO, 폰 하나에 하나) —
  LITE 면 `StepUpRoot` 가 `ui/lite/LiteRoot`(아래 탭 러닝 · 내 정보)를 그린다. 바꾸기는 PRO 내 정보 줄 · 라이트 내 정보 카드 · 라이트 시작 화면 링크(러닝 중엔 막음).
- **잠근 것**: 포인트 쓰기(16) · 신발 사기(18) · 광고 없애기(22) — 흐리게 · 자물쇠 · "준비 중", 가격 없음, 결제 라이브러리 없음. 광고 칸은 테스트 판에 자리표시만(SDK 없음).
- 서버 0135: `lite_accounts` · `lite_shoes` · `lite_runs` · `economy.lite_points`, 함수 `lite_join` · `lite_me` · `lite_record_run` · `lite_runs` · `lite_run` ·
  `lite_flash_open` · `lite_flash_list`. 셈은 설정(`lite_steps_per_point` 30 · `lite_cap_lv1` 60 · `lite_cap_lv20` 160 · `lite_steps_per_level` 20000 · `lite_max_level` 20 —
  하루 최대는 신은 신발 레벨, 앱은 셈하지 않는다), 끄기 `lite_enabled` false. `posts.edition`(PRO / LITE) — **PRO 글 목록 · 피드 · 댓글은 LITE 글을 보지 않는다**
  (`posts_select_visible` · `can_see_post`), 라이트 번개 참가는 라이트 계정만(`join_flash`). 라이트 번개 방도 저절로 출발(`parties.auto_start`).
- 앱 러닝: `walk_sessions.edition` · `flashPostId`(폰 DB 판 24) — **PRO 쪽 질의는 모두 `edition = 'PRO'`**(`WalkSessionDao` 의 `PRO_RUNS`, 검사가 소스를 읽어 지킨다),
  라이트 줄은 `LiteRunDao` 로만. 올리기 일꾼은 라이트 줄을 `lite_record_run` 으로 따로 — record_session · 체인 · 크루 · 아이템 · 목표 · 러너 레벨 · 신발 닳음 ·
  과속 신고 없음. 체크포인트 판 6(판 · 번개 글 id). 새 PRO 질의 · 러닝 부수 효과를 더할 때는 라이트 줄을 빼는지 본다.
- **점검 고침(같은 날)**: 라이트 번개 방은 체인 기록(PARTY_START · FLASH_RUN)을 남기지 않고 `economy.party_for` 가 프로 러닝을 그 방에 묶지 않는다(0135 에서 다시 정의) ·
  라이트 설정의 삭제는 **라이트 계정만**(`lite_account_delete` — 프로 계정 · 로그인 그대로, 이 폰의 라이트 러닝 줄도 지움) · 프로 경제 동기화 · 하루 걸음 올리기 · 걸음 상자는
  프로 판에서만(`EditionGate` — 프로로 바꾸면 그때 한 번) · 판 바꾸기는 대기실이면 먼저 나오고 함께 뛰기 출발 뒤 · 러닝 중엔 막음(`LiteSwitch.blocked`, 창은 계속 봄) ·
  앞 판의 알림 대상은 바꿀 때 지움, 라이트 셸은 번개 알림을 라이트 번개 목록으로 · 프로 화면은 라이트 러닝 · 결과를 그리지 않음(`WalkSessionState.proView`, 되살리기는 저장만) ·
  라이트 목표는 이 폰에만(`UserPrefs.liteDailyGoal`) · 서버 까닭 글은 아는 것만 앱 글로(`domain/lite/LiteReasons.kt` — 0135 의 글을 바꾸면 함께, `LiteAuditFixTest` 가 맞대어 본다).
- 남은 결정(README): 산 신발 값 · 하루 최대 · 유료 모델(신발 / 프리미엄 구독) · 포인트로 바꾸는 것 · 받기 버튼 · 두 계정을 한 구글 로그인 아래 둘지.

## 최신 — 디자인 대격변: 함께 뛰기 · 메인 · 러닝 시작 · 아이템 · 신발 탭 (2026-12-01, PR #228 — main 에 합침 · 판 1.23.0(32))

- 함께 뛰기 · 메인 · 러닝 시작 · 내 기록 · 크루 순위 · 혼자 러닝 출발 · 아이템 탭은 앱에 들어갔다(아래 시안 문서의 "2차로 정한 것"). 서버 0132 ~ 0134 는 main 에 합칠 때 배포됐다. 합치기 전 전 흐름 점검(네 갈래)에서 나온 것을 고쳤다(PR #228 본문).
- **혼자 러닝 출발**: 출발 전 시트(`walk/SoloStartV3.kt`) → 가운데 출발 확인 창 → 3 · 2 · 1 · StepUP! · 지도 펼침. **기록은 확인 창의 "출발"을 누른 순간 시작**하고
  3 · 2 · 1 은 그 위 연출일 뿐(`FreeRunStartMotion.RECORD_AT = 0` · 챌린지 · 코스 · 다이어트도 같다). 아래 11-26 절의 "3·2·1 뺌"은 이것이 대신한다.
- **베타 초대 코드는 일주일에 하나**(서버 0134 — 굴러가는 7일에 1개 · 7일 기한 · 새 코드를 만들면 앞의 안 쓴 코드는 끝, 쌓아 둘 수 없다. 되돌리기 `access_code_rule` 'OLD' + 7일 한도 3 · 기한 14).
- **시험 계정은 능력치 5판**(서버 0133 — `economy.test_accounts` 에 든 계정은 채운 거래가 끝날 때 저절로 5판 · 신발 포인트 한 번 되돌림, 전체 스위치는 꺼진 채). 다른 계정은 예전처럼 `stat_v5_tester`.
- **대기실에서 남의 자리는 보이지 않는다**(사용자 결정 — 0132 `party_state` 는 남의 lat · lng 를 보내지 않는다. 오는 사람 거리 표시 없음).
- **신발 탭** 시안 19장([docs/redesign/shoes-2026-12-01/README.md](docs/redesign/shoes-2026-12-01/README.md)) · **내 정보 탭** 17장([docs/redesign/profile-2026-12-01/README.md](docs/redesign/profile-2026-12-01/README.md)) — 앱에 들어갔다.
  설정에서 뺀 것: 신체 정보(화면 · 길 지움, 저장된 값은 그대로) · 업적 · 알림함(내 정보 머리의 종). 모드(라이트 / 러너) 줄 · 첫 설정의 모드 단계는 2026-12-02 에 뺐다 — 첫 설정은 판 고르기 PRO / LITE(시안 7-3, `S2SetupScreens.kt` · LITE 잠금 `EditionChooser.LITE_OPEN`), 저장된 `runMode` 값은 그대로 두고 쓰지 않는다.
- **라이트 / 프로(설계 중, 사용자와 정하는 중)**: 지금까지 만든 것이 프로(NFT 신발 · SUP · 뽑기 · 아이템 · 지갑). 라이트는 블록체인 없이 인앱결제 · 광고만.
  정한 것: 앱 하나 · **라이트 계정과 프로 계정은 따로**(기록 · 포인트 · 신발이 섞이지 않음) · 바꾸기는 내 정보에서만(위쪽 토글 · 고르는 시트 없음) ·
  라이트 아래 탭은 러닝 · 내 정보 둘(함께 뛰기 · 신발 탭 없음) · 혼자 러닝 + 번개러닝만(번개는 라이트끼리) · SUP 대신 포인트(바꿔 먹는 것) ·
  라이트 신발은 인앱결제, 능력치가 있고 많이 뛰면 아주 천천히 자란다(강화 · 합성 · 포인트 나누기 없음) · 스댕이 키우기는 남김 · 메인은 스댕이 중심으로 아주 단순하게.
  남은 결정: 메인 안 고르기 · 포인트로 바꾸는 것 · 라이트 신발 능력치가 하는 일 · 두 계정을 한 구글 로그인 아래 둘지.

## 함께 뛰기 리디자인 시안 확정 (2026-12-01)

[docs/redesign/together-2026-12-01/README.md](docs/redesign/together-2026-12-01/README.md) — 시안 68장과 정한 것.
- 위 탭 **번개러닝 / 크루 / 커뮤니티**(크루 찾기는 크루 탭 안) · 채팅 없음. 번개러닝은 늘 랜선 · 대기실에서 각자 거리 · 3분 안에 준비 완료 · 바로 출발.
- 크루 달리기는 만나서 / 랜선 둘 — 랜선은 번개와 같은 대기실(보라), 만나서는 장소 · 코스 · 시각 · 정원(핀 둘레 빈자리). 출발 연출은 지금 앱 그대로.
- 크루 만들기 입력은 색 · 이름 · 소개 · 가입 방식 넷(지역 · 때 · 페이스는 기록에서). 달리는 중은 네 모드가 같은 틀(지도 → 기록 카드 → 스댕이 트랙).
- 넣는 차례: 1단계 앱만(서버 그대로) → 2단계 서버(번개 거리 · 3분 · 바로 출발 · 위치 공유 · 30분 알림 · 크루 색 · 가입 방식 · 인기순 · 이야기 보너스).

## 최신 — 화면 문구: 가운뎃점 없음 · 운 숨김 · 운동 뒤 화면 정리 (2026-12-01)

사용자 "ai slop 대사" · "· 이런거 들어가면 무조건 ai slop" · "운은 모르게 적용되는거임". 앱 전체 문구(4개 언어)와 코드에서 잇는 글을 고쳤다.
- **보이는 글에 "·"(일본어 「・」) · " — " · " | " 로 조각을 잇지 않는다.** 자연스러운 한 문장으로, 속성 나열은 `ui/components/TextJoin.kt` 의 `joinShown()`
  (한 · 영 ", " · 일 「、」 · 중 「，」), 문장 잇기는 `joinSentences(cj_sentence_sep)`, 이름 + 상태는 한 줄에 Text 둘. 새 글은 `code_join.xml` 의 `cj_*` 를 본다.
- 이미 보이는 것 되풀이 · 하지 않은 일 · 규칙 고지 · 서버 계산식 · 내부 수치(공용 체력 612.4 / 1240) · 빈 응원 · 이모지 · 관공서 말투("지급 제외") · 슬로건은 쓰지 않는다.
- **보상 운(`reward_luck`)은 화면 어디에도 보이지 않는다**(결과 · 크루 보상 · 기록 상세에서 뺐다 — 셈에는 그대로). 신발 능력치 "행운"(v5)은 기능 이름이라 둔다.
- 운동 뒤 화면: 크루 보상 시트는 이름 | 값 줄(내 신발 · 함께 달린 N명 · 크루 Lv) + 꼭 필요할 때 한 문장(`CrewRewardBreakdown`), 크루 머리는
  "토요일 아침 런, 4명 함께 출발" 한 줄, 보상 없는 이유는 카드와 시트가 같은 글(`voidReasonText`), 자유 러닝 결과는 넘치면 스크롤(아래가 잘리던 것).
- 화면 캡처: `app/src/test/java/com/stepup/android/shots/`(Robolectric, `-Pshots=1` 일 때만 — 평소 단위 검사에서 빠진다). 운동 뒤 화면 `AfterRunShotsTest` →
  `build/shots/*.png`. 오프라인이면 `-ProbolectricDir=<android-all-instrumented jar 폴더>`.
- 남은 결정: 로그인 첫 화면 "오늘도, 내 페이스로."(브랜드 문구로 두었다) · 크루 러닝 중 체력 게이지 숫자.

## 최신 — 채팅 사진은 내 러닝 기록 카드만 · 크루 대표 이미지는 기본 이미지만 (2026-12-01)

사용자 "채팅으로 야짤 보낼 수도 있잖아 · 사진으로는 우리 기록만" → "채팅 먼저 · 크루 이미지도 막아".
- 크루 채팅의 첨부 = **내 러닝 기록 보내기**(`community/chat/ChatRecordPicker.kt` — 최근 기록 30개 → `RunShareCard` 로 그린 기록 카드 → 예전 사진 확인 화면 26 그대로 보냄).
  갤러리 고르기 · 카메라 촬영은 지웠다(`ChatRoomScreen` 의 사진 고르기 · 카메라 · 권한 안내). 기기 검사는 `ChatRecordPickerForTest.rows` 로 기록을 넣는다.
- 크루 대표 이미지 = 이름이 들어간 기본 이미지만(`CrewImageMethodSheet` 의 "사진에서 고르기" · 사진 문제 창을 지웠다). 예전에 올린 사진은 "사진 지우기"로 지울 수 있다.
  (자르기 화면 `CrewCropPage` · 뷰모델의 사진 단계는 이제 들어갈 길이 없다 — 남아 있다.)
- **서버는 아직 아무 그림이나 받는다** — 예전 앱(스토어 1.17.1)은 갤러리 사진을 올릴 수 있다. 새 판이 스토어에 나간 뒤 서버에서도 받는 길을 좁힌다(사용자 결정).

## 최신 — 효과음 · 배경음 새로: 2026-11-26 배치표대로 (2026-12-01)

사용자 "배치표대로 앱에 다 넣어줘"(알집 EGG 묶음 — 앱 효과음 42 · 스댕이 효과음 19 · 방 배경음 4). 배치표 · 목록은 `design/sound-2026-11-26/`(placement.pdf · sounds.csv),
앱 파일은 `res/raw/*.ogg`(목록의 이름 그대로 — `tools/check_experience_assets.py` 가 목록 = 앱 파일 = 코드가 부르는 이름을 맞대어 본다). 예전 wav 38개 · 장면 환경음(강 · 테라스) ·
`tools/build_experience_assets.py` 는 지웠다. wav 원본 · 후보 테이크는 저장소에 넣지 않았다(EGG 원본에 있다 — 바꾸려면 같은 이름의 ogg 로).
- 소리 이름은 `ui/experience/ExperienceFeedback.kt` 의 `FeedbackCue`(파일과 1 : 1). 새 자리에 소리를 달 때는 배치표의 이름을 쓴다.
- 규칙: 효과음 · 배경음 기본 켬, **버튼 누름 소리(`Tap` · `Back` · `PupTap`)는 기본 끔**(설정 › 소리와 진동 "버튼 누름 소리" — `UserPrefs.tapSounds`) · 무음 · 진동 · 방해 금지면 안 냄 ·
  음악이 나오면 끄지 않고 잠깐 낮춤(`SoundDuck`) · 동시에 4개 · 앱에서 음량 1.0.
- **1km · 러닝 경고(과속 · 오래 멈춤 · 신발 다 씀)는 러닝 서비스가 낸다**(`service/RunSounds.kt` — 화면이 꺼져 있어도). 화면 쪽(`runFeedbackCue` · `WalkScreen`)은 이 소리를 내지 않는다(두 번 울리지 않게).
- `sfx_sup_receive` 는 서버가 적립을 확인한 순간에만(결과 화면이 "확인 전"을 본 뒤). 뽑기 섞기는 결과가 올 때까지 반복(`stop(DrawShuffle)`).
- 배경음은 **스댕이 방에서만**(`PupScreen` — 단계별 곡 `AmbientScene.pupRoom`, 나가면 0.5초 줄이며 멈춤). 스댕이 방은 지금 닫혀 있어(`PupFeature.OPEN = false`) 배경음도 그 화면이 열릴 때부터 들린다.
- 앱에 아직 기능이 없어 달지 못한 소리: 스댕이 산책 · 재우기 · 꾸미기 · 이름 짓기 · 도장 · 놀아주기(`PupLeash` · `PupSteps` · `PupWalked` · `PupYawn` · `PupSleep` · `PupDress` · `PupName` · `PupMedal` · `PupPlay*`) ·
  GPS 약함 경고. 기능이 생기면 같은 이름의 `FeedbackCue` 를 낸다.

## 최신 — README 다시 씀 · 저장소 정리: 옛 이름 · 묵은 문서 (2026-11-30)

사용자 "git 전체적으로 점검 · readme · 곧 GASOK 제출" → "나머지 git 정리 · 옛 저장소 이름도 옛날 흔적 — 다 없애고".
- `README.md` · `README.ko.md` 를 지금 앱 기준으로 다시 썼다(예전 것은 7월 판 — 네온 라임 "Volt" · 44종 NFT · 걸음당 0.01 SUP · "컨트랙트 아직 배포 안 함").
  README 의 숫자는 다시 세는 값이다(판을 올리면 "현재 상태" 표를 함께): Kotlin 파일 `git ls-files 'app/src/main/**/*.kt' | wc -l` ·
  문자열 `res/values*/` · 마이그레이션 파일 수 · 검사 수(`@Test` · 각 폴더 `npm test`) · 체인 거래 수(공개 탐색기 — 날짜와 함께).
  "만들었지만 꺼 둔 것" 표(5판 · 거래소 · 신발 체인 · AI 코칭 · 잠근 러닝 메뉴 · 친구 초대)는 스위치를 켤 때 함께 고친다. 운영 숫자 · 접속 코드 · 심사용 계정은 적지 않는다.
- **GASOK 코드 리뷰 정책**(소스 접근 권한 · "실제 도는 프로덕트 = 제출 코드", 어긋나면 불이익 · NDA 가능): README "어느 빌드가 어느 코드인가" 표가 그 답이다.
  테스트 APK = `main`(`StepUp-test.json` 의 커밋) · Play 판 = 태그 `v1.17.1` · 서버 · 워커 · 웹 = `main` 에서 CI 가 배포 · 컨트랙트 여섯(v2 다섯 + v3)은 탐색기 소스 검증됨(v3 는 2026-11-30).
  **스토어 판을 올리면 이 표의 태그를 함께 고친다.** 심사자에게는 테스트 APK 로 맞대어 보라고 안내한다(Play 판은 `main` 보다 뒤).
- **옛 코드 지움**(사용자 "안 쓰는 옛날 코드 다 지워줘"): v1 컨트랙트(`SneakerNFT` · `MysteryDrawNFT` · `deploy-v1.js` · 그 검사 · `verification-giwa-sepolia/` —
  컨트랙트 검사는 78개, v1 주소 기록 `deployments/giwaSepolia.json` 만 남김) · 옛 웹 뽑기 페이지(`web/draw*` · `assets/draw.js` · `assets/sounds` · `/draw*` CSP · `build:draw`) ·
  안 쓰던 `web/assets/mvp` · 그림이 없어 이미 깨져 있던 캐릭터 · 의상 시절 도구 9개(`tools/cutout_character*` · `extract_equipment*` · `gen_avatar_res` · `upscale_cutout` ·
  `audit_applied_media` · `verify_product_catalog` · `build_design_asset_inventory`) · 어디서도 부르지 않던 Kotlin 7개. **배포된 `.sol` 은 주석도 고치지 않는다**(검증된 소스 · v3 주소가 달라진다).
- 같은 날 캐릭터 · 의상 시절 앱 코드도 지웠다: `domain/Avatar.kt` · `AvatarArt.kt` · `AvatarArtRes.kt` · `CharacterStage.kt` · `GarmentArt.kt` · `AvatarRepository` ·
  `CustomizeViewModel`(아무 화면도 읽지 않던 `look` 흐름 · 옷 입히기) · 화면 모음 검사의 옷장 장면(`wardrobeDesign` · 스크립트 · 워크플로의 `wardrobe`).
  신발 탭 폴더 이름 `ui/screens/customize/` · 색 이름 `Volt` 같은 **옛 이름은 그대로다**(살아 있는 코드 — 이름만 바꾸는 일은 하지 않았다). 그때의 문자열(`outfit_*` · `customize_*` 일부)은 남아 있다.
- **컨트랙트 여섯 모두 탐색기 검증됨**(GASOK [9/11]). 다시 할 때 `DEPLOYMENT=giwaSepolia-v2 npm run verify:giwa`. V3 는 기록 모양이 달라(`-v3.json`) 임시 기록
  `{chainId, contracts: {StepUpSneakersV3: {address, args: [config 열 칸, ids, rarities]}}}` 을 `deployments/` 에 만들어 돌리고 지웠다. 클라우드 세션에서는 `NODE_USE_ENV_PROXY=1`.
- **옛 저장소 이름은 저장소 어디에도 없다**(문서 · 약관 페이지 · PDF 원본 · PDF). 저장소 주소는 `github.com/mycyi1994-hash/StepUp`,
  APK 링크는 `releases/download/test-apk/StepUp-test.apk` 하나로 쓴다. 새 문서에 옛 이름 · `raw/apk-dist/…` 링크를 쓰지 않는다.
  (`apk-dist` 브랜치와 그 안의 옛 파일 이름은 Build APK 가 계속 올린다 — 밖에 이미 퍼진 링크가 죽지 않게. 저장소 문서에서는 걸지 않는다.)
- PDF 셋(`docs/StepUp-*.pdf`)은 원본(`docs/ARCHITECTURE.md` · `docs/tools/pitch-deck*.html`)에서 다시 구웠다 — 내용은 그대로(v1.12 ~ 1.15), 주소만 바뀜.
  다시 구울 때는 원본과 같은 글꼴로: 기술 문서 = DejaVu + Noto Sans CJK KR, 영문 덱 = DejaVu + WenQuanYi Zen Hei, 한글 덱 = Pretendard(TTF 판) + DejaVu Mono,
  fontconfig 힌팅 `hintslight`(없으면 자간이 벌어진다). 쪽별로 옛 PDF 와 맞대어 본다(한글 덱은 표 줄 높이가 조금 다르다 — 글꼴 판 차이).
- 뿌리 문서: `STEPUP-HANDOFF.md` 지움 · `PRODUCT.md` · `DESIGN.md` 는 `docs/redesign/PRODUCT-2026-09.md` · `DESIGN-2026-09.md` 로(9월 리디자인 기록) ·
  `AGENTS.md` 는 "CLAUDE.md 를 먼저 읽는다 + 늘 지킬 것"만 남겼다. 뿌리에는 README 둘 · CLAUDE.md · AGENTS.md 만 둔다.
- README 스크린샷(`docs/screenshots/` 다섯 장 — 러닝 홈 · 러닝 완료 · 번개러닝 · 신발 · 내 정보)은 **CI 가 찍은 지금 앱 화면**이다(7월 판 캡처는 지웠다).
  다시 뜰 때: Experience QA 실행의 아티팩트 `StepUp-experience-qa` → `screen-gallery/experience-qa/ref-430-normal-*.png`(홈 00 · 신발 01 · 러닝 완료 04 · 내 정보 06) ·
  `partial-captures/experience-qa/secondary-360-normal-16-flash_detail.png` → 폭 540 으로 줄여 같은 이름으로. `qa-captures` 릴리스의 `qa-review.zip` 은 9월 것이라 쓰지 않는다.
  로그인 전 · 시험용 데이터 화면이라 README 에 그렇게 적었다. 크루 대기실 · 땅따먹기 캡처는 아직 없다(검사가 그 화면을 찍지 못한다).
- ONEPAGER · ARCHITECTURE · TOKENOMICS · PITCH 의 **내용**은 v1.12 ~ 1.15 기준 그대로다(사용자 "아니 일단 readme") — README 문서 표에 "이전 문서"로만 걸었다.

## 최신 — 리뷰 요청 팝업: 우리 디자인 · 가운데 · 30일에 한 번 (2026-11-29)

사용자 "리뷰 써 달라는 거 우리도" → "우리 팝업으로 · 30일마다 · 러닝 0번일 때도". 구글 창(In-App Review)은 모양을 못 바꿔 쓰지 않고 우리 팝업 → Play 스토어 리뷰 화면.
- `ui/screens/review/ReviewPromptDialog.kt`(별 든 스댕이 · 잠깐만요 · "별점 남기러 가기" · 다음에) · 규칙 `domain/ReviewPrompt.kt`(+ `ReviewPromptTest`) · 기록 `UserPrefs.reviewState`.
- 결과 화면: 서버가 적립을 확인한 러닝 · 러닝 3번 이상. 러닝 홈: 처음 연 날에서 7일 · 서로 다른 3일 넘게 연 사람(러닝 0번도), 러닝 중 · 업데이트 소식 창이 뜰 판이면 건너뜀.
  어느 쪽이든 한 번 띄우면 30일. 설정 "StepUp 평가하기" 줄은 늘. **구글 정책**: 보상 없음 · 별 다섯을 달라고 하지 않음 · 만족한 사람만 고르지 않음(의견을 묻는 글 금지) — 글을 바꿀 때 지킨다.

## 최신 — 대격변 마저: 시험 계정에만 켜기 · 성장 · 에픽 이상 효과 ①~⑤ · 경험치 병 (2026-11-29, 서버 0131)

[docs/stat-overhaul-v5-build-2026-11-29.md](docs/stat-overhaul-v5-build-2026-11-29.md) 5장 — 사용자 "테스트 apk 로 써봐야하니까 다 해야지".
- **시험 계정에만**: `select economy.stat_v5_tester('이메일', true);`(되돌리기 false) — 테스트 APK 도 운영 서버라 전체 스위치는 예전 앱 사용자까지 바꾼다.
  5판인지는 `economy.stat_v5_for(사람)`(전체 스위치 또는 `economy.stat_v5_users`) — 0130 의 갈래 · 포인트 검사 · 최대 내구도(`dur_max_for`)는 신발 주인 기준.
- 성장(러닝마다 그 신발에 경험치) · 에픽 이상 줍기는 경험치(만렙이면 병 `xp_bottle_pour`) · ① ~ ⑤(② 는 강화 본문의 대성공 두 값만 `v5_crit_*` 로 바꿔 끼움 — 강화를 다시 고치면 0131 이 다시 바꾼다) ·
  레벨에 들어선 때의 행운 `luck_at_level` · 표 밖 포인트 `pts_bonus` · 확률 표 `luck_odds` effects · 크루 미리보기 `crew_luck_preview`.
- 앱: `LuckOddsSheet` · `XpBottle.kt` · 포인트 시트 보너스 · 한계 돌파 줄 · 러닝 기록 성장 줄 · 크루 대기실 행운 줄. 글 `stat_v5_more.xml`(4개 언어).
- 줍기는 러닝을 받은 뒤 서버가 굴린다 — 달리는 중 연출은 없다(끝난 뒤 기록에 주운 것 이름).

## 최신 — 러닝 홈 v14: 달리는 스댕이 장면 · 신발 카드 안 제목 · 스댕이 배너 → "준비 중" 팝업 (2026-11-29)

사용자 시안(러닝 홈 한 장) + 자료 zip("디자인이 이런 느낌 · 스댕이 키우기 누르면 팝업창 뜨면서 준비중 · 문구도 귀엽게").
- 러닝 홈(`HomeScreen.kt` `HomeContent`): 제목 · GPS → 가운데 오늘 걸음(`CenteredSteps` — 보상 막대 · 하루 전체 걸음은 오늘의 활동 시트에) →
  달리는 스댕이 장면(`PupScene` — `home_pup_track`, 어두운 테마 `home_pup_night`, 둥근 알파 마스크로 바탕에 녹임) → 지금 신은 신발(제목은 카드 안) →
  스댕이 키우기 배너(`ui/screens/pup/PupSoon.kt` `PupBanner` — `pup_banner_day` · `pup_banner_night`) → 러닝 시작.
- 배너를 누르면 `PupSoonDialog`(방석 위 스댕이 `pup_soon_cushion` · 준비 중 칩 · 귀여운 글 · "기다릴게요!"), 글 `pup_soon.xml`(4개 언어).
  **`PupFeature.OPEN = false`** — 열 때 true 로 바꾸면 배너 · 내 정보 줄이 예전처럼 스댕이 화면(서버 0129)으로 간다. 자료 중 공원 · 방 그림 · 체크리스트 배너는 아직 안 씀.

## 최신 — 능력치 대격변(경제 5판) · 행운 만듦, 꺼 둔 채 · 신발 카드 · 모든 능력치 줄 (2026-11-29, 서버 0130)

[docs/stat-overhaul-v5-build-2026-11-29.md](docs/stat-overhaul-v5-build-2026-11-29.md) — 사용자 "신발 카드랑 스텟 표시부터 수정 · 대격변 패치까지". 값은 설계 문서 · `stats_v5_fit.txt` 그대로.
- **꺼 둔 채로 올라간다**(`stat_rule` "V4" — 지금 셈 그대로). 켜기 `select economy.stat_v5_switch();`(에너지 상한 16.5 · 모든 신발 포인트 되돌림) · 끄기 `economy.stat_v5_off()` — 새 앱이 나간 뒤 · 공지 뒤(사용자 몫).
- **`record_session` 의 셈은 이제 `economy.record_session_v4`(0123 본문을 옮긴 것)에서 고친다** — `public.record_session` 은 그것을 부르고 5판이면 `economy.v5_after_session` 이
  착화감 · 행운 · 손상을 원장 줄 하나(`v5:<러닝>`)로 더한다. 다시 올리면 0130 이 다시 옮긴다(5판을 켠 채 다시 올려도 된다 — 0116 표 검사는 5판이면 건너뜀).
- 5판: 굽이(τ = 만렙 포인트 20%) · 효율 부작용 없음 · 착화감 = SUP +% × 상태 · 행운(출발 · 줍기 · 보상 · 크루 늘 발동, 굴림은 `luck_u` — 다시 굴릴 수 없음) · 닳은 뒤 13% · 0% 출발 손상.
- 앱: `domain/StatV5.kt`(`StatV5Live`) · `ServiceLocator.statV5` · 신발 줄 `ShoeStatRows`(행운 · 착화감 +% · 손상) · `ShoePointsSheetV5`(넷) · 출발 전 손상이면 수리로 · 기록 상세 `RunLuckV5Lines`.
- 같은 날: 러닝 홈 신발 그림은 카드 안(`HomeShoeCard`) · 내구도만 보이던 곳(러닝 홈 · 신발 격자 · 출발 전 확인 · 신발 고르기)에 모든 능력치(`ui/screens/items/ShoeStatRows.kt`).
- 남은 것: 에픽 이상 경험치 · 강화 효과(설계 13장) · 성장 · 그림자 모드 · 크루 대기실 행운 미리보기.

## 최신 — 스댕이 키우기 = 출석 이벤트 · 디자인 점검 24곳 (2026-11-28, 서버 0129)

[docs/pup-attendance-2026-11-28.md](docs/pup-attendance-2026-11-28.md) — 사용자 "스댕이 키우기는 출석체크 이벤트" → 추천안 넷: 하루 한 번 **밥 주기 = 출석**(성장 1) ·
그날 목표 걸음(보상 걸음 `goal_days.met_at`)을 채우면 간식(성장 1) · 30일이면 7단계 · 다 키우면 배지 + 다음 날 새 시즌 · 단계 보상은 상자 · 아이템(SUP 아님).
- 서버 `pup_me` · `pup_feed`(같은 날 두 번 주지 않는다 · 가입 24시간 뒤 보상, 밀린 것은 그때 한 번에) · 끄기 `pup_rule` "OFF". 숫자는 서버 값 — 앱은 셈하지 않는다.
- 앱 `domain/PupAttendance.kt` · `ServiceLocator.pup` · `PupScreen.kt`. 입구는 서버가 켰을 때만(`PupFeature.shown` — 테스트 판은 늘).
- 같은 날 디자인 점검(모든 화면을 그려 봄) 24곳 고침 — [v13 README 맨 아래](docs/redesign/v13-2026-11-27/README.md). 앞 아이콘이 있는 주 버튼은 끝 화살표 없음 ·
  `runTextStyle` 도 낱말 단위 줄바꿈 · 어두운 테마 러닝 화면 바탕 검정 · 로그인 전 잔액 "—" · `DetailPage` 주 행동은 화면 폭 파란 버튼.

## 최신 — 13차 검수 대응: 공유 시트 · 10회 뽑기 · 내 신발 격자 · 아이템 큰 카드 · 지갑 로고 (2026-11-27)

[docs/redesign/v13-2026-11-27/README.md](docs/redesign/v13-2026-11-27/README.md) — 사용자 "문제되는것 제외하고 진행해봐". 따르지 않은 것: 3 · 2 · 1(기록 시작을 미루지 않는다) ·
서버에 없는 값(근처 크루 수 · 범위 밖 번개 · 이야기 정렬) · 인스타 스토리 · 카카오 SDK(깔린 앱으로 이미지 보내기로).
- 모든 공유는 `ui/components/ShareSheet.kt` `StepUpShareSheet`(카드 `ShareCards.kt`) — 보내는 글은 예전 그대로. 새 공유도 이것으로.
- **10회 뽑기는 한 번 뽑기를 차례로**(`DrawViewModel.drawMany` — 묶음 서버 함수 없음). 한 번마다 적고 · 거절이면 멈춤 · 답을 잃으면 멈추고 확인. 뒤집기는 서버가 준 신발만.
- 신발 탭 위 칸은 내 신발 · 뽑기 둘(보관함은 내 신발 4칸 격자로 — `vault-*` 태그는 칩 · 정렬에 남았다). 상자 받는 곳은 하루 걸음 · 러너 레벨 상자까지 서버 값으로.
- 지갑 로고 `drawable-nodpi/wallet_logo_*`(공식 로고). 러닝 시작 메뉴는 아래 탭 줄이 보인다.

## 최신 — 잠금화면 내구도 · 화면 끈 GPS · 하루 걸음 · 걸음 상자 (2026-11-26, 서버 0128)

[docs/점검-2026-11-26-피드백2.md](docs/점검-2026-11-26-피드백2.md) — 테스터 둘째 피드백 → 사용자 "묻지 말고 전부 완본".
- 잠금화면 신발 내구도 막대 · 20% / 10% · 다 씀 소리 알림(`domain/ShoeLowAlert.kt` · `WalkSessionState.shoeWear` · `shoePercent` · `service/ShoeDurabilityAlerts.kt`, 채널 `run_shoe_alert`).
- **위치는 잰 시각으로 잰다**(`domain/FixClock.kt` — 화면이 꺼져 위치가 묶여 오면 받은 시각으로는 점 사이가 0초라 거리가 빠지고 경로가 곧은 줄이었다).
  `onFix` 의 `now` 를 다시 받은 시각으로 바꾸지 않는다.
- 하루 걸음: 구글 Play 서비스의 걸음 기록(Recording API, `sensor/StepHistory.kt`) + 걸음 일꾼(`sensor/DailyStepsWorker.kt`, 한 시간마다) → `StepRepository.mergeHistory`(큰 값만)
  · `StepTracker.raiseFloor`(센서가 그 값부터). 러닝 보상 · 목표 · 연속은 그대로 보상 걸음(0118).
- 걸음 상자(0128 `step_box_claim` — 하루 걸음 6,000 넘으면 일반 상자 하나 · 하루 한 번 · 가입 24시간 뒤, 끄기 `step_box_rule` "OFF"). 쉬는 날 SUP 는 주지 않는다(인플레이션).

## 러닝은 누르자마자 기록 · 3·2·1 뺌(12-01 에 연출만 되살림 — 맨 위 절) · 배터리 안내 (2026-11-26)

[docs/점검-2026-11-26-러닝-시작-화면꺼짐.md](docs/점검-2026-11-26-러닝-시작-화면꺼짐.md) — 테스터 "화면을 껐더니 측정 안 됨 · 1·2·3 뒤에야 측정 · 다른 러닝 앱과 겹침".
원인 하나: 기록을 3·2·1 연출 끝(3.76초)에 켰고, 연출은 앱이 보일 때만 나아가(뒤에서 전경 서비스를 켜면 Android 12+ 가 막는다) 그 사이 화면을 끄거나
다른 앱으로 가면 기록이 시작되지 않았다. **이제 "이 신발로 출발"을 누른 순간 기록을 켜고**(`FreeRunStartSequence` · `QUICK_START_AT` — StepUP! → 지도 펼침만),
챌린지 · 코스 · 다이어트도 3-2-1 없이 바로. 출발 전 신발 확인에 배터리 최적화면 "「제한 없음」으로 · 설정 열기" 한 줄(`CheckBatteryHint`). 다시 3·2·1 을 넣을 때는
기록 시작을 연출 뒤로 미루지 않는다.

## 최신 — v12 디자인 시제품 적용 시작: 러닝 홈 신발 카드 · 스댕이 미리보기 · 어두운 테마 남색 면 (2026-11-26)

[docs/redesign/v12-2026-11-26/README.md](docs/redesign/v12-2026-11-26/README.md) — 지인이 만든 `StepUp_12차_디자인시제품.apk`(화면 캡처 336장을 이어 붙인 클릭형, 실제 기능 없음 ·
지금 앱 위에서 다시 그린 것)를 옮긴다. 사용자 "전면 교체" · "스댕이는 디자인만 대충 · 기획 줄게" · "web3 넣어도 괜찮아" · "강화는 지금 버전 유지, 디자인만 참고".
- 따르지 않는 것: 시제품의 확률 강화(재료 3 · 성공률 — 지금 경험치 강화 그대로) · 자유 러닝 중 지도 없음 · 데모 켜기 · 스댕이 예시 숫자. WEB3 는 지금처럼 `BuildConfig.WEB3` 로 가린다.
- 이 판: 러닝 홈의 사진 카드 · 숫자 줄 → "지금 신은 신발" 카드(`home/HomeShoeCard.kt` — 내구도 분 · 수리 시트 · 러닝 아이템) · GPS 는 제목 오른쪽.
  스댕이 키우기 미리보기 `screens/pup/PupScreen.kt`(길 `pup`, Lottie `assets/pup/lv*/` · 방 그림 `pup_room_N` · 어두운 판 `_N_d` — 앱 테마는 앱 설정이라
  drawable-night 를 쓰지 않는다, 테스트 판에만 `PupFeature.SHOWN`). 어두운 테마 카드 · 채움 · 선은 남색 면(#0F1829 · #172236 · #20283D), 버튼 파랑은 대비 때문에 그대로.
- 둘째 판(같은 날): 머리 일곱 가지 "← 제목" · 시트 글 왼쪽 · 신발 탭 카드 넘기기(`V12ShoeCard`) · 신발 상세 남색 무대 + 얇은 막대(`ShoeStatsV12`) ·
  포인트 · 수리 시트 · 아이템 탭(`BagList`) · 지갑 잔액 카드 · 내 정보. 남은 것(러닝 중 · 결과 · 함께 뛰기 · 설정 세부 · 강화 화면)은 문서 표.
  신발 탭 점 = 예전 보유 목록 이름(shoe-owned-row · shoe-choice-N). 이름 바꾸기는 상세로. 시제품 원본은 Drive 링크(사용자) — 화면은 그림이라 코드로 다시 짠다.
- 셋째 판: 러닝 시작 메뉴 · 달리는 중(지도 위 · 아래 판 v12 · `RunShoeStrip`) · 결과(신은 신발 · 처음 화면으로) · 알림 · 크루 대기실 머리 · 강화 카드 ·
  **업데이트 소식 창 · 업데이트 내역**(`domain/PatchNotes.kt` · `screens/settings/PatchNotesUi.kt` — 판을 올릴 때 맨 위에 그 판의 줄을 더한다, 새로 설치한 사람에겐 안 띄움) ·
  판 1.22.0(31).
- 로컬 화면 확인: 클라우드 세션에 SDK 를 깔았으면(`/opt/android-sdk`) Robolectric 으로 Compose 를 PNG 로 그려 시안과 맞대어 볼 수 있다(저장소 밖 init 스크립트 —
  `decorView.draw` 로 캡처, `captureToImage` 는 Robolectric 에서 멈춘다).

## 최신 — 보안 점검 세 번 · 서버 0126 · 0127 · CI 정리 (2026-11-24)

사용자 "보안 관련해서는 빡세게 3번 이상 점검해서 다 수행" — 1차(서버 · 앱 · CI/웹/워커 따로) → 고침 → 2차(고친 것만 깨 보기) → 고침 → 3차(배포 안전 GO).
- **`public.access_gate` 는 0126 이 마지막 정의다** — 구글 로그인(`app_metadata.providers` 에 google)만 그대로, 그 밖(이메일 · 익명 · 전화)은
  `economy.test_accounts`(시험 계정 — `test_account_seed` 가 넣는다) · 워커 계정(`attester_user_id` · `coaching_worker_user_id` — 둘 다 이메일 로그인)만.
  끄기 `email_accounts_rule = 'ALL'`. 가입 훅 `public.hook_before_user_created`(대시보드에서 켠다 · 허용 이메일 `signup_email_allowlist`).
- 0127: 순위표 로그인 · 100명 · 크루 영역 출발 · 도착 300m 안 칠함 · 남의 작은 크루(`territory_min_members` 3) 안 보임 · 끝난 워킹데이 받는 문 닫음 ·
  IP 해시 IPv6 /64 · 새 계정 이름은 구글 이름만 16자 · `market_import` 네 등급 · Lv20 · 앱 역할 TRUNCATE 없음.
- CI: 비밀 읽는 작업에 `environment`(production · release — 소유자가 비밀을 옮기고 main 으로 묶는다) · 액션 SHA 고정 · 로그에 운영 값 안 남김 ·
  매일 숫자는 `public.daily_stats()` + 비밀 `STATS_KEY`. 웹: 검토 페이지 CSP · 지갑 · 뽑기 connect-src(메타마스크 중계 포함) · CSV 수식 막기.
- 검사용 `auth.users` 대역은 `raw_app_meta_data` 기본 구글 — 다른 로그인은 검사가 직접 적는다. 워킹데이 검사 절은 닫은 문을 그 절에서만 다시 연다.

## 공개 저장소 — 운영 정보를 남기지 않는다 (2026-11-24)

이 저장소는 **공개여야 한다**(GASOK 제출 — 사용자 "비공개로 할 수 없다"). Actions 로그 · 이슈 · 아티팩트도 누구나 본다.
- 운영 숫자 · 보안 신호는 메신저로만(`daily-stats.yml` · `security-watch.yml` — 비밀 `TELEGRAM_BOT_TOKEN` · `TELEGRAM_CHAT_ID` / `DISCORD_WEBHOOK_URL`). 로그에는 건수만.
- 새 워크플로가 운영 DB 를 읽으면 결과를 로그 · 이슈 · 아티팩트에 남기지 않는다. 비밀번호 · 키는 앱 · 저장소에 넣지 않는다(시험 계정도 사람이 친다).
- 꼼수 재현 · 아직 못 막은 공격 방법은 공개 문서에 새로 쓰지 않는다(무엇을 옮길지는 점검 목록 — 사용자 결정).

## 최신 — 시험 계정: 구글 없이 들어가기 · 등급별 신발 · 아이템 (2026-11-24, 서버 0125)

사용자 "테스트 버전은 등급별로 신발 다 · 아이템 다 · 적당한 레벨 · 구글 로그인 없이 바로 접속". 로그인 화면 Google 버튼 아래 "시험 계정으로 들어가기"
(`ui/screens/login/TestAccountLogin.kt` — `BuildConfig.TEST_TOOLS`(debug · qa)에만, 스토어 판에는 길이 없다) → 이메일 · 비밀번호(`SupabaseAuth.signInWithPassword` — grant_type=password).
**비밀번호는 앱에 넣지 않는다**(테스트 APK · 저장소가 공개). 계정은 대시보드 Add user, 채우기는 SQL 창 `economy.test_account_seed(이메일)`(앱 역할 못 부름 · 다시 부르면 모자란 것만 ·
접속 `ADMIN` · 운영자 권한 없음 · 매일 숫자에서 뺌). 서버 검사 "시험 계정(0125)". 손일은 docs/운영-배포후-할일.md "시험 계정".

## 최신 — 매일 이용자 · 활동 숫자 (2026-11-24, 서버 0124)

2026-12-22(서버 0149, 사용자 "iOS 랑 안드로이드 따로 · 문구가 보기 힘듦"): 텔레그램은 플랫폼마다 글 하나씩 — `public.daily_stats_v2()`(같은 키, JSON) →
`tools/daily_stats_message.py`(한 줄에 하나 · 이름 다음 숫자, 글 모양은 여기서만 고친다). 플랫폼은 `app_clients.platform`(앱 판 보고가 머리글로 적는다 — 앱은 그대로),
없으면 푸시 주소 · iOS 기록 → android(`economy.user_platform`). 예전 `daily_stats()`(마크다운 한 덩어리)는 Claude 대화용으로 그대로.
같은 날(사용자 "차트로 볼 순 없나"): 글마다 최근 30일 차트 그림(`tools/daily_stats_chart.py` — 들어온 사람 · 러닝 · 새로 가입, 앱 글꼴 Paperlogy, 서버 값 `series`), 글은 그림의 설명 칸에.

사용자 "매일 09:00 기준 실 이용자 수 · 도움될 만한 것 전부" → "그냥 여기다가 해"(Claude 대화로). 셈은 `economy.daily_stats_report(제외 이메일)` 하나 — 어제(한국 날짜)
활성(앱 출석 CHECK_IN ∪ 러닝, 무효 빼고) · 7 · 30일 · 가입 · 다시 온 사람 · 러닝 · SUP · 한 일 · 앱 판 · 체인. 숫자만.
- 받는 길 둘: Claude 대화(`public.daily_stats()` — 머리글 `x-stats-key` 가 `economy.stats_keys` 해시와 맞을 때만, 키는 SQL 창 `select economy.stats_key_new('claude');`)
  · 메신저(`.github/workflows/daily-stats.yml` — 텔레그램 / 디스코드 비밀이 있을 때만). **저장소가 공개라 숫자를 로그 · 이슈에 남기지 않는다.**
- 빼고 셀 이메일: 설정 `stats_exclude_emails`(쉼표) · 워크플로는 변수 `STATS_EXCLUDE_EMAILS`. 서버 검사 "매일 숫자(0124)".
- 검사용 Postgres 는 한국 시각 0 ~ 6시에 시계를 8시간 앞당겨 뜬다(`supabase/tests/run.sh` · `tools/together_sim/run.sh` · `tools/economy_sim/run.sh` 의 `stepup_pg_start` — libfaketime,
  CI 는 그 시각에만 깐다). "몇 시간 전 러닝"을 오늘로 잡는 절(0116 · 0118)이 새벽에 실패해 배포 검사까지 막던 것. 운영 DB 는 건드리지 않는다.

## 최신 — 0118 ~ 0123 나눠 켜기 · 배포 뒤 할 일 한 곳에 (2026-11-23)

[docs/rollout-0118-0123-2026-11-23.md](docs/rollout-0118-0123-2026-11-23.md) — 사용자 "#210 을 나눠서 내보내요". 번호로 자르지 않는다(0122 · 0123 이 0118 ~ 0121 의 구멍을 막는다).
- **2026-11-23 운영: 1 ~ 3단계 끝**(1단계 SQL → #212 합침 · 13:14 배포 → 2 · 3단계 스위치 켬, `REWARD_RULES` 알림은 보내지 않음 — 사용자 "굳이"). 러너 레벨은 앱 30 이 나간 뒤.
- 1단계: 합치기 **전에** SQL 창에서 `supabase/rollout/2026-11-23-before-merge.sql`(새 셈의 스위치 열셋을 예전 값으로 — 마이그레이션은 `on conflict do nothing`) →
  서버 몫만(`app/` 은 29 그대로) 합친다. 2단계 0118 보상 걸음 · 0119 뿌리 → 3단계 0120 함께 달리기 → 4단계 #210 앱 몫(테스트 APK 30) + 러너 레벨. 켜는 SQL · 되돌리기는 문서에.
- 확인: 지금 서버 → 1단계 SQL → 새 서버(두 번)에서 값이 남고, 같은 러닝 넷의 적립 · 닳음 · 에너지가 소수점까지 같다(운 1). 다른 것은 목표 보너스를 서버가 바로 주는 것(예전 앱의 받기는 거절 — 두 번 안 준다).
- 서버 몫 브랜치에서는 `scripts/check-economy-twin.py` 를 main 것으로 둔다(새 것은 앱 30 의 `ForgeXpRule` 을 읽는다 — 4단계에 함께).
- 경제 모의(`tools/economy_sim/flows.sql`)의 시작을 어제 01:00 으로 고정 — `now() − 8시간` 이라 한국 시각 낮에 돌리면 "고칠 곳이 없습니다"로 멈췄다.
- **손일은 [docs/운영-배포후-할일.md](docs/운영-배포후-할일.md) 한 곳에**(push-send · 알림 · 스위치 모음 — 보안 할 일은 공개 저장소라 적지 않는다) — 새 손일도 여기에 더한다.

## 최신 — 2차 점검: 꼼수 · 해킹 · 유지보수 (2026-11-22, 서버 0122 보강 · 0123 · 앱 · 웹 · PR #210 에 함께)

사용자 "다시 의심되는 부분 찔러보고 버그 한 번 더 고쳐놔" → "모든 꼼수 / 해킹 등 유지보수 관련해서 전부 할 수 있는 거 다". 여덟 갈래(0122 깨뜨리기 · 아이템/이벤트 · 수리/강화 ·
앱 숫자 · DB 보안 · 꼼수 · 웹/워커/운영자 · 앱 보안) — [docs/점검-2026-11-22-2차-꼼수-보안.md](docs/점검-2026-11-22-2차-꼼수-보안.md)(재현 (재현 장면 — 공개 저장소라 지웠다), CI 밖).
- **`record_session` 은 0123 이 마지막 정의다**(0122 본문 + 태운 신발 · 사본 경로 · 가입 전 · 서버 과속 · 움직인 시간 · 이벤트 시간 몫 · 크루 아이템). `tools/build_0123.py` 가 만든다 — 다시 고칠 때 0123 을 복사한다.
- 0122 보강(아직 운영 배포 전이라 0122 안에서): 묶인 체력은 `crew_pool_held_where`(끝냈는데 함께 달린 러닝 없음 · 5분 소식 없음 → 묶음, 올리면 풀림) · 돌려받기 10분 창은 뺐다 ·
  번개 한 번은 앞 러닝이 함께 달린 사람일 때만 · 목표는 원장이 있을 때만 끝(채운 날로만 남으면 남은 몫으로 다시) · 미룬 정산은 방 자물쇠를 잡아 보기만 · 채우기는 `goal_peek`.
- 0123 서버: 태운 신발은 러닝 시작 뒤 태웠을 때만(닳을 몫 수리비 `burnwear:`) · 사본 경로(시각 간격 90% 같음 + 5m — `route_copy_of`, `walk_sessions.route_sig · route_dts`) ·
  가입 전 러닝 무효(`signup_run_guard`) · 과속은 서버도(25km/h 30초 150m, 신고 없으면 무효 — `track_motion`) · 닳음 · 크루 체력은 경로의 움직인 시간이 바닥 ·
  이벤트 · 부스터 배수는 그 창에 든 몫만큼(`run_reward_mult_span`) · 크루 러닝 아이템은 돌려줌 · 묶인 채 사라진 아이템 여드레 뒤 돌려줌 · 함께 달린 사람은 가입 24시간 뒤(`together_min_account_hours`) ·
  `day_room` × 1 · 보호막은 반나절 넘게 덮어야.
  권한: 프로필 직접 UPDATE · 크루 · 글 · 코스 · 크루원 · 댓글 직접 DELETE · `admin_economy_set` 을 앱 역할에서 거둠(앱 · 예전 앱 1.17.1 은 읽기만 · RPC 로만 쓴다) ·
  좋아요 · 번개 참석자는 보이는 글만 · 이야기 지도 앞뒤 300m · IP 해시 비밀 소금(`economy.app_secrets`) · 운영자 모든 곳 잠금 없앰 · 이벤트 배수 반올림 · 이어 붙인 이벤트는 키 한 번 더 ·
  타워 이름은 처음 참가한 곳에서만 · 예전 레이스 닫음 · 체인 하루 걸음 목표는 서버 값 · 홈 목표 줄(`box_status` 채운 날 0) · 강화 견적 서명.
- 앱: 출발 전 적립 시간은 신발과 에너지 가운데 먼저 끝나는 쪽(`RunV4Lines.runCheckLine`) · 번개 예상 × 1 · 크루 예상 숫자 없음 · 대기실 0120 글 · 고참 에너지 줄 · 첫 동기화 전 에너지 숨김 ·
  **잠금 화면 덮개가 켜진 동안 모든 창 · 시트 · 펼침 목록을 그리지 않는다(`ui/components/LockCover.kt` — 새 창은 `if (LockCover.hidesWindows()) return` 로 시작, `LockCoverTest` 가 지킨다)** ·
  알림 링크는 설치마다 비밀 값(`core/LinkToken.kt`)이 있을 때만 · 방 링크는 들어가지 않고 열린 방 목록 · 지갑 앱 패키지 지정 · 민감 복사 · 연결 주소 표시.
- 웹 · CI: `/draw*` CSP · assetlinks 에서 디버그 키 뺌 · Experience QA 쓰기는 publish 작업만 · 장면 `18-audit-fixes.sql` · `19-cheat-fixes.sql`(CI) · 서버 검사의 **카탈로그 검사**
  (새 표 RLS · search_path · 앱 역할 바로 쓰기 목록 · 내부 함수 · 뷰 — 목록을 늘릴 때는 까닭과 함께) · `check-economy-twin.py` 가 앱 걸음 · 에너지 · 러너 기본값도.
  타워 상품 전 상위 기록 확인 · 부계정 · 지어낸 사본은 기기 확인(Play Integrity)이 있어야 끝까지 막는다.

## 최신 — 경제 점검 고침 열두 가지 · 하루 에너지 상한 10 (2026-11-22, 서버 0122 · PR #210 에 함께)

사용자 "경제적으로 플로우 많이 고쳤는데 또 문제될 만한 거 없어?" → 네 갈래 점검(들어오는 SUP · 여러 계정 · 쓰는 곳 · 튼튼함) → "버그는 다 고치고 · a 는 너가 알아서해봐(인플레이션 막게) ·
b 는 괜찮음 · c 는 한시적". 찾은 것 · 고친 방식 · 정한 것은 [docs/점검-2026-11-22-경제.md](docs/점검-2026-11-22-경제.md)(재현 장면 (재현 장면 — 공개 저장소라 지웠다) — 고치기 전 규칙으로 쓴 기록, CI 밖).
- `record_session` 은 **0123 이 마지막 정의다**(맨 위 절 — 0122 는 0120 본문 + 아래 ② · ⑤ · ⑦ · ⑧ · ⑨). 0122 는 `tools/build_0122.py` 가 만든다(고칠 함수의 마지막 정의를 복사해 고칠 곳만 바꿈).
- 고친 것: ① 예전 앱 `market_import` 로 상급 상자 6개(다시 올려도 레벨 그대로 · 레벨 상자는 IMPORT · MINT 빼고) ② 크루 러닝 박동을 끊으면 묶인 체력을 쓰던 것
  (`crew_pool_held_except` · 묶는 사람은 2차 점검에서 넓혔다 — 맨 위 절) ③ 상한에 걸린 FLAGGED 러닝도 러너 걸음(과속 · 무효만 뺌, 0122 때 모두 다시 셈)
  ④ 하루 최대에 막혀도 목표를 채운 날(`goal_days.met_at` — 연속 · 7일 상자) ⑤ 크루 효율 8 : 2 는 달린 만큼 무게(남의 무게는 내 무게까지 — +58% → +13%) · 보상 걸음 0 은 함께 달린 사람 아님
  ⑥ 강화 견적의 하루 에너지 = 러너 에너지 ⑦ 정산은 남의 원장 자물쇠를 기다리지 않고 잡아 보고, 바쁘면 미뤄 둔다(`economy.together_pending` — 그 사람이 다음에 올릴 때)
  ⑧ 원격 번개 보너스 글 하나에 한 번 ⑨ ALL 로 올린 크루 러닝은 인원 보너스를 준 것으로 · `runner_level_steps` 는 10,000 부터 ⑩ 코스 · 도전 보상도 하루 최대에(`day_earned`)
  ⑪ 가입 선물 10개는 상자 원장 `SIGNUP` 으로 ⑫ 러너 레벨 상자를 "러닝 상자"로 알리던 것(`box_status` recent).
- **A 인플레이션**: 러너 레벨의 하루 에너지 상한 `runner_energy_cap` **10(36분 — 0121 전 모두의 값)**. 새 계정은 20분에서 Lv10 까지 +2분씩, 상자 · 배지는 그대로.
  **대격변(기본 적립 낮춤)을 켤 때 16.5(60분)로 함께 올린다.** B(레벨 상자로 신발이 빨리 큼)는 그대로 · C(48시간 무료 수리)는 한시적 — 끝낼 때 `free_repair_hours` 0.
- 검사: 서버 검사 "경제 점검 고침(0122)" · 장면 `tools/together_sim/18-audit-fixes.sql`(OK / FAIL — CI) · `check.py` 는 새 계정(5.5)과 고참(에너지 10에 묶음) 둘 다.
  서버 검사의 0116 절은 한국 시각 새벽 0 ~ 3시에 "3시간 전 러닝"이 어제로 잡혀 실패한다(예전 것) — 그 시각에 로컬로 돌리면 Postgres 를 `libfaketime`(FAKETIME='-14h')으로 띄운다.
- **사용자 몫**: 공지(하루 에너지는 Lv10 · 36분까지 · 상자 · 배지는 그대로).

## 최신 — 러너 레벨: 1만 걸음마다 1레벨 · 하루 에너지 · 레벨 상자 · 배지 (2026-11-21, 서버 0121 · PR #210 에 함께)

사용자 "계정 자체의 레벨" → "복잡하게 하지 마 · 걸음 수로 · 좋은 점도" → "줘 · 패치해놔". 설계 [stat-overhaul 14장](docs/stat-overhaul-2026-11-21.md) ·
약속 [docs/runner-level-contract-2026-11-21.md](docs/runner-level-contract-2026-11-21.md). 대격변의 다른 장(능력치 · 행운 · 성장)과 따로 먼저 올렸다.
- 러너 걸음 = 러닝의 보상 걸음(없으면 경로 걸음) — 날마다 48,000 까지(에너지 뒤 · 크루 걸음도, VOID · 과속으로 멈춘 러닝 빼고 — 0122 전엔 FLAGGED 모두 뺐다). 레벨 = 1 + 걸음 ÷ 10,000(최대 30).
- **하루 에너지는 러너 레벨**(`economy.energy_max` — 신발 레벨과 떨어짐): 5.5 + 0.55 × (Lv − 1), 최대 `runner_energy_cap` — **0122 부터 10(Lv10 · 36분, 인플레이션)**, 대격변 때 16.5(Lv21 60분, 분당 165보 기준).
  0121 전 계정은 예전 10(약 36분)보다 줄지 않는다(`runner_levels.legacy_energy`). 되돌리기 `runner_level_rule` 'OFF'(예전 — 가진 신발 가운데 최고 레벨).
- 레벨마다 일반 상자(`box_grant` 'RUNNER:<Lv>' FREE) · 5레벨마다 상급 상자('RUNNER5:<Lv>' GIFT) — 0121 을 올릴 때 지난 걸음으로 채운 레벨도 한 번(`runner_level_20261121`). 배지 Lv10 · 20 · 30.
- 서버: `economy.runner_levels` · 트리거 `walk_sessions_runner` · `runner_refresh` · 앱 함수 `runner_me()` · `runner_badges(uuid[])` · 운영자 손잡이 넷(마흔다섯 개).
  서버 검사 "러너 레벨(0121)" · 예전 절과 장면(`tools/together_sim/helpers.sql`)은 끄고 돈다 · `check.py` 는 켠 채(새 계정 첫날 걷기 55분 62.3 · 달리기 37분 76.3 SUP).
- 앱: `data/remote/RunnerLevelApi.kt` · `data/repo/RunnerLevelRepository.kt`(동기화 때 다시 읽음 · 알림은 닫아야 본 것으로) · `domain/RunnerLevel.kt`(`RunnerLevel` — 같은 파일의 예전 거리 레벨
  `RunnerLevels` 는 홈이 그대로 씀) · 내 정보 카드 · ⓘ 시트 · 레벨업 / 처음 본 요약 시트(`ui/screens/profile/RunnerLevelUi.kt`, 탭 첫 화면에서만 · 러닝 중 아님) ·
  배지(크루 명단 · 크루 대기실 · 번개 대기실) · 신발 화면의 "신발 레벨 → 에너지" 줄은 러너 레벨이 켜져 있으면 숨김. 글 `runner_level.xml`(4개 언어). 서버에 함수가 없으면 모두 숨김.
- **사용자 몫**: 공지(러너 레벨 · 하루 에너지는 걸음으로 · 지난 걸음으로 상자 지급 · 새 계정은 20분부터).

## 최신 — 함께 달리기 보너스 고치기: 탈주 · 하루 최대 SUP (2026-11-21, 서버 0120 · PR #210 에 함께)

점검 [docs/점검-2026-11-21-보너스.md](docs/점검-2026-11-21-보너스.md)(20명 출발 · 18명 즉시 종료 · 둘이 3시간 → 첫 신발로 한 번에 2,639.7 SUP) →
[설계 · 만든 것](docs/together-bonus-fix-spec-2026-11-21.md) 14장. **인원 보너스 절벽(6 · 20명)과 작은 크루가 혼자와 비슷한 것은 의도다**(사용자 — "러닝 크루로 달리라고 거의 강제").
- **`record_session` 은 0123 이 마지막 정의다**(맨 위 절 — 0120 은 0119 본문 + 함께 달린 사람 · 하루 최대) — 다시 고칠 때 0123 을 복사한다.
- 함께 달린 사람 = 그 방 러닝으로 올렸고 · 무효 아님 · 경로가 받쳐 줌 · 확인된 걸음 1,500 · 달린 10분 · **목표 거리의 50%**(크루 코스 · 번개 글의 거리, 자유 러닝이면 바닥만 — `economy.together_qualifies`, 크루 · 번개 모두 `'ACTIVE'`).
  인원 보너스는 그들이 올릴 때마다 이미 올린 모두에게 차이만큼 더한다(`economy.together_settle` — 24시간 · 줄지 않는다 · 원장 `together:<러닝>:<인원>`).
- 탈주(10분 전에 끝냄 · 일시정지 · 앱 강제 종료 · 계정 삭제)한 사람의 공용 체력은 묶는다 — 쓴 만큼만 남는다(`economy.crew_pool_held` · 트리거 `crew_runs_deleted`).
- 하루 최대 SUP = 그 러닝 신발로 1시간(9,900보) 달린 값 × 4 × 적립 배수(가입 7일 안 절반) — 혼자 · 번개 · 크루 · 보너스 · 목표 보너스의 합(`economy.daily_max_of` · `day_earned`).
- 크루 효율 8 : 2(사용자 "8 : 2 오케이" — 설계 14.3장): 함께 달린 사람은 내 신발 80% + 함께 달린 크루원 평균 20%(`crew_blend_share` 0.2). 올릴 때는 아래 끝(`economy.crew_blend_avg`)으로 주고
  사람이 정해질 때마다 `together_settle` 이 차이만 더한다(되돌려 받지 않는다 · `walk_sessions.together_unit` · `crew_runs.blend_sup`). 함께 달리지 못한 사람 · 경로 없는 러닝은 내 신발 그대로.
  예전 하루 금액 상한(`daily_earn_cap`)은 `daily_max_rule = 'CAP'` 일 때만. 되돌리기는 `crew_bonus_rule` · `party_bonus_rule` `'ALL'` + `daily_max_rule` `'CAP'`.
- **강제 업데이트**: 문지기(`public.access_gate`)가 `app_min_version_code`(스토어 번호, 기본 0 = 끔)보다 낮은 앱을 HTTP 426 `update_required` 로 막는다 — 앱은 머리글 `x-stepup-version`(versionCode % 1000).
  로그인 안 한 요청 · 계정 삭제 · 푸시 끊기는 지나간다. 켜는 것은 새 판이 스토어에 나간 뒤 · 공지 뒤에 운영자 페이지 "경제"에서(사용자 몫).
- 검사: 장면 `tools/together_sim/16-together-fix.sql`(OK / FAIL — CI) · 서버 검사 "함께 달리기 보너스 · 강제 업데이트(0120)" · 예전 절은 `'ALL'` · `'CAP'` 으로 돈다(맨 위에서 맞춘다).
  앱(1.21.0 — 설계 14.2장): 대기실 "목표의 절반 이상 함께 달려야 인원" · 달리는 중 "인원은 올린 뒤 정해져요" · 크루 결과 "친구가 올리면 더해져요" · 신발 "하루 최대 약 N SUP" · "업데이트가 필요해요" 화면 ·
  규칙 `TogetherRule`(`rule` 크루 · `flash_rule` 번개) · `DailyMaxRule`(`domain/EconomyV4.kt` — `check-economy-twin.py` 가 0120 과 맞대어 본다).

## 최신 — 능력치 대격변 설계 중 (2026-11-21, 설계만 · 코드 없음 · 사용자와 하나씩 정하는 중)

**설계안은 [docs/stat-overhaul-2026-11-21.md](docs/stat-overhaul-2026-11-21.md)**(첫 초안은 사용자가 "모델이 이상하고 부족"이라 물렸다 — 서버와 맞대지 않았고 숫자를 지어냈다).
- 기준선: `tools/economy_sim/stats_today.py` = 지금 서버의 하루 셈(`economy.points_day_net`) — 장면 `17-stats-baseline.sql` 과 744 경우 0.1 SUP 안(CI). 서버 셈을 바꾸면 함께.
- 5판 모형 `tools/economy_sim/stats_v5.py`(`--check` · `--fit`): 굽이 넷 모두 τ = 만렙 포인트의 20% · 한계 B 와 뽑은 효율 × K 는 등급마다 "만렙 하루 · 레벨 올리는 값 = 지금"으로 맞춘 값(`stats_v5_fit.txt`).
  행운은 끝을 등급마다(40 ~ 100) · 줍는 상자 · 수리는 그 신발 등급의 값.
- **사용자가 정함**(문서 6장): 해결 넷 모두 좋음 · Lv1 에너지 20분 · 높은 등급 만렙 "달린 만큼" · 행운 등급별("에픽 이상은 다르게").
  짧게 달리면 효율 몰빵인 것은 막지 않는다(굽이가 "올라가면 고루"를 만든다). 굽이는 서버에 아직 없다(지금은 곧게 오름).
  에픽 이상 행운(9장 제안): 조각 · 상자 대신 그 신발에 강화 경험치(소 300 · 중 600 · 대 3,100, 만렙이면 가방의 경험치 병) · 수리권 = 그 신발 가득 수리(`LOOT_OF`).
  상급 상자(사용자 "나중엔 쓸모없다") · 수명 회복(피니시 수리비 83 ~ 105% 를 메워 소각이 무너짐)은 버렸다.
  10장(두 번 굴림 · 나눔) · 11.3 ~ 11.6(황금 구간) · 12장(아홉 가지)은 사용자 "별론디?" · "너무 지저분한디"로 걷어냈다(견준 기록 · 모형 `luck_tiers.py` · `luck_catalog.py`).
  남는 것: 11.2 성장 — 신발은 달린 만큼 자란다(보상 걸음 × 0.163 × 3.1^(등급−1) 경험치, 피니시 만렙 1년 — `growth_luck.py`).
  **13장(지금 안)**: 모든 신발의 행운(기획서 그대로, 에픽 이상 줍기는 경험치) 위에 에픽 이상은 경험치 · 강화 효과 — ① 경험치 러닝(러닝 끝, 경험치 × 2 ~ 5) ·
  ② 강화 대성공(× 3 ~ 6, 지금 × 2) · ③ 보너스 포인트(레벨업, + 1 ~ 4) · ④ 잠재 각성(레드라인부터 5레벨마다 가장 낮은 뽑은 값 + 10 · 15%) · ⑤ 한계 돌파(피니시 만렙 뒤 포인트 + 1, 상한 16).
  에픽 · 레전더리 3 · 레드라인 4 · 피니시 5개(사용자 "일단 오케이"). SUP 를 바로 찍지 않는다. 모형 `tools/economy_sim/luck_forge.py --check`(성장도 이것 — growth_luck.py 는 11장 기록).
  **13.6 점검**: 경험치 걸음 ≠ 서버 보상 걸음(에너지 안 · 닳기 전 · 경로 확인 · FLAGGED 0) · ② · ③ · ④ 의 Λ 는 그 레벨에 들어선 때의 값(다시 나누기 꼼수) ·
  만렙 뒤 달리기 경험치는 피니시 ⑤ 만, 병은 줍기에서만 · 대성공은 제 값에만(등급별 설정 묶음) · ④ 는 효율 · 내구도 · 착화감 · 크루 행운은 함께 달린 사람으로(0120 방식) ·
  크루 러닝은 ① 없음. **정함**: 성장 속도 = 피니시 만렙 1년(pace 목표를 13.3 표로) · 만렙 힘은 0포인트 기대 몫만큼 기본(B · K)을 낮춰 맞춘다.
  에너지가 따르는 신발 → 사용자 "계정 자체의 레벨" → "복잡하게 하지 마 · 걸음 수로 · 좋은 점도" → **14장 러너 레벨 — 만듦(서버 0121, 맨 위 절)**: 1만 걸음(러닝의 경로 확인 걸음 —
  에너지 뒤 · 크루도, FLAGGED 빼고 · 하루 48,000)마다 1레벨 · 최대 30 · 레벨마다 하루 에너지 + 2분(20 → Lv21 60분) · 보통 상자 1 · 5레벨마다 상급 상자 · Lv10 · 20 · 30 배지.
  신발 레벨은 포인트 · 성장만. 지금 쓰는 사람은 하루 에너지 10 아래로 안 내림. 지난 걸음으로 채운 레벨에도 상자(사용자 "줘").
  남은 것(7장): 손상 세부 → 레벨 속도 · 불변식 다시 → 서버 0121(꺼 둔 채) · 앱 → 켜기.

사용자 "스텟 대격변도 생각해야 · 무조건 효율이 최고로 만들면 안 돼" — 0119(아래 절)를 올린 뒤 나온 방향. **아직 만들지 않았다.** 정해진 것:
- 닳은 뒤 적립은 **11 ~ 15%**(0119 의 30% 대신) · 0% 신발로 출발하면 **(50 − 레벨)% 로 손상** — 손상은 그 러닝이 끝난 뒤 적용, 손상된 신발은 100% 수리 전까지 적립 0% · 달릴 수 없음(수리하면 풀림). 출발 전 안내문.
- 하루 에너지는 레벨에 따라(포인트 없이 달리기 기준 **Lv1 약 20분 → 만렙 약 60분**) — 0119 의 "10 고정"을 대신한다.
- 능력치 넷: **효율**(걸음마다 SUP) · **내구도**(신발 + 에너지가 오래 감 · 수리비 — 예전 착화감의 에너지 절약을 합침) ·
  **착화감**(최종 SUP +%, 신발 상태가 좋을수록 많이 · 상한) · **행운**(새 능력치). 능력치에 부작용은 없다(0119 의 "효율 포인트 → 빨리 닳음 · 에너지"는 뺀다) —
  대신 **한 능력치에 많이 넣을수록 포인트 하나의 효과가 준다**(어림 모형: 효율 몰빵은 최선의 65 ~ 87%).
- 행운: [docs/luck-spec-2026-11-21.md](docs/luck-spec-2026-11-21.md) — 출발 · 달리는 중 에너지 5 마다(줍기 — 소 · 중 · 대, 연쇄) · 보상 받을 때 확률로, 흐름 · 꾸준함 · 아깝다 게이지.
  보상 행운은 퍼센트(+40%)와 고정 SUP 두 가지를 따로(고정은 % 를 다 계산한 뒤 그대로 더한다). **클로버는 아직 넣지 않는다** · 신발마다 행운 성향은 나중.
  **크루 러닝에서는 확률이 아니라 늘 발동**(사용자 안): 출발 전 크루 전체 효율 · 착화감 +N% · 끝난 뒤 고정 SUP — 함께 출발한 사람들의 행운 합 · 인원 · 크루 레벨로 커진다(기획서 7.5장, 열린 검토 셋).
  숫자는 `python3 tools/economy_sim/luck_model.py`(`--check` 는 기획서 9장의 설계 목표 — `value()` 의 상자 · 수리 값은 인자로, 기본은 레어 가운데). 대격변을 켜는 차례(앱 먼저 → 서버 스위치)는 15.1.
- 남은 것: 위 문서의 1 ~ 7단계를 하나씩 → 사용자 "진행" 뒤에 서버 · 앱. 사용자는 한 번에 하나씩, 구체적인 수식 · 숫자로 보고 싶어 한다. 크루 능력치 합치기는 정함(8 : 2 — 효율은 0120 에서 만듦).

## 최신 — 경제의 뿌리 고침: 내구도 요율 · 능력치 조율 · 통의 굽이 · 에너지 (2026-11-21, 서버 0119 · PR #210 에 함께)

[docs/economy-roots-2026-11-21.md](docs/economy-roots-2026-11-21.md)(찾은 것 · 뿌리 · 만든 것 8장 · 추천안과 다른 곳 8.3) · [서버 ↔ 앱 약속](docs/economy-roots-contract-2026-11-21.md) —
사용자 "뿌리를 뽑아버려야함 · 6번은 빼고" → "진행해 · 효율이 무조건 좋지 않게 스텟을 잘 조율". 문제 6(SUP 쓸 곳이 상자뿐)은 범위 밖.
- `record_session` 은 0123 이 마지막 정의다(맨 위 절 — 0119 는 0118 본문 + 닳은 구간 · 효율 배수 · 보상 걸음).
- 내구도는 문이 아니라 요율: 남은 내구도로 달린 걸음은 다, 그 뒤 걸음은 30%(`worn_rate`) — 0% 신발로도 출발 · 걸음은 다 센다(보상 걸음 = 경로로 확인된 걸음 모두, 크루도).
  닳은 구간의 걸음도 에너지는 그대로 쓴다(덜 쓰면 수리 없이 오래 걷는 쪽이 이득). 까닭 글 `신발이 다 닳은 뒤의 걸음은 일부만 적립했습니다`.
- 능력치 = 축 셋: **효율 = 버는 속도**(포인트 배수 u 만큼 신발이 빨리 닳고 에너지를 더 쓴다 — "1분마다 5"는 5 × u) · **내구도 = 한 켤레로 버는 양**(가득 수리비는 포인트와 상관없다) ·
  **착화감 = 하루에 버는 양**(하루 에너지는 레벨과 상관없이 10 — `energy_per_level` 0). 한 곳에 다 넣는 것보다 섞는 쪽이 남고, 달리는 시간에 따라 답이 갈린다(짧게 = 효율 · 길게 = 내구도 · 착화감).
  포인트 화면은 `sneaker_points_preview`(내 지난 14일 러닝 → "1포인트 = 하루 약 +N SUP" · 추천 배분), 5레벨마다 다시 나누기 한 번(+ 0119 를 올릴 때 모든 신발 한 번).
- 통은 레벨마다 Lv1 통의 30%씩 커진다(`forge_xp_level_growth` — 레어 만렙 24일 · 에픽 약 120일). 예전 앱의 확률 강화 성공률도 같은 굽이(`forge_base_permille` — 더 싸지 않게 3%p 낮춤).
- 되돌리기: 설정 여섯을 예전 값으로 두면 0118 과 똑같이 셈한다 — `worn_rate` 0 · `eff_wear_exp` 0 · `eff_energy_exp` 0 · `dur_repair_exp` 0 · `energy_per_level` 2 · `forge_xp_curve` "CLASSIC"
  (서버 검사의 예전 절은 모두 이 값으로 돈다 — 맨 위에서 맞추고 "경제의 뿌리(0119)" 절이 다시 켠다). 운영자 페이지 "경제"는 서른다섯 개(굽이 · 수리 세기는 SQL 창에서만,
  `worn_rate` 0.45 · `forge_xp_need` 3.2 · `forge_xp_level_growth` 0.33 까지 — 그 밖은 "수리가 늘 이득" · "예전 앱 강화가 더 싸지 않다"가 깨진다).
- 경제 숫자를 바꾸면(CI `test-sql.yml`): `python3 tools/economy_sim/check.py`(불변식 여덟 — 포인트 배분 넷 · 새 사용자 첫날 목표 · 수리하는 쪽이 늘 낫다 · 예전 앱 강화가 더 싸지 않다) ·
  `python3 tools/economy_sim/pace.py --check`(레어 24일 · 에픽 119일 ±20%) · `forge_xp_model.py --check` · `scripts/check-economy-twin.py`(앱 `StatRule.FALLBACK` = 서버).
  장면 `tools/together_sim/13-first-day-starter-shoe.sql` · `14-stat-points-value.sql`(한 곳에 다 넣기 vs 서버 추천) · 실제 사용 숫자 `tools/economy_sim/usage.sql`(SQL 창 · 읽기만).
- 앱: `StatRule` · `ShoeRules.stats`(`domain/EconomyV4.kt` — 서버에 `stats` 묶음이 없으면 `StatRule.LEGACY` 로 예전 글 · 예전 셈). 신발 수명 · 닳음 · 예상 적립은
  `RewardEconomy.shoeSessionReward` · `ShoeRules.lifeSecOf / wearOf / startLifeSec`(`domain/RewardEconomy.kt`) 하나로, 닳은 신발 글은 `walk/RunV4Lines.kt`(`shoeWorn*Text` · `shoeCheckLineText`),
  포인트 화면은 `domain/ShoePointsPreview.kt` · `ShoePointsPreviewApi`(서버에 함수가 없으면 칸을 숨긴다) · `ShoePointsSheet.kt`(값 · 수명 · "추천대로 나누기" · "처음부터 추천대로") ·
  `ShoeStatsV4.kt`(`lifeMinutes(shoe, 내구도, rules)` — 신발 화면의 "분"은 모두 이것). 글은 `economy_roots_run.xml` · `economy_roots_shoe.xml` · `shoe_info.xml` 의 `_v2`(4개 언어).
- 다시 나눌 때 남은 내구도는 같은 비율로 바뀐다(`sneaker_points_set` 0119 — 뺐다 넣어 공짜로 채우지 못하게). 독립 검토에서 나온 것 · 알고 둔 것(달린 시간은 앱이 보낸 값 · 크루 러닝 · 아주 느린 걸음)은 문서 8.5.
- **사용자 몫**: 공지에 0119 줄(기획서 8장 — 닳은 신발도 걸음은 센다 · 능력치 뜻 · 에너지 10 · 다시 나누기) · `energy_per_level` 은 실제 사용 숫자(`usage.sql`)를 보고 굳힌다(문서 8.4).

## 최신 — 강화 경험치 · 오늘의 보상 · 능력치 ⓘ 만듦 (2026-11-19, 서버 0118 · 새 판 30 · 1.21.0 · 폰 DB 판 23)

사용자 "fable 5.2가 써둔 문제 수정 기획서를 전부 반영해서 진행해" — [기획서](docs/forge-xp-daily-spec-2026-11-19.md)(기본값 모두 추천대로, 만든 것 · 다른 점은 10장) ·
[서버 ↔ 앱 약속](docs/forge-xp-daily-contract-2026-11-19.md) · 설계 · 전수 점검 [docs/forge-xp-daily-2026-11-19.md](docs/forge-xp-daily-2026-11-19.md). 함께 뛰기 고침(PR #209)은 먼저 합쳤다(29 · 1.20.1).
- **`record_session` 은 0123 이 마지막 정의다**(맨 위 절 — 0118 은 0117 본문 + 보상 걸음 · 같은 경로 검사를 모든 계정으로 · 기록한 뒤 `economy.goal_settle`) — 다시 고칠 때 0123 을 복사한다.
- 강화(새 앱): `forge_xp_materials` · `forge_xp_quote` · `forge_xp_add` · `forge_xp_result` · `my_shoe_xp` — 통 `market_sneakers.forge_xp`(일반 1켤레값 = 1,000점), 실패 없음 ·
  대성공 · 물려줌 · 닳은 몫은 설정(`forge_xp_*` 여덟). 예전 앱은 예전 강화 그대로, 재료만 내구도 가득(`forge_material_min_durability` 100). 만렙이 되면 통은 0(트리거).
- 오늘의 보상: 상자 · 목표 · 연속 · 스텝 서지는 **보상 걸음**(`walk_sessions.reward_steps` — 경로로 확인된 걸음. 0118 은 신발 내구도가 남은 동안 · 크루는 공용 체력 몫만 셌고 0119 부터 모두 센다) 하나로.
  그 날의 목표 `economy.goal_days`(바꾼 목표는 다음 날부터, 오늘 보상 걸음이 0 이면 오늘부터 · 4,000 ~ 20,000 · 500 단위 · 새 계정 6,000). 목표 보너스는 러닝을 기록할 때 서버가 바로.
  되돌리기는 SQL 창에서 `reward_steps_rule = '"OLD"'`(상자는 적립 걸음 · 목표는 경로 걸음).
- 앱: 강화 화면 `ShoeUpgradeScreen.kt`(경험치 막대 · 재료 줄 · 남는 신발 넣기 · 아까운 재료 확인 — 서버에 0118 이 없으면 예전 강화) · 도메인 `ShoeForge.kt` · `ForgeXpApi` ·
  홈 보상 막대 `HomeScreen.kt` `RewardsHero`(눈금은 서버 `ticks`) · `domain/DailyRewards.kt` · `DailyRewardsApi` · 새로 받은 것 알림(채널 `daily_rewards`) ·
  신발 카드 · 상세의 "다음 레벨까지 %" · 능력치 ⓘ(`ShoeDetailBars.kt` · `ShoePointsSheet.kt`). 글은 `forge_xp.xml` · `daily_rewards.xml` · `shoe_info.xml`(4개 언어).
- 검사: 서버 검사 "강화 경험치 · 오늘의 보상(0118)" · `python3 tools/economy_sim/forge_xp_model.py --check`(CI — 모형 = 서버) · `check.py` 불변식 다섯(닳은 재료) ·
  `scripts/check-economy-twin.py`(강화 · 목표 값). 검사 · 모의 실험의 경로는 사람마다 경도를 0.5m 안쪽으로 달리한다(같은 경로 검사가 모든 계정끼리 맞대어 보므로).
- 올리기 전에 태운 신발로 달린 러닝은 그 신발 값으로(닳음 · 거리는 남기지 않음). 운영 알림 `REWARD_RULES`(예전 앱에도 — 링크 `run`, 사람마다 한 번).
- **사용자 몫**: 배포 전에 공지(기획서 8장 — 상자는 밖에서 · 닳지 않은 신발로 · 목표 4,000보부터 · 다음 날부터 · 강화는 새 판부터 경험치) ·
  배포 뒤 push-send 를 다시 올리고 `select admin_notice_send('REWARD_RULES');` · 1.21.0 AAB 는 테스트 APK 로 며칠 본 뒤.

## 최신 — 함께 뛰기 점검 19건 · 모두 고침 (2026-11-18, 서버 0117 · 새 판 29 · 1.20.1)

[docs/점검-2026-11-18-함께뛰기.md](docs/점검-2026-11-18-함께뛰기.md) — 사용자 "함께뛰기쪽 … 샅샅히 뒤져봐" → "심각성별로 봐봐" → "전부수정해". 장면 검사 `tools/together_sim/run.sh`(실제 서버 규칙, 로컬 Postgres).
- **`record_session` 은 0123 이 마지막 정의다**(맨 위 절 — 0117 위에 0118 보상 걸음 · 0119 닳은 구간) — 크루 러닝을 올릴 때 서버가 세지 못한 달린 시간(앱 달린 초 − `active_sec`)만큼 공용 체력을 쓰고 모자라면 적립에서 뺀다(먼저 올린 사람부터) ·
  경로 없는 러닝 상한 96 을 크루 러닝도 함께 · 번개 보너스는 글 하나에 한 번. 다시 고칠 때 0123 을 복사한다.
- 방: `party_for` 창 출발 −2분 ~ +3분 · 카운트다운 중 `party_leave` 는 오늘 크루 러닝을 돌려준다 · `party_start` 푸시 `PARTY_STARTED` · `PARTY_MISSED`(push-send 를 손으로 다시 올린다) ·
  `party_state` 거절은 `room_started` · 내보냄 · `room_closed` · 번개 대기실은 모이는 시각 60분 뒤 `flash_lobby_closed`, 정원은 글의 정원 · 달리는 중 해산 `crew_running` · 계정 삭제는 진행자를 넘긴다.
- `crew_run_live` 에 `ended_at` · `reward_until` — 혼자 남아 서버가 끝내면(R06 그대로) 앱이 1분 동안 소리 · 진동 · 알림(채널 `crew_run_alert`)으로 알리고 그때 멈춘다.
- 앱: 출발은 러닝이 실제로 켜진 뒤에만 러닝 화면(못 켜면 돌려받고 나옴 — `PartyRunStartHost`) · 돌려받기는 앱 범위에서 다시 시도 · 이 폰이 달린 방은 `CrewRunLedger`(`crew_run_beats` 기록)로 가린다 ·
  모임 러닝을 먼저 올린다(`GROUP_UPLOAD_HOLD_ATTEMPTS`) · 크루 결과는 확정 전 숫자 없음 · 문구는 `together_lobby_fix.xml` · `together_run_fix.xml`(4개 언어).

## 최신 — 경제 4판: 능력치 지수 · 등급별 레벨업 · 운 · 수리 · 상자 · 운영자 (2026-11-18, 서버 0116 · 새 판 28 · 1.20.0)

[docs/economy-v4-2026-11-18.md](docs/economy-v4-2026-11-18.md) — 사용자 "전부 진행해"(점검 [docs/점검-2026-11-18-경제-흐름.md](docs/점검-2026-11-18-경제-흐름.md) · 설계 [docs/shoe-stats-boxes-2026-11-18.md](docs/shoe-stats-boxes-2026-11-18.md) 3판 + 운).
- 능력치는 지수(100 = 기준): 같은 등급 안 100 → 180 · 등급마다 효율 × 1.5 · 시간 × 1.35(일반 22 ~ 40분). 저장은 그대로 `efficiency_bps`(적립 +bps) · `comfort_bps`(에너지 절약 bps).
  레벨마다 포인트 2 · 3 · 4 · 5 · 6 · 8 · 5레벨마다 보너스 + 내구도 가득 + 상급 상자, 포인트 1 = 뽑은 값의 +1.0 ~ +1.8%. SUP 레벨업(`sneaker_upgrade`)은 닫음.
- 걸음당 SUP = 설정 `points_per_step`(0.0118), 수리비 = 신발 효율에 비례(`repair_share` 0.45), 운(보상 0.7 ~ 1.3 · 닳음 0.667 ~ 1.444, `record_session` 이 `reward_luck` 을 돌려준다),
  48시간에 한 번 무료 수리, 상한 · 에너지로 빠진 몫은 닳지 않음, 에너지 최대치는 가진 신발 중 최고 레벨, 부스터 판매 멈춤, 상자(출석 1 + 러닝 2 + 40 SUP · 상급 주간 · 7일 연속 · 레벨 · 600 SUP).
- **`record_session` 은 0123 이 마지막 정의다**(맨 위 절) — 다시 고칠 때 0123 을 복사한다. 0022 · 0059 · 0066 의 표 검사는 4판으로 옮긴 뒤 건너뛴다(다시 배포할 때 옛 식으로 막지 않게).
- 경제 숫자를 바꾸면: `python3 tools/economy_sim/check.py`(CI — 운이 가장 나쁜 날에도 걸어서 남는다 · 강화하면 덜 남지 않는다 · 새 사용자 수리 · 갈아 신어도 에너지),
  `python3 scripts/check-economy-twin.py`(앱 `ShoeRules.FALLBACK` = 서버). 설정은 운영자 페이지 "경제" 탭에서도 바꾼다(열아홉 개 · 늘 키를 한 번 더).
- 예전 스토어 판(v1.17.1)이 부르는 함수 162개는 `supabase/tests/store_app_functions.txt` 로 서버 검사가 맞대어 본다 — 새 판을 스토어에 올리면 그 판으로 다시 만든다.
- 운영자 페이지: 바로 적용(아이템 없이 내구도 가득 · 에너지 되돌리기 — 예전 판에도) · 경제(현황 · 설정) · 지급 때 예전 판 인원 경고. 앱은 동기화 때 판을 알린다(`app_client_report`, 스토어 번호 = versionCode % 1000).
- 앱: `domain/EconomyV4.kt`(규칙 · 지수 · 별 · 유형 · 상자) · `data/repo/ShoeRulesRepository.kt`(`ServiceLocator.shoeRules`) · `ui/screens/items/ShoeStatsV4.kt` ·
  상자 `ui/screens/gacha/BoxShop.kt` · `BoxSheets.kt` · 운 `domain/RunLuck.kt`(폰 DB 판 22 `rewardLuck`). 화면은 문서 "앱 화면".
- 2026-11-18 운영 DB 에서 모든 신발 내구도를 한 번 가득 채웠다(SQL 창). 2026-11-20 또 한 번(`admin_audit` 의 `durability_reset_sql` —
  조건은 운영자 페이지 "바로 적용 › 내구도 가득"과 같다: 가진 · 앱 안 신발만).

## 최신 — 새 판 1.19.0(27) · 매물 거두기 · 업데이트 보상 · 초대 코드 하루 1 · 운영자 보안 (2026-11-18, 서버 0112 · 0113 · 0114)

- 스토어 판 versionCode 27 · versionName 1.19.0(26 · 1.18.0 은 스토어용 파일을 만든 적이 없다 — 마지막 Release AAB 는 v1.17.1). → 경제 4판에서 28 · 1.20.0 으로 올렸다(27 은 AAB 로 만들었을 수 있어).
- **0112** 배포 때 한 번: 열린 매물 · 입찰을 모두 거둔다(`economy.market_reclaim_20261118`) · 2026-11-18 00:00 KST 전에 **코드로** 들어온 사람
  (`access_grants.source = 'CODE'`, 거둔 권한 · LEGACY · ADMIN 빼고)에게 무료 뽑기 +5 · 상급 뽑기 선물 +1(`draw_grants` kind `GIFT` — 지갑 없이 쓴다,
  상급 뽑기는 GIFT 먼저). 스토어 판도 GIFT 가 있으면 상급 뽑기 칸이 보인다(지갑 · 체인 말 없이). 알림은 **보내지 않았다** —
  `select admin_notice_send('MARKET_RECLAIMED');` · `select admin_notice_send('UPDATE_REWARD');`(새 판이 나간 뒤, push-send 를 먼저 다시 올린다).
  0042 의 kind 검사는 `not valid` 로 바꿨다(다시 올릴 때 GIFT 줄에 막히지 않게 — 0112 가 마지막 목록으로 다시 건다).
- **0113** 사용자 베타 초대 코드는 하루 1개 · 지난 168시간에 3개(`access_user_daily_codes` · `access_user_weekly_codes`), 앱은 `access_code_issue_v2`.
- **0114** 운영자 페이지: 키로 로그인 → 세션(8시간 · 30분 쉬면 끝) · 키 기한 30일(`ops_key_new('이름', 일수)`) · 로그인 잠금(한 곳 5번 · 전체 30번 / 10분) ·
  큰 일(전체 · 200명 넘게 지급, 3배 이상 · 48시간 넘는 이벤트, 되돌리기)은 키를 한 번 더 · 키마다 하루 5,000개. 가장 센 문은 Cloudflare Access(사용자가 대시보드에서 —
  docs/items-2026-11-17.md "운영자 페이지 보안"). 거절은 `{ok:false, code}`(잠금 기록이 남게).
- 체인 기록 현황(공개 탐색기): [docs/체인-기록-현황-2026-11-18.md](docs/체인-기록-현황-2026-11-18.md) — 664건 · 모두 성공. 하루 걸음 기록이 0 이던 까닭은 앱이 `steps_sync` 를 부르지 않아서 — 1.19.0 부터 동기화 때 · 목표를 채운 순간 어제 · 오늘을 올린다(`DailyStepsUploader`, 바뀐 날만 · 계정마다).
- SQL 창에서는 `admin_economy_set` 이 거절된다(로그인 운영자만) — 설정은 `update public.economy_settings …` 로 바꾼다.

## 최신 — 버그 점검: 아이템 · 거래소 고침, 나머지는 목록 (2026-11-17)

[docs/점검-2026-11-17-버그.md](docs/점검-2026-11-17-버그.md) — 사용자 "그외에 버그찾아봐". 여섯 갈래(신발 · 러닝 · 크루/번개 · 아이템 · 거래소 · 계정/푸시/커뮤니티).
- **고친 것은 PR #206 의 코드만**(아이템 · 거래소): 거래 멈춤 거절 코드 22023(55000 은 HTTP 500 — 앱이 "연결 끊김"으로 읽는다) · 예전 시세판에 모델 입찰 안 섞기 ·
  "보유"에서 태운 신발 빼기 · 즉시 판매는 팔러 온 켤레(`sellNowPick`) · 러닝 아이템은 점검에서 "출발"을 누른 그 출발에만(`ItemsRepository.arm` · `clearPicks`) ·
  이미 켜진 배수보다 크지 않은 배수 아이템은 못 고름(`RunItemPicks.covered`) · 운영자 페이지 요청 번호는 보낸 내용에 묶기.
- **나머지 24건도 같은 날 고쳤다**(사용자 "전부수정해", 서버 0109 크루 · 번개 · 0110 신발 · 0111 초대 코드) — 고친 방식은 문서 "모두 고쳤다".
  `record_session` 은 0110 이 마지막 정의다(0109 의 `party_for(사람, 시작, 끝)` 호출 포함) — 다시 고칠 때 0110 을 복사한다.
  푸시 첫 스위치는 "모든 푸시 알림"(끄면 나머지 흐리게) — 8번은 화면을 사실대로 바꾼 것이고 서버 규칙은 그대로다.
- 서버 오류 코드: 앱에 까닭을 보일 거절은 22023 · 23514 · 42501(4xx). `55000` · `P0002` 는 PostgREST 가 500 으로 보내 앱이 "다시 시도"로 읽는다.

## 최신 — 거래소를 도감 모델 단위로 · 팔 수 없는 까닭 · 거래 멈춤 (2026-11-17, 서버 0107 · 0108 · 폰 DB 판 21)

[docs/market-by-model-2026-11-17.md](docs/market-by-model-2026-11-17.md) — 테스터 "판매 누르면 딴 거로 연결"(타비 스플릿 토 조거 → 플레어 시프트).
- **거래는 멈춰 있다**(사용자 "판매하기 버튼도 비활성화 · 거래 하면 안 돼"): 서버 설정 `market_trading_enabled` = false(0108 — 새 매물 · 입찰 · 체결 거절, 거두기는 됨,
  예전 앱도 막힘) + 앱 `MarketFeature.TRADING = false`(판매하기 · 거래 버튼 막고 "지금은 거래를 쉬고 있어요"). 다시 열 때는 둘을 함께.
- 도감 모델이 있는 신발은 모델 번호 하나가 한 장(`ModelKey.ofModel` · 길 `…&model={model}`). 새 앱은 `market_quotes_v2` · `market_asks_v2` · `market_bid_book_v2` ·
  `market_my_bids_v2` · `market_my_trades_v2` 를 읽고 모델 입찰은 `market_bid_model`. 예전 자리는 모양을 바꾸지 않는다(예전 앱 · setup.sql 다시 올리기).
- 팔 수 없는 까닭은 `Sneaker.sellBlock`(서버 값) — 무료 뽑기 신발은 "이 신발로 N km 더 달리면 팔 수 있어요"(`kmRun` · `lockKm`, 폰 DB 판 21).

## 최신 — 러닝 중 음성 코치 설계 (2026-11-17, 설계만 · 앱 코드 없음)

[docs/run-voice-coaching-2026-11-17.md](docs/run-voice-coaching-2026-11-17.md) — 사용자 "규칙 기반 음성 안내로" · "아주 정교하고 실제로 도움이 되는 코칭 방법을 설계".
- 규칙은 `tools/coach_sim.py`(참조 구현 + 가상 러닝 24장면 검증, `--check` 는 기준 미달이면 1). 앱을 만들 때 `domain/runcoach/` 가 같은 값 · 같은 차례를 따른다 — 값을 바꾸면 둘을 함께.
- 뼈대: 적게 말한다(분당 0.2 ~ 0.4번 · 같은 조언 셋까지) · 내 기록이 기준(평소 페이스 · 가장 긴 러닝 · 가장 빠른 1km) · 오늘의 한 가지 · 러닝 뒤 코치 한마디.
- 페이스는 순간 값이 아니라 **목표로 달리는 가상의 러너와 벌어진 거리**로 판단한다(문턱 12m 또는 GPS 오차 × 4, 오차 12m 넘으면 페이스 조언 쉼) —
  제 페이스 러너에게 틀린 조언 2% 이하(1분 페이스 방식은 16 ~ 100%). 목표를 이룬 뒤에는 구간 · 경고만, 끼어드는 것은 과속 경고뿐.
- 고른 기본값(사용자 결정 전): 이어폰을 꽂았을 때만 저절로 · 수준 "보통" · 혼자 + 크루 · 목표는 없음이 기본(`goalKm` 기본 5km 는 목표로 치지 않는다) · 폰 음성 엔진.
  서버가 확인하기 전 SUP 금액은 말하지 않는다.
- 앱에서 함께 고칠 것: 걸음 센서 시각(`StepTracker`) · 구간 시각 사이에서 재기(`withAutoLaps`) · 위치 오차와 나이 넘기기 · 폰 DB 다음 판(22) `coach_runs` · 매니페스트(TTS · 진동).
  켜기 전에 debug · qa 그림자 모드로 실제 러닝에서 다시 잰다(문서 "검증의 한계").

## 최신 — 아이템 · 운영자 페이지 · 보상 이벤트 (2026-11-17, 서버 0106)

[docs/items-2026-11-17.md](docs/items-2026-11-17.md) — 사용자 "지급하고 싶을 때 쉽게 · 알람도" · "운영자 페이지 — 24시간 보상 2배도 설정" · "출발 전에 고르기 · 같은 종류는 겹쳐서 못 쓴다".
- 아이템 다섯: 러닝 부스터(× 1.5) · 보상 2배권 · 에너지 드링크(절반) — 출발 전에 골라 그 러닝 1회, 내구도 초기화권 · 하루 할당량(= 하루 에너지) 초기화권 — 바로.
  값은 `economy.item_kinds`(배포 없이 바꾼다). 가방 `public.user_items`, 앱 함수 `items_me` · `item_use` · `run_items_use(러닝 시작 시각, 종류들)`.
- 적립 배수는 겹치지 않는다 — 24시간 부스터 · 보상 이벤트 · 러닝 아이템 가운데 가장 큰 것 하나(`economy.run_reward_mult`, `record_session` 이 읽는다).
- 운영자 페이지 `web/ops/`(`stepupcrew.com/ops/`, 키 `economy.ops_key_new` — 해시만 서버에): 아이템 지급(이메일 · 최근 7일 · 전체, 푸시 `ITEM_GRANTED`, 되돌리기) ·
  보상 이벤트(`economy.reward_events` — 그 시간에 시작한 러닝 적립 × N, 푸시 `REWARD_EVENT`). 기록은 `admin_audit`.
- 앱: 하단 탭 다섯(러닝 · 함께 뛰기 · 신발 · **아이템** · 내 정보, 길 `bag` — `items` 는 예전 보관함 길) · `BagScreen.kt` · 출발 전 점검의 아이템 고르기
  (`ItemsRepository` — 러닝이 켜질 때 시작 시각에 묶고, 못 보냈으면 올리기 일꾼이 러닝보다 먼저). 푸시 링크 `bag` · `run`. 문서 "앱".
- push-send 는 손으로 다시 올려야 새 푸시가 간다. 아이템 종류를 더하면 서버 표 · 운영자 페이지 · 푸시 문구 · 앱(`ItemKind` · 그림 · `items_bag.xml`)을 함께.

## 최신 — 홈페이지 안드로이드 앱 출시 (2026-11-16)

사용자 "안드로이드 앱이 나와서 홍보" — 첫 화면 영상은 `LUJnsoDJ1QA`(StepUP Official VIDEO, 표지 `assets/video/stepup-official-poster.jpg`), 영상 양옆에 Google Play 받기 카드
(`.film-row` · `.dl-side` — 왼쪽 도시 러닝 사진 + 앱 아이콘, 오른쪽 바다 사진 + 신발, 900px 아래는 영상 밑 버튼 한 줄 `.dl-mobile`).
**출시 이벤트 = StepUP 타워 게임**(사용자 "안드로이드 이벤트 누르면 그 게임으로"): 머리 줄 칩 "NEW 안드로이드 앱 출시 이벤트"와 영상 위 흰 띠의 큰 버튼
(`.banner-game` "출시 이벤트 🏆 StepUP 타워 도전하기")이 `/lab-mja9j66fef/`(utm_campaign=android-launch)로 간다 — 아래 타워 · 레이스 절의 "홈 링크 없음"을 대신한다.
타워 화면은 간단하게(사용자 "미니멀하게 다"): 첫 화면 한 줄 설명 · 규칙 한 줄 · 오늘의 도전 / 연습 · 순위 · 🎨(꾸미기는 오른쪽 위), 자세한 규칙은 `#rules` 창, 닫기는 모두 ✕, 꾸미기는 넷(`LOOK_MAIN`) + 더 꾸미기, 테스트 딱지 없음.
띠 문구는 출시 문구, 띠의 사전 등록 버튼은 CSS 로 숨김(`waitlist.js` 가 그 버튼을 만지므로 지우지 않는다). 머리 줄 · 마지막 화면의 사전 등록은 그대로(타워 게임 참가가 사전 등록 이메일).

## 최신 — 11.11 워킹데이 당첨자 발표 (2026-11-11, 서버 0102)

[docs/walkingday-2026-11-05.md](docs/walkingday-2026-11-05.md) "당첨자 발표". 검토 페이지 「당첨자 발표」 탭에서 초대 순위 11명 채우기 → 「추첨하기」(브라우저에서 — 무릎보호대 5 걸음 인증자 1인 1회, 빼빼로 95 사이트 + SNS 응모권 가중) 또는 붙여 넣기 →
저장(`walkingday_review_winners_set` — 1인 1경품 · 자리 수 · 오타 이메일은 서버가 거절) → 「페이지에 발표」. 이벤트 페이지는 지금 순위 위에 가린 이메일 카드(`walkingday_winners`, 발표 전엔 아무것도 안 나간다).
끝나면 `truncate economy.walkingday_winners`(번호 지울 때 함께).

## 최신 — 미니게임 2판 StepUP 타워 (2026-11-13, 서버 0104) · 공개 전 내부 시험

[docs/game-tower-2026-11-13.md](docs/game-tower-2026-11-13.md) — `web/lab-mja9j66fef/`(아래 레이스를 대신한다, 홈 링크 없음 · noindex). 나선 탑 다섯 구간 · AI 15명(성격 일곱) · 혈압 요소(안쪽으로 떨어지면 아래층부터).
사전 등록 이메일로 참가, 하루 1판(00시 KST) + SNS 링크마다 1판(하루 3) · 부활 1번 · 8분. 점수는 `tower-rules.js` = 서버 `economy.tower_score`(`web/test/tower.test.js`).
효과는 `fx.js`(알갱이 · 고리 · 의성어 · 폭죽), 꾸밈은 `decor.js`(InstancedMesh — 관중 · 전구 · 관람차 …), 새 장애물(범퍼 · 끈적이 · 가속 · 점프대 · 벨트 · 대포 · 바나나)과 AI(궤적 예측 · 줄 고르기 · 실력)는 문서 "밤 2". 구간 길이 · 높이는 규칙과 같게 — 바꾸면 서버도.

## 최신 — 홈페이지 미니게임 StepUp 레이스 (2026-11-12, 서버 0103)

[docs/game-race-2026-11-12.md](docs/game-race-2026-11-12.md) — **공개 전 내부 시험**(2026-11-13 사용자 "홈페이지에 공개하면 안 돼, 우리만 테스트"): `web/lab-mja9j66fef/`(홈 링크 없음 · noindex · 예전 `/game` 은 홈으로 302). 공개하기 전에는 홈에 링크를 달지 않는다. 3D 장애물 달리기 예선 → 준결승 → 결승(고스트 사이 통과 자리),
결승 완주 시 세 판 합계가 순위표(`race_start` · `race_finish` · `race_board` — 서버 시각보다 짧은 기록 · 판별 하한 거절, 기기마다 최고 하나).
원본 `web/lab-mja9j66fef/game-src.js` → `npm run build:game` → `lab-mja9j66fef/game.js`(three.js 묶음, 둘 다 커밋). 난이도는 `ROUNDS[].cut`, `/lab-mja9j66fef/?dev` 로 물리를 화면 없이 돌려 본다.

## 최신 — 앱 UI 피드백 4건: 흰 테두리 · 함께 뛰기 흐름 · 수리 앞으로 · 아이템칸 (2026-11-07)

[docs/redesign/ui-feedback-2026-11-07.md](docs/redesign/ui-feedback-2026-11-07.md) — 클라이언트 "흰색 덧 붙히기 · 함께 뛰기 다시 플로우짜기(특히 이야기탭) · 신발 수리 버튼 앞으로 · 아이템칸 생긴다는 가정하에 디자인".

- 흰 테두리: `StepUpUi.kt` 의 `Modifier.stepUpRim(shape, RimKind)` 하나로 버튼 · 카드 · 사진 · 묶음 목록 · 원 버튼에 둘레 선(다크 흰색, 화이트블루는 흰 카드에 옅은 남색 · 파란 버튼과 사진은 흰 선을 안쪽으로). 끄기는 `StepUpUi.RimOn`.
  비활성은 선 없음, 이미 테두리가 있는 곳은 바꾸기(두 겹 금지). 구분선은 `hairline`(예전 #292E37) — 아래 10-25 절의 "번지는 빛 · 테두리 없이"를 대신한다.
- 함께 뛰기: 세그먼트 **모집 중 · 이야기 · 크루**, 머리 연필 없음(지도 · 크루 채팅 원 — 채팅은 크루가 있을 때만), 쓰기는 세그먼트마다 아래 주 버튼 하나(함께 뛰기 만들기 · 이야기 쓰기 · 크루 모집하기).
  이야기는 지역 줄 → 범위 시트(안에 지역 변경), 크루 밖 글쓰기는 번개러닝만(자유 · 꿀팁은 크루 게시판), 크루 칸 맨 위 "내 크루", 명함은 누르는 곳 하나.
- 신발 수리: 신발 탭 보조 버튼이 "수리하기"(그 화면에서 수리 시트, 보관함은 위 글자 탭), 상세는 내구도 칸 옆 "수리하기"와 신은 신발이 닳았을 때 주 버튼 "수리하기". 강조 기준 `repairUrgent`(출발 전 점검과 같음).
- 아이템칸: 신발 상세 능력치 아래 잠긴 칸 셋(`ShoeItemSlots.kt`, `ItemSlots.OPEN = false`) — 서버 계약 전이라 아이템 · 숫자 없음, 누르면 안내만.

## 최신 — 11.11 워킹데이 이벤트 페이지 (2026-11-05)

`web/11events/`(원본 iinging747/stepup-walkingday — 정적, 날짜별 화면 자동) → `stepupcrew.com/11events/`. CSP 는 `_headers` 의 `/11events*`(인라인 스크립트 없음).
운영은 [docs/walkingday-2026-11-05.md](docs/walkingday-2026-11-05.md) — 서버 0090. 걸음 인증은 아무 걸음 앱 캡처(사용자 결정) — 제출 `/11events/proof`
(사전 등록 이메일만), 승인 `/11events/review`(검토 키 — 해시만 서버에), 합계는 제출된 걸음(대기 + 승인, 거절은 빠짐 — 0095)의 합을 페이지가 15초마다 읽는다(`walkingday_total`, 응모권은 승인 기준), 응모권은 검토 페이지 명단 탭.
QR · UTM 저장은 지금 그대로(사용자 "일단 ok"). SNS 게시물은 링크로 받는다(0093, `/11events/proof#sns` → 검토 SNS 탭 → 추첨기 SNS 명단 CSV). 내 초대 링크는 `/11events/proof#invite`(0094 `walkingday_invite_link`), `?ref=` 로 온 사람은 주 버튼이 사전 등록 그대로. 응모권 기준은 하루 1,111걸음(0097, 사용자 "응모권 많이 뿌리는게 목적" — 11,111 아님).
GA4(2026-11-07, 속성 'StepUp 웹' `G-3D42E2KKG1` — 앱 Firebase 속성과 따로): 워킹데이 페이지는 `11events/ga.js`(측정 ID 는 `assets/config.js` 의 `ga`), 홈페이지는 `web/ga.js` —
같은 ID · 운영 주소에서만 · 광고 기능 끔(`csp.test.js` 가 맞대어 본다). 이벤트 · 인플루언서 utm 규칙은 운영 문서 "2026-11-07 GA4". 개인 정보는 GA 로 보내지 않는다.
걸음 인증은 오늘 날짜만(2026-11-09, 서버 0101, 사용자 "날짜 지난거 입력 못하게") — 끄기는 설정 `walkingday_today_only` = false, 켜고 끌 때 `proof.js` 의 날짜 잠금도 함께.
전화번호(2026-11-09, 서버 0100): 세 탭 모두 휴대폰 번호(꼭, 친구 초대는 동의 칸도) → `economy.walkingday_contacts`(이메일 · 번호, 덮어쓰지 않고 모두 남김), 검토 페이지 카드 · CSV 에 보인다. 끝나면 `truncate`.

## 최신 — 남은 앱 문제 수정 · 스토어 판 26 (2026-11-04, 서버 0089)

- 신발: 러닝 시작 때 신은 신발 id 를 적어(`WalkSessionState.startSneakerId` · 폰 DB 판 20 `sneakerServerId` · 체크포인트 판 5) `record_session(p_sneaker)` 로 보낸다 —
  서버는 내 것 · 쓸 수 있는 신발이면 그 신발로 닳게 하고 아니면 예전처럼 신은 신발(0089, 옛 앱 호출 그대로). 서버에 0089 가 없으면 앱은 p_sneaker 없이 한 번 더 보낸다.
- 0 SUP 까닭: `record_session` 이 `verdict_reason` 도 돌려주고 러닝 기록 상세에 한 줄(`domain/RunVerdictReason.kt`, 서버 문구와 정확히 맞대어 본다 — 서버 문구를 바꾸면 함께).
- 크루 러닝: 앱이 뒤에 있을 때 출발하면 "크루 러닝이 출발했어요" 알림(`service/CrewStartAlert.kt`, 채널 `crew_start`) — 눌러 2분 안에 오면 출발.
- 번개 공유 링크 `stepupcrew.com/f/<id>`(App Links · web/_redirects → invite.html). 거래소의 v3 신발은 모델이 정해지지 않은 줄이면 등급만(`MarketShoeLook`).
- 수리 창: 아직 안 올라간 러닝이 있으면 한 줄 알리고 올린 뒤 다시 견적. 뽑기 업적은 서버가 확인한 모든 뽑기.
- 스토어 versionCode 26 · versionName 1.18.0.

## 최신 — 출시 전 점검 2차 13건 (2026-11-03, 서버 0087 · 0088)

- 크루 러닝 출발은 대기실 화면이 아니라 늘 떠 있는 `PartyRunStartHost`(StepUpRoot)가 한다 — 채팅을 보고 있어도 출발, 준비한 동안 화면 켜 둠.
  서버 `party_start` 는 15초 넘게 대기실에 묻지 않은 준비 인원을 빼고 센다(유령 인원 · 보너스 부풀리기 막기, 빠진 사람은 그날 다시 할 수 있다).
  방 열림 푸시는 크루마다 30분에 한 번 · 링크 `room/<crew>/<party>`. 크루 결과 보상 내역은 못 받으면 다시 묻는다(`NetworkWatch.back`).
- 푸시 링크: 댓글 `post/<id>` · 번개 `flash/<id>` · 방 `room/…` 로 그 화면이 열린다(`InviteLinks.PushTarget`).
- 잠금 화면 · 알림 거리는 앱 화면과 같은 기준(`RunNotificationText.km`).
- 스토어 판: 판매가 빈 거래소로 가던 것(신발 `factionId` 'NONE' 그대로) · Rabby 지갑 `<queries>` 본 매니페스트 · "민팅" 대신 "No." · 뽑기 업적 ·
  준비 안 된 지갑(GIWA) 숨김 · 상급 뽑기 안내 숨김 · 지갑 창 제목 "지갑 연결". 거래소 오류는 4개 언어(`MarketRefusal`), 등록 · 입찰 안내.

## 최신 — 베타 점검 수정 19건 (2026-11-03, 서버 0086)

사용자 "버그 · 편의성 쭉 점검" → "수정 진행". 계정 · 크루 · 러닝 세 갈래.
- 계정: 로그아웃 때 푸시 끊기(`PushRegistrar.unregister` → `push_unregister` · 토큰 지움, 로그인 안 했으면 받은 푸시 버림) · 프로필 사진 지움(`UserPrefs.clearAvatar`) ·
  폰 이름이 비면 서버 이름을 받아 온다(`EconomySync.pullNickname`) · 코드가 통과되면 푸시 · 잔고 · 올리기를 다시(`AccessGate.afterGranted`), 403 `access_required` 면 문을 다시 묻는다 ·
  로그인 직후 첫 답까지 불러오는 중(stage 5, 8초까지) · 코드 창 "다시 확인" · 베타 코드 복사 안내 · 공유 글에 받는 링크 · 붙여 넣은 글에서 코드만 · 알림 설정에서 권한 바로 묻기.
- 크루: 번개 참가자는 집결 뒤 60분까지 대기실(`Post.lobbyOpen`) · 함께 뛰기 탭 돌아오면 다시 읽기 · 글 삭제 확인 · 번개 주인은 "번개 취소" ·
  가입 결과 푸시 `CREW_DECIDED` · 신청 푸시는 `crew/<id>/requests` 로 신청 목록 · 크루 공유에 링크 · 크루 이름 검색(`CrewRules.matches`) · 전국이면 "넓히기" 숨김.
- 러닝: 달리는 중 신발 교체 막음(서버가 올릴 때 신은 신발로 닳게 하므로 — 근본 수정은 시작 신발을 서버로 보내기, 남음) · 결과 내구도는 동기화 뒤까지 예상값 ·
  신발 점검은 아직 안 올라간 러닝만큼 빼서 보인다(보기만) · 다 닳은 신발에 수리 링크(점검 · 결과). 남은 것: 러닝마다 0 SUP 까닭 보이기(서버가 verdict_reason 을 돌려줘야 함).

## 최신 — 베타 피드백: 프로필 이름 서버로 · 크루 목록 전국 기본 (2026-11-03, 서버 0084 · 0085)

- 프로필 이름은 폰(`UserPrefs.setNickname`)과 서버 `profiles.display_name`(`profile_name_set` — 16자 · 비면 '러너') 둘 다에 적는다 — 크루장 · 명단 · 대기실이 서버 이름을 본다.
  저장 때 `EconomySync.pushNickname`, 못 보냈거나 예전에 바꾼 이름은 동기화 때(`nickname_synced` = "계정:이름"). 로그아웃 · 계정 바뀜이면 폰 이름을 비운다.
- 크루 목록은 전국이 기본(`CrewRules.NATIONWIDE` = 0, 키 `crew_radius_v2`) — 범위 시트에서 전국 · 1 · 3 · 5km(내 주변). 가까운 순 정렬은 전국에서도 거리로.
- 베타 초대 코드(0079 접속 코드)는 입장만. 친구 초대 코드(0036, 추천 100 SUP)는 베타 동안 멈춤(서버 0085 `invite_enabled` = false — 새 입력 거절,
  앱 설정 줄 숨김 `InviteFeature.ENABLED`). 이미 입력한 사람의 첫 러닝 적립은 그대로. 사용자 계획: 오픈 베타 · 정식 오픈 때 베타 코드를 없애고 친구 초대를 다시 켠다(둘 다 켜기).

## 최신 — 보안 네 겹: 사람 확인 · CSP · 보안 감시 · Dependabot (2026-11-02, 서버 0083)

[docs/security-2026-11-02.md](docs/security-2026-11-02.md) — 사용자 "보안 4배 — 전부 진행". 1층(계정 2단계 인증 등)은 사용자 몫.
- 대기 명단 사람 확인(Turnstile): 워커 `/v1/waitlist/register`(attester/src/waitlist.js) → `attester_waitlist_register`. 키 전에는 꺼짐 —
  `TURNSTILE_SITE_KEY`(web/waitlist.js) · 워커 비밀 `TURNSTILE_SECRET` 을 넣은 뒤 `waitlist_require_turnstile = true`. 규칙 · 횟수 · 저장은 `economy.waitlist_register_core` 하나.
- CSP(web/_headers 홈 · 초대 · 약관): 인라인 `<script>` 를 고치면 해시도 — `web/test/csp.test.js`.
- 보안 감시 `.github/workflows/security-watch.yml`(한 시간마다 읽기만 → ~~이슈 `security-alert`~~ 2026-11-24 부터 메신저로만 — 맨 위 "공개 저장소" 절), Dependabot `.github/dependabot.yml`.

## 최신 — 대기 명단 등록 단단하게 (2026-11-02, 서버 0082)

11-02 13:05 ~ 13:20(KST) 공개 등록 API 에 자동 점검(example.com · XSS 흉내 @evil.com · 운영자 주소 대신 등록)이 들어왔다. 사용자 결정 "검사 강화 · 가짜와 운영자 주소 줄 지우기".
- 이메일 규칙은 서버 `economy.waitlist_email_ok` 하나(영문 · 숫자 · `._%+-`, 시험용 도메인 거절) — 홈페이지 `validEmail`(web/waitlist-core.mjs)이 같은 규칙. 바꾸면 둘을 함께.
- 같은 곳(IP 해시 — `economy.waitlist_client`, 원문 안 남김) 10분 6 · 하루 30(`waitlist_ip_per_10min` · `waitlist_ip_per_day`). 틀림 · 잦음은 예외 대신 `{ok:false, message}`(시도 기록이 남게).
- 그때 들어온 줄은 한 번만 지웠다(표시 `waitlist_cleanup_20261102` — 다시 배포해도 그 뒤 등록은 안 지운다).

## 최신 — 접속 코드 모달 · 로그인 약관 줄 빼기 · 스토어 판 지갑 주소 연결 (2026-10-29)

- 접속 코드는 로그인 화면(`LoginContent`) 위 가운데 모달(`AccessCodeScreen` → `AccessCodeModal`, 핸드오프 StepUP_AccessCode_Modal_HANDOFF):
  X · 뒤로 가기는 모달만 닫고(앱에 들이지 않는다), 구글 버튼이 다시 연다. 모달 밖 터치로는 안 닫힌다. 확인 중에 닫으면 답을 버리고 서버에 다시 묻는다.
- 로그인 화면 아래 동의 문구 · 이용약관 · 개인정보 링크는 뺐다(모든 판) — 약관은 설정 › 약관 및 정책.
- 스토어 판도 **지갑 주소 연결만** 한다(`BuildConfig.WALLET_LINK` · `WALLET_LINK_URL`, 사용자 "셀프 커스터디 지갑 연동은 VASP 아님") — 출금 · 보너스 뽑기 ·
  체인 줄 · 웹 지갑 페이지(`WALLET_URL`)는 여전히 `WEB3` 판에만. 지갑 화면은 연결 · 연결됨만(`linkOnly`). [docs/PLAY-STORE.md](docs/PLAY-STORE.md) 데이터 보안에 지갑 주소.

## 최신 — 접속 코드: 비공개 베타 · 공개 베타 (2026-10-28)

[docs/access-codes-2026-10-28.md](docs/access-codes-2026-10-28.md) — 서버 0079. 사용자 "closed beta 는 access code 로만 · open beta 는 사전예약자 중 일부 ·
코드 생성 · 차단 · 사용 여부 체크 · 코드로 들어온 사람이 하루 몇 개씩 발행".
- 문 `access_mode`: OPEN(기본) · CLOSED_BETA · OPEN_BETA — `admin_access_mode_set`. 막는 곳은 서버(`pgrst.db_pre_request = public.access_gate` → 403 `access_required`),
  앱은 막힌 사람에게 코드 입력 화면만(`AccessGate` · `ui/screens/access/AccessScreens.kt`, 루트 stage 4). 기존 · 운영자 계정도 코드를 넣어야 한다(0080 — LEGACY 줄은 남지만 문을 열지 않는다).
- 운영자 코드(1인용 · 공용 · 정한 글자) · 사용자 코드(하루 `access_user_daily_codes` 개, 설정 › 베타 초대 코드) · 차단(코드 · 계정, 그 코드로 들어온 사람까지) ·
  확인(`admin_access_codes` · `admin_access_code_uses` · `admin_access_users`) · 공개 베타 고르기(`admin_open_beta_invite`). SQL 은 문서에.
- 출시 때 Play Console › 앱 액세스에 심사용 코드를 적는다.
- 로그아웃(2026-10-28): 설정 › 연결된 계정의 계정 삭제 위 한 줄 → 확인 창. 이 폰의 로그인 · 사본만 지운다(`forgetAccountOnPhone` — 계정 삭제와 같은 정리).

## 최신 — 체인 기록 넓히기 · 나중에 대조 · 개인정보 최소 · 출시 점검 (2026-10-27)

사용자 "거래수가중요해" → "검증은 나중에 필요하면 대조할 정도" → "해시에 개인정보 유출 없게" → "안드로이드 출시에 심혈". 서버 0078, 표는 [docs/온체인-거래-발생-지도.md](docs/온체인-거래-발생-지도.md).

- EAS 기록 15종: 뽑기 · 씨앗 약속 · 씨앗 공개(`draw_verify` 로 누구나 다시 굴림) · 강화 · 수리 · 포인트 · 거래 · 러닝 정산 · 신발 주행 · 크루 러닝 · 함께 출발 명단 · 번개 출석 · 크루 가입 ·
  하루 걸음(목표 달성 여부만) · 앱 출석(`chain_check_in`, `EconomySync` 가 하루 한 번). 러닝 증명은 200m · 하루 30(전 1km · 10). 관문이 아니다 — 실패해도 그 일은 된다.
- 대조: 기록마다 `dataHash`(소금 친 원본 해시). 소금 · 스냅숏은 `economy.chain_audit`(서버만) → `admin_chain_audit(job)` + `attester/scripts/audit.mjs <uid> <hash>`.
  재료 봉인은 `economy.activity_seal`(다시 가져가도 같은 재료), 재료 키 = 워커 `ACTIVITY_SCHEMAS` 칸 이름(`attester/test/activity.test.js` 가 맞대어 본다).
- 개인정보: 사람 가명 = 사람마다 비밀값(`economy.person_pseudonym` · `chain_person_keys` — 계정 삭제 때 cascade 로 지워 다시 못 잇는다), 받는 사람 기본 비움
  (체인 기록 화면 "내 지갑으로 기록 받기" — `chain_recipient_set`), 보내는 시각 10 ~ 60분 무작위 늦춤. 개인정보처리방침 · Play Data safety("공유: 예")에 밝혔다.
- 새 종류를 더하면 셋(서버 `activity_kinds` · `activity_payload`, 워커 스키마, 앱 `ChainRecord.Kind` · `ca_kind_*`)을 함께 고친다. 보내는 속도 상한은 워커 2분마다 20건(하루 약 14,000 — 2026-10-28 유료 요금제로 3 → 20).
- 출시 점검(별도 검토): 테스트 APK 스스로 업데이트 코드는 `src/selfUpdate`(debug · qa)로 옮기고 스토어 판은 `src/noSelfUpdate` 빈 자리, `TestUpdatesTest` 는 `src/testDebug`.
  지갑 앱 찾기(`<queries>`)는 `src/debug` 매니페스트로, Firebase 광고 서비스 권한(`ACCESS_ADSERVICES_*`)은 뺐다. 신발 기록의 체인 등록 줄 · "민팅" 제목은 `WEB3` 판에만.
  러닝 서비스가 전경으로 못 오르면 죽지 않고 알린다(`run_start_failed`). 남은 일은 [docs/PLAY-STORE.md](docs/PLAY-STORE.md).

## 최신 — 러닝 시작 메뉴: 혼자 러닝 · 크루만 열기 (2026-10-27)

사용자 "러닝챌린지 · 다이어트 모드 등 크루달리기랑 혼자 러닝 빼면 비활성화 · 준비중 · 자물쇠". 러닝 시작 메뉴(`RunStartMenuContent`)의
러닝 챌린지 · 추천 코스 · 다이어트 카드와 AI 코칭 줄은 흐리게 · "준비 중" · 자물쇠(`RunModeCard(locked)` · `RunLinkRow(locked)`),
누르면 곧 열린다는 안내만. 다시 열려면 `RunFlowScreens.kt` 의 `RunMenuLocks` 값을 끈다(화면 · 길은 그대로 있다). 내 러닝 기록 · 이번 주 순위는 그대로 열려 있다.
홈의 "오늘 걸음" 첫 글자가 둥근 모서리에 잘리던 것도 고쳤다(걸음 칸을 모서리로 자르지 않는다).

## 최신 — 혼자 러닝 버튼 셋 · 신발 교체 · 번개 제목 (2026-10-26)

- 자유 러닝 중 아래 버튼은 셋 — 일시정지(멈춤이면 다시 달리기) · **정지**(늘 보이고 1초 길게, 짧게 누르면 안내) · 화면 잠금(멈춘 동안도). 위 10-25 절의 "멈춘 뒤 길게"를 대신한다.
- 러닝 전 화면의 취소 · 러닝 시작은 같은 크기 두 버튼.
- 자유러닝 신발 점검: 이 신발로 출발 · 돌아가기 · 신발 교체. 신발 교체나 신발 그림 → 내 신발 목록(`ShoePickList`), 신발은 **1초 꾹** 눌러야 신는다
  (줄이 차오르고 작아짐 · 진동, 착용은 신발 탭과 같은 `equipOnServer` — 확인된 뒤 점검으로).
- 번개러닝 글쓰기: 제목은 기본 제목 10개(`res/values*/flash_titles.xml`) 중 하나로 채워 두고 안 쳐도 올린다. 거리 · 정원 줄은 이름이 쪼개지지 않게(좁으면 위아래).

## 최신 — 잠금 화면 가운데 러닝 현황 (2026-10-26)

사용자(솔라나 시커) "홀드화면(잠금화면) 중앙에 현재 현황이 딱 뜨는 그런 거" — [docs/run-lock-screen-2026-10-18.md](docs/run-lock-screen-2026-10-18.md) "2026-10-26".
달리는 동안 어느 화면에서 잠가도 `LockRunHost`(`ui/screens/walk/LockRunPanel.kt`, `MainActivity` 맨 위 겹)가 앱을 덮고 가운데에 시간 · 거리 · 페이스 ·
일시정지 / 다시 달리기 · "잠금 해제하고 앱 열기"를 보인다(덮개 아래 앱 화면은 못 만진다). 다른 앱 뒤에서 잠갔으면 러닝 알림을 누르면 같은 현황(`LockRunActivity`
— 매니페스트 `showWhenLocked` 는 이 화면에만). 아래 10-19 · 10-18 절의 "러닝 화면에 있을 때만 잠금 위에"는 이것이 대신한다.

## 최신 — 구글 플레이 출시 최적화 2차: 앱 안 확률 표 · 언어 네 개 (2026-10-26)

[docs/PLAY-STORE.md](docs/PLAY-STORE.md) "2026-10-26 출시 최적화" — 뽑기 › 기회 받는 방법 시트에 등급별 확률(서버 0077 `draw_odds`, 뽑기가 쓰는 표
`economy.draw_weight_v3` 그대로 — 앱이 확률을 지어내지 않는다, 못 읽으면 줄을 두지 않는다). `androidResources.localeFilters` 로 ko · en · ja · zh 만 담는다
(`resources.arsc` 3.7 → 1.4MB). 언어를 더하면 여기와 `xml/locales_config` 를 함께 고친다. 스토어 설명 · 콘텐츠 등급 답을 함께 뛰기 탭에 맞췄다.

## 최신 — 화면 글자 정리: 개발자 말투 · 데모 · 준비 중 빼기 (2026-10-26)

사용자 "데모 — 없음 같은 AI가 쓴 듯한 · 개발자들이 볼 만한 말 다 빼". 화면 글자(4개 언어)에서 "서버 확인 중 · 서버에 닿지 못했어요 ·
서버가 거절했습니다 · ○○ 없음" 같은 말을 사람 말("기록 확인 중 · 연결이 끊겼어요 · 요청을 처리하지 못했어요")로 바꿨다.
쓸 수 없는 "준비 중" 자리는 숨긴다 — 건강 앱 연결 줄은 뺐고, 주간 포인트 순위 판은 서버가 순위를 줄 때만(`LeaderboardSource.offersPoints`).
설정의 데모 모드 줄은 이미 켠 사람에게만 보인다(새로 켤 수 없다). **`scripts/check-copy.py`(Build APK 에서 돈다)** 가 서버 · 데모 · 디버그 ·
테스트 · 준비 중을 막는다 — 보이지 않는 글자(디버그 · 테스트 빌드 · 데모 모드 · 블록체인 판 · 옛 화면)와 개인정보 안내만 ALLOW 에 까닭과 함께 둔다.

## 최신 — 함께 뛰기 한 탭: 크루 러닝 · 번개러닝 · 번개도 원격 (2026-10-26)

사용자 "크루달리기 · 번개달리기를 한 탭에서 다 해결" · "번개도 원격 허용" · "무조건 다 보너스". 서버 0076.

- 하단 탭은 러닝(혼자 달리기만) · **함께 뛰기**(예전 커뮤니티 — 길 `community` 그대로, 둘째 자리) · 신발 · 내 정보. 러닝 탭의 자유 · 크루 세그먼트와 크루 카드는 뺐다.
- 함께 뛰기 첫 칸 "모집 중"(`community/TogetherRooms.kt`): 내가 든 **모든 크루**의 열린 대기실(크루 이름을 붙여) + 앞으로 열릴 번개러닝을 한 목록에,
  아래 주 버튼 "함께 뛰기 만들기" → 누구와(크루마다 · 누구나) → 크루는 새 대기실(`crewRoomNew`), 누구나는 번개러닝 모집 글(`postCompose(flash = true)`).
  러닝 시작 메뉴의 "크루"도 이 칸으로 온다(`TogetherFocus`). 크루 대기실 목록 · 만들기 길은 함께 뛰기 탭 밑이다.
- 번개러닝도 원격 뛰기(`posts.run_mode`, `post_create(p_run_mode)`) — 만나는 곳 · 좌표 없이 같은 시각에 각자 자리에서. 번개 대기실은 글의 방식 · 시각 · 장소를 받는다(트리거).
- 번개 · 옛 방의 인원 보너스(`economy.party_for`)도 함께 출발한 사람 모두(출발 명단). 예전 규칙은 설정 `party_bonus_rule = 'NEAR'`. 한 방 한 번 · +10%/명 · 상한은 그대로.
- 대기실(크루 · 번개) 위에 "같이 뛰기 · 오늘 19:00 · ○○에서 만나요 · 정원 N명" 한 줄(`party_state` 의 0074 칸). 꽉 찬 방 안내는 20명이라고 박지 않는다.

## 휴대폰 인증 없음 · 크루 러닝 인원 보너스는 함께 출발한 모두 (2026-10-26)

사용자 "휴대폰 인증은 아예 빼 · 파생 효과도" · "무조건 다 보너스(테스트가 먼저)". 서버 0075 — `crew_run_bonus_eval` 은 같은 대기실에서 같은 크루로
출발한 사람 모두를 센다(거리 500m · 2분 · 원격 · 인증 상관없이, 판정 시각만 출발 2분 뒤 그대로). 예전 규칙은 설정 `crew_bonus_rule = 'NEAR'`.
앱의 인증 안내(대기실 시트 · 줄, 크루 홈 줄, 달리는 중 "인증 전")와 `verified` · `requiresPhone` 값은 지웠다. 아래 10-22 절의 "휴대폰 인증 · 500m"는 이것이 대신한다.
**다음 작업 순서**(사용자 "편한 순서로"): ② 함께 뛰기 탭 통합(위 절, 끝남) → ③ 개발자 말투 · 데모 · 준비 중 문구 정리(위 절, 끝남) → ④ 구글 플레이 출시 최적화(위 절, 끝남).

## 최신 — 전체 디자인 자료: 러닝 탭 세그먼트 · 블랙 테마 · 하단 탭 넷 · 원격 뛰기 (2026-10-26)

[docs/redesign/all-2026-10-26/README.md](docs/redesign/all-2026-10-26/README.md) — 시안 9장 × 블랙 · 화이트, 사람 없는 배경 15장(`assets/run_photos`). 서버 0074.

- 하단 탭은 넷(~~러닝 · 신발 · 커뮤니티 · 내 정보~~ → 위 절: 러닝 · 함께 뛰기 · 신발 · 내 정보). 뽑기는 신발 탭 위 글자 탭(내 신발 · 신발 보관함 · 뽑기, `ShoeSection.DRAW`) — 길은 `Routes.MYSTERY_BOX` 그대로.
- ~~러닝 탭은 자유 러닝 · 크루 러닝 세그먼트~~ → 위 절: 러닝 탭은 혼자 달리기만, 대기실 목록 · 만들기는 함께 뛰기 탭. 신발 카드는 없다(시작 때 신발 점검).
- 새 대기실: 코스 직접 설정 / 자유 러닝 · 같이 뛰기 / 원격 뛰기 · 만나는 곳 · 출발 시각(안내일 뿐 — 출발은 진행자) · 정원 2 ~ 20(`party_create_v2`). ~~원격 방은 인원 보너스 없음~~ — 0075 부터 원격 방도 함께 출발한 모두.
- 어두운 테마는 검정(#000 · 카드 #101216 · 버튼 파랑 #3D74FA). 기본 테마는 그대로. 자유 러닝 중은 지도가 위 · 2 × 2 숫자 · 알약 둘(종료는 일시정지 뒤 길게).
- 내 정보는 사진 틀 거리 카드 · 다음 기록 막대 · 최근 러닝 줄. 번개러닝 글쓰기는 출발 시각 칸(5분 ~ 24시간).

## 최신 — UI 최종 통합안: 다크블루 · 화이트블루 · 29장 (2026-10-25)

[docs/redesign/ui-final-2026-10-25/README.md](docs/redesign/ui-final-2026-10-25/README.md) — 사용자 "이거 확인하고 적용해"(Drive `StepUp_UI_최종_개발전달_2026-10-25.zip` · HANDOFF.md). 화면 대응표 · 시안과 다른 점.

- 글꼴 Paperlogy(한글) · Saira Condensed SemiBold(숫자). 색은 `tokens.json` 다크블루(#070B14) / 화이트블루(#F2F2F7) — 테마 기본값은 **기기 설정 따르기**(아래 10-21 절을 대신한다).
- 새 화면 부품은 `ui/components/StepUpUi.kt`(`StepUpUi.colors` · `StepUpUi.type`) — 주 버튼은 한 화면에 하나, 끝 원 화살표는 다음으로 넘어가는 주 버튼만. 알약 칩 줄 · 번지는 빛 · 체크 칩 · 이니셜 아바타 · 색 배지(LIVE 도 배지 아님)는 두지 않는다.
- 장소 사진은 `assets/backgrounds/<장소 id>/` · `spots.json` · `ui/background/RunBackground.kt`, 날씨 효과(비 · 눈)는 `WeatherEffect.kt` — 앱이 받는 Open-Meteo 코드로(새 요청 없음).
- 홈: 오늘 걸음 · 자주 달리는 곳 사진 카드 · 둥근 시작(신발 줄 없음 — 신발 이름 바꾸기는 신발 탭 연필). 신발 탭: `ShoeCard`(만지면 기울기 · 빛).
- 자유 러닝은 확인창 없이 **멈춘 뒤 1초 길게 눌러 종료**(`run-finish`, 짧게 누르면 안내). 다른 러닝(챌린지 · 코스 · 다이어트 · 크루)은 예전 확인창 그대로.
- 다크 테마의 러닝 키트 지도(`runTone`)는 어둡게 누른 지도, 크루 달리기 지도는 두 테마 모두 밝은 지도 그대로(아래 10-17 절의 "두 테마 모두 밝은 거리 지도"를 대신한다).

## 최신 — 크루 러닝 3번 듀얼 레일: 열린 대기실 · 코스 · 사진 터널 · 출발 연출 (2026-10-24)

[docs/redesign/crew-run-2026-10-24/README.md](docs/redesign/crew-run-2026-10-24/README.md) — 핸드오프 원문 · 70장면 대응표 · 서버 0072 계약 · 시안과 다른 점 · 남은 결정.

- 크루 홈(01) → 열린 대기실(02, `Routes.CREW_ROOMS` — 보기만) → 러닝 만들기(03 · 06, 이름 · 코스 사본 · 요청 번호) → 고른 방(`Routes.room` — `party_join`).
  크루 러닝 입구는 모두 `Routes.crewRun(crewId)`(들어가 있던 방이면 그 방). 예전 `party_open`(저절로 아무 방)은 번개러닝 · 옛 앱만.
- 대기실은 듀얼 레일(`CrewDualRail.kt` `DualRailFrame` — 크루원 · 내 신발 같은 틀) + **사진 터널은 대기실에만**(`LobbyTunnelBackdrop`, 시트 · 카운트다운 · 뒤 · 모션 줄이기면 멈춤).
  나머지 크루 화면은 앱 바탕(`crewColors`). 시트는 `LobbySheetFrame`(#08243A).
- 진행자만 코스를 바꾼다(`party_set_course` — 판 + 1, 진행자 뺀 준비 풀림 D14), 출발은 판을 맞대고(`party_start_rev`). 크루 방 출발 시각은 6초 뒤(번개 4초 그대로).
- 진행자를 넘길 때는 오늘 아직 달리지 않은 사람이 먼저(`economy.party_next_host`). 방 열기 · 들어가기는 사람 · 크루 자물쇠로 하나씩(두 방 · 21명 막기).
- 출발 연출은 앱 맨 위 겹(`CrewLaunchOverlay`)이 서버 출발 시각에 맞춰 자유 러닝 무대(`FreeRunStartStage`)를 그린다 — 출발 시각 = 펼침 시작, 러닝이 켜진 뒤 러닝 화면을 펼친다.
- 경제(공용 체력 · 하루 한 번 · 2분 인원 · 레벨 · 보상)는 0071 그대로다. 37(출발 위치 500m 시트) · 67(자정 안내 화면)은 없다 — 결정 D03 · D05.
- 코스는 골라도 되고 안 골라도 된다(서버 0073, 사용자 "코스를 내가 선택할 수가 없네") — 안 고르면 자유 코스(각자 원하는 길로), 진행자는 대기실에서
  코스를 넣고 · 바꾸고 · 뺀다(판 + 1 · D14). 코스 고르기 맨 위 "지도에서 직접 그리기"(`CrewCourseDraw.kt` — 점 사이 곧은 줄 · 100km · 300점).
  출발 판은 `PartyState.courseRev`(코스가 없어도 판이 있다). 크루장에게는 크루 홈 두 곳(커뮤니티 · 러닝 탭)에 "크루 관리" 줄이 보인다.

## 최신 — 홈페이지 5인 출시 QA 2차 (2026-10-23)

[docs/web/PERSONA-QA-2026-10.md](docs/web/PERSONA-QA-2026-10.md) — 1차 58건 중 41 고쳐짐 · 12 일부 · 5 그대로(모두 사용자 결정: 운영 주체 · 보너스 · 약관 범위 ·
보관 기한 · 약관의 앱 버전). 2차 새 문제는 고쳤다: 스크립트 오기 전 누름은 `index.html` 머리 스크립트가 기억했다가 이어서 한다(`__stepupEarly`),
X 주소 변형 · 끝 마침표 이메일은 보내기 전에 맞춘다, 법적 문서 `#en` 은 머리까지 영어(`web/legal.js`). 웹 파일을 고치면 `?v=` 판을 함께 올린다.

## 최신 — 크루 러닝 공용 체력: 크루 · 하루 하나 · 출발 때 기여 · 실시간 차감 · 2분 인증 인원 (2026-10-22)

[docs/crew-run-shared-pool-2026-10-22.md](docs/crew-run-shared-pool-2026-10-22.md) — 핸드오프 [redesign/crew-run-2026-10-22](docs/redesign/crew-run-2026-10-22/). 서버 0071 이 0070 의 무리별 몫을 대신한다.

- 공용 체력 = 크루 · 한국 날짜에 하나(`economy.crew_day_pools`). 출발할 때 고른 신발 최대 내구도 × (1 + 6% × (Lv − 1))를 더한다. 0/0 · 다 씀 모두 출발 가능.
- 달리는 동안 앱이 5초마다 `crew_run_beat` — 서버가 달리는 사람마다 분당 5 를 뺀다(일시정지 · 30초 무소식은 안 씀). 0 이면 적립만 멈추고(빈 구간은 적립 제외) 기록은 계속.
- 하루 한 번(크루를 바꿔도, `economy.crew_runs` 출발 때 기록). 다른 참가자가 모두 끝내면 마지막 한 사람도 서버가 끝낸다. 크루 방은 준비 2명 이상이어야 출발.
- 보상 = B + B × 인원 + B × 레벨(B = 고른 신발 스냅샷). 인원 = ~~같은 크루 · 출발 무렵과 2분 뒤 500m · 휴대폰 인증~~ 2026-10-26 부터 함께 출발한 같은 크루원 모두(서버 0075, 위 절).
- 열린 결정 D01 ~ D13 은 문서에 고른 값 · 까닭. 앱 값은 `crew_run_today` · `crew_run_room` · `crew_run_beat` · `crew_run_result`(`domain/CrewRunPool.kt`).

## 최신 — 기본 테마는 밝게 (2026-10-21)

사용자 "앱이 전체적으로 어둡다 · 밝고 힘나게" → "밝은 테마를 기본으로". ~~테마를 고른 적 없는 사람은 밝은 테마(`ThemeMode.of` 기본 `LIGHT`)다.~~ 2026-10-25 통합안부터 기본은 기기 설정 따르기(`SYSTEM`)다.
이미 어둡게를 고른 사람은 그대로, 어두운 테마는 설정 › 테마에 그대로 있다. 밝은 테마의 버튼 파랑은 `#1166FF`(예전 `#145BFF`, 흰 글자 4.8:1),
표면 위 파란 글자(`voltText`)는 그대로다. 연출 화면(자유러닝 시작 등)의 남색은 그대로다. 아래 절들의 "기본 모습은 블랙 · 블루"는 이것이 대신한다.

## 최신 — 구글 플레이 출시 준비: 목표 API 36 · 스토어 문서 대조 (2026-10-20)

사용자 "스토어 올리기 적합해?" → "바로 시작해". compileSdk · targetSdk 36(AGP 8.10.1) — Play 는 2026-08-31 부터 API 36 을 요구한다.
[docs/PLAY-STORE.md](docs/PLAY-STORE.md) · `web/privacy.html` · `web/terms.html` 을 지금 앱에 맞췄다(크루 이미지 · 채팅 사진은 서버, 프로필 사진은 기기 ·
지갑 주소 · 테스트넷 출금 · 뽑기 확률 표 · MapTiler · OpenStreetMap · Open-Meteo). iOS 앱은 없다.
**스토어 판(release)은 블록체인 기능을 뺀다** — `BuildConfig.WEB3 = false`(사용자 "니가 제일 좋게": Play 는 2026-01-28 부터 한국 암호화폐 지갑 · 거래소 앱에
가상자산사업자 신고 수리를 요구한다). 지갑 연결 · WEB3 줄 · 상급 뽑기 · GIWA 안내가 숨고, 테스트 APK(qa) · debug 는 그대로다. 새 지갑 · 체인 화면을 만들면 `WEB3` 로 가린다.
쓰지 않던 "메인넷 1:1" 출금 글은 지웠고 "NFT 마켓 · 도감"은 "신발 마켓 · 도감".
**사용자 결정 전**: SUP · 지갑 · 출금 · 거래소 법률 검토, 위치정보 사업 신고.

## 최신 — 러닝 · 게임 메카닉 전수 점검 · 잠금 화면 러닝 화면 (2026-10-19)

[docs/mechanics-audit-2026-10-19.md](docs/mechanics-audit-2026-10-19.md) — 사용자 "메카닉적으로 문제 없는지 전수조사해봐 심각해" · "홀드화면일때 우리 트랙". 서버 0068.

- 거리는 한 기준(`domain/RunDistance.kt` — 경로 100m 부터 GPS, 그 전엔 걸음, 서버 `record_session` 과 같다): 기록 · 랩 · 목표 · 코스 완주 · 크루.
  자유 러닝 화면 · 결과만 예전 설계대로 GPS 거리다.
- 신발은 거리 · 걸음과 상관없이 달린 1분마다 5(사용자 결정 "걍 1분마다 5 닳는거로 바꿔 어떤식으로든간데") — 걸음 0 러닝도 올려 닳는다. 무효는 안 닳는다.
- 내구도를 다 쓰면(`WalkSessionState.shoeWornOut` — 시작할 때 남은 내구도 × 12초) 러닝 중 띠 · 소리 · 잠금화면 알림, 결과에 한 줄.
- 과속 멈춤은 오차 20m 넘는 위치의 튐을 세지 않고, 처음 자리에서 150m 멀어져야 멈춘다(`RunOverspeed.counts` · `STOP_MIN_TRAVEL_M`).
- 잠금 화면: 달리는 동안 러닝 화면에 있으면 그 화면이 잠금 위에 뜬다(`setShowWhenLocked`). 끝나거나 다른 화면이면 끈다.
- 무효 러닝은 내 기록 합계 · 코칭에서 뺀다. 부스터는 시작 시각, 에너지는 시작한 날(한국 시간)로 본다.
- 서버 0068: 상한에 걸린 러닝은 받은 몫만큼만 에너지를 쓴다 · 목표 보너스는 러닝이 시작한 날로(`goal_claim_day`, 최근 7일) ·
  초대 적립은 경로가 받쳐 준 러닝만 · 코칭 거리는 인정 거리(`distance_meters`, 랩 수 ±1).
- 러닝은 서버가 기록하면 바로 확인 — 크루 표시 · 코스 기록은 따로 다시 낸다. 올리기 일꾼은 `APPEND_OR_REPLACE`.
- 자유 러닝은 고른 코스를 풀고 시작한다(녹화한 코스는 저장만). 연속 일수는 끊기면 0, 업적은 계정별 최고값으로 연다. 페이스는 50m 부터.

## 최신 — 테스트 APK 스스로 업데이트 (2026-10-18, 설치 방식 2026-10-23)

[docs/test-apk-self-update-2026-10-18.md](docs/test-apk-self-update-2026-10-18.md) — 사용자 "원격 업데이트 안 된다 · 근본적으로" →
"업데이트 떠도 '앱이 설치되지 않았습니다'". 앱이 설치 세션으로 직접 깔면 Play 프로텍트가 가로막아(에뮬레이터 검사 `tools/self_update_e2e.sh`)
**안드로이드 설치 화면을 연다**(앱 안 "업데이트" → 설치 화면 "업데이트"). 돌아왔는데 옛 버전이면 까닭과 다시 열기. 받기 전에 서명 · 판을 맞대어 본다.
돌아올 때마다 · 1시간마다(일꾼은 미리 받아 두고 알림만) 묻는다. 허용 설정을 열고 돌아오면 이어서, 러닝 중에는 안 한다. 확인 없는 설치는 하지 않는다. debug · qa 에만.

## 최신 — 러닝 중 잠금화면 알림 (2026-10-18)

[docs/run-lock-screen-2026-10-18.md](docs/run-lock-screen-2026-10-18.md) — `service/RunNotification.kt`. 안드로이드 16 이상은 실시간 알림(상태 표시줄 칩 · 잠금화면 고정),
그 아래는 남색 우리 모양(로고 · 흐르는 시계 · 거리 · 페이스). 채널 `run_live`(소리 없음, 잠금화면 공개). 버튼은 일시정지 / 다시 달리기만.
달리는 동안 러닝 화면에 있으면 잠금 화면 위에 러닝 화면(지도 · 경로)이 뜬다(2026-10-19 "홀드화면일때 우리 트랙" — `setShowWhenLocked`,
러닝이 끝나거나 다른 화면으로 가면 끈다 — [mechanics-audit-2026-10-19](docs/mechanics-audit-2026-10-19.md)).
자유러닝 시작의 StepUP 옆 "!"는 뺐다(세로 줄로 보였다).

## 최신 — WEB3 지갑 연결: 지갑을 고르면 바로 (2026-10-18)

[docs/wallet-connect-2026-10-18.md](docs/wallet-connect-2026-10-18.md) — 사용자 "WalletConnect 빼고 OKX · MetaMask · Rabby · GIWA(맨 위, 준비 중)".
**2026-12-10 Rabby 뺌**(사용자 "두 개만" — 링크 복사 · 붙여 넣기 길도 지웠다): 지금은 MetaMask · OKX(+ 블록체인 판 GIWA "준비 중"). 앱 · 웹 · 아이폰 함께.
"지갑 연결"은 모두 지갑 고르기 창(`WalletConnectSheet`) → 그 지갑 앱 안 브라우저로 연결 페이지(`wallet.html?l=계정.확인번호`, 10분 · 한 번) → 서명 한 번.
로그인 토큰은 지갑 앱에 넘기지 않는다. 처음 연결은 2단계 인증 없음(서버 0067), 붙은 지갑 바꾸기 · 꺼내기는 그대로 2단계 인증.

## 최신 — 러닝 탭 다듬기: 신발 이름 · 이름 바꾸기 · 등급 내구도 바 · 천장 조명 · 하단 탭 (2026-10-17)

[docs/run-tab-polish-2026-10-17.md](docs/run-tab-polish-2026-10-17.md) — 내 정보 › 챌린지 줄은 뺐다. 러닝 탭 신발 이름은 세 줄 · 글자 줄이기로 늘 다 보이고(챌린지 기록은 챌린지 화면 맨 아래 링크),
연필로 이름을 바꾼다(이 폰에만 — `domain/ShoeNickname.kt`, `shoeName()` 이 따른다). 내구도 바는 `TierDurabilityBar`(등급별 꾸밈).
천장 조명은 6초마다 번쩍인다. 하단 탭은 아이콘 · 글자를 타일 가운데에, 고른 글자는 크고 굵게.

## 최신 — 신발 경제 3판: 6등급 · 속성 없음 · 새 뽑기 · 신발 · SUP 초기화 (2026-10-17)

[docs/shoe-economy-v3-2026-10-17.md](docs/shoe-economy-v3-2026-10-17.md) — 서버 0066. 사용자 "6등급 · 속성은 아예 없애 · 상급에선 일반 안 나옴 · 걍 싹다 초기화".

- 등급: 일반 < 레어 < 에픽 < 레전더리 < 레드라인 < 피니시(레드라인 · 피니시도 서버 등급). 속성은 없다(새 신발 `faction = 'NONE'`, 앱 화면에서 지웠다).
- 내구도: 새 신발로 약 10 · 15 · 25 · 40 · 60 · 90분(1분마다 5 그대로). 가득 수리 일반 : 피니시 = 1 : 4. 적립은 0% 일 때만 없고 다 닳은 뒤 걸음은 뺀다.
- 효율 2 ~ 4 … 45 ~ 55%(에픽부터 급히), 최대 레벨 20 · 20 · 26 · 27 · 28 · 30. 레벨업 포인트 = 레벨 기본값(1 · 2 · 3 · 5 · 15 · 30 · 60 · 100 · 150) × 등급 배수(×1 · 2 · 3 · 4 · 6 · 8).
  포인트 1 = 효율 +0.05%p · 착화감 +0.02%p · 최대 내구도 + 기본의 1%. 잠재능력은 보류.
- 뽑기: 무료 일반 79 · 레어 20 · 에픽 1%, 상급 레어 60 · 에픽 28 · 레전더리 9 · 레드라인 2.5 · 피니시 0.5%(일반 없음).
- 배포 때 한 번 모든 신발 · SUP · 거래소 · 뽑기 지급을 비우고(백업 `economy.backup_0066_*`) 첫 신발 + 무료 뽑기 10 을 다시 준다.
- 신발 체인(발행 · 꺼내기 · 보너스 발행)은 멈췄다(`shoe_chain_enabled = false`) — v3 컨트랙트는 4등급만 안다. 아래 "신발 내구도 · 레벨업" 절의 수치는 이것이 대신한다.

## 최신 — 러닝 지도 30% 가까이 · 두 손가락 확대 (2026-10-17)

사용자: "초반에 내가 어디 있는지 지도 자체가 너무 뒤로 가 있다. 확대 축소 가능하게, 지금 기본보다 약 30% 더 확대".

- 지금 자리를 따라가는 지도(`LiveRouteMap(follow = true)` — 러닝 중 · 3-2-1 · 러닝 전 내 자리)는 기본 줌보다 30% 크게 그린다(`MapTiles.FOLLOW_MAGNIFY`).
  타일은 정수 줌만 있어 남는 배율은 타일을 크게 그려 맞춘다(`TilePlan.of(magnify =)`). 따라가지 않는 지도는 그대로다.
- 러닝 중 지도(자유 · 크루 · 챌린지 · 코스 · 다이어트)는 두 손가락으로 매끄럽게 확대 · 축소(`pinchZoom`, 기본의 0.25 ~ 3배).
  한 손가락 끌기는 지도가 받지 않는다 — 화면 스크롤 · 지금 자리 따라가기가 그대로다. 배율은 러닝마다 처음부터.

## 최신 — 러닝 중 과속: 경고 · 30초면 멈춤 · 패널티 (2026-10-17)

[docs/run-overspeed-stop-2026-10-17.md](docs/run-overspeed-stop-2026-10-17.md) — 사용자 결정 "빼는게 아니라 애초에 경고가 뜨고 그렇게 유지되면 강제로 멈추고 패널티".

- 25km/h 를 넘는 구간이 오면 바로 "속도가 너무 빨라요 · N초 뒤 러닝이 멈춰요" + 소리 · 진동 한 번. 과속 구간끼리 30초를 채우면 러닝을 멈춘다(`domain/RunOverspeed.kt`).
  - 사람 속도 구간이 오면 풀리고, 과속 구간 사이가 10초를 넘으면 처음부터 센다(GPS 튐 두 번으로 멈추지 않게).
  - 오차 20m 넘는 위치의 튐은 세지 않고, 30초 동안 처음 자리에서 150m 멀어지지 않았으면 다시 센다(2026-10-19 — 실내 와이파이 튐으로 서 있는 사람이 멈추던 것).
- 패널티(사용자가 고른 값): 신은 신발의 **남은 내구도 절반**(서버 0065 `report_overspeed_stop`) · 멈춘 때부터 **10분 러닝 금지**(앱 · 서버 둘 다 — 그 사이 시작한 러닝은 서버가 무효).
- 멈춘 러닝의 보상 규칙은 그대로다(판정 FLAGGED + 까닭). 신고는 올리기 일꾼이 러닝보다 먼저 보낸다.

## 최신 — 인터넷 끊김 대처 · 러닝 위치 되살리기 · 밝은 지도 · 내구도 1분마다 5 (2026-10-17)

[docs/offline-audit-2026-10-17.md](docs/offline-audit-2026-10-17.md) — 끊김 점검(서버 0062 요청 번호 · 0063 진행자 넘기기)과 러닝 위치 · 지도 · 내구도.

- 인터넷이 다시 되면(`core/NetworkWatch.kt`) 잔고 · 푸시 주소 · 러닝 올리기 · 지도 타일 · 크루 연결을 한 번 다시 한다.
- 거래소 · 수리 · 글 · 댓글 · 좋아요는 응답을 잃고 다시 보내도 한 번만 된다(요청 번호 · 바라는 상태).
- 지도는 못 받은 타일을 15초마다, 다시 연결되면 바로 다시 받는다. 빈 칸 격자는 지도와 함께 흐른다.
- 러닝 · 크루 달리기 지도는 두 테마 모두 밝은 거리 지도다(`BrightMapFilter`, 사용자 "네이버지도처럼"). 예전 남색 지도 필터는 뺐다. (2026-10-25 통합안부터 다크 테마의 러닝 키트 지도는 밝은 타일 + 30% 막, 크루 달리기 지도는 그대로 밝다.)
- 내구도는 달린 1분마다 5(서버 0064, 아래 신발 내구도 절).

## 최신 — 러닝 중 오래 서 있음 경고 (2026-10-17)

[docs/run-still-warning-2026-10-17.md](docs/run-still-warning-2026-10-17.md) — 사용자 결정 "너무 오래 멈췄을 때(30초 이상) 경고" = 러너가 30초 넘게 서 있음.

- 걸음이 늘지도, 경로 점이 생기지도 않은 지 30초(`domain/RunStill.kt`)면 "30초 넘게 멈춰 있어요" + 일시정지 알약 · 소리 · 진동 한 번 · 알림 글.
- 저절로 멈추지 않는다. 다시 움직이면 사라진다. 기록 · 보상 규칙은 그대로다(화면 표시용 `WalkSessionState.still`).

## 최신 — 자유러닝 시작 플로 (2026-10-17 전달본)

[docs/redesign/free-run-start-2026-10-17/README.md](docs/redesign/free-run-start-2026-10-17/README.md) — 자유러닝 시작 → 신발 점검 → 출발 확인 → 3·2·1·0 → StepUP! → 가운데에서 지도 펼침 → 기존 자유 러닝 화면.

- 코드는 `ui/screens/walk/FreeRunStart.kt`(점검창 · 시퀀스 · 그림)와 `FreeRunStartMotion.kt`(시간표 — `FreeRunStartMotionTest`)다.
- 러닝 기록은 펼침 진입(3,760ms)에서 한 번 시작한다(`WalkSessionService.start`). 러닝이 실제로 켜진 것을 본 뒤에 펼친다.
  - 거절되면(`WalkSessionService.startRefusals`) 연출을 거둔다.
- 카운트다운에는 숫자와 원호만 둔다. 제목 · 안내 · 취소 버튼은 다시 넣지 않는다. 기록 전 그만두기는 시스템 뒤로 가기다.
- 로고는 `logo_wordmark_white.png`(전달본 원본)다. 숫자는 앱 숫자 서체(Pretendard)를 이탤릭으로 쓴다.
- 이전 자유 러닝 3-2-1(지도 · 바로 시작 | 취소)은 이것으로 바꿨다. 챌린지 · 코스 · 다이어트의 3-2-1 은 그대로다.

## 최신 — 리더보드 3판 (2026-10-17 전달본)

[docs/redesign/leaderboard-2026-10-17/README.md](docs/redesign/leaderboard-2026-10-17/README.md) — 데이터 연결 · 집계 규칙 · 시안과 다른 점 · 상태 · 남은 결정.

- 입구는 러닝 시작 메뉴(U01)의 "이번 주 순위" 링크. 길은 예전 순위표 길 `Routes.RANKING` 그대로(하단 탭 없이). 판은 크루 · 개인 · 포인트 글자 탭.
- 크루 · 개인은 서버 0061 `weekly_crew_board` · `weekly_runner_board`(읽기만) — 한국 시간 월요일 주, 무효 제외, 지난주 순위는 같은 규칙으로 다시 센다.
  - 크루는 **크루 전체 거리**다(2026-10-17 사용자 결정 — 시안의 "1인당 거리"는 쓰지 않는다).
- 주간 포인트는 앱에서 **'준비 중'으로만** 둔다(2026-10-17 사용자 결정 — 판 · ⓘ 모두). 대기 명단 추천 순위는 앱에 넣지 않는다. P 정의는 아직 없다.
  - 개발용 고정 값은 기기 검사에서만(`LeaderboardSource` 경계).
- 배경은 `LeaderboardBackdrop`(Canvas · 시계 하나) — 시트 · 뒤에 있을 때 · 모션 줄이기면 멈춘다.

## 최신 — 크루 달리기 정리 (2026-10-16 크루 전달본)

[docs/redesign/crew-run-2026-10-16/README.md](docs/redesign/crew-run-2026-10-16/README.md) — 화면별 변경 · CR02~CR21 검수표 · 시안과 다른 점 · 바뀐 사용자 동작.

- 대기실은 3 × 2 참가자 그리드다(6명이 넘으면 다섯 + "+N" · 전체 명단 시트). 준비 글 · 점 · 출발 버튼은 같은 명단에서 센다.
- 달리는 중 · 결과 지도는 밝은 실제 지도다(`CrewBrightMap`). 예상 보상 · 내구도는 러닝 정보(E03)에서 본다.
- 결과는 기록 · 경로가 주인공이다. 보상은 한 줄, 설명은 시트에 있다.
- 공유는 실제 보낼 글(과 그림) 미리보기 하나다. 미리보기와 보내는 글은 같은 값이다. 보내는 동안 뒤로 가기를 막는다.
- CR02 · CR16 은 보기 전용 방 조회 API 가 없어 서버 의존 · 미완료다.

## 최신 — AI 코칭 16장 (2026-10-16)

[docs/redesign/ai-coaching-2026-10/README.md](docs/redesign/ai-coaching-2026-10/README.md) — 데이터 감사 · 화면표 · 시안과 다른 점 · 남은 결정.

- 입구는 러닝 시작 메뉴(U01)의 "내 러닝 기록" 아래 링크 한 줄. 길은 `ui/screens/coaching/CoachingNavGraph.kt`(러닝 탭 아래 `Header.Detail`).
- 숫자 · 그래프 · 주간 띠 · 계획은 코드가 만든다(`domain/coaching/`). AI 는 서버가 만든 근거 · 후보 id 를 고르고 짧은 글만 쓴다.
- 서버 0060(`coaching` 스키마)은 운영 DB 에 적용됐다(#92). 운영 설정은 모두 꺼진 쪽이 기본이다(`coaching_enabled=false` · 공급자 `none` · 한도 · 예산 비어 있음).
  - 꺼진 동안 앱은 AI 칸을 숨기고 동의를 받지 않는다(`shownAi` — 서버는 동의를 먼저 보아 `no_consent` 로 답한다).
- 일꾼 `coach-worker/` 는 모의 공급자만, 배포하지 않았다. 실제 공급자 · 모델 · 예산 · 동의 문구는 사용자 결정 전이다.
- 앱 ↔ 서버 규칙 값은 `scripts/check-coaching-twin.py` 가 맞대어 본다(CI).
- 폰 DB 판 19 — 러닝의 랩(`walk_sessions.laps`)을 남긴다. 그 전 기록은 구간 분석을 하지 않는다.

## 최신 — 러닝 위치: 바로 시작 · 구글 지도처럼 (2026-10-16)

[docs/gps-required-2026-10-16.md](docs/gps-required-2026-10-16.md) — 사용자 결정 "GPS 안 되면 못 하는 거야" → "그래 다 되도록 만들어" →
"위치를 찾고 있어요 이거 안 뜨게(다른 M2E 는 바로 된다)".

- 시작 차례: 권한(걸음 · **정확한** 위치 · 알림) → 위치 기능 → 3-2-1. **위치를 기다리는 화면은 없다** — 3-2-1 동안 찾기 시작해 러닝이 이어 받는다.
  - 위치 안내의 보조 버튼은 모두 "취소"다. 위치 권한 · 위치 기능 없이 시간만 기록하는 시작 길은 없다.
- **러닝 탭에 들어오자마자 위치를 미리 잡는다**(2026-10-17 "키자마자 잡아두면 안되냐 · 시작하고도 10초를 찾는다" — `core/LocationWarmup.kt`).
  - 러닝 탭과 그 아래 화면 · 크루 · 번개 대기실이 화면에 있을 때만 켠다(`AppChromePolicy.warmsLocation`). 다른 탭 · 앱이 뒤로 가면 끈다.
  - 러닝을 시작할 때 미리 잡은 위치가 10초 안 · 오차 50m 안이면 내 점 · GPS 표시를 바로 채운다(`TrackFixRule.warmFix`).
    경로 · 거리 · 속도 기준점에는 넣지 않는다(러닝 전 위치다).
- **러닝 중 "찾는 중" 글은 없다**(2026-10-17 "그 글도 없애고 지도 앱처럼") — 띠 · 상태 · 지도 안내 · "경로 대기 중" 모두.
  위치를 모르는 동안은 아무것도 적지 않고(거리 0.00), 문제(위치 꺼짐 · 대략 위치 · 신호 약함 · 무효 · 속도 오류)만 알린다.
- 위치는 구글 지도와 같은 엔진(구글 위치 서비스, `play-services-location` · `core/LocationEngine.kt`)으로 받는다 — 러닝 서비스도, 지도의 지금 자리(`rememberCurrentLocation`)도.
  - 실내는 와이파이, 밖은 GPS 로 잡힌다. 첫 위치를 정확한 것이 올 때까지 미루지 않는다(`setWaitForAccurateLocation(false)`).
  - Play 서비스가 없으면 휴대폰 위치(GPS · 와이파이 · 기지국)로 받는다. 러닝 중 15초 동안 구글 위치 서비스가 조용하면 휴대폰 위치도 함께 듣는다.
    - 처음뿐 아니라 러닝 중간에도 그렇다. 30초 넘게 조용하면 요청을 다시 건다(2026-10-17 "다시 연결했을 때 내 위치를 못 잡는다").
- 달리는 중 위성 GPS 가 아닌 위치는 `TrackFixRule` 로 거른다(실내 떨림이 거리로 쌓이지 않게):
  - 오차 50m 초과는 지도만 옮긴다 — 위성 GPS 도(2026-10-19). 경로가 생긴 뒤에는 30초 동안 내 점도 옮기지 않는다(`keepHere`).
    흐린 위치는 "잡힌 위치"로 치지 않는다(흐린 위치만 오면 "신호 약함").
  - 기준점에서 오차 두 배보다 멀리 움직였을 때만 경로 · 거리에 넣는다.
  - 훨씬 정확한 위치가 기준점 오차 안에 오면 기준점만 옮긴다(`REFINE`). 와이파이로 시작해 거리가 0 에 멈춰 있던 것("인식도 잘 안 되고 느려").
- 지도의 내 점 · 화살표는 경로 끝이 아니라 받은 위치(`here`)를 따라간다(`RunTrack.liveHead` · `LiveRouteMap(head =)`). 선은 거리로 센 점까지만.
  - 경로 끝에서 100m 넘게 먼 위치는 경로 끝이 20초 넘게 그대로일 때만 따라간다(튄 위치는 거르고, 흐린 위치만 오는 동안 묶이지 않게).
- 크루 · 번개 대기실의 "준비"는 걸음 권한 · 정확한 위치 · 위치 기능만 보고 바로 된다(위치 확인 시트는 없앴다).
- 고친 버그 둘:
  - 달리는 중 권한을 허용해도 위치가 켜지지 않던 것(서비스가 5초마다 확인).
  - Android 10 이하의 위치 리스너 AbstractMethodError.
- 서버 `no_gps_daily_cap` 은 그대로다(0 으로 할지는 사용자 결정).

## 신발 내구도 · 레벨업은 스탯 포인트로 (2026-10-16, 닳는 양 2026-10-17)

[docs/shoe-durability-points-2026-10-16.md](docs/shoe-durability-points-2026-10-16.md) — 서버 0059 · 0064.

- 모든 신발이 **달린 1분마다 5** 닳는다(2026-10-17 사용자 결정 "1분마다 5씩", 서버 0064 — 0059 의 100m 마다 10 을 대신한다).
  - 멈춘 시간은 빼고 1분 미만 나머지는 닳지 않는다. 무효 러닝은 닳지 않는다.
  - 거리 · 걸음과 상관없다 — 걸음 0 · 거리 0 러닝도 켜 둔 시간만큼 닳는다(2026-10-19, 서버 0068 · 앱은 시간이 있는 걸음 0 러닝도 올린다).
  - 달리는 중 화면의 %는 같은 규칙으로 미리 줄여 보인다(`durabilityPercentDuringRun`). 끝난 뒤에는 서버 값이다.
- 최대 내구도는 신발마다 다르다(일반 1,000 ~ 1,500 … 레전더리 2,500 ~ 3,000, 뽑기 씨앗으로 고른다).
- 적립 배율 · 체인 · 예전 앱은 남은 비율(`durability_pts`)을 읽는다.
- 수리 1점 값은 예전 1km 값 ÷ 100 이라 1km 를 고치는 값이 같다.
- 레벨업은 효율 · 착화감을 저절로 올리지 않고 포인트 4 를 준다.
  - 포인트 1 = 효율 +0.25%p · 착화감 +0.1%p · 최대 내구도 +100.
  - 나눈 포인트는 되돌리지 않는다(`sneaker_points_set`).
- 이미 강화한 신발은 (레벨 − 1) × 4 를 효율 2 · 착화감 2 로 나눠 둔 채로 받았고 한 번 다시 나눌 수 있다.
- 앱 화면:
  - 신발 화면은 "남은 / 최대", 러닝 · 홈의 작은 칸은 "%"로 보인다.
  - 포인트는 상세 알림 · ⋯ 의 시트에서 나눈다.
- 폰 DB 판 18 이다.
- 체인 메타데이터는 포인트를 서버(`attester_sneaker_points`)에서 받아 더한다.

## 최신 — 사용자 결정 반영: 테스트 APK 서명 · CI 권한 · versionCode · 탈퇴한 사용자 채팅 (2026-10-16)

[점검 문서의 "사용자 결정 반영"](docs/점검-2026-10-15-크루-통신-인프라.md) — 테스트 APK 는 main 의 `publish` 작업에서만 저장소 밖 키
(GitHub 환경 `test-apk` 의 `TEST_APK_SIGNING_KEY`)로 다시 서명한다(옛 공개 키 → 새 키 서명 이력 — [TEST-APK-SIGNING.md](docs/TEST-APK-SIGNING.md),
키가 없으면 전처럼 debug 키). Build APK 의 빌드 작업은 읽기 권한만. 테스트 · 개발 빌드 versionCode = 데이터베이스 판 × 1000 + 스토어 versionCode
(데이터베이스 판을 올리면 저절로 오른다). 계정을 지운 사람의 크루 채팅 · 공지는 남고 작성자만 빈다(0058, "탈퇴한 사용자"). attester-logs 는 main 에서 손으로만.

## 최신 — 점검 수정: 크루 통신 · 채팅 · 기록 · 배포 (2026-10-15)

[docs/점검-2026-10-15-크루-통신-인프라.md](docs/점검-2026-10-15-크루-통신-인프라.md) — 함께 달리기 보너스 인원은 서버가 "출발 2분 뒤에도 서로
200m 안" 무리로 센다(0056 `party_near`) — 진행자가 방을 닫아도 남은 사람은 자기 러닝이 끝날 때까지 위치를 보낸다. 결제 요청 번호(0057, 앱은 10분 지난 번호를 버린다). 러닝 저장본은 판 4(걸음 흉내 표시). CI 는 `ubuntu-24.04` 고정 · 배포 전 서버 검사. 사용자 결정이 필요한 것(테스트 서명 키 공개 등)은 문서 끝.

## 최신 — 크루 달리기 v2 (2026-10-15)

크루 달리기(진입 · 대기실 · 동시 출발 · 지도 중심 라이브 · 결과 · 공유)는 남색 시안 전달본을 따른다 —
[docs/redesign/crew-run-v2-2026-10/README.md](docs/redesign/crew-run-v2-2026-10/README.md)(CR02~CR21 표 · 크루 출처 경계 · 진행자/참가자 종료).
러닝의 모임(크루 · 번개)은 출발할 때 `WalkSessionState.group` 에 적고 저장본 판 3 에 남긴다 — 화면은 이 값으로 크루 달리기를 가르고,
정산 인원(`partySize`) · 크루 순위(`partyCrewId`)는 따로 둔다. 번개러닝 대기실 · 화면은 예전 모습 그대로다. CR02 · CR16 은 보기 전용 방 조회 API 가 없어 미완료.

## 최신 — 파란 톤 통합 전달본 v4 (2026-10-03)

러닝 밖 화면(뽑기 · 신발 상세 · 수리 · 강화 · 커뮤니티 · 글쓰기 · 크루 · 내 정보 · 설정 · 시작 · 알림, 421개 상태)도 같은 남색 · 전기 파랑으로 맞췄다 —
[docs/redesign/blue-v4-2026-10/IMPLEMENTATION-REPORT.md](docs/redesign/blue-v4-2026-10/IMPLEMENTATION-REPORT.md)
(기능별 상태 · 지시서와 서버가 다른 곳 · [화면별 기록표](docs/redesign/blue-v4-2026-10/implementation-tracker.csv)). 강화는 재료 신발 3개를 태우는 확률 강화다(서버 0054 `forge_*`, 규칙 forge-v2 — 재료는 대상보다 한 등급 아래 이상, [shoe-upgrade-2026-10-01](docs/redesign/shoe-upgrade-2026-10-01/README.md)). 수리는 현행 서버 계약을 따른다.
지갑 WAL01~16 · 알림 NOT27~46 은 시안이 없어 기존 그대로다.

## 최신 — 러닝 전체 리메이크 · 신발 색감 (2026-10-02)

러닝 화면(109장)과 신발 탭 색감은 남색 · 전기 파랑 전달본을 따른다 — [docs/redesign/run-remake-2026-10/README.md](docs/redesign/run-remake-2026-10/README.md)
(화면 대응표 · 시안과 다른 점 · 남은 연동 · [체크리스트](docs/redesign/run-remake-2026-10/implementation-checklist.csv)). 러닝 화면 부품은
`ui/components/RunStyle.kt` 를 쓴다. 신발 탭은 구조를 그대로 두고 색감 · 조명만 바꿨다. 아래 S2 안내 중 러닝 화면의 색 · 버튼은 이 전달본이 대신한다.

## 시작점 — S2 리디자인 인계 (2026-09-26)

**먼저 [docs/redesign/s2/README.md](docs/redesign/s2/README.md)를 읽는다.** 사용자는 Figma S2를 최대한 따르되 확보한 이미지로 진행하도록 했다. 기획·원본 이미지·45개 프레임/34개 기존 경로 대응표·6개 비교 화면을 레포에 정리했다. S2 앱 구현은 진행 중이다 — 진행 상황은 [docs/redesign/s2/STATUS.md](docs/redesign/s2/STATUS.md). 하단 탭은 다섯(러닝 · 신발 · 뽑기 · 커뮤니티 · 내 정보)이고 뽑기는 가운데 독립 탭이다. 신발 탭 위 글자 탭은 내 신발 · 신발 보관함이다(2026-09-28 사용자 결정 — [docs/redesign/shoes-ui-2026-09-28](docs/redesign/shoes-ui-2026-09-28/README.md), 2026-09-26의 '탭 넷 · 뽑기는 신발 안'을 대신한다). 새 작업 범위는 현재 사용자 지시를 따른다.

이하 캐릭터/옷장 관련 설명은 이전 방향의 기록이다. 현행 캐릭터 없는 앱과 새 S2 방향을 우선한다. 비교 HTML은 최종 승인된 설계나 실제 APK 결과가 아니며, 서비스 정책·상품 매핑은 임의로 만들지 않는다. 이미지 내보내기 제한 때문에 사용자에게 동일한 추출을 다시 요구하지 않는다.

## 브랜드 · 디자인 자산 (먼저 볼 것)

- **로고 · 앱 아이콘 · 태그라인**: `design/brand/` — 어느 바탕에 어느 파일을 쓰는지는
  `design/brand/README.md`. 로고가 필요하면 이 파일을 그대로 쓰고, 새로 그리거나
  글꼴로 흉내 내지 않는다. 바탕색에 맞는 변형을 고른다(어두운 바탕 → on-navy,
  밝은 바탕 → on-white, 파란 면 → white-on-blue, 정사각형 → app-icon).
- **캐릭터(RUNO · LUMI) · 의상은 앱에 없다**(2026-11-30 코드까지 지움 — `Avatar*` · `Outfit*` · `CharacterStage` · `AvatarRepository` · `CustomizeViewModel`).
  `design/characters/` · `design/equipment/` · `design/blue-black-2026-09/` 는 그 시절 원본 기록으로만 둔다 — 그 문서가 말하는 앱 파일 · 도구는 지금 없다.
  데모 모드 스위치는 `UserPrefs.demoMode` 를 바로 읽는다.

## 지킬 것

- `strideup.db` · `strideup_prefs` 이름은 바꾸지 않는다(설치된 사용자 데이터가 사라진다).
- Supabase service_role / `sb_secret_*` 키, Google `GOCSPX-*` 비밀, 지갑 개인키 ·
  시드는 앱 코드 · 번들 · 로그 · 커밋에 넣지 않는다.
- 서버가 확인하기 전에는 "적립 완료"라고 쓰지 않는다. 예시 숫자로 실제 잔액을
  꾸미지 않는다. 데모는 데모 모드에서만, "데모" 표시와 함께.
- 사용자가 말한 범위 밖은 고치지 않는다. 디자인 작업에서는 기능이 바뀌지 않게 한다.
- 화면은 시안대로 버튼을 적게 — 한 화면에 큰 주 행동 하나. 덜 쓰는 기능은 지우지 말고
  내 정보 › 설정 같은 안쪽으로 옮긴다.

## 빌드 · 확인

로컬에 안드로이드 SDK 가 없다. 푸시하면 CI 가 돈다. (클라우드 세션에 `/opt/android-sdk` 가 있으면 푸시 전에
`ANDROID_HOME=/opt/android-sdk LC_ALL=C.UTF-8 ./gradlew :app:compileDebugKotlin :app:testDebugUnitTest :app:lintDebug` —
한글 테스트 이름 때문에 UTF-8 로케일이 필요하다. 서버는 `supabase/tests/run.sh`, 워커는 `cd attester && npm test`.)

- Build APK → `test-apk` 사전 배포에 `StepUp-test.apk`(최적화 빌드 `qa` — R8 · 디버그 불가. debug 를 올리면 화면 전체가 끊긴다.
  서명은 main 의 publish 작업이 테스트 전용 키로 다시 한다 — 작업 브랜치 아티팩트는 debug 키) — **main 에 들어간 것만** 올라간다.
  작업 브랜치의 APK 는 그 실행의 Actions 아티팩트에서 받는다. 사용자가 받을 앱은 main 에 합쳐야 바뀐다.
- 같은 test-apk 사전 배포에 `StepUp-store-preview.apk`(2026-10-27) — 스토어 판(release) 설정 그대로(지갑 · 체인 없음, 자가 업데이트 · 시험 도구 없음)에
  서명 · versionCode 만 테스트 APK 와 같아(빌드 종류 `storePreview`) 깔린 테스트 앱 위에 덮어 깔고 되돌린다. 구글 제출용은 이것이 아니라 Release AAB.
- Experience QA → 에뮬레이터 캡처를 `qa-captures` 사전 배포의 `qa-review.zip` 에.
- 로컬에서 되는 검사: `python3 scripts/check-strings.py`,
  `python3 tools/check_experience_assets.py`.
