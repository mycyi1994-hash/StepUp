// play-billing 의 계산만 — 네트워크 · Deno 없이 node --test 로 검사한다(billing.test.mjs).
//   - Play 구독(purchases.subscriptionsv2)의 답 → 서버 함수 lite_plus_upsert 에 넘길 값
//   - 실시간 알림(RTDN — Pub/Sub 푸시 본문) 풀기
//   - 서비스 계정 JWT(RS256) 만들기 — WebCrypto pkcs8

export const PLUS_PRODUCTS = ["lite_plus_monthly"];
export const PUBLISHER_SCOPE = "https://www.googleapis.com/auth/androidpublisher";
export const TOKEN_URL = "https://oauth2.googleapis.com/token";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export const isUuid = (s) => typeof s === "string" && UUID.test(s);

/** 구매 토큰 — Play 토큰은 글자 · 숫자 · . _ - 만(경로에 넣으므로 모양을 먼저 본다) */
export const validToken = (t) => typeof t === "string" && t.length >= 10 && t.length <= 4096 && /^[A-Za-z0-9._\-]+$/.test(t);

/** 서버의 "살아 있음"과 같은 상태(economy.lite_plus_active — GRANT 는 시험 계정용이라 Play 에서는 오지 않는다) */
export const ACTIVE_STATES = ["ACTIVE", "IN_GRACE_PERIOD", "CANCELED"];

/**
 * subscriptionsv2 답 → 우리 값.
 *   state      subscriptionState 에서 SUBSCRIPTION_STATE_ 를 뗀 것(없으면 UNSPECIFIED)
 *   expiresAt  lineItems[].expiryTime 가운데 가장 늦은 것(ISO, 없으면 null)
 *   autoRenew  어느 줄이든 autoRenewingPlan.autoRenewEnabled
 *   accountId  externalAccountIdentifiers.obfuscatedExternalAccountId(앱이 결제 창에 실은 계정 id)
 *   ackPending acknowledgementState 가 PENDING — 3일 안에 확인하지 않으면 Play 가 돌려준다
 *   products   lineItems[].productId
 *   linkedToken linkedPurchaseToken(다시 구독 · 바꾼 구독이면 앞 구매의 토큰)
 */
export function mapSubscription(v2) {
  const s = v2 ?? {};
  const items = Array.isArray(s.lineItems) ? s.lineItems : [];
  let expires = null;
  for (const it of items) {
    const t = Date.parse(it?.expiryTime ?? "");
    if (Number.isFinite(t) && (expires === null || t > expires)) expires = t;
  }
  const state = String(s.subscriptionState ?? "").replace(/^SUBSCRIPTION_STATE_/, "") || "UNSPECIFIED";
  return {
    state,
    expiresAt: expires === null ? null : new Date(expires).toISOString(),
    autoRenew: items.some((it) => it?.autoRenewingPlan?.autoRenewEnabled === true),
    accountId: s.externalAccountIdentifiers?.obfuscatedExternalAccountId ?? null,
    ackPending: s.acknowledgementState === "ACKNOWLEDGEMENT_STATE_PENDING",
    products: items.map((it) => it?.productId).filter((p) => typeof p === "string"),
    linkedToken: typeof s.linkedPurchaseToken === "string" ? s.linkedPurchaseToken : null,
  };
}

/** 지금 살아 있는가(서버와 같은 규칙 — 앱에 바로 알려 줄 때) */
export function isActive(m, now = Date.now()) {
  return ACTIVE_STATES.includes(m.state) && m.expiresAt !== null && Date.parse(m.expiresAt) > now;
}

/**
 * 앱이 보낸 구매가 이 사람 · 이 상품인가.
 * → null(괜찮음) | "product"(플러스 상품이 아님) | "account"(결제 창에 다른 계정 id 가 실렸다)
 *   계정 id 가 비어 있으면(예전 구매 · 다른 경로) 받는다 — 토큰 하나는 한 사람에게만 묶인다(서버 token_taken)
 */
export function purchaseProblem(m, productId, uid) {
  if (!PLUS_PRODUCTS.includes(productId)) return "product";
  if (m.products.length > 0 && !m.products.includes(productId)) return "product";
  if (m.accountId && m.accountId.toLowerCase() !== String(uid).toLowerCase()) return "account";
  return null;
}

/**
 * Pub/Sub 푸시 본문 → 구독 알림.
 * → {kind:"sub", token, type, productId, packageName} | {kind:"test"} | {kind:"other"} | null(모양 틀림)
 */
export function decodeRtdn(body) {
  const data = body?.message?.data;
  if (typeof data !== "string" || !data) return null;
  let n;
  try {
    const bin = atob(data.replace(/-/g, "+").replace(/_/g, "/"));
    n = JSON.parse(new TextDecoder().decode(Uint8Array.from(bin, (c) => c.charCodeAt(0))));
  } catch {
    return null;
  }
  if (n?.testNotification) return { kind: "test" };
  const sub = n?.subscriptionNotification;
  if (!sub) return { kind: "other" };
  if (!validToken(sub.purchaseToken)) return null;
  return {
    kind: "sub",
    token: sub.purchaseToken,
    type: Number(sub.notificationType ?? 0),
    productId: typeof sub.subscriptionId === "string" ? sub.subscriptionId : null,
    packageName: typeof n.packageName === "string" ? n.packageName : null,
  };
}

/** 같은 길이면 끝까지 비교(비밀 맞대기) */
export function sameSecret(a, b) {
  const x = new TextEncoder().encode(String(a ?? ""));
  const y = new TextEncoder().encode(String(b ?? ""));
  if (x.length === 0 || x.length !== y.length) return false;
  let d = 0;
  for (let i = 0; i < x.length; i++) d |= x[i] ^ y[i];
  return d === 0;
}

export function base64url(bytes) {
  const raw = typeof bytes === "string" ? new TextEncoder().encode(bytes) : bytes;
  let bin = "";
  for (const b of raw) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

/** 서비스 계정 키(JSON 문자열 또는 객체) → {client_email, private_key}. 모양이 틀리면 null */
export function parseServiceAccount(raw) {
  let sa = raw;
  if (typeof raw === "string") {
    try {
      sa = JSON.parse(raw);
    } catch {
      return null;
    }
  }
  if (!sa || typeof sa.client_email !== "string" || typeof sa.private_key !== "string") return null;
  return { client_email: sa.client_email, private_key: sa.private_key };
}

/** OAuth 토큰을 받을 서명한 JWT(RS256, 1시간) */
export async function serviceAccountJwt(sa, scope = PUBLISHER_SCOPE, nowSec = Math.floor(Date.now() / 1000)) {
  const header = base64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = base64url(JSON.stringify({ iss: sa.client_email, scope, aud: TOKEN_URL, iat: nowSec, exp: nowSec + 3600 }));
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const sig = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${claims}`)));
  return `${header}.${claims}.${base64url(sig)}`;
}
