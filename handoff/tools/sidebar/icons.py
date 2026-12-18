import math, json
PAL = {'k':'#0E0C0B','d':'#3A3640','m':'#6E6A72','l':'#A8A4AE','w':'#DAD6DE','g':'#C9A961','G':'#E8D49A','b':'#8E6F34',
       'r':'#B5473A','R':'#6E2620','p':'#D8C79A','P':'#B39B66','q':'#7A6440','u':'#4F7896','U':'#8FB2C8','t':'#46683A','T':'#6E8F52',
       's':'#C89C78','S':'#8E6A4E','h':'#3B2E24','a':'#857F75','A':'#5E5A52','e':'#15131A','c':'#3E1E1A'}
N=24
def blank(): return [['.']*N for _ in range(N)]
def outline(g):
    o=[row[:] for row in g]
    for y in range(N):
        for x in range(N):
            if g[y][x]=='.':
                for dx,dy in ((1,0),(-1,0),(0,1),(0,-1)):
                    X,Y=x+dx,y+dy
                    if 0<=X<N and 0<=Y<N and g[Y][X] not in '.k':
                        o[y][x]='k';break
    return o
def put(g,x,y,c):
    if 0<=x<N and 0<=y<N: g[y][x]=c

def profile():
    g=blank()
    # pauldrons / shoulders
    for y in range(13,23):
        for x in range(N):
            dx=(x+.5-12)/10.2; dy=(y+.5-22.5)/9.0
            if dx*dx+dy*dy<=1: g[y][x]='m'
    for y in range(13,23):
        for x in range(N):
            if g[y][x]=='m':
                if x<=5 or (x<=8 and y<=15): g[y][x]='l'
                if x>=18: g[y][x]='d'
    # highlight ridge on left pauldron
    for x,y in ((4,16),(5,15),(6,14),(7,14)): put(g,x,y,'w')
    # tabard chest
    for y in range(16,23):
        for x in range(8,16): g[y][x]='a' if x<14 else 'A'
    # emblem: gold ring with cross
    cx,cy=11.5,19.5
    for y in range(16,23):
        for x in range(8,16):
            d=math.hypot(x+.5-cx,y+.5-cy)
            if 2.1<d<=3.2: g[y][x]='g'
    for y in range(17,23): put(g,11,y,'G'); put(g,12,y,'g')
    for x in range(10,14): put(g,x,19,'G')
    # cape red edge under shoulders
    for y in (21,22): put(g,2,y,'c'); put(g,21,y,'c')
    # neck
    for y in (12,13,14): 
        for x in range(10,14): g[y][x]='S'
    # head
    for y in range(2,13):
        for x in range(N):
            d=((x+.5-12)/4.6)**2+((y+.5-7.4)/5.2)**2
            if d<=1: g[y][x]='s'
    for y in range(2,13):
        for x in range(N):
            if g[y][x]=='s' and x>=14: g[y][x]='S'
    # hair (grey-brown, short, receding) + beard
    for y in range(2,6):
        for x in range(N):
            if g[y][x] in 'sS' and (y<=3 or x<=8 or x>=15): g[y][x]='h'
    for x in range(8,16):
        for y in range(10,13):
            if g[y][x] in 'sS' and not (y==10 and 10<=x<=13): g[y][x]='A'
    put(g,8,6,'h');put(g,15,6,'h');put(g,8,7,'h');put(g,15,7,'h')
    # eyes + brows
    for x in (10,13): put(g,x,7,'e')
    for x in (9,10): put(g,x,6,'h')
    for x in (13,14): put(g,x,6,'h')
    put(g,11,9,'S')
    return outline(g)

def mapic():
    g=blank()
    panels=[(2,7,5,19,'p'),(8,14,4,18,'P'),(15,21,5,19,'p')]
    for x0,x1,y0,y1,c in panels:
        for y in range(y0,y1+1):
            for x in range(x0,x1+1): g[y][x]=c
    # fold shading
    for y in range(5,20): put(g,7,y,'P'); put(g,15,y,'P')
    for y in range(4,19): put(g,8,y,'q'); 
    # bottom/top edge tone
    for x in range(2,22):
        pass
    # river (blue) winding across panel 1 and 2
    river=[(2,15),(3,15),(4,14),(5,14),(6,13),(7,13),(8,13),(9,12),(10,12),(11,11),(12,11),(13,10),(14,10),(15,10),(16,9)]
    for x,y in river:
        put(g,x,y,'u')
        if x<14: put(g,x,y+1,'U')
    # trees on panel 2
    for x,y in ((10,6),(12,7),(9,8),(13,14),(11,15)): put(g,x,y,'t'); put(g,x,y+1,'T') if False else None
    # dashed route to pin
    for x,y in ((4,18),(6,17),(8,17),(10,16),(12,16),(14,15),(16,14),(17,12)): put(g,x,y,'q')
    # pin
    for y in range(4,10):
        for x in range(15,22):
            if math.hypot(x+.5-18,y+.5-6.5)<=2.4: g[y][x]='r'
    put(g,17,5,'G'); put(g,17,6,'p')
    put(g,19,7,'R'); put(g,18,8,'R')
    put(g,18,9,'R'); put(g,18,10,'R')
    return outline(g)

def gear():
    g=blank()
    cx=cy=12.0
    for y in range(N):
        for x in range(N):
            px,py=x+.5-cx,y+.5-cy; d=math.hypot(px,py)
            on=False
            if d<=7.6: on=True
            elif d<=10.9:
                a=math.atan2(py,px)
                for k in range(8):
                    t=k*math.pi/4
                    perp=abs(-math.sin(t)*px+math.cos(t)*py); along=math.cos(t)*px+math.sin(t)*py
                    if along>0 and perp<=(2.0 if k%2==0 else 2.3): on=True
            if on:
                sh=(-px-py)/ (d+1e-6)
                g[y][x]='w' if (sh>0.55 and d>5.5) else 'l' if sh>0.1 else 'm' if sh>-0.5 else 'd'
            if 3.4<d<=4.9: g[y][x]='b' if (px+py)>0 else 'g'
            if d<=3.4: g[y][x]='e'
    # small gold cross in hole
    for y in range(10,14): put(g,11,y,'G') if 0 else None
    return outline(g)

def emblem():  # cross in ring (the Ashen Vow), 24 grid
    g=blank()
    for y in range(N):
        for x in range(N):
            d=math.hypot(x+.5-12,y+.5-12)
            if 7.2<d<=9.6: g[y][x]='g' if (x+y)<24 else 'b'
    for y in range(3,22): put(g,11,y,'G'); put(g,12,y,'g')
    for x in range(6,18): put(g,x,9,'G'); put(g,x,10,'g')
    return outline(g)

def to_svg(g,size,label=None,extra=''):
    runs={}
    for y in range(N):
        x=0
        while x<N:
            c=g[y][x]
            if c=='.': x+=1; continue
            x0=x
            while x<N and g[y][x]==c: x+=1
            runs.setdefault(c,[]).append(f'M{x0} {y}h{x-x0}v1h-{x-x0}z')
    paths=''.join(f'<path fill="{PAL[c]}" d="{"".join(v)}"></path>' for c,v in runs.items())
    aria=f'role="img" aria-label="{label}"' if label else 'aria-hidden="true"'
    return f'<svg {aria} viewBox="0 0 24 24" width="{size}" height="{size}" shape-rendering="crispEdges" style="display: block{extra}">{paths}</svg>'

ICONS={'profile':profile(),'map':mapic(),'settings':gear(),'emblem':emblem()}
if __name__=='__main__':
    from PIL import Image
    im=Image.new('RGB',(4*24*10+50,24*10+20),'#1A1820')
    for i,(k,g) in enumerate(ICONS.items()):
        for y in range(N):
            for x in range(N):
                c=g[y][x]
                if c!='.':
                    col=tuple(int(PAL[c][j:j+2],16) for j in (1,3,5))
                    for yy in range(10):
                        for xx in range(10): im.putpixel((10+i*250+x*10+xx,10+y*10+yy),col)
    im.save('icons_check.png')
