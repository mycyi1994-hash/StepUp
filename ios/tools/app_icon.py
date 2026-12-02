# iOS 앱 아이콘 1024(투명 없이 꽉 찬 사각형 — 모서리는 iOS 가 깎는다). 안드로이드 런처 아이콘(design/store-2026-12/icons/launcher.py,
# 시안 6 — 파란 그라데이션 + 빛 + 달리는 스댕이 + STEPUP 흰 로고)과 같은 그림을 1536 으로 다시 그려 가운데 72/108 을 1024 로.
# 돌리기: python3 ios/tools/app_icon.py (저장소 뿌리에서). 안드로이드 쪽 그림을 바꾸면 함께 돌린다.
from PIL import Image, ImageDraw, ImageFilter
D = 'app/src/main/res/drawable-nodpi/'
PUP = 'ios/StepUp/Resources/Profile/edition_pup_pro.webp'
S = 432; BLUE = (17, 102, 255); DEEP = (10, 40, 140); N = 1536

def bg(n):
    g = Image.new('RGB', (n, n)); px = g.load()
    for y in range(n):
        for x in range(n):
            t = (x + y) / (2 * n); px[x, y] = tuple(int(BLUE[i] * (1 - t) + DEEP[i] * t) for i in range(3))
    im = g.convert('RGBA'); gl = Image.new('RGBA', (n, n))
    ImageDraw.Draw(gl).ellipse((n * 0.2, n * 0.1, n * 0.8, n * 0.7), fill=(255, 255, 255, 70))
    return Image.alpha_composite(im, gl.filter(ImageFilter.GaussianBlur(n * 0.12)))

def fit(path, w):
    im = Image.open(path).convert('RGBA'); return im.resize((w, int(im.height * w / im.width)), Image.LANCZOS)

def fg(n):
    im = Image.new('RGBA', (n, n), (0, 0, 0, 0)); k = n / S
    p = fit(PUP, int(190 * k)); im.alpha_composite(p, (int((n - p.width) / 2 + 4 * k), int(92 * k)))
    lg = fit(D + 'logo_wordmark_white.png', int(150 * k)); im.alpha_composite(lg, (int((n - lg.width) / 2), int(300 * k)))
    return im

full = Image.alpha_composite(bg(N), fg(N))
icon = full.crop((N * 18 // 108, N * 18 // 108, N * 90 // 108, N * 90 // 108)).resize((1024, 1024), Image.LANCZOS).convert('RGB')
icon.save('ios/StepUp/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png')
