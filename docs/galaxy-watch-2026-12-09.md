# 갤럭시 워치 앱 (2026-12-09)

사용자 "갤럭시핏에 들어갈 앱" → 갤럭시 핏은 삼성 자체 운영체제라 다른 회사 앱을 깔 수 없다 → "갤럭시 워치 앱으로 만들어봐".
갤럭시 워치4부터는 Wear OS 라 앱을 만들 수 있다(워치3 이전 Tizen 은 안 됨).

## 1판이 하는 것

- 폰에서 시작한 러닝을 워치에 보인다: 달린 시간 · 거리 · 페이스(폰 잠금화면 알림과 같은 값).
- 워치에서 일시정지 · 다시 달리기 · 정지(1초 길게). 크루 · 번개 러닝은 정지 버튼이 없다(폰이 끝내기 전에 확인을 묻는 러닝).
- 달리지 않을 때는 오늘 걸음(폰 값).
- 기록 · 보상 셈은 모두 폰 — 워치는 SUP 를 보이지 않는다.

## 안 하는 것(1판)

- 워치에서 러닝 시작: 출발 전 신발 점검을 거쳐야 하고, 안드로이드가 뒤에서 위치 러닝을 켜는 것을 막는다.
- 워치 혼자 기록(워치 GPS · 심박): 폰 없이 달리면 서버로 올리는 길 · 로그인이 따로 필요하다.
- 타일 · 시계 화면 칸 · 진행 중 알림(Ongoing Activity).

## 짜임

| 곳 | 파일 |
|---|---|
| 약속(두 앱이 같은 파일을 컴파일) | `watchlink/src/main/java/com/stepup/watchlink/WatchLink.kt` — 경로 · `WatchRun` 글꼴 |
| 폰 → 워치 | `app/.../wear/WatchBridge.kt` — 데이터 항목 `/stepup/run`, 멈춤 · 끝남은 바로 · 숫자는 5초마다 |
| 워치 → 폰 | `app/.../wear/WatchCommandService.kt` — 메시지 `/stepup/cmd/pause · resume · stop` |
| 워치 앱 | `wear/` — `WatchActivity` · `WatchApp`(Compose for Wear OS), 글 4개 언어 |

폰과 워치는 **applicationId(com.stepup.android) · 서명이 같아야** 이어진다.

## 시험

- CI(Build APK)가 `StepUp-watch-apk`(wear-debug.apk)를 만든다. 같은 실행의 `StepUp-debug-apk` 와 같은 키다 — 둘을 함께 깐다.
  test-apk 의 `StepUp-test.apk` 는 main 에서 다른 키로 다시 서명하므로 이 워치 앱과 이어지지 않는다.
- 워치가 없으면 안드로이드 스튜디오의 Wear OS 에뮬레이터 + 폰(또는 폰 에뮬레이터)을 짝지어 본다. 실제로 차고 뛰는 시험은 워치가 있어야 한다.

## 남은 것

- 스토어: 워치 판은 같은 스토어 항목에 따로 올린다(versionCode 100001 부터), 워치 스크린샷 · Wear OS 심사.
- 2판 후보: 워치에서 시작(폰 알림을 눌러 출발) · 타일 · 진행 중 알림 · 워치 심박.

## 가민 판 (같은 날, 사용자 "가민 판도 만들어줘")

가민 워치는 Wear OS 가 아니라 Connect IQ(언어 Monkey C) — 워치 앱은 `garmin/`(따로 짠다), 폰은 가민 폰 SDK(`com.garmin.connectiq:ciq-companion-app-sdk`)로 `app/.../wear/GarminBridge.kt`.

- 하는 것은 갤럭시 워치와 같다: 러닝 보기 · 일시정지 · 끝내기(가민은 버튼 시계라 START = 일시정지 / 다시, MENU = 끝내기를 묻고) · 크루 · 번개는 끝내기 없음 · 쉬는 동안 오늘 걸음.
- 폰과는 Garmin Connect 앱을 거친다 — 폰에 그 앱이 없으면 GarminBridge 는 아무것도 하지 않는다(설치하라고 묻지 않는다).
- 워치 앱이 켜지면 "hello" → 폰이 바로 지금 러닝을 답한다. 그 뒤로는 달리는 동안 5초마다 · 멈춤 · 끝남에만(가민 블루투스가 느리다). 받는 칸은 `WatchRun.toMap()`.
- 앱 id `458949fcbf5748baac1bb3386764f2f8` — `garmin/manifest.xml` 과 `WatchLink.GARMIN_APP_ID` 가 같아야 한다.
- 대상 기기(manifest): fenix7 · fr255 · fr265 · fr955 · fr965 · venu3 · vivoactive5. 늘릴 때는 manifest 에 기기 id 를 더한다.

**아직 컴파일해 보지 않았다.** 가민 SDK 와 기기 파일은 가민 개발자 계정으로 SDK 관리자에서 받아야 해 CI 에서 못 돈다. 빌드 · 시험:

1. 가민 개발자 계정 → Connect IQ SDK 관리자로 SDK · 기기 받기 → 개발자 키 만들기(`openssl genrsa` … 가민 안내).
2. VS Code 의 Monkey C 확장으로 `garmin/` 을 열어 빌드 → 시뮬레이터(폰 메시지는 시뮬레이터의 "Connection" 메뉴로 흉내).
3. 실제 시계: 빌드한 `.prg` 를 USB 로 `GARMIN/APPS` 에 넣는다. 폰 쪽은 같은 실행의 debug APK.
4. 스토어: Connect IQ 스토어에 따로 올린다(가민 심사).

알고 둔 것: 국제판 가민 펌웨어 일부는 한글 · 일본어 · 중국어 글꼴이 없어 네모로 보일 수 있다(기기 언어 팩). 숫자는 늘 보인다.
