// admob-ssv 계산 검사 — node --test supabase/functions/*/*.test.mjs
// 실제 AdMob 처럼: 만든 P-256 키로 쿼리 문자열을 서명하고(DER), URL-safe base64 로 붙여 보낸다.

import test from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync, sign } from "node:crypto";
import { b64urlToBytes, derToRawSignature, parseKeys, rewardFields, splitSignedQuery, verifySsv } from "./ssv.mjs";

const { privateKey, publicKey } = generateKeyPairSync("ec", { namedCurve: "P-256" });
const spki = publicKey.export({ type: "spki", format: "der" }).toString("base64");
const other = generateKeyPairSync("ec", { namedCurve: "P-256" });

const b64url = (buf) => Buffer.from(buf).toString("base64").replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const USER = "e1440000-0000-0000-0000-000000000001";
const TICKET = "6f1c2b9a-1d2e-4f3a-9b8c-7d6e5f4a3b2c";

function callback(fields, key = privateKey, keyId = "3335741209") {
  const message = new URLSearchParams(fields).toString();
  const der = sign("sha256", Buffer.from(message), key); // node 는 DER 로 서명한다
  return `${message}&signature=${b64url(der)}&key_id=${keyId}`;
}

const base = {
  ad_network: "5450213213286189855",
  ad_unit: "1234567890",
  custom_data: TICKET,
  reward_amount: "1",
  reward_item: "recover",
  timestamp: "1765180800000",
  transaction_id: "123456789abcdef",
  user_id: USER,
};
const keyFor = async (id) => (id === "3335741209" ? spki : null);

test("서명이 맞으면 칸을 읽는다", async () => {
  const r = await verifySsv(callback(base), keyFor);
  assert.equal(r.ok, true);
  const f = rewardFields(r.params);
  assert.deepEqual(f, { ok: true, user: USER, ticket: TICKET, tx: "123456789abcdef", unit: "1234567890" });
});

test("앞의 ? 가 붙어 와도 된다", async () => {
  assert.equal((await verifySsv("?" + callback(base), keyFor)).ok, true);
});

test("칸 하나만 바꿔도 서명이 틀린다", async () => {
  const raw = callback(base).replace(USER, "e1440000-0000-0000-0000-000000000002");
  assert.deepEqual(await verifySsv(raw, keyFor), { ok: false, reason: "bad_signature" });
});

test("다른 키로 서명한 것은 틀린다", async () => {
  assert.deepEqual(await verifySsv(callback(base, other.privateKey), keyFor), { ok: false, reason: "bad_signature" });
});

test("모르는 key_id", async () => {
  assert.deepEqual(await verifySsv(callback(base, privateKey, "42"), keyFor), { ok: false, reason: "unknown_key" });
});

test("서명 뒤에 칸을 덧붙이면 모양 틀림", async () => {
  assert.deepEqual(await verifySsv(callback(base) + "&user_id=x", keyFor), { ok: false, reason: "shape" });
  assert.deepEqual(await verifySsv("user_id=x&key_id=1", keyFor), { ok: false, reason: "shape" });
  assert.equal(splitSignedQuery(""), null);
  assert.equal(splitSignedQuery("signature=abc&key_id=1"), null);
});

test("서명이 base64 가 아니어도 죽지 않는다", async () => {
  const raw = `${new URLSearchParams(base)}&signature=%%%&key_id=3335741209`;
  assert.deepEqual(await verifySsv(raw, keyFor), { ok: false, reason: "bad_signature" });
});

test("DER → r || s — 앞의 0 · 짧은 정수", () => {
  // r = 0x00 0x80…(33바이트, 부호 때문에 0 붙음), s = 0x01(1바이트)
  const r = new Uint8Array(33);
  r[1] = 0x80;
  const der = Uint8Array.from([0x30, 2 + 33 + 2 + 1, 0x02, 33, ...r, 0x02, 1, 0x01]);
  const raw = derToRawSignature(der);
  assert.equal(raw.length, 64);
  assert.equal(raw[0], 0x80);
  assert.equal(raw[63], 0x01);
  assert.equal(raw[62], 0x00);
  assert.equal(derToRawSignature(Uint8Array.from([0x30, 0x03, 0x02, 0x01, 0x01])), null); // s 없음
  assert.equal(derToRawSignature(Uint8Array.from([0x31, 0x00])), null);
});

test("b64url — 패딩 없이", () => {
  assert.deepEqual([...b64urlToBytes("_-8")], [0xff, 0xef]);
});

test("키 목록 읽기", () => {
  const keys = parseKeys({ keys: [{ keyId: 3335741209, pem: "-----BEGIN PUBLIC KEY-----", base64: spki }, { keyId: 1 }] });
  assert.equal(keys.size, 1);
  assert.equal(keys.get("3335741209"), spki);
  assert.equal(parseKeys(null).size, 0);
});

test("AdMob 콘솔의 URL 확인(사람 · 표 없음)은 test", async () => {
  const { user_id, custom_data, ...rest } = base;
  const r = await verifySsv(callback(rest), keyFor);
  assert.equal(r.ok, true);
  assert.deepEqual(rewardFields(r.params), { ok: false, reason: "test" });
});

test("사람 · 표가 uuid 가 아니거나 거래 번호가 없으면 fields", async () => {
  for (const bad of [{ user_id: "abc" }, { custom_data: "x" }, { transaction_id: "" }]) {
    const r = await verifySsv(callback({ ...base, ...bad }), keyFor);
    assert.equal(r.ok, true);
    assert.deepEqual(rewardFields(r.params), { ok: false, reason: "fields" });
  }
});
