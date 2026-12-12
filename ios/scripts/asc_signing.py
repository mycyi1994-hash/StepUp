#!/usr/bin/env python3
"""App Store 배포 서명 재료를 App Store Connect API 로 만든다(CI 전용 — .github/workflows/ios-release.yml).

자동 서명은 개발 서명으로 아카이브해서 팀에 등록된 기기가 있어야 하고,
자동 서명에 배포 인증서를 섞으면 Xcode 가 거절한다. 그래서 이 실행 동안만 쓸
배포 인증서 · App Store 프로필을 API 로 만들고 수동 서명으로 아카이브한다.

  1. 앞선 실행이 만든 프로필("StepUp CI …")과 그 인증서를 지운다(배포 인증서 개수 한도에 걸리지 않게 —
     App Store · TestFlight 에 이미 올린 빌드는 영향 없다).
  2. 새 개인 키 · CSR → 배포 인증서 → .p12(macOS security 가 읽는 예전 암호 방식).
  3. 앱 · 위젯 확장의 번들 ID 를 찾거나 만들고, 앱의 기능(Apple 로 로그인 · 푸시 · 연결 도메인)을 켠다.
  4. 번들 ID 마다 App Store 프로필 — 앱 프로필이 앱 entitlements 를 다 담는지 여기서 본다(Xcode 오류보다 먼저 · 또렷하게).

usage: asc_signing.py OUT_DIR APP_BUNDLE_ID RUN_TAG
       asc_signing.py --rehearse OUT_DIR APP_BUNDLE_ID RUN_TAG   (애플에 묻지 않고 자체 서명 인증서로 — ios-release-check.yml)
env:   ASC_KEY_ID · ASC_ISSUER_ID · ASC_KEY_PATH(.p8 경로)
OUT_DIR 에 cert.p12 · p12.pass · <프로필 UUID>.mobileprovision · signing.json({번들 ID: 프로필 이름}) 을 둔다.
비밀(키 · 암호)은 출력하지 않는다.
"""
import base64
import datetime
import json
import os
import plistlib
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
from cryptography.x509.oid import ExtendedKeyUsageOID, NameOID

API = os.environ.get("ASC_API_BASE", "https://api.appstoreconnect.apple.com/v1")
PROFILE_PREFIX = "StepUp CI "
ENTITLEMENTS = Path(__file__).resolve().parent.parent / "StepUp" / "StepUp.entitlements"

# 앱 entitlements 의 키 → App ID 에 켤 기능(애플 API 의 CapabilityType) · 설정
CAPABILITY_OF = {
    "com.apple.developer.applesignin": (
        "APPLE_ID_AUTH", [{"key": "APPLE_ID_AUTH_APP_CONSENT", "options": [{"key": "PRIMARY_APP_CONSENT"}]}]),
    "aps-environment": ("PUSH_NOTIFICATIONS", []),
    "com.apple.developer.associated-domains": ("ASSOCIATED_DOMAINS", []),
}

# 2026-12-07 의 실패한 실행(#3)이 만들고 못 거둔 배포 인증서 하나 — 유효 시작 시각이 이 사이인 것만 한 번 거둔다
ORPHAN_WINDOW = (datetime.datetime(2026, 12, 7, 6, 40, tzinfo=datetime.timezone.utc),
                 datetime.datetime(2026, 12, 7, 7, 11, tzinfo=datetime.timezone.utc))


class AscError(Exception):
    def __init__(self, method, path, code, detail):
        super().__init__(f"App Store Connect {method} {path.split('?')[0]} → {code}: {detail}")
        self.code = code


def say(text: str):
    print(text, flush=True)


def token() -> str:
    key = Path(os.environ["ASC_KEY_PATH"]).read_text()
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900, "aud": "appstoreconnect-v1"},
        key, algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"},
    )


def call(method: str, path: str, body=None):
    url = path if path.startswith("http") else API + path
    data = json.dumps(body).encode() if body is not None else None
    last = None
    for attempt in range(3):
        req = urllib.request.Request(url, data=data, method=method, headers={
            "Authorization": "Bearer " + token(), "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=60) as r:
                raw = r.read()
                return json.loads(raw) if raw else {}
        except urllib.error.HTTPError as e:
            detail = e.read().decode(errors="replace")
            try:
                errs = json.loads(detail).get("errors", [])
                detail = " / ".join(f"{x.get('title')}: {x.get('detail')}" for x in errs) or detail
            except Exception:  # 애플의 오류 모양이 아니면 받은 글 그대로
                pass
            last = AscError(method, path, e.code, detail[:600])
            # 애플 쪽 잠깐의 오류(5xx · 429)는 읽기 요청만 다시 — 만들기 요청을 다시 보내면 둘이 생길 수 있다
            if method == "GET" and (e.code >= 500 or e.code == 429) and attempt < 2:
                time.sleep(5 * (attempt + 1))
                continue
            raise last
        except (urllib.error.URLError, TimeoutError, ConnectionError) as e:
            last = AscError(method, path, "연결", str(e))
            if method == "GET" and attempt < 2:
                time.sleep(5 * (attempt + 1))
                continue
            raise last
    raise last


def all_pages(path: str):
    out, url = [], path
    while url:
        r = call("GET", url)
        out += r.get("data", [])
        url = r.get("links", {}).get("next")
    return out


def delete_quietly(path: str, what: str) -> bool:
    try:
        call("DELETE", path)
        return True
    except AscError as e:
        if e.code != 404:
            say(f"::warning::{what} 지우지 못함 — {e}")
        return False


def cleanup_previous():
    """앞선 실행의 "StepUp CI" 프로필과 그 인증서를 지운다. 못 지워도 멈추지 않는다."""
    try:
        profiles = all_pages("/profiles?limit=200&fields[profiles]=name")
    except AscError as e:
        say(f"::warning::앞선 프로필 목록을 읽지 못함 — {e}")
        return
    old_certs, used_elsewhere, mine = set(), set(), []
    for p in profiles:
        if p["attributes"]["name"].startswith(PROFILE_PREFIX):
            mine.append(p["id"])
    for pid in mine:
        try:
            for c in all_pages(f"/profiles/{pid}/certificates"):
                old_certs.add(c["id"])
        except AscError as e:
            say(f"::warning::앞선 프로필의 인증서를 읽지 못함 — {e}")
        delete_quietly(f"/profiles/{pid}", "앞선 프로필")
    gone = sum(delete_quietly(f"/certificates/{cid}", "앞선 인증서") for cid in old_certs)
    say(f"앞선 CI 프로필 {len(mine)}개 · 인증서 {gone}개 거둠")
    cleanup_orphan(profiles, set(mine), used_elsewhere)


def cleanup_orphan(profiles, mine, used):
    """실패한 실행 #3 이 남긴 배포 인증서 하나(개인 키는 이미 없다)를 거둔다 — 다른 인증서는 건드리지 않는다.

    조건 셋 모두: 종류 DISTRIBUTION · 유효 시작이 그 실행 시각 · 어떤 프로필도 쓰지 않음.
    """
    try:
        certs = all_pages("/certificates?filter[certificateType]=DISTRIBUTION&limit=200")
        suspects = []
        for c in certs:
            a = c.get("attributes", {})
            if a.get("certificateType") != "DISTRIBUTION" or not a.get("certificateContent"):
                continue
            start = x509.load_der_x509_certificate(base64.b64decode(a["certificateContent"])).not_valid_before_utc
            if ORPHAN_WINDOW[0] <= start <= ORPHAN_WINDOW[1]:
                suspects.append(c["id"])
        if not suspects:
            return
        for p in profiles:
            if p["id"] in mine:
                continue
            for c in all_pages(f"/profiles/{p['id']}/certificates"):
                used.add(c["id"])
        for cid in suspects:
            if cid not in used and delete_quietly(f"/certificates/{cid}", "남은 인증서"):
                say("실패한 실행이 남긴 배포 인증서 1개 거둠")
    except Exception as e:  # 정리는 덤이다 — 어떤 오류도 본 일을 막지 않는다
        say(f"::warning::남은 인증서 정리를 건너뜀 — {e}")


def write_p12(out: Path, key, cert):
    """macOS `security import` 가 읽는 방식(3DES · SHA1)으로 .p12 를 쓴다."""
    password = secrets.token_hex(16)
    enc = (serialization.PrivateFormat.PKCS12.encryption_builder()
           .kdf_rounds(50000)
           .key_cert_algorithm(pkcs12.PBES.PBESv1SHA1And3KeyTripleDESCBC)
           .hmac_hash(hashes.SHA1())
           .build(password.encode()))
    (out / "cert.p12").write_bytes(pkcs12.serialize_key_and_certificates(b"StepUp CI", key, cert, None, enc))
    (out / "p12.pass").write_text(password)


def make_certificate(out: Path) -> str:
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    csr = (x509.CertificateSigningRequestBuilder()
           .subject_name(x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "StepUp CI")]))
           .sign(key, hashes.SHA256()))
    try:
        r = call("POST", "/certificates", {"data": {"type": "certificates", "attributes": {
            "certificateType": "DISTRIBUTION",
            "csrContent": csr.public_bytes(serialization.Encoding.PEM).decode()}}})
    except AscError as e:
        if e.code == 409:
            say("::error::배포 인증서를 더 만들 수 없습니다(팀의 배포 인증서 개수 한도). "
                "developer.apple.com › Certificates 에서 쓰지 않는 'Apple Distribution' · 'iOS Distribution' 인증서 하나를 "
                "지운(Revoke) 뒤 다시 실행하세요 — App Store 에 이미 올린 앱에는 영향이 없습니다.")
        raise
    cert = x509.load_der_x509_certificate(base64.b64decode(r["data"]["attributes"]["certificateContent"]))
    write_p12(out, key, cert)
    say("배포 인증서 만듦")
    return r["data"]["id"]


def bundle_id(identifier: str, name: str) -> str:
    q = urllib.parse.quote(identifier)
    for b in all_pages(f"/bundleIds?limit=200&filter[identifier]={q}&fields[bundleIds]=identifier"):
        if b["attributes"]["identifier"] == identifier:
            return b["id"]
    r = call("POST", "/bundleIds", {"data": {"type": "bundleIds", "attributes": {
        "identifier": identifier, "name": name, "platform": "IOS"}}})
    say(f"번들 ID 만듦: {identifier}")
    return r["data"]["id"]


def app_entitlement_keys():
    return list(plistlib.loads(ENTITLEMENTS.read_bytes()).keys())


def enable_capabilities(bid: str, keys) -> list:
    """앱 entitlements 가 바라는 기능을 App ID 에 켠다. 여기서 못 켜도 멈추지 않는다 — 프로필을 만든 뒤 실제로 담겼는지 본다.

    이번에 새로 켠 기능들을 돌려준다(막 켠 기능은 프로필에 조금 늦게 담길 수 있다 — make_profile 이 다시 만든다).
    """
    turned_on = []
    try:
        have = {c["attributes"]["capabilityType"] for c in all_pages(f"/bundleIds/{bid}/bundleIdCapabilities")}
    except AscError as e:
        say(f"::warning::켜진 기능 목록을 읽지 못함 — {e}")
        have = set()
    for key in keys:
        if key not in CAPABILITY_OF:
            say(f"::warning::모르는 entitlements 키: {key} — scripts/asc_signing.py 의 CAPABILITY_OF 에 더한다")
            continue
        kind, settings = CAPABILITY_OF[key]
        if kind in have:
            continue
        for attempt in ([settings, []] if settings else [[]]):
            try:
                call("POST", "/bundleIdCapabilities", {"data": {
                    "type": "bundleIdCapabilities",
                    "attributes": {"capabilityType": kind, "settings": attempt},
                    "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": bid}}}}})
                say(f"기능 켬: {kind}")
                turned_on.append(kind)
                break
            except AscError as e:
                if e.code == 409:  # 이미 켜져 있다
                    break
                say(f"::warning::기능 {kind} 을 켜지 못함 — {e}")
    return turned_on


def profile_plist(content: bytes) -> dict:
    """.mobileprovision(서명된 묶음) 안의 plist."""
    start, end = content.find(b"<?xml"), content.rfind(b"</plist>")
    if start < 0 or end < 0:
        raise ValueError("프로필 안에서 plist 를 찾지 못함")
    return plistlib.loads(content[start:end + len(b"</plist>")])


def missing_entitlements(profile: dict, keys):
    have = profile.get("Entitlements", {})
    missing = [k for k in keys if k not in have]
    if "aps-environment" in keys and have.get("aps-environment") not in (None, "production"):
        missing.append("aps-environment(production)")
    return missing


def make_profile(out: Path, label: str, bid: str, cert_id: str, tag: str, need_keys=(), retries: int = 0) -> str:
    """App Store 프로필을 만들어 OUT 에 둔다. 권한이 빠졌으면 retries 번까지 잠깐 기다렸다 다시 만든다(막 켠 기능이 늦게 담길 때)."""
    wait = float(os.environ.get("ASC_RETRY_WAIT", "15"))
    for attempt in range(retries + 1):
        # 이름에는 글자 · 숫자 · 빈칸만(점 같은 기호를 피한다). 다시 만들 때는 이름을 달리한다(app → app2)
        name = f"{PROFILE_PREFIX}{label}{attempt + 1 if attempt else ''} {tag}"
        r = call("POST", "/profiles", {"data": {
            "type": "profiles",
            "attributes": {"name": name, "profileType": "IOS_APP_STORE"},
            "relationships": {
                "bundleId": {"data": {"type": "bundleIds", "id": bid}},
                "certificates": {"data": [{"type": "certificates", "id": cert_id}]}}}})
        attrs = r["data"]["attributes"]
        content = base64.b64decode(attrs["profileContent"])
        uuid = attrs.get("uuid")
        try:
            inner = profile_plist(content)
            uuid = inner.get("UUID") or uuid
            name = inner.get("Name") or name
            missing = missing_entitlements(inner, need_keys)
        except Exception as e:
            say(f"::warning::프로필 내용을 읽지 못함({e}) — 권한 확인을 건너뜀")
            missing = []
        if missing and attempt < retries:
            say(f"프로필에 아직 권한이 담기지 않음({', '.join(missing)}) — {wait:.0f}초 뒤 다시 만든다")
            delete_quietly(f"/profiles/{r['data']['id']}", "덜 된 프로필")
            time.sleep(wait)
            continue
        break
    if not uuid:
        raise RuntimeError("프로필 UUID 를 알 수 없음")
    (out / f"{uuid}.mobileprovision").write_bytes(content)
    say(f"프로필 만듦: {name}")
    if missing:
        kinds = ", ".join(CAPABILITY_OF.get(k.split("(")[0], (k, None))[0] for k in missing)
        raise RuntimeError(
            f"앱 프로필에 권한이 빠졌습니다: {', '.join(missing)}. developer.apple.com › Identifiers › 앱의 번들 ID 에서 "
            f"해당 기능({kinds})을 켠 뒤 다시 실행하세요.")
    return name


def rehearse(out: Path, app: str, tag: str):
    """애플에 묻지 않는 예행: 같은 .p12 만들기 길로 자체 서명 인증서를 쓴다(키체인 · 프로젝트 고치기 검사용)."""
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "Apple Distribution: StepUp Rehearsal (REHEARSAL0)")])
    now = datetime.datetime.now(datetime.timezone.utc)
    cert = (x509.CertificateBuilder().subject_name(name).issuer_name(name).public_key(key.public_key())
            .serial_number(x509.random_serial_number())
            .not_valid_before(now - datetime.timedelta(minutes=10)).not_valid_after(now + datetime.timedelta(days=2))
            .add_extension(x509.BasicConstraints(ca=False, path_length=None), critical=True)
            .add_extension(x509.KeyUsage(True, False, False, False, False, False, False, False, False), critical=True)
            .add_extension(x509.ExtendedKeyUsage([ExtendedKeyUsageOID.CODE_SIGNING]), critical=True)
            .sign(key, hashes.SHA256()))
    write_p12(out, key, cert)
    names = {app: f"{PROFILE_PREFIX}app {tag}", app + ".liveactivity": f"{PROFILE_PREFIX}widget {tag}"}
    (out / "signing.json").write_text(json.dumps(names, ensure_ascii=False))
    say("예행: 자체 서명 인증서 · 프로필 이름만 만듦(애플에 묻지 않음)")


def main():
    args = sys.argv[1:]
    dry = bool(args) and args[0] == "--rehearse"
    if dry:
        args = args[1:]
    out, app, tag = Path(args[0]), args[1], args[2]
    out.mkdir(parents=True, exist_ok=True)
    if dry:
        return rehearse(out, app, tag)
    keys = app_entitlement_keys()
    cleanup_previous()
    cert_id = make_certificate(out)
    try:
        app_bid = bundle_id(app, "StepUp")
        turned_on = enable_capabilities(app_bid, keys)
        ext = app + ".liveactivity"
        ext_bid = bundle_id(ext, "StepUp Live Activity")
        names = {
            app: make_profile(out, "app", app_bid, cert_id, tag, keys, retries=3 if turned_on else 0),
            ext: make_profile(out, "widget", ext_bid, cert_id, tag),
        }
    except BaseException as e:
        # 까닭을 먼저 남기고, 이번 인증서 · 프로필을 거둔다(다음 실행의 정리가 찾지 못하는 인증서가 남지 않게)
        say(f"::error::{e}")
        try:
            for p in all_pages("/profiles?limit=200&fields[profiles]=name"):
                if p["attributes"]["name"].startswith(PROFILE_PREFIX) and p["attributes"]["name"].endswith(" " + tag):
                    delete_quietly(f"/profiles/{p['id']}", "이번 프로필")
        except Exception:
            pass
        if delete_quietly(f"/certificates/{cert_id}", "이번 배포 인증서"):
            say("이번 배포 인증서 거둠")
        sys.exit(1)
    (out / "signing.json").write_text(json.dumps(names, ensure_ascii=False))


if __name__ == "__main__":
    try:
        main()
    except AscError as e:
        say(f"::error::{e}")
        sys.exit(1)
