<div align="center">

<img src="design/brand/stepup-logo-tagline-on-navy.webp" alt="StepUp — Run. Earn. Level up." width="560">

**A Move-to-Earn running app on the [GIWA](https://giwa.io) chain.**
Run alone or with your crew, earn **SUP**, and grow a sneaker collection — with every run judged by the server and recorded on GIWA.

[![Platform](https://img.shields.io/badge/platform-Android%208.0%2B-3DDC84)](#-try-it)
[![targetSdk](https://img.shields.io/badge/targetSdk-36-1166FF)](#-tech-stack)
[![Kotlin](https://img.shields.io/badge/Kotlin-2.0.21-7F52FF)](#-tech-stack)
[![Compose](https://img.shields.io/badge/Jetpack%20Compose-Material%203-4285F4)](#-tech-stack)
[![Chain](https://img.shields.io/badge/chain-GIWA%20Sepolia%2091342-0A76FD)](#-on-giwa)

**[Google Play](https://play.google.com/store/apps/details?id=com.stepup.android)** · **[Test APK](#-try-it)** · **[stepupcrew.com](https://stepupcrew.com)** · **[Official video](https://youtu.be/LUJnsoDJ1QA)** · **[Roadmap](docs/ROADMAP.md)**

**English** · [한국어](README.ko.md)

</div>

---

## 📌 Status

| | As of 2026-11-30 |
|---|---|
| **Product** | Native Android app, live on [Google Play](https://play.google.com/store/apps/details?id=com.stepup.android) as an **access-code closed beta**. Store build 1.17.1; build 1.22.0 is in the public test APK and next in line for the store. |
| **Settlement** | Every run is judged by one server function (`record_session`). The app sends measurements — steps, time, GPS route, the shoe worn — and the server decides the reward. |
| **On GIWA** | Six contracts on **GIWA Sepolia (91342)** and an EAS attestation pipeline with **18 schema kinds**. The relayer has sent **9,988 transactions** as of 2026-11-30 (the last full breakdown, on 2026-11-18, found 664 with no failures — [record](docs/체인-기록-현황-2026-11-18.md)) — users sign nothing and pay no gas. |
| **Scale** | 456 Kotlin files (≈146k lines) · ≈6,270 strings × 4 languages · 130 SQL migrations · 1,300+ app tests · 78 contract tests · 99 attester and web tests |
| **Next** | Store build 1.22 and beta hardening, then open beta — see the [roadmap](#-roadmap). |

What is *not* done is listed just as plainly in [Known limits](#-known-limits).

---

## 📱 Screens

<p align="center">
  <img src="docs/screenshots/01-home.png" width="158" alt="Run home">
  <img src="docs/screenshots/02-run-complete.png" width="158" alt="Run complete">
  <img src="docs/screenshots/03-flash-run.png" width="158" alt="Flash run">
  <img src="docs/screenshots/04-shoes.png" width="158" alt="Sneakers">
  <img src="docs/screenshots/05-profile.png" width="158" alt="Profile">
</p>
<p align="center"><sub>Run home · Run complete · Flash run (an open meet-up) · Sneakers · Profile</sub></p>

Captured by CI from this code on an emulator (build 1.22.0, sample data, signed out —
hence the empty SUP balance). The app follows the system theme; the light theme is
the same layout.

---

## 💡 What is StepUp?

Most fitness apps stop at a step counter. Most M2E apps stop at a token faucet.
StepUp is a **complete running app first** — GPS tracking, crews, group runs, a
sneaker collection — with an economy on top that a server can defend and GIWA can
record.

**The problem**

1. **Fitness apps give you no reason to stay.** A streak breaks and the app is deleted.
2. **M2E apps have no reason to exist beyond the token.** When emissions fall, so does DAU.
3. **Onboarding Web2 users to a chain is brutal.** Seed phrases and gas kill the funnel before the first run.

**What StepUp does about it**

1. **Running together is the product.** Crews, lobbies, synchronized starts, a
   shared crew stamina pool, flash runs with anyone nearby or remote. The reward
   rules are deliberately tilted toward people who actually run together.
2. **Emission is bounded by effort, and the server enforces it.** Rewards accrue
   only in a recorded run, only for steps the GPS route confirms, only while daily
   energy and shoe durability last, under a per-day ceiling. Economy invariants
   run in CI on every change.
3. **The chain is invisible until you want it.** You sign in with Google and run.
   Activity is attested on GIWA by a relayer on your behalf; a wallet is something
   you link later with one signature.

---

## 📥 Try it

| Where | What you get |
|---|---|
| **Google Play** | [StepUp on Google Play](https://play.google.com/store/apps/details?id=com.stepup.android) — the store build. It ships **without** withdrawal and chain screens (see [On GIWA](#-on-giwa)). |
| **Test APK** | [`StepUp-test.apk`](https://github.com/mycyi1994-hash/StepUp/releases/download/test-apk/StepUp-test.apk) — rebuilt from `main` by CI on every merge, with the Web3 features on (wallet linking, on-chain record screen, testnet withdrawal). Android 8.0+. |
| **Store-preview APK** | [`StepUp-store-preview.apk`](https://github.com/mycyi1994-hash/StepUp/releases/download/test-apk/StepUp-store-preview.apk) — the same code with store settings, installable over the test APK. |
| **Web** | [stepupcrew.com](https://stepupcrew.com) — landing page, launch event, legal pages. |

**Access.** The beta is gated by an access code that the server checks. Reviewer
access is provided with the submission — codes and passwords are never committed
to this public repository.

To install the APK: open the link on the phone, allow installs from the browser,
then grant **Physical activity**, **precise Location** and **Notifications** on
first launch.

### Which code is which build

To compare the running product with this repository, use the **test APK** — it is
the build that matches `main`.

| What runs | Built from | How to check |
|---|---|---|
| **Test APK** | `main` — CI rebuilds and re-signs it on every merge | [`StepUp-test.json`](https://github.com/mycyi1994-hash/StepUp/releases/download/test-apk/StepUp-test.json) beside the APK names the commit, and so does the release title |
| **Google Play build** | tag [`v1.17.1`](https://github.com/mycyi1994-hash/StepUp/tree/v1.17.1) (2026-10-29) | The store build trails `main`. Screens added since — the items tab, runner level, XP upgrades, the 1.22 design — are in the test APK until 1.22 ships to the store |
| **Server** | `supabase/migrations/` on `main` | *Deploy server schema* applies them on merge, after the server tests pass |
| **Attester worker** | `attester/` on `main` | *Deploy attester* runs on every change to that folder |
| **Website** | `web/` on `main` | Cloudflare Pages serves the folder as is |
| **Contracts** | `contracts/contracts/` | All six contracts (five v2 + `StepUpSneakersV3`) are source-verified on the explorer. The v3 address is also reproduced from this repository's bytecode by `contracts/test/V3.test.js` |

Economy switches (which rule set is on, beta access mode, paused features) are
server settings rather than code — their current state is in
[Built, but switched off](#built-but-switched-off).

---

## ✨ What works today

### Running

- **Recording starts the moment you tap start** — a foreground service
  (`health|location`) that survives screen-off, app switching and process restarts
  (checkpointed and restored).
- **Location like a maps app** — Google's fused location provider with a platform
  fallback, warmed up as soon as the run tab opens. Indoor jitter is filtered; fixes
  are timed by when they were measured, so batched screen-off fixes still add up.
- **Live run screen** — real map tiles, route, laps (auto at 1 km + manual), pace,
  pinch-zoom. A lock-screen panel and an Android 16 live notification show time,
  distance, pace and shoe durability.
- **Honest safety rails** — an over-speed warning that stops the run after 30 s
  above 25 km/h, a "stopped for 30 s" nudge, low-durability alerts, and a plain
  reason line whenever a run earns nothing.

### Running together

- **Crews** — create, join by request, roster, crew chat with photos, crew board,
  weekly crew and runner leaderboards, a story map, territory.
- **Lobbies** — the host picks a course (or free run), an in-person or remote start,
  time and capacity; everyone readies up and starts on one server clock.
- **Crew runs** — a shared crew stamina pool for the day, drained in real time by
  whoever is running; head-count bonus only for people who really ran together
  (10 minutes, 1,500 route-verified steps, half the target distance).
- **Flash runs** — open meet-ups for anyone, in person or remote, with the same lobby.

### Sneakers

- **Six tiers** — Common · Rare · Epic · Legendary · Redline · Finish. A 70-model
  draw catalogue plus 52 legacy designs.
- **Draws with published odds** — the in-app odds table reads the same server
  table the draw uses. Each draw seed is committed on-chain before use and can be
  revealed and re-rolled by anyone (`draw_verify`).
- **Upgrades without failure** — spare sneakers become XP; level-ups grant stat
  points you distribute across efficiency, comfort and durability.
- **Durability and repair** — shoes wear 5 points per active minute; repair costs
  SUP in proportion to the shoe's earning power.

### Progress and rewards

- **Runner level** — one level per 10,000 route-verified steps (max 30). It sets
  your daily energy and grants boxes and badges.
- **Daily rewards** — a personal step goal, streaks, boxes for check-in and runs.
- **Items** — run booster, reward doubler, energy drink, durability and energy
  resets; picked before a run or used on the spot.
- **100 achievements** across 13 categories, run history and per-run detail.

### Operations

- **Operator console** (`web/ops/`) — item grants with push, timed reward events,
  economy settings, undo; key-based sessions with lockout and an audit log.
- **Access codes** — closed / open beta modes enforced by a server pre-request gate.
- **Forced update**, in-app patch notes, a self-updating test APK.
- **Languages** — English · 한국어 · 日本語 · 中文, switchable per app.

### Built, but switched off

Shown honestly because a reviewer will find them in the code.

| Feature | State | Why |
|---|---|---|
| Economy v5 (four stats + luck) | Server 0130 · 0131 and app screens merged, enabled for tester accounts only | Needs a notice and a shadow period first |
| Sneaker market | Server and app complete, trading paused | Reopens with fee, floor-price and multi-account rules (M10) |
| Sneaker NFT mint and release | Paused since 2026-10-17 | The v3 contract knows four tiers; the six-tier v4 is M11 |
| AI coaching | Screens and server schema in place, disabled | Provider, budget and consent copy are undecided |
| Run challenges · recommended courses · diet mode | Locked as "coming soon" | Solo and crew runs come first |
| Friend referrals | Paused during the beta | Returns at open beta |

---

## 💰 Economy (SUP)

SUP is an **in-app point settled by the server**. The store build has no cash-out;
testnet withdrawal exists only in the test build. The rules are server settings —
they change without an app release, and every change runs through the invariant
checks below.

| Rule | How it works today |
|---|---|
| **Where SUP comes from** | Recorded runs only. `record_session` computes the amount from *reward steps* — steps the GPS route confirms. The app's own numbers are never trusted. |
| **Daily energy** | Set by runner level: about 20 minutes a day for a new account, +2 minutes per level, capped at about 36 minutes for now. |
| **Shoe** | Tier and stats set earning speed. Durability wears 5 per active minute; steps taken after a shoe is worn out earn 30%. |
| **Daily ceiling** | Total SUP per day is capped at four times what that shoe earns in an hour, halved for accounts in their first week. |
| **Luck** | Each run's reward is multiplied by a server-rolled 0.7–1.3. |
| **Together** | Head-count bonus and an 80:20 blend with crewmates' shoes, granted only to verified co-runners and settled as each of them uploads. |
| **Sinks** | Repair, boxes (40 and 600 SUP), upgrades that burn spare sneakers. |
| **Draw odds** | Free: Common 79% · Rare 20% · Epic 1%. Premium: Rare 60% · Epic 28% · Legendary 9% · Redline 2.5% · Finish 0.5%. |

**Anti-abuse, enforced on the server:** over-speed (also stopped in the app),
copied routes, runs dated before sign-up, a cap on runs without a route, a 24-hour
floor on new accounts for group bonuses, and a version gate that can refuse old
clients.

**Checked in CI on every economy change**

```bash
python3 tools/economy_sim/check.py           # invariants: walking still pays on the unluckiest day, upgrading never earns less, repairing always beats not repairing …
python3 tools/economy_sim/pace.py --check    # time-to-max-level stays inside its target band
python3 scripts/check-economy-twin.py        # the app's fallback constants equal the server's
```

Design records (Korean): [economy v4](docs/economy-v4-2026-11-18.md) ·
[economy roots](docs/economy-roots-2026-11-21.md) ·
[together-bonus fix](docs/together-bonus-fix-spec-2026-11-21.md) ·
[economy v5 build](docs/stat-overhaul-v5-build-2026-11-29.md).
The on-chain supply design is in [TOKENOMICS.md](docs/TOKENOMICS.md) — written in
2026-07, so its per-step emission numbers predate economy v4.

---

## 🔗 On GIWA

Everything here is on **GIWA Sepolia (chain 91342)**. Solidity 0.8.28 ·
OpenZeppelin 5.x · Hardhat.

### Contracts

| Contract | Address | Role |
|---|---|---|
| `SUPToken` | [`0x55B48827…38Dbb1F6`](https://sepolia-explorer.giwa.io/address/0x55B4882797a365FEAa29F3267437b17F38Dbb1F6) | ERC-20 + Permit. 1,000,000,000 SUP minted once — **no mint function exists** |
| `RewardDistributor` | [`0x3b99358c…69ac3FE0`](https://sepolia-explorer.giwa.io/address/0x3b99358cE05Ee74e6EaD5c5C799B462f69ac3FE0) | Pays server-confirmed withdrawals against a daily budget and a per-claim cap. No withdraw, sweep or rescue path |
| `StepUpSneakers` | [`0x3Da82CF9…c6080019`](https://sepolia-explorer.giwa.io/address/0x3Da82CF9d749B0cCcA3DB1b9cA3C68B7c6080019) | ERC-721 (v2) — server-signed mint and release, soul-bound free shoes (ERC-5192), daily caps |
| `SupVault` | [`0x76fDAc77…3FBBbd5c`](https://sepolia-explorer.giwa.io/address/0x76fDAc77a9fb4Ec6c5Abb96941eFd8D93FBBbd5c) | Deposits SUP back into the app; its only exit is the reward pool |
| `CourseRegistry` | [`0xd0FC89bA…582fF3Ab`](https://sepolia-explorer.giwa.io/address/0xd0FC89bA5067b75670D9672f6AF66853582fF3Ab) | Course authorship and completions |
| `StepUpSneakersV3` | [`0xf5767420…e0e85177`](https://sepolia-explorer.giwa.io/address/0xf57674209f73E4bA8444a5d75693004eE0e85177) | ERC-721 + ERC-4906 — vault mint at draw time, stat sync on upgrade and repair. Deployed through CREATE2 |

Roles are split across separate keys — owner (two-step transfer), treasury, SUP
attester, sneaker signer, guardian (pause only) and relayer. A leaked signing key
is bounded by on-chain daily caps. The v2 set was deployed on 2026-09-25 with
50,000,000 SUP in the reward pool:
[`giwaSepolia-v2.json`](contracts/deployments/giwaSepolia-v2.json) ·
[`giwaSepolia-v3.json`](contracts/deployments/giwaSepolia-v3.json) ·
[contracts/README.md](contracts/README.md). The v1 demo deployment
(2026-07-31) is retired; its source has been removed from this repository.

### Activity records (EAS)

The server queues what a user actually did; a Cloudflare Worker relayer attests it
through GIWA's EAS predeploy (`0x4200…0021`) every two minutes.

- **One real action, at most one transaction.** Run proof, run settlement, shoe
  wear, draw, seed commit and reveal, upgrade, repair, stat points, trade, crew
  join, crew run, group start, flash-run attendance, daily goal, daily check-in,
  course completion and badges — 18 schema kinds in [`attester/src/eas.js`](attester/src/eas.js).
- **Gasless and never a gate.** The relayer
  [`0x307FD2D7…F868DC8`](https://sepolia-explorer.giwa.io/address/0x307FD2D78cDD62eaAA61FbC3fB5FF3677F868DC8)
  pays. If a record fails, the action in the app still succeeds.
- **Auditable later.** Each record carries a salted hash of the server snapshot;
  `attester/scripts/audit.mjs` checks a record against the chain.
- **Minimal personal data.** No location, route, name, e-mail, account id or step
  count goes on-chain. People appear under per-person pseudonyms whose secret is
  deleted with the account, so old records cannot be re-linked.

Recount the relayer's transactions yourself:

```bash
curl -s https://sepolia-explorer.giwa.io/api/v2/addresses/0x307FD2D78cDD62eaAA61FbC3fB5FF3677F868DC8/counters
```

What triggers which transaction: [on-chain activity map](docs/온체인-거래-발생-지도.md) (Korean).

### Wallets

- **Linking** — pick OKX, MetaMask or Rabby; the wallet's in-app browser opens a
  one-time link page and you sign once. The login token never reaches the wallet
  app. A GIWA Wallet slot is reserved at the top of the chooser, shown as coming
  soon until the official wallet ships.
- **Test build** — testnet SUP withdrawal and deposit, and an on-chain record
  screen with explorer links.
- **Store build** — wallet address linking only. Google Play requires a Korean
  VASP registration for wallet and exchange apps, so withdrawal and chain screens
  are compiled out (`BuildConfig.WEB3 = false`) until the legal review is done.

---

## 🏗 Architecture

```
┌────────────────────────┐   measurements    ┌──────────────────────────────┐
│  Android app           │ ────────────────▶ │  Supabase (Postgres)         │
│  Kotlin · Compose      │                   │  record_session judges runs  │
│  foreground run service│ ◀──────────────── │  economy · crews · items     │
│  Room cache · upload   │  verdict · state  │  RLS + RPC only · access gate│
└────────────────────────┘                   └──────────────┬───────────────┘
                                                            │ queued chain jobs
┌────────────────────────┐                   ┌──────────────▼───────────────┐
│  Web (Cloudflare Pages)│                   │  Attester (Cloudflare Worker)│
│  landing · wallet page │ ────────────────▶ │  relayer · EAS · NFT metadata│
│  operator console      │   wallet signing  │  indexer · ledger reconcile  │
└────────────────────────┘                   └──────────────┬───────────────┘
                                                            ▼
                                             ┌──────────────────────────────┐
                                             │  GIWA Sepolia (91342)        │
                                             │  SUP · distributor · vault   │
                                             │  sneakers v2 / v3 · EAS      │
                                             └──────────────────────────────┘
```

| Plane | Trust rule |
|---|---|
| **Device** | Measures and displays. Nothing it reports is trusted for rewards. It never says "credited" before the server confirms. |
| **Server** | The single source of truth for SUP, sneakers and crews. App roles reach tables through RLS and RPC functions only; a catalogue test fails the build if a new table lacks RLS. |
| **Attester** | Signs only jobs the server reserved. It never holds a service-role key, and it pauses both server and contracts if the chain and the ledger disagree. |
| **Chain** | Holds what must outlive the server: supply, custody and a tamper-evident activity log. |

---

## 🛠 Tech stack

| Layer | Choice |
|---|---|
| Language · UI | Kotlin 2.0.21 · Jetpack Compose (BOM 2025.06.00) · Material 3 · Navigation Compose |
| Architecture | MVVM + Repository · manual DI (`ServiceLocator`) · `StateFlow` |
| Local data | Room 2.6.1 (schema v23) · DataStore · WorkManager upload queue |
| Location · steps | Google Play services fused location with a platform fallback · `TYPE_STEP_COUNTER` · Recording API for daily steps |
| Sign-in · push | Google sign-in (Credential Manager) → Supabase Auth · Firebase Cloud Messaging |
| Backend | Supabase Postgres — SQL migrations, RLS, RPC functions |
| Workers · web | Cloudflare Workers (attester, viem) · Cloudflare Pages (static, CSP-locked) |
| Contracts | Solidity 0.8.28 · OpenZeppelin 5.x · Hardhat |
| Build | AGP 8.10.1 · compileSdk 36 · minSdk 26 · targetSdk 36 · R8 on release and test builds |

### Repository layout

```
app/           Android app (com.stepup.android)
  └─ src/main/java/com/stepup/android/
     core/ data/ domain/ sensor/ service/ ui/      # domain/ holds the economy rules and is unit-tested
supabase/      migrations/ (0001 … 0131) · tests/ · setup.sql · maintenance/
attester/      Cloudflare Worker — relayer, EAS, NFT metadata, indexer
contracts/     Solidity sources, tests, GIWA Sepolia deployment records
web/           stepupcrew.com — landing, wallet page, operator console, events
coach-worker/  AI coaching worker (mock provider only, not deployed)
tools/         economy simulators, group-run scenario tests, asset tooling
scripts/       repository checks run in CI (strings, copy, economy twins)
design/        brand assets and design hand-offs
docs/          design records, audits, operations notes (mostly Korean)
```

---

## ✅ Quality and CI

Every push runs through GitHub Actions ([`.github/workflows/`](.github/workflows/)).

| Workflow | What it proves |
|---|---|
| **Build APK** | Unit tests, string / copy / design-contract checks, debug · R8 test · store-preview · release builds, signature check; on `main` it publishes the test APK |
| **Test server schema** | Applies every migration to a fresh Postgres and runs the server test suite, the economy invariants and the group-run scenarios |
| **Deploy server schema** | Applies migrations to production only after the same tests pass |
| **Test contracts & attester** | Hardhat, attester, web and coach-worker tests; web bundles match their sources |
| **Experience QA** · **Screen Gallery** | Instrumented flows and screen captures on an emulator |
| **Self-update E2E** | An old test build updates itself to the newest on an emulator |
| **Release AAB** | Signed store bundle from CI secrets |
| **Security watch** | Hourly read-only checks, reported to a private channel |

Security work so far: three review rounds in November 2026 covering server, app,
CI, web and worker; actions pinned by commit SHA; production secrets confined to
protected environments; Content-Security-Policy on the website's pages; Dependabot
on Gradle, GitHub Actions and the four npm roots. Because this repository is public, operational numbers and security
signals are never written to logs, issues or artifacts.

---

## 🔨 Build from source

```bash
git clone https://github.com/mycyi1994-hash/StepUp.git
cd StepUp

./gradlew :app:assembleDebug        # debug APK → app/build/outputs/apk/debug/
./gradlew :app:testDebugUnitTest    # unit tests
```

Requires JDK 17 and the Android SDK (compileSdk 36).

```bash
supabase/tests/run.sh                          # server tests on a local Postgres
(cd contracts && npm install && npm test)      # contracts
(cd attester && npm ci && npm test)            # attester worker
(cd web && npm ci && npm test)                 # web
```

**Keys you will see in this repository.** `app/build.gradle.kts`,
`app/google-services.json` and `attester/wrangler.toml` contain a Supabase
*publishable* key, a Google web client ID, a Firebase client key and a MapTiler
key. These are client identifiers that ship inside every APK by design; protection
is on the server (RLS, RPC checks, the access gate). No service-role key, OAuth
secret, release signing key or wallet private key is committed.

**Signing.** `app/debug.keystore` is a standard Android debug key, committed so
that CI builds keep one signature. The public test APK is re-signed on `main` with
a key held outside the repository ([TEST-APK-SIGNING.md](docs/TEST-APK-SIGNING.md)),
and the store bundle is signed from CI secrets
([RELEASE-SIGNING.md](docs/RELEASE-SIGNING.md)).

---

## 🚧 Known limits

- **Legal** — the opinion on SUP, draws and the market, and the location-based
  service filing, are not done. Open beta waits on them.
- **Device attestation** — there is no Play Integrity yet. Multi-account and
  fabricated-route abuse is limited by server rules, not eliminated.
- **Mainnet** — everything on-chain is testnet. There is no external audit and no
  multisig yet.
- **Single attester** — one worker signs. Threshold signing is on the roadmap.
- **Android only** — there is no iOS app.
- **Paused features** — see [Built, but switched off](#built-but-switched-off).
- **GIWA Wallet** — linking uses third-party wallets until an official wallet
  integration is available.

---

## 🗺 Roadmap

**Full version (scope · exit criteria · open decisions): [docs/ROADMAP.md](docs/ROADMAP.md)** (Korean). Dates are proposals; each milestone ends when its exit criteria are met.
One rule sets the order — **prove people stay first, then put the token on top.**

| | Milestone | What | When |
|---|---|---|---|
| ✅ M1 | Complete client | Running · sneakers · courses · community · 4 languages | 2026-07 |
| ✅ M2 | Testnet contracts | GIWA Sepolia — SUP · reward distributor · sneakers (v2 role split · v3 vault mint) | 2026-07 – 09 |
| ✅ M3 | Server is the source of truth | Google sign-in · server-judged settlement (`record_session`) · anti-cheat (speed · copied routes · new-account floor) · account deletion | 2026-09 – 10 |
| ✅ M4 | Running together | Crews · lobbies · shared crew stamina · flash runs (together · remote) · crew chat · story map · weekly leaderboard | 2026-10 – 11 |
| ✅ M5 | Economy v4 · ops tools | 6 sneaker tiers · XP upgrades · runner level · items · boxes · operator console · reward events · pup check-in | 2026-11 |
| ✅ M6 | On-chain records · launch prep | 15 EAS activity schemas (pseudonymous, auditable later) · store build without crypto · access-code beta · three security reviews | 2026-10 – 11 |
| ⏳ **M7** | **Store 1.22 · beta hardening** | Ship server 0128 · 0129 and the new build to a Play test track · crash-free sessions 99.5% · false VOID < 2% · 1-hour run battery < 10% | **2026-12** |
| **M8** | **Open beta · public launch** | Legal opinion · location-service filing → drop access codes · referrals back on · Play production · appeal channel | **2027-01 – 02** |
| **M9** | **Economy v5 · device attestation** | Four stats + luck · no single-stat dominance · daily energy 20 → 60 min · Play Integrity | **2027-Q1** |
| **M10** | **Reasons to stay** | Voice coach · AI coaching · crew seasons · pup seasons · Health Connect · reopen the market | **2027-Q1 – Q2** |
| **M11** | **On-chain v2 · mainnet** | 6-tier sneaker contract v4 · external audit · multisig · points → SUP policy · withdrawals where allowed · GIWA mainnet | **2027-Q2 – Q3** |
| **M12** | **Decentralize · expand** | Threshold multi-attester · overseas launch · iOS decision · races · partners | **2027-H2** |

---

## 📚 Documents

| | Documents |
|---|---|
| **Current** | [Roadmap](docs/ROADMAP.md) · [On-chain activity map](docs/온체인-거래-발생-지도.md) · [On-chain record status](docs/체인-기록-현황-2026-11-18.md) · [Economy v4](docs/economy-v4-2026-11-18.md) · [Security layers](docs/security-2026-11-02.md) · [Play Store preparation](docs/PLAY-STORE.md) · [Backend setup](docs/SETUP-BACKEND.md) |
| **Components** | [contracts/](contracts/README.md) · [attester/](attester/README.md) · [supabase/](supabase/README.md) · [web/](web/README.md) · [brand assets](design/brand/README.md) |
| **Earlier documents** | [One-Pager](docs/ONEPAGER.md) · [Architecture](docs/ARCHITECTURE.md) ([PDF](docs/StepUp-Architecture.pdf)) · [Tokenomics](docs/TOKENOMICS.md) · [Pitch Deck](docs/PITCH.md) ([PDF](docs/StepUp-PitchDeck.pdf)) · [Launch plan](docs/LAUNCH-PLAN.md) — written 2026-07 – 09 for app v1.12 – 1.15, when settlement was still on the device. The thesis stands; the product numbers in them are superseded by this README. |

Most design records and audits in [`docs/`](docs/) are written in Korean.

---

<div align="center">

**StepUp** is built and operated by **Grabit Corp. (그래비트 주식회사)**, Republic of Korea ·
[stepupcrew.com](https://stepupcrew.com) · stepupofficial@stepupcrew.com

Built for the GIWA ecosystem.

</div>
