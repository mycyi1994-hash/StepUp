# play-billing — 라이트 플러스 구독 확인

라이트 경제 2판(0144)의 플러스(Play 정기 결제 `lite_plus_monthly`)를 Play 에 물어 `public.lite_plus` 에 적는다.
앱이 보낸 상태는 믿지 않는다 — 상태 · 만료는 늘 Play(Android Publisher `purchases.subscriptionsv2`)의 답.

| 길 | 누가 | 하는 일 |
|---|---|---|
| `POST …/play-billing` 본문 `{product_id, purchase_token}`, 머리글 로그인 토큰 | 앱(산 뒤 · 앱을 열 때 가진 구매) | Play 에 묻고 → `lite_plus_upsert` → 확인 전이면 acknowledge → `{ok, active, until}` |
| `POST …/play-billing?rtdn=<PLAY_RTDN_SECRET>` Pub/Sub 푸시 | Play 실시간 알림(갱신 · 해지 · 만료 · 환불) | 토큰을 다시 물어 같은 함수로 적는다 |

- 결제 창에 실린 계정 id(`obfuscatedAccountId` — 앱이 계정 id 를 싣는다)가 있으면 부른 사람과 같아야 한다(아니면 403 `account`).
- 토큰 하나는 한 사람에게만(서버 `token_taken` → 409). 한 사람의 줄은 하나 — 늦게 온 예전 구매가 새 구독을 덮지 않는다.
- 알림의 사람 찾기: 그 토큰의 줄 → 앞 구매(`linkedPurchaseToken`)의 줄 → 결제 창의 계정 id. 모르면 넘긴다(앱이 사고 나서 적는다).
- 앱 길 거절: `sign_in` 401 · `invalid` 400 · `not_found` 404 · `account` · `product` 403 · `token_taken` 409 · `play_unavailable` 502 · `not_configured` 503.
- 알림 길은 다시 받아야 할 때(구글 · 데이터베이스가 잠깐 안 됨)만 503, 나머지는 204.

## 켜는 법 (한 번, 사용자 몫) — 순서는 docs/운영-배포후-할일.md "LITE 광고 · 플러스"

1. Play Console 에 구독 상품 `lite_plus_monthly` · Android Publisher API 를 켠 서비스 계정(권한: 주문 · 구독 보기 · 관리).
2. 비밀(Supabase › Edge Functions › Secrets — **저장소 · 채팅에 올리지 않는다**): `PLAY_SERVICE_ACCOUNT`(키 JSON 전체) · `PLAY_PACKAGE` · `PLAY_RTDN_SECRET`.
3. 올리기: `supabase functions deploy play-billing --no-verify-jwt` (Pub/Sub 은 로그인 토큰이 없다 — 앱 길은 함수가 토큰을 확인한다).
4. 실시간 알림: Pub/Sub 주제 + 푸시 구독 `https://<프로젝트>.supabase.co/functions/v1/play-billing?rtdn=<PLAY_RTDN_SECRET>` → Play Console › 수익 창출 설정에 그 주제.

검사: `node --test supabase/functions/*/*.test.mjs`(Play 답 읽기 · 알림 풀기 · pkcs8 서명).
