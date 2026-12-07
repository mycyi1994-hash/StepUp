// apple-revoke — Apple 로 로그인한 계정을 지울 때 Apple 토큰을 취소한다(App Store 가이드라인 5.1.1(v), 0138 · iOS 앱).
//
// iOS 앱은 계정 삭제 직전에 Apple 로 다시 인증해 받은 authorizationCode 를 보낸다(본문 {"authorization_code": "..."},
// 머리글 Authorization: Bearer <그 사람의 로그인 토큰>). 여기서
//   1. 로그인 토큰이 Apple 로 로그인한 사람인지 확인하고
//   2. 우리 비밀 키로 만든 client_secret(ES256 JWT)로 코드를 refresh_token 으로 바꾼 뒤
//   3. https://appleid.apple.com/auth/revoke 로 취소한다.
// 실패해도 계정 삭제는 막지 않는다(앱은 결과와 상관없이 account_delete 를 부른다) — 답은 {ok, reason}.
//
// 필요한 비밀(Supabase › Edge Functions › Secrets — 저장소 · 채팅에 올리지 않는다):
//   APPLE_TEAM_ID      Apple 개발자 팀 id(10자)
//   APPLE_KEY_ID       "Sign in with Apple" 키의 id(10자)
//   APPLE_PRIVATE_KEY  그 키의 .p8 파일 내용 전체(-----BEGIN PRIVATE KEY----- …)
//   APPLE_CLIENT_ID    iOS 앱 번들 id(앱 안 Apple 로그인의 audience)
// SUPABASE_URL · SUPABASE_ANON_KEY 는 Supabase 가 넣어 준다. "Verify JWT" 는 켠 채로 둔다.

import { createClient } from "jsr:@supabase/supabase-js@2";

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

function b64url(bytes: Uint8Array | string): string {
  const raw = typeof bytes === "string" ? new TextEncoder().encode(bytes) : bytes;
  let s = "";
  for (const b of raw) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function clientSecret(teamId: string, keyId: string, pem: string, clientId: string): Promise<string> {
  const der = Uint8Array.from(
    atob(pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "")),
    (c) => c.charCodeAt(0),
  );
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const now = Math.floor(Date.now() / 1000);
  const head = b64url(JSON.stringify({ alg: "ES256", kid: keyId }));
  const claims = b64url(JSON.stringify({ iss: teamId, iat: now, exp: now + 300, aud: "https://appleid.apple.com", sub: clientId }));
  // WebCrypto 의 ECDSA 서명은 이미 JWT 가 쓰는 r || s(64바이트) 모양이다
  const sig = new Uint8Array(await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, key, new TextEncoder().encode(`${head}.${claims}`)));
  return `${head}.${claims}.${b64url(sig)}`;
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ ok: false, reason: "method" }, 405);
  const auth = req.headers.get("Authorization") ?? "";
  const jwt = auth.startsWith("Bearer ") ? auth.slice(7) : "";
  if (!jwt) return json({ ok: false, reason: "sign_in" }, 401);

  const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, { auth: { persistSession: false } });
  const { data: who, error: whoErr } = await sb.auth.getUser(jwt);
  if (whoErr || !who?.user) return json({ ok: false, reason: "sign_in" }, 401);
  const providers: string[] = (who.user.app_metadata?.providers as string[] | undefined) ?? [String(who.user.app_metadata?.provider ?? "")];
  if (!providers.includes("apple")) return json({ ok: true, reason: "not_apple" });

  let code = "";
  try {
    code = String((await req.json())?.authorization_code ?? "");
  } catch { /* 본문 없음 */ }
  if (code.length < 10 || code.length > 2048) return json({ ok: false, reason: "code" }, 400);

  const teamId = Deno.env.get("APPLE_TEAM_ID") ?? "";
  const keyId = Deno.env.get("APPLE_KEY_ID") ?? "";
  const pem = Deno.env.get("APPLE_PRIVATE_KEY") ?? "";
  const clientId = Deno.env.get("APPLE_CLIENT_ID") ?? "";
  if (!teamId || !keyId || !pem || !clientId) return json({ ok: false, reason: "not_configured" }, 503);

  try {
    const secret = await clientSecret(teamId, keyId, pem, clientId);
    const tok = await fetch("https://appleid.apple.com/auth/token", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({ client_id: clientId, client_secret: secret, code, grant_type: "authorization_code" }),
    });
    if (!tok.ok) return json({ ok: false, reason: `token_${tok.status}` }, 502);
    const t = await tok.json();
    const token: string = t.refresh_token ?? t.access_token ?? "";
    const hint = t.refresh_token ? "refresh_token" : "access_token";
    if (!token) return json({ ok: false, reason: "no_token" }, 502);
    const rev = await fetch("https://appleid.apple.com/auth/revoke", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({ client_id: clientId, client_secret: secret, token, token_type_hint: hint }),
    });
    if (!rev.ok) return json({ ok: false, reason: `revoke_${rev.status}` }, 502);
    return json({ ok: true });
  } catch (_e) {
    // 비밀 · 토큰은 로그에 남기지 않는다
    return json({ ok: false, reason: "error" }, 500);
  }
});
