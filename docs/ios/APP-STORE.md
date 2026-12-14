# App Store 제출 (2026-12-02)

iOS 앱을 App Store 에 내는 차례. 빌드 · 서명 · 업로드는 GitHub 의 Mac(워크플로 `iOS release`)이 하고, 사람은 애플 쪽 계정 · 설정과 App Store Connect 의 글 · 그림만 한다.
비밀(키)은 저장소 · 채팅에 올리지 않는다 — GitHub › Settings › Environments › `app-store` 의 비밀에만.

## 주소 확인 전용 버전 (0145 이후)

이 문서는 제출 준비용이다. 33.2에 이미 반영됐다는 뜻은 아니다. [배포 순서와 실기기 검증](WALLET-PROFILE.md)을 마친 뒤 4-5의 문구를 실제 제출본과 대조한다. 앱에서 지갑 기능의 위치와 첫 연결 10회 조건을 공개하고 심사자와 일반 이용자에게 같은 기능을 제공한다.

## 1. 한 번만 (사람)

1. **Apple Developer Program 가입**(연 99달러) — developer.apple.com/programs. 회사로 내면 D-U-N-S 번호가 필요하다(며칠 걸린다).
2. **팀 ID** — developer.apple.com › Account › Membership details 의 Team ID(10자).
3. **App Store Connect 에 앱 만들기** — appstoreconnect.apple.com › 앱 › + › 새로운 앱
   - 플랫폼 iOS · 이름(2-1) · 기본 언어 한국어 · **번들 ID `com.stepup.ios`**(목록에 없으면 developer.apple.com › Identifiers 에서 먼저 만든다 —
     Capabilities: Sign In with Apple · Push Notifications · Associated Domains) · SKU 아무 글자(예: `stepup-ios`)
   - 만든 뒤 **앱 정보 › Apple ID**(숫자)를 GitHub › Settings › Variables 의 `STEPUP_APP_STORE_ID` 에 넣는다(강제 업데이트 버튼이 이 앱을 연다).
   - 앱을 이미 다른 번들 ID 로 만들었으면 **앱 정보 › 번들 ID** 를 `com.stepup.ios` 로 바꾼다 — 첫 빌드를 올리기 전까지만 바꿀 수 있다.
     올리기 실행은 빌드 전에 이것을 보고, 다르면 지금 적힌 번들 ID 와 함께 1분 안에 멈춘다.
4. **App Store Connect API 키** — App Store Connect › 사용자 및 액세스 › 통합 › App Store Connect API › 팀 키 › + (역할 **앱 관리자**)
   - Key ID · Issuer ID 를 적고 `.p8` 를 받는다(한 번만 받을 수 있다).
5. **구글 로그인 iOS 클라이언트** — Google Cloud 콘솔(안드로이드와 같은 프로젝트) › API 및 서비스 › 사용자 인증 정보 › 만들기 › OAuth 클라이언트 ID › iOS, 번들 ID `com.stepup.ios`.
   나온 클라이언트 ID(`….apps.googleusercontent.com`)를 Supabase › Authentication › Providers › Google 의 Client IDs 에도 쉼표로 더한다.
6. **(선택) 푸시** — Firebase 콘솔 › 프로젝트 설정 › iOS 앱 추가(`com.stepup.ios`) → `GoogleService-Info.plist` 받기,
   developer.apple.com › Keys › + (Apple Push Notifications service) → `.p8` 를 Firebase › Cloud Messaging › APNs 인증 키에 올린다.
7. **(선택) 링크로 앱 열기** — 팀 ID 를 알려 주면 `web/.well-known/apple-app-site-association` 을 만들어 올린다.

## 2. GitHub 비밀 (Settings › Environments › `app-store` › Add secret)

| 이름 | 값 |
|---|---|
| `APPLE_TEAM_ID` | 1-2 의 팀 ID |
| `ASC_KEY_ID` | 1-4 의 Key ID |
| `ASC_ISSUER_ID` | 1-4 의 Issuer ID |
| `ASC_KEY_P8` | 1-4 의 `.p8` 파일 내용 전체(`-----BEGIN PRIVATE KEY-----` 부터 끝까지) |
| `GOOGLE_IOS_CLIENT_ID` | 필요 없다 — 2026-12-02 에 만든 iOS 클라이언트 ID 가 `ios/Config/Shared.xcconfig` 에 들어 있다 |
| `GOOGLE_SERVICE_INFO_PLIST_B64` | (선택) 1-6 의 파일을 base64 로 — 맥 `base64 -i GoogleService-Info.plist \| pbcopy` · 윈도우 PowerShell `[Convert]::ToBase64String([IO.File]::ReadAllBytes("GoogleService-Info.plist")) \| Set-Clipboard` |

## 3. 빌드 · 업로드 (사람이 버튼 하나)

GitHub › Actions › **iOS release** › Run workflow
- 브랜치: iOS 코드가 있는 브랜치(`claude/ios-app`, main 에 합친 뒤엔 `main`)
- build_number: **안드로이드 스토어 번호와 같은 수**(1.23.1 은 `33` — 기본값, 1.23.0 은 32). 서버의 강제 업데이트가 두 앱을 이 숫자 하나로 본다(`ios/README.md` "판 번호").
  같은 판을 다시 올릴 때는 `33.1`, `33.2` … (애플은 같은 번호를 두 번 받지 않는다 · 서버는 앞 정수만 읽는다)
- marketing_version: 비우면 지금 판(1.23.x) · upload: 켬

서명은 실행마다 App Store Connect API 로 만든다(`ios/scripts/asc_signing.py` — 배포 인증서 하나 · App Store 프로필 둘, 이름 "StepUp CI …").
기기 등록 · 인증서 파일은 필요 없다. 앞선 실행이 만든 것은 다음 실행이 지운다(배포 인증서 한도).
빌드하기 전에 App Store Connect 에 앱(1-3)이 있는지 · 이 빌드 번호를 쓸 수 있는지 먼저 본다 — 없거나 쓸 수 없으면 1분 안에 까닭과 함께 멈춘다.
다 올린 뒤 실행은 애플 쪽 처리 상태까지 읽고 끝난다 — 초록이면 애플이 받은 것이고, 애플이 버렸으면 까닭(ITMS 번호)이 실행 화면에 나온다.
실행이 15분쯤 기다리다 "The job was not acquired by Runner" 로 끝나면 GitHub 의 맥 러너가 모자란 것이다(우리 쪽 문제가 아니다) — Re-run jobs 로 다시 돌린다.
워크플로 · `ios/scripts` 를 고쳤으면 **iOS release check**(올릴 때마다 저절로 — 애플 키 없이 Release 아카이브 · 키체인 · 스크립트를 미리 돌려 본다)가 통과한 뒤에 누른다.

**2026-12-12 — 1.23.1 (33.2)**: 33.1 이 12-11 에 2.5.19 로 다시 반려됐다(두 번째 — "심층 심사" 경고가 붙었다. 또 반려되면 심사가 길어지거나 계정이 위험하다).
**지갑 주소 연결은 그대로 둔다**(사용자 결정 2026-12-12 — 화면에 보이고 설명 · 메모에 적는 기능이다). 묶음에 들어 있었지만 앱의 기능이 아니던 셋 —
① 묶인 Supabase SDK 의 지갑 로그인 코드 ② 꺼 둔 신발 거래소 화면 · API · 글 ③ 쓰지 않는 체인 기록 · 거래소 글 — 을 뺀 판을 build_number **`33.2`** 로 올린다(5장 2.5.19 줄). 버전 번호는 `1.23.1` 그대로.
**올리기 전에 4-3 · 4-4 · 4-5 가 App Store Connect 에 실제로 들어가 있는지 본다**(개인정보의 금융 정보 · 설명 끝의 지갑 주소 단락 · 메모의 지갑 주소 단락 —
빌드에 있는 기능이 설명 · 메모에 없으면 그것이 "설명 없는 기능"이다). 답장은 4-5-1.

**2026-12-10 — 1.23.1 (33)**: 안드로이드 1.23.1 과 기능을 맞춘 판(오늘의 활동 시트 · 큰 주 버튼 · 번개 대기실 나가기 · 함께 달리는 사람 · 러너 배지 — PROGRESS.md "1.23.1").
반려된 1.23.0 대신 이것을 낸다 — App Store Connect 의 버전 번호 칸을 `1.23.0` → `1.23.1` 로 고치고 빌드 **33.1** 을 고른다(빌드의 판과 버전 번호가 같아야 한다 — 33 에는 뽑기 탭의 지갑 주소 연결 버튼이 없다).
1.23.0 (32.2)을 먼저 내고 "수동 출시"로 두면 1.23.0 을 내보내기 전까지 1.23.1 버전을 만들 수 없다(애플 도움말 "Create a new version" — 앞 판이 Ready for Distribution 이어야 한다).

**2026-12-07 빌드 1.23.0 (32) · (32.1)을 올렸다**(애플 처리까지 끝남 — TestFlight 에서 쓸 수 있다). 심사에 내는 것은 `32.1`(화면 글에서 "베타"를 뺀 것 — 5장). 번들 ID 는 이제 바꿀 수 없고, 1.23.0 을 다시 올릴 때는 `32.2` 부터다.
올린 뒤 애플이 보낸 메일 `ITMS-90725`(SDK 버전)는 알림이다 — 지금 빌드(Xcode 26.6 · iOS 26.5 SDK)는 그대로 받는다. **2027년 4월부터는 iOS 27 SDK(Xcode 27) 이상만 받으므로** 그 전에 워크플로 셋(`ios-release.yml` · `ios-release-check.yml` · `ios.yml`)을 함께 바꾼다 — Xcode 27 은 `macos-26` 러너에 없어 `runs-on: xcode-27` 과 `Select Xcode` 둘 다(예행의 SDK 확인 `iphoneos26` 도). 새 Xcode 에서 빌드 · 검사 · 아카이브가 되는지는 `ios-xcode27.yml`(iOS Xcode 27)이 올릴 때마다 미리 본다. 1.23.0 심사가 끝나기 전에는 올리기 쪽을 바꾸지 않는다(다시 올릴 일이 생기면 검증된 Xcode 로).

20 ~ 30분 뒤 App Store Connect › TestFlight 에 빌드가 보인다(애플 처리 10 ~ 30분 더). `.ipa` 는 실행 화면의 아티팩트 `StepUp-ios-ipa` 에도 남는다.
TestFlight › 내부 테스트에 나를 넣으면 아이폰의 TestFlight 앱으로 바로 깔아 볼 수 있다 — **심사에 내기 전에 꼭 실제 아이폰에서 한 바퀴 돌려 본다.**

## 4. App Store Connect 에 넣을 것

### 4-1. 앱 정보 · 가격

- 카테고리: 건강 및 피트니스(기본) · 소셜 네트워킹(보조)
- 가격: 무료 · 판매 국가: Play 와 같게
- 개인정보처리방침 URL: `https://stepupcrew.com/privacy` · 지원 URL: `https://stepupcrew.com` · 마케팅 URL: `https://stepupcrew.com`
- 저작권: `2026 Grabit Corp.`(권리를 가진 회사 이름 — 홈페이지 바닥글과 같게. 꼭 채워야 하는 칸이다)
- 개인정보처리방침 URL 은 언어마다 따로 넣는다(앱 개인정보 › 개인정보 처리방침 › 편집) — 영어 · 일본어 · 중국어는 `https://stepupcrew.com/privacy#en`

### 4-2. 연령 등급 (설문)

- 사용자 생성 콘텐츠: 예(글 · 댓글 · 크루 채팅 — 신고 · 차단 있음)
- 메시지 · 채팅: 예 · 위치 공유: 예(모임 장소)
- 도박 · 모의 도박: 없음(뽑기는 무료 · 돈으로 사지 않는다 · 앱 안에 확률 공개)
- 그 밖(폭력 · 성 · 약물 등): 없음 → 대개 **12+** 로 나온다

### 4-3. 앱 개인정보 보호 (App Privacy)

추적(Tracking): **아니요**(광고 · 다른 회사 앱과 잇지 않는다). 수집하는 데이터, 모두 "사용자와 연결됨", 목적 "앱 기능":

| 종류 | 무엇 |
|---|---|
| 위치 › 정확한 위치 | 러닝 경로 |
| 건강 및 피트니스 › 피트니스 | 걸음 수 · 러닝 기록 |
| 연락처 정보 › 이름 · 이메일 주소 | 로그인 계정 |
| 사용자 콘텐츠 › 기타 사용자 콘텐츠 | 글 · 댓글 · 크루 채팅 |
| 식별자 › 사용자 ID · 기기 ID | 계정 · 푸시 토큰 |
| 사용 데이터 › 제품 상호작용 | 앱 버전과 최근 버전 보고 시각(앱 기능 · 분석) |
| 금융 정보 › 기타 금융 정보 | 연결한 지갑 주소(공개 주소 — 지갑 주소를 연결한 사람만 · `PrivacyInfo.xcprivacy` 와 같게) |

### 4-4. 버전 정보 (한국어 — 다른 언어는 4-6)

- **이름(30)**: Play 와 같게 — `StepUP: 러닝크루를 위한 SNS 어플`
- **부제(30)**: `크루와 함께 달리는 러닝 앱`
- **프로모션 텍스트(170)**: `번개러닝을 한 번에 열고, 크루와 만나서 또는 랜선으로 함께 달려요. 달린 만큼 러닝화가 자라요.`
- **키워드(100, 쉼표)**: `러닝,달리기,러닝크루,크루,번개러닝,조깅,걸음,만보기,러닝앱,마라톤,운동,GPS,페이스`
- **설명**: Play 의 자세한 설명과 같게(`design/store-2026-12/listing.md`, main 쪽) — 단 "Google 계정 로그인이 필요합니다"는 **"Google 또는 Apple 계정으로 로그인합니다"** 로 바꾼다.
  그리고 **맨 끝에 지갑 주소 연결 한 단락을 둔다**(2.5.19 — 앱에 있는 기능은 설명에 적는다. 첫 연결 혜택과 사용 범위 포함):
  - 한국어: `원하면 내 지갑 주소를 계정에 연결할 수 있어요(내 정보 › SUP 내역 › 지갑 주소). MetaMask · OKX 지갑에서 서명 한 번으로 주소만 연결하며, StepUP 은 키나 자산을 맡지 않고 앱에서 코인을 보내거나 사고팔지 않습니다. 처음 연결하면 상급 뽑기 10회를 드려요. 이 선물과 그 신발은 계정에 귀속되며 양도하거나 출금할 수 없어요.`
  - English: `Optionally, you can link your own wallet address to your account (Me › SUP history › Wallet address). You sign once in MetaMask or OKX to prove the address is yours. StepUP never holds your keys or assets, and the app does not send, buy or sell any cryptocurrency. Your first link adds 10 free premium shoe draws. These draws and the shoes they produce are bound to your account and cannot be transferred or withdrawn.`
  - 日本語: `ご希望の方は、ご自身のウォレットアドレスをアカウントに連携できます（マイ › SUP履歴 › ウォレットアドレス）。MetaMask・OKX で一度署名してアドレスを確認するだけで、StepUP が鍵や資産を預かることはなく、アプリで暗号資産を送ったり売買したりすることはありません。初めて連携すると、上級ガチャ10回をプレゼントします（アプリ内アイテム）。 この特典と獲得したシューズはアカウント専用で、譲渡や出金はできません。`
  - 简体中文: `如有需要，你可以将自己的钱包地址关联到账户（我的 › SUP 记录 › 钱包地址）。只需在 MetaMask 或 OKX 中签名一次以确认地址。StepUP 不保管你的密钥或资产，应用内也不会发送、买卖任何加密货币。首次关联可获得 10 次高级抽取（应用内道具）。 此奖励和由此抽到的鞋仅限本账号使用，不能转让或提现。`
  초기 연결 전 화면과 서명 후 받은 횟수가 보이는 실제 화면을 함께 제출한다. 계정 식별자와 일회용 요청 번호가 자료에 남지 않게 한다.
- **스크린샷**: 6.9형 아이폰 `design/appstore-2026-12/screens/ko_1.png` ~ `ko_7.png`(1290×2796).
  지금 것은 안드로이드 화면 캡처로 만든 임시본이다 — iOS 화면이 안드로이드와 똑같이 맞으면 iOS 캡처로 바꾼다(애플은 실제 앱 화면을 요구한다).

### 4-5. 심사 정보 (App Review Information)

- 로그인 필요: 예. 심사용 계정은 따로 두지 않는다 — "Sign in with Apple 또는 Google 계정으로 로그인하면 모든 기능을 쓸 수 있습니다."
- 접속 코드(`access_mode` 가 OPEN 이 아니면 — 2026-12-07 에는 CLOSED_BETA): 메모에 심사용 코드와 차례를 적는다. 메모에는 "beta" 대신 "invite-only" 라고 쓴다 —
  "Sign in → enter access code `<코드>`". 코드는 SQL 창 `select admin_access_code_named('<추측할 수 없는 12자>', 20, 60, 'App Store 심사');`
- 메모(영어):
  > StepUP is a social running app. Sign in with Apple or Google. Tap Start on the Run tab to record a run (needs location permission).
  > Access code (the service is invite-only for now): enter `<코드>` when the app asks for it after sign-in. ← `access_mode` 가 OPEN 이면 이 줄을 지운다.
  > Running shoes are in-app items from draws. Draws are earned by running or opened from boxes bought with SUP points earned in the app; nothing is bought with real money. Odds are shown in Shoes › Draw › How to get chances › Odds by grade.
  > SUP points are in-app points earned by walking and running. In the iOS app they are only spent inside the app (boxes, shoe repairs); the app has no way to buy, sell, transfer or withdraw them.
  > Optional wallet address verification is visible under Me › SUP history › Wallet address and Me › Settings › Connected accounts. An eligible account also sees it in Shoes › Draw › Premium draw. Running and ordinary draws work without a wallet.
  >
  > Choose MetaMask or OKX Wallet on a device with that app installed. Its browser opens https://stepupcrew.com/link-address with a one-time request. The page only requests a personal message signature to prove control of a public address. An absent or expired request cannot open another service. Return to StepUP to check the result. StepUP does not receive a private key or seed phrase.
  >
  > On the first eligible link across platforms, the server grants 10 free premium shoe draws. No purchase, asset ownership, balance or transaction is required. These draws and resulting shoes are tied to the account. They cannot be sold, transferred, withdrawn, minted as NFTs or exchanged for cryptocurrency. There is no extra distance-based wallet reward for iOS runs.
  >
  > This flow does not register or change a withdrawal destination. We also operate a separate web service with test-network transfers. The account and SUP history are shared, so movements made elsewhere can appear in iOS history. Existing web destinations stay in place. The iOS app has no transfer controls. Our terms and privacy policy describe both services. Other versions may record pseudonymous activity on a test network. This iOS client no longer sends a blockchain check-in, and its requests do not enqueue blockchain activity.
  >
  > Also in this build: (1) Running courses: during a solo run, "⋯" on the map › Run details › Pick a course. Users can pick a built-in park loop, record a course from a run and share it on a public course board (name, area, route) with likes and a leaderboard; finishing someone else's course gives a few SUP points once a day. (2) Numbers loaded from our server: draw odds, box prices and limits, the link reward count, the minimum supported version ("Update required" screen) and announced time-limited reward multipliers. (3) Switched on from our server: a newer shoe-stat rule set, per account (a fourth stat "Luck", an XP item, a "damaged" state cleared by repair), adds rows to the existing shoe screens; a runner-level row on the Run and Me tabs appears when the server returns a level. No new tabs, purchases or external services. (4) The app reports its version to our server, normally once per day. (5) Visible placeholders that do nothing yet: the "Raise Sdaengi, coming soon" banner on the Run tab and the locked LITE option in first-time setup.

### 4-5-1. 해결 센터 답장 초안

빌드 번호는 실제 제출한 값으로 적는다. 접근 코드가 필요한 경우 App Store Connect의 비공개 심사 메모에서만 제공한다. 실제 화면의 위치와 첫 연결 조건을 그대로 남긴다.

> We replaced the shared wallet page with a dedicated address verification page and separated the signature, one-time request and stored address from web transfers. The optional feature and its 10-draw first-link reward remain visible. The new reward cannot be used through the web minting flow, and the resulting shoes cannot be transferred or withdrawn. Please see the paths and reproduction steps in Review Notes. If the link or its incentive still raises a concern, please identify the screen or behavior so that we can address it directly.

### 4-6. 다른 언어

App Store Connect › 버전 › 오른쪽 위 언어 › 영어(미국) · 일본어 · 중국어(간체) 추가 — 이름 · 간단한 설명은 Play 번역(대화에 드린 것)과 같게,
스크린샷은 `design/appstore-2026-12/screens/{en,ja,zh}_1.png` ~ `_7.png`.
| 언어 | 부제(30) | 키워드(100) |
|---|---|---|
| English | `Run together with your crew` | `running,run,crew,run club,jogging,steps,pedometer,marathon,gps,pace,social run` |
| 日本語 | `クルーと一緒に走るランニング` | `ランニング,ラン,クルー,ジョギング,歩数,万歩計,マラソン,GPS,ペース,ランクラブ` |
| 简体中文 | `和跑团一起跑步` | `跑步,跑团,慢跑,步数,计步器,马拉松,GPS,配速,运动,社交跑步` |

## 5. 심사에서 걸리기 쉬운 것 (미리 막아 둔 것)

| 지침 | 우리 |
|---|---|
| 4.8 Apple 로 로그인 | 넣었다(서버 0138) |
| 5.1.1(v) 앱 안 계정 삭제 | 설정 › 연결된 계정 › 계정 삭제(Apple 토큰 취소 `apple-revoke` — 비밀을 넣어야 실제로 취소된다, 운영-배포후-할일) |
| 5.6.1 직접 만든 리뷰 요청 창 금지 | 아이폰 기본 별점 창만 |
| 3.1.1 앱 안 구매 | 돈으로 사는 것이 없다(뽑기 · 상자 · 아이템은 무료 · 앱 포인트) |
| 2.5.4 백그라운드 위치 | 달리는 동안만 · 정확한 위치 꺼져 있으면 시작하지 않음 · 사용 목적 글 4개 언어 |
| 5.1.2 개인정보 매니페스트 | `PrivacyInfo.xcprivacy` 있음 |
| 수출 규정(암호화) | `ITSAppUsesNonExemptEncryption = false`(일반 HTTPS 만) — 제출 때 묻지 않는다 |
| 2.5.19 기능 공개 | 지갑 주소 확인, 최초 10회, 별도 웹 서비스와의 관계를 4-4와 4-5에 명시한다. 심사자가 기능을 재현할 수 있게 계정 상태와 필요한 외부 앱도 설명한다. |
| 2.2 베타 · 시험판 | 앱이 스스로 "베타"라고 적으면 받지 않는다 — iOS 화면이 쓰는 글에서는 그 말을 뺐다(`ios/tools/strings_ios.json` 이 iOS 에서만 바꾸고, 다시 들어오면 `import_strings.py` 가 멈춘다). 스토어 글 · 심사 메모에도 "베타"라고 쓰지 않는다(초대 코드가 필요한 앱이라고 쓴다) |
