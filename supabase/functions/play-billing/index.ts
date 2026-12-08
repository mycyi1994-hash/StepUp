// play-billing — 라이트 플러스 구독(Play 정기 결제 lite_plus_monthly)을 Play 에 물어 서버에 적는다(0144 · LITE 경제 2판).
//
// 두 길:
//   1. 앱(POST, 머리글 Authorization: Bearer <로그인 토큰>, 본문 {product_id, purchase_token})
//      — 사고 난 뒤 · 앱을 열 때 가진 구매를 다시 확인시킬 때. Play 에 묻고 → public.lite_plus_upsert → 확인 전이면 acknowledge
//      → {ok, active, until}. 결제 창에 실린 계정 id(obfuscatedAccountId)가 있으면 부른 사람과 같아야 한다.
//   2. Play 실시간 알림(RTDN — Pub/Sub 푸시, POST …/play-billing?rtdn=<PLAY_RTDN_SECRET>)
//      — 갱신 · 해지 · 만료 · 환불마다. 토큰을 다시 물어 같은 함수로 적는다. 사람은 그 토큰의 줄 → 앞 구매(linkedPurchaseToken)의 줄 →
//      결제 창의 계정 id 차례로 찾는다. 모르는 토큰이면 넘긴다(앱이 사고 나서 1번으로 적는다).
// 앱이 보낸 값은 믿지 않는다 — 상태 · 만료는 늘 Play 의 답.
//
// 필요한 비밀(Supabase › Edge Functions › Secrets — 저장소 · 채팅에 올리지 않는다):
//   PLAY_SERVICE_ACCOUNT  Play Console 에 연결한 서비스 계정 키 JSON 전체(Android Publisher API)
//   PLAY_PACKAGE          앱 패키지 이름
//   PLAY_RTDN_SECRET      Pub/Sub 푸시 주소의 rtdn= 값(임의의 긴 문자열)
// SUPABASE_URL · SUPABASE_ANON_KEY · SUPABASE_SERVICE_ROLE_KEY 는 Supabase 가 넣어 준다.
// "Verify JWT" 는 끈다(Pub/Sub 은 로그인 토큰이 없다 — 앱 길은 여기서 토큰을 확인한다).
// 계산(Play 답 읽기 · 알림 풀기 · 서비스 계정 JWT)은 billing.mjs — billing.test.mjs 가 검사한다.

import { createClient } from "jsr:@supabase/supabase-js@2";
import {
  decodeRtdn,
  isUuid,
  mapSubscription,
  parseServiceAccount,
  PLUS_PRODUCTS,
  purchaseProblem,
  sameSecret,
  serviceAccountJwt,
  TOKEN_URL,
  validToken,
} from "./billing.mjs";

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

const log = (outcome: string, extra: Record<string, unknown> = {}) =>
  console.log(JSON.stringify({ fn: "play-billing", outcome, ...extra }));

const API = "https://androidpublisher.googleapis.com/androidpublisher/v3/applications";

// ── Google 접근 토큰 ─────────────────────────────────────────────

let cachedToken: { token: string; expires: number } | null = null;

async function accessToken(saRaw: string): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedToken && cachedToken.expires - 60 > now) return cachedToken.token;
  const sa = parseServiceAccount(saRaw);
  if (!sa) throw new Error("service_account");
  const res = await fetch(TOKEN_URL, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: await serviceAccountJwt(sa) }),
  });
  if (!res.ok) throw new Error(`google_token_${res.status}`);
  const body = await res.json();
  cachedToken = { token: body.access_token, expires: now + (body.expires_in ?? 3600) };
  return cachedToken.token;
}

type Lookup = { kind: "ok"; sub: Record<string, unknown> } | { kind: "gone" } | { kind: "retry"; status: number };

async function lookup(pkg: string, token: string, bearer: string): Promise<Lookup> {
  const res = await fetch(`${API}/${encodeURIComponent(pkg)}/purchases/subscriptionsv2/tokens/${encodeURIComponent(token)}`, {
    headers: { Authorization: `Bearer ${bearer}` },
  });
  if (res.ok) return { kind: "ok", sub: await res.json() };
  // 400 · 404 · 410: 그런 구매가 없다(지어낸 토큰 · 오래전에 끝난 구매) — 다시 물어도 같다
  if (res.status === 400 || res.status === 404 || res.status === 410) return { kind: "gone" };
  return { kind: "retry", status: res.status };
}

async function acknowledge(pkg: string, productId: string, token: string, bearer: string): Promise<boolean> {
  const res = await fetch(
    `${API}/${encodeURIComponent(pkg)}/purchases/subscriptions/${encodeURIComponent(productId)}/tokens/${encodeURIComponent(token)}:acknowledge`,
    { method: "POST", headers: { Authorization: `Bearer ${bearer}`, "Content-Type": "application/json" }, body: "{}" },
  );
  return res.ok;
}

// 서버에 남기는 Play 답 — 다시 볼 때 필요한 것만(토큰 · 결제 수단 · 지역은 남기지 않는다)
function rawOf(sub: Record<string, unknown>) {
  const items = Array.isArray(sub.lineItems) ? sub.lineItems as Record<string, unknown>[] : [];
  return {
    subscriptionState: sub.subscriptionState ?? null,
    acknowledgementState: sub.acknowledgementState ?? null,
    latestOrderId: sub.latestOrderId ?? null,
    startTime: sub.startTime ?? null,
    testPurchase: sub.testPurchase != null,
    lineItems: items.map((it) => ({ productId: it.productId ?? null, expiryTime: it.expiryTime ?? null })),
  };
}

function service() {
  return createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
}

// ── 1. 앱 ──────────────────────────────────────────────────────

async function fromApp(req: Request, saRaw: string, pkg: string): Promise<Response> {
  const auth = req.headers.get("Authorization") ?? "";
  const jwt = auth.startsWith("Bearer ") ? auth.slice(7) : "";
  if (!jwt) return json({ ok: false, reason: "sign_in" }, 401);
  const anon = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_ANON_KEY")!, { auth: { persistSession: false } });
  const { data: who, error: whoErr } = await anon.auth.getUser(jwt);
  if (whoErr || !who?.user) return json({ ok: false, reason: "sign_in" }, 401);
  const uid = who.user.id;

  let productId = "";
  let token = "";
  try {
    const b = await req.json();
    productId = String(b?.product_id ?? "");
    token = String(b?.purchase_token ?? "");
  } catch { /* 본문 없음 */ }
  if (!PLUS_PRODUCTS.includes(productId) || !validToken(token)) return json({ ok: false, reason: "invalid" }, 400);

  let bearer: string;
  try {
    bearer = await accessToken(saRaw);
  } catch (e) {
    log("google_token_error", { why: String((e as Error).message) });
    return json({ ok: false, reason: "play_unavailable" }, 502);
  }
  const got = await lookup(pkg, token, bearer);
  if (got.kind === "gone") return json({ ok: false, reason: "not_found" }, 404);
  if (got.kind === "retry") {
    log("play_error", { status: got.status });
    return json({ ok: false, reason: "play_unavailable" }, 502);
  }
  const m = mapSubscription(got.sub);
  const problem = purchaseProblem(m, productId, uid);
  if (problem) {
    log("refused", { why: problem });
    return json({ ok: false, reason: problem }, 403);
  }

  const { data, error } = await service().rpc("lite_plus_upsert", {
    p_user: uid,
    p_product: productId,
    p_token: token,
    p_state: m.state,
    p_expires: m.expiresAt,
    p_auto: m.autoRenew,
    p_raw: rawOf(got.sub),
  });
  if (error) {
    if (error.code === "42501") return json({ ok: false, reason: "token_taken" }, 409);
    log("rpc_error", { code: error.code });
    return json({ ok: false, reason: "error" }, 500);
  }
  // 적은 뒤에 확인한다 — 확인하지 않으면 Play 가 3일 뒤 돌려준다. 실패해도 앱이 다음에 다시 부르면 또 한다
  if (m.ackPending && m.state !== "PENDING") {
    const acked = await acknowledge(pkg, productId, token, bearer);
    log(acked ? "acknowledged" : "ack_error");
  }
  const r = (data ?? {}) as { active?: boolean; until?: string | null };
  log("recorded", { state: m.state, active: !!r.active });
  return json({ ok: true, active: !!r.active, until: r.until ?? null });
}

// ── 2. Play 실시간 알림 ─────────────────────────────────────────

async function fromRtdn(req: Request, saRaw: string, pkg: string): Promise<Response> {
  let body: unknown = null;
  try {
    body = await req.json();
  } catch { /* 모양 틀림 */ }
  const n = decodeRtdn(body);
  // 다시 보내도 나아지지 않는 것은 200 으로 받는다(Pub/Sub 이 다시 보내지 않게)
  if (!n) return (log("rtdn_shape"), new Response(null, { status: 204 }));
  if (n.kind !== "sub") return (log(`rtdn_${n.kind}`), new Response(null, { status: 204 }));
  if (n.packageName && n.packageName !== pkg) return (log("rtdn_other_package"), new Response(null, { status: 204 }));
  if (n.productId && !PLUS_PRODUCTS.includes(n.productId)) return (log("rtdn_other_product"), new Response(null, { status: 204 }));

  let bearer: string;
  try {
    bearer = await accessToken(saRaw);
  } catch (e) {
    log("google_token_error", { why: String((e as Error).message) });
    return new Response(null, { status: 503 }); // 다시 보내 달라
  }
  const got = await lookup(pkg, n.token, bearer);
  if (got.kind === "gone") return (log("rtdn_gone", { type: n.type }), new Response(null, { status: 204 }));
  if (got.kind === "retry") return (log("play_error", { status: got.status }), new Response(null, { status: 503 }));
  const m = mapSubscription(got.sub);
  const productId = n.productId ?? m.products.find((p: string) => PLUS_PRODUCTS.includes(p)) ?? PLUS_PRODUCTS[0];

  const db = service();
  // 사람 찾기 — 이 토큰의 줄(서버가 p_user 없이 찾는다) → 앞 구매의 줄 → 결제 창의 계정 id
  let user: string | null = null;
  const own = await db.from("lite_plus").select("user_id").eq("purchase_token", n.token).maybeSingle();
  if (!own.data && m.linkedToken) {
    const prev = await db.from("lite_plus").select("user_id").eq("purchase_token", m.linkedToken).maybeSingle();
    user = (prev.data?.user_id as string | undefined) ?? null;
  }
  if (!own.data && !user && isUuid(m.accountId)) user = m.accountId!.toLowerCase();

  const { data, error } = await db.rpc("lite_plus_upsert", {
    p_user: own.data ? null : user,
    p_product: productId,
    p_token: n.token,
    p_state: m.state,
    p_expires: m.expiresAt,
    p_auto: m.autoRenew,
    p_raw: rawOf(got.sub),
  });
  if (error) {
    log(error.code === "42501" ? "rtdn_token_taken" : "rpc_error", { code: error.code });
    // 데이터베이스가 잠깐 바빴으면 다시 받는다 · 규칙 거절(토큰 주인 다름 · 값 틀림)은 넘긴다
    return new Response(null, { status: error.code === "42501" || error.code === "22023" ? 204 : 503 });
  }
  const r = (data ?? {}) as { ok?: boolean; reason?: string; active?: boolean };
  if (!r.ok) {
    log(`rtdn_${r.reason ?? "refused"}`, { type: n.type });
    return new Response(null, { status: 204 });
  }
  if (m.ackPending && m.state !== "PENDING") log((await acknowledge(pkg, productId, n.token, bearer)) ? "acknowledged" : "ack_error");
  log("rtdn_recorded", { type: n.type, state: m.state, active: !!r.active });
  return new Response(null, { status: 204 });
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ ok: false, reason: "method" }, 405);
  const saRaw = Deno.env.get("PLAY_SERVICE_ACCOUNT") ?? "";
  const pkg = Deno.env.get("PLAY_PACKAGE") ?? "";
  const url = new URL(req.url);
  const rtdn = url.searchParams.get("rtdn");

  if (rtdn !== null) {
    const secret = Deno.env.get("PLAY_RTDN_SECRET") ?? "";
    if (!sameSecret(rtdn, secret)) {
      log("rtdn_forbidden");
      return new Response(null, { status: 403 });
    }
    if (!saRaw || !pkg) return (log("not_configured"), new Response(null, { status: 503 }));
    return await fromRtdn(req, saRaw, pkg);
  }
  if (!saRaw || !pkg) return json({ ok: false, reason: "not_configured" }, 503);
  return await fromApp(req, saRaw, pkg);
});
