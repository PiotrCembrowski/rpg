import math, random
import numpy as np
from PIL import Image, ImageDraw
W,H=640,360
def hx(c): return tuple(int(c[i:i+2],16) for i in (1,3,5))
def sh(c,f): r,g,b=hx(c) if isinstance(c,str) else c; return (max(0,min(255,int(r*f))),max(0,min(255,int(g*f))),max(0,min(255,int(b*f))))
B4=np.array([[0,8,2,10],[12,4,14,6],[3,11,1,9],[15,7,13,5]])/16

def _hull(pts):
    pts=sorted(set((int(x),int(y)) for x,y in pts))
    if len(pts)<3: return [list(p) for p in pts]
    def cross(o,a,b): return (a[0]-o[0])*(b[1]-o[1])-(a[1]-o[1])*(b[0]-o[0])
    lo=[];up=[]
    for p in pts:
        while len(lo)>=2 and cross(lo[-2],lo[-1],p)<=0: lo.pop()
        lo.append(p)
    for p in reversed(pts):
        while len(up)>=2 and cross(up[-2],up[-1],p)<=0: up.pop()
        up.append(p)
    return [list(p) for p in lo[:-1]+up[:-1]]

class Room:
    def __init__(s,nx,ny,wall_h=120,seed=1,ox=None,oy=None):
        s.nx,s.ny,s.wh=nx,ny,wall_h
        s.ox= ox if ox is not None else 320+8*(ny-nx)
        s.oy= oy if oy is not None else wall_h+24
        s.im=Image.new('RGB',(W,H),(6,5,7)); s.d=ImageDraw.Draw(s.im)
        s.rng=random.Random(seed); s.props=[]; s.emissive=[]; s.lights=[]; s.shafts=[]
        s.cur=None; s.pinfo=[]; s.hot=[]; s.exits=[]; s.doors=[]
    def P(s,gx,gy,z=0): return (s.ox+(gx-gy)*16, s.oy+(gx+gy)*8-z)
    # ---------- surfaces (per-pixel)
    def floor(s,kind,c1,c2=None,c3=None):
        a=np.array(s.im).astype(float); ys,xs=np.mgrid[0:H,0:W]
        u=(xs-s.ox)/16.0; v=(ys-s.oy)/8.0
        gx=(u+v)/2; gy=(v-u)/2
        m=(gx>=0)&(gy>=0)&(gx<s.nx)&(gy<s.ny)
        if kind=='checker':
            k=((np.floor(gx)+np.floor(gy))%2==0)
            col=np.where(k[...,None],np.array(hx(c1)),np.array(hx(c2)))
            vein=((np.floor(gx*7+gy*3)%5==0)&(np.random.default_rng(2).random((H,W))<0.15))
            col=np.where(vein[...,None],col*1.12,col)
        elif kind=='planks':
            pl=np.floor(gy*3); seam=((gy*3)%1<0.12)
            off=(pl*0.37)%1; js=(((gx+off)*1.0)%2.2<0.06)
            tone=1+0.08*np.sin(pl*12.9)
            col=np.array(hx(c1))[None,None,:]*tone[...,None]
            col=np.where((seam|js)[...,None],np.array(hx(c2)),col)
        elif kind=='stone':
            row=np.floor(gy*2); off=(row%2)*0.5
            seam=((gy*2)%1<0.1)|(((gx*2+off)%1)<0.08)
            tone=1+0.1*np.sin(np.floor(gx*2+off)*7.1+row*3.3)
            col=np.array(hx(c1))[None,None,:]*tone[...,None]
            col=np.where(seam[...,None],np.array(hx(c2)),col)
        elif kind=='parquet':
            k=((np.floor(gx*2)+np.floor(gy*2))%2==0)
            lines=np.where(k,((gx*8)%1<0.18),((gy*8)%1<0.18))
            col=np.where(lines[...,None],np.array(hx(c2)),np.array(hx(c1)))
        a[m]=col[m]
        s.im=Image.fromarray(a.astype(np.uint8)); s.d=ImageDraw.Draw(s.im)
        s._fm=m; s._g=(gx,gy)
    def walls(s,upper,lower=None,lower_h=40,kind='paper',trim='#3B2A1C',accent=None):
        a=np.array(s.im).astype(float); ys,xs=np.mgrid[0:H,0:W]
        for wall in ('A','B'):
            if wall=='A':  # along gx at gy=0 (right back wall)
                u=(xs-s.ox)/16.0; z=s.oy+u*8-ys; m=(u>=0)&(u<=s.nx)&(z>=0)&(z<=s.wh); f=0.82
            else:          # along gy at gx=0 (left back wall)
                u=-(xs-s.ox)/16.0; z=s.oy+u*8-ys; m=(u>=0)&(u<=s.ny)&(z>=0)&(z<=s.wh); f=1.0
            if kind=='paper':
                pat=((np.floor(u*4)+np.floor(z/8))%2==0)&(((u*4)%1<0.25)&((z%8)<2))
                col=np.where(pat[...,None],np.array(hx(accent or upper))*1.0,np.array(hx(upper)))
                stripe=((u*2)%1<0.06)
                col=np.where(stripe[...,None],col*0.85,col)
            elif kind=='stone':
                row=np.floor(z/10); off=(row%2)*0.5
                seam=((z%10)<1.2)|(((u*1.5+off)%1)<0.05)
                tone=1+0.09*np.sin(np.floor(u*1.5+off)*5.3+row*2.1)
                col=np.array(hx(upper))[None,None,:]*tone[...,None]
                col=np.where(seam[...,None],np.array(hx(accent or '#2A2824')),col)
            elif kind=='panel':
                col=np.tile(np.array(hx(upper)),(H,W,1)).astype(float)
                pe=((u*1.2)%1<0.06)|(((u*1.2)%1>0.94))
                col=np.where(pe[...,None],col*0.75,col)
            if lower:
                low=z<lower_h
                lc=np.array(hx(lower))[None,None,:]*np.ones((H,W,1))
                pnl=((u*1.5)%1<0.08)|(((u*1.5)%1>0.92))|((z%lower_h)<3)|((z%lower_h)>lower_h-4)
                lc=np.where(pnl[...,None],lc*0.72,lc)
                col=np.where(low[...,None],lc,col)
                rail=(z>=lower_h)&(z<lower_h+3)
                col=np.where(rail[...,None],np.array(hx(trim)),col)
            crown=(z>s.wh-6)
            col=np.where(crown[...,None],np.array(hx(trim))*1.2,col)
            base=(z<3); col=np.where(base[...,None],np.array(hx(trim))*0.8,col)
            a[m]=(col*f)[m]
        s.im=Image.fromarray(np.clip(a,0,255).astype(np.uint8)); s.d=ImageDraw.Draw(s.im)
        # corner line
        s.d.line((s.P(0,0,0),s.P(0,0,s.wh)),fill=sh('#000000',1))
    # ---------- wall features (u along wall, z height)
    def wpt(s,wall,u,z): return s.P(u,0,z) if wall=='A' else s.P(0,u,z)
    def wpoly(s,wall,pts,fill): s.d.polygon([s.wpt(wall,u,z) for u,z in pts],fill=fill)
    def window(s,wall,u,w=1.4,z0=36,hgt=60,glass='#2A3A52',shaft=True):
        f=0.82 if wall=='A' else 1.0
        s.wpoly(wall,[(u-0.15,z0-4),(u+w+0.15,z0-4),(u+w+0.15,z0+hgt),(u+w/2,z0+hgt+18),(u-0.15,z0+hgt)],sh('#5E5A55',f))
        s.wpoly(wall,[(u,z0),(u+w,z0),(u+w,z0+hgt),(u+w/2,z0+hgt+14),(u,z0+hgt)],sh(glass,f))
        for k in range(1,3): 
            uu=u+w*k/3; s.d.line((s.wpt(wall,uu,z0),s.wpt(wall,uu,z0+hgt+6)),fill=sh('#1A1A22',1))
        for zz in range(z0+14,z0+hgt,16): s.d.line((s.wpt(wall,u,zz),s.wpt(wall,u+w,zz)),fill=sh('#1A1A22',1))
        s.emissive.append(('moonglass',wall,u,w,z0,hgt))
        if shaft: s.shafts.append((wall,u,w))
    def door(s,wall,u,w=1.6,hgt=70,col='#3B2A1C',to=None,id=None):
        s.doors.append(dict(id=id or f'door_{wall}_{u}',wall=wall,u=u,w=w,to=to))
        f=0.82 if wall=='A' else 1.0
        s.wpoly(wall,[(u-0.2,0),(u+w+0.2,0),(u+w+0.2,hgt+4),(u+w/2,hgt+16),(u-0.2,hgt+4)],sh('#2A231D',f))
        s.wpoly(wall,[(u,0),(u+w,0),(u+w,hgt),(u+w/2,hgt+10),(u,hgt)],sh(col,f))
        s.d.line((s.wpt(wall,u+w/2,0),s.wpt(wall,u+w/2,hgt+10)),fill=sh('#1A120C',1))
        for zz in (16,hgt-16): s.d.line((s.wpt(wall,u,zz),s.wpt(wall,u+w,zz)),fill=sh('#4A4641',f))
        p=s.wpt(wall,u+w/2-0.2,hgt/2); s.d.point(p,fill=hx('#C9A961'))
    def portrait(s,wall,u,z,w=1.2,hgt=34,face='#B89A80',bg='#2A1A1A',gold='#8E6F34'):
        f=0.82 if wall=='A' else 1.0
        s.wpoly(wall,[(u-0.1,z-3),(u+w+0.1,z-3),(u+w+0.1,z+hgt+3),(u-0.1,z+hgt+3)],sh(gold,f))
        s.wpoly(wall,[(u,z),(u+w,z),(u+w,z+hgt),(u,z+hgt)],sh(bg,f))
        s.wpoly(wall,[(u+w*0.3,z+hgt*0.45),(u+w*0.7,z+hgt*0.45),(u+w*0.62,z+hgt*0.8),(u+w*0.38,z+hgt*0.8)],sh(face,f))
        s.wpoly(wall,[(u+w*0.15,z),(u+w*0.85,z),(u+w*0.75,z+hgt*0.42),(u+w*0.25,z+hgt*0.42)],sh('#141012',f))
    def fireplace(s,wall,u,w=2.2,fire=True):
        f=0.82 if wall=='A' else 1.0
        s.wpoly(wall,[(u-0.3,0),(u+w+0.3,0),(u+w+0.3,52),(u-0.3,52)],sh('#6E6A64',f))
        s.wpoly(wall,[(u-0.45,50),(u+w+0.45,50),(u+w+0.45,56),(u-0.45,56)],sh('#8C8780',f))
        s.wpoly(wall,[(u+0.3,0),(u+w-0.3,0),(u+w-0.3,30),(u+w/2,38),(u+0.3,30)],sh('#0E0B0A',1))
        if fire: s.emissive.append(('fire',wall,u,w)); s.lights.append((s.wpt(wall,u+w/2,8),110,0.9,'warm'))
    # ---------- props
    def box(s,x0,y0,w,d,h,top,left=None,right=None,z=0,outline=True):
        x1,y1=x0+w,y0+d
        if z==0 and s.cur is not None: s.cur['foot'].append((x0,y0,w,d))
        T=[s.P(x0,y0,z+h),s.P(x1,y0,z+h),s.P(x1,y1,z+h),s.P(x0,y1,z+h)]
        L=[s.P(x0,y1,z),s.P(x1,y1,z),s.P(x1,y1,z+h),s.P(x0,y1,z+h)]
        Rr=[s.P(x1,y0,z),s.P(x1,y1,z),s.P(x1,y1,z+h),s.P(x1,y0,z+h)]
        s.d.polygon(L,fill=sh(left or top,0.72)); s.d.polygon(Rr,fill=sh(right or top,0.5)); s.d.polygon(T,fill=sh(top,1.0))
        if outline: s.d.line(T+[T[0]],fill=sh(top,0.4))
    def prop(s,depth,fn,name=None,occlude=True,fg=False): s.props.append((depth,fn,name,occlude,fg))
    def foot(s,x,y,w,d):
        if s.cur is not None: s.cur['foot'].append((x,y,w,d))
    def draw_props(s):
        for depth,fn,name,occ,fg in sorted(s.props,key=lambda t:t[0]):
            before=np.array(s.im); e0=len(s.emissive)
            s.cur={'name':name,'foot':[],'occlude':occ,'fg':fg}
            fn()
            after=np.array(s.im); m=np.any(before!=after,axis=2)
            s.cur['mask']=m; s.cur['em']=(e0,len(s.emissive)); s.pinfo.append(s.cur); s.cur=None
    # ---------- lighting
    def light(s,pos,r,strength,tint='warm'): s.lights.append((pos,r,strength,tint))
    def finish(s,ambient=0.22,levels=7,moon=0.18):
        a=np.array(s.im).astype(float); ys,xs=np.mgrid[0:H,0:W]
        L=np.full((H,W),ambient); tint=np.ones((H,W,3))
        for (pos,r,st,t) in s.lights:
            dd=np.sqrt(((xs-pos[0])/r)**2+((ys-pos[1])/(r*0.6))**2); v=st*np.clip(1-dd,0,1)**1.3
            L+=v
            tv={'warm':[0.32,0.1,-0.16],'cool':[-0.08,0.02,0.16],'red':[0.4,-0.1,-0.1],'gold':[0.25,0.15,-0.1],'green':[-0.12,0.22,-0.08]}[t]
            tint+=v[...,None]*np.array(tv)
        # moon shafts from windows: project window onto floor (light travels toward +gx,+gy)
        for (wall,u,w) in s.shafts:
            sh_=np.zeros((H,W))
            gx,gy=s._g
            if wall=='A': cond=(gx>=u-0.2)&(gx<=u+w+1.2)&(gy>=0.2)&(gy<=s.ny*0.75)&(gx-u>= (gy*0.35)-0.2)&(gx-u-w<=gy*0.35+0.4)
            else: cond=(gy>=u-0.2)&(gy<=u+w+1.2)&(gx>=0.2)&(gx<=s.nx*0.75)&(gy-u>=(gx*0.35)-0.2)&(gy-u-w<=gx*0.35+0.4)
            cond&=s._fm
            fall=np.clip(1-(gy if wall=='A' else gx)/(s.ny*0.75 if wall=='A' else s.nx*0.75),0,1)
            v=np.where(cond,moon*(0.5+fall),0)
            L+=v; tint+=v[...,None]*np.array([-0.15,0.0,0.25])
        Lq=np.floor(np.clip(L,0,1.3)*levels+B4[ys%4,xs%4])/levels
        a=a*Lq[...,None]*2.0*tint
        s.im=Image.fromarray(np.clip(a,0,255).astype(np.uint8)); s.d=ImageDraw.Draw(s.im); s.Lq=Lq
        # emissives
        for e in s.emissive:
            if e[0]=='moonglass':
                _,wall,u,w,z0,hgt=e
                for k in range(26):
                    uu=u+s.rng.random()*w; zz=z0+s.rng.random()*hgt
                    s.d.point(s.wpt(wall,uu,zz),fill=hx(s.rng.choice(['#6E86A8','#8AA0BE','#4A6080'])))
            elif e[0]=='fire':
                _,wall,u,w=e
                for k in range(40):
                    uu=u+0.5+s.rng.random()*(w-1.0); zz=s.rng.random()*20*(1-abs(uu-(u+w/2))/(w/2))
                    s.d.point(s.wpt(wall,uu,zz),fill=hx(s.rng.choice(['#F0D080','#E09A6A','#D9694F','#B5473A'])))
            elif e[0]=='flame':
                x,y=e[1]; s.d.point((x,y),fill=hx('#F0D080')); s.d.point((x,y-1),fill=hx('#E09A6A'))
            elif e[0]=='glow':
                x,y,c=e[1],e[2],e[3]; s.d.point((x,y),fill=hx(c))
    def candle(s,x,y,h=6):
        s.d.line((x,y,x,y-h),fill=hx('#D8D0B8')); s.emissive.append(('flame',(x,y-h-1))); s.light((x,y-h),40,0.25,'warm')
    def hot_box(s,id,x,y,w,d,h,text,z=0,at=None):
        pts=[s.P(a,b,c) for a in (x,x+w) for b in (y,y+d) for c in (z,z+h)]
        s.hot.append(dict(id=id,polygon=_hull(pts),examine=text,at=at or (x+w/2,y+d+0.6)))
    def hot_wall(s,id,wall,u,z,w,h,text,at=None):
        pts=[s.wpt(wall,u,z),s.wpt(wall,u+w,z),s.wpt(wall,u+w,z+h),s.wpt(wall,u,z+h)]
        g=at or ((u+w/2,0.9) if wall=='A' else (0.9,u+w/2))
        s.hot.append(dict(id=id,polygon=[list(map(int,p)) for p in pts],examine=text,at=g))
    def exit(s,id,to,gx0,gy0,gx1,gy1,spawn,label=None,locked=None):
        poly=[s.P(gx0,gy0),s.P(gx1,gy0),s.P(gx1,gy1),s.P(gx0,gy1)]
        s.exits.append(dict(id=id,to=to,polygon=[list(map(int,p)) for p in poly],spawn=spawn,label=label,locked=locked))
    def export(s,outdir,meta):
        import os, json
        os.makedirs(outdir,exist_ok=True)
        s.im.save(f'{outdir}/bg.png')
        lm=Image.fromarray(np.clip(s.Lq/1.3*255,0,255).astype(np.uint8),'L'); lm.save(f'{outdir}/lightmap.png')
        # walk mask
        gx,gy=s._g; walk=(gx>=0.35)&(gy>=0.35)&(gx<=s.nx-0.05)&(gy<=s.ny-0.05)
        for pi in s.pinfo:
            for (x,y,w,d) in pi['foot']:
                walk&=~((gx>=x-0.15)&(gx<=x+w+0.15)&(gy>=y-0.15)&(gy<=y+d+0.15))
        for (x,y,w,d) in getattr(s,'blocks',[]):
            walk&=~((gx>=x)&(gx<=x+w)&(gy>=y)&(gy<=y+d))
        Image.fromarray((walk*255).astype(np.uint8)).convert('1').save(f'{outdir}/walkmask.png')
        props=[]; k=0
        final=np.array(s.im.convert('RGBA'))
        for pi in s.pinfo:
            if not pi['occlude'] or not pi['mask'].any(): continue
            m=pi['mask'].copy()
            for e in s.emissive[pi['em'][0]:pi['em'][1]]:
                if e[0]=='flame':
                    x,y=int(e[1][0]),int(e[1][1])
                    for dy in (0,-1):
                        if 0<=y+dy<H and 0<=x<W: m[y+dy,x]=True
            ys,xs=np.where(m); x0,x1,y0,y1=xs.min(),xs.max(),ys.min(),ys.max()
            cut=np.zeros((y1-y0+1,x1-x0+1,4),np.uint8); sub=final[y0:y1+1,x0:x1+1]; mm=m[y0:y1+1,x0:x1+1]
            cut[mm]=sub[mm]; cut[mm,3]=255
            name=pi['name'] or f'prop{k:02d}'; k+=1
            Image.fromarray(cut,'RGBA').save(f'{outdir}/prop_{name}.png')
            base= 9999 if pi['fg'] else int(max([s.P(x+w,y+d)[1] for (x,y,w,d) in pi['foot']] or [y1]))
            props.append(dict(id=name,sprite=f'prop_{name}.png',x=int(x0),y=int(y0),baseY=base,foreground=pi['fg']))
        sp=lambda g:[int(v) for v in s.P(g[0],g[1])]
        scene=dict(meta, logicalSize=dict(w=W,h=H),
            layers=dict(background='bg.png',walkMask='walkmask.png',lightMap='lightmap.png'),
            iso=dict(tileW=32,tileH=16,originX=s.ox,originY=s.oy,tilesX=s.nx,tilesY=s.ny,wallHeight=s.wh,
                     note='screen = (originX + (gx-gy)*16, originY + (gx+gy)*8 - z)'),
            props=props,
            hotspots=[dict(id=h['id'],polygon=h['polygon'],interactPoint=sp(h['at']),examine=h['examine']) for h in s.hot],
            exits=[dict(id=e['id'],to=e['to'],polygon=e['polygon'],spawnPoint=sp(e['spawn']),label=e['label'],locked=e['locked']) for e in s.exits])
        json.dump(scene,open(f'{outdir}/scene.json','w'),indent=2)
        return scene
    def save(s,name,scale=2):
        s.im.save(name+'.png'); s.im.resize((W*scale,H*scale),Image.NEAREST).save(name+'_x2.png')
