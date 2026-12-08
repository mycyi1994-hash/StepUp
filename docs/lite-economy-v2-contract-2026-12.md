# LITE 경제 2판 — 서버 ↔ 앱 ↔ 엣지 함수 약속 (서버 0144)

설계와 까닭은 [lite-economy-v2-2026-12-08.md](lite-economy-v2-2026-12-08.md). 숫자는 모두 서버 설정에서 읽는다 — **앱은 셈하지 않고 받은 값을 그린다.**
`lite_economy_rule` 이 "V1" 이면 아래 새 칸은 오지 않거나(`economy` "V1") 0 이고, 광고 · 플러스 함수는 `{"ok": false, "reason": "v1"}`.

## 설정(economy_settings, 0144 가 넣는다 — on conflict do nothing)

| 키 | 기본 | 뜻 |
|---|---|---|
| `lite_economy_rule` | `"V2"` | "V1" 이면 0135 그대로 |
| `lite_rate_lv1` · `lite_rate_lv20` | `1.0` · `2.2` | 체력이 덮은 1,000보마다 P |
| `lite_v2_steps_per_level` | `10000` | V2 의 레벨당 걸음(V1 은 `lite_steps_per_level`) |
| `lite_stamina_base_sec` · `lite_plus_base_sec` | `600` · `1200` | 하루 기본 체력 |
| `lite_recover_sec` · `lite_recover_per_day` | `600` · `5` | 체력 회복 한 번 · 하루 횟수 |
| `lite_double_per_day` · `lite_slot_steps` | `3` · `1600` | 2배권 하루 횟수 · 2배가 더하는 걸음 상한 |
| `lite_day_cap` | `60` | 하루 포인트 안전 상한 |
| `lite_noads_price` | `50` | 광고 없는 하루(포인트) |
| `lite_ad_verify` | `"CLIENT"` | "CLIENT" 앱을 믿음 · "SSV" AdMob 서버 확인만 |

## 표

- `public.lite_accounts` + `point_frac numeric not null default 0`(1P 미만 나머지) · `noads_until timestamptz`
- `public.lite_runs` + `counted_sec int` · `uncounted_sec int` · `uncounted_steps int` · `walk_exact numeric`(걸음 포인트, 소수) ·
  `recover_points int` · `double_points int` · `doubled boolean` — 모두 기본 0 / false
- `economy.lite_stamina(user_id, day, base_sec, recovered_sec, used_sec, recovers, doubles)` — 사람 · 한국 날짜마다 한 줄
- `economy.lite_ad_tickets(id uuid, user_id, kind 'RECOVER'|'DOUBLE', run_id uuid null, state 'OPEN'|'DONE'|'VOID', source 'AD'|'PLUS'|'SSV',
  ad_tx text unique null, created_at, done_at, result jsonb)` — 표는 10분 안에 끝내야 한다
- `public.lite_plus(user_id pk, product_id, purchase_token unique, state, expires_at, auto_renew, updated_at, raw jsonb)` — 앱은 읽기만(자기 줄), 쓰기는 서비스 역할만
- `economy.lite_points.kind` 에 `'RECOVER'` · `'DOUBLE'` · `'NOADS'`(음수) 더함

## `lite_me()` · `lite_join()` — 예전 칸 그대로 + 

```json
{
  "economy": "V2",
  "stamina": {"base_sec": 600, "recovered_sec": 0, "used_sec": 420, "left_sec": 180,
              "recover_sec": 600, "recovers_left": 5, "doubles_left": 3},
  "rate": {"per_1000": 1.57, "slot_points": 2.51},
  "day_cap": 60,
  "plus": {"active": false, "until": null, "product_id": null},
  "noads_until": null,
  "noads_price": 50,
  "ad_verify": "CLIENT",
  "pending": {"run_id": "…", "uncounted_sec": 1200, "uncounted_steps": 3100} 
}
```
- `today_cap` 은 V2 에서 `day_cap`. `shoe.cap` 은 V2 에서 `slot_points` 반올림(신발 화면 "10분에 N P").
- `pending`: 오늘 러닝 가운데 아직 덮지 못한 몫이 있는 가장 최근 것(없으면 null) — 홈 · 결과의 "광고 보고 10분 더 받기"가 이것을 채운다.
- `plus.active` 이거나 `noads_until > now()` 이면 앱은 네이티브 광고를 그리지 않는다.

## `lite_record_run(p)` — 예전 칸 그대로 + 

`{"counted_sec", "uncounted_sec", "uncounted_steps", "walk_points", "can_recover", "can_double", "double_bonus", "stamina_left_sec"}`
- `points` = 이 러닝으로 들어간 포인트(정수, 나머지 넘김 포함).
- `can_recover`: 덮지 못한 몫이 있고 오늘 회복이 남았다. `can_double`: OK 러닝 · 오늘 날 · 아직 2배 안 함 · 2배가 남았다 · 걸음 포인트 > 0.
- `double_bonus`: 2배권으로 더해질 포인트(정수 어림 — 나머지 때문에 ±1).
- 러닝 날이 오늘(한국)이 아니면 둘 다 false(어제 러닝은 회복 · 2배 없음).

## `lite_run(id)` 상세 + `counted_sec` · `uncounted_sec` · `walk_points` · `recover_points` · `double_points` · `doubled` · `can_recover` · `can_double` · `double_bonus`

## 광고 · 플러스로 받기

`lite_ad_start(p_kind text, p_run uuid default null) → json`
- `p_kind` 'RECOVER' | 'DOUBLE'. DOUBLE 은 `p_run` 필수(오늘 내 OK 러닝).
- 거절 `{"ok": false, "reason": …}` — `limit`(오늘 다 씀) · `no_run` · `already`(그 러닝 이미 2배) · `not_today` · `nothing`(2배할 포인트 0) · `v1`.
- 플러스면 바로 적용: `{"ok": true, "applied": true, "result": <아래 result>}` — 광고를 띄우지 않는다.
- 아니면 `{"ok": true, "applied": false, "ticket": "<uuid>", "verify": "CLIENT"|"SSV"}` — 앱은 보상형 광고를
  `ServerSideVerificationOptions(userId = auth uid, customData = ticket)` 로 띄운다.

`lite_ad_finish(p_ticket uuid) → json` — 광고 보상을 받은 뒤(onUserEarnedReward) 부른다.
- CLIENT: 표를 적용하고 `{"ok": true, "applied": true, "result": …}`.
- SSV: SSV 가 이미 왔으면 `applied: true` + result, 아직이면 `{"ok": true, "applied": false, "pending": true}` — 앱은 2초마다 5번까지 다시 묻고,
  그래도 아니면 "확인되면 들어가요" 한 줄(SSV 가 오면 서버가 적용한다).
- 거절: `expired`(10분 넘음) · `unknown` · `limit`(그새 한도).

`result` = `{"kind", "stamina_left_sec", "points_added", "run_id"|null, "recovers_left", "doubles_left", "points"(잔액)}`
- RECOVER: 오늘 체력 + recover_sec → 오늘 러닝의 덮지 못한 몫(최근 것부터)을 채워 포인트로(그 러닝의 레벨 값) → 남는 체력은 다음 러닝에.
- DOUBLE: `min(그 러닝 걸음 포인트(소수), slot_points(그 러닝 레벨))` 을 더함.
- 둘 다 하루 안전 상한 안에서. 같은 표는 한 번만(다시 부르면 같은 result).

`economy.lite_ad_ssv(p_user uuid, p_ticket uuid, p_tx text, p_unit text) → json` — **서비스 역할만**(엣지 함수 `admob-ssv`). `ad_tx` 로 한 번만.

`lite_noads_buy() → json` — 포인트 `lite_noads_price` 를 내고 오늘 자정(한국)까지. `{"ok": true, "noads_until", "points"}` · 거절 `short` · `already`.

`economy.lite_plus_upsert(p_user, p_product, p_token, p_state, p_expires, p_auto, p_raw) → void` — 서비스 역할만(엣지 함수 `play-billing`).
`economy.lite_plus_grant(p_email text, p_days int)` — SQL 창(운영자) 시험용.

## 엣지 함수

### `admob-ssv` (GET, 로그인 없음 — AdMob 이 부른다)
- 쿼리의 `signature` · `key_id` 를 `https://www.gstatic.com/admob/reward/verifier-keys.json` 의 공개키(ECDSA P-256, SHA-256)로 확인. 서명 대상은
  `signature=` 앞까지의 쿼리 문자열 그대로.
- `user_id` · `custom_data`(표) · `transaction_id` · `ad_unit` 을 `economy.lite_ad_ssv` 로. 응답은 늘 200(실패도 — AdMob 재시도는 중복을 만든다, 로그로 남김).
- 키는 1시간 캐시. 비밀 필요 없음(SUPABASE_URL · SUPABASE_SERVICE_ROLE_KEY 는 기본).

### `play-billing` (POST)
- 앱: `Authorization: Bearer <사용자 토큰>`, 몸통 `{"product_id", "purchase_token"}` → Google Play Developer API
  `purchases.subscriptionsv2.get(packageName, token)` → 상태 · 만료를 `economy.lite_plus_upsert` → `{"ok", "active", "until"}`.
  확인되면 `acknowledge` 도 서버가 한다(3일 안에 안 하면 환불된다).
- RTDN: 몸통이 Pub/Sub 푸시(`{"message": {"data": base64}}`)이고 쿼리 `?rtdn=<PLAY_RTDN_SECRET>` 가 맞으면 → 토큰으로 다시 조회해 같은 upsert.
  토큰의 사용자는 `lite_plus.purchase_token` 으로 찾는다(처음 보는 토큰이면 `obfuscatedExternalAccountId` = 사용자 id).
- 비밀: `PLAY_SERVICE_ACCOUNT`(서비스 계정 JSON) · `PLAY_PACKAGE`(com.stepup.android) · `PLAY_RTDN_SECRET`.

## 앱 빌드

- 광고 · 결제 라이브러리는 **debug · qa 에만**(`src/liteAds/` — `com.stepup.android.ads.LiteAdsImpl` · `LiteBillingImpl`), release · storePreview 는
  같은 이름의 빈 자리(`src/noLiteAds/`) — LITE 를 스토어에 열 때 옮긴다. 화면은 `app/src/main/.../ads/LiteMoney.kt` 의 모양만 안다.
- 판: Google Mobile Ads `24.8.0`(24.9 부터 Kotlin 2.2 로 컴파일돼 이 프로젝트의 Kotlin 2.0 이 읽지 못한다 — Kotlin 을 올릴 때 함께) · Play Billing `8.3.0`.
- AdMob 앱 id · 광고 단위 id 는 환경변수 `ADMOB_APP_ID` · `ADMOB_NATIVE_UNIT` · `ADMOB_REWARDED_UNIT`(CI 비밀) 또는 `~/.gradle/gradle.properties` 의
  `stepupAdmobAppId` · `stepupAdmobNativeUnit` · `stepupAdmobRewardedUnit` — 없으면 구글 시험 id(시험 광고만, 수익 없음). 앱 id 는 `src/debug` 매니페스트의
  `${admobAppId}`(qa 도 이 매니페스트를 쓴다).
- 광고 SDK 는 앱을 켤 때가 아니라 라이트 화면에 들어갈 때 깨운다(`OPTIMIZE_INITIALIZATION` · `LiteAdsImpl.init`). 보상형은 한 편을 미리 받아 둔다(50분).
- 네이티브 광고의 그림(미디어)은 늘 보인다(작은 칸도 120dp — 정책). 결제의 확인 · acknowledge 는 서버가 한다(앱은 하지 않는다 — 서버가 확인하지 못한 구매는 3일 뒤 Play 가 돌려준다).
- Robolectric(검사 · 화면 캡처)에서는 둘 다 없는 판처럼 군다(`Build.FINGERPRINT == "robolectric"`).
