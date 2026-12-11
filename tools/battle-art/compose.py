import math, random
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi
import sprites
from engine import B4
random.seed(3)
W,H=640,360
ys,xs=np.mgrid[0:H,0:W]; BAY=B4[ys%4,xs%4]
bg=Image.open('arena_src.png').convert('RGBA')
# colder, darker grade of the backdrop
a=np.array(bg).astype(float); lum=a[...,:3].mean(-1,keepdims=True)
a[...,:3]=(a[...,:3]*.7+lum*.3)*np.array([.86,.92,1.06])*.9
bg=Image.fromarray(np.clip(a,0,255).astype(np.uint8))
SPR={k:f() for k,f in {**sprites.ALL,**sprites.EXTRA}.items()}
for k,(im,_) in SPR.items(): im.save(f'spr_{k}.png')
CAST_E=[('wraith',140,268),('skeleton',228,276),('ghoul',90,306),('skeleton',178,308)]
CAST_H=[('elira',488,272),('malachai',580,276),('aldric',424,306),('garron',530,308)]
def glowmap(base, lights):
    arr=np.array(base).astype(float)
    for (x,y,r,c,k) in lights:
        col=np.array([int(c[i:i+2],16) for i in (1,3,5)],float)
        d=np.sqrt((xs-x)**2+((ys-y)*1.0)**2); g=np.clip(1-d/(r*2.2),0,1)**2*k*.55
        gq=np.floor(g*5+BAY)/5
        arr[...,:3]+=col*gq[...,None]*.45
        # pool of light on the ground below the source
        gy=y+ (40 if r<10 else 60)
    return Image.fromarray(np.clip(arr,0,255).astype(np.uint8))
def ground_light(base,x,y,w,c,k):
    arr=np.array(base).astype(float); col=np.array([int(c[i:i+2],16) for i in (1,3,5)],float)
    d=np.sqrt(((xs-x)/w)**2+((ys-y)/(w*.28))**2); g=np.clip(1-d,0,1)**1.5*k
    gq=np.floor(g*4+BAY)/4; arr[...,:3]+=col*gq[...,None]*.35
    return Image.fromarray(np.clip(arr,0,255).astype(np.uint8))
def shadow(base,x,y,w):
    sd=Image.new('RGBA',(W,H),(0,0,0,0)); d=ImageDraw.Draw(sd)
    d.ellipse((x-w//2,y-4,x+w//2,y+3),fill=(2,3,4,170)); d.ellipse((x-w//2-6,y-6,x+w//2+6,y+5),fill=(2,3,4,60)); base.alpha_composite(sd)
def place(base,k,x,y,flash=False,ghost=None):
    s,lights=SPR[k]
    if flash or ghost:
        arr=np.array(s)
        if flash: arr[...,:3]=np.where(arr[...,3:4]>0,255,0)
        else: arr[...,3]=(arr[...,3]>0)*ghost[1]; arr[...,:3]=np.where(arr[...,3:4]>0,np.array(ghost[0]),0)
        s=Image.fromarray(arr.astype(np.uint8))
    if not ghost: shadow(base,x,y,46 if k!='wraith' else 30)
    base.alpha_composite(s,(x-64,y-124))
    return [(lx+x-64,ly+y-124,r,c,kk) for (lx,ly,r,c,kk) in lights] if not (flash or ghost) else []
def fog(base,seed=1):
    rng=np.random.default_rng(seed); arr=np.array(base).astype(float)
    band=np.exp(-((ys-318)/30)**2)*(.55+.45*np.sin(xs/37+seed)*np.sin(xs/13))
    band+=np.exp(-((ys-286)/14)**2)*.35*(.5+.5*np.sin(xs/29+2))
    m=band>BAY*1.6+.18
    arr[m,:3]=arr[m,:3]*.72+np.array([70,82,100])*.28
    return Image.fromarray(np.clip(arr,0,255).astype(np.uint8))
def scene(mods={},flash=set(),swap={},under=None,over=None):
    base=bg.copy()
    # ground light from the wraith and the crucifix
    base=ground_light(base,140,270,60,'#7FB8E0',.5); base=ground_light(base,560,280,70,'#E8B860',.35)
    items=[(i,k,x,y) for i,(k,x,y) in enumerate(CAST_E)]+[(10+i,k,x,y) for i,(k,x,y) in enumerate(CAST_H)]
    items=[(i,k,*mods.get(i,(x,y))) for i,k,x,y in items]; items.sort(key=lambda t:t[3])
    if under: under(base)
    lights=[]
    for i,k,x,y in items: lights+=place(base,swap.get(i,k),x,y,flash=(i in flash))
    base=glowmap(base,lights); base=fog(base)
    if over: over(base)
    # vignette tighten
    arr=np.array(base).astype(float); v=np.clip(1.15-(((xs-320)/360)**2+((ys-200)/240)**2)*.7,.45,1)
    arr[...,:3]*=(np.floor(v*8+BAY)/8)[...,None]
    return Image.fromarray(np.clip(arr,0,255).astype(np.uint8))
def ring_under(base):
    d=ImageDraw.Draw(base); x,y=424,306
    for t in range(0,360,12):
        a=math.radians(t); d.rectangle((x+int(26*math.cos(a)),y+int(7*math.sin(a)),x+int(26*math.cos(a))+1,y+int(7*math.sin(a))),fill=(201,169,97,255))
scene(under=ring_under).save('battle_command.png')
def after(base):
    for x,al in ((318,22),(272,40)): place(base,'aldric_strike',x,308,ghost=((90,100,140),al))
def strike_over(base):
    ov=Image.new('RGBA',(W,H),(0,0,0,0)); d=ImageDraw.Draw(ov); cx,cy=176,268
    for r,c,wd in [(50,(255,246,214,255),3),(46,(232,200,120,230),2),(55,(201,169,97,160),1)]:
        d.arc((cx-r,cy-r,cx+r,cy+r),120,300,fill=c,width=wd)
    for i in range(30):
        a=random.uniform(0,2*math.pi); rr=random.uniform(6,36); x=cx+6+int(rr*math.cos(a)); y=cy+16+int(rr*math.sin(a)*.8)
        d.rectangle((x,y,x+(i%2),y),fill=random.choice([(255,240,200,255),(232,200,120,255),(220,214,190,255)]))
    for i in range(6):   # bone shards
        a=random.uniform(3.6,5.6); r0=random.uniform(10,30); x=cx+int(r0*math.cos(a)); y=cy+20+int(r0*math.sin(a))
        d.line((x,y,x+2,y-1),fill=(190,180,150,255))
    base.alpha_composite(ov)
B=scene(mods={12:(216,308),3:(166,308),1:(248,270)},flash={3},swap={12:'aldric_strike'},under=after,over=strike_over)
arr=np.array(B).astype(float); fl=np.exp(-(((xs-176)/120)**2+((ys-268)/90)**2))*.22
arr[...,:3]=arr[...,:3]*(1+fl[...,None])+fl[...,None]*36
Image.fromarray(np.clip(arr,0,255).astype(np.uint8)).save('battle_strike.png')
crops={'aldric':(55,13),'elira':(51,17),'malachai':(51,15),'garron':(52,14),'skeleton':(66,13),'wraith':(67,8),'ghoul':(77,29)}
for k,(x,y) in crops.items():
    c=SPR[k][0].crop((x,y,x+24,y+24)); p=Image.new('RGBA',(24,24),(20,18,26,255)); p.alpha_composite(c); p.save(f'por_{k}.png')
for n in ('battle_command','battle_strike'): Image.open(n+'.png').resize((1280,720),Image.NEAREST).save(n+'_x2.png')
# cards for the Sprites board: 128x128 on dark backdrop
for k,(im,_) in SPR.items():
    c=Image.new('RGBA',(128,128),(14,13,18,255)); c.alpha_composite(im); c.save(f'card_{k}.png')
print('ok')
