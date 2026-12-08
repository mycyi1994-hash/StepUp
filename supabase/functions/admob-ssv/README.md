# admob-ssv — 보상형 광고 서버 확인(SSV)

라이트 경제 2판(0144)의 광고 표(`lite_ad_start` 가 준 ticket)를 AdMob 이 직접 확인해 채운다.
앱은 보상형 광고에 `user_id` = 계정 id, `custom_data` = 광고 표 id 를 싣고, 광고를 끝까지 보면 AdMob 이 이 함수를 부른다.

- 서명: ECDSA P-256 / SHA-256 — Google 공개 키 `verifier-keys.json`(1시간 담아 둠). 서명한 글은 `&signature=` 앞까지의 쿼리 그대로.
- 적용: 서비스 역할로 `public.lite_ad_ssv(사람, 표, 거래 번호, 광고 단위)` — 같은 거래 번호는 한 번만, 표를 만든 지 15분 안만.
- 답은 늘 200. 무엇이 되었는지는 함수 로그의 `outcome`(applied · duplicate · already · expired · bad_signature · test …).
- AdMob 콘솔의 "URL 확인"은 사람 · 표 없이 와서 `test` 로 넘긴다.

## 켜는 법 (한 번, 사용자 몫) — 순서는 docs/운영-배포후-할일.md "LITE 광고 · 플러스"

1. 올리기: `supabase functions deploy admob-ssv --no-verify-jwt` (AdMob 은 로그인 토큰이 없다 — `ssv.mjs` 도 함께 올라간다).
2. AdMob › 앱 › 보상형 광고 단위 › 서버 측 확인 › 콜백 URL `https://<프로젝트>.supabase.co/functions/v1/admob-ssv` → "URL 확인".
3. 콜백이 들어오는 것을 로그에서 본 뒤 설정 `lite_ad_verify` 를 `"SSV"` 로(그 전에는 앱이 끝냈다고 하면 적용 — `"CLIENT"`).

비밀은 없다. 검사: `node --test supabase/functions/*/*.test.mjs`(만든 P-256 키로 서명 · 틀린 서명 · 덧붙인 칸 · DER 풀기).
