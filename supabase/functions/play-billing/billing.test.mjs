// play-billing 계산 검사 — node --test supabase/functions/*/*.test.mjs

import test from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync, verify } from "node:crypto";
import {
  decodeRtdn,
  isActive,
  mapSubscription,
  parseServiceAccount,
  purchaseProblem,
  sameSecret,
  serviceAccountJwt,
  validToken,
} from "./billing.mjs";

const UID = "e1440000-0000-0000-0000-000000000002";

// Play 문서의 subscriptionsv2 모양(값은 지어낸 것)
const sub = {
  kind: "androidpublisher#subscriptionPurchaseV2",
  startTime: "2026-12-01T00:00:00Z",
  subscriptionState: "SUBSCRIPTION_STATE_ACTIVE",
  latestOrderId: "GPA.0000-0000-0000-00000",
  acknowledgementState: "ACKNOWLEDGEMENT_STATE_PENDING",
  externalAccountIdentifiers: { obfuscatedExternalAccountId: UID },
  lineItems: [
    { productId: "lite_plus_monthly", expiryTime: "2027-01-01T00:00:00.123Z", autoRenewingPlan: { autoRenewEnabled: true } },
    { productId: "lite_plus_monthly", expiryTime: "2026-12-15T00:00:00Z", autoRenewingPlan: { autoRenewEnabled: false } },
  ],
};

test("Play 답 읽기 — 상태 · 가장 늦은 만료 · 자동 갱신 · 계정 id · 확인 전", () => {
  assert.deepEqual(mapSubscription(sub), {
    state: "ACTIVE",
    expiresAt: "2027-01-01T00:00:00.123Z",
    autoRenew: true,
    accountId: UID,
    ackPending: true,
    products: ["lite_plus_monthly", "lite_plus_monthly"],
    linkedToken: null,
  });
});

test("해지 · 만료 · 빈 답", () => {
  const m = mapSubscription({
    subscriptionState: "SUBSCRIPTION_STATE_CANCELED",
    acknowledgementState: "ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED",
    linkedPurchaseToken: "old-token-abcdef",
    lineItems: [{ productId: "lite_plus_monthly", expiryTime: "2026-12-20T00:00:00Z", autoRenewingPlan: { autoRenewEnabled: false } }],
  });
  assert.equal(m.state, "CANCELED");
  assert.equal(m.autoRenew, false);
  assert.equal(m.ackPending, false);
  assert.equal(m.accountId, null);
  assert.equal(m.linkedToken, "old-token-abcdef");
  const empty = mapSubscription(null);
  assert.equal(empty.state, "UNSPECIFIED");
  assert.equal(empty.expiresAt, null);
  assert.deepEqual(empty.products, []);
});

test("살아 있음 — 서버와 같은 상태 · 만료 전만", () => {
  const now = Date.parse("2026-12-10T00:00:00Z");
  assert.equal(isActive(mapSubscription(sub), now), true);
  for (const s of ["IN_GRACE_PERIOD", "CANCELED"]) {
    assert.equal(isActive({ state: s, expiresAt: "2026-12-11T00:00:00Z" }, now), true, s);
  }
  for (const s of ["ON_HOLD", "PAUSED", "EXPIRED", "PENDING", "UNSPECIFIED"]) {
    assert.equal(isActive({ state: s, expiresAt: "2026-12-11T00:00:00Z" }, now), false, s);
  }
  assert.equal(isActive({ state: "ACTIVE", expiresAt: "2026-12-09T00:00:00Z" }, now), false);
  assert.equal(isActive({ state: "ACTIVE", expiresAt: null }, now), false);
});

test("구매 확인 — 상품 · 계정 id", () => {
  const m = mapSubscription(sub);
  assert.equal(purchaseProblem(m, "lite_plus_monthly", UID), null);
  assert.equal(purchaseProblem(m, "lite_plus_monthly", UID.toUpperCase()), null);
  assert.equal(purchaseProblem(m, "lite_plus_monthly", "e1440000-0000-0000-0000-000000000009"), "account");
  assert.equal(purchaseProblem(m, "other_product", UID), "product");
  assert.equal(purchaseProblem({ ...m, products: ["something_else"] }, "lite_plus_monthly", UID), "product");
  assert.equal(purchaseProblem({ ...m, accountId: null }, "lite_plus_monthly", UID), null, "계정 id 가 없으면 받는다");
});

test("토큰 모양", () => {
  assert.equal(validToken("abcdefghij.klmno_pq-rs"), true);
  assert.equal(validToken("short"), false);
  assert.equal(validToken("abcdefghij/../x"), false);
  assert.equal(validToken(null), false);
});

const push = (obj) => ({ message: { data: Buffer.from(JSON.stringify(obj)).toString("base64"), messageId: "1" }, subscription: "projects/x/subscriptions/y" });

test("실시간 알림 풀기", () => {
  const n = decodeRtdn(push({
    version: "1.0",
    packageName: "com.example.app",
    eventTimeMillis: "1765180800000",
    subscriptionNotification: { version: "1.0", notificationType: 2, purchaseToken: "token-abcdefghij", subscriptionId: "lite_plus_monthly" },
  }));
  assert.deepEqual(n, { kind: "sub", token: "token-abcdefghij", type: 2, productId: "lite_plus_monthly", packageName: "com.example.app" });
  assert.deepEqual(decodeRtdn(push({ version: "1.0", packageName: "p", testNotification: { version: "1.0" } })), { kind: "test" });
  assert.deepEqual(decodeRtdn(push({ version: "1.0", packageName: "p", oneTimeProductNotification: {} })), { kind: "other" });
  assert.equal(decodeRtdn({ message: { data: "!!!" } }), null);
  assert.equal(decodeRtdn({}), null);
  assert.equal(decodeRtdn(push({ subscriptionNotification: { purchaseToken: "../x" } })), null);
});

test("비밀 맞대기", () => {
  assert.equal(sameSecret("abc123", "abc123"), true);
  assert.equal(sameSecret("abc123", "abc124"), false);
  assert.equal(sameSecret("abc", "abc123"), false);
  assert.equal(sameSecret("", ""), false, "비밀이 비어 있으면 늘 거절");
});

test("서비스 계정 JWT — pkcs8 로 서명, 공개 키로 맞는다", async () => {
  const { privateKey, publicKey } = generateKeyPairSync("rsa", { modulusLength: 2048 });
  const pem = privateKey.export({ type: "pkcs8", format: "pem" });
  const sa = parseServiceAccount(JSON.stringify({ type: "service_account", client_email: "x@y.iam.gserviceaccount.com", private_key: pem }));
  assert.ok(sa);
  const jwt = await serviceAccountJwt(sa, "https://www.googleapis.com/auth/androidpublisher", 1765180800);
  const [h, c, s] = jwt.split(".");
  const dec = (p) => JSON.parse(Buffer.from(p, "base64url").toString());
  assert.deepEqual(dec(h), { alg: "RS256", typ: "JWT" });
  assert.deepEqual(dec(c), {
    iss: "x@y.iam.gserviceaccount.com",
    scope: "https://www.googleapis.com/auth/androidpublisher",
    aud: "https://oauth2.googleapis.com/token",
    iat: 1765180800,
    exp: 1765184400,
  });
  assert.equal(verify("sha256", Buffer.from(`${h}.${c}`), publicKey, Buffer.from(s, "base64url")), true);
  assert.equal(parseServiceAccount("not json"), null);
  assert.equal(parseServiceAccount({ client_email: "x" }), null);
});
