from iso import *
BOOKS=['#6E2A2A','#2E4A3A','#4A3A6E','#8E6F34','#5A4A36','#3A4A5E','#7A5A2A']
def shelf(r,wall,u,w,h=96,depth=0.6,col='#3B2A1C'):
    def f():
        if wall=='B':
            r.box(0,u,depth,w,h,col)
            for zz in range(8,h-4,14):
                for k in range(int(w*16)):
                    uu=u+k/16; 
                    if r.rng.random()<0.85:
                        x,y=r.P(depth,uu,zz); hh=r.rng.randint(7,11)
                        r.d.line((x,y,x,y-hh),fill=sh(r.rng.choice(BOOKS),0.6))
                x0,y0=r.P(depth,u,zz-1); x1,y1=r.P(depth,u+w,zz-1); r.d.line((x0,y0,x1,y1),fill=sh(col,0.4))
        else:
            r.box(u,0,w,depth,h,col)
            for zz in range(8,h-4,14):
                for k in range(int(w*16)):
                    uu=u+k/16
                    if r.rng.random()<0.85:
                        x,y=r.P(uu,depth,zz); hh=r.rng.randint(7,11)
                        r.d.line((x,y,x,y-hh),fill=sh(r.rng.choice(BOOKS),0.85))
                x0,y0=r.P(u,depth,zz-1); x1,y1=r.P(u+w,depth,zz-1); r.d.line((x0,y0,x1,y1),fill=sh(col,0.5))
    r.prop((0 if wall=='A' else u)+0.1,f,name=f'shelf_{wall}_{u}',occlude=False)
def table(r,x,y,w,d,h=22,top='#4A3220',cloth=None):
    def f():
        for (a,b) in [(x+0.1,y+0.1),(x+w-0.25,y+0.1),(x+0.1,y+d-0.25),(x+w-0.25,y+d-0.25)]: r.box(a,b,0.15,0.15,h-4,'#2A1C14',outline=False)
        r.box(x,y,w,d,4,cloth or top,z=h-4); r.foot(x,y,w,d)
    r.prop(x+y+w/2+d/2,f,name=f'table_{x}_{y}')
def chair(r,x,y,facing='+x',col='#5A3E26',seat='#6E2A34'):
    def f():
        r.box(x,y,0.5,0.5,12,seat,left=col,right=col)
        if facing=='+x': r.box(x,y,0.12,0.5,16,col,z=12)
        elif facing=='-x': r.box(x+0.38,y,0.12,0.5,16,col,z=12)
        elif facing=='+y': r.box(x,y,0.5,0.12,16,col,z=12)
        else: r.box(x,y+0.38,0.5,0.12,16,col,z=12)
    r.prop(x+y+0.5,f,name=f'chair_{x}_{y}')
def rug(r,x0,y0,x1,y1,col='#4A1C24',border='#8E6F34'):
    def f():
        pts=[r.P(x0,y0),r.P(x1,y0),r.P(x1,y1),r.P(x0,y1)]; r.d.polygon(pts,fill=hx(col)); r.d.line(pts+[pts[0]],fill=hx(border))
        pts2=[r.P(x0+0.3,y0+0.3),r.P(x1-0.3,y0+0.3),r.P(x1-0.3,y1-0.3),r.P(x0+0.3,y1-0.3)]; r.d.line(pts2+[pts2[0]],fill=sh(border,0.7))
    r.prop(-1,f,name=f'rug_{x0}_{y0}',occlude=False)
def chandelier(r,x,y,z,rad=22,arms=10,strength=0.55):
    def f():
        cx,cy=r.P(x,y,z)
        r.d.line((cx,0,cx,cy-8),fill=hx('#2A231D'))
        r.d.ellipse((cx-rad,cy-rad//4,cx+rad,cy+rad//4),outline=hx('#8E6F34')); r.d.ellipse((cx-rad//2,cy-rad//8,cx+rad//2,cy+rad//8),outline=hx('#8E6F34'))
        r.d.line((cx,cy-8,cx,cy+6),fill=hx('#8E6F34'))
        for k in range(arms):
            a=k/arms*2*math.pi; px_=cx+int(rad*math.cos(a)); py_=cy+int(rad/4*math.sin(a))
            r.d.line((px_,py_,px_,py_-4),fill=hx('#D8D0B8')); r.emissive.append(('flame',(px_,py_-5)))
        r.light((cx,cy+70),rad*8,strength,'warm')
    r.prop(999,f,name=f'chandelier_{x}_{y}',fg=True)
def armour(r,x,y):
    def f():
        r.box(x,y,0.7,0.7,6,'#3A3632')
        px,py=r.P(x+0.35,y+0.35,6)
        r.d.rectangle((px-3,py-12,px-1,py),fill=hx('#5E5A55')); r.d.rectangle((px+1,py-12,px+3,py),fill=hx('#4A4641'))
        r.d.rectangle((px-4,py-24,px+4,py-12),fill=hx('#6E6A64')); r.d.rectangle((px+1,py-24,px+4,py-12),fill=hx('#4A4641'))
        r.d.ellipse((px-6,py-26,px-2,py-21),fill=hx('#7A766F')); r.d.ellipse((px+2,py-26,px+6,py-21),fill=hx('#5E5A55'))
        r.d.ellipse((px-3,py-32,px+3,py-24),fill=hx('#7A766F')); r.d.line((px-3,py-29,px+3,py-29),fill=hx('#141114'))
        r.d.line((px+7,py-36,px+7,py+2),fill=hx('#4A3220')); r.d.polygon([(px+5,py-36),(px+9,py-36),(px+7,py-43)],fill=hx('#9A958C'))
    r.prop(x+y+0.7,f,name=f'armour_{x}_{y}')
def candelabra(r,x,y,h=34):
    def f():
        px,py=r.P(x,y,0)
        r.d.line((px,py,px,py-h),fill=hx('#6E5A36')); r.d.line((px-4,py,px+4,py),fill=hx('#6E5A36'))
        r.d.line((px-5,py-h,px+5,py-h),fill=hx('#6E5A36'))
        for dx in (-5,0,5): r.candle(px+dx,py-h-1,5)
        r.foot(x-0.2,y-0.2,0.4,0.4)
    r.prop(x+y,f,name=f'candelabra_{x}_{y}')
def pillar(r,x,y,h,col='#7A766F'):
    def f():
        r.box(x-0.1,y-0.1,0.9,0.9,8,'#5E5A55')
        r.box(x,y,0.7,0.7,h-16,col,z=8)
        r.box(x-0.1,y-0.1,0.9,0.9,8,'#8C8780',z=h-8)
    r.prop(x+y+0.7,f,name=f'pillar_{x}_{y}')
def figure(r,x,y,body='#C8C4B8',dress='#4A1C24',pose=0,scale=1.0):
    def f():
        px,py=r.P(x,y,0); S=1.7
        r.d.ellipse((px-8,py-3,px+8,py+3),fill=sh('#0A0908',1))
        r.d.polygon([(px-9,py),(px+9,py),(px+5,py-27),(px-5,py-27)],fill=hx(dress))
        r.d.polygon([(px,py),(px+9,py),(px+5,py-27),(px,py-27)],fill=sh(dress,0.75))
        r.d.rectangle((px-5,py-44,px+5,py-27),fill=hx(dress)); r.d.rectangle((px+1,py-44,px+5,py-27),fill=sh(dress,0.7))
        r.d.ellipse((px-5,py-56,px+5,py-44),fill=hx(body)); r.d.rectangle((px-5,py-56,px+5,py-52),fill=hx('#2A231D'))
        arm=[(px-5,py-41,px-13,py-50),(px+5,py-41,px+13,py-34)][pose%2]
        r.d.line(arm,fill=hx(body),width=2)
        r.foot(x-0.25,y-0.25,0.5,0.5)
    r.prop(x+y,f,name=f'figure_{x}_{y}')
def coffin(r,x,y,col='#2A1A14'):
    def f():
        r.box(x,y,2.0,0.9,10,col)
        a,b=r.P(x+0.2,y+0.45,10); c,d_=r.P(x+1.8,y+0.45,10); r.d.line((a,b,c,d_),fill=hx('#8E6F34'))
    r.prop(x+y+1,f,name=f'coffin_{x}_{y}')
def drapes(r,wall,u,w=1.4,z0=30,hgt=84,col='#5A1A22'):
    f=0.82 if wall=='A' else 1.0
    for (a,b) in [(u-0.45,u+0.05),(u+w-0.05,u+w+0.45)]:
        r.wpoly(wall,[(a,z0-30),(b,z0-30),(b,z0+hgt),(a,z0+hgt)],sh(col,f))
        r.d.line((r.wpt(wall,(a+b)/2,z0-30),r.wpt(wall,(a+b)/2,z0+hgt)),fill=sh(col,0.6*f))
    r.wpoly(wall,[(u-0.5,z0+hgt-4),(u+w+0.5,z0+hgt-4),(u+w+0.5,z0+hgt+4),(u-0.5,z0+hgt+4)],sh('#8E6F34',f))
def painted(r,wall,pts,col):
    r.wpoly(wall,pts,hx(col))
