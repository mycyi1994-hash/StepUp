"""스댕이 키우기(서버 0140) 그림 · 로티 · 소리 묶기 — 기획서 25.10 · 31장.

  import   납품 폴더 → 앱(app/src/main/assets/pup14 · res/raw) + 내려받기 원본(design/pup14)
  bundles  design/pup14 → 내려받기 묶음 zip 들 + manifest.json (Supabase Storage pup-assets/v<버전>/ 에 올린다)
  sizes    APK 에 든 스댕이 파일 크기

  python3 -I tools/pup_assets.py import --pkg <납품 루트(01_ ~ 06_ 이 든 폴더)>
  python3 -I tools/pup_assets.py supplement --dir <보충 납품 루트(assets · anim · proto · out · docs 가 든 폴더)>
      (보충 납품 2026-12-08 — import 뒤에 덮어 넣는다. import 를 다시 돌리면 supplement 도 다시 돌린다)
  python3 -I tools/pup_assets.py bundles --out <폴더> [--version N]

경로 규칙
- 로티(03_애니메이션)는 앱 쪽 상대 경로 "anim/…" 로 둔다: anim/lottie/lv<N>/<id>.json · anim/lottie/lv<N>/persona/<파일> ·
  anim/fx/<id>.json · anim/index.json(동작 목록 — 납품 manifest.json 을 줄인 것) · anim/img/<해시>.webp(로티 그림).
  로티 안 그림(data URI PNG)은 같은 그림이 수백 번 되풀이돼(1 ~ 7단계 · 성격 판 합계 2,298장, 겹치는 것 빼면 14.3MB)
  한 곳(anim/img)에 한 번만 두고 로티는 그 이름을 가리킨다(무손실 webp — 팔레트 PNG 보다 약 23% 작다). 앱(PupLottie)이
  컴포지션을 읽을 때 그림을 채워 넣는다. 효과 로티(fx)는 그림을 안에 둔 채 webp 로만 바꾼다.
- 그 밖의 그림은 납품 05_개발전달 기준 상대 경로 그대로(assets/pup/p14/… · out/…). PNG · JPG 는 webp 로 바꿔 확장자만
  .webp 가 된다 — 앱은 늘 납품 경로(.png · .jpg)로 열고 PupAssetStore 가 .webp 를 찾는다.
- APK 에 넣는 것(25.10): 1 · 2단계 로티, 효과 로티 10, 소리 65, 0 · 1 · 2단계 큰 방, 살아 있는 요소 · 이름표 · 기록 소품 ·
  방 소품 · 꾸미기 칸 · 색표 · 말풍선 · 테마 행동 데이터. 나머지(3 ~ 7단계 로티 · 큰 방, 성격 판, 방 테마)는 내려받기.
- 내려받기 원본은 design/pup14/ 에(저장소에 webp 로 넣는다 — 워크플로 pup-assets.yml 이 묶어 올린다).
"""
from __future__ import annotations

import argparse
import base64
import concurrent.futures as cf
import fnmatch
import hashlib
import io
import json
import os
import shutil
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APK = ROOT / 'app/src/main/assets/pup14'
SRC = ROOT / 'design/pup14'
RAW = ROOT / 'app/src/main/res/raw'
APK_STAGES = (1, 2)
PERSONAS = ('BRAVE', 'PLAYFUL', 'CALM', 'SHY')
THEMES = ('RT_BEACH', 'RT_FOREST', 'RT_RACE', 'RT_RIVER', 'RT_SNOW', 'RT_BASE')

# 05_개발전달 그림 · 데이터: 처음 맞는 규칙이 이긴다. 값 'apk' = 앱에, 'lv<N>' · 'theme_<코드>' = 그 내려받기 묶음, None = 넣지 않음
ART_RULES: list[tuple[str, str | None]] = []
for k in (1, 2):
    ART_RULES += [(f'assets/pup/p14/live/big/room{k}*', 'apk'), (f'out/pupF_room/rooms/room{k}*', 'apk')]
for k in range(3, 8):
    ART_RULES += [(f'assets/pup/p14/live/big/room{k}*', f'lv{k}'), (f'out/pupF_room/rooms/room{k}*', f'lv{k}'),
                  (f'out/pupF_room/rooms_r/room{k}*', f'lv{k}')]
ART_RULES += [('out/pupF/growth/*', 'lv7')]
for t in THEMES:
    ART_RULES += [(f'assets/pup/p14/themeset/{t}/*', f'theme_{t}'), (f'out/pupT_theme/rooms/{t}_*', f'theme_{t}')]
ART_RULES += [
    ('assets/pup/p14/*', 'apk'), ('assets/pup/p14_ext/*', 'apk'),
    ('out/pupF_room/live/*', 'apk'), ('out/pupF_deco/*', 'apk'),
    ('docs/pup14/theme_action/*', 'apk'), ('out/pup_lines.json', 'apk'),
    ('proto/pupdress_config.json', 'apk'),
    ('assets/font/*', None),                 # 같은 글꼴이 이미 res/font 에 있다(paperlogy_7bold)
    ('docs/pup14/sound_motion/*', None),     # 소리 표 원본은 design/pup14/sound 로 따로
    ('proto/*', None),
    ('*', None),
]


def art_dest(rel: str) -> str | None:
    for pat, dest in ART_RULES:
        if fnmatch.fnmatchcase(rel, pat):
            return dest
    return None


# ── 그림 바꾸기 ──────────────────────────────────────────────────────────

def webp_image(data: bytes, kind: str) -> tuple[bytes, str]:
    """(바이트, 확장자). kind 'lottie' = 무손실만 · 'art' = 무손실과 손실(q90 · 알파 그대로) 중 작은 쪽(무손실이 1.3배 안이면 무손실)
    · 'photo' = JPG → 손실 q85. 원본보다 커지면 원본 그대로."""
    from PIL import Image
    im = Image.open(io.BytesIO(data))
    src_ext = '.jpg' if im.format == 'JPEG' else '.png'
    out = {}
    if kind == 'photo':
        b = io.BytesIO(); im.convert('RGB').save(b, 'WEBP', quality=85, method=4); out['lossy'] = b.getvalue()
        best = out['lossy']
    else:
        rgba = im.convert('RGBA')
        b = io.BytesIO(); rgba.save(b, 'WEBP', lossless=True, method=4, exact=False); out['ll'] = b.getvalue()
        best = out['ll']
        if kind == 'art':
            b = io.BytesIO(); rgba.save(b, 'WEBP', quality=90, alpha_quality=100, method=4); out['lossy'] = b.getvalue()
            if len(out['ll']) > 1.3 * len(out['lossy']):
                best = out['lossy']
    if len(best) >= len(data):
        return data, src_ext
    return best, '.webp'


def _convert_art(args):
    src, kind = args
    data = Path(src).read_bytes()
    return src, webp_image(data, kind)


def _convert_lottie_img(args):
    h, data = args
    return h, webp_image(data, 'lottie')


# ── 로티 ─────────────────────────────────────────────────────────────

def load_anim_manifest(pkg: Path) -> dict:
    return json.loads((pkg / '03_애니메이션/manifest.json').read_text(encoding='utf-8'))


def lottie_plan(man: dict) -> tuple[dict, list[tuple[str, str]]]:
    """(index, [(납품 파일 상대 경로, 묶음)]). 상태 ok 만(unused = 친구 방 2차 · idle, hold = 5 ~ 7단계 peek)."""
    index = {'v': 1, 'actions': {}, 'fx': {}}
    files: dict[str, str] = {}
    for a in man['actions']:
        lv = {}
        for l in a['levels']:
            if l.get('status') != 'ok':
                continue
            n = l['level']
            base = l['file']
            files.setdefault(base, 'apk' if n in APK_STAGES else f'lv{n}')
            p = {}
            for who, v in (l.get('persona') or {}).items():
                if v['kind'] == 'speed_only' or v['file'] == base:
                    p[who] = {'f': None, 's': v['speed']}
                else:
                    p[who] = {'f': v['file'], 's': v['speed']}
                    files.setdefault(v['file'], f'persona_lv{n}_{who}')
            ent = {'f': base, 'n': l.get('frames')}
            if p:
                ent['p'] = p
            lv[str(n)] = ent
        if lv:
            index['actions'][a['id']] = {'loop': bool(a.get('loop')), 'next': a.get('next'), 'lv': lv}
    for fx in man['fx']:
        index['fx'][fx['name']] = fx['file']
        files.setdefault(fx['file'], 'apk')
    return index, sorted(files.items())


def strip_lottie(doc: dict, images: dict, embed: bool) -> dict:
    """data URI 그림을 anim/img/<해시> 로 빼거나(embed False) webp data URI 로 바꾼다(embed True)."""
    for a in doc.get('assets', []):
        p = a.get('p', '')
        if not isinstance(p, str) or not p.startswith('data:'):
            continue
        raw = base64.b64decode(p.split(',', 1)[1])
        h = hashlib.sha1(raw).hexdigest()[:20]
        images.setdefault(h, raw)
        a['_img'] = h
    return doc


def finish_lottie(doc: dict, conv: dict, embed: bool, used: set) -> str:
    for a in doc.get('assets', []):
        h = a.pop('_img', None)
        if not h:
            continue
        data, ext = conv[h]
        if embed:
            mime = 'image/webp' if ext == '.webp' else 'image/png'
            a['p'] = f'data:{mime};base64,' + base64.b64encode(data).decode()
            a['u'] = ''
            a['e'] = 1
        else:
            a['p'] = h + ext
            a['u'] = 'img/'
            a['e'] = 0
            used.add(h + ext)
    return json.dumps(doc, ensure_ascii=False, separators=(',', ':'))


def write(path: Path, data: bytes | str):
    path.parent.mkdir(parents=True, exist_ok=True)
    if isinstance(data, str):
        data = data.encode('utf-8')
    path.write_bytes(data)


def cmd_import(pkg: Path, jobs: int):
    man = load_anim_manifest(pkg)
    index, plan = lottie_plan(man)
    # 1. 로티 — 그림을 모아 한 번만 바꾼다
    docs = {}
    images: dict[str, bytes] = {}
    for rel, dest in plan:
        doc = json.loads((pkg / '03_애니메이션' / rel).read_text(encoding='utf-8'))
        docs[rel] = strip_lottie(doc, images, embed=rel.startswith('fx/'))
    print(f'lottie {len(docs)} files, {len(images)} unique images {sum(map(len, images.values()))} bytes')
    with cf.ProcessPoolExecutor(jobs) as ex:
        conv = dict(ex.map(_convert_lottie_img, images.items(), chunksize=8))
    for d in (APK / 'anim', SRC / 'anim'):
        if d.exists():
            shutil.rmtree(d)
    apk_imgs: set = set()
    src_imgs: set = set()
    for rel, dest in plan:
        embed = rel.startswith('fx/')
        used = apk_imgs if dest == 'apk' else src_imgs
        text = finish_lottie(docs[rel], conv, embed, used)
        write((APK if dest == 'apk' else SRC) / 'anim' / rel, text)
    by_name = {h + ext: data for h, (data, ext) in conv.items()}
    for name in apk_imgs:
        write(APK / 'anim/img' / name, by_name[name])
    for name in src_imgs - apk_imgs:         # APK 에 있는 그림은 내려받기에 다시 넣지 않는다
        write(SRC / 'anim/img' / name, by_name[name])
    index['bundles'] = {rel: dest for rel, dest in plan if dest != 'apk'}
    write(APK / 'anim/index.json', json.dumps(index, ensure_ascii=False, separators=(',', ':')))
    # 2. 05_개발전달 그림 · 데이터
    d05 = pkg / '05_개발전달'
    for d in [APK / p for p in ('assets', 'out', 'docs', 'proto')] + [SRC / 'art']:
        if d.exists():
            shutil.rmtree(d)
    todo = []
    placed = {}
    for f in sorted(d05.rglob('*')):
        if not f.is_file() or f.name.endswith('.md'):
            continue
        rel = f.relative_to(d05).as_posix()
        dest = art_dest(rel)
        if dest is None:
            continue
        placed[rel] = dest
        ext = f.suffix.lower()
        if ext in ('.png', '.jpg', '.jpeg'):
            todo.append((str(f), 'photo' if ext != '.png' else 'art'))
    with cf.ProcessPoolExecutor(jobs) as ex:
        done = dict(ex.map(_convert_art, todo, chunksize=4))
    for rel, dest in placed.items():
        src = d05 / rel
        base = (APK if dest == 'apk' else SRC / 'art')
        if str(src) in done:
            data, ext = done[str(src)]
            out_rel = rel[: -len(src.suffix)] + ext
        else:
            data, out_rel = src.read_bytes(), rel
        write(base / out_rel, data)
    art_bundles = {rel: dest for rel, dest in placed.items() if dest != 'apk'}
    write(SRC / 'art_bundles.json', json.dumps(art_bundles, ensure_ascii=False, indent=0, sort_keys=True))
    # 3. 꾸미기 소품 그림(proto/pupdress_assets.js 안 data URI) → proto/pupdress/<이름>.png
    js = (d05 / 'proto/pupdress_assets.js').read_text(encoding='utf-8')
    blob = json.loads(js[js.index('{'): js.rindex('}') + 1])
    for name, img in blob.get('images', {}).items():
        raw = base64.b64decode(img['p'].split(',', 1)[1])
        data, ext = webp_image(raw, 'lottie')
        write(APK / f'proto/pupdress/{name}{ext}', data)
    # 4. 소리 — 출시판 65개를 res/raw 에 이름 그대로(같은 이름 5개는 출시판으로 바꾼다)
    snd = pkg / '04_소리/출시판'
    for f in sorted((snd / 'sfx').glob('*.ogg')) + sorted((snd / 'bgm').glob('*.ogg')):
        shutil.copyfile(f, RAW / f.name)
    (SRC / 'sound').mkdir(parents=True, exist_ok=True)
    shutil.copyfile(snd / 'manifest.json', SRC / 'sound/manifest.json')
    shutil.copyfile(d05 / 'docs/pup14/sound_motion/cues.json', SRC / 'sound/cues.json')
    # 5. 줄인 로티 목록(검사용) — 납품 manifest 의 동작 · 단계 · 상태 · 파일 · marker 만
    trim = []
    for a in man['actions']:
        trim.append({'id': a['id'], 'stages': a['stages'], 'levels': [
            {'level': l['level'], 'status': l.get('status'), 'file': l['file'],
             'markers': [m['cm'] for m in l.get('markers', [])],
             'persona': {k: {'file': v['file'], 'kind': v['kind'], 'speed': v['speed']} for k, v in (l.get('persona') or {}).items()}}
            for l in a['levels']]})
    write(SRC / 'anim/manifest.json', json.dumps({'actions': trim, 'fx': [f['name'] for f in man['fx']]},
                                                 ensure_ascii=False, separators=(',', ':')))
    write(SRC / 'VERSION', '1\n')
    cmd_sizes()


# ── 보충 납품(2026-12-08) ─────────────────────────────────────────────
# 05_개발전달과 같은 상대 경로. 처음 맞는 규칙이 이긴다(값은 ART_RULES 와 같은 뜻, 'apk_dress' 는 APK 꾸미기 소품 그림).
SUPP_RULES: list[tuple[str, str | None]] = [
    ('*.md', None),
    # 내 색(리본 · 소품 색) — 로티 refId 그림 바꾸기 · 정지 그림. 파랑(BLUE)은 기본 그림 그대로라 정지 그림을 넣지 않는다
    ('assets/pup/p14/mycolor/lottie_refids.json', 'apk'),
    ('assets/pup/p14/mycolor/rig/lv2_*', 'apk'),
    ('assets/pup/p14/mycolor/still/p*_1_blue.png', None),
    ('assets/pup/p14/mycolor/still/p2_1_*', 'apk'),
    ('assets/pup/p14/mycolor/still/lv*', None),   # 앱이 쓰지 않는 다른 자세(원본은 납품 묶음에)
    ('assets/pup/p14/mycolor/mask/*', None),      # 색 입힌 그림이 이미 와서 앱은 마스크를 쓰지 않는다
    ('assets/pup/st/p1_1.png', 'apk'), ('assets/pup/st/p2_1.png', 'apk'),
    # 방 색 — 1 · 2단계는 APK, 3 ~ 7단계는 그 단계 묶음. 마스크는 쓰지 않는다(구운 판이 왔다)
    ('assets/pup/p14/roomcolor/room1_*', 'apk'), ('assets/pup/p14/roomcolor/room2_*', 'apk'),
    ('assets/pup/p14/roomcolor/theme_values.json', 'apk'),
    ('assets/pup/p14/roomcolor/mask/*', None),
]
for _k in range(3, 8):
    SUPP_RULES += [(f'assets/pup/p14/mycolor/rig/lv{_k}_*', f'lv{_k}'), (f'assets/pup/p14/mycolor/still/p{_k}_1_*', f'lv{_k}'),
                   (f'assets/pup/st/p{_k}_1.png', f'lv{_k}'), (f'assets/pup/p14/roomcolor/room{_k}_*', f'lv{_k}')]
SUPP_RULES += [
    ('assets/pup/p14/persona/tile/*', 'apk'), ('assets/pup/p14/start/*', 'apk'), ('assets/pup/p14/icon/*', 'apk'),
    ('assets/pup/p14/newitems/*', 'apk'), ('assets/pup/p14/act/*', 'apk'), ('assets/pup/p14_ext/*', 'apk'),
    ('out/pupF_deco/*', 'apk'), ('out/pup_lines_*.json', 'apk'), ('docs/pup14/theme_action/lines_*.json', 'apk'),
    ('proto/pupdress_config.json', 'apk'), ('proto/pupdress/*', 'apk'),
    ('*', None),
]


def supp_dest(rel: str) -> str | None:
    for pat, dest in SUPP_RULES:
        if fnmatch.fnmatchcase(rel, pat):
            return dest
    return None


def cmd_supplement(root: Path, jobs: int):
    """보충 납품을 덮어 넣는다: 그림(webp 로) · 데이터 · 성격 대기 로티(idle_p) · index.json · 묶음 목록."""
    todo, placed = [], {}
    for f in sorted(root.rglob('*')):
        if not f.is_file():
            continue
        rel = f.relative_to(root).as_posix()
        if rel.startswith('_작업/') or rel.startswith('anim/'):
            continue
        dest = supp_dest(rel)
        if dest is None:
            continue
        placed[rel] = dest
        ext = f.suffix.lower()
        if ext in ('.png', '.jpg', '.jpeg', '.webp'):
            todo.append((str(f), 'photo' if ext in ('.jpg', '.jpeg') else 'art'))
    with cf.ProcessPoolExecutor(jobs) as ex:
        done = dict(ex.map(_convert_art, todo, chunksize=2))
    art = json.loads((SRC / 'art_bundles.json').read_text(encoding='utf-8'))
    for rel, dest in placed.items():
        src = root / rel
        if str(src) in done:
            data, ext = done[str(src)]
            if src.suffix.lower() == '.webp':
                ext = '.webp'          # 이미 webp — 줄지 않으면 원본 그대로
            out_rel = rel[: -len(src.suffix)] + ext
        else:
            data, out_rel = src.read_bytes(), rel
        base = APK if dest == 'apk' else SRC / 'art'
        # 같은 이름의 예전 판(다른 확장자)을 지운다 — PupAssetStore 는 .webp 를 먼저 연다
        target = base / out_rel
        if target.parent.exists():
            for old in target.parent.glob(target.stem + '.*'):
                if old.name != target.name and old.suffix.lower() in ('.png', '.jpg', '.webp'):
                    old.unlink()
        write(target, data)
        if dest != 'apk':
            art[rel] = dest
    write(SRC / 'art_bundles.json', json.dumps(art, ensure_ascii=False, indent=0, sort_keys=True))
    # 성격 대기 로티(idle_p) — 그림은 그 단계 idle_loop 와 같다(새 그림 없음). 성격 묶음 persona_lv<N>_<성격> 으로
    index = json.loads((APK / 'anim/index.json').read_text(encoding='utf-8'))
    man = json.loads((SRC / 'anim/manifest.json').read_text(encoding='utf-8'))
    idle = index['actions']['idle_loop']['lv']
    man_idle = next(a for a in man['actions'] if a['id'] == 'idle_loop')
    have_img = {p.name for d in (APK / 'anim/img', SRC / 'anim/img') for p in d.glob('*')}
    n = 0
    for f in sorted((root / 'anim/lottie').glob('lv*/persona/idle_p_*.json')):
        rel = f.relative_to(root / 'anim').as_posix()
        lv = int(rel.split('/')[1][2:])
        who = f.stem.split('_')[-1].upper()
        doc = json.loads(f.read_text(encoding='utf-8'))
        for a in doc.get('assets', []):
            if a.get('p') and 'layers' not in a:
                assert a.get('u') == 'img/' and a['p'] in have_img, (rel, a.get('p'))
        write(SRC / 'anim' / rel, json.dumps(doc, ensure_ascii=False, separators=(',', ':')))
        idle[str(lv)].setdefault('p', {}).setdefault(who, {'f': None, 's': 1.0})['f'] = rel
        index['bundles'][rel] = f'persona_lv{lv}_{who}'
        for l in man_idle['levels']:
            if l['level'] == lv and who in (l.get('persona') or {}):
                l['persona'][who].update({'file': rel, 'kind': 'idle_p'})
        n += 1
    write(APK / 'anim/index.json', json.dumps(index, ensure_ascii=False, separators=(',', ':')))
    write(SRC / 'anim/manifest.json', json.dumps(man, ensure_ascii=False, separators=(',', ':')))
    print(f'supplement: {len(placed)} files ({sum(1 for d in placed.values() if d == "apk")} in APK), idle_p {n}')
    cmd_sizes()


# ── 내려받기 묶음 ─────────────────────────────────────────────────────

def bundle_files() -> dict[str, list[str]]:
    """묶음 이름 → 묶음 안 상대 경로(앱이 PupAssetStore.open 으로 여는 경로 그대로)."""
    index = json.loads((APK / 'anim/index.json').read_text(encoding='utf-8'))
    out: dict[str, set] = {}
    for rel, dest in index['bundles'].items():
        out.setdefault(dest, set()).add('anim/' + rel)
    # 로티가 가리키는 그림 — APK 에 없는 것만
    apk_img = {p.name for p in (APK / 'anim/img').glob('*')}
    for dest, rels in list(out.items()):
        imgs = set()
        for rel in rels:
            doc = json.loads((SRC / rel).read_text(encoding='utf-8'))
            for a in doc.get('assets', []):
                if a.get('u') == 'img/' and a.get('p') and a['p'] not in apk_img:
                    imgs.add('anim/img/' + a['p'])
        rels |= imgs
    art = json.loads((SRC / 'art_bundles.json').read_text(encoding='utf-8'))
    have = {p.relative_to(SRC / 'art').as_posix() for p in (SRC / 'art').rglob('*') if p.is_file()}
    for rel, dest in art.items():
        stem = rel.rsplit('.', 1)[0]
        cand = [h for h in (rel, stem + '.webp') if h in have]
        if cand:
            out.setdefault(dest, set()).add(cand[0])
    return {k: sorted(v) for k, v in sorted(out.items())}


def src_path(rel: str) -> Path:
    return SRC / rel if rel.startswith('anim/') else SRC / 'art' / rel


def cmd_bundles(out: Path, version: int | None):
    version = version or int((SRC / 'VERSION').read_text().strip())
    vdir = out / f'v{version}'
    vdir.mkdir(parents=True, exist_ok=True)
    entries = []
    for name, rels in bundle_files().items():
        zp = vdir / f'{name}.zip'
        with zipfile.ZipFile(zp, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
            for rel in rels:
                zi = zipfile.ZipInfo(rel, date_time=(2026, 12, 4, 0, 0, 0))   # 같은 원본이면 같은 zip(같은 sha256)
                zi.compress_type = zipfile.ZIP_DEFLATED
                zi.external_attr = 0o644 << 16
                z.writestr(zi, src_path(rel).read_bytes())
        data = zp.read_bytes()
        assert len(data) < 50 * 1024 * 1024, (name, len(data))
        entries.append({'name': name, 'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest(), 'files': rels})
        print(f'{name:24s} {len(rels):4d} files {len(data):>11,d} bytes')
    man = {'version': version, 'bundles': entries}
    (vdir / 'manifest.json').write_text(json.dumps(man, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
    print(f'total {sum(e["bytes"] for e in entries):,d} bytes in {len(entries)} bundles → {vdir}')


def cmd_sizes():
    def du(p: Path):
        return sum(f.stat().st_size for f in p.rglob('*') if f.is_file()) if p.exists() else 0
    lot = sum(f.stat().st_size for s in APK_STAGES for f in (APK / f'anim/lottie/lv{s}').glob('*.json'))
    img = du(APK / 'anim/img')
    print(f'APK pup14 total {du(APK):,d} | lottie lv1-2 json {lot:,d} + shared images {img:,d} = {lot + img:,d} '
          f'| fx {du(APK / "anim/fx"):,d} | art {du(APK) - du(APK / "anim"):,d}')
    print(f'design/pup14 total {du(SRC):,d} (anim {du(SRC / "anim"):,d}, art {du(SRC / "art"):,d})')


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest='cmd', required=True)
    a = sub.add_parser('import'); a.add_argument('--pkg', required=True, type=Path); a.add_argument('--jobs', type=int, default=os.cpu_count())
    b = sub.add_parser('bundles'); b.add_argument('--out', required=True, type=Path); b.add_argument('--version', type=int)
    c = sub.add_parser('supplement'); c.add_argument('--dir', required=True, type=Path); c.add_argument('--jobs', type=int, default=os.cpu_count())
    sub.add_parser('sizes')
    sub.add_parser('list')
    args = ap.parse_args()
    if args.cmd == 'import':
        cmd_import(args.pkg, args.jobs)
    elif args.cmd == 'supplement':
        cmd_supplement(args.dir, args.jobs)
    elif args.cmd == 'bundles':
        cmd_bundles(args.out, args.version)
    elif args.cmd == 'list':
        for k, v in bundle_files().items():
            print(k, len(v))
    else:
        cmd_sizes()


if __name__ == '__main__':
    sys.exit(main())
