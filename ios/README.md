# StepUp iOS

App Store 에 낼 StepUp 의 iOS 앱(SwiftUI, iOS 17 이상). 안드로이드 **스토어 판**(`BuildConfig.WEB3 = false` — 지갑 · 출금 · 체인 없음)과 같은 앱을 만들고,
서버는 안드로이드와 같은 Supabase 를 쓴다. 지금은 뼈대다 — 로그인 · 접속 코드 문 · 강제 업데이트 · 아래 탭 다섯(자리만).

## Mac 에서 빌드

```sh
brew install xcodegen
cd ios
bash scripts/ci_supabase.sh   # Supabase SDK 사본(Vendor/ — 지갑 로그인 API 를 지운 것, project.yml 이 본다). 처음 한 번 · 판을 올릴 때
xcodegen generate          # project.yml → StepUp.xcodeproj (커밋하지 않는다)
open StepUp.xcodeproj
```

- Xcode 16 이상. 처음 열면 Swift 패키지(supabase-swift · GoogleSignIn · Lottie)를 받는다.
- 시뮬레이터는 서명 없이 돈다. 실제 폰 · 스토어 판은 서명이 필요하다:
  `cp Config/Secrets.example.xcconfig Config/Secrets.xcconfig` 에 `DEVELOPMENT_TEAM`(팀 ID) · `STEPUP_BUNDLE_ID` 를 적고 `xcodegen generate` 를 다시 돌린다.
  Secrets.xcconfig 는 커밋하지 않는다(.gitignore).
- 명령줄: `xcodebuild -project StepUp.xcodeproj -scheme StepUp -destination 'platform=iOS Simulator,name=iPhone 16' CODE_SIGNING_ALLOWED=NO build test`
- CI: `.github/workflows/ios.yml`(ios/ 가 바뀔 때만, macOS 러너 · 비밀 없음).

## 설정 값

| 값 | 어디 | 비고 |
|---|---|---|
| Supabase 주소 · 공개 키 | `Config/Shared.xcconfig` | 안드로이드 `app/build.gradle.kts` 기본값과 같은 공개 값. 서버 비밀 키 · service_role · 비밀번호는 iOS 앱 어디에도 넣지 않는다 |
| 번들 ID | `STEPUP_BUNDLE_ID` | 지금은 자리 값 `com.stepup.ios` — App Store Connect 에 앱을 만들 때 정한다 |
| 구글 iOS 클라이언트 ID | `Secrets.xcconfig` | **아직 없다.** Google Cloud 콘솔에서 번들 ID 로 iOS 클라이언트를 만들고, 그 ID 와 뒤집은 값(URL 스킴)을 적는다. 자리 값이면 구글 버튼이 꺼진다 |
| 구글 웹 클라이언트 ID | `Config/Shared.xcconfig` | 안드로이드와 같은 값(`GIDServerClientID`) — 서버가 받는 토큰의 수신자 |
| App Store 앱 번호 | `STEPUP_APP_STORE_ID` | 업데이트 화면의 버튼이 연다. 비어 있으면 버튼이 꺼진다 |
| 판 | `MARKETING_VERSION` · `CURRENT_PROJECT_VERSION` | 아래 "판 번호" |

## 판 번호

- 보이는 판(`MARKETING_VERSION`)은 안드로이드 versionName 과 같이 간다(지금 1.23.0).
- 빌드 번호(`CURRENT_PROJECT_VERSION`)는 **안드로이드 스토어 versionCode 와 같은 수**(1 ~ 999, 지금 32). 앱은 요청마다 이 값 % 1000 을
  `x-stepup-version` 머리글로 보내고, 서버 문지기(`public.access_gate`, 0120)는 운영자가 정한 `app_min_version_code` 보다 낮으면 426 `update_required` 로 막는다.
  서버는 두 앱을 한 숫자로 보므로, 강제 업데이트를 켤 때는 iOS 판도 그 번호 이상이 스토어에 나가 있어야 한다.
  같은 번호를 두 번 올릴 수 없으면(App Store 는 같은 판 안에서 빌드 번호가 늘어야 한다) `32.1` 처럼 뒤에 붙인다 — 앞 정수만 읽는다.
- 요청에는 `x-stepup-platform: ios` 도 붙인다(서버는 아직 읽지 않는다 — 앱마다 판을 따로 막을 때 쓴다).

## 만든 것

- `project.yml` — 앱 `StepUp` · 단위 검사 `StepUpTests`, 패키지는 정확한 판으로 묶었다(supabase-swift 2.55.8 · GoogleSignIn-iOS 9.2.0 · lottie-spm 4.6.1).
- `StepUp/Info.plist` — 위치(사용 중 · 항상, 백그라운드 러닝) · 걸음 센서(CMPedometer) 권한 글(한국어), 백그라운드 모드(location · remote-notification),
  구글 로그인 URL 스킴, 글꼴 등록. `StepUp.entitlements` — Apple 로 로그인 · `applinks:stepupcrew.com`. `PrivacyInfo.xcprivacy` 뼈대.
- 첫 화면 갈래 `Core/RootStage.swift` — 안드로이드 `StepUpRoot` 차례 그대로: 시작 → 강제 업데이트(러닝 중이면 미룸) → 로그인 → 접속 답 기다림(8초까지) → 접속 코드 → 아래 탭.
- 로그인 `Features/Login/LoginView.swift` — 구글(안드로이드와 같은 nonce 방식: 공급자에 해시, 서버에 원래 값) + Apple 로 로그인(심사 지침 4.8).
  세션은 supabase-swift 기본 저장소(키체인).
- 서버 `Data/SupabaseService.swift` — supabase-swift 하나, 모든 부름이 `send` 를 지나 426 · 403 을 앱 상태로 올린다(426 뒤 5분은 서버에 보내지 않음 — 안드로이드와 같다).
  접속 코드 문 `Core/AccessGateStore.swift`(안드로이드 `core/AccessGate.kt`).
- 디자인 `Design/` — 색(안드로이드 `StepUpUi.kt` 의 블랙 · 화이트블루, 기기 설정 따르기) · 글자 단계 · 여백 · `PrimaryButton`.
  글꼴 Paperlogy · Saira Condensed SemiBold(안드로이드 `res/font` 와 같은 파일).
- 글 `Resources/*.lproj` — 안드로이드 문자열(en · ko · ja · zh-Hans)을 **키 그대로** 옮긴 것. 화면에서는 `L("tab_run")` · `L("notification_steps", 1200)`.
  안드로이드 글을 바꾸면 `python3 ios/tools/import_strings.py` 를 돌려 함께 커밋한다(CI 가 `--check` 로 본다). 손으로 고치지 않는다.
  iOS 에서만 다르게 쓰는 글은 `ios/tools/strings_ios.json`(네 언어 · 같은 키) — 지금은 "베타"라는 말을 뺀 여섯 줄(App Store 심사 2.2).
- 아래 탭 다섯(러닝 · 함께 뛰기 · 신발 · 아이템 · 내 정보) — 제목만 있는 자리. 예시 숫자 · 가짜 잔액은 그리지 않는다.
- 앱 아이콘 — `design/brand/stepup-app-icon.webp` 를 1024 정사각(남색 바탕 채움)으로.

## 다음

1. **서버**: 지금 문지기(0126)는 구글로 묶인 계정만 들인다 — Apple 로 로그인한 계정은 403 `access_required`(hint `email_not_allowed`)로 막힌다.
   `access_gate` 의 공급자 검사와 가입 훅 `hook_before_user_created`(켜 두었으면 구글이 아닌 가입을 403 으로 거절)에 `apple` 을 더해야 한다. Supabase 대시보드에서 Apple 공급자를 켜고(번들 ID 를 Client ID 로),
   Google 공급자의 허용 클라이언트 ID 에 iOS 클라이언트 ID 를 더한다.
2. 웹에 `/.well-known/apple-app-site-association`(팀 ID + 번들 ID) — 공유 링크(`/f/<id>` 등)가 앱으로 열리게.
3. 첫 화면들: 시작 안내 · 첫 설정 · 로그인 시안 · 접속 코드 모달(안드로이드 `AccessCodeModal`) · 업데이트 화면.
4. 러닝: CoreLocation(백그라운드 위치) · CMPedometer · 기록 저장 · 올리기(`record_session`) — 안드로이드 `RunDistance` · 내구도 · 과속 규칙과 같은 셈.
5. 탭 화면을 안드로이드 순서대로. 푸시(APNs — `aps-environment` 권한 · 서버 push-send 에 APNs 길), 권한 글의 다른 언어(InfoPlist.strings).
6. 스토어 판 규칙: 블록체인 화면 없음 · 결제는 인앱결제만 · 확률 표(뽑기)는 서버 값 그대로.
