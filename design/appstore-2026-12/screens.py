# App Store 아이폰 스크린샷 1290×2796 — 안드로이드 Robolectric 캡처(build/shots)로 만든 임시본. iOS 캡처(ios-shots)가 나오면 그것으로 바꾼다
from PIL import Image, ImageDraw, ImageFont, ImageFilter
import os
import sys
ROOT=sys.argv[1] if len(sys.argv)>1 else '.'
R=ROOT+'/app/src/main/res/'; SH=ROOT+'/build/shots/'; OUT='design/appstore-2026-12/'
# 한글 · 영문은 앱 글꼴 Paperlogy, 일본어 · 중국어는 Paperlogy 에 없는 한자가 있어 WenQuanYi Zen Hei
def font(w,s,lang='ko'):
  if lang in ('ja','zh'): return ImageFont.truetype('/usr/share/fonts/truetype/wqy/wqy-zenhei.ttc',s)
  return ImageFont.truetype(R+f'font/paperlogy_{w}.ttf',s)
SHOTS=[
 ('H_home-01_main_light.png', {'ko':'오늘 달릴 이유가 한눈에','en':'Your day at a glance','ja':'今日走る理由がひと目で','zh':'今天的跑步一目了然'}),
 ('R3_혼자러닝_달리는중_light.png', {'ko':'누르자마자 기록되는 러닝','en':'Recording starts the moment you tap','ja':'タップした瞬間から記録','zh':'点击开始立即记录'}),
 ('T06_크루_light.png', {'ko':'크루와 함께, 만나서 또는 랜선으로','en':'Run with your crew, in person or remotely','ja':'クルーと一緒に、集まってもオンラインでも','zh':'和跑团一起，线下或线上'}),
 ('C_meet-09_room_joined_light.png', {'ko':'정한 곳, 정한 시각에 다 같이 출발','en':'Meet up and start together','ja':'決めた場所と時刻に一斉スタート','zh':'约定地点与时间，一起出发'}),
 ('SHOES_A_01_mine_light_393.png', {'ko':'달린 만큼 자라는 내 러닝화','en':'Shoes that grow as you run','ja':'走った分だけ育つシューズ','zh':'跑得越多，跑鞋越强'}),
 ('SHOEB_14l_result_legendary_light_393.png', {'ko':'무료 뽑기로 새 신발을','en':'Get new shoes from free draws','ja':'無料ガチャで新しいシューズを','zh':'免费抽取新跑鞋'}),
 ('02_자유러닝결과_light.png', {'ko':'기록과 보상은 서버가 확인해요','en':'Every run and reward verified','ja':'記録と報酬はサーバーが確認','zh':'记录与奖励由服务器核对'}),
]
W,H=1290,2796  # App Store 6.9형 아이폰
top=(7,11,20); bot=(17,64,190)
g=Image.new('RGB',(1,H))
for y in range(H):
  t=(y/H)**1.1; g.putpixel((0,y),tuple(int(top[i]*(1-t)+bot[i]*t) for i in range(3)))
BASE=g.resize((W,H)).convert('RGBA')
def wrap(d,text,f,maxw):
  words=text.split(' '); lines=['']
  for w in words:
    t=(lines[-1]+' '+w).strip()
    if d.textlength(t,font=f)<=maxw: lines[-1]=t
    else: lines.append(w)
  return lines
for lang in ['ko','en','ja','zh']:
  for n,(f,cap) in enumerate(SHOTS,1):
    im=BASE.copy(); d=ImageDraw.Draw(im); ft=font('8extrabold',88,lang)
    lines=wrap(d,cap[lang],ft,W-140) if lang in('ko','en') else ([cap[lang]] if d.textlength(cap[lang],font=ft)<=W-140 else [cap[lang][:len(cap[lang])//2],cap[lang][len(cap[lang])//2:]])
    y=180
    for l in lines:
      d.text(((W-d.textlength(l,font=ft))/2,y),l,font=ft,fill='white',stroke_width=2 if lang in ('ja','zh') else 0,stroke_fill='white'); y+=112
    sc=Image.open(SH+f).convert('RGBA')
    sw=1010; sh=int(sc.height*sw/sc.width); sc=sc.resize((sw,sh),Image.LANCZOS)
    top_y=y+50; vis=H-top_y+40
    sc=sc.crop((0,0,sw,min(sh,vis)))
    m=Image.new('L',sc.size,0); ImageDraw.Draw(m).rounded_rectangle((0,0,sc.width,sc.height+60),radius=56,fill=255)
    sd=Image.new('RGBA',(W,H)); ImageDraw.Draw(sd).rounded_rectangle(((W-sw)//2,top_y+12,(W+sw)//2,H+60),radius=56,fill=(0,0,0,110))
    im=Image.alpha_composite(im,sd.filter(ImageFilter.GaussianBlur(24)))
    im.paste(sc,((W-sw)//2,top_y),m)
    os.makedirs(OUT+'screens',exist_ok=True)
    im.convert('RGB').save(f'{OUT}screens/{lang}_{n}.png')
print('ok')
