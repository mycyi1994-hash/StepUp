# 시안 6 을 안드로이드 런처 아이콘으로(2026-12-02 사용자 "6번 폰 아이콘으로" → "U 가 색이 더 진하잖아 · 검은 배경으로")
# 적응형 아이콘: 바탕 그림(그라데이션 + 빛) + 앞그림(스댕이 + 로고, 가운데 66/108 안). 예전 기기용 mipmap PNG 도 같은 그림.
from PIL import Image, ImageDraw, ImageFilter
R='app/src/main/res/'; D=R+'drawable-nodpi/'
S=432   # 108dp @ xxxhdpi
BLUE=(17,102,255); DEEP=(10,40,140)
def bg(n):
  # 검은 바탕 + 스댕이 뒤 옅은 파란 빛
  im=Image.new('RGBA',(n,n),(0,0,0,255)); gl=Image.new('RGBA',(n,n))
  ImageDraw.Draw(gl).ellipse((n*0.22,n*0.14,n*0.78,n*0.66),fill=(20,80,232,90))
  return Image.alpha_composite(im,gl.filter(ImageFilter.GaussianBlur(n*0.12)))
def fit(path,w):
  im=Image.open(path).convert('RGBA'); return im.resize((w,int(im.height*w/im.width)),Image.LANCZOS)
def fg(n):
  im=Image.new('RGBA',(n,n),(0,0,0,0)); k=n/S
  p=fit(D+'edition_pup_pro.webp',int(190*k)); im.alpha_composite(p,(int((n-p.width)/2+4*k),int(92*k)))
  lg=fit(D+'logo_wordmark_on_dark.png',int(150*k)); im.alpha_composite(lg,(int((n-lg.width)/2),int(300*k)))
  return im
B=bg(S); F=fg(S)
B.convert('RGB').save(D+'ic_launcher_background_art.png')
F.save(D+'ic_launcher_foreground.png')
full=Image.alpha_composite(B,F)
for d,px in {'mdpi':48,'hdpi':72,'xhdpi':96,'xxhdpi':144,'xxxhdpi':192}.items():
  # 예전 런처: 108 중 가운데 72 를 보인다
  c=full.crop((S*18//108,S*18//108,S*90//108,S*90//108)).resize((px,px),Image.LANCZOS)
  sq=Image.new('L',(px,px),0); ImageDraw.Draw(sq).rounded_rectangle((0,0,px-1,px-1),radius=px*0.2,fill=255)
  o=Image.new('RGBA',(px,px),(0,0,0,0)); o.paste(c,(0,0),sq); o.save(f'{R}mipmap-{d}/ic_launcher.png')
  ci=Image.new('L',(px,px),0); ImageDraw.Draw(ci).ellipse((0,0,px-1,px-1),fill=255)
  o=Image.new('RGBA',(px,px),(0,0,0,0)); o.paste(c,(0,0),ci); o.save(f'{R}mipmap-{d}/ic_launcher_round.png')
# 미리보기: 동그라미 · 둥근 네모 · 물방울
pv=Image.new('RGB',(3*220+40,240),(245,246,250))
for i,shape in enumerate(['circle','squircle','drop']):
  c=full.crop((S*18//108,S*18//108,S*90//108,S*90//108)).resize((200,200),Image.LANCZOS)
  m=Image.new('L',(200,200),0); dr=ImageDraw.Draw(m)
  if shape=='circle': dr.ellipse((0,0,199,199),fill=255)
  elif shape=='squircle': dr.rounded_rectangle((0,0,199,199),radius=60,fill=255)
  else: dr.rounded_rectangle((0,0,199,199),radius=100,fill=255); dr.rectangle((100,100,199,199),fill=255)
  pv.paste(c,(20+i*220,20),m)
pv.save('design/store-2026-12/icons/launcher-preview.png')

# 스토어 512: 같은 그림(가운데 72/108)
full.crop((S*18//108,S*18//108,S*90//108,S*90//108)).resize((512,512),Image.LANCZOS).convert('RGB').save('design/store-2026-12/app-icon-512.png')
