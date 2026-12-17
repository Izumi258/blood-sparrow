"""Rebuild from E:/AIgame with Python, Pillow, numpy. No reference pixels."""
from pathlib import Path
import json
from math import sin, cos, pi
from brush import glyph
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageChops
from mesh import write_glb

OUT = Path("assets/models/mahjong")
OUT.mkdir(parents=True, exist_ok=True)
S = 4
W,H = 120,160
navy,green,red,black = "#00243d","#003812","#990519","#211718"
bone = "#fffcf4"
rng = np.random.default_rng(28)

def xy(*p):
    return tuple(round(a*S) for a in p)

def oval(x,y,r,c,h=None):
    h = r if h is None else h
    d.ellipse(xy(x-r,y-h,x+r,y+h),fill=c)

def line(p,c,w):
    d.line(xy(*p),fill=c,width=round(w*S),joint="curve")

def disc(x,y,r,c):
    def dot(radius, color):
        oval(x,y,r*radius,color)
    dot(1,c)
    dot(.84,bone)
    dot(.75,c)
    if r>32:
        for j in range(24):
            a = j*pi/12
            p = []
            for b,k in [(a-.115,.59),(a,.745),(a+.115,.59),(a,.655)]:
                p.extend([x+r*k*cos(b),y+r*k*sin(b)])
            d.polygon(xy(*p),fill=bone)
        dot(.58,bone)
        disc(x,y,r*.535,red)
        return
    # Six lobed petals, each open at the central ring.
    for j in range(6):
        a = j*pi/3-pi/2
        p = []
        for b in np.linspace(-2.32,2.32,19):
            u,v = r*(.432+.19*cos(b)),r*.137*sin(b)
            p.extend([x+u*cos(a)-v*sin(a),y+u*sin(a)+v*cos(a)])
        line(p,bone,r*.095)
    dot(.222,bone)
    dot(.133,c)

def bird():
    # Peacock with a russet fan, ivory eyespots, layered wing and red feet.
    brown = "#321c17"
    fan = []
    for j in range(112):
        a = pi*j/56
        u = 1 if j%2 else 1.13
        fan.extend([60+35*u*cos(a),47+34*u*sin(a)])
    d.polygon(xy(*fan),fill=brown)
    for row,count in enumerate((2,3,4,3)):
        for j in range(count):
            x,y = 60+14*(j-(count-1)/2),27+13*row
            oval(x,y,6.2,bone)
            oval(x,y,3.8,brown)
    for x in (46,68):
        line([x,119,x,139,x-9,139,x-3,141,x-8,147],red,3)
    for j in range(5):
        x = 37+j*11
        line([x,72,x+9,105],green,11)
        line([x,72,x+9,105],bone,4)
    for j in range(4):
        line([57,110,75,95+j*6,87+j*6,78+j*13],green,6)
        line([57,110,75,95+j*6,87+j*6,78+j*13],bone,1.8)
    for j in range(4):
        line([34,95,20,98+j*8,11,107+j*7],green,7)
        line([34,95,20,98+j*8,11,107+j*7],bone,2)
    oval(58,115,28,green,13)
    oval(58,115,24,bone,9)
    line([51,118,37,104,39,91],green,13)
    line([51,118,37,104,39,91],bone,7)
    line([30,94,13,90],red,3)
    line([34,85,25,75,35,79,34,71,43,84],red,3)
    oval(39,93,10,green)
    oval(39,93,7,bone)
    oval(39,92,3,black)

def bamboo(x,y,h,c,a=0):
    def pt(u,v):
        return [x+h*(u*cos(a)-v*sin(a)),y+h*(u*sin(a)+v*cos(a))]
    def cap(u,v,r,color):
        oval(*pt(u,v),h*r,color)
    line(pt(0,-.385)+pt(0,.385),c,h*.274)
    for sign in [-1,1]:
        cap(0,sign*.403,.102,c)
        for u in (-.089,.089):
            cap(u,sign*.366,.112,c)
        line(pt(0,sign*.33)+pt(0,sign*.075),bone,h*.078)
        cap(0,sign*.343,.058,bone)
    for u in [-.09,0,.09]:
        cap(u,0,.11,c)
    for v in [-.038,.038]:
        line(pt(-.09,v)+pt(.09,v),bone,h*.036)

def layout(n):
    if n==1: return [(60,80)]
    if n==2: return [(60,46),(60,114)]
    if n==3: return [(34,35),(60,80),(86,125)]
    if n<=5: return [(x,y) for y in (39,121) for x in (34,86)]+([(60,80)] if n==5 else [])
    if n==6: return [(x,y) for y in (33,80,127) for x in (36,84)]
    if n==7: return [(27,23),(60,41),(93,59)]+[(x,y) for y in (95,132) for x in (41,79)]
    if n==8: return [(x,y) for y in (26,62,98,134) for x in (40,80)]
    return [(x,y) for y in (33,80,127) for x in (25,60,95)]

def paint(i):
    global ink,d
    ink = Image.new("RGBA",xy(W,H))
    d = ImageDraw.Draw(ink)
    if i<2:
        glyph(oval,"一九"[i],black)
        glyph(oval,"萬","#8c0513")
    elif 20<=i<=26:
        if i!=24:
            glyph(oval,"東南西北白發中"[i-20],{25:green,26:"#880316"}.get(i,black))
    else:
        pin = i<=10 or i==27
        n = 5 if i>=27 else i-(1 if pin else 10)
        points = layout(n)
        if pin:
            for j,(x,y) in enumerate(points):
                hot = i==27 or (n==3 and j==1) or (n==5 and j==4) or (n==6 and j>=2) or (n==7 and j<3) or (n==9 and 3<=j<6)
                disc(x,y,[0,51,32,23,23,23,22,17,17,17][n],"#ce1026" if i==27 else red if hot else navy)
        elif n==1:
            bird()
        else:
            if n==3: points = [(60,43),(32,115),(88,115)]
            if n>=6: points = ([(60,29)] if n==7 else [])+[(x,y) for y in ((47,113) if n==6 else (77,128) if n==7 else (44,116) if n==8 else (30,80,130)) for x in ((18,46,74,102) if n==8 else (26,60,94))]
            for j,(x,y) in enumerate(points):
                hot = i==28 or (n==5 and j==4) or (n==7 and j==0) or (n==9 and j%3==1)
                a = [0,.79,-.79,0,0,-.79,.79,0][j] if n==8 else 0
                h = 43 if a else [0,0,63,61,61,57,59,42,60,42][n]
                if a:
                    x += -3 if j%4==1 else 3
                bamboo(x,y,h,"#ce1026" if i==28 else red if hot else green,a)
        assert len(points)==n
    return ink.resize((W,H),Image.Resampling.LANCZOS)

def material(back=False):
    y,x = np.mgrid[:H,:W]
    edge = np.minimum.reduce([x,y,W-1-x,H-1-y])
    v = rng.normal(0,1.05,x.shape)-11*np.exp(-edge/5)
    if back:
        # Long fine vascular bundles with short broken fibres.
        v += rng.normal(0,6,W)+5*np.sin(x*.34+np.sin(y/70)*.5)
        for _ in range(120):
            u,t = rng.integers(W),rng.integers(H)
            v[t:t+rng.integers(3,38),u] -= rng.uniform(4,23)
    return Image.fromarray(np.clip(np.array([194,133,63] if back else [250,248,240])+v[:,:,None],0,255).astype('uint8'))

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
