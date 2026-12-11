# App Store 제출 (2026-12-02)

iOS 앱을 App Store 에 내는 차례. 빌드 · 서명 · 업로드는 GitHub 의 Mac(워크플로 `iOS release`)이 하고, 사람은 애플 쪽 계정 · 설정과 App Store Connect 의 글 · 그림만 한다.
비밀(키)은 저장소 · 채팅에 올리지 않는다 — GitHub › Settings › Environments › `app-store` 의 비밀에만.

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

**2026-12-11 — 1.23.1 (33.2)**: 33.1 이 12-11 에 2.5.19 로 다시 반려됐다(두 번째 — "심층 심사" 경고가 붙었다. 또 반려되면 심사가 길어지거나 계정이 위험하다).
지갑 주소 연결 · 신발 거래소 화면 · 체인 글을 iOS 앱에서 모두 뺀 판을 build_number **`33.2`** 로 올린다(5장 2.5.19 줄). 버전 번호는 `1.23.1` 그대로.
**올리기 전에 4-3 · 4-4 · 4-5 · 4-5-1 을 먼저 App Store Connect 에 넣는다**(설명 · 메모 · 개인정보가 빌드와 다르면 같은 까닭으로 또 반려된다).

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
| 사용 데이터 › 제품 상호작용 | 앱 출석 · 앱 판(목적: 앱 기능 · 분석) |

금융 정보는 없다 — 2026-12-11 에 iOS 앱의 지갑 주소 연결을 뺐다. App Store Connect › 앱 개인정보 보호에 넣어 둔 **"금융 정보 › 기타 금융 정보"를 지운다**(`PrivacyInfo.xcprivacy` 에서도 뺐다 — 둘이 같아야 한다).

### 4-4. 버전 정보 (한국어 — 다른 언어는 4-6)

- **이름(30)**: Play 와 같게 — `StepUP: 러닝크루를 위한 SNS 어플`
- **부제(30)**: `크루와 함께 달리는 러닝 앱`
- **프로모션 텍스트(170)**: `번개러닝을 한 번에 열고, 크루와 만나서 또는 랜선으로 함께 달려요. 달린 만큼 러닝화가 자라요.`
- **키워드(100, 쉼표)**: `러닝,달리기,러닝크루,크루,번개러닝,조깅,걸음,만보기,러닝앱,마라톤,운동,GPS,페이스`
- **설명**: Play 의 자세한 설명과 같게(`design/store-2026-12/listing.md`, main 쪽) — 단 "Google 계정 로그인이 필요합니다"는 **"Google 또는 Apple 계정으로 로그인합니다"** 로 바꾼다.
  **설명 맨 끝에 넣어 둔 지갑 주소 연결 단락은 네 언어 모두 지운다**(2026-12-11 — iOS 앱에서 그 기능을 뺐다.
  한국어는 "원하면 내 지갑 주소를 계정에 연결할 수 있어요 …", 영어는 "Optionally, you can link your own wallet address …" 로 시작하는 단락).
  설명 · 프로모션 텍스트 · 키워드 · 스크린샷 어디에도 지갑 · 코인 · NFT · 블록체인 말을 두지 않는다.
- **스크린샷**: 6.9형 아이폰 `design/appstore-2026-12/screens/ko_1.png` ~ `ko_7.png`(1290×2796).
  지금 것은 안드로이드 화면 캡처로 만든 임시본이다 — iOS 화면이 안드로이드와 똑같이 맞으면 iOS 캡처로 바꾼다(애플은 실제 앱 화면을 요구한다).

### 4-5. 심사 정보 (App Review Information)

- 로그인 필요: 예. 심사용 계정은 따로 두지 않는다 — "Sign in with Apple 또는 Google 계정으로 로그인하면 모든 기능을 쓸 수 있습니다."
- 접속 코드(`access_mode` 가 OPEN 이 아니면 — 2026-12-07 에는 CLOSED_BETA): 메모에 심사용 코드와 차례를 적는다. 메모에는 "beta" 대신 "invite-only" 라고 쓴다 —
  "Sign in → enter access code `<코드>`". 코드는 SQL 창 `select admin_access_code_named('<추측할 수 없는 12자>', 20, 60, 'App Store 심사');`
- 메모(영어):
  > StepUP is a social running app. Sign in with Apple or Google. Tap Start on the Run tab to record a run (location permission is required to record the route).
  > Access code (the service is invite-only right now): after signing in, enter `<코드>` when the app asks for an access code. ← `access_mode` 가 OPEN 이면 이 줄을 지운다.
  > Running shoes are in-app items obtained from draws. Draws are earned by running, or opened from boxes bought with SUP points earned in the app; there are no real-money purchases. Drop rates are shown in the app (Shoes › Draw › How to get chances › Odds by grade).
  > SUP points are in-app points earned by walking and running. In the iOS app they are only spent inside the app (boxes, shoe repairs); the app has no way to buy, sell, transfer or withdraw them.
  > No wallet or cryptocurrency functionality: this build (1.23.1, 33.2) has no wallet connection, no wallet-address entry, no link to any wallet app or wallet web page, no NFT, trading or marketplace screen, and no function to send, receive, buy, sell or exchange cryptocurrency. The optional wallet-address link that was in builds 32.1 and 33.1 has been removed completely (screens, code, text and images), together with a paused shoe-marketplace screen.
  > For completeness, outside the iOS app: our Terms of Service and Privacy Policy (Me › Settings › Privacy & permissions) cover every StepUP client (iOS, Android and our website). They describe an optional wallet-address link and a test-network withdrawal of SUP points. Those are offered only on our website and in our Android app; test-network tokens are for testing and have no monetary value. The iOS app neither contains these features nor links to them. As the Privacy Policy explains, our server also writes pseudonymous records of some activity (for example a draw result) to a public test network as an audit log. That is done by our server; the iOS app performs no blockchain operation, and no user wallet, token or payment is involved.

메모의 마지막 단락("For completeness …")은 빼지 않는다 — 앱의 약관 · 개인정보처리방침 줄이 여는 홈페이지 글에 지갑 연결 · 시험망 꺼내기 · 활동 기록(블록체인)이 적혀 있다.
심사자가 그 글을 보고 "앱에 숨긴 기능"으로 읽지 않게, 그것이 iOS 앱 밖의 일임을 우리가 먼저 적는다(사실과 다른 답은 2.3.1(b) 계정 정지 사유 — 없는 척하지 않는다).

### 4-5-1. 2.5.19 반려 답장 (해결 센터 — 2026-12-11 두 번째 반려 1.23.1 (33.1) 에 · 1.23.1 (33.2) 로 낼 때)

App Store Connect › 앱 › 버전 › 해결 센터(App Review 메시지)에 영어로. **빌드 33.2 를 붙이고 4-3 · 4-4 · 4-5 를 고친 뒤에** 보낸다:

> Hello, thank you for the review.
>
> We have removed the wallet feature from the iOS app entirely. In version 1.23.1 (33.2):
>
> - The optional wallet-address link is gone. We deleted the "Wallet address" row in Me › SUP history, the wallet card in Me › Settings › Connected accounts, the "Link a wallet address" button in Shoes › Draw, the wallet chooser sheet (MetaMask / OKX) and the wallet logos, together with all of the code behind them. The app no longer opens any wallet app or wallet web page.
> - We deleted a shoe-marketplace screen whose trading was paused, and its code.
> - We removed every unused localized string from the bundle. The app now ships only the strings its code refers to, and none of them mentions wallets, blockchains, NFTs or a marketplace.
> - We removed the unused "Sign in with Web3" code that came bundled with a third-party backend SDK.
> - Our release build now scans the whole app bundle (executable, text, settings and file names) and stops if wallet- or blockchain-related content is found.
> - We removed the wallet paragraph from the App Description and "Other Financial Info" from App Privacy, because the app no longer collects a wallet address.
>
> What the app does: StepUP records runs, lets crews run together, and gives in-app running shoes from free draws. SUP points are in-app points earned by walking and running and spent inside the app (boxes, shoe repairs). The iOS app has no way to buy, sell, transfer or withdraw them, and nothing in the app is bought with real money.
>
> For completeness: our Terms of Service and Privacy Policy cover every StepUP client (iOS, Android and our website). They describe an optional wallet-address link and a test-network withdrawal of SUP points. Those are offered only on our website and in our Android app; test-network tokens are for testing and have no monetary value. The iOS app neither contains these features nor links to them. Our server also writes pseudonymous activity records to a public test network as an audit log, as the Privacy Policy explains. The iOS app performs no blockchain operation.
>
> Thank you.

"We removed the unused Sign in with Web3 code …" 줄은 낱말 검사(`ios/scripts/ci_words_scan.py`)가 그 코드가 묶음에 없음을 확인한 빌드에만 쓴다(5장).
첫 반려(2026-12-09, 1.23.0 (32.1))에 보낸 답장은 "지갑 주소 연결은 숨긴 기능이 아니라 설명에 적은 선택 기능"이라는 것이었고 받아들여지지 않았다 — 같은 주장을 다시 하지 않는다.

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
| 2.5.19 숨긴 기능 (2026-12-09 · 12-11 두 번 반려 — "cryptocurrency wallet functionality") | **iOS 앱에는 지갑 · 블록체인 · 거래소 기능이 없다**(2026-12-11 — 지갑 연결을 통째로 뺐다). 첫 반려 뒤에는 지갑 주소 연결을 남기고 설명 · 메모에 적었으나(33.1) 같은 까닭으로 다시 반려됐다 — 애플은 화면만이 아니라 묶음 안의 코드 · 글 · 그림 · 설정을 본다. 뺀 것: ① 지갑 주소 연결(연결 시트 · MetaMask / OKX 로고 · 연결된 계정의 지갑 카드 · SUP 내역의 지갑 줄 · 뽑기의 연결 버튼 · `drawPremium` 링크) ② 멈춰 둔 신발 거래소 화면 · API ③ 화면 · 형 · 파일 이름의 "Wallet"(→ `SupHistoryView` · `SupLedger`), 체인 · 민팅 · 거래 원장 글(→ "기타"), 비트코인 · 지갑 아이콘 ④ 쓰지 않는 글 모두 — `import_strings.py` 는 **iOS 코드가 부르는 키만** 싣는다(7,313 → 2,549), 쓰는 글에 그런 낱말이 있으면 멈춘다(허용 목록 없음) ⑤ 개인정보 매니페스트의 금융 정보 ⑥ 묶인 Supabase SDK 의 "Sign in with Web3" 코드(`ios/scripts/ci_supabase.sh` 가 그 API 를 지운 사본을 만든다). **지키는 것은 `ios/scripts/ci_words_scan.py`** — 아카이브한 앱 묶음 전체(실행 파일 · 글 · 설정 · 파일 이름)와 스위프트 소스의 글자(`--sources` — 15바이트 이하 글자는 기계어 안에 숫자로 들어가 실행 파일에서는 안 보인다)에서 지갑 · 블록체인 · 거래소 낱말을 찾아, 예행(`iOS release check`)과 올리기(`iOS release` — 아카이브 직후)에서 멈춘다. 검사가 실행 파일을 제대로 읽었다는 증거로 보여야 할 글자 셋(`--expect` — 우리 긴 글자 · 우리 형 이름 · SDK 형 이름)과 읽은 구역 이름을 로그에 남긴다. 서버 · 안드로이드는 그대로다(첫 연결 선물 0137 도 그대로 — 아이폰 앱에는 연결할 길이 없을 뿐, 안드로이드나 홈페이지에서 연결한 계정의 선물 뽑기는 아이폰에서도 `reward_left` 로 보인다). 코드에 남는 서버 이름(`chain_check_in` — 앱 출석 · `chain_state` · `mint_number` 칸)은 서버 약속이라 그대로다(낱말 검사는 식별자를 낱말로 쪼개어 보므로 걸리지 않는다 — 숨긴 것이 아니라 그 낱말 목록에 없는 이름이다). **글로 숨기지 않는다** — 낱말을 쪼개거나 암호화해 검사를 피하면 그것이 숨긴 기능이다. iOS 에 지갑 · 체인 기능을 다시 넣으려면 3.1.5 에 맞춰 설명 · 메모에 먼저 적고, 낱말 검사의 `ALLOW` 에 까닭과 함께 넣는다. **답장 · 메모에는 iOS 앱이 하는 일만, 서버가 실제로 하는 그대로 적는다** — 홈페이지 지갑 페이지(`stepupcrew.com/wallet.html`)에는 꺼내기 · 넣기가 있고 서버는 아이폰 사용자의 활동도 시험망에 가명으로 기록하므로 "SUP 는 어디서도 꺼낼 수 없다" · "블록체인과 상관없다"고 쓰지 않는다(사실과 다른 답은 2.3.1(b) 계정 정지 사유). **앱 밖에 남은 것(홈페이지 — main 몫)**: 앱의 약관 · 개인정보처리방침 줄이 여는 `terms.html` · `privacy.html` 에 지갑 연결 · SUP 출금 · "앞으로의 온체인 전환"이, 지원 URL 인 홈 첫 화면에 "SUP 는 GIWA 네트워크를 기반으로 해요"가 적혀 있다 — 심사자가 볼 수 있다. 메모 · 답장의 마지막 단락이 이것을 먼저 밝힌다 |
| 2.2 베타 · 시험판 | 앱이 스스로 "베타"라고 적으면 받지 않는다 — iOS 화면이 쓰는 글에서는 그 말을 뺐다(`ios/tools/strings_ios.json` 이 iOS 에서만 바꾸고, 다시 들어오면 `import_strings.py` 가 멈춘다). 스토어 글 · 심사 메모에도 "베타"라고 쓰지 않는다(초대 코드가 필요한 앱이라고 쓴다) |
