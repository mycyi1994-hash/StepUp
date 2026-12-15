#!/usr/bin/env python3
"""아카이브한 앱이 부르는 "필수 이유 API" 종류가 앱의 개인정보 매니페스트(PrivacyInfo.xcprivacy)에 선언돼 있는지 본다.

애플은 올린 빌드의 실행 파일을 훑어, 필수 이유 API(파일 시각 · 부팅 시각 · 디스크 공간 · 키보드 · UserDefaults)를 부르는데
매니페스트에 이유가 없으면 ITMS-91053 을 보낸다. 정적으로 묶인 SDK(Firebase · GoogleSignIn · Supabase)의 코드는
앱 실행 파일 안에 있어 "앱의 코드"로 잡힌다 — 그래서 그 종류도 앱 매니페스트에 적는다. 위젯 확장도 앱 매니페스트를 따른다.
프레임워크(Lottie)는 제 묶음 안의 매니페스트를 따른다 — 보여 주기만 한다.

usage: ci_privacy_scan.py APP_DIR [--report]      (ios/ 에서 — macOS 의 nm 을 쓴다)
끝 값: 1 = 앱 · 위젯 확장의 실행 파일이 쓰는 종류가 앱 매니페스트에 없다(--report 면 늘 0)
"""
import plistlib
import subprocess
import sys
from pathlib import Path

P = "NSPrivacyAccessedAPICategory"
# 애플 문서 "Describing use of required reason API" 의 목록을 실행 파일이 들여오는 이름으로
SYMBOLS = {
    P + "FileTimestamp": {"_stat", "_fstat", "_lstat", "_fstatat", "_getattrlist", "_getattrlistbulk", "_fgetattrlist",
                          "_getattrlistat", "_NSFileCreationDate", "_NSFileModificationDate",
                          "_NSURLContentModificationDateKey", "_NSURLCreationDateKey"},
    P + "SystemBootTime": {"_mach_absolute_time"},
    P + "DiskSpace": {"_statfs", "_statvfs", "_fstatfs", "_fstatvfs", "_NSFileSystemFreeSize", "_NSFileSystemSize",
                      "_NSURLVolumeAvailableCapacityKey", "_NSURLVolumeAvailableCapacityForImportantUsageKey",
                      "_NSURLVolumeAvailableCapacityForOpportunisticUsageKey", "_NSURLVolumeTotalCapacityKey"},
    P + "UserDefaults": {"_OBJC_CLASS_$_NSUserDefaults"},
}
# 이름이 아니라 메시지로 부르는 것(선택자 글자)
SELECTORS = {P + "SystemBootTime": [b"\x00systemUptime\x00"], P + "ActiveKeyboards": [b"\x00activeInputModes\x00"]}


def used_by(binary: Path) -> dict:
    """{종류: 걸린 이름들}"""
    out = subprocess.run(["xcrun", "nm", "-u", str(binary)], capture_output=True, text=True).stdout
    names = {line.split()[-1] for line in out.splitlines() if line.strip()}
    hit = {}
    for kind, symbols in SYMBOLS.items():
        found = sorted(names & symbols)
        if found:
            hit[kind] = found
    raw = binary.read_bytes()
    for kind, needles in SELECTORS.items():
        found = [n.strip(b"\x00").decode() for n in needles if n in raw]
        if found:
            hit.setdefault(kind, []).extend(found)
    return hit


def declared(manifest: Path) -> dict:
    """{종류: 이유들}"""
    try:
        rows = plistlib.loads(manifest.read_bytes()).get("NSPrivacyAccessedAPITypes", [])
    except Exception as e:
        print(f"::warning::{manifest} 을 읽지 못함 — {e}")
        return {}
    return {r.get("NSPrivacyAccessedAPIType"): r.get("NSPrivacyAccessedAPITypeReasons", []) for r in rows}


def main() -> int:
    app, report = Path(sys.argv[1]), "--report" in sys.argv[2:]
    short = lambda k: k.removeprefix(P)
    own = declared(app / "PrivacyInfo.xcprivacy")
    print("앱 매니페스트가 선언한 종류:", {short(k): v for k, v in own.items()})
    for m in sorted(app.rglob("PrivacyInfo.xcprivacy")):
        if m.parent != app:
            print(f"  묶음 안 매니페스트 {m.relative_to(app)}:", {short(k): v for k, v in declared(m).items()})
    binaries = [(app / app.stem, True)]
    binaries += [(x / x.stem, True) for x in sorted((app / "PlugIns").glob("*.appex"))] if (app / "PlugIns").is_dir() else []
    binaries += [(f / f.stem, False) for f in sorted((app / "Frameworks").glob("*.framework"))] if (app / "Frameworks").is_dir() else []
    missing = {}
    for binary, covered_by_app in binaries:
        if not binary.is_file():
            continue
        hit = used_by(binary)
        print(f"{binary.relative_to(app)} 가 부르는 종류:")
        for kind, names in hit.items():
            state = "선언됨" if kind in own else ("앱 매니페스트에 없음" if covered_by_app else "제 매니페스트를 따름")
            print(f"  {short(kind)}: {', '.join(names)} — {state}")
            if covered_by_app and kind not in own:
                missing.setdefault(kind, set()).add(binary.name)
    if missing and not report:
        for kind, who in missing.items():
            print(f"::error::필수 이유 API {short(kind)} 를 {', '.join(sorted(who))} 가 부르는데 ios/StepUp/PrivacyInfo.xcprivacy 에 선언이 없습니다"
                  " — NSPrivacyAccessedAPITypes 에 이유와 함께 더한다(애플이 올린 뒤 ITMS-91053 을 보낸다)")
        return 1
    print("필수 이유 API 선언 확인 " + ("(보기만)" if report else "통과"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
