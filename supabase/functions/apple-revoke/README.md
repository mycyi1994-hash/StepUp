# apple-revoke — Apple 로 로그인한 계정 삭제 때 Apple 토큰 취소

App Store 가이드라인 5.1.1(v): Apple 로 로그인을 주는 앱은 계정을 지울 때 Apple 토큰을 취소해야 한다. iOS 앱이 계정 삭제 직전에
Apple 로 다시 인증해 받은 `authorizationCode` 를 이 함수에 보내고, 결과와 상관없이 `account_delete` 를 부른다.

## 켜는 법 (한 번, 사용자 몫)

1. Apple 개발자 계정 › Keys › "Sign in with Apple" 을 켠 키 만들기 → `.p8` 파일 · Key ID. **이 파일은 비밀이다.**
2. Supabase › Edge Functions › 새 함수 `apple-revoke` — 이 폴더의 `index.ts` 를 붙여 넣고 Deploy. "Verify JWT" 는 **켠다**.
3. Secrets: `APPLE_TEAM_ID` · `APPLE_KEY_ID` · `APPLE_PRIVATE_KEY`(.p8 내용 전체) · `APPLE_CLIENT_ID`(iOS 번들 id).

비밀이 없으면 함수는 `{ok:false, reason:"not_configured"}` 를 돌려주고, 앱은 그대로 계정을 지운다.
