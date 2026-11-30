# StepUp Contracts — GIWA

온체인 컨트랙트. Solidity 0.8.28 · OpenZeppelin 5.x · Hardhat.

**v2 (지금 배포할 것)** — 앱 경제의 정본은 서버(Supabase)다. 체인은 서버가 확정한
것을 **꺼내고(앱 → 지갑)** 사용자가 **넣는(지갑 → 앱)** 통로다. 서명 키가 새도
피해가 정해진 선을 넘지 않게 컨트랙트마다 상한과 긴급 정지를 둔다.

| 컨트랙트 | 표준 | 역할 |
|---|---|---|
| `SUPToken` | ERC-20 + Permit | 10억 SUP 고정 발행. **추가 발행 함수 없음** |
| `RewardDistributor` | — | 서버가 확정한 SUP 꺼내기를 지급. 일일 배출 예산 + 지급일 기준 하루 상한 · 1회 상한 |
| `StepUpSneakers` | ERC-721 + 로열티 5% | 신발 NFT. 서버 서명으로 발행 · 반환(작업마다 1회), 앱으로 넣기(금고 보관), 무료 신발 전송 잠금(ERC-5192), 하루 발행 · 반환 상한, 등급별 스탯 상한, 도감 추가만 가능, 작업 취소 |
| `SupVault` | — | SUP 를 앱으로 넣는 금고. 나가는 길은 보상 풀로 되돌리기뿐 |
| `CourseRegistry` | — | 코스 작성자 · 완주 기록 |
| `StepUpSneakersV3` | ERC-721 + 로열티 5% + ERC-4906 | v3 — 뽑은 신발 금고 발행 · 강화 · 수리 반영(아래) |

키 역할 — 관리자(`owner`, 2단계 이전) · 금고(`treasury`) · SUP 서명(`attester`) ·
신발 서명(`signer`) · 긴급 정지(`guardian`, 정지만 가능 — 재개는 관리자만) · 코스 기록(`recorder`).

**v3 신발 (`StepUpSneakersV3`, 2026-09-28)** — 앱에서 뽑은 신발을 뽑는 순간 체인의 **금고로 발행**한다(`vaultMint`).
신발은 앱에 그대로 있고(신고 달린다), 강화 · 수리하면 체인 스탯이 따라온다(`syncStats` — 레벨은 오르기만, 바뀐 것이
없으면 거절). 스탯이 바뀌면 ERC-4906 `MetadataUpdate` 를 낸다. 꺼내기 · 넣기 · 전송 잠금 · 하루 상한 · 긴급 정지는 v2 와 같다.
토큰 번호는 1,000,001 부터(v2 와 겹치지 않는다). 관리자(owner)는 생성자에서 관리자 지갑으로 정해 `acceptOwnership`
이 필요 없고, 도감 추가만 할 수 있는 `curator`(릴레이어)를 둔다.

배포는 체인에 있는 CREATE2 배포기(`0x4e59…956C`)로 한다 — 주소가 initcode 로만 정해져 누가 보내도 같다.
어테스터 워커가 그 주소에 코드가 없으면 한 번 보낸다(`attester/src/v3.js`). 설정: `deployments/giwaSepolia-v3.config.json`,
재료 만들기: `npx hardhat compile && node scripts/v3-initcode.js`(→ `attester/src/v3-deploy.js` · `deployments/giwaSepolia-v3.json`).
`test/V3.test.js` 가 저장소의 재료 · `wrangler.toml` 주소가 지금 소스로 만든 것과 같은지 확인한다 — 소스를 고치면 주소가
바뀌므로 **배포한 뒤에는 v3 소스를 고치지 않는다**(새 판은 V4 로).

**v1** — 2026-07-31 테스트넷 데모 배포(`SneakerNFT` · `MysteryDrawNFT`)는 운영하지 않는다. 소스 · 배포 스크립트는
2026-11-30 에 저장소에서 지웠고(git 기록 · 태그 `v1.17.1` 에 남아 있다), 그때의 주소만
[`deployments/giwaSepolia.json`](deployments/giwaSepolia.json) 에 기록으로 둔다.

전체 설계: [`../docs/PHASE4-온체인-설계.md`](../docs/PHASE4-온체인-설계.md)

---

## v2 배포 순서 (대표님 PC)

1. MetaMask 등에서 계정 7개를 만든다: 배포 · 관리자 · 금고 · SUP 서명 · 신발 서명 · 긴급 정지 · 코스 기록.
   복구 문구는 종이에. **주소만** 공유한다.
2. 배포 계정에 테스트 ETH (https://faucet.giwa.io).
3. 어테스터 워커 주소를 정한다 (`https://stepup-attester.<계정>.workers.dev`). 신발 메타데이터는
   워커의 `/v2/meta/<번호>` 가 체인 스탯을 읽어 만든다 — IPFS 는 쓰지 않는다.
4. `cp .env.example .env` → 배포 개인키 1개와 역할 주소 6개, `SNEAKER_BASE_URI=<워커 주소>/v2/meta/` 를 채운다.
5. 드라이런: `npm run deploy:dry` (로컬 체인, 가스 없음)
6. 요약 확인: `npm run deploy:giwa` — 요약만 찍고 멈춘다
7. 배포: `CONFIRM_DEPLOY=yes npm run deploy:giwa` → `deployments/giwaSepolia-v2.json`
8. 금고 지갑: `SUPToken.approve(RewardDistributor, 금액)` → `RewardDistributor.fund(금액)`
9. 관리자 지갑: 4개 컨트랙트에서 `acceptOwnership()`
10. 소스 검증: `DEPLOYMENT=giwaSepolia-v2 npm run verify:giwa`
11. 서명 키 3개(SUP · 신발 · 정지)와 코스 기록 키를 Cloudflare 에 `wrangler secret put` 으로 등록
12. 배포 개인키와 `.env` 를 PC 에서 지운다

키 교체(유출 시): 긴급 정지 → 새 키 등록 → 관리자 지갑으로 `setAttester` / `setSigner` / `setGuardian` → 재개.

---

## 설계에서 중요한 세 가지

**1. 서명 키가 새도 바꿀 수 없는 것이 있습니다.**
`StepUpSneakers` 는 이미 있는 신발의 모델 · 등급 · 기본 스탯 · Genesis 번호를 바꾸지
않고, 레벨을 내리지 않으며, 하루 발행 수를 넘기지 않습니다. 스탯 상한(효율성 50%,
착화감 20%, 내구도 100)은 `constant` 입니다. `test/V2.test.js` 가 확인합니다.

**2. 어테스터는 공급을 늘릴 수 없습니다.**
`RewardDistributor`는 "누구에게 얼마"는 어테스터에게 맡기되, "얼마나 존재할 수
있는가"는 넘기지 않습니다. 모든 청구는 `dailyBudget(day)`에서 차감되고, 그날
예산이 소진되면 **누가 서명했든** 청구가 실패합니다. 어테스터 키가 탈취돼도
하루치 배출이 잘못 나갈 뿐, 토큰이 인플레이션되지는 않습니다.

**3. 리워드 풀에서 SUP가 나가는 길은 `claim` 하나뿐입니다.**
`withdraw`, `sweep`, `rescue` 같은 함수가 없습니다. 소유자 권한은 어테스터
교체와 일시정지뿐입니다. 테스트가 ABI를 훑어 탈출구가 없음을 확인합니다.

---

## 배포된 주소 (GIWA Sepolia · 체인 ID 91342)

| 컨트랙트 | 주소 | 소스 검증 |
|---|---|:--:|
| `SUPToken` | [`0x55B4882797a365FEAa29F3267437b17F38Dbb1F6`](https://sepolia-explorer.giwa.io/address/0x55B4882797a365FEAa29F3267437b17F38Dbb1F6) | ✅ |
| `RewardDistributor` | [`0x3b99358cE05Ee74e6EaD5c5C799B462f69ac3FE0`](https://sepolia-explorer.giwa.io/address/0x3b99358cE05Ee74e6EaD5c5C799B462f69ac3FE0) | ✅ |
| `StepUpSneakers` | [`0x3Da82CF9d749B0cCcA3DB1b9cA3C68B7c6080019`](https://sepolia-explorer.giwa.io/address/0x3Da82CF9d749B0cCcA3DB1b9cA3C68B7c6080019) | ✅ |
| `SupVault` | [`0x76fDAc77a9fb4Ec6c5Abb96941eFd8D93FBBbd5c`](https://sepolia-explorer.giwa.io/address/0x76fDAc77a9fb4Ec6c5Abb96941eFd8D93FBBbd5c) | ✅ |
| `CourseRegistry` | [`0xd0FC89bA5067b75670D9672f6AF66853582fF3Ab`](https://sepolia-explorer.giwa.io/address/0xd0FC89bA5067b75670D9672f6AF66853582fF3Ab) | ✅ |
| `StepUpSneakersV3` | [`0xf57674209f73E4bA8444a5d75693004eE0e85177`](https://sepolia-explorer.giwa.io/address/0xf57674209f73E4bA8444a5d75693004eE0e85177) | ✅ |

기록: [`deployments/giwaSepolia-v2.json`](deployments/giwaSepolia-v2.json)(2026-09-25) ·
[`deployments/giwaSepolia-v3.json`](deployments/giwaSepolia-v3.json).

---

## 빠른 시작 (로컬)

```bash
cd contracts
npm install
npm run build     # 컴파일
npm test          # 테스트 78개
```

> **참고** — 사내망·CI처럼 `binaries.soliditylang.org`로 나갈 수 없는 환경에서는
> `hardhat.config.js`가 npm으로 설치된 `solc`로 자동 대체합니다. 같은 버전이면
> 바이트코드가 동일하므로 익스플로러 소스 검증에 영향이 없습니다.

---

## 네트워크

| 항목 | 값 |
|---|---|
| 이름 | GIWA Sepolia |
| Chain ID | **91342** |
| RPC | `https://sepolia-rpc.giwa.io` |
| 익스플로러 | `https://sepolia-explorer.giwa.io` (Blockscout) |
| 파우셋 | `https://faucet.giwa.io` |
| 가스 토큰 | ETH |
| 기반 | OP Stack (Optimism) L2 on Ethereum Sepolia |

GIWA 메인넷(Chain ID 9134)은 준비 중입니다. RPC가 공개되면 `.env`의
`GIWA_MAINNET_RPC`만 채우면 `--network giwa`가 그대로 동작합니다.

---

## 소스 검증

```bash
DEPLOYMENT=giwaSepolia-v2 npm run verify:giwa
```

배포 기록(`deployments/<DEPLOYMENT>.json`)의 컨트랙트를 순서대로 검증하고 익스플로러 링크를 출력합니다.

GIWA 익스플로러는 Blockscout이라 **API 키가 필요 없습니다.** 이미 검증된
컨트랙트는 건너뛰므로 재실행해도 안전합니다.

### 왜 `hardhat verify` 를 안 쓰는가

처음에는 썼습니다. 그리고 큰 컨트랙트가 모두 이 자리에서 막혔습니다.

```
Unexpected token '<', "<!DOCTYPE "... is not valid JSON
```

익스플로러가 JSON 대신 HTML 오류 페이지를 돌려준 것입니다. 원인을 좁혀 보니
**페이로드 크기**였습니다. `hardhat-verify` 는 Etherscan 호환 `/api` 에 표준
JSON 입력을 **폼 필드에 문자열로** 넣어 보내는데, Blockscout 앞단이 그 크기를
거절합니다.

| 컨트랙트 | 필요한 소스 | 크기 | 폼 전송 |
|---|--:|--:|:--:|
| `CourseRegistry` | 3 / 43 | 13 KB | ✅ |
| `SUPToken` | 22 / 43 | 181 KB | ❌ |
| `RewardDistributor` | 22 / 43 | 185 KB | ❌ |

작은 것 하나만 통과한 이유가 이겁니다. **재시도로는 풀리지 않습니다** — 크기는
기다린다고 줄지 않습니다.

그래서 `npm run verify:giwa` 는 익스플로러 웹 화면이 실제로 쓰는 v2 엔드포인트에
**multipart 파일 첨부**로 보냅니다. 파일은 폼 필드와 달리 크기 제한이 사실상
없습니다. 덤으로 두 가지를 더 합니다.

- **필요한 소스만 골라 보냅니다.** solc가 만든 AST의 `ImportDirective` 를 따라
  의존성 폐포를 구합니다. import 문을 문자열로 파싱하지 않으니 remapping이나
  상대경로에서 틀릴 일이 없습니다. 필요한 것만.
- **실패하면 서버 응답 본문을 그대로 보여줍니다.** 파싱하다 터져서 원인을 못
  보는 일이 없게.

옛 경로가 필요하면 `npm run verify:hardhat` 으로 남겨 뒀습니다.

### 그래도 안 되면 — 웹 화면에서 직접

```bash
npm run standard-json:giwa
```

컨트랙트별 **Standard JSON Input** 파일과 **ABI 인코딩된 생성자 인자**를
`verification/` 에 뽑아 주고, 각 컨트랙트의 검증 페이지 주소와 넣어야 할
컴파일러 버전을 함께 출력합니다. 그 화면에서 `Solidity (Standard JSON Input)` 을
고르고 파일과 인자를 넣으면 끝입니다.

> **Sourcify는 꺼져 있습니다.** Sourcify가 GIWA 체인 ID를 아직 모르는데,
> 켜 두면 Blockscout 검증이 통과한 뒤 Sourcify 단계에서 터져 **성공한 검증이
> 실패로 보고됩니다.** 실제로 `CourseRegistry` 가 그렇게 나왔습니다 —
> 로그에 `Successfully verified` 와 `실패` 가 나란히 찍혔습니다.

---

## 컨트랙트 상세

### `SUPToken`

```
name        StepUp
symbol      SUP
decimals    18
supply      1,000,000,000 (고정)
확장         ERC20Burnable, ERC20Permit
```

생성자에서 전량을 `treasury`로 발행하고 끝입니다. `mint` 함수가 아예 없으므로
공급량은 소각으로만 줄어듭니다. 테스트가 ABI에 `mint`가 없음을 확인합니다.

### `RewardDistributor`

```solidity
dailyBudget(day) = 250,000 SUP >> (day / 730)     // 730일마다 반감
claim(Claim, signature)                            // EIP-712, 세션 해시로 재사용 방지
```

- 급수 극한 **365,000,000 SUP** (테스트로 검증)
- 세션 해시당 1회만 지급
- `day`는 현재일 이하 + 7일 이내여야 함
- **누구나 제출 가능** — SUP는 항상 `c.runner`로 갑니다. 가스가 없는 신규
  유저를 위해 릴레이어가 대납할 수 있습니다
- 풀이 비면 예산이 남아 있어도 지급되지 않음
- 소유자 권한: 어테스터 교체, 일시정지. **그게 전부입니다**

### `CourseRegistry`

```solidity
rewardFor(distanceM)        = min(distanceM * 1 SUP / 1000, 42 SUP)
requiredDistanceM(distanceM) = distanceM * 98%
```

코스 작성은 **누구나** 가능합니다(작성자 기록이 핵심). 완주 기록은 `recorder`
(어테스터)만 씁니다 — 보상을 막는 GPS 검사와 같은 검사가 카운터도 막아야 하기
때문입니다.

폴리라인 자체는 온체인에 올리지 않고 `polylineHash`만 저장합니다. 코스 하나에
좌표 수백 개를 칼데이터로 올릴 이유가 없고, 앱이 서빙하는 트랙이 등록된 것과
같은지 확인하는 데는 해시로 충분합니다.

---

## 테스트

```bash
npm test
```

78개 테스트가 다음을 확인합니다.

- **공급은 늘지 않는다** — `SUPToken` ABI 에 `mint` 가 없고, 유효한 서명이어도 그날 예산을 넘는 청구는 실패
- **리워드 풀 탈출구 없음** — ABI 에 withdraw / sweep / rescue 계열 함수가 없음
- **서명 위조 · 변조 · 재사용 차단** — 잘못된 서명자, 값 변조, 재사용, 만료
- **서명 키가 새도 넘지 못하는 선** — 하루 · 1회 상한, 신발의 모델 · 등급 · 기본 스탯은 바뀌지 않고 레벨은 내려가지 않음(`V2.test.js`)
- **꺼내기 · 넣기 · 전송 잠금 · 긴급 정지** — 정지는 `guardian`, 재개는 `owner` 만
- **어테스터 워커가 서명하는 값 = 컨트랙트가 받는 값** — `../attester/` 의 서명 재료와 맞대어 봄
- **v3** — 금고 발행 · 스탯 따라오기 · 도감 추가, 저장소의 배포 재료 · `wrangler.toml` 주소가 지금 소스로 만든 것과 같은지(`V3.test.js`)
- **코스 보상이 정량** — 5 km → 5.0 SUP, 100 km → 42 SUP(상한)

---

## 앱 · 워커와의 연결

앱은 컨트랙트를 직접 부르지 않는다. 러닝 판정 · 적립 · 뽑기 · 강화는 서버(`../supabase/`)가 확정하고,
어테스터 워커(`../attester/`)가 그 결과에 서명하거나 가스비를 대신 내 체인에 보낸다 — 꺼내기 서명(v2),
뽑은 신발의 금고 발행 · 스탯 반영(v3), 활동 기록(EAS). 자세한 것은 [`../attester/README.md`](../attester/README.md).

---

## 보안 관련 고지

- **감사받지 않았습니다.** 외부 감사 없이 메인넷에 올리지 않습니다.
- **어테스터가 중앙화되어 있습니다.** 단일 서명 키는 신뢰 가정입니다. 임계
  서명으로의 전환은 메인넷 이후 마일스톤입니다
  ([TOKENOMICS §9](../docs/TOKENOMICS.md)).
- **`deployments/*.json`에는 주소만 들어갑니다.** 키는 들어가지 않습니다.
