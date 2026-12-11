#!/usr/bin/env python3
"""Gera as imagens de compartilhamento (og.png, og-es.png, og-en.png) a partir de site/hero-frame.svg.
Uso: python3 scripts/build_og.py site PASTA_COM_FONTES_POPPINS  (precisa de pillow e cairosvg)
"""
import sys, cairosvg, io
from PIL import Image, ImageDraw, ImageFont, ImageFilter
site, fonts = sys.argv[1], sys.argv[2]
W,H=1200,630
def grad():
    im=Image.new('RGB',(W,H)); px=im.load()
    a=(10,27,51); b=(18,80,110)
    for y in range(H):
        for x in range(W):
            t=min(1,max(0,(x*0.55+y*0.9)/(W*0.55+H*0.9)))**1.6
            px[x,y]=tuple(int(a[i]+(b[i]-a[i])*t) for i in range(3))
    glow=Image.new('L',(W,H),0); ImageDraw.Draw(glow).ellipse((700,40,1200,520),fill=60)
    glow=glow.filter(ImageFilter.GaussianBlur(90))
    lime=Image.new('RGB',(W,H),(217,245,61))
    return Image.composite(lime,im,glow)
base=grad()
fr=Image.open(io.BytesIO(cairosvg.svg2png(url=f'{site}/hero-frame.svg',output_width=520))).convert('RGB')
fw,fh=fr.size
mask=Image.new('L',(fw,fh),0); ImageDraw.Draw(mask).rounded_rectangle((0,0,fw-1,fh-1),26,fill=255)
fx,fy=640,(H-fh)//2
sh=Image.new('L',(W,H),0); ImageDraw.Draw(sh).rounded_rectangle((fx+10,fy+24,fx+fw+10,fy+fh+24),30,fill=150)
sh=sh.filter(ImageFilter.GaussianBlur(24))
base=Image.composite(Image.new('RGB',(W,H),(3,10,20)),base,sh)
base.paste(fr,(fx,fy),mask)
icon=Image.open(f'{site}/icon.png').convert('RGB').resize((64,64))
im_mask=Image.new('L',(64,64),0); ImageDraw.Draw(im_mask).rounded_rectangle((0,0,63,63),15,fill=255)
F=lambda w,s: ImageFont.truetype(f'{fonts}/Poppins-{w}.ttf',s)
def make(out,l1,l2,sub,chip):
    im=base.copy(); d=ImageDraw.Draw(im)
    im.paste(icon,(70,70),im_mask); d.text((150,74),'Smashot',font=F('Bold',38),fill='white')
    big=F('ExtraBold',64); y=180
    d.text((70,y),l1,font=big,fill='white'); y+=78
    for line in l2:
        d.text((70,y),line,font=big,fill=(217,245,61)); y+=78
    y+=14
    for line in sub:
        d.text((70,y),line,font=F('Medium',25),fill=(196,208,222)); y+=36
    cf=F('Bold',17); tw=d.textlength(chip,font=cf)+16
    cx,cy=fx+fw-tw-48,fy+18
    d.rounded_rectangle((cx,cy,cx+tw+30,cy+34),17,fill=(10,27,51),outline=(217,245,61),width=2)
    d.ellipse((cx+15,cy+13,cx+23,cy+21),fill=(217,245,61)); d.text((cx+31,cy+6),chip,font=cf,fill=(217,245,61))
    im.save(out,optimize=True); print(out)
make(f'{site}/og.png','Você joga.',['O Smashot','fotografa.'],['Grátis para começar.','Sem mensalidade.'],'Golpe detectado')
make(f'{site}/og-es.png','Tú juegas.',['Smashot hace','las fotos.'],['Gratis para empezar.','Sin suscripción.'],'Golpe detectado')
make(f'{site}/og-en.png','You play.',['Smashot','shoots.'],['Free to start.','No subscription.'],'Shot detected')
