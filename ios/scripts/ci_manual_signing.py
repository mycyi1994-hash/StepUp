#!/usr/bin/env python3
"""project.yml 의 앱 · 위젯 확장을 수동 배포 서명으로 바꾼다 — CI 의 이 실행에서만(저장소의 파일은 자동 서명 그대로).

패키지 대상은 건드리지 않는다(명령줄에서 서명 설정을 덮으면 패키지 묶음까지 서명하려다 실패한다).
usage: ci_manual_signing.py SIGNING_JSON APP_BUNDLE_ID      (ios/ 에서)
"""
import json
import sys
from pathlib import Path

LINE = "        CODE_SIGN_STYLE: Automatic\n"


def rewrite(text: str, names: dict, app: str) -> str:
    if text.count(LINE) != 2:
        raise SystemExit("::error::project.yml 의 'CODE_SIGN_STYLE: Automatic' 줄이 둘이 아닙니다 — scripts/ci_manual_signing.py 를 맞춘다")
    # project.yml 에서 앱이 먼저, 위젯 확장이 다음이다
    for bundle in (app, app + ".liveactivity"):
        text = text.replace(LINE, "".join([
            "        CODE_SIGN_STYLE: Manual\n",
            "        CODE_SIGN_IDENTITY: Apple Distribution\n",
            '        "CODE_SIGN_IDENTITY[sdk=iphoneos*]": Apple Distribution\n',
            f'        PROVISIONING_PROFILE_SPECIFIER: "{names[bundle]}"\n']), 1)
    return text


if __name__ == "__main__":
    names, app = json.loads(Path(sys.argv[1]).read_text()), sys.argv[2]
    p = Path("project.yml")
    p.write_text(rewrite(p.read_text(), names, app))
    print("project.yml: 앱 · 위젯 확장을 수동 배포 서명으로")
