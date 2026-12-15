#!/usr/bin/env python3
"""asc_signing.py · asc_upload_check.py 를 가짜 App Store Connect 서버로 끝까지 돌려 본다(애플 키 없이).

가짜 서버는 실제 API 에서 확인한 규칙을 지킨다: 토큰 서명(ES256) · 기능 이름 목록(CapabilityType) ·
관계 목록에 limit 을 붙이면 400. 실패한 적 있는 곳(잘못된 기능 이름 · limit)이 다시 생기면 여기서 걸린다.

usage: python test_asc.py      (pyjwt · cryptography 가 있는 파이썬으로 — ios/scripts 에서나 어디서나)
"""
import base64
import datetime
import json
import os
import plistlib
import subprocess
import sys
import tempfile
import threading
import unittest
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import jwt
from cryptography import x509
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import ec, rsa
from cryptography.hazmat.primitives.serialization import pkcs12
from cryptography.x509.oid import NameOID

HERE = Path(__file__).resolve().parent
APP = "com.stepup.ios"
EXT = APP + ".liveactivity"
UTC = datetime.timezone.utc
# 애플 문서의 CapabilityType(2026-12 확인) — Apple 로 로그인은 APPLE_ID_AUTH 다
CAPABILITY_TYPES = {
    "ICLOUD", "IN_APP_PURCHASE", "GAME_CENTER", "PUSH_NOTIFICATIONS", "WALLET", "INTER_APP_AUDIO", "MAPS",
    "ASSOCIATED_DOMAINS", "PERSONAL_VPN", "APP_GROUPS", "HEALTHKIT", "HOMEKIT", "WIRELESS_ACCESSORY_CONFIGURATION",
    "APPLE_PAY", "DATA_PROTECTION", "SIRIKIT", "NETWORK_EXTENSIONS", "MULTIPATH", "HOT_SPOT", "NFC_TAG_READING",
    "CLASSKIT", "AUTOFILL_CREDENTIAL_PROVIDER", "ACCESS_WIFI_INFORMATION", "NETWORK_CUSTOM_PROTOCOL",
    "COREMEDIA_HLS_LOW_LATENCY", "SYSTEM_EXTENSION_INSTALL", "USER_MANAGEMENT", "APPLE_ID_AUTH"}
ENTITLEMENT_OF = {
    "APPLE_ID_AUTH": ("com.apple.developer.applesignin", ["Default"]),
    "PUSH_NOTIFICATIONS": ("aps-environment", "production"),
    "ASSOCIATED_DOMAINS": ("com.apple.developer.associated-domains", "*"),
}


def cert_der(public_key, start):
    ca = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "Apple Distribution: Fake (TEAM000000)")])
    return (x509.CertificateBuilder().subject_name(name).issuer_name(name).public_key(public_key)
            .serial_number(x509.random_serial_number())
            .not_valid_before(start).not_valid_after(start + datetime.timedelta(days=365))
            .sign(ca, hashes.SHA256())).public_bytes(serialization.Encoding.DER)


class World:
    """가짜 애플 계정의 상태."""

    def __init__(self, public_pem):
        self.public_pem = public_pem
        other = rsa.generate_private_key(public_exponent=65537, key_size=2048).public_key()
        in_window = datetime.datetime(2026, 12, 7, 7, 0, tzinfo=UTC)
        long_ago = datetime.datetime(2026, 3, 1, tzinfo=UTC)
        # 인증서: 남의 것(오래됨) · 앞선 CI 것 · 실패한 실행이 남긴 것 · 같은 시각이지만 남의 프로필이 쓰는 것
        self.certs = {
            "C_OTHER": ("DISTRIBUTION", cert_der(other, long_ago)),
            "C_OLDCI": ("DISTRIBUTION", cert_der(other, long_ago)),
            "C_ORPHAN": ("DISTRIBUTION", cert_der(other, in_window)),
            "C_BUSY": ("DISTRIBUTION", cert_der(other, in_window)),
            "C_DEV": ("DEVELOPMENT", cert_der(other, in_window)),
        }
        self.profiles = {  # id → (이름, 인증서들)
            "P_OTHER": ("Someone else App Store", ["C_OTHER", "C_BUSY"]),
            "P_OLDCI1": ("StepUp CI app run1", ["C_OLDCI"]),
            "P_OLDCI2": ("StepUp CI widget run1", ["C_OLDCI"]),
        }
        self.bundles = {"B_APP": APP, "B_LONG": APP + "x"}
        self.caps = {"B_APP": {"PUSH_NOTIFICATIONS"}}
        self.refuse_caps = False
        self.cap_lag, self.fresh_caps = 0, set()  # 막 켠 기능이 이만큼의 프로필에는 아직 안 담긴다
        self.cert_limit = False
        self.posted_caps, self.deleted, self.seq = [], [], 0
        self.app_id = "A1"
        self.other_apps = []  # 같은 팀의 다른 앱 기록({bundleId, name})
        self.uploads, self.builds = [], []
        self.lock = threading.Lock()

    def next_id(self, prefix):
        self.seq += 1
        return f"{prefix}{self.seq}"


def handler_for(world: World):
    class H(BaseHTTPRequestHandler):
        def log_message(self, *a):
            pass

        def send(self, code, obj=None):
            body = json.dumps(obj).encode() if obj is not None else b""
            self.send_response(code)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def fail(self, code, title, detail):
            self.send(code, {"errors": [{"status": str(code), "title": title, "detail": detail}]})

        def authed(self):
            tok = self.headers.get("Authorization", "").removeprefix("Bearer ")
            try:
                head = jwt.get_unverified_header(tok)
                claims = jwt.decode(tok, world.public_pem, algorithms=["ES256"], audience="appstoreconnect-v1")
                assert head["kid"] == "KEYID12345" and claims["iss"] == "issuer-1" and claims["exp"] - claims["iat"] <= 1200
                return True
            except Exception as e:
                self.fail(401, "NOT_AUTHORIZED", str(e))
                return False

        def route(self, method):
            if not self.authed():
                return
            u = urllib.parse.urlsplit(self.path)
            q = urllib.parse.parse_qs(u.query)
            parts = [p for p in u.path.split("/") if p][1:]  # v1 뗌
            body = None
            if method == "POST":
                body = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))))["data"]
            with world.lock:
                self.dispatch(method, parts, q, body)

        def dispatch(self, method, parts, q, body):
            w = world
            if method == "GET" and parts == ["profiles"]:
                return self.send(200, {"data": [{"id": i, "attributes": {"name": n}} for i, (n, _) in w.profiles.items()], "links": {}})
            if method == "GET" and len(parts) == 3 and parts[0] == "profiles" and parts[2] == "certificates":
                if "limit" in q:
                    return self.fail(400, "PARAMETER_ERROR.ILLEGAL", "The parameter 'limit' can not be used with this request")
                if parts[1] not in w.profiles:
                    return self.fail(404, "NOT_FOUND", "no profile")
                return self.send(200, {"data": [{"id": c} for c in w.profiles[parts[1]][1]], "links": {}})
            if method == "DELETE" and len(parts) == 2 and parts[0] in ("profiles", "certificates"):
                store = w.profiles if parts[0] == "profiles" else w.certs
                if parts[1] not in store:
                    return self.fail(404, "NOT_FOUND", "gone")
                del store[parts[1]]
                w.deleted.append(parts[1])
                return self.send(204)
            if method == "GET" and parts == ["certificates"]:
                kind = q.get("filter[certificateType]", [None])[0]
                rows = [{"id": i, "attributes": {"certificateType": t, "certificateContent": base64.b64encode(d).decode()}}
                        for i, (t, d) in w.certs.items() if kind in (None, t)]
                return self.send(200, {"data": rows, "links": {}})
            if method == "POST" and parts == ["certificates"]:
                if w.cert_limit:
                    return self.fail(409, "ENTITY_ERROR", "You already have a current Distribution certificate or a pending certificate request.")
                a = body["attributes"]
                assert body["type"] == "certificates" and a["certificateType"] == "DISTRIBUTION"
                csr = x509.load_pem_x509_csr(a["csrContent"].encode())
                assert csr.is_signature_valid
                cid = w.next_id("C_NEW")
                der = cert_der(csr.public_key(), datetime.datetime.now(UTC) - datetime.timedelta(minutes=10))
                w.certs[cid] = ("DISTRIBUTION", der)
                return self.send(201, {"data": {"id": cid, "attributes": {"certificateContent": base64.b64encode(der).decode()}}})
            if method == "GET" and parts == ["bundleIds"]:
                want = q.get("filter[identifier]", [""])[0]
                rows = [{"id": i, "attributes": {"identifier": n}} for i, n in w.bundles.items() if want in n]
                return self.send(200, {"data": rows, "links": {}})
            if method == "POST" and parts == ["bundleIds"]:
                a = body["attributes"]
                assert body["type"] == "bundleIds" and a["platform"] == "IOS" and a["name"]
                bid = w.next_id("B_NEW")
                w.bundles[bid] = a["identifier"]
                return self.send(201, {"data": {"id": bid, "attributes": a}})
            if method == "GET" and len(parts) == 3 and parts[0] == "bundleIds" and parts[2] == "bundleIdCapabilities":
                if "limit" in q:
                    return self.fail(400, "PARAMETER_ERROR.ILLEGAL", "The parameter 'limit' can not be used with this request")
                return self.send(200, {"data": [{"id": c, "attributes": {"capabilityType": c}} for c in sorted(w.caps.get(parts[1], set()))], "links": {}})
            if method == "POST" and parts == ["bundleIdCapabilities"]:
                kind = body["attributes"]["capabilityType"]
                bid = body["relationships"]["bundleId"]["data"]["id"]
                w.posted_caps.append(kind)
                if w.refuse_caps:
                    return self.fail(403, "FORBIDDEN_ERROR", "no")
                if kind not in CAPABILITY_TYPES:
                    return self.fail(409, "ENTITY_ERROR.ATTRIBUTE.INVALID", f"'{kind}' is not a valid value for the attribute 'capabilityType'")
                if kind in w.caps.setdefault(bid, set()):
                    return self.fail(409, "ENTITY_ERROR", "already enabled")
                w.caps[bid].add(kind)
                w.fresh_caps.add(kind)
                return self.send(201, {"data": {"id": kind}})
            if method == "POST" and parts == ["profiles"]:
                a, rel = body["attributes"], body["relationships"]
                assert body["type"] == "profiles" and a["profileType"] == "IOS_APP_STORE"
                bid = rel["bundleId"]["data"]["id"]
                certs = [c["id"] for c in rel["certificates"]["data"]]
                assert bid in w.bundles and all(c in w.certs for c in certs)
                pid = w.next_id("P_NEW")
                w.profiles[pid] = (a["name"], certs)
                uuid = f"0000-{pid}"
                ent = {"application-identifier": "TEAM000000." + w.bundles[bid], "get-task-allow": False}
                lagging = w.fresh_caps if w.cap_lag > 0 and bid == "B_APP" else set()
                if lagging:
                    w.cap_lag -= 1
                for cap in w.caps.get(bid, set()) - lagging:
                    key, value = ENTITLEMENT_OF[cap]
                    ent[key] = value
                inner = plistlib.dumps({"UUID": uuid, "Name": a["name"], "Entitlements": ent})
                content = b"\x30\x82\x30\x39" + os.urandom(40) + inner + os.urandom(64)
                return self.send(201, {"data": {"id": pid, "attributes": {
                    "name": a["name"], "uuid": uuid, "profileState": "ACTIVE", "profileContent": base64.b64encode(content).decode()}}})
            if method == "GET" and parts == ["apps"]:
                want = q.get("filter[bundleId]", [""])[0]
                rows = [{"id": w.app_id, "attributes": {"bundleId": APP, "name": "StepUp"}}] if w.app_id and want in APP else []
                rows += [{"id": f"X{n}", "attributes": a} for n, a in enumerate(w.other_apps) if want in a["bundleId"]]
                return self.send(200, {"data": rows, "links": {}})
            if method == "GET" and len(parts) == 3 and parts[0] == "apps" and parts[2] == "buildUploads":
                rows = [{"id": str(n), "attributes": u} for n, u in enumerate(w.uploads)
                        if u["cfBundleVersion"] == q["filter[cfBundleVersion]"][0]
                        and u["cfBundleShortVersionString"] == q["filter[cfBundleShortVersionString]"][0]]
                return self.send(200, {"data": rows, "links": {}})
            if method == "GET" and parts == ["builds"]:
                assert q["filter[app]"][0] == w.app_id
                states = q["filter[processingState]"][0].split(",")
                number = q.get("filter[version]", [None])[0]  # 올리기 전 확인은 번호로 거르지 않는다
                rows = [{"id": str(n), "attributes": b} for n, b in enumerate(w.builds)
                        if number in (None, b["version"]) and b["marketing"] == q["filter[preReleaseVersion.version]"][0]
                        and b["processingState"] in states]
                return self.send(200, {"data": rows, "links": {}})
            self.fail(404, "NOT_FOUND", f"{method} {'/'.join(parts)}")

        def do_GET(self):
            self.route("GET")

        def do_POST(self):
            self.route("POST")

        def do_DELETE(self):
            self.route("DELETE")

    return H


class AscTest(unittest.TestCase):
    def setUp(self):
        self.tmp = Path(tempfile.mkdtemp())
        key = ec.generate_private_key(ec.SECP256R1())
        (self.tmp / "AuthKey.p8").write_bytes(key.private_bytes(
            serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8, serialization.NoEncryption()))
        pub = key.public_key().public_bytes(serialization.Encoding.PEM, serialization.PublicFormat.SubjectPublicKeyInfo)
        self.world = World(pub)
        self.server = ThreadingHTTPServer(("127.0.0.1", 0), handler_for(self.world))
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.env = dict(os.environ, ASC_API_BASE=f"http://127.0.0.1:{self.server.server_address[1]}/v1",
                        ASC_KEY_ID="KEYID12345", ASC_ISSUER_ID="issuer-1", ASC_KEY_PATH=str(self.tmp / "AuthKey.p8"),
                        NO_PROXY="127.0.0.1", no_proxy="127.0.0.1")
        for k in ("HTTP_PROXY", "HTTPS_PROXY", "http_proxy", "https_proxy", "ALL_PROXY", "all_proxy"):
            self.env.pop(k, None)

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()

    def run_script(self, name, *args):
        return subprocess.run([sys.executable, str(HERE / name), *args], env=self.env, capture_output=True, text=True, timeout=120)

    def test_signing_end_to_end(self):
        out = self.tmp / "sign"
        r = self.run_script("asc_signing.py", str(out), APP, "run77")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        w = self.world
        # 앞선 CI 프로필 · 그 인증서 · 실패한 실행이 남긴 인증서만 지운다 — 남의 것은 그대로
        self.assertEqual(set(w.deleted), {"P_OLDCI1", "P_OLDCI2", "C_OLDCI", "C_ORPHAN"})
        for kept in ("C_OTHER", "C_BUSY", "C_DEV"):
            self.assertIn(kept, w.certs)
        self.assertIn("P_OTHER", w.profiles)
        # 빠진 기능만 켠다 — 애플이 받는 이름으로
        self.assertEqual(sorted(w.posted_caps), ["APPLE_ID_AUTH", "ASSOCIATED_DOMAINS"])
        self.assertIn(EXT, w.bundles.values())
        names = json.loads((out / "signing.json").read_text())
        self.assertEqual(names, {APP: "StepUp CI app run77", EXT: "StepUp CI widget run77"})
        files = sorted(p.name for p in out.glob("*.mobileprovision"))
        self.assertEqual(len(files), 2)
        self.assertTrue(all(f.startswith("0000-P_NEW") for f in files), files)
        # .p12: 암호로 열리고 키와 인증서가 짝이다
        key, cert, _ = pkcs12.load_key_and_certificates((out / "cert.p12").read_bytes(), (out / "p12.pass").read_text().encode())
        self.assertEqual(key.public_key().public_numbers(), cert.public_key().public_numbers())
        self.assertNotIn((out / "p12.pass").read_text(), r.stdout + r.stderr)
        # 새 프로필 둘은 새 인증서 하나를 쓴다
        new = [c for n, c in w.profiles.values() if n.endswith("run77")]
        self.assertEqual(len(new), 2)
        self.assertEqual(new[0], new[1])

    def test_second_run_cleans_first(self):
        self.assertEqual(self.run_script("asc_signing.py", str(self.tmp / "a"), APP, "run1x").returncode, 0)
        first_cert = [c for n, c in self.world.profiles.values() if n.endswith("run1x")][0][0]
        r = self.run_script("asc_signing.py", str(self.tmp / "b"), APP, "run2x")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertNotIn(first_cert, self.world.certs)
        self.assertEqual(sorted(n for n, _ in self.world.profiles.values() if n.startswith("StepUp CI")),
                         ["StepUp CI app run2x", "StepUp CI widget run2x"])
        self.assertEqual(len([c for c in self.world.certs if c.startswith("C_NEW")]), 1)

    def test_missing_capability_fails_clearly_and_cleans_up(self):
        self.world.refuse_caps = True
        r = self.run_script("asc_signing.py", str(self.tmp / "sign"), APP, "run88")
        self.assertEqual(r.returncode, 1)
        self.assertIn("com.apple.developer.applesignin", r.stdout)
        self.assertIn("::error::", r.stdout)
        self.assertFalse((self.tmp / "sign" / "signing.json").exists())
        self.assertFalse([c for c in self.world.certs if c.startswith("C_NEW")], "새 인증서가 남았다")
        self.assertFalse([n for n, _ in self.world.profiles.values() if n.endswith("run88")], "새 프로필이 남았다")

    def test_fresh_capability_arrives_late(self):
        # 막 켠 기능이 처음 두 프로필에는 아직 안 담긴다 — 덜 된 프로필을 지우고 다시 만들어 끝까지 간다
        self.world.cap_lag = 2
        self.env["ASC_RETRY_WAIT"] = "0"
        out = self.tmp / "sign"
        r = self.run_script("asc_signing.py", str(out), APP, "run78")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        names = json.loads((out / "signing.json").read_text())
        self.assertEqual(names, {APP: "StepUp CI app3 run78", EXT: "StepUp CI widget run78"})
        left = sorted(n for n, _ in self.world.profiles.values() if n.startswith("StepUp CI"))
        self.assertEqual(left, ["StepUp CI app3 run78", "StepUp CI widget run78"])  # 덜 된 둘은 지웠다
        self.assertEqual(len(list(out.glob("*.mobileprovision"))), 2)

    def test_capability_that_never_arrives_fails_clearly(self):
        self.world.cap_lag = 99
        self.env["ASC_RETRY_WAIT"] = "0"
        r = self.run_script("asc_signing.py", str(self.tmp / "sign"), APP, "run79")
        self.assertEqual(r.returncode, 1)
        self.assertIn("권한이 빠졌습니다", r.stdout)
        self.assertFalse([n for n, _ in self.world.profiles.values() if n.endswith(" run79")])  # 이번 것은 모두 거뒀다

    def test_certificate_limit_message(self):
        self.world.cert_limit = True
        r = self.run_script("asc_signing.py", str(self.tmp / "sign"), APP, "run99")
        self.assertEqual(r.returncode, 1)
        self.assertIn("개수 한도", r.stdout)

    def test_rehearse_needs_no_server(self):
        self.server.shutdown()
        out = self.tmp / "dry"
        r = self.run_script("asc_signing.py", "--rehearse", str(out), APP, "rehearsal")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        key, cert, _ = pkcs12.load_key_and_certificates((out / "cert.p12").read_bytes(), (out / "p12.pass").read_text().encode())
        self.assertIn("Apple Distribution", cert.subject.rfc4514_string())
        self.assertEqual(set(json.loads((out / "signing.json").read_text())), {APP, EXT})

    def test_manual_signing_rewrite(self):
        sys.path.insert(0, str(HERE))
        from ci_manual_signing import rewrite
        text = (HERE.parent / "project.yml").read_text()
        out = rewrite(text, {APP: "StepUp CI app t", EXT: "StepUp CI widget t"}, APP)
        self.assertEqual(out.count("CODE_SIGN_STYLE: Manual"), 2)
        self.assertNotIn("CODE_SIGN_STYLE: Automatic", out)
        app_at, ext_at = out.index('"StepUp CI app t"'), out.index('"StepUp CI widget t"')
        self.assertLess(out.index("  StepUp:\n"), app_at)
        self.assertLess(app_at, out.index("  StepUpLiveActivity:\n"))
        self.assertLess(out.index("  StepUpLiveActivity:\n"), ext_at)
        self.assertLess(ext_at, out.index("  StepUpTests:\n"))

    def check(self, wait="0"):
        return self.run_script("asc_upload_check.py", APP, "1.23.0", "32", wait)

    def test_upload_check_states(self):
        w = self.world
        self.assertEqual(self.check().returncode, 3)  # 아무것도 없다
        w.uploads.append({"cfBundleVersion": "32", "cfBundleShortVersionString": "1.23.0", "createdDate": "2026-12-07T08:00:00Z",
                          "state": {"state": "PROCESSING", "errors": []}})
        self.assertEqual(self.check().returncode, 0)  # 받았고 처리 중
        w.builds.append({"version": "32", "marketing": "1.23.0", "processingState": "PROCESSING", "uploadedDate": "2026-12-07T08:01:00Z"})
        self.assertEqual(self.check().returncode, 0)
        w.builds[0]["processingState"] = "VALID"
        r = self.check()
        self.assertEqual(r.returncode, 0)
        self.assertIn("TestFlight", r.stdout)
        w.builds[0]["processingState"] = "INVALID"
        self.assertEqual(self.check().returncode, 2)

    def test_upload_check_reports_apple_errors(self):
        self.world.uploads.append({"cfBundleVersion": "32", "cfBundleShortVersionString": "1.23.0", "createdDate": "2026-12-07T08:00:00Z",
                                   "state": {"state": "FAILED", "errors": [{"code": "90683", "description": "Missing purpose string"}]}})
        r = self.check()
        self.assertEqual(r.returncode, 2)
        self.assertIn("90683: Missing purpose string", r.stdout)

    def test_upload_check_awaiting_upload_is_not_received(self):
        # 올리는 도구가 자리만 잡고 실패한 경우 — "애플이 받았다"로 읽으면 안 된다
        self.world.uploads.append({"cfBundleVersion": "32", "cfBundleShortVersionString": "1.23.0", "createdDate": "2026-12-07T08:00:00Z",
                                   "state": {"state": "AWAITING_UPLOAD", "errors": []}})
        self.assertEqual(self.check().returncode, 3)

    def preflight(self, build="32"):
        return self.run_script("asc_upload_check.py", "--preflight", APP, "1.23.0", build)

    def test_preflight(self):
        w = self.world
        r = self.preflight()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)  # 앱 있음 · 올라간 빌드 없음
        self.assertIn("앱 기록 있음", r.stdout)
        w.builds.append({"version": "9", "marketing": "1.22.0", "processingState": "VALID", "uploadedDate": "2026-11-01T00:00:00Z"})
        self.assertEqual(self.preflight().returncode, 0)  # 다른 판의 빌드는 상관없다
        w.builds.append({"version": "32", "marketing": "1.23.0", "processingState": "INVALID", "uploadedDate": "2026-12-07T08:00:00Z"})
        r = self.preflight()
        self.assertEqual(r.returncode, 6)  # 같은 번호 — 애플이 버린 것이어도 번호는 쓰였다
        self.assertIn("32.1", r.stdout)
        self.assertEqual(self.preflight("32.1").returncode, 0)
        w.builds.append({"version": "32.1", "marketing": "1.23.0", "processingState": "VALID", "uploadedDate": "2026-12-07T09:00:00Z"})
        r = self.preflight("32.1")
        self.assertEqual(r.returncode, 6)
        self.assertIn("32.2", r.stdout)
        self.assertEqual(self.preflight("32.10").returncode, 0)  # 32.10 > 32.2(글자가 아니라 수로 견준다)
        self.assertEqual(self.preflight("33").returncode, 0)

    def test_preflight_no_app_record(self):
        self.world.app_id = None
        r = self.preflight()
        self.assertEqual(r.returncode, 5)
        self.assertIn("새로운 앱", r.stdout)
        self.assertIn("보이는 앱 0개", r.stdout)

    def test_preflight_app_record_under_another_bundle_id(self):
        # 앱 기록은 있는데 번들 ID 가 다르다 — 그 번들 ID 와 고칠 곳을 적는다. 다른 앱은 개수만(이름 · 번들 ID 를 적지 않는다)
        w = self.world
        w.app_id = None
        w.other_apps = [{"bundleId": "com.stepupcrew.stepup", "name": "StepUp — 러닝 크루"},
                        {"bundleId": "kr.example.secretapp", "name": "Secret Project"}]
        r = self.preflight()
        self.assertEqual(r.returncode, 5)
        self.assertIn("보이는 앱 2개", r.stdout)
        self.assertIn("com.stepupcrew.stepup", r.stdout)
        self.assertIn("앱 정보 › 번들 ID", r.stdout)
        self.assertNotIn("secretapp", r.stdout)
        self.assertNotIn("Secret", r.stdout)
        # 이름만 우리 것인 기록(번들 ID 에 낱말이 없다)도 찾는다
        w.other_apps = [{"bundleId": "kr.grabit.run", "name": "StepUp"}, {"bundleId": "kr.example.secretapp", "name": "Secret Project"}]
        r = self.preflight()
        self.assertEqual(r.returncode, 5)
        self.assertIn("kr.grabit.run", r.stdout)
        self.assertNotIn("secretapp", r.stdout)
        # 우리 것으로 보이는 기록이 없으면 개수만
        w.other_apps = [{"bundleId": "kr.example.secretapp", "name": "Secret Project"}]
        r = self.preflight()
        self.assertEqual(r.returncode, 5)
        self.assertIn("보이는 앱 1개", r.stdout)
        self.assertNotIn("secretapp", r.stdout)

    def test_preflight_does_not_block_when_api_fails(self):
        self.env["ASC_KEY_ID"] = "WRONGKEY00"  # 가짜 서버가 401 로 거절한다
        r = self.preflight()
        self.assertEqual(r.returncode, 0)
        self.assertIn("::warning::", r.stdout)

    def test_upload_check_other_build_is_not_this_one(self):
        self.world.builds.append({"version": "31", "marketing": "1.23.0", "processingState": "VALID", "uploadedDate": "2026-12-01T00:00:00Z"})
        self.assertEqual(self.check().returncode, 3)


if __name__ == "__main__":
    unittest.main(verbosity=2)
