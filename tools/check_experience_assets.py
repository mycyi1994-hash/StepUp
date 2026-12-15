"""Checks the shipped sounds (2026-11-26 sheet), localization parity, font binaries and attribution."""
from pathlib import Path
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
RES = ROOT / 'app/src/main/res'

def webp_has_alpha(head: bytes) -> bool:
    if head[:4] != b'RIFF' or head[8:12] != b'WEBP':
        return False
    if head[12:16] == b'VP8X':
        return bool(head[20] & 0x10)
    if head[12:16] == b'VP8L':
        # Lossless WebP stores the alpha flag in bit 28 of its image header.
        return head[20] == 0x2f and bool(int.from_bytes(head[21:25], 'little') & (1 << 28))
    return False
# 효과음 · 배경음(2026-11-26 배치표 — design/sound-2026-11-26/sounds.csv): 목록의 파일은 모두 앱에, 앱에는 목록의 파일만.
import csv
with open(ROOT / 'design/sound-2026-11-26/sounds.csv', encoding='utf-8-sig') as f:
    listed = {row['파일'] for row in csv.DictReader(f)}
assert len(listed) == 65, len(listed)
# 스댕이 키우기 소리 출시판(2026-12-04 — design/pup14/sound/manifest.json 65개, tools/check_pup_assets.py 가 큐 표와 맞대어 본다).
# 배경음 넷 · sfx_pup_tap 은 두 목록에 같은 이름으로 있고 파일은 출시판이다.
import json
pup_sound = json.loads((ROOT / 'design/pup14/sound/manifest.json').read_text(encoding='utf-8'))
pup_release = {f['name'] for c in pup_sound['cues'] for f in c['files']} | {b['name'] for b in pup_sound['bgm']}
assert len(pup_release) == 65, len(pup_release)
packaged = {p.stem: p for p in (RES / 'raw').iterdir()}
assert set(packaged) == listed | pup_release, (sorted((listed | pup_release) - set(packaged)), sorted(set(packaged) - listed - pup_release))
for name, path in packaged.items():
    assert path.suffix == '.ogg' and path.read_bytes()[:4] == b'OggS', name
# 앱 코드가 부르는 소리 이름은 모두 목록에 있다
code = (ROOT / 'app/src/main/java/com/stepup/android/ui/experience/ExperienceFeedback.kt').read_text(encoding='utf-8')
code += (ROOT / 'app/src/main/java/com/stepup/android/service/RunSounds.kt').read_text(encoding='utf-8')
import re
used = set(re.findall(r'R\.raw\.(\w+)', code))
assert used <= listed, sorted(used - listed)
assert listed - used == set(), sorted(listed - used)
base = {node.attrib['name'] for node in ET.parse(RES / 'values/experience.xml').getroot()}
for locale in ['values-ko', 'values-ja', 'values-zh']:
    assert {node.attrib['name'] for node in ET.parse(RES / locale / 'experience.xml').getroot()} == base
for font in (RES / 'font').glob('*.ttf'):
    assert font.read_bytes()[:4] == b'\x00\x01\x00\x00', font.name
for family in ['Paperlogy', 'SairaCondensed', 'Barlow']:
    assert 'SIL OPEN FONT LICENSE' in (ROOT / f'app/src/main/assets/licenses/{family}-OFL.txt').read_text()

from PIL import Image
for path in (RES / 'drawable-nodpi').glob('sneaker_*.webp'):
    assert webp_has_alpha(path.read_bytes()[:30]), path.name
assert len(list((RES / 'drawable-nodpi').glob('sneaker_*.webp'))) == 52
for name in ('home_banner_blue_night.png', 'home_banner_dawn.png'):
    with Image.open(RES / 'drawable-nodpi' / name) as im:
        assert im.width >= 1500 and 1.8 <= im.width / im.height <= 2.2, name
assert not list((RES / 'drawable-nodpi').glob('avatar_*'))
assert not list((RES / 'drawable-nodpi').glob('outfit_*'))
assert not list((RES / 'drawable-nodpi').glob('run_frame_*'))
assert not list((RES / 'drawable-nodpi').glob('scene_*'))
# 신발 등급 프레임 v8 — 보이는 갈래 여섯(domain/ShoeTier.kt). 레드라인 · 피니시는 새 도감 레전더리의 시리즈 그림일 뿐
# 서버 등급 · 확률은 넷 그대로다(2026-09-28 신발 화면 확정안). tools/build_shoe_grade_frames.py
grade = {p.stem: p for p in (RES / 'drawable-nodpi').glob('shoe_grade_*.webp')}
tiers = ('common', 'rare', 'epic', 'legendary', 'redline', 'finish')
expected = {f'shoe_grade_{t}_{layer}' for t in tiers for layer in ('back', 'back_small', 'frame', 'frame_small')}
expected |= {f'shoe_grade_{t}_{layer}' for t in tiers if t != 'common' for layer in ('front', 'front_small')}
assert set(grade) == expected, sorted(set(grade) ^ expected)
for stem, path in grade.items():
    assert webp_has_alpha(path.read_bytes()[:30]), stem
    with Image.open(path) as im:
        assert im.size == ((440, 418) if stem.endswith('_small') else (880, 836)), (stem, im.size)
print('PASS: existing sound/font/localization checks; 52 alpha shoe assets; 2 independent landscape banners; '
      'retired images absent; 34 grade-frame layers (2x and 1x) for the six visual tiers')
