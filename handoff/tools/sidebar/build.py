import sys; sys.path.insert(0,'.')
from icons import ICONS, to_svg
FIELD='/_blob/413f9d8e136a804163226f80583cfd04'
MAPIMG='/_blob/70865e29cc82cd0b4c46e593492995c6'
SPRITE='/_blob/e88e72f0ae4c4e6816e8be1204a602df'
POR={'Aldric':'/_blob/698cba3688a7a477c69a55380801972b','Elira':'/_blob/fdb1c7d1db164b421b3c775746926bd1',
     'Malachai':'/_blob/d98343dd942b3148d3b41fd83ce5a8f9','Garron':'/_blob/89fcf50294c5372ebee2ed3f90655a3c'}
GOLD='#C9A961'; DARK='#0E0C0B'; INK='#ECE4D3'; MUTED='#A89F8E'
FONTS='<link href="https://fonts.googleapis.com/css2?family=Jacquard+24&amp;family=Pixelify+Sans:wght@400;500;700&amp;family=Inter:wght@400;500;600&amp;display=swap" rel="stylesheet">'
def page(title,body,w,h,bg='#0B0A0D'):
    return f'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>{title}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
{FONTS}
<style>
body{{margin:0;background:{bg}}}
a{{color:#C9A961}}a:hover{{color:#E2C98A}}
button{{font-family:inherit;color:inherit}}
</style>
</helmet>
{body}
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":{w},"height":{h}}}}}'>
class Component extends DCLogic {{
  renderVals() {{
    return {{}};
  }}
}}
</script>
</body>
</html>
'''
def px(cells,size,color,label=None):
    # tiny pixel glyph from list of strings
    rows=len(cells); cols=len(cells[0]); d=''
    for y,r in enumerate(cells):
        for x,c in enumerate(r):
            if c=='#': d+=f'M{x} {y}h1v1h-1z'
    a=f'role="img" aria-label="{label}"' if label else 'aria-hidden="true"'
    return f'<svg {a} viewBox="0 0 {cols} {rows}" width="{size*cols}" height="{size*rows}" shape-rendering="crispEdges" style="display: block"><path fill="{color}" d="{d}"></path></svg>'
CUR=['#...','##..','###.','####','###.','##..','#...']
UP=['..#..','.###.','##.##','#...#','..#..','.###.','##.##']
LEFT=['...#','..##','.###','####','.###','..##','...#']
RIGHT=['#...','##..','###.','####','###.','##..','#...']
DIM='filter: brightness(0.72) saturate(0.6)'
def icon(name,size,dim=False,label=None):
    s=to_svg(ICONS[name],size,label)
    return f'<div style="{DIM}">{s}</div>' if dim else s
def key(k,size=16,w=None):
    pad='2px 7px'
    return f'<span style="display: inline-flex; align-items: center; justify-content: center; min-width: {w or size+10}px; height: {size+12}px; box-sizing: border-box; padding: {pad}; background: #221E1A; border: 2px solid #5A5048; box-shadow: 0 3px 0 #0E0C0B; font-size: {size}px; line-height: 1; color: #E8D49A">{k}</span>'
FRAME=f'border: 4px solid {GOLD}; box-shadow: 0 0 0 4px {DARK}'
BG=f'<img src="{FIELD}" alt="In-game field view of Ashford at night: Aldric walks up the plaza toward the stone chapel" style="position: absolute; inset: 0; width: 1920px; height: 1080px; image-rendering: pixelated">'
SHADE='<div style="position: absolute; inset: 0; background: rgba(7,6,9,0.74)"></div>'
def railbtn(name,label,state,badge=None,keyn=''):
    border={'idle':'#3A3530','hover':'#8E6F34','sel':GOLD}[state]
    bg={'idle':'#16131A','hover':'#1F1A1C','sel':'#2A2219'}[state]
    glow=f'; box-shadow: 0 0 0 3px {DARK}, 0 0 20px rgba(201,169,97,0.55)' if state=='sel' else ''
    b=''
    if badge=='up':
        b=f'<span style="position: absolute; right: -8px; top: -8px; width: 26px; height: 26px; box-sizing: border-box; background: {GOLD}; border: 3px solid {DARK}; display: flex; align-items: center; justify-content: center">{px(UP,3,DARK)}</span>'
    if badge=='quest':
        b=f'<span style="position: absolute; right: -8px; top: -8px; width: 26px; height: 26px; box-sizing: border-box; background: #B5473A; border: 3px solid {DARK}; display: flex; align-items: center; justify-content: center; font-size: 16px; font-weight: 700; color: {INK}">!</span>'
    k=f'<span style="position: absolute; right: 3px; bottom: 2px; font-size: 14px; line-height: 1; color: {MUTED}">{keyn}</span>' if keyn else ''
    return f'<button aria-label="{label}" style="position: relative; width: 88px; height: 88px; padding: 0; margin: 0; box-sizing: border-box; background: {bg}; border: 4px solid {border}{glow}; display: flex; align-items: center; justify-content: center; cursor: pointer">{icon(name,72,dim=(state=="idle"))}{b}{k}</button>'

# ---------- Closed ----------
def closed():
    rail=f'''<nav aria-label="Sidebar" style="position: absolute; left: 24px; top: 352px; width: 116px; box-sizing: border-box; padding: 10px; background: rgba(12,11,16,0.92); {FRAME}; display: flex; flex-direction: column; align-items: center; gap: 12px">
<div style="display: flex; flex-direction: column; align-items: center; gap: 2px">{icon('emblem',40)}<span style="font-size: 13px; letter-spacing: 0.14em; color: {MUTED}">X MENU</span></div>
{railbtn('profile','Profile','idle','up','1')}
{railbtn('map','Map','hover',None,'2')}
{railbtn('settings','Settings','idle',None,'3')}
</nav>'''
    tip=f'''<div role="tooltip" style="position: absolute; left: 160px; top: 526px; box-sizing: border-box; padding: 12px 18px 14px; background: rgba(12,11,16,0.96); border: 3px solid #8E6F34; box-shadow: 0 0 0 3px {DARK}; display: flex; align-items: center; gap: 18px">
<div style="display: flex; flex-direction: column; gap: 4px"><span style="font-size: 26px; font-weight: 500; line-height: 1; color: {INK}">Map</span><span style="font-size: 16px; letter-spacing: 0.08em; color: {MUTED}">Ashford · local and world</span></div>{key('2')}
</div>
<div style="position: absolute; left: 148px; top: 560px; width: 0; height: 0; border-top: 10px solid transparent; border-bottom: 10px solid transparent; border-right: 12px solid #8E6F34"></div>'''
    title=f'''<div style="position: absolute; left: 648px; top: 48px; width: 624px; box-sizing: border-box; padding: 18px 24px 22px; background: rgba(14,12,11,0.88); border: 6px solid {GOLD}; box-shadow: 0 0 0 6px {DARK}; display: flex; flex-direction: column; align-items: center; gap: 4px">
<p style="margin: 0; font-family: 'Jacquard 24', serif; font-size: 72px; line-height: 1; color: {INK}">Ashford</p>
<p style="margin: 0; font-size: 24px; letter-spacing: 0.24em; text-transform: uppercase; color: {GOLD}">The burned village</p>
</div>'''
    hints=f'''<div style="position: absolute; right: 36px; bottom: 30px; display: flex; gap: 30px; font-size: 22px; letter-spacing: 0.08em; color: #C8BFAE; background: rgba(14,12,11,0.75); padding: 10px 18px; border: 3px solid #3A3530">
<span><span style="color: #D8BC78">Z</span> Talk</span><span><span style="color: #D8BC78">X</span> Menu</span><span><span style="color: #D8BC78">Shift</span> Run</span>
</div>'''
    note=f'''<div style="position: absolute; left: 160px; top: 456px; box-sizing: border-box; padding: 8px 14px; background: rgba(12,11,16,0.9); border: 3px solid {GOLD}; box-shadow: 0 0 0 3px {DARK}; display: flex; align-items: center; gap: 10px">{px(UP,3,GOLD)}<span style="font-size: 18px; color: #E8D49A">Elira reached level 4</span></div>'''
    body=f'''<div style="position: relative; width: 1920px; height: 1080px; overflow: hidden; background: #0B0A0D; color: {INK}; font-family: 'Pixelify Sans', monospace">
{BG}
<h1 style="position: absolute; width: 1px; height: 1px; overflow: hidden; clip: rect(0 0 0 0); margin: 0">Sidebar, closed, during play</h1>
{title}
{rail}
{note}
{tip}
{hints}
</div>'''
    return page('Sidebar — closed',body,1920,1080)

# ---------- shared open sidebar ----------
PARTY=[('Aldric',164,180),('Elira',96,96),('Malachai',110,110),('Garron',131,152)]
def navitem(name,label,sub,keyn,sel,badge=None):
    border=GOLD if sel else '#2E2A30'; bg='#2A2219' if sel else '#15131A'
    glow=f'; box-shadow: 0 0 0 3px {DARK}, 0 0 22px rgba(201,169,97,0.45)' if sel else ''
    cur=f'<span style="position: absolute; left: -22px; top: 31px">{px(CUR,3,GOLD)}</span>' if sel else ''
    b=''
    if badge=='up': b=f'<span style="position: absolute; left: 62px; top: 4px; width: 24px; height: 24px; box-sizing: border-box; background: {GOLD}; border: 3px solid {DARK}; display: flex; align-items: center; justify-content: center">{px(UP,3,DARK)}</span>'
    return f'''<button aria-label="{label}" aria-current="{'page' if sel else 'false'}" style="position: relative; width: 272px; height: 92px; padding: 0 10px 0 6px; margin: 0; box-sizing: border-box; background: {bg}; border: 4px solid {border}{glow}; display: flex; align-items: center; gap: 12px; cursor: pointer; text-align: left">{cur}{icon(name,72,dim=not sel)}{b}
<span style="flex: 1; display: flex; flex-direction: column; gap: 4px"><span style="font-size: 24px; font-weight: 500; line-height: 1.1; color: {INK if sel else '#C8BFAE'}">{label}</span><span style="font-size: 15px; line-height: 1.2; color: {MUTED}">{sub}</span></span>{key(keyn,14)}</button>'''
def sidebar(active):
    nav=''.join([navitem('profile','Profile','Aldric & party','1',active=='profile','up' if active!='profile' else None),
                 navitem('map','Map','Ashford','2',active=='map'),
                 navitem('settings','Settings','Sound · keys','3',active=='settings')])
    party=''
    for n,hp,mx in PARTY:
        pct=round(100*hp/mx)
        party+=f'''<div style="display: flex; align-items: center; gap: 12px">
<div style="width: 48px; height: 48px; box-sizing: border-box; border: 3px solid #8E6F34; background: #14121A; flex-shrink: 0"><img src="{POR[n]}" alt="{n} portrait" style="width: 100%; height: 100%; display: block; image-rendering: pixelated"></div>
<div style="flex: 1; display: flex; flex-direction: column; gap: 5px"><div style="display: flex; justify-content: space-between; align-items: baseline"><span style="font-size: 18px; color: {INK}">{n}</span><span style="font-size: 14px; color: {MUTED}">{hp}/{mx}</span></div>
<div style="height: 10px; background: #1A1820; border: 2px solid {DARK}"><div style="width: {pct}%; height: 100%; background: #C8463A"></div></div></div></div>'''
    return f'''<nav aria-label="Sidebar" style="position: absolute; left: 0; top: 0; width: 320px; height: 1080px; box-sizing: border-box; padding: 32px 24px 28px; background: #0D0C11; border-right: 6px solid {GOLD}; box-shadow: 6px 0 0 {DARK}; display: flex; flex-direction: column">
<div style="display: flex; align-items: center; gap: 14px">{icon('emblem',56)}<div style="display: flex; flex-direction: column; gap: 4px"><span style="font-family: 'Jacquard 24', serif; font-size: 32px; line-height: 1; color: {INK}">The Ashen Vow</span><span style="font-size: 14px; letter-spacing: 0.16em; text-transform: uppercase; color: {MUTED}">Chapter I · Night</span></div></div>
<span style="margin: 36px 0 12px; font-size: 15px; letter-spacing: 0.2em; color: #8A8272">MENU</span>
<div style="display: flex; flex-direction: column; gap: 12px">{nav}</div>
<span style="margin: 40px 0 14px; font-size: 15px; letter-spacing: 0.2em; color: #8A8272">PARTY</span>
<div style="display: flex; flex-direction: column; gap: 12px">{party}</div>
<div style="margin-top: auto; display: flex; flex-direction: column; gap: 14px">
<div style="padding: 12px 14px; background: #15131A; border: 2px solid #2E2A30; display: flex; flex-direction: column; gap: 3px"><span style="font-size: 13px; letter-spacing: 0.18em; color: #8A8272">LOCATION</span><span style="font-size: 22px; color: {INK}">Ashford</span><span style="font-size: 15px; color: {MUTED}">Chapel square</span></div>
<div style="display: flex; flex-wrap: wrap; gap: 8px 14px; font-size: 15px; color: {MUTED}"><span>{key('Z',13)} Open</span><span>{key('X',13)} Close</span></div>
</div>
</nav>'''
def panel(inner):
    return f'''<main style="position: absolute; left: 344px; top: 24px; width: 1552px; height: 1032px; box-sizing: border-box; padding: 28px 32px; background: rgba(13,12,17,0.97); {FRAME}, 0 20px 60px rgba(0,0,0,0.6); display: flex; flex-direction: column">{inner}</main>'''
def screen(title,active,inner):
    body=f'''<div style="position: relative; width: 1920px; height: 1080px; overflow: hidden; background: #0B0A0D; color: {INK}; font-family: 'Pixelify Sans', monospace">
{BG}
{SHADE}
{sidebar(active)}
{panel(inner)}
</div>'''
    return page(title,body,1920,1080)
def label(t,mt=0):
    return f'<span style="display: block; margin-top: {mt}px; font-size: 15px; letter-spacing: 0.2em; color: #8A8272">{t}</span>'
HR='<div style="height: 2px; background: #2E2A36; margin: 20px 0"></div>'

# ---------- Profile ----------
def pips(n,fill,color,empty='#1E1B24'):
    return '<div style="display: flex; gap: 4px">'+''.join(f'<div style="width: 26px; height: 16px; box-sizing: border-box; border: 2px solid {DARK}; background: {color if i<fill else empty}"></div>' for i in range(n))+'</div>'
def bar(pct,color):
    return f'<div style="flex: 1; height: 16px; background: #1A1820; border: 2px solid {DARK}"><div style="width: {pct}%; height: 100%; background: {color}"></div></div>'
def vrow(name,control,val):
    return f'<div style="display: flex; align-items: center; gap: 14px; height: 40px"><span style="width: 120px; font-size: 16px; letter-spacing: 0.12em; color: {MUTED}">{name}</span><div style="flex: 1; display: flex">{control}</div><span style="width: 84px; text-align: right; font-size: 20px; color: {INK}">{val}</span></div>'
def stat(name,val,note):
    return f'<div style="padding: 14px 16px; background: #15131A; border: 2px solid #2E2A30; display: flex; flex-direction: column; gap: 2px"><span style="font-size: 15px; letter-spacing: 0.14em; color: {MUTED}">{name}</span><span style="font-size: 40px; line-height: 1.05; color: {INK}">{val}</span><span style="font-size: 14px; color: #8A8272">{note}</span></div>'
def skill(name,tag,desc,tagcolor='#3A3530',tagtext=MUTED):
    return f'<div style="padding: 14px 16px; background: #15131A; border: 2px solid #2E2A30; display: flex; flex-direction: column; gap: 6px"><div style="display: flex; justify-content: space-between; align-items: center; gap: 10px"><span style="font-size: 22px; color: {INK}">{name}</span><span style="font-size: 13px; letter-spacing: 0.1em; padding: 3px 8px; background: {tagcolor}; color: {tagtext}">{tag}</span></div><span style="font-family: Inter, sans-serif; font-size: 15px; line-height: 1.45; color: #C8BFAE">{desc}</span></div>'
def profile():
    tabs=''
    for n in ['Aldric','Elira','Malachai','Garron']:
        sel=n=='Aldric'
        tabs+=f'<button aria-pressed="{"true" if sel else "false"}" style="width: 150px; height: 64px; padding: 0 10px; box-sizing: border-box; background: {"#2A2219" if sel else "#15131A"}; border: 3px solid {GOLD if sel else "#2E2A30"}; display: flex; align-items: center; gap: 10px; cursor: pointer"><span style="width: 44px; height: 44px; box-sizing: border-box; border: 2px solid #8E6F34; flex-shrink: 0"><img src="{POR[n]}" alt="" style="width: 100%; height: 100%; display: block; image-rendering: pixelated"></span><span style="font-size: 18px; color: {INK if sel else "#C8BFAE"}">{n}</span>{"" if n!="Elira" else f"<span style=\"margin-left: auto\">{px(UP,3,GOLD,'Level up')}</span>"}</button>'
    head=f'''<div style="display: flex; align-items: flex-end; justify-content: space-between; gap: 24px">
<div style="display: flex; flex-direction: column; gap: 6px"><h1 style="margin: 0; font-family: 'Jacquard 24', serif; font-size: 64px; line-height: 1; font-weight: 400; color: {INK}">Profile</h1><span style="font-size: 16px; letter-spacing: 0.16em; color: {MUTED}">CHARACTER · STATS · SKILLS</span></div>
<div style="display: flex; align-items: center; gap: 10px">{key('Q')}{tabs}{key('E')}</div></div>'''
    col1=f'''<div style="display: flex; flex-direction: column; gap: 0">
<div style="position: relative; height: 520px; background: #14121A; border: 3px solid #2E2A30; overflow: hidden">
<div style="position: absolute; left: 70px; right: 70px; bottom: 54px; height: 36px; border-radius: 50%; background: #08070B"></div>
<img src="{SPRITE}" alt="Aldric in battle stance: battered full plate, greatsword raised, oxblood cape" style="position: absolute; left: 28px; bottom: 50px; width: 384px; height: 384px; image-rendering: pixelated">
<span style="position: absolute; left: 14px; top: 12px; font-size: 14px; letter-spacing: 0.14em; color: #8A8272">LEVEL 3</span>
</div>
<span style="margin-top: 18px; font-size: 34px; line-height: 1.1; color: {INK}">Aldric of Ashford</span>
<span style="margin-top: 6px; font-size: 17px; letter-spacing: 0.16em; color: {GOLD}">KNIGHT · LORD OF ASHFORD</span>
<span style="margin-top: 12px; font-family: Inter, sans-serif; font-size: 17px; line-height: 1.5; color: #C8BFAE">The wall. A veteran knight who stays standing because he swore he would. Faith anchored in his oath.</span>
</div>'''
    col2=f'''<div style="display: flex; flex-direction: column">
{label('VITALS')}
<div style="margin-top: 10px; display: flex; flex-direction: column; gap: 8px">
{vrow('LEVEL',bar(53,GOLD),'3')}
<span style="margin: -4px 0 4px 134px; font-size: 14px; color: #8A8272">64 / 120 EXP to level 4</span>
{vrow('HP',bar(91,'#C8463A'),'164/180')}
{vrow('RESOLVE',pips(5,1,GOLD),'1/5')}
{vrow('FAITH',pips(10,7,'#E8D9AE'),'7')}
{vrow('CORRUPTION',pips(10,0,'#7A4E8E'),'0')}
</div>
{label('STATS',30)}
<div style="margin-top: 10px; display: grid; grid-template-columns: 1fr 1fr; gap: 12px">
{stat('ATTACK','42','Strength 9')}{stat('DEFENSE','34','Defense 10')}{stat('SPEED','3','Slowest hero')}{stat('FAITH','7','Resists magic')}
</div>
<div style="margin-top: 16px; display: flex; gap: 8px; flex-wrap: wrap"><span style="font-size: 14px; padding: 4px 10px; background: #8E6F34; color: {DARK}">+50% VS UNDEAD · OATH STRIKE</span></div>
<div style="margin-top: 16px"><div style="padding: 12px 16px; border: 2px dashed #3A3530; font-family: Inter, sans-serif; font-size: 15px; line-height: 1.45; color: {MUTED}"><span style="font-family: 'Pixelify Sans', monospace; color: #C8BFAE">Weak point · </span>Slowest hero. Can't interrupt casters; he endures them.</div></div>
</div>'''
    col3=f'''<div style="display: flex; flex-direction: column; gap: 12px">
{label('SKILLS')}
{skill('Attack','SLASH','A plain sword blow at one foe.')}
{skill('Oath Strike','2 RESOLVE','A sworn blow. Heavy damage to one foe, +50% against the undead.',GOLD,DARK)}
{skill('Guard','SELF','Halves damage taken until his next turn and gains 1 Resolve.')}
{label('PASSIVE',10)}
{skill('Oathbound','ALWAYS','Below 30% HP he cannot be Dominated and gains +3 Faith.','#3E1E1A','#E8C8B8')}
</div>'''
    foot=f'<div style="margin-top: auto; display: flex; justify-content: flex-end; gap: 22px; font-size: 16px; color: {MUTED}"><span>{key("Q",13)} {key("E",13)} Change hero</span><span>{key("X",13)} Back</span></div>'
    inner=f'''{head}{HR}<div style="display: grid; grid-template-columns: 440px 1fr 440px; gap: 40px">{col1}{col2}{col3}</div>{foot}'''
    return screen('Sidebar — Profile','profile',inner)

# ---------- Map ----------
PLACES=[(1,'Chapel of St. Ashford',200,368),(2,'Wooden bridge',321,313),(3,"Herbalist's hut",450,341),(4,'Town Hall',501,211),
        (5,'The Ashen Cup',717,320),(6,'Library',736,208),(7,"Widow Hale's cottage",834,278),(8,'Storeroom · market',603,300),
        (9,'Graveyard',501,501),(10,'Park',987,407)]
def pin(n,size=28,fs=15):
    return f'<span style="width: {size}px; height: {size}px; box-sizing: border-box; background: {GOLD}; border: 3px solid {DARK}; display: inline-flex; align-items: center; justify-content: center; font-size: {fs}px; font-weight: 700; color: {DARK}; flex-shrink: 0">{n}</span>'
def mapscreen():
    pins=''.join(f'<div style="position: absolute; left: {x-14}px; top: {y-14}px">{pin(n)}</div>' for n,_,x,y in PLACES)
    you=f'''<div style="position: absolute; left: 224px; top: 390px; display: flex; flex-direction: column; align-items: center">
<span style="padding: 3px 8px; background: {INK}; border: 3px solid {DARK}; font-size: 14px; font-weight: 700; color: {DARK}">YOU</span>
<span style="width: 0; height: 0; border-left: 9px solid transparent; border-right: 9px solid transparent; border-top: 11px solid {INK}"></span>
<span style="margin-top: 2px; width: 14px; height: 14px; box-sizing: border-box; background: #B5473A; border: 3px solid {INK}; box-shadow: 0 0 0 3px {DARK}"></span>
</div>'''
    quest=f'''<div style="position: absolute; right: 8px; top: 354px; display: flex; align-items: center; gap: 8px">
<span style="padding: 6px 10px; background: rgba(12,11,16,0.92); border: 3px solid #B5473A; font-size: 15px; color: {INK}">Road to Morlaine House</span>
<span style="width: 32px; height: 32px; box-sizing: border-box; background: #B5473A; border: 3px solid {DARK}; display: flex; align-items: center; justify-content: center; font-size: 20px; font-weight: 700; color: {INK}">!</span>
</div>'''
    west=f'''<div style="position: absolute; left: 8px; top: 96px; display: flex; align-items: center; gap: 8px; padding: 5px 10px; background: rgba(12,11,16,0.88); border: 2px solid #5A5048">{px(LEFT,3,'#E8D49A')}<span style="font-size: 15px; color: #E8D49A">Road to Saint Jude's</span></div>'''
    mapbox=f'''<div style="position: relative; width: 1132px; height: 669px; box-sizing: border-box; border: 6px solid #3A3530; box-shadow: 0 0 0 3px {DARK}; background: #07070A">
<img src="{MAPIMG}" alt="Ashford at night from above: the chapel and bridge on the west, the river and walled graveyard, the council hall with its clock, the market and square, the park and ponds on the east" style="position: absolute; left: 0; top: 0; width: 1120px; height: 657px; image-rendering: pixelated">
{pins}{west}<div style="position: absolute; right: 8px; top: 586px; display: flex; align-items: center; gap: 8px; padding: 5px 10px; background: rgba(12,11,16,0.88); border: 2px solid #5A5048"><span style="font-size: 15px; color: #E8D49A">South road</span>{px(RIGHT,3,'#E8D49A')}</div>{quest}{you}
</div>'''
    places=''.join(f'<div style="display: flex; align-items: center; gap: 12px; height: 32px">{pin(n,26,14)}<span style="font-size: 18px; color: {INK if n!=1 else "#E8D49A"}">{t}</span></div>' for n,t,_,_ in PLACES)
    legend=f'''<div style="display: flex; flex-direction: column; gap: 6px">
<div style="display: flex; align-items: center; gap: 12px; height: 32px"><span style="width: 26px; display: flex; justify-content: center"><span style="width: 14px; height: 14px; box-sizing: border-box; background: #B5473A; border: 3px solid {INK}; box-shadow: 0 0 0 3px {DARK}"></span></span><span style="font-size: 18px; color: {INK}">You · Aldric</span></div>
<div style="display: flex; align-items: center; gap: 12px; height: 32px"><span style="width: 26px; height: 26px; box-sizing: border-box; background: #B5473A; border: 3px solid {DARK}; display: flex; align-items: center; justify-content: center; font-size: 16px; font-weight: 700; color: {INK}">!</span><span style="font-size: 18px; color: {INK}">Main quest</span></div>
<div style="display: flex; align-items: center; gap: 12px; height: 32px"><span style="width: 26px; display: flex; justify-content: center">{px(LEFT,3,'#E8D49A')}</span><span style="font-size: 18px; color: {INK}">Exit to world map</span></div>
</div>'''
    right=f'''<div style="width: 336px; display: flex; flex-direction: column">
{label('PLACES')}<div style="margin-top: 10px; display: flex; flex-direction: column; gap: 4px">{places}</div>
{label('LEGEND',28)}<div style="margin-top: 10px">{legend}</div>
</div>'''
    tabs=f'''<div style="display: flex; align-items: center; gap: 10px">{key('LB',14)}
<button aria-pressed="true" style="height: 48px; padding: 0 22px; box-sizing: border-box; background: #2A2219; border: 3px solid {GOLD}; font-size: 20px; color: {INK}; cursor: pointer">Local</button>
<button aria-pressed="false" style="height: 48px; padding: 0 22px; box-sizing: border-box; background: #15131A; border: 3px solid #2E2A30; font-size: 20px; color: #C8BFAE; cursor: pointer">World</button>{key('RB',14)}</div>'''
    head=f'''<div style="display: flex; align-items: flex-end; justify-content: space-between; gap: 24px">
<div style="display: flex; flex-direction: column; gap: 6px"><h1 style="margin: 0; font-family: 'Jacquard 24', serif; font-size: 64px; line-height: 1; font-weight: 400; color: {INK}">Ashford</h1><span style="font-size: 16px; letter-spacing: 0.16em; color: {MUTED}">LOCAL MAP · THE BURNED VILLAGE · NIGHT</span></div>{tabs}</div>'''
    obj=f'''<div style="display: flex; gap: 12px; margin-top: 20px">
<div style="width: 1132px; box-sizing: border-box; padding: 14px 20px 16px; background: #15131A; border: 3px solid #2E2A36; display: flex; align-items: center; gap: 18px">
<span style="width: 40px; height: 40px; box-sizing: border-box; background: #B5473A; border: 3px solid {DARK}; display: flex; align-items: center; justify-content: center; font-size: 24px; font-weight: 700; color: {INK}; flex-shrink: 0">!</span>
<div style="display: flex; flex-direction: column; gap: 4px"><span style="font-size: 14px; letter-spacing: 0.18em; color: {GOLD}">MAIN QUEST · THE ASHEN VOW</span><span style="font-size: 22px; color: {INK}">Follow the road to Morlaine House. Reach his gate before dusk.</span></div>
</div>
<div style="flex: 1; display: flex; flex-direction: column; justify-content: center; gap: 8px; font-size: 16px; color: {MUTED}"><span>{key('Z',13)} Set a marker</span><span>{key('X',13)} Back</span></div>
</div>'''
    inner=f'''{head}{HR}<div style="display: flex; gap: 12px">{mapbox}{right}</div>{obj}'''
    return screen('Sidebar — Map','map',inner)

# ---------- Settings ----------
def seg(opts,sel):
    return '<div style="display: flex; gap: 6px">'+''.join(f'<button aria-pressed="{"true" if o==sel else "false"}" style="width: 118px; height: 40px; box-sizing: border-box; background: {"#2A2219" if o==sel else "#15131A"}; border: 3px solid {GOLD if o==sel else "#2E2A30"}; font-size: 17px; color: {INK if o==sel else "#C8BFAE"}; cursor: pointer">{o}</button>' for o in opts)+'</div>'
def slider(v,name):
    n=v//10
    blocks=''.join(f'<div style="width: 28px; height: 20px; box-sizing: border-box; border: 2px solid {DARK}; background: {GOLD if i<n else "#221F28"}"></div>' for i in range(10))
    return f'<div role="slider" aria-label="{name}" aria-valuenow="{v}" aria-valuemin="0" aria-valuemax="100" style="display: flex; align-items: center; gap: 12px"><div style="display: flex; gap: 4px">{blocks}</div><span style="width: 40px; text-align: right; font-size: 18px; color: {INK}">{v}</span></div>'
def cycle(v):
    return f'<div style="display: flex; align-items: center; gap: 14px">{px(LEFT,3,"#8E6F34")}<span style="width: 200px; text-align: center; font-size: 19px; color: {INK}">{v}</span>{px(RIGHT,3,"#8E6F34")}</div>'
def toggle(on):
    return seg(['On','Off'],'On' if on else 'Off')
def keys(*ks):
    return '<div style="display: flex; gap: 6px; align-items: center">'+''.join(key(k,14) for k in ks)+'</div>'
def srow(name,control,focus=False):
    st=f'background: #221C16; box-shadow: inset 0 0 0 2px {GOLD}' if focus else 'background: transparent'
    cur=f'<span style="position: absolute; left: -20px; top: 15px">{px(CUR,3,GOLD)}</span>' if focus else ''
    return f'<div style="position: relative; display: flex; align-items: center; justify-content: space-between; height: 54px; padding: 0 12px; border-bottom: 2px solid #221F28; {st}">{cur}<span style="font-size: 20px; color: {INK if focus else "#DDD5C4"}">{name}</span>{control}</div>'
def section(t,rows,mt=0):
    return f'<section style="margin-top: {mt}px"><h2 style="margin: 0 0 8px; font-size: 24px; font-weight: 500; letter-spacing: 0.14em; color: {GOLD}">{t}</h2>{rows}</section>'
def settings():
    left=section('AUDIO',srow('Master',slider(80,'Master'))+srow('Music',slider(70,'Music'))+srow('Sound effects',slider(80,'Sound effects'))+srow('Ambience',slider(60,'Ambience')))+\
         section('DISPLAY',srow('Window mode',cycle('Fullscreen'))+srow('Pixel scale',cycle('Whole pixels · auto'))+srow('Ambient motion',seg(['Full','Reduced','Off'],'Full'),True)+srow('Screen shake',toggle(True))+srow('Brightness',slider(50,'Brightness')),32)
    right=section('GAMEPLAY',srow('Text speed',seg(['Slow','Normal','Fast'],'Normal'))+srow('Battle animations',cycle('Full'))+srow('Danger warnings',toggle(True))+srow('Language',cycle('English')))+\
          section('CONTROLS',srow('Move',keys('Arrows','WASD'))+srow('Confirm · Talk',keys('Z','Enter'))+srow('Cancel · Menu',keys('X','Esc'))+srow('Run',keys('Shift'))+srow('Profile · Map · Settings',keys('1','2','3')),32)
    head=f'''<div style="display: flex; align-items: flex-end; justify-content: space-between; gap: 24px">
<div style="display: flex; flex-direction: column; gap: 6px"><h1 style="margin: 0; font-family: 'Jacquard 24', serif; font-size: 64px; line-height: 1; font-weight: 400; color: {INK}">Settings</h1><span style="font-size: 16px; letter-spacing: 0.16em; color: {MUTED}">SOUND · DISPLAY · GAMEPLAY · CONTROLS</span></div>
<span style="font-size: 16px; color: #8A8272">Changes are saved as you make them</span></div>'''
    foot=f'''<div style="margin-top: auto; display: flex; align-items: flex-end; justify-content: space-between; gap: 32px">
<div style="width: 760px; box-sizing: border-box; padding: 12px 16px; background: #15131A; border: 2px solid #2E2A30; display: flex; flex-direction: column; gap: 4px"><span style="font-size: 14px; letter-spacing: 0.18em; color: {GOLD}">AMBIENT MOTION</span><span style="font-family: Inter, sans-serif; font-size: 16px; line-height: 1.45; color: #C8BFAE">Moving water, wind in the grass and trees, fireflies and falling leaves. Reduced halves the movement; Off shows the art still.</span></div>
<div style="display: flex; gap: 12px">
<button style="height: 52px; padding: 0 22px; box-sizing: border-box; background: #15131A; border: 3px solid #2E2A30; font-size: 18px; color: #C8BFAE; cursor: pointer">Restore defaults</button>
<button style="height: 52px; padding: 0 22px; box-sizing: border-box; background: #1E1214; border: 3px solid #8A3A30; font-size: 18px; color: #E8C8B8; cursor: pointer">Quit to title</button>
<button style="height: 52px; padding: 0 28px; box-sizing: border-box; background: {GOLD}; border: 3px solid {DARK}; box-shadow: 0 0 0 3px #8E6F34; font-size: 18px; font-weight: 700; color: {DARK}; cursor: pointer">Back</button>
</div></div>'''
    inner=f'''{head}{HR}<div style="display: grid; grid-template-columns: 1fr 1fr; gap: 56px">{'<div>'+left+'</div>'}{'<div>'+right+'</div>'}</div>{foot}'''
    return screen('Sidebar — Settings','settings',inner)

# ---------- Icon sheet ----------
SW=[('#0E0C0B','Outline'),('#3A3640','Iron dark'),('#6E6A72','Iron'),('#A8A4AE','Iron light'),('#DAD6DE','Glint'),('#8E6F34','Gold dark'),
    ('#C9A961','Holy gold'),('#E8D49A','Gold light'),('#D8C79A','Parchment'),('#B39B66','Parchment shade'),('#B5473A','Blood red'),('#4F7896','River')]
def iconcard(name,title,purpose,badge):
    sizes=''.join(f'<div style="display: flex; flex-direction: column; align-items: center; gap: 8px; justify-content: flex-end"><div style="height: 72px; display: flex; align-items: flex-end">{to_svg(ICONS[name],s)}</div><span style="font-family: Inter, sans-serif; font-size: 14px; color: #8A8272">{s} px · {s//24}×</span></div>' for s in (24,48,72))
    states=''.join(f'<div style="display: flex; flex-direction: column; align-items: center; gap: 8px">{railbtn(name,title,st,badge if st=="idle" else None)}<span style="font-family: Inter, sans-serif; font-size: 14px; color: #8A8272">{lab}</span></div>' for st,lab in (('idle','Idle' + (' + badge' if badge else '')),('hover','Hover · focus'),('sel','Open')))
    return f'''<article style="box-sizing: border-box; padding: 28px; background: #121016; border: 3px solid #2E2A36; display: flex; flex-direction: column; gap: 20px">
<div style="display: flex; flex-direction: column; gap: 6px"><h2 style="margin: 0; font-family: 'Pixelify Sans', monospace; font-size: 30px; font-weight: 500; color: {INK}">{title}</h2><p style="margin: 0; font-size: 16px; line-height: 1.45; color: #B8B0A0">{purpose}</p></div>
<div style="height: 200px; background: #1A1820; display: flex; align-items: center; justify-content: center">{to_svg(ICONS[name],144,title+' icon at 6×')}</div>
<div style="display: flex; justify-content: space-around; align-items: flex-end">{sizes}</div>
<div style="height: 2px; background: #2E2A36"></div>
<div style="display: flex; justify-content: space-between">{states}</div>
</article>'''
def iconsheet():
    cards=iconcard('profile','Profile','Opens the character sheet: stats, Faith, skills, for each hero.','up')+\
          iconcard('map','Map','Opens the map of the current place, with a tab for the world map.','quest')+\
          iconcard('settings','Settings','Opens sound, display, gameplay and control settings.',None)
    sw=''.join(f'<div style="display: flex; align-items: center; gap: 10px"><span style="width: 32px; height: 32px; background: {c}; border: 2px solid #2E2A36; flex-shrink: 0"></span><span style="display: flex; flex-direction: column"><span style="font-size: 15px; color: {INK}">{n}</span><span style="font-size: 13px; color: #8A8272">{c}</span></span></div>' for c,n in SW)
    spec=''.join(f'<li style="margin: 0 0 10px">{t}</li>' for t in [
        'Each icon is a 24 × 24 PNG. Show it at 3× (72 px) in the 1920 × 1080 interface, with Nearest filtering.',
        'Keys: X or Esc opens and closes the sidebar; 1, 2, 3 jump to Profile, Map, Settings. Controller: Start opens, up and down move, A opens, B closes.',
        'Opening the sidebar pauses the world: no walking, no encounters, no clock.',
        'Focus returns to the last item used. Idle icons are drawn at about 75% brightness; the open one gets the gold frame and glow.',
        'Badges: gold arrow when a hero can level up; red ! when the quest marker changes.'])
    body=f'''<div style="box-sizing: border-box; width: 1440px; height: 1380px; padding: 72px; background: #0B0A0D; color: {INK}; font-family: Inter, sans-serif; display: flex; flex-direction: column">
<h1 style="margin: 0; font-family: 'Jacquard 24', serif; font-size: 72px; line-height: 1; font-weight: 400; color: {INK}">Sidebar icons</h1>
<p style="margin: 14px 0 0; max-width: 1000px; font-size: 20px; line-height: 1.5; color: #B8B0A0">Three pixel icons for the in-game sidebar, drawn on a 24-pixel grid with a dark outline, in the iron, gold and parchment of the Ashen Vow.</p>
<div style="margin-top: 40px; display: grid; grid-template-columns: repeat(3, 1fr); gap: 40px">{cards}</div>
<div style="margin-top: 48px; display: grid; grid-template-columns: 300px 1fr 1fr; gap: 48px">
<div style="display: flex; flex-direction: column; gap: 14px"><h2 style="margin: 0; font-family: 'Pixelify Sans', monospace; font-size: 24px; font-weight: 500; color: {GOLD}">Emblem</h2><div style="width: 160px; height: 160px; background: #1A1820; display: flex; align-items: center; justify-content: center">{to_svg(ICONS['emblem'],96,'The Ashen Vow emblem: a gold cross in a ring')}</div><p style="margin: 0; font-size: 15px; line-height: 1.45; color: #B8B0A0">The cross in a ring from Aldric's tabard, at the top of the sidebar.</p></div>
<div style="display: flex; flex-direction: column; gap: 14px"><h2 style="margin: 0; font-family: 'Pixelify Sans', monospace; font-size: 24px; font-weight: 500; color: {GOLD}">Palette</h2><div style="display: grid; grid-template-columns: 1fr 1fr; gap: 12px 20px">{sw}</div></div>
<div style="display: flex; flex-direction: column; gap: 14px"><h2 style="margin: 0; font-family: 'Pixelify Sans', monospace; font-size: 24px; font-weight: 500; color: {GOLD}">For the game</h2><ul style="margin: 0; padding-left: 20px; font-size: 16px; line-height: 1.5; color: #DDD5C4">{spec}</ul></div>
</div>
</div>'''
    return page('Sidebar icons',body,1440,1380)

out='root/project/menu/'
open(out+'Icons.dc.html','w').write(iconsheet())
open(out+'Closed.dc.html','w').write(closed())
open(out+'Profile.dc.html','w').write(profile())
open(out+'Map.dc.html','w').write(mapscreen())
open(out+'Settings.dc.html','w').write(settings())
# PNG exports of the icons for the game
from PIL import Image
from icons import PAL
import os; os.makedirs('png',exist_ok=True)
for k,g in ICONS.items():
    im=Image.new('RGBA',(24,24),(0,0,0,0))
    for y in range(24):
        for x in range(24):
            c=g[y][x]
            if c!='.': im.putpixel((x,y),tuple(int(PAL[c][j:j+2],16) for j in (1,3,5))+(255,))
    im.save(f'png/icon_{k}.png'); im.resize((72,72),Image.NEAREST).save(f'png/icon_{k}_3x.png')
print('ok')
