# iOS 1.23.1 (33.4) 제출 글 — 연결 보상 없음 · 대신 iOS 접속 선물 (2026-12-15)

**올린 빌드는 `33.5`**(2026-12-15 05:13 UTC, 커밋 14c26f87 — 사용자). 제출할 때 33.5 를 고르고, 답장의 빌드 번호도 33.5 다.

App Store Connect 에 붙여 넣는 글. 영어를 넣고, 한글은 뜻 확인용이다. 순서와 근거는 [APP-STORE.md](APP-STORE.md) 맨 위 · 3장.
**서버 0148 이 운영에 올라간 뒤에 낸다**(그 전에는 서버가 iOS 첫 연결에 상급 뽑기 10회를 그대로 주고, 접속 선물 함수가 없어 앱이 선물을 받지 못한다).
메모 칸은 심사자가 테스트하는 데 필요한 것 — 반려된 빌드에서 뺀 것 · 더한 것 · 테스트 방법 · 서버가 정하는 것(사용자 "이건 메모라니까" · "뺀 것이 없으면 테스트할 사람에게 도움이 안 된다" — 약 1,900자).
접속 코드 줄은 "물으면" 이라 `access_mode` 가 OPEN 이어도 둬도 된다. 코드는 이 파일에 적지 않는다(공개 저장소) — 만들기는 APP-STORE.md 4-5.

## 심사 메모 (App Review Information › Notes) — 영어, 넣는 것

> Sign in with Apple or Google. If the app asks for an access code, enter <CODE>.
>
> Removed in build 33.5 (compared with the build rejected under 2.5.19):
> - The reward for linking a wallet address (10 premium draws): the link button on Shoes › Draw, the reward line in How to get chances and the reward card after linking. Our server no longer grants it for links made in the iOS app.
> - The wallet sign-in part of a bundled SDK, the disabled marketplace screens, unused blockchain strings and the app's blockchain check-ins.
> - Linking no longer opens our shared web wallet page. It opens a page that only asks for a message signature.
>
> Added: each account gets 10 premium draws once, on its first sign-in to the iOS app, whether or not it links an address. An alert shows it, and the FAQ in Me › Settings › Help & contact describes it.
>
> How to test:
> - Run: Run tab › Start (location permission needed). Courses: during a solo run, "⋯" on the map › Run details › Pick a course.
> - Draws: Shoes › Draw. Odds: Shoes › Draw › How to get chances.
> - Wallet address (optional): Me › Settings › Connected accounts › MetaMask or OKX Wallet (that app must be installed). One message signature only. No transaction, no fee, no reward, and the premium draw count does not change.
> - SUP points are earned by walking and running and only spent in the app (boxes, repairs). There are no in-app purchases, and the app cannot buy, sell, transfer or withdraw SUP.
>
> Set from our server: draw odds, box prices, the gift size, the minimum version, reward-boost events, and per account extra shoe-stat rows (Luck, an XP item, a damaged state) and a runner-level row. The "Raise Sdaengi, coming soon" banner and the locked LITE option do nothing yet. SUP history can show transfers made in our separate web service, which shares the account; the iOS app has no transfer feature and no link to it.

## 심사 메모 — 한글 (뜻 확인용)

> Apple 또는 Google 로 로그인합니다. 앱이 접속 코드를 물으면 <코드> 를 입력합니다.
>
> 빌드 33.5 에서 뺀 것(2.5.19 로 반려된 빌드와 비교):
> - 지갑 주소 연결 보상(상급 뽑기 10회): 신발 › 뽑기의 연결 버튼, 기회 받는 방법의 보상 줄, 연결 뒤 보상 카드. 서버도 iOS 앱에서 한 연결에는 이 보상을 주지 않습니다.
> - 묶인 SDK 의 지갑 로그인 부분, 꺼 둔 거래소 화면, 쓰지 않는 블록체인 글, 앱의 블록체인 출석 기록.
> - 연결할 때 공용 웹 지갑 페이지를 더 열지 않습니다. 메시지 서명만 요청하는 페이지를 엽니다.
>
> 더한 것: 주소 연결과 상관없이 계정마다 iOS 앱에 처음 로그인할 때 상급 뽑기 10회를 한 번 받습니다. 알림이 뜨고, 내 정보 › 설정 › 도움말과 문의의 자주 묻는 질문에 적혀 있습니다.
>
> 테스트 방법:
> - 러닝: 러닝 탭 › 시작(위치 권한 필요). 코스: 혼자 러닝 중 지도의 "⋯" › 러닝 정보 › 코스 고르기.
> - 뽑기: 신발 › 뽑기. 확률: 신발 › 뽑기 › 기회 받는 방법.
> - 지갑 주소(선택): 내 정보 › 설정 › 연결된 계정 › MetaMask 또는 OKX Wallet(그 앱이 깔려 있어야 함). 메시지 서명 한 번만 요청합니다. 거래, 수수료, 보상이 없고 상급 뽑기 수도 바뀌지 않습니다.
> - SUP 포인트는 걷고 달려서 벌고 앱 안(상자, 수리)에서만 씁니다. 인앱 결제가 없고, 앱에서 SUP 를 사고팔거나 보내거나 출금할 수 없습니다.
>
> 서버에서 정하는 것: 뽑기 확률, 상자 가격, 선물 수, 최소 버전, 보상 이벤트, 그리고 계정별 신발 능력치 줄 추가(행운, 경험치 아이템, 손상 상태)와 러너 레벨 줄. 러닝 탭의 "스댕이 키우기, 준비 중" 배너와 잠긴 LITE 선택은 아직 아무 일도 하지 않습니다. 계정을 함께 쓰는 저희 별도 웹 서비스에서 한 이동이 SUP 내역에 보일 수 있습니다. iOS 앱에는 전송 기능도, 그 서비스로 가는 링크도 없습니다.

## 해결 센터 답장 — 영어, 넣는 것

> Thank you for the review. In build 33.5 we removed the reward for linking a wallet address. Linking is now an optional address verification only: it gives no draws, points, shoes or other items and unlocks nothing. We removed the button on Shoes › Draw, the reward line in How to get chances and the reward card after linking, and our server no longer grants anything for this link. Instead, every account receives 10 premium draws once when it first signs in to the iOS app, whether or not it links an address. We also removed bundled code the app did not use: the wallet sign-in part of an SDK, disabled marketplace screens and unused blockchain strings. The feature, where to find it and how to reproduce it are in the app description and the Review Notes. If anything in this build still looks hidden or undocumented, please tell us the screen or behavior and we will address it directly.

## 해결 센터 답장 — 한글 (뜻 확인용)

> 검토해 주셔서 감사합니다. 빌드 33.5 에서 지갑 주소 연결 보상을 뺐습니다. 이제 연결은 선택 사항인 주소 확인일 뿐이며, 뽑기, 포인트, 신발, 그 밖의 아이템을 주지 않고 아무것도 열지 않습니다. 신발 › 뽑기의 버튼, 기회 받는 방법의 보상 줄, 연결 뒤 보상 카드를 뺐고, 서버도 이 연결에 아무것도 주지 않습니다. 대신 주소 연결과 상관없이 모든 계정이 iOS 앱에 처음 로그인할 때 상급 뽑기 10회를 한 번 받습니다. 앱이 쓰지 않던 묶인 코드(SDK 의 지갑 로그인 부분, 꺼 둔 거래소 화면, 쓰지 않는 블록체인 글)도 뺐습니다. 기능과 위치, 재현 방법은 앱 설명과 심사 메모에 적었습니다. 이 빌드에서 여전히 숨겨지거나 설명되지 않은 것으로 보이는 것이 있으면 화면이나 동작을 알려 주세요. 바로 고치겠습니다.

## 설명 끝 단락

언어별 글은 [APP-STORE.md 4-4](APP-STORE.md#4-4-버전-정보-한국어--다른-언어는-4-6) — 예전 단락의 "처음 연결하면 상급 뽑기 10회 …" 두 문장을 지운 것이다.
