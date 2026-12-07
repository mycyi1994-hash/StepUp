<div align="center">

<img src="design/brand/stepup-logo-tagline-on-navy.webp" alt="StepUp — Run. Earn. Level up." width="560">

**[GIWA](https://giwa.io) 체인 기반 Move-to-Earn 러닝 앱.**
혼자 또는 크루와 달리고, **SUP**를 모으고, 신발을 키웁니다 — 모든 러닝은 서버가 판정하고 GIWA 에 기록됩니다.

[![Platform](https://img.shields.io/badge/platform-Android%208.0%2B-3DDC84)](#-써-보기)
[![targetSdk](https://img.shields.io/badge/targetSdk-36-1166FF)](#-기술-스택)
[![Kotlin](https://img.shields.io/badge/Kotlin-2.0.21-7F52FF)](#-기술-스택)
[![Compose](https://img.shields.io/badge/Jetpack%20Compose-Material%203-4285F4)](#-기술-스택)
[![Chain](https://img.shields.io/badge/chain-GIWA%20Sepolia%2091342-0A76FD)](#-giwa-연동)

**[Google Play](https://play.google.com/store/apps/details?id=com.stepup.android)** · **[테스트 APK](#-써-보기)** · **[stepupcrew.com](https://stepupcrew.com)** · **[공식 영상](https://youtu.be/LUJnsoDJ1QA)** · **[로드맵](docs/ROADMAP.md)**

[English](README.md) · **한국어**

</div>

---

## 📌 현재 상태

| | 2026-11-30 기준 |
|---|---|
| **제품** | 네이티브 안드로이드 앱. [Google Play](https://play.google.com/store/apps/details?id=com.stepup.android)에 **접속 코드 비공개 베타**로 올라가 있습니다. 스토어 판은 1.17.1, 1.22.0 은 공개 테스트 APK 에 있고 다음 스토어 판입니다. |
| **정산** | 모든 러닝은 서버 함수 하나(`record_session`)가 판정합니다. 앱은 잰 값(걸음 · 시간 · GPS 경로 · 신은 신발)만 보내고, 보상은 서버가 정합니다. |
| **GIWA** | **GIWA Sepolia(91342)** 에 컨트랙트 6개와 **18종 스키마**의 EAS 기록 파이프라인이 돌고 있습니다. 릴레이어가 보낸 거래는 2026-11-30 기준 **9,988건**입니다(종류별로 마지막으로 센 2026-11-18 에는 664건 · 실패 0 — [기록](docs/체인-기록-현황-2026-11-18.md)) — 사용자는 서명도 가스비도 필요 없습니다. |
| **규모** | Kotlin 449개 파일(약 14.4만 줄) · 문자열 약 6,270개 × 4개 언어 · SQL 마이그레이션 130개 · 앱 검사 1,300개 이상 · 컨트랙트 검사 78개 · 어테스터 · 웹 검사 99개 |
| **다음** | 스토어 1.22 · 베타 안정화, 그다음 오픈 베타 — [로드맵](#-로드맵) |

**안 된 것**도 [알려진 한계](#-알려진-한계)에 그대로 적었습니다.

---

## 📱 화면

<p align="center">
  <img src="docs/screenshots/01-home.png" width="158" alt="러닝 홈">
  <img src="docs/screenshots/02-run-complete.png" width="158" alt="러닝 완료">
  <img src="docs/screenshots/03-flash-run.png" width="158" alt="번개러닝">
  <img src="docs/screenshots/04-shoes.png" width="158" alt="신발">
  <img src="docs/screenshots/05-profile.png" width="158" alt="내 정보">
</p>
<p align="center"><sub>러닝 홈 · 러닝 완료 · 번개러닝(누구나 모이는 모임) · 신발 · 내 정보</sub></p>

CI 가 이 코드를 에뮬레이터에서 돌려 찍은 화면입니다(1.22.0 · 시험용 데이터 · 로그인 전이라
SUP 잔액이 비어 있습니다). 앱은 기기 테마를 따르며, 밝은 테마도 같은 구성입니다.

---

## 💡 StepUp 은 무엇인가요

대부분의 피트니스 앱은 만보기에서 멈추고, 대부분의 M2E 앱은 토큰 수도꼭지에서
멈춥니다. StepUp 은 **먼저 완결된 러닝 앱**입니다 — GPS 기록, 크루, 함께 달리기,
신발 수집. 그 위에 서버가 지킬 수 있고 GIWA 가 기록할 수 있는 경제를 얹었습니다.

**문제**

1. **피트니스 앱은 남을 이유가 없습니다.** 연속 기록이 끊기면 앱은 지워집니다.
2. **M2E 앱은 토큰 말고 존재 이유가 없습니다.** 배출이 줄면 DAU 도 같이 줍니다.
3. **웹2 사용자를 체인에 올리는 일은 가혹합니다.** 시드 구문과 가스비가 첫 러닝 전에 이탈을 만듭니다.

**StepUp 의 답**

1. **함께 달리는 것이 제품입니다.** 크루, 대기실, 동시 출발, 크루 공용 체력,
   가까이서 또는 원격으로 모이는 번개러닝. 보상 규칙은 일부러 실제로 함께 달린
   사람 쪽으로 기울어 있습니다.
2. **배출은 노력에 묶여 있고, 서버가 지킵니다.** 보상은 기록된 러닝에서만,
   GPS 경로가 확인한 걸음에만, 하루 에너지와 신발 내구도가 남은 동안에만, 하루
   최대치 아래에서 쌓입니다. 경제 불변식은 숫자를 바꿀 때마다 CI 에서 돕니다.
3. **체인은 원할 때까지 보이지 않습니다.** 구글로 로그인하고 달리면 됩니다.
   활동은 릴레이어가 대신 GIWA 에 기록하고, 지갑은 나중에 서명 한 번으로 연결합니다.

---

## 📥 써 보기

| 어디서 | 무엇 |
|---|---|
| **Google Play** | [Google Play 의 StepUp](https://play.google.com/store/apps/details?id=com.stepup.android) — 스토어 판. 출금 · 체인 화면은 **빠져** 있습니다([GIWA 연동](#-giwa-연동) 참고). |
| **테스트 APK** | [`StepUp-test.apk`](https://github.com/mycyi1994-hash/StepUp/releases/download/test-apk/StepUp-test.apk) — `main` 에 합칠 때마다 CI 가 다시 만듭니다. Web3 기능(지갑 연결 · 체인 기록 화면 · 테스트넷 출금)이 켜져 있습니다. Android 8.0 이상. |
| **스토어 판 미리 보기** | [`StepUp-store-preview.apk`](https://github.com/mycyi1994-hash/StepUp/releases/download/test-apk/StepUp-store-preview.apk) — 같은 코드에 스토어 설정. 테스트 APK 위에 덮어 깔립니다. |
| **웹** | [stepupcrew.com](https://stepupcrew.com) — 소개 · 출시 이벤트 · 약관. |

**접속.** 베타는 서버가 확인하는 접속 코드로 들어갑니다. 심사용 접속 수단은
제출 자료와 함께 따로 전달합니다 — 코드와 비밀번호는 이 공개 저장소에 올리지 않습니다.

APK 설치: 폰에서 링크를 열고 브라우저의 설치를 허용한 뒤, 첫 실행 때
**신체 활동** · **정확한 위치** · **알림** 권한을 허용합니다.

### 어느 빌드가 어느 코드인가

실제로 도는 프로덕트를 이 저장소와 맞대어 보려면 **테스트 APK** 를 쓰세요 —
`main` 과 일치하는 빌드입니다.

| 도는 것 | 만든 코드 | 확인하는 법 |
|---|---|---|
| **테스트 APK** | `main` — 합칠 때마다 CI 가 다시 만들고 서명합니다 | APK 옆의 [`StepUp-test.json`](https://github.com/mycyi1994-hash/StepUp/releases/download/test-apk/StepUp-test.json) 과 릴리스 제목에 커밋이 적혀 있습니다 |
| **Google Play 판** | 태그 [`v1.17.1`](https://github.com/mycyi1994-hash/StepUp/tree/v1.17.1)(2026-10-29) | 스토어 판은 `main` 보다 뒤에 있습니다. 그 뒤에 더한 화면(아이템 탭 · 러너 레벨 · 강화 경험치 · 1.22 디자인)은 1.22 가 스토어에 나갈 때까지 테스트 APK 에 있습니다 |
| **서버** | `main` 의 `supabase/migrations/` | *Deploy server schema* 가 서버 검사를 통과한 뒤 합칠 때 올립니다 |
| **어테스터 워커** | `main` 의 `attester/` | 그 폴더가 바뀔 때마다 *Deploy attester* 가 올립니다 |
| **웹사이트** | `main` 의 `web/` | Cloudflare Pages 가 폴더를 그대로 올립니다 |
| **컨트랙트** | `contracts/contracts/` | 여섯 개(v2 다섯 + `StepUpSneakersV3`) 모두 탐색기에서 소스 검증이 끝났습니다. v3 주소는 이 저장소의 바이트코드에서도 그대로 나옵니다(`contracts/test/V3.test.js`) |

경제 스위치(어느 규칙이 켜져 있는지 · 베타 접속 방식 · 멈춘 기능)는 코드가 아니라
서버 설정입니다 — 지금 상태는 [만들었지만 꺼 둔 것](#만들었지만-꺼-둔-것)에 있습니다.

---

## ✨ 지금 되는 것

### 러닝

- **시작을 누른 순간부터 기록** — 포그라운드 서비스(`health|location`)가 화면을
  꺼도, 앱을 바꿔도, 프로세스가 죽었다 살아나도 이어집니다(저장 · 복구).
- **지도 앱 같은 위치** — 구글 위치 서비스(없으면 기기 위치)로 받고, 러닝 탭에
  들어오자마자 미리 잡아 둡니다. 실내 떨림은 거르고, 위치는 잰 시각으로 재서
  화면이 꺼져 묶여 온 위치도 거리가 빠지지 않습니다.
- **달리는 중 화면** — 실제 지도 타일 · 경로 · 랩(1km 자동 + 수동) · 페이스 ·
  두 손가락 확대. 잠금화면 현황과 Android 16 실시간 알림에 시간 · 거리 · 페이스 ·
  신발 내구도가 보입니다.
- **정직한 안전장치** — 25km/h 를 30초 넘기면 경고 뒤 멈춤, 30초 넘게 서 있으면
  알림, 내구도 낮음 알림, 적립이 0 일 때는 까닭 한 줄.

### 함께 달리기

- **크루** — 만들기 · 신청 가입 · 명단 · 사진 되는 크루 채팅 · 게시판 ·
  주간 크루 / 개인 순위 · 이야기 지도 · 땅따먹기.
- **대기실** — 진행자가 코스(또는 자유 러닝) · 같이 / 원격 · 시각 · 정원을
  정하고, 모두 준비하면 서버 시계 하나에 맞춰 출발합니다.
- **크루 러닝** — 그날의 크루 공용 체력을 달리는 사람이 실시간으로 씁니다.
  인원 보너스는 실제로 함께 달린 사람에게만(10분 · 경로 확인 걸음 1,500 · 목표
  거리의 절반).
- **번개러닝** — 누구나 모이는 모임. 같이 또는 원격, 같은 대기실.

### 신발

- **여섯 등급** — 일반 · 레어 · 에픽 · 레전더리 · 레드라인 · 피니시. 뽑기 도감
  70종과 예전 디자인 52종.
- **확률을 밝힌 뽑기** — 앱 안 확률 표는 뽑기가 쓰는 서버 표를 그대로 읽습니다.
  뽑기 씨앗은 쓰기 전에 체인에 약속하고, 공개된 씨앗으로 누구나 다시 굴려 볼 수
  있습니다(`draw_verify`).
- **실패 없는 강화** — 남는 신발이 경험치가 됩니다. 레벨이 오르면 포인트를 받아
  효율 · 착화감 · 내구도에 나눕니다.
- **내구도와 수리** — 달린 1분마다 5 닳고, 수리비는 그 신발이 버는 힘에 비례합니다.

### 성장과 보상

- **러너 레벨** — 경로로 확인된 걸음 1만마다 1레벨(최대 30). 하루 에너지를
  정하고 상자와 배지를 줍니다.
- **오늘의 보상** — 내 걸음 목표 · 연속 · 출석과 러닝 상자.
- **아이템** — 러닝 부스터 · 보상 2배권 · 에너지 드링크 · 내구도 / 에너지
  초기화권. 출발 전에 고르거나 바로 씁니다.
- **업적 100종**(13개 카테고리) · 러닝 기록 · 러닝별 상세.

### 운영

- **운영자 페이지**(`web/ops/`) — 푸시와 함께 아이템 지급 · 시간 한정 보상
  이벤트 · 경제 설정 · 되돌리기. 키 세션 · 잠금 · 감사 기록.
- **접속 코드** — 비공개 / 공개 베타를 서버의 요청 전 문지기가 막습니다.
- **강제 업데이트** · 앱 안 업데이트 소식 · 스스로 업데이트하는 테스트 APK.
- **언어** — English · 한국어 · 日本語 · 中文, 앱에서 따로 바꿀 수 있습니다.

### 만들었지만 꺼 둔 것

심사자가 코드에서 보게 될 것이라 그대로 적습니다.

| 기능 | 상태 | 까닭 |
|---|---|---|
| 경제 5판(능력치 넷 + 행운) | 서버 0130 · 0131 과 앱 화면이 들어가 있고 시험 계정에만 켜 둠 | 공지와 그림자 기간이 먼저 |
| 신발 거래소 | 서버 · 앱 완성, 거래 멈춤 | 수수료 · 시세 하한 · 부계정 규칙을 정한 뒤 재개(M10) |
| 신발 NFT 발행 · 꺼내기 | 2026-10-17 부터 멈춤 | v3 컨트랙트는 4등급만 압니다. 6등급 v4 는 M11 |
| AI 코칭 | 화면 · 서버 스키마는 있고 꺼져 있음 | 공급자 · 예산 · 동의 문구 미정 |
| 러닝 챌린지 · 추천 코스 · 다이어트 모드 | "준비 중"으로 잠금 | 혼자 러닝 · 크루 러닝이 먼저 |
| 친구 초대 | 베타 동안 멈춤 | 오픈 베타 때 다시 |

---

## 💰 경제 (SUP)

SUP 는 **서버가 정산하는 앱 안 포인트**입니다. 스토어 판에는 현금화 길이 없고,
테스트넷 출금은 테스트 판에만 있습니다. 규칙은 서버 설정이라 앱 배포 없이
바뀌고, 바꿀 때마다 아래 불변식 검사를 통과해야 합니다.

| 규칙 | 지금 |
|---|---|
| **SUP 가 생기는 곳** | 기록된 러닝뿐. `record_session` 이 *보상 걸음*(GPS 경로가 확인한 걸음)으로 금액을 셈합니다. 앱이 보낸 숫자는 믿지 않습니다. |
| **하루 에너지** | 러너 레벨이 정합니다. 새 계정은 하루 약 20분, 레벨마다 +2분, 지금은 약 36분까지. |
| **신발** | 등급과 능력치가 버는 속도를 정합니다. 달린 1분마다 5 닳고, 다 닳은 뒤의 걸음은 30% 만 적립. |
| **하루 최대** | 하루 SUP 합은 그 신발로 1시간 버는 값의 4배까지(가입 첫 주는 절반). |
| **운** | 러닝마다 서버가 굴린 0.7 ~ 1.3 배. |
| **함께** | 인원 보너스와 크루원 신발과의 8 : 2 섞기 — 확인된 함께 달린 사람에게만, 그들이 올릴 때마다 정산. |
| **쓰는 곳** | 수리 · 상자(40 · 600 SUP) · 남는 신발을 태우는 강화. |
| **뽑기 확률** | 무료: 일반 79% · 레어 20% · 에픽 1%. 상급: 레어 60% · 에픽 28% · 레전더리 9% · 레드라인 2.5% · 피니시 0.5%. |

**서버가 막는 부정:** 과속(앱에서도 멈춤) · 사본 경로 · 가입 전 러닝 · 경로 없는
러닝 상한 · 새 계정의 함께 달리기 보너스 24시간 바닥 · 예전 앱을 거절하는 버전 문.

**경제 숫자를 바꿀 때마다 CI 에서**

```bash
python3 tools/economy_sim/check.py           # 불변식: 운이 가장 나쁜 날에도 걸어서 남는다 · 강화하면 덜 남지 않는다 · 수리하는 쪽이 늘 낫다 …
python3 tools/economy_sim/pace.py --check    # 만렙까지 걸리는 시간이 목표 범위 안
python3 scripts/check-economy-twin.py        # 앱의 기본 상수 = 서버 값
```

설계 기록: [경제 4판](docs/economy-v4-2026-11-18.md) ·
[경제의 뿌리](docs/economy-roots-2026-11-21.md) ·
[함께 달리기 보너스](docs/together-bonus-fix-spec-2026-11-21.md) ·
[경제 5판 만든 것](docs/stat-overhaul-v5-build-2026-11-29.md).
온체인 공급 설계는 [TOKENOMICS.md](docs/TOKENOMICS.md) — 2026-07 에 쓴 문서라
걸음당 배출 숫자는 경제 4판 이전 값입니다.

---

## 🔗 GIWA 연동

여기 있는 것은 모두 **GIWA Sepolia(체인 91342)** 입니다. Solidity 0.8.28 ·
OpenZeppelin 5.x · Hardhat.

### 컨트랙트

| 컨트랙트 | 주소 | 역할 |
|---|---|---|
| `SUPToken` | [`0x55B48827…38Dbb1F6`](https://sepolia-explorer.giwa.io/address/0x55B4882797a365FEAa29F3267437b17F38Dbb1F6) | ERC-20 + Permit. 10억 SUP 를 한 번만 발행 — **발행 함수가 없습니다** |
| `RewardDistributor` | [`0x3b99358c…69ac3FE0`](https://sepolia-explorer.giwa.io/address/0x3b99358cE05Ee74e6EaD5c5C799B462f69ac3FE0) | 서버가 확정한 꺼내기를 일일 예산 · 1회 상한 안에서 지급. withdraw · sweep · rescue 없음 |
| `StepUpSneakers` | [`0x3Da82CF9…c6080019`](https://sepolia-explorer.giwa.io/address/0x3Da82CF9d749B0cCcA3DB1b9cA3C68B7c6080019) | ERC-721(v2) — 서버 서명 발행 · 반환, 무료 신발 전송 잠금(ERC-5192), 하루 상한 |
| `SupVault` | [`0x76fDAc77…3FBBbd5c`](https://sepolia-explorer.giwa.io/address/0x76fDAc77a9fb4Ec6c5Abb96941eFd8D93FBBbd5c) | SUP 를 앱으로 넣는 금고. 나가는 길은 보상 풀뿐 |
| `CourseRegistry` | [`0xd0FC89bA…582fF3Ab`](https://sepolia-explorer.giwa.io/address/0xd0FC89bA5067b75670D9672f6AF66853582fF3Ab) | 코스 작성자 · 완주 기록 |
| `StepUpSneakersV3` | [`0xf5767420…e0e85177`](https://sepolia-explorer.giwa.io/address/0xf57674209f73E4bA8444a5d75693004eE0e85177) | ERC-721 + ERC-4906 — 뽑는 순간 금고 발행, 강화 · 수리 때 스탯 반영. CREATE2 배포 |

역할은 키를 나눠 둡니다 — 관리자(2단계 이전) · 금고 · SUP 서명 · 신발 서명 ·
긴급 정지(정지만) · 릴레이어. 서명 키가 새도 온체인 하루 상한 안에 묶입니다.
v2 는 2026-09-25 에 배포했고 보상 풀에 5천만 SUP 가 들어 있습니다:
[`giwaSepolia-v2.json`](contracts/deployments/giwaSepolia-v2.json) ·
[`giwaSepolia-v3.json`](contracts/deployments/giwaSepolia-v3.json) ·
[contracts/README.md](contracts/README.md). v1 데모 배포(2026-07-31)는
은퇴했고, 그 소스는 저장소에서 지웠습니다.

### 활동 기록 (EAS)

서버가 사용자가 실제로 한 일을 줄 세우면, Cloudflare Worker 릴레이어가 2분마다
GIWA 의 EAS(`0x4200…0021`)에 기록합니다.

- **실제로 한 일 하나 = 거래 최대 하나.** 러닝 증명 · 러닝 정산 · 신발 주행 ·
  뽑기 · 씨앗 약속과 공개 · 강화 · 수리 · 포인트 · 거래 · 크루 가입 · 크루 러닝 ·
  함께 출발 · 번개 출석 · 하루 목표 · 출석 · 코스 완주 · 배지 — 스키마 18종
  ([`attester/src/eas.js`](attester/src/eas.js)).
- **가스비 없음 · 관문 아님.** 릴레이어
  [`0x307FD2D7…F868DC8`](https://sepolia-explorer.giwa.io/address/0x307FD2D78cDD62eaAA61FbC3fB5FF3677F868DC8)
  가 냅니다. 기록이 실패해도 앱에서 한 일은 그대로 됩니다.
- **나중에 대조.** 기록마다 서버 스냅숏의 소금 친 해시를 함께 올립니다.
  `attester/scripts/audit.mjs` 로 체인과 맞대어 봅니다.
- **개인정보 최소.** 위치 · 경로 · 이름 · 이메일 · 계정 번호 · 걸음 수는 올리지
  않습니다. 사람은 사람마다 다른 가명으로 나오고, 계정을 지우면 그 비밀값이 함께
  지워져 옛 기록을 다시 이을 수 없습니다.

릴레이어 거래를 직접 다시 세어 볼 수 있습니다.

```bash
curl -s https://sepolia-explorer.giwa.io/api/v2/addresses/0x307FD2D78cDD62eaAA61FbC3fB5FF3677F868DC8/counters
```

무엇을 하면 어떤 거래가 생기는지: [온체인 거래 발생 지도](docs/온체인-거래-발생-지도.md).

### 지갑

- **연결** — OKX · MetaMask · Rabby 중에 고르면 그 지갑 앱 안 브라우저로 한 번만
  쓰는 연결 페이지가 열리고, 서명 한 번이면 끝납니다. 로그인 토큰은 지갑 앱으로
  넘어가지 않습니다. 고르기 창 맨 위에 GIWA 지갑 자리를 두었고, 공식 지갑이 나올
  때까지 "준비 중"으로 보입니다.
- **테스트 판** — 테스트넷 SUP 꺼내기 · 넣기, 탐색기 링크가 달린 체인 기록 화면.
- **스토어 판** — 지갑 주소 연결만. Google Play 는 한국에서 지갑 · 거래소 앱에
  가상자산사업자 신고를 요구하므로, 법률 검토 전까지 출금 · 체인 화면은 빌드에서
  뺍니다(`BuildConfig.WEB3 = false`).

---

## 🏗 구조

```
┌────────────────────────┐    잰 값          ┌──────────────────────────────┐
│  안드로이드 앱         │ ────────────────▶ │  Supabase (Postgres)         │
│  Kotlin · Compose      │                   │  record_session 이 러닝 판정 │
│  포그라운드 러닝 서비스│ ◀──────────────── │  경제 · 크루 · 아이템        │
│  Room 사본 · 올리기    │   판정 · 상태     │  RLS + RPC 만 · 접속 문      │
└────────────────────────┘                   └──────────────┬───────────────┘
                                                            │ 줄 세운 체인 작업
┌────────────────────────┐                   ┌──────────────▼───────────────┐
│  웹 (Cloudflare Pages) │                   │  어테스터 (Cloudflare Worker)│
│  소개 · 지갑 페이지    │ ────────────────▶ │  릴레이어 · EAS · NFT 메타   │
│  운영자 페이지         │    지갑 서명      │  인덱서 · 장부 대조          │
└────────────────────────┘                   └──────────────┬───────────────┘
                                                            ▼
                                             ┌──────────────────────────────┐
                                             │  GIWA Sepolia (91342)        │
                                             │  SUP · 분배 · 금고           │
                                             │  신발 v2 / v3 · EAS          │
                                             └──────────────────────────────┘
```

| 층 | 믿음의 규칙 |
|---|---|
| **기기** | 재고 보여 줍니다. 기기가 보낸 값은 보상에 그대로 쓰지 않습니다. 서버가 확인하기 전에 "적립 완료"라고 쓰지 않습니다. |
| **서버** | SUP · 신발 · 크루의 유일한 정본. 앱 역할은 RLS 와 RPC 함수로만 표에 닿고, 새 표에 RLS 가 없으면 카탈로그 검사가 빌드를 막습니다. |
| **어테스터** | 서버가 예약한 작업만 서명합니다. service_role 키를 갖지 않고, 체인과 장부가 어긋나면 서버와 컨트랙트를 함께 멈춥니다. |
| **체인** | 서버보다 오래 남아야 하는 것 — 공급 · 보관 · 고칠 수 없는 활동 기록. |

---

## 🛠 기술 스택

| 층 | 선택 |
|---|---|
| 언어 · UI | Kotlin 2.0.21 · Jetpack Compose (BOM 2025.06.00) · Material 3 · Navigation Compose |
| 아키텍처 | MVVM + Repository · 수동 DI(`ServiceLocator`) · `StateFlow` |
| 기기 저장 | Room 2.6.1(스키마 v23) · DataStore · WorkManager 올리기 대기열 |
| 위치 · 걸음 | 구글 위치 서비스(없으면 기기 위치) · `TYPE_STEP_COUNTER` · 하루 걸음은 Recording API |
| 로그인 · 푸시 | 구글 로그인(Credential Manager) → Supabase Auth · Firebase Cloud Messaging |
| 백엔드 | Supabase Postgres — SQL 마이그레이션 · RLS · RPC 함수 |
| 워커 · 웹 | Cloudflare Workers(어테스터, viem) · Cloudflare Pages(정적, CSP) |
| 컨트랙트 | Solidity 0.8.28 · OpenZeppelin 5.x · Hardhat |
| 빌드 | AGP 8.10.1 · compileSdk 36 · minSdk 26 · targetSdk 36 · 스토어 판 · 테스트 판 모두 R8 |

### 저장소 구조

```
app/           안드로이드 앱 (com.stepup.android)
  └─ src/main/java/com/stepup/android/
     core/ data/ domain/ sensor/ service/ ui/      # domain/ 에 경제 규칙 — 단위 검사 대상
supabase/      migrations/ (0001 … 0131) · tests/ · setup.sql · maintenance/
attester/      Cloudflare Worker — 릴레이어 · EAS · NFT 메타데이터 · 인덱서
contracts/     Solidity 소스 · 검사 · GIWA Sepolia 배포 기록
web/           stepupcrew.com — 소개 · 지갑 페이지 · 운영자 페이지 · 이벤트
coach-worker/  AI 코칭 일꾼(모의 공급자만, 배포하지 않음)
tools/         경제 모의 · 함께 달리기 장면 검사 · 그림 도구
scripts/       CI 에서 도는 저장소 검사(문자열 · 화면 글자 · 경제 쌍둥이)
design/        브랜드 자산 · 디자인 전달본
docs/          설계 기록 · 점검 · 운영 메모
```

---

## ✅ 품질과 CI

푸시마다 GitHub Actions([`.github/workflows/`](.github/workflows/))가 돕니다.

| 워크플로 | 확인하는 것 |
|---|---|
| **Build APK** | 단위 검사 · 문자열 / 화면 글자 / 디자인 계약 검사 · debug · R8 테스트 · 스토어 미리 보기 · release 빌드 · 서명 확인. `main` 에서는 테스트 APK 를 올립니다 |
| **Test server schema** | 새 Postgres 에 마이그레이션을 모두 올리고 서버 검사 · 경제 불변식 · 함께 달리기 장면을 돌립니다 |
| **Deploy server schema** | 같은 검사를 통과한 뒤에만 운영에 올립니다 |
| **Test contracts & attester** | Hardhat · 어테스터 · 웹 · 코칭 일꾼 검사, 웹 번들이 원본과 같은지 |
| **Experience QA** · **Screen Gallery** | 에뮬레이터에서 기기 검사와 화면 캡처 |
| **Self-update E2E** | 옛 테스트 빌드가 에뮬레이터에서 최신으로 스스로 올라가는지 |
| **Release AAB** | CI 비밀로 서명한 스토어 번들 |
| **Security watch** | 한 시간마다 읽기 전용 점검, 비공개 채널로만 알림 |

지금까지의 보안 작업: 2026-11 에 서버 · 앱 · CI · 웹 · 워커를 세 차례 점검,
액션 SHA 고정, 운영 비밀은 보호된 환경에만, 웹 페이지 CSP, Gradle · GitHub Actions ·
npm 네 곳 Dependabot. 공개 저장소라 운영 숫자와 보안 신호는 로그 · 이슈 ·
아티팩트에 남기지 않습니다.

---

## 🔨 소스에서 빌드하기

```bash
git clone https://github.com/mycyi1994-hash/StepUp.git
cd StepUp

./gradlew :app:assembleDebug        # 디버그 APK → app/build/outputs/apk/debug/
./gradlew :app:testDebugUnitTest    # 단위 검사
```

JDK 17 과 Android SDK(compileSdk 36)가 필요합니다.

```bash
supabase/tests/run.sh                          # 로컬 Postgres 에서 서버 검사
(cd contracts && npm install && npm test)      # 컨트랙트
(cd attester && npm ci && npm test)            # 어테스터 워커
(cd web && npm ci && npm test)                 # 웹
```

**이 저장소에 보이는 키.** `app/build.gradle.kts` · `app/google-services.json` ·
`attester/wrangler.toml` 에는 Supabase *공개(publishable)* 키, 구글 웹 클라이언트
ID, Firebase 클라이언트 키, MapTiler 키가 있습니다. 모두 APK 에 원래 들어가는
클라이언트 식별값이고, 보호는 서버(RLS · RPC 검사 · 접속 문)가 합니다.
service_role 키 · OAuth 비밀 · 스토어 서명 키 · 지갑 개인키는 커밋하지 않습니다.

**서명.** `app/debug.keystore` 는 표준 안드로이드 debug 키로, CI 빌드의 서명이
바뀌지 않게 커밋해 둔 것입니다. 공개 테스트 APK 는 `main` 에서 저장소 밖 키로 다시
서명하고([TEST-APK-SIGNING.md](docs/TEST-APK-SIGNING.md)), 스토어 번들은 CI 비밀로
서명합니다([RELEASE-SIGNING.md](docs/RELEASE-SIGNING.md)).

---

## 🚧 알려진 한계

- **법률** — SUP · 뽑기 · 거래소에 대한 의견서와 위치기반서비스사업 신고가 아직
  없습니다. 오픈 베타는 이것을 기다립니다.
- **기기 증명** — Play Integrity 가 아직 없습니다. 부계정 · 지어낸 경로는 서버
  규칙으로 줄일 뿐 끝까지 막지는 못합니다.
- **메인넷** — 체인은 모두 테스트넷입니다. 외부 감사 · 멀티시그는 아직입니다.
- **어테스터 하나** — 워커 하나가 서명합니다. 임계 서명은 로드맵에 있습니다.
- **안드로이드만** — iOS 앱은 없습니다.
- **꺼 둔 기능** — [만들었지만 꺼 둔 것](#만들었지만-꺼-둔-것) 참고.
- **GIWA 지갑** — 공식 지갑 연동이 나올 때까지 다른 지갑으로 연결합니다.

---

## 🗺 로드맵

**자세한 판(범위 · 완료 기준 · 사용자 결정): [docs/ROADMAP.md](docs/ROADMAP.md)** — 목표 시기는 제안이고, 각 단계는 완료 기준을 넘었을 때 끝납니다.
순서의 원칙은 하나입니다 — **사람이 남는 것을 먼저 확인하고, 그 위에 토큰을 올린다.**

| | 마일스톤 | 무엇 | 시기 |
|---|---|---|---|
| ✅ M1 | 완결된 클라이언트 | 러닝 · 신발 · 코스 · 커뮤니티 · 4개 언어 | 2026-07 |
| ✅ M2 | 테스트넷 컨트랙트 | GIWA Sepolia — SUP · 리워드 분배 · 신발(v2 역할 분리 · v3 금고 발행) | 2026-07 ~ 09 |
| ✅ M3 | 서버가 진실 | 구글 로그인 · 서버 판정 정산(`record_session`) · 반부정(과속 · 사본 경로 · 부계정 바닥) · 계정 삭제 | 2026-09 ~ 10 |
| ✅ M4 | 함께 달리기 | 크루 · 대기실 · 크루 러닝 공용 체력 · 번개러닝(같이 · 원격) · 크루 채팅 · 이야기 지도 · 주간 순위 | 2026-10 ~ 11 |
| ✅ M5 | 경제 4판 · 운영 도구 | 6등급 신발 · 강화 경험치 · 러너 레벨 · 아이템 · 상자 · 운영자 페이지 · 보상 이벤트 · 스댕이 출석 | 2026-11 |
| ✅ M6 | 체인 기록 · 출시 준비 | EAS 활동 기록 15종(가명 · 나중 대조) · 스토어 판 분리 · 접속 코드 베타 · 보안 점검 세 번 | 2026-10 ~ 11 |
| ⏳ **M7** | **스토어 1.22 · 베타 안정화** | 서버 0128 · 0129 · 새 판을 Play 테스트 트랙에 · 크래시 없는 세션 99.5% · 무효 오탐 2% 미만 · 1시간 러닝 배터리 10% 미만 | **2026-12** |
| **M8** | **오픈 베타 · 정식 공개** | 법률 의견서 · 위치정보 사업 신고 → 접속 코드 해제 · 친구 초대 · Play 프로덕션 · 이의 신청 창구 | **2027-01 ~ 02** |
| **M9** | **경제 5판 · 기기 증명** | 능력치 넷 + 행운 · 몰빵이 최선이 아니게 · 하루 에너지 20 → 60분 · Play Integrity | **2027-Q1** |
| **M10** | **남게 만드는 것** | 러닝 음성 코치 · AI 코칭 · 크루 시즌 · 스댕이 시즌 · Health Connect · 거래소 재개 | **2027-Q1 ~ Q2** |
| **M11** | **온체인 v2 · 메인넷** | 6등급 신발 컨트랙트 v4 · 외부 감사 · 멀티시그 · 포인트 → SUP 전환 정책 · 허용 지역 출금 · GIWA 메인넷 | **2027-Q2 ~ Q3** |
| **M12** | **분산 · 확장** | 다중 어테스터 임계 서명 · 해외 출시 · iOS 판단 · 대회 · 파트너 | **2027-H2** |

---

## 📚 문서

| | 문서 |
|---|---|
| **지금 기준** | [로드맵](docs/ROADMAP.md) · [온체인 거래 발생 지도](docs/온체인-거래-발생-지도.md) · [체인 기록 현황](docs/체인-기록-현황-2026-11-18.md) · [경제 4판](docs/economy-v4-2026-11-18.md) · [보안 네 겹](docs/security-2026-11-02.md) · [Play 스토어 준비](docs/PLAY-STORE.md) · [백엔드 설정](docs/SETUP-BACKEND.md) |
| **구성 요소** | [contracts/](contracts/README.md) · [attester/](attester/README.md) · [supabase/](supabase/README.md) · [web/](web/README.md) · [브랜드 자산](design/brand/README.md) |
| **이전 문서** | [원페이저](docs/ONEPAGER.md) · [기술 아키텍처](docs/ARCHITECTURE.md)([PDF](docs/StepUp-Architecture.pdf)) · [토크노믹스](docs/TOKENOMICS.md) · [피치덱](docs/PITCH.md)([PDF](docs/StepUp-PitchDeck-KO.pdf)) · [정식 출시 계획](docs/LAUNCH-PLAN.md) — 2026-07 ~ 09, 앱 v1.12 ~ 1.15 기준으로 쓴 문서입니다(정산이 아직 기기 안에 있던 때). 방향은 그대로이고, 그 안의 제품 숫자는 이 README 가 대신합니다. |

---

<div align="center">

**StepUp** 은 **그래비트 주식회사(Grabit Corp.)** 가 만들고 운영합니다 ·
[stepupcrew.com](https://stepupcrew.com) · stepupofficial@stepupcrew.com

GIWA 생태계를 위해 만들었습니다.

</div>
