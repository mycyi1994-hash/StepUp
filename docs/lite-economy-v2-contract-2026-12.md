# LITE 경제 2판 — 서버 ↔ 앱 ↔ 엣지 함수 약속 (서버 0144)

설계와 까닭은 [lite-economy-v2-2026-12-08.md](lite-economy-v2-2026-12-08.md). 숫자는 모두 서버 설정에서 읽는다 — **앱은 셈하지 않고 받은 값을 그린다.**
`lite_economy_rule` 이 "V1" 이면 `lite_me` · `lite_join` · `lite_record_run` · `lite_run` 은 0135 와 바이트까지 같은 모양(새 칸 · `economy` 칸 모두 없음 —
앱은 `economy` 칸이 없으면 1판으로 그린다)이고, 광고 · 광고 없는 하루 함수는 `{"ok": false, "reason": "v1"}`.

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
  ad_tx text unique null, ad_unit text null, created_at, done_at, result jsonb)` — 앱이 끝내는 것(CLIENT)은 10분 안, AdMob 확인(SSV)은 15분 안
- `public.lite_plus(user_id pk, product_id, purchase_token unique, state, expires_at, auto_renew, updated_at, raw jsonb)` — 앱은 읽기만(자기 줄), 쓰기는 서비스 역할만
- `economy.lite_points.kind` 에 `'RECOVER'`(ref `recover:<표>`) · `'DOUBLE'`(`double:<표>`) · `'NOADS'`(음수, `noads:<사람>:<한국 날짜>`) 더함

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
- 거절 `{"ok": false, "reason": …}` — `limit`(오늘 다 씀) · `no_run` · `already`(그 러닝 이미 2배) · `not_today` · `nothing`(2배할 포인트 0) ·
  `cap`(오늘 하루 상한을 이미 채움 — 받아도 0) · `v1`. 차례: RECOVER 는 limit → cap, DOUBLE 은 no_run → not_today → already → nothing → limit → cap.
  `p_kind` 가 둘 다 아니면 예외 22023 `kind_invalid`.
- 플러스면 바로 적용: `{"ok": true, "applied": true, "result": <아래 result>}` — 광고를 띄우지 않는다.
- 아니면 `{"ok": true, "applied": false, "ticket": "<uuid>", "verify": "CLIENT"|"SSV"}` — 앱은 보상형 광고를
  `ServerSideVerificationOptions(userId = auth uid, customData = ticket)` 로 띄운다.

`lite_ad_finish(p_ticket uuid) → json` — 광고 보상을 받은 뒤(onUserEarnedReward) 부른다.
- CLIENT: 표를 적용하고 `{"ok": true, "applied": true, "result": …}`.
- SSV: SSV 가 이미 왔으면 `applied: true` + result, 아직이면 `{"ok": true, "applied": false, "pending": true}` — 앱은 2초마다 5번까지 다시 묻고,
  그래도 아니면 "확인되면 들어가요" 한 줄(SSV 가 오면 서버가 적용한다).
- 거절: `expired`(CLIENT 10분 · SSV 15분 넘음) · `unknown`(내 표가 아님) · 적용할 때의 까닭(`limit` · `cap` · `not_today` … — 그새 바뀜). 거절된 표는 끝(VOID — 다시 불러도 같은 까닭).

`result` = `{"kind", "stamina_left_sec", "points_added", "run_id"|null, "recovers_left", "doubles_left", "points"(잔액)}`
- RECOVER: 오늘 체력 + recover_sec → 오늘 러닝의 덮지 못한 몫(늦게 끝난 것부터)을 채워 포인트로(그 러닝의 레벨 값) → 남는 체력은 다음 러닝에.
  `run_id` 는 채운 러닝 가운데 가장 최근 것(채운 것이 없으면 null).
- DOUBLE: `min(그 러닝 걸음 포인트(소수), slot_points(그 러닝 레벨))` 을 더함.
- 둘 다 하루 안전 상한 안에서. 같은 표는 한 번만(다시 부르면 같은 result).

`public.lite_ad_ssv(p_user uuid, p_ticket uuid, p_tx text, p_unit text default null) → json` — **서비스 역할만**(엣지 함수 `admob-ssv` — 앱 역할 · anon 은 못 부른다.
엣지 함수가 `db.rpc` 로 부르므로 public 에 두고 실행 권한을 service_role 에만). `ad_tx` 로 한 번만, 확인 방식(CLIENT · SSV)과 상관없이 열린 표면 적용.
→ `{ok:true, applied:true}` · `{ok:true, applied:false, duplicate:true}`(같은 거래 번호) · `{ok:true, applied:false, already:true}`(앱이 먼저 채움) ·
`{ok:false, reason}` — `invalid` · `unknown` · `user_mismatch` · `expired`(15분) · `lite_disabled` · 적용할 때의 까닭.

`lite_noads_buy() → json` — 포인트 `lite_noads_price` 를 내고 오늘 자정(한국)까지. `{"ok": true, "noads_until", "points"}` · 거절 `short` ·
`already`(이미 광고 없음 — 오늘 산 것 또는 플러스) · `v1`. 쓴 포인트는 하루 상한에 세지 않는다.

`public.lite_plus_upsert(p_user uuid, p_product text, p_token text, p_state text, p_expires timestamptz, p_auto boolean, p_raw jsonb default '{}') → json`
— 서비스 역할만(엣지 함수 `play-billing`, public 에 두는 까닭은 위와 같다). `p_user` 가 null 이면(실시간 알림) 토큰의 줄로 사람을 찾는다.
→ `{ok:true, user_id, active, until}` · `{ok:false, reason: unknown_token | unknown_user}`. 다른 사람에게 묶인 토큰은 예외 42501 `token_taken`,
빈 값은 22023 `plus_invalid`. 한 사람의 줄은 하나 — 같은 토큰이거나 만료가 같거나 더 늦은 구매일 때만 바꾼다(늦게 온 예전 구매가 새 구독을 덮지 않게).
살아 있음 = state `ACTIVE` · `IN_GRACE_PERIOD` · `CANCELED` · `GRANT` 이고 `expires_at > now()`.
`economy.lite_plus_grant(p_email text, p_days int) → json` — SQL 창(운영자) 시험용. 날을 이어 붙이고(0 이하면 지금 끝냄), Play 구독이 살아 있으면 22023 `already_plus`.

`economy.lite_v2_relevel_0144() → int` — 0144 를 올릴 때 한 번(표시 `lite_v2_relevel_0144`): 2판의 레벨 걸음(1만 보)으로 신발 레벨을 다시 센다 — 올라가기만.
V1 으로 올리면 건너뛴다(표시도 남기지 않아 나중에 V2 로 바꾼 뒤 SQL 창에서 한 번 부르면 된다). 이미 했으면 null.

운영자 페이지에는 새 손잡이가 없다 — 값은 SQL 창에서 `economy_settings` 로.

## 엣지 함수

### `admob-ssv` (GET, 로그인 없음 — AdMob 이 부른다)
- 쿼리의 `signature` · `key_id` 를 `https://www.gstatic.com/admob/reward/verifier-keys.json` 의 공개키(ECDSA P-256, SHA-256)로 확인. 서명 대상은
  `signature=` 앞까지의 쿼리 문자열 그대로.
- `user_id` · `custom_data`(표) · `transaction_id` · `ad_unit` 을 `public.lite_ad_ssv` 로. 응답은 늘 200(실패도 — AdMob 재시도는 중복을 만든다, 로그로 남김).
  사람 · 표가 없는 콜백(AdMob 콘솔의 "URL 확인")은 `test` 로 넘긴다. 서명 뒤에 덧붙인 칸이 있으면 모양 틀림.
- 키는 1시간 캐시(모르는 key_id 면 한 번 새로 받는다 — 1분에 한 번까지). 비밀 필요 없음(SUPABASE_URL · SUPABASE_SERVICE_ROLE_KEY 는 기본).

### `play-billing` (POST)
- 앱: `Authorization: Bearer <사용자 토큰>`, 몸통 `{"product_id", "purchase_token"}` → Google Play Developer API
  `purchases.subscriptionsv2.get(packageName, token)` → 상태 · 만료를 `economy.lite_plus_upsert` → `{"ok", "active", "until"}`.
  확인되면 `acknowledge` 도 서버가 한다(3일 안에 안 하면 환불된다).
- RTDN: 몸통이 Pub/Sub 푸시(`{"message": {"data": base64}}`)이고 쿼리 `?rtdn=<PLAY_RTDN_SECRET>` 가 맞으면 → 토큰으로 다시 조회해 같은 upsert.
  토큰의 사용자는 `lite_plus.purchase_token` → 앞 구매(`linkedPurchaseToken`)의 줄 → `obfuscatedExternalAccountId` 차례로 찾는다. 모르면 넘긴다.
  다시 받아야 할 때(구글 · DB 가 잠깐 안 됨)만 503, 나머지는 204(Pub/Sub 이 다시 보내지 않게).
- 앱 길: 결제 창의 계정 id 가 있으면 부른 사람과 같아야 한다(403 `account`). 거절 `sign_in` 401 · `invalid` 400 · `not_found` 404 · `product` 403 ·
  `token_taken` 409 · `play_unavailable` 502 · `not_configured` 503.
- 두 함수 모두 "Verify JWT" 를 끄고 올린다(AdMob · Pub/Sub 은 로그인 토큰이 없다 — play-billing 의 앱 길은 함수가 `auth.getUser` 로 확인한다).
- 순수 계산은 `admob-ssv/ssv.mjs` · `play-billing/billing.mjs`, 검사 `node --test supabase/functions/*/*.test.mjs`(CI `test-sql.yml`).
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
