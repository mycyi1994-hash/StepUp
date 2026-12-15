from PIL import Image, ImageDraw, ImageFont, ImageFilter
R='app/src/main/res/'; D=R+'drawable-nodpi/'
S='design/store-2026-12'
# 한글 · 영문은 앱 글꼴 Paperlogy, 일본어 · 중국어는 Paperlogy 에 없는 한자가 있어 WenQuanYi Zen Hei
def font(w,s,lang='ko'):
  if lang in ('ja','zh'): return ImageFont.truetype('/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc',s)
  return ImageFont.truetype(R+f'font/paperlogy_{w}.ttf',s)
TXT={'ko':('혼자 말고 같이,','함께 달리는 러닝 크루'),'en':('Run together,','not alone.'),'ja':('ひとりじゃなく、','みんなで走ろう'),'zh':('不再一个人跑，','和跑团一起出发')}
W,H=1024,500
top=(7,11,20); bot=(17,64,190)
g=Image.new('RGB',(1,H))
for y in range(H):
  t=(y/H)**1.2; g.putpixel((0,y),tuple(int(top[i]*(1-t)+bot[i]*t) for i in range(3)))
base=g.resize((W,H)).convert('RGBA')
ov=Image.new('RGBA',(W,H)); od=ImageDraw.Draw(ov)
for k in range(5): od.arc((380-k*60,260-k*30,1500+k*60,900+k*30),180,300,fill=(255,255,255,40),width=5)
base=Image.alpha_composite(base,ov)
gl=Image.new('RGBA',(W,H)); ImageDraw.Draw(gl).ellipse((560,40,1000,480),fill=(61,116,250,120)); base=Image.alpha_composite(base,gl.filter(ImageFilter.GaussianBlur(70)))
def shoe(f,s,rot):
  sh=Image.open(D+f).convert('RGBA'); sh.thumbnail((s,s)); return sh.rotate(rot,expand=True,resample=Image.BICUBIC)
for lang,(l1,l2) in TXT.items():
  im=base.copy()
  im.alpha_composite(shoe('shoe_1201.webp',190,10),(800,250))
  im.alpha_composite(shoe('shoe_1301.webp',210,-4),(790,330))
  pup=Image.open(D+'edition_pup_pro.webp').convert('RGBA'); pup.thumbnail((420,420))
  im.alpha_composite(pup,(500,50))
  logo=Image.open(D+'logo_wordmark_white.png').convert('RGBA'); logo.thumbnail((280,56))
  im.alpha_composite(logo,(64,110))
  d=ImageDraw.Draw(im); f1=font('8extrabold',54,lang)
  sw=2 if lang in ('ja','zh') else 0
  d.text((64,205),l1,font=f1,fill='white',stroke_width=sw,stroke_fill='white'); d.text((64,275),l2,font=f1,fill=(150,188,255),stroke_width=sw,stroke_fill=(150,188,255))
  im.convert('RGB').save(f'{S}/feature_{lang}.png')
