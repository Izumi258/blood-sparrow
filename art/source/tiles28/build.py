"""Rebuild from E:/AIgame with Python, Pillow, numpy. No reference pixels."""
from pathlib import Path
import json
from math import sin, cos, pi
from functools import lru_cache
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops
from mesh import write_glb

OUT = Path("assets/models/mahjong")
OUT.mkdir(parents=True, exist_ok=True)
S = 4
W,H = 120,160
navy,green,red,black = "#102843","#104736","#b01b21","#241c1f"
bone = "#f3e8cc"
rng = np.random.default_rng(28)

def xy(*p):
    return tuple(round(a*S) for a in p)

def oval(x,y,r,c,h=None):
    h = r if h is None else h
    d.ellipse(xy(x-r,y-h,x+r,y+h),fill=c)

def line(p,c,w):
    d.line(xy(*p),fill=c,width=round(w*S),joint="curve")

@lru_cache(None)
def font(sz):
    f = ImageFont.truetype("C:/Windows/Fonts/NotoSerifJP-VF.ttf",sz)
    f.set_variation_by_axes([850])
    return f

def glyph(ch,y,w,h,c):
    mask = Image.new("L",(600,600))
    ImageDraw.Draw(mask).text((15,0),ch,255,font(480),anchor="lt")
    mask = mask.crop(mask.getbbox()).resize(xy(w,h),Image.Resampling.LANCZOS)
    ink.paste(c,xy(60-w/2,y-h/2,60+w/2,y+h/2),mask)

def disc(x,y,r,c):
    oval(x,y,r,c)
    oval(x,y,r*.81,bone)
    oval(x,y,r*.71,c)
    n = 6 if r<30 else 16
    for j in range(n):
        a = 2*pi*j/n
        u,v = r*cos(a),r*sin(a)
        line([x+u*.34,y+v*.34,x+u*.61,y+v*.61],bone,r*.095)
    if r>30:
        oval(x,y,r*.48,bone)
        disc(x,y,r*.437,red)
    else:
        oval(x,y,r*.21,bone)
        oval(x,y,r*.098,c)

def bird():
    # Fan of seven eye feathers above a crane with a folded wing.
    for j in range(-3,4):
        a = j*.347
        x,y = 61+47*sin(a),75-52*cos(a)
        line([60,90,x,y],green,10)
        oval(x,y,9,green,12)
        oval(x,y,6,bone,8)
        oval(x,y,4,red if j==0 else navy,5)
    for x in (44,68):
        line([x,110,x,137,x-9,144],red,4)
    oval(58,100,36,green,19)
    line([68,110,104,94,84,91,103,78,64,91],green,6)
    line([41,110,26,98,25,77,34,70],green,16)
    line([41,110,26,98,25,77,34,70],bone,7)
    line([32,72,8,67],red,4)
    oval(30,70,10,green)
    oval(30,70,6,bone)
    oval(29,69,3,black)
    oval(33,60,6,red,4)
    for j in range(3):
        line([45+j*6,91+j*6,60+j*5,95+j*6,83,89+j*6],bone,2.8)

def bamboo(x,y,h,c,a=0):
    def pt(u,v):
        return [x+u*cos(a)-v*sin(a),y+u*sin(a)+v*cos(a)]
    line(pt(0,-h*.4)+pt(0,h*.4),c,h*.33)
    for v in (-.4,0,.4):
        line(pt(-h*.207,h*v)+pt(h*.207,h*v),c,h*.177)
    line(pt(-h*.025,-h*.39)+pt(-h*.025,h*.39),bone,h*.075)
    line(pt(-h*.14,0)+pt(h*.14,0),c,h*.17)
    line(pt(-h*.1,0)+pt(h*.1,0),bone,h*.052)

def layout(n):
    if n==1: return [(60,80)]
    if n==2: return [(60,46),(60,114)]
    if n==3: return [(29,36),(60,80),(91,124)]
    if n<=5: return [(x,y) for y in (39,121) for x in (31,89)]+([(60,80)] if n==5 else [])
    if n==6: return [(x,y) for y in (33,80,127) for x in (34,86)]
    if n==7: return [(25,24),(60,40),(95,56)]+[(x,y) for y in (92,130) for x in (40,80)]
    if n==8: return [(x,y) for y in (26,62,98,134) for x in (40,80)]
    return [(x,y) for y in (33,80,127) for x in (25,60,95)]

def paint(i):
    global ink,d
    ink = Image.new("RGBA",xy(W,H))
    d = ImageDraw.Draw(ink)
    if i<2:
        glyph("一九"[i],42,86,16 if i==0 else 54,black)
        glyph("萬",111,83,68,red)
    elif 20<=i<=26:
        if i!=24:
            glyph("東南西北白發中"[i-20],80,92 if i!=26 else 78,103 if i!=26 else 114,
                  {25:green,26:red}.get(i,black))
    else:
        pin = i<=10 or i==27
        n = 5 if i>=27 else i-(1 if pin else 10)
        points = layout(n)
        if pin:
            for j,(x,y) in enumerate(points):
                hot = i==27 or (n==3 and j==1) or (n==5 and j==4) or (n==6 and j>=2) or (n==7 and j<3) or (n==9 and 3<=j<6)
                disc(x,y,[0,48,29,22,23,21,21,16,16,16][n],red if hot else navy)
        elif n==1:
            bird()
        else:
            if n==3: points = [(60,43),(32,115),(88,115)]
            if n>=6: points = ([(60,29)] if n==7 else [])+[(x,y) for y in ((47,113) if n==6 else (77,128) if n==7 else (44,116) if n==8 else (30,80,130)) for x in ((18,46,74,102) if n==8 else (26,60,94))]
            for j,(x,y) in enumerate(points):
                hot = i==28 or (n==5 and j==4) or (n==7 and j==0) or (n==9 and j%3==1)
                a = [0,-.64,.64,0,0,.64,-.64,0][j] if n==8 else 0
                bamboo(x,y,[0,0,59,55,55,47,51,40,45,40][n],red if hot else green,a)
        assert len(points)==n
    return ink.resize((W,H),Image.Resampling.LANCZOS)

def material(back=False):
    y,x = np.mgrid[:H,:W]
    edge = np.minimum.reduce([x,y,W-1-x,H-1-y])
    v = rng.normal(0,1.9,x.shape)-11*np.exp(-edge/5)
    if back:
        # Long fine vascular bundles with short broken fibres.
        v += rng.normal(0,6,W)+5*np.sin(x*.34+np.sin(y/70)*.5)
        for _ in range(120):
            u,t = rng.integers(W),rng.integers(H)
            v[t:t+rng.integers(3,38),u] -= rng.uniform(4,23)
    return Image.fromarray(np.clip(np.array([194,133,63] if back else [236,222,190])+v[:,:,None],0,255).astype('uint8'))

def face(i):
    im = material()
    ink = paint(i)
    alpha = ink.getchannel("A")
    shade = ImageChops.offset(alpha,0,-1).filter(ImageFilter.GaussianBlur(.65))
    im.paste("#9d805b",(0,0,W,H),shade)
    im.paste(ink,(0,0),alpha)
    return im

names = ["一万","九万"]+[n+t for t in "筒索" for n in "一二三四五六七八九"]+list("东南西北白发中")+["赤五筒","赤五索","竹背","牌身","竹侧"]
images = [face(i) for i in range(29)]+[material(True),material(),material(True)]
atlas = Image.new("RGB",(1024,672))
for i,im in enumerate(images):
    atlas.paste(Image.fromarray(np.pad(np.array(im),((4,4),(4,4),(0,0)),mode="edge")),(i%8*128,i//8*168))
atlas.save(OUT/"tile28.png")
(OUT/"tile28.json").write_text(json.dumps(dict(names=names,cell=[128,168],padding=4,
    ids=[27 if i==24 else 28 if i==60 else i//4 for i in range(108)]),ensure_ascii=False,indent=2)+"\n",encoding="utf8")
write_glb(OUT)
