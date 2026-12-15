"""스댕이 키우기 0140 확장판 그림 · 로티 · 소리 검사(기획서 25.10 · 31.19 — tools/pup_assets.py 가 만든 것).

- 로티: APK(assets/pup14/anim) · 내려받기 원본(design/pup14/anim)의 파일 = 03_애니메이션 manifest(design/pup14/anim/manifest.json)의
  쓰는 판(status ok)과 효과 로티. 1 · 2단계 기본 파일 · 효과는 APK, 3 ~ 7단계 · 성격 파일은 내려받기. 로티가 부르는 그림이 다 있다.
- APK 로티 그림(anim/img + 효과 로티 안 그림)은 8MB 이하(25.10 webp 재압축 목표).
- 소리: res/raw 의 스댕이 소리 = 출시판 manifest(design/pup14/sound/manifest.json) 65개, PupCueTable 의 R.raw = 출시판 큐 파일,
  PupCueTable 큐 = cues.json 큐. 로티 marker 의 sfx 큐는 모두 PupCueTable 에 있다.
- 내려받기 묶음 하나는 50MB 아래(Supabase 공개 버킷 한도).
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APK = ROOT / 'app/src/main/assets/pup14'
SRC = ROOT / 'design/pup14'
RAW = ROOT / 'app/src/main/res/raw'
CUE_TABLE = ROOT / 'app/src/main/java/com/stepup/android/ui/screens/pup/sound/PupCueTable.kt'
APK_STAGES = {1, 2}
LOTTIE_IMG_LIMIT = 8_000_000
BUNDLE_LIMIT = 50 * 1024 * 1024

sys.path.insert(0, str(ROOT / 'tools'))
import pup_assets  # noqa: E402

errors = []


def check(ok, msg):
    if not ok:
        errors.append(msg)


man = json.loads((SRC / 'anim/manifest.json').read_text(encoding='utf-8'))
index = json.loads((APK / 'anim/index.json').read_text(encoding='utf-8'))
want = set()
for a in man['actions']:
    for lv in a['levels']:
        if lv['status'] != 'ok':
            check(a['id'] not in index['actions'] or str(lv['level']) not in index['actions'][a['id']]['lv'],
                  f"쓰지 않는 판이 목록에 있음 {a['id']} lv{lv['level']}")
            continue
        want.add(lv['file'])
        for p in (lv.get('persona') or {}).values():
            if p.get('file'):
                want.add(p['file'])
        got = index['actions'].get(a['id'], {}).get('lv', {}).get(str(lv['level']))
        check(got is not None and got['f'] == lv['file'], f"목록에 없음 {a['id']} lv{lv['level']}")
fx = {f"fx/{f['id'] if isinstance(f, dict) else f}.json" for f in man.get('fx', [])}
check(set(index['fx'].values()) == fx, f"효과 로티 목록 다름 {sorted(set(index['fx'].values()) ^ fx)}")

images = set()
for rel in sorted(want | fx):
    stage = re.match(r'lottie/lv(\d)/', rel)
    persona = '/persona/' in rel
    in_apk = rel in fx or (stage and int(stage.group(1)) in APK_STAGES and not persona)
    path = (APK if in_apk else SRC) / 'anim' / rel
    check(path.is_file(), f"로티 없음 {path.relative_to(ROOT)}")
    check((rel in index['bundles']) != bool(in_apk), f"묶음 표시 틀림 {rel}")
    if not path.is_file():
        continue
    doc = json.loads(path.read_text(encoding='utf-8'))
    for asset in doc.get('assets', []):
        p = asset.get('p')
        if not p or 'layers' in asset:
            continue
        if p.startswith('data:'):
            check(rel in fx, f"그림이 파일 안에 남음 {rel}")
            continue
        check(asset.get('u') == 'img/', f"그림 자리 {rel} {asset.get('u')}")
        check(p.endswith('.webp'), f"webp 아님 {rel} {p}")
        if in_apk:
            images.add(p)
            check((APK / 'anim/img' / p).is_file(), f"APK 그림 없음 {p}")
        else:
            check((APK / 'anim/img' / p).is_file() or (SRC / 'anim/img' / p).is_file(), f"그림 없음 {p}")
    for m in doc.get('markers', []):
        name = m.get('cm', '')
        check(re.match(r'^(sfx:[A-Za-z0-9]+(\.\d+)?:-?[\d.]+|hap:\w+|ui:\w+)$', name), f"marker 문법 {rel} {name}")

apk_img = sum((APK / 'anim/img' / p).stat().st_size for p in images if (APK / 'anim/img' / p).is_file())
fx_bytes = sum((APK / 'anim' / f).stat().st_size for f in fx if (APK / 'anim' / f).is_file())
check(apk_img + fx_bytes <= LOTTIE_IMG_LIMIT, f"APK 로티 그림 {apk_img + fx_bytes} > {LOTTIE_IMG_LIMIT}")
stray = {p.name for p in (APK / 'anim/img').iterdir()} - images
check(not stray, f"APK 에 쓰지 않는 로티 그림 {len(stray)}")

# 소리
snd = json.loads((SRC / 'sound/manifest.json').read_text(encoding='utf-8'))
release = {f['name'] for c in snd['cues'] for f in c['files']} | {b['name'] for b in snd['bgm']}
check(len(release) == snd['counts']['passed'] == 65, f"출시판 소리 수 {len(release)}")
for name in release:
    p = RAW / f'{name}.ogg'
    check(p.is_file() and p.read_bytes()[:4] == b'OggS', f"소리 없음 {name}")
table = CUE_TABLE.read_text(encoding='utf-8')
table_raw = set(re.findall(r'R\.raw\.(\w+)', table))
cue_files = {f['name'] for c in snd['cues'] for f in c['files']}
check(table_raw - {'bgm_night', 'bgm_room_common', 'bgm_lv1_2', 'bgm_lv3_5', 'bgm_lv6_7'} == cue_files,
      f"PupCueTable 소리 ≠ 출시판 {sorted(table_raw ^ cue_files)[:8]}")
check(table_raw <= release, f"PupCueTable 이 없는 소리를 부름 {sorted(table_raw - release)}")
table_cues = re.findall(r'PupCue\("(\w+)"', table)
cues = json.loads((SRC / 'sound/cues.json').read_text(encoding='utf-8'))
check(sorted(table_cues) == sorted(c['id'] for c in cues['cues']), "PupCueTable 큐 ≠ cues.json(make_cue_table.py 로 다시 만든다)")
check(sorted(table_cues) == sorted(c['cue'] for c in snd['cues']), "PupCueTable 큐 ≠ 출시판 manifest")
for rel in sorted(want | fx):
    stage = re.match(r'lottie/lv(\d)/', rel)
    in_apk = rel in fx or (stage and int(stage.group(1)) in APK_STAGES and '/persona/' not in rel)
    path = (APK if in_apk else SRC) / 'anim' / rel
    if path.is_file():
        for m in json.loads(path.read_text(encoding='utf-8')).get('markers', []):
            if m['cm'].startswith('sfx:'):
                cue = m['cm'].split(':')[1].split('.')[0]
                check(cue in table_cues, f"marker 큐 없음 {rel} {cue}")

# 묶음 크기 · 파일
plan = pup_assets.bundle_files()
for name, files in plan.items():
    total = 0
    for rel in files:
        p = pup_assets.src_path(rel)
        check(p.is_file(), f"묶음 {name} 파일 없음 {rel}")
        total += p.stat().st_size if p.is_file() else 0
    check(total < BUNDLE_LIMIT, f"묶음 {name} {total} 바이트")
for p in SRC.rglob('*'):
    check(not p.is_file() or p.stat().st_size < BUNDLE_LIMIT, f"50MB 넘는 파일 {p}")

if errors:
    print('\n'.join(errors[:60]))
    print(f'FAIL: {len(errors)}')
    sys.exit(1)
print(f'PASS: pup assets — {len(want | fx)} lotties ({sum(1 for r in want | fx if r not in index["bundles"])} in APK), '
      f'APK lottie images {apk_img + fx_bytes:,} bytes, {len(release)} release sounds, {len(table_cues)} cues, {len(plan)} bundles')
