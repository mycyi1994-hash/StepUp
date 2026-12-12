#!/usr/bin/env python3
"""안드로이드 효과음(app/src/main/res/raw/*.ogg) 가운데 iOS 앱이 트는 것만 iOS 형식으로 바꾼다 — 이름은 그대로.

- 싣는 것은 `FeedbackCue.swift` 가 이름을 적은 효과음뿐이다. iOS 앱에 없는 화면의 소리(스댕이 방 효과음 · 배경음 bgm_*)는
  싣지 않는다 — 쓰지 않는 기능의 자료를 묶음에 남기지 않는다(App Store 2.5.19). 그 화면을 iOS 에 만들 때 이름을 더하면 따라온다.
- 효과음 sfx_*.ogg → Resources/Sounds/sfx_*.caf(IMA4 ADPCM). AVAudioPlayer 와 시스템 소리(AudioServices — 화면이 꺼진 러닝 중 1km · 경고)
  둘 다 튼다(시스템 소리는 caf · aif · wav 의 PCM 또는 IMA4 만, 30초 아래).

쓰기: python3 ios/tools/import_sounds.py [--check]
  --check: 바꾸지 않고, 코드가 적은 이름과 iOS 파일 이름이 같은지(빠진 · 남은 파일이면 1), 이름마다 내는 곳이 있는지(없으면 1) 본다.
    내는 곳이 없는 이름은 `FeedbackCue` 에서 지운다 — 이름만 있어도 그 파일이 앱에 실린다(쓰지 않는 자료).
ffmpeg 가 필요하다(brew install ffmpeg / apt install ffmpeg).
"""
import pathlib
import re
import shutil
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "app/src/main/res/raw"
OUT = ROOT / "ios/StepUp/Resources/Sounds"
CUES = ROOT / "ios/StepUp/Core/Sound/FeedbackCue.swift"


def wanted() -> set[str]:
    """iOS 코드가 부르는 소리 이름 — `FeedbackCue.file` 의 return "sfx_…" 줄"""
    return set(re.findall(r'return "(sfx_[a-z0-9_]+)"', CUES.read_text(encoding="utf-8")))


def unplayed() -> list[str]:
    """이름은 있는데 iOS 코드 어디서도 내지 않는 소리 — `FeedbackCue.<이름>` · `play(.<이름>)` · `run(.<이름>)` · `stop(.<이름>)` ·
    `FeedbackCue` 를 돌려주는 함수의 `return .<이름>` 가운데 하나도 없는 것."""
    text = CUES.read_text(encoding="utf-8")
    cases = re.findall(r'(\w+) = "[A-Z]\w*"', text.split("var file")[0])
    used: set[str] = set()
    for folder in (ROOT / "ios/StepUp", ROOT / "ios/StepUpLiveActivity"):
        for path in folder.rglob("*.swift"):
            body = path.read_text(encoding="utf-8", errors="ignore")
            if path != CUES:
                used.update(re.findall(r"FeedbackCue\.(\w+)", body))
                used.update(re.findall(r"\b(?:play|run|stop)\(\.(\w+)", body))
            for func in re.findall(r"-> FeedbackCue\??\s*\{(.*?)\n    \}", body, re.S):
                used.update(re.findall(r"return \.(\w+)", func))
    return [name for name in cases if name not in used]


def target(src: pathlib.Path) -> pathlib.Path:
    return OUT / (src.stem + ".caf")


def convert(src: pathlib.Path, dst: pathlib.Path) -> None:
    codec = ["-c:a", "adpcm_ima_qt", "-ar", "44100", "-f", "caf"]
    subprocess.run(
        ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", str(src), "-map_metadata", "-1", *codec, str(dst)],
        check=True,
    )


def main() -> int:
    names = wanted()
    sources = sorted(s for s in SRC.glob("*.ogg") if s.stem in names)
    if not sources:
        print(f"no ogg files in {SRC}", file=sys.stderr)
        return 1
    lost = sorted(names - {s.stem for s in sources})
    for name in lost:
        print("no android sound for", name, file=sys.stderr)
    if lost:
        return 1
    expected = {target(s).name for s in sources}
    if "--check" in sys.argv:
        have = {p.name for p in OUT.glob("*") if p.suffix in (".caf", ".m4a")}
        missing, extra = sorted(expected - have), sorted(have - expected)
        for name in missing:
            print("missing", name)
        for name in extra:
            print("extra", name)
        silent = unplayed()
        for name in silent:
            print("never played", name)
        return 1 if missing or extra or silent else 0
    if shutil.which("ffmpeg") is None:
        print("ffmpeg not found", file=sys.stderr)
        return 1
    OUT.mkdir(parents=True, exist_ok=True)
    for old in OUT.glob("*"):
        if old.suffix in (".caf", ".m4a") and old.name not in expected:
            old.unlink()
    for src in sources:
        convert(src, target(src))
    print(f"{len(sources)} sounds -> {OUT.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
