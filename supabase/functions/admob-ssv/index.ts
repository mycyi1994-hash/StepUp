// admob-ssv — AdMob 보상형 광고 서버 확인(SSV) 콜백을 받아 라이트 광고 표를 채운다(0144 · LITE 경제 2판).
//
// 앱은 보상형 광고를 띄울 때 user_id = 계정 id, custom_data = 광고 표 id(lite_ad_start 의 ticket)를 싣는다.
// 광고를 끝까지 보면 AdMob 이 이 주소를 GET 으로 부른다. 여기서
//   1. Google 공개 키(verifier-keys.json — 1시간 담아 둔다, 모르는 key_id 면 한 번 새로 받는다)로 서명을 확인하고
//   2. 서비스 역할로 public.lite_ad_ssv(사람, 표, 거래 번호, 광고 단위)를 부른다 — 적용 · 한 번만 · 15분은 서버가 정한다.
// 답은 늘 200(AdMob 은 답을 보지 않는다) — 무엇이 되었는지는 로그에만(키 · 토큰은 남기지 않는다).
//
// "Verify JWT" 는 끈다(AdMob 은 로그인 토큰이 없다 — 배포: supabase functions deploy admob-ssv --no-verify-jwt).
// 필요한 비밀: 없음. SUPABASE_URL · SUPABASE_SERVICE_ROLE_KEY 는 Supabase 가 넣어 준다.
// 계산(서명 나누기 · DER → r||s · 칸 읽기)은 ssv.mjs — test/ssv.test.mjs 가 만든 P-256 키로 검사한다.

import { createClient } from "jsr:@supabase/supabase-js@2";
import { KEYS_URL, parseKeys, rewardFields, verifySsv } from "./ssv.mjs";

const KEYS_TTL_MS = 60 * 60 * 1000;
let keyCache: { at: number; keys: Map<string, string> } | null = null;

async function fetchKeys(): Promise<Map<string, string>> {
  const res = await fetch(KEYS_URL);
  if (!res.ok) throw new Error(`keys ${res.status}`);
  const keys = parseKeys(await res.json());
  keyCache = { at: Date.now(), keys };
  return keys;
}

async function keyFor(keyId: string): Promise<string | null> {
  if (keyCache && Date.now() - keyCache.at < KEYS_TTL_MS) {
    const hit = keyCache.keys.get(keyId);
    if (hit) return hit;
    // 모르는 key_id — 키가 바뀌었을 수 있다. 1분 안에 이미 새로 받았으면 다시 받지 않는다(가짜 key_id 로 키 서버를 두드리지 않게)
    if (Date.now() - keyCache.at < 60 * 1000) return null;
  }
  return (await fetchKeys()).get(keyId) ?? null;
}

const done = (outcome: string, extra: Record<string, unknown> = {}) => {
  console.log(JSON.stringify({ fn: "admob-ssv", outcome, ...extra }));
  return new Response("ok", { status: 200, headers: { "Content-Type": "text/plain" } });
};

Deno.serve(async (req: Request) => {
  if (req.method !== "GET") return new Response("method", { status: 405 });

  // 쿼리는 받은 글자 그대로 — URL 객체로 다시 만들면 인코딩이 바뀌어 서명이 맞지 않을 수 있다
  const q = req.url.indexOf("?");
  const raw = q < 0 ? "" : req.url.slice(q + 1);

  let checked;
  try {
    checked = await verifySsv(raw, keyFor);
  } catch (_e) {
    return done("keys_error");
  }
  if (!checked.ok) return done(checked.reason ?? "refused");

  const f = rewardFields(checked.params);
  if (!f.ok) return done(f.reason ?? "fields");

  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false },
  });
  const { data, error } = await db.rpc("lite_ad_ssv", { p_user: f.user, p_ticket: f.ticket, p_tx: f.tx, p_unit: f.unit });
  if (error) return done("rpc_error", { code: error.code });
  const r = (data ?? {}) as { ok?: boolean; applied?: boolean; duplicate?: boolean; already?: boolean; reason?: string };
  const outcome = r.applied ? "applied" : r.duplicate ? "duplicate" : r.already ? "already" : r.reason ?? "refused";
  return done(outcome, { ticket: f.ticket.slice(0, 8) });
});
