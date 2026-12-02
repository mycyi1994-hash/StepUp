#!/usr/bin/env python3
"""안드로이드 효과음 · 배경음(app/src/main/res/raw/*.ogg)을 iOS 가 트는 형식으로 바꾼다 — 이름은 그대로.

- 효과음 sfx_*.ogg → Resources/Sounds/sfx_*.caf(IMA4 ADPCM). AVAudioPlayer 와 시스템 소리(AudioServices — 화면이 꺼진 러닝 중 1km · 경고)
  둘 다 튼다(시스템 소리는 caf · aif · wav 의 PCM 또는 IMA4 만, 30초 아래).
- 배경음 bgm_*.ogg → Resources/Sounds/bgm_*.m4a(AAC 128k) — 길어서 압축.

쓰기: python3 ios/tools/import_sounds.py [--check]
  --check: 바꾸지 않고, 안드로이드 목록과 iOS 파일 이름이 같은지만 본다(빠진 · 남은 파일이면 1).
ffmpeg 가 필요하다(brew install ffmpeg / apt install ffmpeg).
"""
import pathlib
import shutil
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "app/src/main/res/raw"
OUT = ROOT / "ios/StepUp/Resources/Sounds"


def target(src: pathlib.Path) -> pathlib.Path:
    ext = ".m4a" if src.stem.startswith("bgm_") else ".caf"
    return OUT / (src.stem + ext)


def convert(src: pathlib.Path, dst: pathlib.Path) -> None:
    if dst.suffix == ".caf":
        codec = ["-c:a", "adpcm_ima_qt", "-ar", "44100", "-f", "caf"]
    else:
        codec = ["-c:a", "aac", "-b:a", "128k", "-movflags", "+faststart"]
    subprocess.run(
        ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", str(src), "-map_metadata", "-1", *codec, str(dst)],
        check=True,
    )


def main() -> int:
    sources = sorted(SRC.glob("*.ogg"))
    if not sources:
        print(f"no ogg files in {SRC}", file=sys.stderr)
        return 1
    expected = {target(s).name for s in sources}
    if "--check" in sys.argv:
        have = {p.name for p in OUT.glob("*") if p.suffix in (".caf", ".m4a")}
        missing, extra = sorted(expected - have), sorted(have - expected)
        for name in missing:
            print("missing", name)
        for name in extra:
            print("extra", name)
        return 1 if missing or extra else 0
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
