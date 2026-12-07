#!/usr/bin/env python3
"""올린 빌드가 App Store Connect 에 들어갔는지 본다(CI 전용 — .github/workflows/ios-release.yml 의 올리기 뒤).

올리는 도구가 "성공"이라 해도 애플이 받은 뒤 처리하다 버리는 일이 있다(빠진 권한 글 · 잘못된 아이콘 등 — 메일로만 온다).
그래서 애플 쪽 상태를 직접 읽는다: 올린 묶음(buildUploads)의 상태 · 오류와 빌드(builds)의 처리 상태.

usage: asc_upload_check.py APP_BUNDLE_ID VERSION BUILD WAIT_SECONDS
       asc_upload_check.py --preflight APP_BUNDLE_ID VERSION BUILD   (빌드하기 전에 — 20분 뒤에야 드러날 실패를 먼저 본다)
env:   ASC_KEY_ID · ASC_ISSUER_ID · ASC_KEY_PATH(.p8 경로)
끝 값: 0 = 애플이 받았다(처리 끝 또는 처리 중) · 2 = 애플이 버렸다(까닭을 적는다) · 3 = 기다려도 보이지 않는다 · 4 = 확인하지 못했다
--preflight 끝 값: 0 = 올려도 된다(또는 확인하지 못했다 — 막지 않는다) · 5 = App Store Connect 에 앱이 없다 · 6 = 이 빌드 번호를 쓸 수 없다
"""
import sys
import time
import urllib.parse

from asc_signing import AscError, all_pages, say

BAD = {"FAILED", "INVALID"}
# 올린 묶음이 이 상태일 때만 "애플이 받았다" — AWAITING_UPLOAD 는 자리만 잡고 파일이 아직(또는 끝내) 가지 않은 것
RECEIVED = {"PROCESSING", "COMPLETE"}


def app_id(bundle: str):
    q = urllib.parse.quote(bundle)
    for a in all_pages(f"/apps?filter[bundleId]={q}&fields[apps]=bundleId&limit=200"):
        if a["attributes"]["bundleId"] == bundle:
            return a["id"]
    return None


def latest_upload(app: str, version: str, build: str):
    """가장 최근에 올린 묶음의 (상태, 오류 글들). 이 API 를 못 쓰면 None."""
    q = (f"/apps/{app}/buildUploads?filter[cfBundleVersion]={urllib.parse.quote(build)}"
         f"&filter[cfBundleShortVersionString]={urllib.parse.quote(version)}"
         "&fields[buildUploads]=cfBundleShortVersionString,cfBundleVersion,state,createdDate,uploadedDate&limit=20")
    rows = [r.get("attributes", {}) for r in all_pages(q)]
    if not rows:
        return None
    rows.sort(key=lambda a: a.get("createdDate") or a.get("uploadedDate") or "")
    state = rows[-1].get("state") or {}
    if isinstance(state, str):
        return state, []
    notes = [f"{d.get('code')}: {d.get('description')}" for d in (state.get("errors") or [])]
    return state.get("state"), notes


def build_state(app: str, version: str, build: str):
    q = (f"/builds?filter[app]={app}&filter[version]={urllib.parse.quote(build)}"
         f"&filter[preReleaseVersion.version]={urllib.parse.quote(version)}"
         "&filter[processingState]=PROCESSING,FAILED,INVALID,VALID&fields[builds]=version,processingState,uploadedDate&limit=20")
    rows = [r.get("attributes", {}) for r in all_pages(q)]
    if not rows:
        return None
    rows.sort(key=lambda a: a.get("uploadedDate") or "")
    return rows[-1].get("processingState")


def number_key(text: str):
    """빌드 번호("32" · "32.1")를 견줄 수 있게 — 애플처럼 점으로 나눈 정수 셋."""
    parts = [int(p) if p.isdigit() else 0 for p in (text or "").split(".")][:3]
    return tuple(parts + [0] * (3 - len(parts)))


def no_app_record(bundle: str, rows) -> int:
    """앱 기록이 없을 때 — 무엇을 고치면 되는지까지 적는다(공개 로그라 다른 앱의 이름 · 번들 ID 는 적지 않고 개수만)."""
    # 우리 앱으로 보이는 기록: 번들 ID 가 글자 크기만 다르거나, 번들 ID · 이름에 같은 낱말(com.stepup.ios 의 stepup)이 든 것
    parts = bundle.lower().split(".")
    word = parts[1] if len(parts) > 1 else bundle.lower()
    near = sorted({a.get("bundleId") or "" for a in rows
                   if (a.get("bundleId") or "").lower() == bundle.lower()
                   or word in (a.get("bundleId") or "").lower() or word in (a.get("name") or "").lower()} - {""})
    say(f"이 API 키로 보이는 앱 {len(rows)}개 · 그 가운데 번들 ID 가 {bundle} 인 앱 없음")
    if near:
        say(f"::error::App Store Connect 의 앱은 번들 ID 가 {', '.join(near)} 인데, 올리는 빌드는 {bundle} 입니다. "
            f"appstoreconnect.apple.com › 앱 › (그 앱) › 앱 정보 › 번들 ID 를 {bundle} 로 바꾼 뒤 다시 실행하세요"
            "(첫 빌드를 올리기 전에는 바꿀 수 있습니다 — docs/ios/APP-STORE.md 1-3).")
    elif not rows:
        say(f"::error::이 API 키로 보이는 앱이 하나도 없습니다. appstoreconnect.apple.com › 앱 › + › 새로운 앱 에서 "
            f"플랫폼 iOS · 번들 ID {bundle} 로 앱을 먼저 만든 뒤 다시 실행하세요. 앱을 이미 만들었다면 그 앱이 있는 계정(팀)의 "
            "키인지 봅니다(docs/ios/APP-STORE.md 1-3 · 2장).")
    else:
        say(f"::error::App Store Connect 에 번들 ID {bundle} 인 앱이 없습니다. appstoreconnect.apple.com › 앱 › + › 새로운 앱 에서 "
            f"플랫폼 iOS · 번들 ID {bundle} 로 앱을 먼저 만들거나, 이미 만든 앱이 있으면 앱 정보 › 번들 ID 를 {bundle} 로 바꾼 뒤 "
            "다시 실행하세요(docs/ios/APP-STORE.md 1-3).")
    return 5


def preflight(bundle: str, version: str, build: str) -> int:
    """빌드하기 전에: 앱 기록이 있는가 · 이 판에서 이 빌드 번호를 쓸 수 있는가."""
    app = app_id(bundle)
    if not app:
        # 거른 목록이 비었을 때 한 번 더 — 거르지 않고 읽어 정확히 맞대어 본다
        rows = [a.get("attributes", {}) | {"id": a["id"]} for a in all_pages("/apps?fields[apps]=bundleId,name&limit=200")]
        for a in rows:
            if a.get("bundleId") == bundle:
                app = a["id"]
    if not app:
        return no_app_record(bundle, rows)
    q = (f"/builds?filter[app]={app}&filter[preReleaseVersion.version]={urllib.parse.quote(version)}"
         "&filter[processingState]=PROCESSING,FAILED,INVALID,VALID&fields[builds]=version,processingState&limit=200")
    used = sorted({r.get("attributes", {}).get("version") or "" for r in all_pages(q)}, key=number_key)
    say(f"앱 기록 있음 · {version} 판에 이미 올라간 빌드 {len(used)}개" + (f"(가장 높은 번호 {used[-1]})" if used else ""))
    if used and number_key(build) <= number_key(used[-1]):
        lead = build.split(".")[0]
        top = number_key(used[-1])
        hint = f"{lead}.{top[1] + 1}" if str(top[0]) == lead else f"{used[-1]} 보다 높은 번호"
        say(f"::error::빌드 번호 {build} 는 쓸 수 없습니다 — {version} 판에 {used[-1]} 까지 올라가 있습니다(애플은 같거나 낮은 번호를 받지 않는다). "
            f"Run workflow 의 build_number 를 {hint} 로 넣어 다시 실행하세요.")
        return 6
    return 0


def main() -> int:
    if sys.argv[1] == "--preflight":
        try:
            return preflight(sys.argv[2], sys.argv[3], sys.argv[4])
        except Exception as e:  # 미리 보기는 덤이다 — 못 읽었다고 올리기를 막지 않는다
            say(f"::warning::올리기 전 확인을 하지 못함 — {e}")
            return 0
    bundle, version, build, wait = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4])
    app = app_id(bundle)
    if not app:
        say(f"::warning::App Store Connect 에서 앱({bundle})을 찾지 못함 — 올린 뒤 확인을 건너뜀")
        return 4
    deadline, seen, uploads_ok, last = time.time() + wait, None, True, None
    while True:
        up = None
        if uploads_ok:
            try:
                up = latest_upload(app, version, build)
            except AscError as e:
                uploads_ok = False  # 이 API 를 못 쓰는 계정 · 키 — 빌드 상태만 본다
                say(f"올린 묶음 상태는 읽지 못함({e.code}) — 빌드 상태만 본다")
        state = build_state(app, version, build)
        now = f"올린 묶음 {up[0] if up else '없음'} · 빌드 {state or '없음'}"
        if now != last:
            say(now)
            last = now
        if state == "VALID":
            say(f"애플 처리 끝: {version} ({build}) — TestFlight 에서 쓸 수 있다")
            return 0
        if state in BAD or (up and up[0] in BAD and not state):
            for note in (up[1] if up else []):
                say(f"::error::{note}")
            say(f"::error::애플이 이 빌드를 받지 않았습니다: {version} ({build}) — 까닭은 위 줄 또는 계정 메일(App Store Connect)에 있습니다")
            return 2
        if state or (up and up[0] in RECEIVED):
            seen = now
        if time.time() >= deadline:
            break
        time.sleep(30)
    if seen:
        say(f"애플이 받았고 처리 중: {version} ({build}) — 몇 분 뒤 TestFlight 에 보인다")
        return 0
    say(f"::warning::기다려도 App Store Connect 에 {version} ({build}) 이 보이지 않음")
    return 3


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception as e:  # 확인은 덤이다 — 확인의 오류로 올리기를 실패로 만들지 않는다
        say(f"::warning::올린 뒤 확인을 하지 못함 — {e}")
        sys.exit(4)
