# iOS 1.23.1 (33.4) 제출 글 — 연결 보상 없음 · 대신 iOS 접속 선물 (2026-12-15)

**올린 빌드는 `33.5`**(2026-12-15 05:13 UTC, 커밋 14c26f87 — 사용자). 제출할 때 33.5 를 고르고, 답장의 빌드 번호도 33.5 다.

App Store Connect 에 붙여 넣는 글. 영어를 넣고, 한글은 뜻 확인용이다. 순서와 근거는 [APP-STORE.md](APP-STORE.md) 맨 위 · 3장.
**서버 0148 이 운영에 올라간 뒤에 낸다**(그 전에는 서버가 iOS 첫 연결에 상급 뽑기 10회를 그대로 주고, 접속 선물 함수가 없어 앱이 선물을 받지 못한다).
영어 메모는 애플 한도 4,000자 안이다(코드를 넣고 약 3,930자) — 더 늘리면 다른 줄을 줄인다.
접속 코드 줄은 `access_mode` 가 OPEN 이면 지운다. 코드는 이 파일에 적지 않는다(공개 저장소).

## 심사 메모 (App Review Information › Notes) — 영어, 넣는 것

> StepUP is a social running app. Sign in with Apple or Google. Tap Start on the Run tab to record a run (needs location permission).
> Access code (the service is invite-only for now): enter <CODE> when the app asks for it after sign-in.
>
> Changes since build 33.1 (rejected under 2.5.19):
> - Linking a wallet address no longer gives any reward. We removed the 10 premium draw first-link reward from the app (the button on Shoes › Draw, the line in How to get chances and the card after linking), and our server no longer grants it for links made in the iOS app.
> - Instead, every account receives 10 premium draws once, the first time it signs in to the iOS app, whether or not it links an address. An alert tells the user, and the draws answer in Me › Settings › Help & contact › FAQ describes it. Accounts that already got the same gift in another version of StepUP don't get it again.
> - Linking now uses a dedicated page that only asks for a message signature, not our shared web wallet page.
> - We removed bundled code the iOS app did not use: the wallet sign-in part of an SDK, disabled marketplace screens and unused blockchain strings.
> - The iOS app no longer sends blockchain check-ins, and its requests do not enqueue blockchain activity.
>
> Running shoes are in-app items from draws. Draws come from sign-up and sign-in gifts, running, and boxes bought with SUP points earned in the app; nothing is bought with real money. Odds are shown in Shoes › Draw › How to get chances › Odds by grade.
> SUP points are in-app points earned by walking and running. In the iOS app they are only spent inside the app (boxes, shoe repairs); the app has no way to buy, sell, transfer or withdraw them.
>
> Optional wallet address verification is under Me › SUP history › Wallet address and Me › Settings › Connected accounts. Nothing in the app requires it. It gives no draws, points, shoes or other items and unlocks no feature. Choose MetaMask or OKX Wallet on a device with that app installed. Its browser opens https://stepupcrew.com/link-address with a one-time request. The page only asks for a personal message signature to prove control of a public address; there is no transaction and no fee. An absent or expired request cannot open another service. Return to StepUP to see the linked address. StepUP never receives a private key or seed phrase and does not hold or move any assets.
>
> This flow does not register or change a withdrawal destination. We also operate a separate web service with test-network transfers. The account and SUP history are shared, so movements made there can appear in the iOS history as transfers with an external service. The iOS app has no transfer controls and does not link to that service. Our terms and privacy policy describe both services. Other versions may record pseudonymous activity on a test network.
>
> Also in this build: (1) Running courses: during a solo run, "⋯" on the map › Run details › Pick a course. Users can pick a built-in park loop, record a course from a run and share it on a public course board (name, area, route) with likes and a leaderboard; finishing someone else's course gives a few SUP points once a day. (2) Numbers loaded from our server: draw odds, box prices and limits, the size of the one-time sign-in gift, the minimum supported version ("Update required" screen) and announced time-limited reward multipliers. (3) Switched on from our server: a newer shoe-stat rule set, per account (a fourth stat "Luck", an XP item, a "damaged" state cleared by repair), adds rows to the existing shoe screens; a runner-level row on the Run and Me tabs appears when the server returns a level. No new tabs, purchases or external services. (4) The app reports its version to our server, normally once per day. (5) Visible placeholders that do nothing yet: the "Raise Sdaengi, coming soon" banner on the Run tab and the locked LITE option in first-time setup.

## 심사 메모 — 한글 (뜻 확인용)

> StepUP 은 러닝 크루 SNS 앱입니다. Apple 또는 Google 로 로그인합니다. 러닝 탭의 시작을 누르면 러닝을 기록합니다(위치 권한 필요).
> 접속 코드(지금은 초대받은 분만 쓰는 서비스): 로그인 뒤 앱이 물으면 <코드> 를 입력합니다.
>
> 반려된 빌드 33.1(2.5.19) 이후 바뀐 것:
> - 지갑 주소를 연결해도 이제 아무 보상이 없습니다. 첫 연결 상급 뽑기 10회 보상을 앱에서 뺐고(신발 › 뽑기의 버튼, 기회 받는 방법의 보상 줄, 연결 뒤 보상 카드 포함), 서버도 iOS 앱에서 한 연결에는 이 보상을 주지 않습니다.
> - 대신, 주소 연결과 상관없이 모든 계정이 iOS 앱에 처음 로그인할 때 상급 뽑기 10회를 한 번 받습니다. 받으면 알림이 뜨고, 내 정보 › 설정 › 도움말과 문의 › 자주 묻는 질문의 뽑기 답에 적혀 있습니다. 다른 버전의 StepUP 에서 같은 선물을 이미 받은 계정은 다시 받지 않습니다.
> - 연결은 메시지 서명만 요청하는 전용 확인 페이지를 씁니다. 더 이상 공용 웹 지갑 페이지를 열지 않습니다.
> - iOS 앱이 쓰지 않으면서 묶여 있던 코드를 뺐습니다: 묶인 SDK 의 지갑 로그인 부분, 꺼 둔 거래소 화면, 쓰지 않는 블록체인 글.
> - iOS 앱은 블록체인 출석 기록을 더 보내지 않고, iOS 요청은 블록체인 작업을 만들지 않습니다.
>
> 러닝화는 뽑기로 얻는 앱 안 아이템입니다. 뽑기는 가입 선물과 로그인 선물, 러닝, 앱에서 번 SUP 포인트로 산 상자에서 얻습니다. 실제 돈으로 사는 것은 없습니다. 확률은 신발 › 뽑기 › 기회 받는 방법 › 등급별 확률에 있습니다.
> SUP 포인트는 걷고 달려서 버는 앱 안 포인트입니다. iOS 앱에서는 앱 안(상자, 신발 수리)에서만 쓰며, 앱에서 사고팔거나 보내거나 출금할 방법이 없습니다.
>
> 선택 기능인 지갑 주소 확인은 내 정보 › SUP 내역 › 지갑 주소, 내 정보 › 설정 › 연결된 계정에 있습니다. 앱의 어떤 기능도 이것을 요구하지 않습니다. 뽑기, 포인트, 신발, 그 밖의 아이템을 주지 않고 어떤 기능도 열지 않습니다. 그 지갑 앱이 깔린 기기에서 MetaMask 또는 OKX Wallet 을 고르면, 그 앱의 브라우저가 일회용 요청과 함께 https://stepupcrew.com/link-address 를 엽니다. 페이지는 공개 주소의 소유를 증명하는 개인 메시지 서명만 요청하며, 거래도 수수료도 없습니다. 요청이 없거나 만료되면 다른 서비스를 열 수 없습니다. StepUP 으로 돌아오면 연결된 주소가 보입니다. StepUP 은 개인키나 시드 문구를 받지 않고 자산을 맡거나 옮기지 않습니다.
>
> 이 흐름은 출금 받을 주소를 등록하거나 바꾸지 않습니다. 저희는 시험망 전송이 있는 별도 웹 서비스도 운영합니다. 계정과 SUP 내역은 공유되므로, 그쪽에서 일어난 이동이 iOS 내역에 "외부 서비스와의 SUP 이동"으로 보일 수 있습니다. iOS 앱에는 전송 기능이 없고 그 서비스로 가는 링크도 없습니다. 약관과 개인정보처리방침이 두 서비스를 모두 설명합니다. 다른 버전은 시험망에 가명 활동 기록을 남길 수 있습니다.
>
> 이 빌드에 함께 있는 것: (1) 러닝 코스: 혼자 러닝 중 지도의 "⋯" › 러닝 정보 › 코스 고르기. 공원 코스를 고르거나, 러닝으로 코스를 기록해 공개 코스 게시판(이름, 지역, 경로)에 올리고 좋아요와 순위를 봅니다. 남의 코스를 완주하면 하루 한 번 SUP 포인트를 조금 받습니다. (2) 서버에서 받는 숫자: 뽑기 확률, 상자 가격과 한도, 한 번 주는 로그인 선물의 수, 최소 지원 버전("업데이트가 필요해요" 화면), 미리 알린 기간 한정 보상 배수. (3) 서버가 켜는 것: 계정별 새 신발 능력치 규칙(넷째 능력치 "행운", 경험치 아이템, 수리로 풀리는 "손상" 상태)이 기존 신발 화면에 줄을 더하고, 서버가 레벨을 주면 러닝 · 내 정보 탭에 러너 레벨 줄이 보입니다. 새 탭, 구매, 외부 서비스는 없습니다. (4) 앱은 보통 하루 한 번 서버에 버전을 알립니다. (5) 아직 아무 일도 하지 않는 보이는 자리: 러닝 탭의 "스댕이 키우기, 준비 중" 배너와 첫 설정의 잠긴 LITE 선택.

## 해결 센터 답장 — 영어, 넣는 것

> Thank you for the review. In build 33.5 we removed the reward for linking a wallet address. Linking is now an optional address verification only: it gives no draws, points, shoes or other items and unlocks nothing. We removed the button on Shoes › Draw, the reward line in How to get chances and the reward card after linking, and our server no longer grants anything for this link. Instead, every account receives 10 premium draws once when it first signs in to the iOS app, whether or not it links an address. The feature, where to find it and how to reproduce it are in the app description and the Review Notes. If anything in this build still looks hidden or undocumented, please tell us the screen or behavior and we will address it directly.

## 해결 센터 답장 — 한글 (뜻 확인용)

> 검토해 주셔서 감사합니다. 빌드 33.5 에서 지갑 주소 연결 보상을 뺐습니다. 이제 연결은 선택 사항인 주소 확인일 뿐이며, 뽑기, 포인트, 신발, 그 밖의 아이템을 주지 않고 아무것도 열지 않습니다. 신발 › 뽑기의 버튼, 기회 받는 방법의 보상 줄, 연결 뒤 보상 카드를 뺐고, 서버도 이 연결에 아무것도 주지 않습니다. 대신 주소 연결과 상관없이 모든 계정이 iOS 앱에 처음 로그인할 때 상급 뽑기 10회를 한 번 받습니다. 기능과 위치, 재현 방법은 앱 설명과 심사 메모에 적었습니다. 이 빌드에서 여전히 숨겨지거나 설명되지 않은 것으로 보이는 것이 있으면 화면이나 동작을 알려 주세요. 바로 고치겠습니다.

## 설명 끝 단락

언어별 글은 [APP-STORE.md 4-4](APP-STORE.md#4-4-버전-정보-한국어--다른-언어는-4-6) — 예전 단락의 "처음 연결하면 상급 뽑기 10회 …" 두 문장을 지운 것이다.
