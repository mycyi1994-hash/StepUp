# 앱 아이콘 시안 6 (2026-12-02) — 1~3 글자 · 신발, 4~6 스댕이. 512×512 꽉 찬 정사각형(Play 가 모서리를 깎는다)
from PIL import Image, ImageDraw, ImageFont, ImageFilter
R='app/src/main/res/'; D=R+'drawable-nodpi/'; OUT='design/store-2026-12/icons/'
N=512
def grad(c1,c2,diag=True):
  g=Image.new('RGB',(N,N)); px=g.load()
  for y in range(N):
    for x in range(N):
      t=((x+y)/(2*N)) if diag else y/N
      px[x,y]=tuple(int(c1[i]*(1-t)+c2[i]*t) for i in range(3))
  return g.convert('RGBA')
def glow(im,box,col,r):
  gl=Image.new('RGBA',(N,N)); ImageDraw.Draw(gl).ellipse(box,fill=col); return Image.alpha_composite(im,gl.filter(ImageFilter.GaussianBlur(r)))
def fit(path,w):
  im=Image.open(path).convert('RGBA'); h=int(im.height*w/im.width); return im.resize((w,h),Image.LANCZOS)
NAVY=(7,11,20); BLUE=(17,102,255); DEEP=(10,40,140); SKY=(120,190,255)
saira=lambda s: ImageFont.truetype(R+'font/saira_condensed_semibold.ttf',s)
# 1 파란 면 + 흰 로고
im=grad(BLUE,DEEP); im=glow(im,(60,60,450,450),(255,255,255,40),80)
lg=fit(D+'logo_wordmark_white.png',400); im.alpha_composite(lg,((N-lg.width)//2,(N-lg.height)//2)); im.convert('RGB').save(OUT+'1.png')
# 2 남색 + S↑ 모노그램
im=grad(NAVY,(12,28,70)); im=glow(im,(120,120,400,400),(61,116,250,140),70); d=ImageDraw.Draw(im)
f=saira(380); d.text((N//2-30,N//2+10),'S',font=f,fill='white',anchor='mm')
d.polygon([(360,120),(430,215),(385,215),(385,330),(335,330),(335,215),(290,215)],fill=(61,140,255))
im.convert('RGB').save(OUT+'2.png')
# 3 파란 면 + 러닝화(가운데) + 뒤로 흐르는 속도선 + 위 화살표
im=grad((40,120,255),DEEP); im=glow(im,(70,110,450,450),(255,255,255,70),90); d=ImageDraw.Draw(im)
for k,(y,l) in enumerate([(250,150),(290,200),(330,130)]): d.rounded_rectangle((40,y,40+l,y+14),radius=7,fill=(255,255,255,140))
sh=fit(D+'shoe_1301.webp',380).rotate(10,expand=True,resample=Image.BICUBIC); im.alpha_composite(sh,((N-sh.width)//2+40,(N-sh.height)//2+40))
d=ImageDraw.Draw(im); d.polygon([(330,60),(400,145),(358,145),(358,200),(302,200),(302,145),(260,145)],fill='white')
im.convert('RGB').save(OUT+'3.png')
# 4 하늘색 + 달리는 스댕이
im=grad((170,215,255),(60,140,255),False); im=glow(im,(70,90,440,460),(255,255,255,120),70)
p=fit(D+'edition_pup_pro.webp',440); im.alpha_composite(p,((N-p.width)//2+6,(N-p.height)//2+10)); im.convert('RGB').save(OUT+'4.png')
# 5 남색 + 스댕이 크게(몸은 아래로 나감)
im=grad(NAVY,(17,64,190),False); im=glow(im,(40,40,470,470),(61,116,250,150),80)
p=fit(D+'edition_pup_pro.webp',720); im.alpha_composite(p,((N-p.width)//2+20,40)); im.convert('RGB').save(OUT+'5.png')
# 6 파란 면 + 스댕이 + 아래 로고
im=grad(BLUE,DEEP); im=glow(im,(80,30,440,390),(255,255,255,70),70)
p=fit(D+'edition_pup_pro.webp',350); im.alpha_composite(p,((N-p.width)//2+6,22))
lg=fit(D+'logo_wordmark_white.png',300); im.alpha_composite(lg,((N-lg.width)//2,420)); im.convert('RGB').save(OUT+'6.png')
# 미리보기: Play 가 깎는 둥근 모양 + 홈 화면 크기
sheet=Image.new('RGB',(6*300+70,420),(245,246,250)); d=ImageDraw.Draw(sheet)
mk=Image.new('L',(260,260),0); ImageDraw.Draw(mk).rounded_rectangle((0,0,259,259),radius=58,fill=255)
mk2=Image.new('L',(64,64),0); ImageDraw.Draw(mk2).ellipse((0,0,63,63),fill=255)
lab=ImageFont.truetype(R+'font/paperlogy_7bold.ttf',26)
for k in range(6):
  ic=Image.open(f'{OUT}{k+1}.png').convert('RGB')
  x=20+k*300; sheet.paste(ic.resize((260,260),Image.LANCZOS),(x,20),mk)
  sheet.paste(ic.resize((64,64),Image.LANCZOS),(x+98,300),mk2)
  d.text((x+130,390),f'{k+1}',font=lab,fill=(20,20,40),anchor='mm')
sheet.save(OUT+'preview.png')
