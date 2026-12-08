// admob-ssv 의 계산만 — 네트워크 · Deno 없이 node --test 로 검사한다(test/ssv.test.mjs).
//
// AdMob 보상형 광고 서버 확인(SSV) 콜백:
//   GET …/admob-ssv?ad_network=…&ad_unit=…&custom_data=…&key_id=…&reward_amount=…&reward_item=…
//                   &timestamp=…&transaction_id=…&user_id=…&signature=…&key_id=…
//   서명 · key_id 는 늘 마지막 두 칸이다. 서명한 글은 "&signature=" 앞까지의 쿼리 문자열 그대로(디코드하지 않는다).
//   서명은 ECDSA P-256 / SHA-256, DER 를 URL-safe base64 로. 공개 키는 verifier-keys.json 의 {keyId, base64(SPKI DER)}.
// WebCrypto 의 ECDSA 확인은 r || s(64바이트) 모양만 받으므로 DER 를 풀어 바꾼다.

export const KEYS_URL = "https://www.gstatic.com/admob/reward/verifier-keys.json";

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** URL-safe base64(패딩 없어도 된다) → 바이트 */
export function b64urlToBytes(s) {
  const std = String(s).replace(/-/g, "+").replace(/_/g, "/");
  const pad = std.length % 4 === 0 ? "" : "=".repeat(4 - (std.length % 4));
  const bin = atob(std + pad);
  return Uint8Array.from(bin, (c) => c.charCodeAt(0));
}

/**
 * 쿼리 문자열(앞의 ? 없이)을 서명한 글 · 서명 · key_id 로 나눈다. 모양이 틀리면 null.
 * 서명 뒤에는 key_id 만 와야 한다(그 뒤에 무엇을 덧붙여 서명 밖의 값을 끼우지 못하게).
 */
export function splitSignedQuery(raw) {
  const q = String(raw ?? "").replace(/^\?/, "").replace(/#.*$/, "");
  const at = q.lastIndexOf("&signature=");
  if (at <= 0) return null;
  const message = q.slice(0, at);
  const tail = new URLSearchParams(q.slice(at + 1));
  const names = [...tail.keys()];
  if (names.length !== 2 || names[0] !== "signature" || names[1] !== "key_id") return null;
  const signature = tail.get("signature") ?? "";
  const keyId = tail.get("key_id") ?? "";
  if (!signature || !/^\d{1,20}$/.test(keyId)) return null;
  return { message, signature, keyId };
}

/** DER ECDSA 서명(SEQUENCE { INTEGER r, INTEGER s }) → r || s(각 size 바이트). 모양이 틀리면 null */
export function derToRawSignature(der, size = 32) {
  const b = der instanceof Uint8Array ? der : new Uint8Array(der);
  let i = 0;
  const len = () => {
    if (i >= b.length) return -1;
    let n = b[i++];
    if (n < 0x80) return n;
    const k = n & 0x7f;
    if (k < 1 || k > 2) return -1;
    n = 0;
    for (let j = 0; j < k; j++) {
      if (i >= b.length) return -1;
      n = (n << 8) | b[i++];
    }
    return n;
  };
  if (b[i++] !== 0x30) return null;
  const seqLen = len();
  if (seqLen < 0 || i + seqLen !== b.length) return null;
  const out = new Uint8Array(size * 2);
  for (let part = 0; part < 2; part++) {
    if (b[i++] !== 0x02) return null;
    const n = len();
    if (n <= 0 || i + n > b.length) return null;
    let v = b.subarray(i, i + n);
    i += n;
    while (v.length > 1 && v[0] === 0) v = v.subarray(1);
    if (v.length > size) return null;
    out.set(v, part * size + (size - v.length));
  }
  return i === b.length ? out : null;
}

/** verifier-keys.json → Map(keyId 문자열 → SPKI DER base64) */
export function parseKeys(json) {
  const keys = new Map();
  for (const k of json?.keys ?? []) {
    if (k && k.keyId != null && typeof k.base64 === "string" && k.base64) keys.set(String(k.keyId), k.base64);
  }
  return keys;
}

/** SPKI DER base64 → WebCrypto 공개 키 */
export function importPublicKey(spkiB64) {
  const der = Uint8Array.from(atob(spkiB64.replace(/\s+/g, "")), (c) => c.charCodeAt(0));
  return crypto.subtle.importKey("spki", der, { name: "ECDSA", namedCurve: "P-256" }, false, ["verify"]);
}

/**
 * 서명을 확인한다. keyFor(keyId) 는 그 id 의 SPKI base64 를 주거나 null(엣지 함수는 모르면 키 목록을 한 번 새로 받는다).
 * → {ok:true, params} | {ok:false, reason: "shape" | "unknown_key" | "bad_signature"}
 */
export async function verifySsv(raw, keyFor) {
  const parts = splitSignedQuery(raw);
  if (!parts) return { ok: false, reason: "shape" };
  const spki = await keyFor(parts.keyId);
  if (!spki) return { ok: false, reason: "unknown_key" };
  let sig;
  try {
    sig = derToRawSignature(b64urlToBytes(parts.signature));
  } catch {
    sig = null;
  }
  if (!sig) return { ok: false, reason: "bad_signature" };
  let good = false;
  try {
    const key = await importPublicKey(spki);
    good = await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, key, sig, new TextEncoder().encode(parts.message));
  } catch {
    good = false;
  }
  if (!good) return { ok: false, reason: "bad_signature" };
  return { ok: true, params: new URLSearchParams(parts.message) };
}

/**
 * 확인된 칸에서 서버 함수(lite_ad_ssv)에 넘길 값. 앱은 user_id = 계정 id, custom_data = 광고 표 id 를 싣는다.
 * → {ok:true, user, ticket, tx, unit} | {ok:false, reason: "test" | "fields"}
 *   AdMob 콘솔의 "URL 확인"은 user_id · custom_data 없이 온다 → test(아무것도 하지 않는다)
 */
export function rewardFields(params) {
  const user = (params.get("user_id") ?? "").trim();
  const ticket = (params.get("custom_data") ?? "").trim();
  const tx = (params.get("transaction_id") ?? "").trim();
  const unit = (params.get("ad_unit") ?? "").trim();
  if (!user && !ticket) return { ok: false, reason: "test" };
  if (!UUID.test(user) || !UUID.test(ticket) || !tx || tx.length > 200) return { ok: false, reason: "fields" };
  return { ok: true, user: user.toLowerCase(), ticket: ticket.toLowerCase(), tx, unit: unit.slice(0, 200) || null };
}
