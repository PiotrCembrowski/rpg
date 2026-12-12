import sys, json
from kit import *
which=sys.argv[1]; OUT=sys.argv[2] if len(sys.argv)>2 else None
def edge_left(r,id,to,label=None): r.exit(id,to,r.nx*0.35,r.ny-0.6,r.nx*0.65,r.ny,(r.nx*0.5,r.ny-1.4),label)
def edge_right(r,id,to,label=None): r.exit(id,to,r.nx-0.6,r.ny*0.35,r.nx,r.ny*0.65,(r.nx-1.4,r.ny*0.5),label)
def door_exit(r,wall,u,w,id,to,label=None,locked=None):
    if wall=='A': r.exit(id,to,u,0.35,u+w,1.0,(u+w/2,1.6),label,locked)
    else: r.exit(id,to,0.35,u,1.0,u+w,(1.6,u+w/2),label,locked)

if which=='foyer':
    meta=dict(id='G1',name='The Grand Foyer',subtitle='Morlaine House · Ground floor')
    r=Room(14,12,wall_h=130,seed=3)
    r.floor('checker','#6E6A64','#2E2A28')
    r.walls('#3E2A30',lower='#4A3220',lower_h=40,kind='paper',trim='#2A1C14',accent='#5A3A42')
    r.window('B',2.0); r.window('B',7.5)
    r.portrait('A',5.6,52,w=2.6,hgt=50)
    r.door('A',11.0,to='hall'); r.door('B',10.2,w=1.5,to='G2')
    r.portrait('A',1.2,58,w=1.0,hgt=28); r.portrait('B',5.0,60,w=1.0,hgt=28,face='#C8A890')
    def stairs():
        r.box(4.2,0.0,5.6,2.2,62,'#4A1C24',left='#5E5A55',right='#46433E')
        for i in range(8):
            r.box(2.6,2.2+i*0.55,1.6,0.55,62-i*8,'#5A2028',left='#6E6A64',right='#4A4641')
            r.box(9.8,2.2+i*0.55,1.6,0.55,62-i*8,'#5A2028',left='#6E6A64',right='#4A4641')
        for k in range(13):
            x,y=r.P(4.2+k*0.43,2.2,62); r.d.line((x,y,x,y-12),fill=hx('#6E5A36'))
        a,b=r.P(4.2,2.2,74); c,d_=r.P(9.8,2.2,74); r.d.line((a,b,c,d_),fill=hx('#8E6F34'))
        for i in range(0,8,2):
            x,y=r.P(4.2,2.2+i*0.55,62-i*8+14); r.d.line((x,y,x,y+12),fill=hx('#8C8780'))
            x,y=r.P(9.8,2.2+i*0.55,62-i*8+14); r.d.line((x,y,x,y+12),fill=hx('#8C8780'))
    r.prop(1,stairs,name='staircase')
    rug(r,5.6,3.0,8.4,11.5,'#4A1C24','#8E6F34')
    def side_table(x,y):
        def f():
            r.box(x,y,0.9,0.9,22,'#3B2A1C'); px,py=r.P(x+0.45,y+0.45,22)
            for dx in (-3,0,3): r.candle(px+dx,py-1,6+(dx==0)*3)
        return f
    r.prop(4,side_table(1.0,4.0),name='side_table_1'); r.prop(12,side_table(1.0,9.0),name='side_table_2')
    armour(r,1.4,6.6); armour(r,12.4,6.6)
    chandelier(r,7,7,112,rad=26,arms=12)
    r.draw_props(); r.light(r.P(7,9),160,0.25,'warm'); r.finish(ambient=0.23)
    r.hot_wall('portrait','A',5.6,52,2.6,50,'Count Casimir Morlaine, painted in 1612. The varnish is still wet around the eyes.',at=(7.0,6.6))
    r.hot_box('armour_west',1.4,6.6,0.7,0.7,44,'A suit of plate on a stand. The visor is down, and something behind it breathes.')
    r.hot_box('armour_east',12.4,6.6,0.7,0.7,44,'Empty armour. The halberd blade is freshly oiled.')
    r.exit('stairs_up_west','U_landing',2.6,6.0,4.2,6.75,(3.4,7.4),'Up the grand staircase (A)'); r.exit('stairs_up_east','U_landing',9.8,6.0,11.4,6.75,(10.6,7.4),'Up the grand staircase (A)')
    edge_left(r,'front_door','E3','Out to the drive'); edge_right(r,'to_east_gallery','G3','East Gallery')
    door_exit(r,'A',11.0,1.6,'to_hall','hall','Long Hall'); door_exit(r,'B',10.2,1.5,'to_cloakroom','G2','Cloakroom')
    r.save('foyer')
elif which=='ballroom':
    meta=dict(id='G5',name='The Grand Ballroom',subtitle='Morlaine House · Ground floor')
    r=Room(15,12,wall_h=124,seed=5,oy=134)
    r.floor('checker','#7A766F','#3A3632')
    r.walls('#3A2A36',lower='#4A3A40',lower_h=36,kind='paper',trim='#6E5A36',accent='#4A3444')
    for u in (1.2,4.6,8.0): r.window('B',u,w=1.6,z0=26,hgt=70); drapes(r,'B',u,w=1.6,z0=26,hgt=70)
    r.door('B',10.6,w=1.4,to='G6'); r.door('A',13.0,w=1.4,to='G11')
    for u in (0.4,3.4,6.6,9.8): pillar(r,u,0.2,124)
    def balcony():
        r.box(2.0,0.0,10.0,1.4,8,'#4A3220',z=78)
        for k in range(41):
            x,y=r.P(2.0+k*0.25,1.4,86); r.d.line((x,y,x,y-10),fill=hx('#8E6F34'))
        a,b=r.P(2.0,1.4,96); c,d_=r.P(12.0,1.4,96); r.d.line((a,b,c,d_),fill=hx('#C9A961'))
        for u in [3.5,6.0,9.0]:
            px,py=r.P(u,0.7,86); r.d.rectangle((px-2,py-14,px+2,py),fill=hx('#8C8780')); r.d.ellipse((px-2,py-19,px+2,py-14),fill=hx('#C8C4B8'))
    r.prop(0.5,balcony,name='balcony',occlude=False)
    for y in (2.6,5.6,8.6): pillar(r,0.2,y,124)
    for (x,y,dr) in [(5,5,'#4A1C24'),(5.6,5.3,'#1E1A22'),(8.5,4.2,'#2E3A4A'),(9.1,4.5,'#1E1A22'),(6.5,8.0,'#5A4A6E'),(7.1,8.3,'#1E1A22'),(10,7.5,'#4A1C24'),(10.6,7.8,'#1E1A22'),(3.5,9,'#3A4A3A'),(4.1,9.3,'#1E1A22')]:
        figure(r,x,y,body='#B8B4AC',dress=dr,pose=int(x*10)%2)
    chandelier(r,6,5,118,rad=28,arms=14,strength=0.45); chandelier(r,10,8,118,rad=24,arms=12,strength=0.4)
    r.draw_props(); r.finish(ambient=0.24,moon=0.22)
    r.hot_box('dancers',5,5,0.6,0.6,56,'They stopped mid-turn when the music did. Their skin is cold, but their eyes follow the candles.',at=(5.3,6.4))
    r.hot_box('balcony',2.0,0.0,10.0,1.4,30,'The musicians\' balcony. The players up there have not moved either, but one of them is holding a bow to the strings.',z=78,at=(7,2.4))
    r.hot_box('chandelier',5,4.5,2,1,20,'Fresh candles, all of them. Someone lights this room every night.',z=108,at=(6,6))
    edge_left(r,'to_hall','hall','Long Hall')
    door_exit(r,'B',10.6,1.4,'to_music','G6','Music Room'); door_exit(r,'A',13.0,1.4,'to_dining','G11','Dining Hall')
    r.save('ballroom')
elif which=='library':
    meta=dict(id='G7',name='The Library',subtitle='Morlaine House · Ground floor')
    r=Room(12,12,wall_h=134,seed=7,oy=140)
    r.floor('parquet','#4E3622','#3B2818')
    r.walls('#2E2A22',lower='#3B2A1C',lower_h=30,kind='panel',trim='#2A1C14')
    shelf(r,'B',0.3,5.4,h=120); shelf(r,'B',6.4,5.3,h=120)
    shelf(r,'A',0.8,3.4,h=120); shelf(r,'A',8.4,3.4,h=120)
    r.fireplace('A',5.3,w=2.2); r.portrait('A',5.6,70,w=1.6,hgt=40)
    def secret():
        a=r.P(0.62,5.75,0); b=r.P(0.62,5.75,110); r.d.line((a,b),fill=hx('#4A8A4A')); r.light(r.P(1.0,5.9,10),60,0.35,'cool')
    r.prop(6.0,secret,name='secret_glow',occlude=False)
    def ladder():
        for side in (0,0.5):
            a=r.P(0.9,2.4+side,0); b=r.P(0.62,2.4+side,118); r.d.line((a,b),fill=hx('#6B4A2E'))
        for z in range(8,118,10):
            a=r.P(0.9-z/118*0.28,2.4,z); b=r.P(0.9-z/118*0.28,2.9,z); r.d.line((a,b),fill=hx('#6B4A2E'))
        r.foot(0.6,2.3,0.5,0.7)
    r.prop(3.4,ladder,name='ladder',occlude=False)
    rug(r,3.5,3.8,9.5,9.2,'#3E1E2A','#8E6F34')
    table(r,5.2,5.4,2.6,1.6,h=22,top='#4A3220')
    def tabletop():
        px,py=r.P(6.5,6.2,22); r.d.polygon([(px-6,py-1),(px,py-4),(px+6,py-1),(px,py+2)],fill=hx('#D8D0B8')); r.d.line((px,py-4,px,py+2),fill=hx('#8C8272'))
        r.candle(px+12,py-2,7); r.candle(px-12,py+1,5)
        bx,by=r.P(7.4,5.7,22); r.d.rectangle((bx-3,by-4,bx+3,by),fill=hx('#5A2028'))
        r.foot(5.2,5.4,2.6,1.6)
    r.prop(13.1,tabletop,name='table_items')
    chair(r,6.2,7.3,'-y'); chair(r,4.4,5.8,'+x')
    def armchair(x,y):
        def f():
            r.box(x,y,1.0,1.0,12,'#4A1C24'); r.box(x,y,1.0,0.25,26,'#4A1C24',z=0); r.box(x,y,0.25,1.0,20,'#3E1820',z=0)
        return f
    r.prop(12.0,armchair(8.6,3.6),name='armchair_1'); r.prop(12.0,armchair(3.0,8.6),name='armchair_2')
    def globe():
        px,py=r.P(9.6,9.0,0); r.d.line((px,py,px,py-16),fill=hx('#6B4A2E')); r.d.ellipse((px-7,py-30,px+7,py-16),fill=hx('#6E5A36')); r.d.arc((px-7,py-30,px+7,py-16),200,340,fill=hx('#8E6F34')); r.d.ellipse((px-3,py-27,px+2,py-22),fill=hx('#4A5A48'))
        r.foot(9.4,8.8,0.4,0.4)
    r.prop(18.6,globe,name='globe')
    chandelier(r,6.5,6.5,120,rad=18,arms=8,strength=0.35)
    r.draw_props(); r.light(r.P(6.5,6.2,10),90,0.4,'warm'); r.finish(ambient=0.23)
    r.hot_wall('secret_bookcase','B',5.4,0,1.0,110,'One bookcase stands a finger\'s width from the wall. Cold air, and a green light, come through the gap.',at=(1.4,5.9))
    r.hot_box('open_book',6.1,5.9,0.8,0.6,6,'A medical treatise, open at a page on diseases of the blood. The margins are full of the Count\'s handwriting.',z=22,at=(7.6,7.6))
    r.hot_box('globe',9.4,8.8,0.4,0.4,30,'An old globe. Ashford has been circled in red ink, and so have three other villages.',at=(9.6,9.8))
    r.exit('secret_stair','B7',0.35,5.3,1.0,6.3,(1.6,5.8),'Secret stair to the Laboratory (C)',locked='Play the maze score on the Music Room organ')
    edge_left(r,'to_hall','hall','Long Hall'); edge_right(r,'to_study','G8','Study')
    r.save('library')
elif which=='dining':
    meta=dict(id='G11',name='The Dining Hall',subtitle='Morlaine House · Ground floor')
    r=Room(15,11,wall_h=118,seed=9,oy=128)
    r.floor('parquet','#46301E','#35231A')
    r.walls('#3A1E22',lower='#3B2A1C',lower_h=38,kind='paper',trim='#2A1C14',accent='#4A262C')
    r.fireplace('B',4.2,w=2.4); r.portrait('B',4.4,66,w=2.0,hgt=40,face='#C8A890')
    r.door('B',8.4,w=1.4,to='G5'); r.door('A',13.2,w=1.3,to='G12')
    for u in (2.0,6.4,10.8): r.window('A',u,w=1.4,z0=32,hgt=56); drapes(r,'A',u,w=1.4,z0=32,hgt=56)
    r.portrait('A',4.4,60,w=1.0,hgt=26); r.portrait('A',8.8,60,w=1.0,hgt=26)
    tx,ty,tw,td=3.0,4.4,10.0,1.6
    for k in range(6): chair(r,tx+0.6+k*1.6,ty-0.7,'-y')
    table(r,tx,ty,tw,td,h=22,top='#3B2A1C',cloth='#6E665A')
    for k in range(6): chair(r,tx+0.6+k*1.6,ty+td+0.2,'+y')
    chair(r,tx-0.8,ty+0.55,'+x')
    def feast():
        for k in range(13):
            u=tx+0.5+k*0.75; side=ty+0.35 if k%2 else ty+td-0.35
            px,py=r.P(u,side,22); r.d.ellipse((px-3,py-1,px+3,py+1),fill=hx('#C8C4B8')); r.d.point((px,py),fill=hx(r.rng.choice(['#6E1418','#5A3E26','#4A5A2E'])))
        for u in (tx+2.5,tx+5.0,tx+7.5):
            px,py=r.P(u,ty+td/2,22); r.d.line((px,py,px,py-14),fill=hx('#8E6F34'))
            for dx in (-4,0,4): r.candle(px+dx,py-15,4)
        px,py=r.P(tx+4.0,ty+td/2,22); r.d.ellipse((px-8,py-5,px+8,py+1),fill=hx('#6B3A1E')); r.d.ellipse((px-5,py-7,px+5,py-3),fill=hx('#8A4A26'))
        px,py=r.P(tx+6.2,ty+td/2,22); r.d.polygon([(px-5,py),(px+5,py),(px+3,py-8),(px-3,py-8)],fill=hx('#6E1418'))
        for _ in range(6):
            px,py=r.P(tx+r.rng.uniform(0.5,9.5),ty+r.rng.uniform(0.3,1.3),22); r.d.point((px,py),fill=hx('#4A0A0E'))
        r.foot(tx,ty,tw,td)
    r.prop(tx+ty+tw/2+td/2+0.01,feast,name='feast')
    chandelier(r,8,5.2,104,rad=24,arms=12,strength=0.4)
    r.draw_props(); r.finish(ambient=0.23,moon=0.18)
    r.hot_box('feast',tx+3,ty,4,td,24,'A feast laid for thirteen. The meat is still warm. No one has come to eat it in a hundred years. (Eating restores health and adds Corruption.)',at=(tx+5,ty+td+1.2))
    r.hot_wall('portrait','B',4.4,66,2.0,40,'Lady Morlaine at the head of this table. Her chair, beneath the portrait, has been pulled out, waiting.',at=(1.4,5.4))
    r.hot_wall('fireplace','B',4.2,0,2.4,52,'The fire burns without wood. The ashes are bone.',at=(1.4,5.4))
    edge_left(r,'to_hall','hall','Long Hall')
    door_exit(r,'B',8.4,1.4,'to_ballroom','G5','Grand Ballroom'); door_exit(r,'A',13.2,1.3,'to_pantry','G12',"Butler's Pantry")
    r.save('dining')
elif which=='chapel':
    meta=dict(id='G18',name='The Private Chapel',subtitle='Morlaine House · Ground floor')
    r=Room(12,13,wall_h=140,seed=11,oy=146)
    r.floor('stone','#4A4741','#24221E')
    r.walls('#5A5751',kind='stone',trim='#3A3632',accent='#2E2C28')
    r.window('A',1.4,w=1.6,z0=40,hgt=70,glass='#4A1C24'); r.window('A',8.8,w=1.6,z0=40,hgt=70,glass='#4A1C24')
    r.window('B',3.0,w=1.4,z0=40,hgt=64,glass='#3A2440'); r.window('B',8.0,w=1.4,z0=40,hgt=64,glass='#3A2440')
    r.door('A',10.6,w=1.2,to='hall'); r.door('B',10.7,w=1.4,to='E_west')
    def cross():
        f=0.82
        r.wpoly('A',[(5.75,36),(6.25,36),(6.25,108),(5.75,108)],sh('#3B2418',f))
        r.wpoly('A',[(5.1,50),(6.9,50),(6.9,58),(5.1,58)],sh('#3B2418',f))
        r.d.line((r.wpt('A',5.75,36),r.wpt('A',5.75,108)),fill=hx('#5A3A24'))
        for k in range(14):
            u=5.0+r.rng.random()*2.0; z=r.rng.randint(20,110); r.d.point(r.wpt('A',u,z),fill=hx('#6E1418'))
        for k in range(60):
            u=4.6+k*0.04; z=60+12*math.sin(k*0.7)+r.rng.randint(-2,2); r.d.point(r.wpt('B',u,z),fill=hx('#7A1418'))
        for k in range(6):
            u=4.8+k*0.4
            for z in range(48,60-r.rng.randint(0,8)): r.d.point(r.wpt('B',u,z),fill=hx('#5A0E12'))
    r.prop(0.01,cross,name='desecration',occlude=False)
    def grate():
        pts=[r.P(9.2,1.0),r.P(10.2,1.0),r.P(10.2,2.0),r.P(9.2,2.0)]; r.d.polygon(pts,fill=hx('#0A0808'))
        for k in range(5):
            a=r.P(9.2+k*0.25,1.0); b=r.P(9.2+k*0.25,2.0); r.d.line((a,b),fill=hx('#5E5A55'))
        r.d.line(pts+[pts[0]],fill=hx('#7A766F'))
    r.prop(0.02,grate,name='crypt_grate',occlude=False)
    def altar():
        r.box(4.6,0.6,3.0,1.4,26,'#8C8780',left='#6E6A64',right='#4A4641')
        px,py=r.P(6.1,1.3,26); r.d.rectangle((px-8,py-2,px+8,py),fill=hx('#4A1C24'))
        for dx in (-10,10): r.d.line((px+dx,py+2,px+dx,py-8),fill=hx('#D8D0B8'))
        r.d.line((px-6,py,px-14,py+4),fill=hx('#D8D0B8'))
        r.box(4.2,2.0,3.8,0.5,6,'#6E6A64')
    r.prop(2.0,altar,name='altar')
    for row in range(5):
        y=4.0+row*1.6
        for x0 in (1.2,7.0):
            def pew(x0=x0,y=y):
                def f(): r.box(x0,y,3.8,0.45,8,'#6B4A2E'); r.box(x0,y+0.42,3.8,0.12,18,'#5A3E26')
                return f
            r.prop(y*2+x0*0.1,pew(),name=f'pew_{row}_{int(x0)}')
    rug(r,5.2,2.6,6.8,12.6,'#3E1E1A','#5A2028')
    def font():
        r.box(10.6,11.2,0.8,0.8,16,'#7A766F'); px,py=r.P(11.0,11.6,16); r.d.ellipse((px-5,py-2,px+5,py+2),fill=hx('#0A0808'))
    r.prop(22.4,font,name='font')
    def statue():
        r.box(0.4,10.4,1.0,1.0,12,'#6E6A64')
        px,py=r.P(0.9,10.9,12); r.d.polygon([(px-6,py),(px+6,py),(px+4,py-22),(px-4,py-22)],fill=hx('#8C8780')); r.d.line((px-4,py-22,px+4,py-26),fill=hx('#8C8780'))
        for k in range(5): r.d.point((px+12+k*3,py+16+k),fill=hx('#8C8780'))
    r.prop(11.8,statue,name='statue')
    for (x,y) in [(4.2,1.8),(8.0,1.8)]: candelabra(r,x,y,30)
    r.light(r.P(6,3,30),150,0.35,'red')
    r.draw_props(); r.finish(ambient=0.24,moon=0.22)
    r.hot_wall('inverted_cross','A',5.1,36,1.8,72,'The crucifix hangs upside down; beneath it, words written in blood. Father Malachai can make this place holy again.',at=(6.0,3.0))
    r.hot_box('altar',4.6,0.6,3.0,1.4,26,'The altar cloth is soaked through. The candles were snuffed with fingers.',at=(6.1,3.0))
    r.hot_box('font',10.6,11.2,0.8,0.8,16,'Holy water, turned black. It does not reflect the candles.',at=(11.0,10.6))
    r.hot_box('statue',0.4,10.4,1.0,1.0,40,'A saint, struck from its plinth. Its head is missing.',at=(1.0,12.2))
    r.exit('crypt_stair','B9',9.2,1.0,10.2,2.0,(9.7,2.8),'Down to the Family Crypt (D)',locked='Reconsecrate the chapel (Father Malachai)')
    edge_right(r,'to_west_gallery','G4','West Gallery')
    door_exit(r,'A',10.6,1.2,'to_hall','hall','Long Hall'); door_exit(r,'B',10.7,1.4,'side_door','E_west','Out to the grounds')
    r.save('chapel')
elif which=='bedroom':
    meta=dict(id='U2',name='The Master Bedchamber',subtitle='Morlaine House · Upper floor')
    r=Room(13,12,wall_h=122,seed=13,oy=132)
    r.floor('planks','#3E2A1C','#2A1C14')
    r.walls('#2A3230',lower='#3B2A1C',lower_h=34,kind='paper',trim='#2A1C14',accent='#36403C')
    for u in (1.0,10.2): r.window('A',u,w=1.3,z0=34,hgt=58); drapes(r,'A',u,w=1.3,z0=34,hgt=58,col='#2A1A2A')
    r.fireplace('B',6.0,w=2.2); r.portrait('B',6.3,70,w=1.6,hgt=36,face='#C8A890',bg='#1E2A2A')
    r.door('B',4.0,w=1.4,to='U7')
    rug(r,3.4,3.2,10.0,9.0,'#2A1A2A','#8E6F34')
    def bed():
        x,y=5.0,0.3
        r.box(x,y,3.4,0.3,52,'#2A1A14'); r.box(x,y+0.3,3.4,4.0,16,'#2A1A14')
        r.box(x+0.1,y+0.4,3.2,3.8,8,'#5A1A22',z=16)
        r.box(x+0.3,y+0.45,1.2,0.6,5,'#D8D0B8',z=24); r.box(x+1.8,y+0.45,1.2,0.6,5,'#D8D0B8',z=24)
        for (a,b) in [(x,y+0.3),(x+3.2,y+0.3),(x,y+4.1),(x+3.2,y+4.1)]: r.box(a,b,0.2,0.2,96,'#3B2A1C')
        r.box(x,y+0.3,3.4,4.0,6,'#3E1820',z=96)
        for (a,b) in [(x+0.05,y+4.15),(x+3.25,y+4.15)]:
            px,py=r.P(a,b,96); r.d.polygon([(px-3,py),(px+3,py),(px+5,py+70),(px-4,py+70)],fill=hx('#4A1820'))
    r.prop(7.0,bed,name='bed')
    def wardrobe():
        r.box(0.2,1.2,0.9,2.2,90,'#2A1A14'); a=r.P(1.1,2.3,6); b=r.P(1.1,2.3,84); r.d.line((a,b),fill=hx('#141012'))
        px,py=r.P(1.1,2.2,46); r.d.point((px,py),fill=hx('#C9A961')); px,py=r.P(1.1,2.4,46); r.d.point((px,py),fill=hx('#C9A961'))
    r.prop(2.4,wardrobe,name='wardrobe')
    def vanity():
        r.box(0.2,9.2,0.8,1.8,24,'#3B2A1C')
        r.d.polygon([r.P(0.32,9.3,22),r.P(0.32,10.9,22),r.P(0.32,10.9,66),r.P(0.32,9.3,66)],fill=hx('#6E6A64'))
        r.d.line((r.P(0.32,9.6,64),r.P(0.32,10.4,30)),fill=hx('#5A5751')); r.d.line((r.P(0.32,10.2,64),r.P(0.32,10.7,40)),fill=hx('#5A5751'))
    r.prop(10.2,vanity,name='vanity')
    def armchair():
        r.box(9.6,7.2,1.0,1.0,12,'#3E1820'); r.box(9.6,7.2,1.0,0.25,26,'#3E1820')
    r.prop(17.8,armchair,name='armchair')
    candelabra(r,4.2,0.8,28); candelabra(r,9.0,0.8,28)
    r.light(r.P(8,7),140,0.2,'warm')
    r.draw_props(); r.finish(ambient=0.22,moon=0.22)
    r.hot_box('bed',5.0,0.3,3.4,4.3,96,'The covers are turned down and pressed flat, as if for a guest. The bed has never been slept in. Something is set into the headboard.',at=(6.7,5.6))
    r.hot_box('vanity',0.2,9.2,0.8,1.8,66,'A mirror under a dust sheet. Lift it, and the room is reflected, but you are not.',at=(1.8,10.1))
    r.hot_box('wardrobe',0.2,1.2,0.9,2.2,90,'Coats cut for a man who has not changed his tailor in three hundred years.',at=(1.8,2.3))
    r.hot_wall('portrait','B',6.3,70,1.6,36,'The Count and his bride on their wedding day. Her eyes have been painted over in black.',at=(1.5,7.1))
    edge_left(r,'to_upper_hall','U_hall','Upper Hall')
    door_exit(r,'B',4.0,1.4,'to_dressing','U7','Dressing Room')
    r.save('bedroom')
if OUT:
    sc=r.export(OUT,meta); print(which,len(sc['props']),'props',len(sc['hotspots']),'hotspots',len(sc['exits']),'exits')
