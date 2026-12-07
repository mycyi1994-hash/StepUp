#!/usr/bin/env python3
"""App Store 배포 서명 재료를 App Store Connect API 로 만든다(CI 전용 — .github/workflows/ios-release.yml).

자동 서명은 개발 서명으로 아카이브해서 팀에 등록된 기기가 있어야 하고,
자동 서명에 배포 인증서를 섞으면 Xcode 가 거절한다. 그래서 이 실행 동안만 쓸
배포 인증서 · App Store 프로필을 API 로 만들고 수동 서명으로 아카이브한다.

  1. 앞선 실행이 만든 프로필("StepUp CI …")과 그 인증서를 지운다(배포 인증서 개수 한도에 걸리지 않게 —
     App Store · TestFlight 에 이미 올린 빌드는 애플이 다시 서명하므로 영향 없다).
  2. 새 개인 키 · CSR → 배포 인증서 → .p12(macOS security 가 읽는 예전 암호 방식).
  3. 앱 · 위젯 확장의 번들 ID 를 찾거나 만들고, 앱의 기능(Apple 로 로그인 · 푸시 · 연결 도메인)을 켠다.
  4. 번들 ID 마다 App Store 프로필.

usage: asc_signing.py OUT_DIR APP_BUNDLE_ID RUN_TAG
env:   ASC_KEY_ID · ASC_ISSUER_ID · ASC_KEY_PATH(.p8 경로)
OUT_DIR 에 cert.p12 · p12.pass · <번들 ID>.mobileprovision · signing.json({번들 ID: 프로필 이름}) 을 둔다.
비밀(키 · 암호)은 출력하지 않는다.
"""
import base64
import json
import os
import secrets
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

import jwt
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.hazmat.primitives.serialization import pkcs12
from cryptography.x509.oid import NameOID

API = "https://api.appstoreconnect.apple.com/v1"
PROFILE_PREFIX = "StepUp CI "

# 앱 entitlements(ios/StepUp/StepUp.entitlements)에 맞는 기능
APP_CAPABILITIES = [
    ("SIGN_IN_WITH_APPLE", [{"key": "APPLE_ID_AUTH_APP_CONSENT", "options": [{"key": "PRIMARY_APP_CONSENT"}]}]),
    ("PUSH_NOTIFICATIONS", []),
    ("ASSOCIATED_DOMAINS", []),
]


def token() -> str:
    key = Path(os.environ["ASC_KEY_PATH"]).read_text()
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
        key, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"},
    )


def call(method: str, path: str, body=None, ok_conflict=False):
    url = path if path.startswith("http") else API + path
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method, headers={
        "Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            raw = r.read()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        detail = e.read().decode(errors="replace")
        if ok_conflict and e.code == 409:
            return None
        try:
            errs = json.loads(detail).get("errors", [])
            detail = " / ".join(f"{x.get('title')}: {x.get('detail')}" for x in errs) or detail
        except ValueError:
            pass
        sys.exit(f"::error::App Store Connect {method} {path.split('?')[0]} → {e.code}: {detail}")


def all_pages(path: str):
    out, url = [], path
    while url:
        r = call("GET", url)
        out += r.get("data", [])
        url = r.get("links", {}).get("next")
    return out


def cleanup_previous():
    profiles = all_pages("/profiles?limit=200&fields[profiles]=name")
    old_certs = set()
    for p in profiles:
        if not p["attributes"]["name"].startswith(PROFILE_PREFIX):
            continue
        for c in all_pages(f"/profiles/{p['id']}/certificates"):
            old_certs.add(c["id"])
        call("DELETE", f"/profiles/{p['id']}")
    for cid in old_certs:
        call("DELETE", f"/certificates/{cid}")
    print(f"앞선 CI 프로필 정리 · 인증서 {len(old_certs)}개 거둠")


def make_certificate(out: Path) -> str:
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    csr = (x509.CertificateSigningRequestBuilder()
           .subject_name(x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "StepUp CI")]))
           .sign(key, hashes.SHA256()))
    r = call("POST", "/certificates", {"data": {"type": "certificates", "attributes": {
        "certificateType": "DISTRIBUTION",
        "csrContent": csr.public_bytes(serialization.Encoding.PEM).decode()}}})
    cert = x509.load_der_x509_certificate(base64.b64decode(r["data"]["attributes"]["certificateContent"]))
    password = secrets.token_hex(16)
    enc = (serialization.PrivateFormat.PKCS12.encryption_builder()
           .kdf_rounds(50000)
           .key_cert_algorithm(pkcs12.PBES.PBESv1SHA1And3KeyTripleDESCBC)
           .hmac_hash(hashes.SHA1())
           .build(password.encode()))
    (out / "cert.p12").write_bytes(pkcs12.serialize_key_and_certificates(b"StepUp CI", key, cert, None, enc))
    (out / "p12.pass").write_text(password)
    print("배포 인증서 만듦")
    return r["data"]["id"]


def bundle_id(identifier: str, name: str) -> str:
    q = urllib.parse.quote(identifier)
    for b in all_pages(f"/bundleIds?limit=200&filter[identifier]={q}&fields[bundleIds]=identifier"):
        if b["attributes"]["identifier"] == identifier:
            return b["id"]
    r = call("POST", "/bundleIds", {"data": {"type": "bundleIds", "attributes": {
        "identifier": identifier, "name": name, "platform": "IOS"}}})
    print(f"번들 ID 만듦: {identifier}")
    return r["data"]["id"]


def enable_capabilities(bid: str):
    have = {c["attributes"]["capabilityType"] for c in all_pages(f"/bundleIds/{bid}/bundleIdCapabilities")}
    for kind, settings in APP_CAPABILITIES:
        if kind in have:
            continue
        call("POST", "/bundleIdCapabilities", {"data": {
            "type": "bundleIdCapabilities",
            "attributes": {"capabilityType": kind, "settings": settings},
            "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bid}}}}}, ok_conflict=True)
        print(f"기능 켬: {kind}")


def make_profile(out: Path, identifier: str, label: str, bid: str, cert_id: str, tag: str) -> str:
    # 이름에는 글자 · 숫자 · 빈칸만(점 같은 기호를 피한다)
    name = f"{PROFILE_PREFIX}{label} {tag}"
    r = call("POST", "/profiles", {"data": {
        "type": "profiles",
        "attributes": {"name": name, "profileType": "IOS_APP_STORE"},
        "relationships": {
            "bundleId": {"data": {"type": "bundleIds", "id": bid}},
            "certificates": {"data": [{"type": "certificates", "id": cert_id}]}}}})
    (out / f"{identifier}.mobileprovision").write_bytes(base64.b64decode(r["data"]["attributes"]["profileContent"]))
    print(f"프로필 만듦: {name}")
    return name


def main():
    out, app, tag = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
    out.mkdir(parents=True, exist_ok=True)
    cleanup_previous()
    cert_id = make_certificate(out)
    try:
        app_bid = bundle_id(app, "StepUp")
        enable_capabilities(app_bid)
        ext = app + ".liveactivity"
        ext_bid = bundle_id(ext, "StepUp Live Activity")
        names = {
            app: make_profile(out, app, "app", app_bid, cert_id, tag),
            ext: make_profile(out, ext, "widget", ext_bid, cert_id, tag),
        }
    except BaseException:
        # 프로필까지 못 만들었으면 이번 인증서를 거둔다(다음 실행의 정리가 찾지 못하는 인증서가 남지 않게)
        call("DELETE", f"/certificates/{cert_id}")
        print("이번 배포 인증서 거둠")
        raise
    (out / "signing.json").write_text(json.dumps(names, ensure_ascii=False))


if __name__ == "__main__":
    main()
