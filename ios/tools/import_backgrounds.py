#!/usr/bin/env python3
"""안드로이드 장소 사진(app/src/main/assets/backgrounds/<장소 id>/ · _kind/ · spots.json)을 iOS 묶음으로 옮긴다.

안드로이드와 같은 그림만(장소 × 시간대 넉 장 · 종류 대표 넉 장) — 새로 줄이거나 더하지 않는다.
앱 묶음은 평평하게 담기므로 파일 이름(bg_<id>_<time>.webp)이 그대로 열쇠다(안드로이드 RunBackground.assetPath 의 이름과 같다).
쓰기: python3 ios/tools/import_backgrounds.py  (저장소 뿌리에서)
"""
import json, os, shutil, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "app", "src", "main", "assets", "backgrounds")
DST = os.path.join(ROOT, "ios", "StepUp", "Resources", "Backgrounds")
LIMIT_MB = 25  # 안드로이드 묶음(약 20MB)보다 커지면 멈춘다

def main():
    if not os.path.isdir(SRC):
        sys.exit(f"없음: {SRC}")
    if os.path.isdir(DST):
        shutil.rmtree(DST)
    os.makedirs(DST)
    total = 0
    names = set()
    # 다른 묶음(내 정보 등)이 이미 같은 이름으로 넣은 그림은 건너뛴다 — 앱 묶음은 평평해 같은 이름이 둘이면 빌드가 멈춘다
    res = os.path.join(ROOT, "ios", "StepUp", "Resources")
    elsewhere = {f for d, _, fs in os.walk(res) if not d.startswith(DST) for f in fs}
    for d in sorted(os.listdir(SRC)):
        path = os.path.join(SRC, d)
        if not os.path.isdir(path):
            continue
        for f in sorted(os.listdir(path)):
            if not f.endswith(".webp"):
                continue
            if f in names:
                sys.exit(f"이름 겹침: {f}")
            names.add(f)
            if f in elsewhere:
                print(f"이미 있음(건너뜀): {f}")
                continue
            shutil.copy2(os.path.join(path, f), os.path.join(DST, f))
            total += os.path.getsize(os.path.join(path, f))
    spots = json.load(open(os.path.join(SRC, "spots.json"), encoding="utf-8"))
    json.dump(spots, open(os.path.join(DST, "spots.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    mb = total / 1024 / 1024
    print(f"사진 {len(names)}장 · {mb:.1f}MB · 장소 {len(spots['spots'])}곳")
    if mb > LIMIT_MB:
        sys.exit(f"{mb:.1f}MB — {LIMIT_MB}MB 를 넘는다")

if __name__ == "__main__":
    main()
