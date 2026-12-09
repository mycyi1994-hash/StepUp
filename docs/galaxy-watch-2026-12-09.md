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
