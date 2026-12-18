"""Design-canvas boards for the expanded world map: WorldMap2 (art + UI) and WorldArt2 (art only), 3840x2160.
The UI is laid out in 1920x1080 design units and scaled 2x over the 3840x2160 art (same look as the first world-map board)."""
import json, sys, math
sys.path.insert(0, '/home/claude/ashford')
import worldmap2 as W

BLOB = sys.argv[1]; POR = '/_blob/698cba3688a7a477c69a55380801972b'
K = W.K2 / 2           # ref px -> 1920 design units
meta = json.load(open('/home/claude/ashford/out/world_map2_meta.json'))
D = meta['detail']


def scr(u, v, zhint=24):
    x, y = W.R(u, v, zhint); h, _ = W.ground_z(x, y)
    sx, sy = W.toscreen(x, y, max(h, zhint if zhint < 20 else h))
    return sx / 2, sy / 2


def scr_world(p):
    sx, sy = W.toscreen(*p); return sx / 2, sy / 2


BAN = "position:absolute; transform:translate(-50%,-50%); display:flex; flex-direction:column; align-items:center; padding:6px 20px 7px; background:linear-gradient(#E9DCBC,#CDB98E); border:3px solid #3A2A18; box-shadow:0 0 0 2px #B89A5E inset, 0 4px 0 rgba(0,0,0,.45); white-space:nowrap"
SH = "text-shadow:2px 0 #000,-2px 0 #000,0 2px #000,0 -2px #000"
ICONS = {
    'main': '<path d="M8 0 L10 6 L16 8 L10 10 L8 16 L6 10 L0 8 L6 6 Z" fill="#F2C24E" stroke="#3A2A0A" stroke-width="1"/><rect x="7" y="7" width="2" height="2" fill="#FFF3C0"/>',
    'side': '<path d="M8 1 L15 8 L8 15 L1 8 Z" fill="#6FB4E8" stroke="#0E2234" stroke-width="1"/><path d="M8 4 L12 8 L8 12 L4 8 Z" fill="#BFE2FA"/>',
    'ancient': '<rect x="1" y="5" width="3" height="10" fill="#A8A498"/><rect x="12" y="5" width="3" height="10" fill="#A8A498"/><rect x="1" y="3" width="14" height="2" fill="#C8C4B8"/><rect x="6" y="8" width="4" height="7" fill="#A8A498"/><rect x="0" y="15" width="16" height="1" fill="#6E6A60"/><rect x="7" y="0" width="2" height="3" fill="#C8C4B8"/>',
    'location': '<rect x="2" y="6" width="12" height="9" fill="#C9A961"/><rect x="2" y="3" width="2" height="3" fill="#C9A961"/><rect x="7" y="1" width="2" height="5" fill="#C9A961"/><rect x="12" y="3" width="2" height="3" fill="#C9A961"/><rect x="7" y="10" width="2" height="5" fill="#2A1E10"/><rect x="4" y="8" width="1" height="2" fill="#2A1E10"/><rect x="11" y="8" width="1" height="2" fill="#2A1E10"/>',
    'dungeon': '<path d="M2 15 L2 7 Q2 2 8 2 Q14 2 14 7 L14 15 Z" fill="#8C8780"/><path d="M5 15 L5 8 Q5 5 8 5 Q11 5 11 8 L11 15 Z" fill="#1A1416"/><rect x="7" y="9" width="2" height="2" fill="#D9694F"/>',
    'shop': '<circle cx="8" cy="8" r="6.5" fill="#D8B04A" stroke="#4A3410" stroke-width="1"/><rect x="7" y="4" width="2" height="8" fill="#7A5A1A"/><rect x="5" y="6" width="6" height="1" fill="#7A5A1A"/>',
    'rest': '<path d="M8 1 Q12 6 11 10 Q10 14 8 14 Q5 14 5 10 Q5 7 8 1 Z" fill="#F08A3A"/><path d="M8 6 Q10 9 9.5 11 Q9 13 8 13 Q6.5 13 6.6 11 Q6.8 9 8 6 Z" fill="#FFE08A"/><rect x="3" y="14" width="10" height="2" fill="#5A3A20"/>',
}


def icon(kind, x, y, s=28):
    return f'<div style="position:absolute; left:{x:.1f}px; top:{y:.1f}px; width:{s}px; height:{s}px; filter:drop-shadow(0 2px 0 rgba(0,0,0,.6))"><svg width="{s}" height="{s}" viewBox="0 0 16 16" shape-rendering="crispEdges">{ICONS[kind]}</svg></div>'


def banner(x, y, title, sub=None, big=False, icons=()):
    fs = 34 if big else 26
    h = f'<div style="{BAN}; left:{x:.1f}px; top:{y:.1f}px"><p style="margin:0; font-family:\'Jacquard 24\',serif; font-size:{fs}px; line-height:1; color:#2A1C10">{title}</p>'
    if sub: h += f'<p style="margin:2px 0 0; font-family:\'Pixelify Sans\',monospace; font-size:14px; line-height:1.1; letter-spacing:.06em; color:#5A4428">{sub}</p>'
    h += '</div>'
    w = len(title.replace('&amp;', '&')) * (fs * .42) + 46
    for k, kind in enumerate(icons):
        h += icon(kind, x + w / 2 + 6 + k * 32, y - 14)
    return h


def label(x, y, text):
    return f'<p style="position:absolute; left:{x:.1f}px; top:{y:.1f}px; transform:translateX(-50%); margin:0; font-family:\'Pixelify Sans\',monospace; font-size:15px; color:#ECE4D3; white-space:nowrap; {SH}">{text}</p>'


p = lambda u, v: (u * K, v * K)
parts = []
# banners: placed like the labels on the painted reference (ref px -> design units), Ashford in place of Elderwood
B = [
    (p(672, 118), 'Saint Jude’s Church &amp; Graveyard', 'The old church on the hill', False, ('rest', 'side')),
    (p(693, 318), 'Ashford', 'Your town · 200 souls', True, ('location', 'rest')),
    (p(818, 176), 'The Whispering Path', None, False, ()),
    (p(1056, 186), 'Stonebridge Crossing', None, False, ()),
    (p(1040, 262), 'Lake Veridian', 'The Great Lake', True, ()),
    (p(900, 322), 'Lakeside Road', None, False, ()),
    (p(963, 78), 'The Shadowed Trail', None, False, ()),
    (p(1020, 38), 'The Splitwood Forest', None, False, ('dungeon',)),
    (p(1178, 104), 'The Hollow Ridge Path', None, False, ()),
    (p(1546, 268), 'Morlaine House', 'The vampire’s estate', False, ('main',)),
    (p(262, 352), 'Frostcrown Ridge', None, False, ()),
    (p(508, 476), 'The Watcher’s Keep', 'Fortress of the old order', False, ('location',)),
    (p(842, 566), 'The Ironspine Pass', None, False, ()),
    (p(1474, 563), 'The Drowned Ruins', 'Ancient relics', False, ('ancient', 'dungeon')),
    (p(380, 716), 'The Fallen Shrine', None, False, ('ancient',)),
    (p(723, 765), 'Greenholt Fields', 'Farms and the old mill', False, ('side', 'shop')),
    (p(1372, 812), 'The Sorrowing Marsh', None, False, ('dungeon',)),
]
for (x, y), t, s, big, ic in B:
    parts.append(banner(x, y, t, s, big, ic))
lab = [(p(845, 250), 'Traveller’s Camp'), (p(1060, 334), 'Fisher’s Dock'), (p(500, 214), 'The Undercroft')]
for (x, y), t in lab: parts.append(label(x, y, t))
parts.append(icon('shop', p(845, 250)[0] + 64, p(845, 250)[1] - 4, 22)); parts.append(icon('rest', p(845, 250)[0] + 88, p(845, 250)[1] - 4, 22))
parts.append(icon('dungeon', p(500, 214)[0] - 76, p(500, 214)[1] - 4, 24))
# objective route: Ashford -> Whispering Path -> Stonebridge -> Hollow Ridge -> Morlaine House
route_ref = [(760, 222, 24), (820, 205, 24), (880, 196, 24), (912, 192, 24)]
pin = (688 * W.K2 - 96, 262 * W.K2 - 66)
pts = [(pin[0] / 2, pin[1] / 2)] + [scr(u, v, z) for u, v, z in route_ref]
sb = D.get('stonebridge')
if sb:
    x0, y0 = W.R(912, 192, 24); x1, y1 = W.R(1050, 175, 30)
    pts += [((W.toscreen(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, 40)[0]) / 2, (W.toscreen(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, 40)[1]) / 2) for t in (.25, .5, .75, 1)]
pts += [scr(u, v, z) for u, v, z in [(1110, 152, 40), (1150, 125, 60), (1230, 135, 90), (1320, 160, 110), (1420, 185, 125), (1520, 205, 130), (1570, 212, 130)]]
pl = ' '.join(f'{x:.1f},{y:.1f}' for x, y in pts)
svg = (f'<svg style="position:absolute; left:0; top:0" width="1920" height="1080" viewBox="0 0 1920 1080">'
       f'<polyline points="{pl}" fill="none" stroke="#1A1208" stroke-width="9" stroke-linecap="square" stroke-linejoin="round" stroke-dasharray="2 14"/>'
       f'<polyline points="{pl}" fill="none" stroke="#F2C24E" stroke-width="5" stroke-linecap="square" stroke-linejoin="round" stroke-dasharray="2 14"/></svg>')
pinx, piny = pin[0] / 2, pin[1] / 2
pin_html = (f'<div style="position:absolute; left:{pinx - 30:.1f}px; top:{piny - 86:.1f}px; display:flex; flex-direction:column; align-items:center">'
            f'<div style="width:60px; height:60px; box-sizing:border-box; border:4px solid #F2C24E; background:#140F0C; box-shadow:0 0 0 3px #1A1208, 0 0 18px rgba(242,194,78,.7)"><img src="{POR}" alt="Aldric" style="width:48px; height:48px; margin:2px; image-rendering:pixelated"></div>'
            f'<div style="width:0; height:0; border-left:10px solid transparent; border-right:10px solid transparent; border-top:14px solid #F2C24E"></div>'
            f'<p style="margin:4px 0 0; font-family:\'Pixelify Sans\',monospace; font-weight:700; font-size:15px; letter-spacing:.12em; color:#F2C24E; {SH}">YOU ARE HERE</p></div>')
compass = '''<div style="position:absolute; left:22px; top:14px; width:112px; height:112px; filter:drop-shadow(0 3px 0 rgba(0,0,0,.6))"><svg width="112" height="112" viewBox="0 0 66 66" shape-rendering="crispEdges">
<circle cx="33" cy="33" r="22" fill="none" stroke="#C9A961" stroke-width="2"/><circle cx="33" cy="33" r="17" fill="none" stroke="#6E5A2E" stroke-width="1"/>
<path d="M33 6 L37 29 L33 33 L29 29 Z" fill="#E8D49A"/><path d="M33 60 L37 37 L33 33 L29 37 Z" fill="#8E6F34"/><path d="M6 33 L29 29 L33 33 L29 37 Z" fill="#8E6F34"/><path d="M60 33 L37 29 L33 33 L37 37 Z" fill="#E8D49A"/>
<path d="M33 12 L35 31 L33 33 L31 31 Z" fill="#F7EBC4"/><rect x="31" y="31" width="4" height="4" fill="#2A1C10"/>
<text x="33" y="5" text-anchor="middle" font-family="Pixelify Sans" font-size="7" fill="#ECE4D3">N</text><text x="33" y="66" text-anchor="middle" font-family="Pixelify Sans" font-size="7" fill="#ECE4D3">S</text>
<text x="2" y="35.5" font-family="Pixelify Sans" font-size="7" fill="#ECE4D3">W</text><text x="60" y="35.5" font-family="Pixelify Sans" font-size="7" fill="#ECE4D3">E</text></svg></div>'''
legend_rows = ''.join(f'<div style="display:flex; align-items:center; gap:10px"><svg width="20" height="20" viewBox="0 0 16 16" shape-rendering="crispEdges">{ICONS[k]}</svg><span>{t}</span></div>'
                      for k, t in (('main', 'Main Quest'), ('side', 'Side Quest'), ('ancient', 'Ancient'), ('dungeon', 'Dungeon'), ('shop', 'Shop'), ('rest', 'Rest Point')))
legend = (f'<div style="position:absolute; left:22px; top:136px; display:flex; flex-direction:column; gap:8px; padding:12px 16px 12px 12px; background:rgba(12,10,9,.86); border:3px solid #3A3530; '
          f'box-shadow:0 0 0 2px #6E5A2E inset; font-family:\'Pixelify Sans\',monospace; font-size:15px; color:#ECE4D3">{legend_rows}</div>')
objective = ('<div style="position:absolute; left:160px; top:18px; width:430px; box-sizing:border-box; padding:12px 18px 14px; background:rgba(12,10,9,.86); border:3px solid #3A3530; font-family:\'Pixelify Sans\',monospace; color:#ECE4D3">'
             '<p style="margin:0 0 6px; font-size:14px; letter-spacing:.2em; color:#A89F8E">CURRENT OBJECTIVE</p>'
             '<p style="margin:0; font-size:19px; line-height:1.35">Follow the road to <span style="color:#F2C24E">Morlaine House</span>. Reach his gate before dusk.</p></div>')
title = ('<div style="position:absolute; right:26px; top:18px; display:flex; align-items:center; gap:16px; padding:12px 26px 14px 16px; background:linear-gradient(rgba(20,16,14,.94),rgba(10,9,8,.94)); border:3px solid #6E5A2E; box-shadow:0 0 0 2px #1A1208, 0 0 0 5px #C9A961">'
         '<svg width="34" height="64" viewBox="0 0 17 32" shape-rendering="crispEdges"><rect x="7" y="0" width="3" height="32" fill="#C9A961"/><rect x="0" y="8" width="17" height="3" fill="#C9A961"/><rect x="8" y="1" width="1" height="30" fill="#F2DFA6"/></svg>'
         '<div style="display:flex; flex-direction:column; gap:4px"><p style="margin:0; font-family:\'Jacquard 24\',serif; font-size:52px; line-height:.9; color:#ECE4D3">The Ashen Vow</p>'
         '<p style="margin:0; font-family:\'Pixelify Sans\',monospace; font-size:17px; letter-spacing:.1em; color:#C9A961">Drive back the forces of Hell</p></div></div>')
scroll = ('<div style="position:absolute; left:26px; bottom:26px; width:410px; box-sizing:border-box; padding:16px 24px 18px; background:linear-gradient(#E9DCBC,#CDB98E); border:3px solid #3A2A18; box-shadow:0 0 0 2px #B89A5E inset, 0 5px 0 rgba(0,0,0,.5)">'
          '<p style="margin:0; font-family:\'Jacquard 24\',serif; font-size:29px; line-height:1.12; color:#2A1C10">A world on the brink…<br>Where faith is the last beacon<br>and Hell never sleeps.</p></div>')
scale = ('<div style="position:absolute; right:26px; bottom:26px; padding:12px 18px 10px; background:rgba(12,10,9,.86); border:3px solid #3A3530; font-family:\'Pixelify Sans\',monospace; color:#ECE4D3">'
         '<div style="display:flex; width:300px; height:10px; border:2px solid #ECE4D3"><div style="flex:1; background:#ECE4D3"></div><div style="flex:1"></div><div style="flex:1; background:#ECE4D3"></div><div style="flex:1"></div></div>'
         '<div style="display:flex; justify-content:space-between; width:304px; margin-top:4px; font-size:14px"><span>0</span><span>5</span><span>10</span><span>15</span><span>20 leagues</span></div></div>')
controls = ('<div style="position:absolute; left:50%; bottom:26px; transform:translateX(-50%); display:flex; gap:26px; padding:9px 22px; background:rgba(12,10,9,.86); border:3px solid #3A3530; font-family:\'Pixelify Sans\',monospace; font-size:17px; color:#C8BFAE">'
            '<span><b style="color:#F2C24E">E</b> Travel</span><span><b style="color:#F2C24E">Q</b> Legend</span><span><b style="color:#F2C24E">Tab</b> Quests</span><span><b style="color:#F2C24E">Esc</b> Close</span></div>')

ALT = ('Expanded world map of The Ashen Vow at night under a stormy sky and a moon. North: a jagged mountain range, Saint Jude’s Church with its walled graveyard on a plateau, '
       'the town of Ashford below it, the upper river running into Lake Veridian under the five-arched Stonebridge, the Splitwood Forest, the Hollow Ridge Path climbing to Morlaine House glowing red on a north-east crag. '
       'West: the snowy peaks of Frostcrown Ridge, the Watcher’s Keep on a cliff hill above a river gorge, waterfalls into a pool by the Fallen Shrine. '
       'Centre and south: the rocky Ironspine Pass, Greenholt’s village, windmill and fenced fields. East: the Drowned Ruins on a plateau with blue relic light and waterfalls, '
       'and the Sorrowing Marsh with dead trees, a wrecked boat and ruined arches.')


def page(ui, title_):
    img = f'<img src="/_blob/{BLOB}" alt="{ALT}" style="position:absolute; left:0; top:0; width:3840px; height:2160px; image-rendering:pixelated">'
    overlay = f'<div style="position:absolute; left:0; top:0; width:1920px; height:1080px; transform:scale(2); transform-origin:0 0">{ui}</div>' if ui else ''
    return f'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>{title_}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<link href="https://fonts.googleapis.com/css2?family=Jacquard+24&family=Pixelify+Sans:wght@400;500;700&display=swap" rel="stylesheet">
<style>body{{margin:0;background:#07070A}}</style>
</helmet>
<div style="position: relative; width: 3840px; height: 2160px; overflow: hidden; background: #07070A">
{img}
{overlay}
</div>
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":3840,"height":2160}}}}'>
class Component extends DCLogic {{
  renderVals() {{
    return {{}};
  }}
}}
</script>
</body>
</html>
'''


ui = svg + '\n'.join(parts) + pin_html + compass + legend + objective + title + scroll + scale + controls
import os
os.makedirs('/home/claude/board2/world2', exist_ok=True)
open('/home/claude/board2/world2/WorldMap2.dc.html', 'w').write(page(ui, 'Expanded world map'))
open('/home/claude/board2/world2/WorldArt2.dc.html', 'w').write(page('', 'Expanded world map art'))
json.dump({'pin': pin, 'route': pts}, open('/home/claude/board2/route.json', 'w'))
print('boards written', len(ui))
