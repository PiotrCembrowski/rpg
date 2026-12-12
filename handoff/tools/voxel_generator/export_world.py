"""Export the world map for the game: bg.png, water_mask.png, world.json (travel graph, labels, ambient emitters)."""
import json, math, os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
import worldmap as W
from worldmap import R, toscreen, K

OUT = sys.argv[1] if len(sys.argv) > 1 else '/home/claude/gpack/world'
os.makedirs(OUT, exist_ok=True)

S, anchors, H = W.build()
W.DETAIL['morlaine'] = anchors['Morlaine']
S.render('/home/claude/ashford/out/world_raw.png', exposure=1.0, shafts=0, levels=8, band=180, crop=(W.CY0, W.CY0 + W.CH))
im = Image.open('/home/claude/ashford/out/world_raw.png').crop((W.CX0, 0, W.CX0 + W.CW, W.CH))
dep = S.depth[:, W.CX0:W.CX0 + W.CW]
mb = S.matbuf[:, W.CX0:W.CX0 + W.CW]
im2 = Image.new('RGBA', im.size, (0, 0, 0, 0)); im2.alpha_composite(im)
arr = W.sky_and_mist(im2, dep)
arr = W.overlays(arr, S, mb)
Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)).convert('RGB').save(f'{OUT}/bg.png')
water = (mb == S.byname['water']).astype(np.uint8) * 255
Image.fromarray(water, 'L').save(f'{OUT}/water_mask.png')

nx, ny = H.shape
def gz(x, y):
    i, j = int(np.clip(x, 0, nx - 1)), int(np.clip(y, 0, ny - 1))
    return float(H[i, j])
def scr_world(x, y, z=None):
    z = gz(x, y) if z is None else z
    sx, sy = toscreen(x, y, z)
    return [round(sx, 1), round(sy, 1)]
def scr_ref(u, v, zg=24, z=None):
    x, y = R(u, v, zg)
    return scr_world(x, y, z)

ax, ay = anchors['player'][:2]
ASH = scr_world(ax, ay, 24)
cc = R(170, 330, 64); PZ = 64
gw = (cc[0] - 120, cc[1] - 80, cc[0] + 130, cc[1] + 110)
gate_sj = (gw[2] - 4, cc[1] + 60)
SJ = scr_world(gate_sj[0] + 8, gate_sj[1], PZ)
MAUS = scr_world(gw[0] + 45, gw[1] + 40, PZ)
mh = anchors['Morlaine']; mz = mh[2] - 60
MOR = scr_world(mh[0], mh[1] + 20 + 44 + 6, mz)          # outside the estate gate
D = W.DETAIL
def ref(u, v, zg=24): return scr_ref(u, v, zg)

nodes = [
    dict(id='ashford', name='Ashford', subtitle='Your town · 200 souls', kind='town', at=ASH, banner=[553, 785], bannerSize='large',
         enter={'scene': 'ashford', 'spawnByRoad': {'church': 'gate_church', 'whisper': 'gate_east', 'lakeside': 'gate_south', 'mill': 'gate_church'}}, rest=True, icon='location'),
    dict(id='saint_jude', name='Saint Jude’s Church & Graveyard', subtitle='The old church on the hill', kind='location', at=SJ, banner=[243, 431],
         enter=None, examine='Saint Jude’s, the old church above Ashford. Its graveyard is older than the town.', rest=True, icon='location'),
    dict(id='undercroft', name='The Undercroft', subtitle='Beneath Saint Jude’s graveyard', kind='dungeon', at=MAUS, label=[MAUS[0] - 10, MAUS[1] + 18],
         enter={'scene': 'undercroft'}, icon='dungeon'),
    dict(id='whispering_path', name='The Whispering Path', kind='road', at=ref(690, 392), banner=[986, 560], icon=None),
    dict(id='stonebridge', name='Stonebridge Crossing', kind='landmark', at=scr_world(*R(865, 335, 40), 40), banner=[1236, 495], icon=None),
    dict(id='travellers_camp', name='Traveller’s Camp', kind='location', at=scr_world(D['camp'][0], D['camp'][1]), label=[1468, 474],
         enter=None, examine='Two tents and a fire that never quite goes out. Pilgrims rest here before the bridge.', rest=True, shop=True, icon='shop'),
    dict(id='shadowed_trail', name='The Shadowed Trail', kind='road', at=ref(885, 218, 60), banner=[1286, 322], icon=None),
    dict(id='splitwood', name='The Splitwood Forest', kind='dungeon', at=ref(990, 60, 100), banner=[1400, 190], enter=None,
         examine='The trees grow too close here, and nothing sings.', icon='dungeon'),
    dict(id='morlaine', name='Morlaine House', subtitle='The vampire’s estate', kind='quest', at=MOR, banner=[1643, 300],
         enter={'manorNode': 'E1'}, icon='main_quest'),
    dict(id='hollow_ridge', name='The Hollow Ridge Path', kind='road', at=ref(1280, 205, 95), banner=[1686, 409], icon=None),
    dict(id='ruined_watchtower', name='Ruined Watchtower', kind='location', at=scr_world(D['ruin'][0], D['ruin'][1]), label=[1820, 372], enter=None,
         examine='Half a tower and a staircase to nowhere. Someone has been sleeping in it.', icon='location'),
    dict(id='lakeside_road', name='Lakeside Road', kind='road', at=ref(850, 722), banner=[1143, 1017], icon=None),
    dict(id='fishers_dock', name='Fisher’s Dock', kind='location', at=scr_world(D['dock'][0], D['dock'][1], 20), label=[1128, 808], enter=None,
         examine='Three boats, one of them sound. The fisherman will not row out after dark.', shop=True, icon='shop'),
    dict(id='old_mill', name='The Old Mill', kind='location', at=scr_world(D['mill'][0], D['mill'][1], 24), label=[318, 836], enter=None,
         examine='The Hollin boy was taken here. The sails still turn, though no one works them.', icon='side_quest'),
    dict(id='lake_veridian', name='Lake Veridian', subtitle='The Great Lake', kind='landmark', at=None, banner=[1371, 702], icon=None),
    # hidden junctions (no stop, no label)
    dict(id='j_east', kind='junction', at=ref(965, 302, 40)),
    dict(id='j_south', kind='junction', at=ref(625, 615)),
    dict(id='j_shore', kind='junction', at=ref(1230, 370)),
]
N = {n['id']: n for n in nodes}

def poly(*pts):
    out = []
    for p in pts:
        if isinstance(p, str): out.append(N[p]['at'])
        elif len(p) == 2: out.append(ref(*p))
        else: out.append(ref(p[0], p[1], p[2]))
    return out

board_route = [[521.1, 728.0], [520, 640], [470, 600], [400, 572], [350, 548], [318, 528], [290, 488], [262, 452]]
edges = [
    dict(id='church_road', a='ashford', b='saint_jude', road='church', hours=0.5, danger=1, painted=True,
         points=[ASH] + poly((470, 500), (400, 470), (350, 452, 40), (310, 440, 64), (250, 420, 64)) + [SJ]),
    dict(id='graveyard_steps', a='saint_jude', b='undercroft', hours=0.1, danger=0, painted=False, points=[SJ, MAUS]),
    dict(id='whisper_1', a='ashford', b='whispering_path', road='whisper', hours=0.75, danger=1, painted=True,
         points=[ASH] + poly((560, 470), (620, 425), 'whispering_path')),
    dict(id='whisper_2', a='whispering_path', b='stonebridge', hours=0.75, danger=2, painted=True,
         points=poly('whispering_path', (760, 365), (800, 352), (832, 344, 40), 'stonebridge')),
    dict(id='bridge_east', a='stonebridge', b='j_east', hours=0.25, danger=1, painted=True, points=poly('stonebridge', (932, 318, 30), 'j_east')),
    dict(id='camp_spur', a='j_east', b='travellers_camp', hours=0.1, danger=0, painted=False, points=poly('j_east', 'travellers_camp')),
    dict(id='shadowed_1', a='j_east', b='shadowed_trail', hours=0.75, danger=3, painted=True, points=poly('j_east', (930, 255, 50), 'shadowed_trail')),
    dict(id='shadowed_2', a='shadowed_trail', b='splitwood', hours=1.0, danger=3, painted=True,
         points=poly('shadowed_trail', (905, 180, 70), (950, 150, 80), (965, 110, 90), 'splitwood')),
    dict(id='ridge_1', a='j_east', b='morlaine', hours=1.0, danger=2, painted=True, points=poly('j_east', (1040, 285, 70), (1120, 262, 84)) + [MOR]),
    dict(id='ridge_2', a='morlaine', b='hollow_ridge', hours=0.75, danger=3, painted=True, points=[MOR] + poly((1200, 236, 90), 'hollow_ridge')),
    dict(id='lakeside_1', a='ashford', b='j_south', road='lakeside', hours=0.25, danger=0, painted=True, points=[ASH] + poly((560, 600), 'j_south')),
    dict(id='lakeside_2', a='j_south', b='lakeside_road', hours=1.0, danger=1, painted=True,
         points=poly('j_south', (675, 650), (700, 690, 14), (760, 712), 'lakeside_road')),
    dict(id='lakeside_3', a='lakeside_road', b='j_shore', hours=2.0, danger=2, painted=True,
         points=poly('lakeside_road', (960, 726), (1080, 712), (1180, 672), (1250, 610), (1275, 520), (1262, 440), 'j_shore')),
    dict(id='lakeside_4', a='j_shore', b='morlaine', hours=0.75, danger=3, painted=True, points=poly('j_shore', (1170, 300, 84)) + [MOR]),
    dict(id='tower_spur', a='j_shore', b='ruined_watchtower', hours=0.5, danger=2, painted=False, points=poly('j_shore', (1290, 350, 40), 'ruined_watchtower')),
    dict(id='dock_spur', a='j_south', b='fishers_dock', hours=0.5, danger=0, painted=False, points=poly('j_south', (680, 570), 'fishers_dock')),
    dict(id='mill_path', a='ashford', b='old_mill', road='mill', hours=0.5, danger=1, painted=False, points=[ASH] + poly((380, 600), (260, 640)) + [N['old_mill']['at']]),
]
for e in edges:
    pts = e['points']; e['length'] = round(sum(math.dist(p, q) for p, q in zip(pts[:-1], pts[1:])), 1)

lights = []
for l in S.lights:
    sx, sy = toscreen(*l[:3])
    if not (0 <= sx < 1920 and 0 <= sy < 1080): continue
    c = np.array(l[3:6]); warm = bool(c[0] > c[1] > c[2]); red = bool(c[0] > 2.5 * c[1])
    lights.append(dict(at=[round(sx, 1), round(sy, 1)], color='#%02X%02X%02X' % tuple(int(v) for v in np.clip(c / max(c) * 255, 0, 255)),
                       radius=16 if l[6] < 130 else 26, kind='red' if red else ('warm' if warm else 'cold')))
smoke = [[round(v, 1) for v in toscreen(*p)] for p in W.SMOKE]
smoke = [p for p in smoke if 0 <= p[0] < 1920 and 0 <= p[1] < 1080]

world = dict(
    id='world', title='The Ashen Vow · World map', image='bg.png', size=[1920, 1080], waterMask='water_mask.png',
    projection=dict(formula='screen = (x - y + 2048 - 1088, (x + y)/2 - z + 440 - 927) for the generator world; the game only needs screen pixels',
                    note='All coordinates in this file are pixels of bg.png (1920x1080, top-left origin).'),
    playerStart='ashford',
    nodes=nodes, edges=edges,
    travel=dict(pxPerSecond=120, hoursPerPixel=None, note='hours per edge are in the edge; the token moves at pxPerSecond along the polyline'),
    ambient=dict(lights=lights, smoke=smoke, moon=[1735, 58], bats={'center': [1643, 270], 'radius': [120, 60], 'count': 10},
                 note='Smoke, bats, glows and reflections are already baked into bg.png. Runtime effects only ADD subtle motion: flicker on warm lights, water shimmer, 6-10 moving bat sprites.'),
    ui=dict(
        objectiveDefault='Follow the road to Morlaine House. Reach his gate before dusk.',
        legend=[['main_quest', 'Main Quest'], ['side_quest', 'Side Quest'], ['location', 'Location'], ['dungeon', 'Dungeon'], ['shop', 'Shop'], ['rest', 'Rest Point']],
        controls=[['E', 'Travel'], ['Q', 'Legend'], ['Tab', 'Quests'], ['Esc', 'Close']],
        flavour=['A world on the brink…', 'Where faith is the last beacon', 'and Hell never sleeps.'],
        title=['The Ashen Vow', 'Drive back the forces of Hell']),
    referenceBoardRoute=board_route,
)
json.dump(world, open(f'{OUT}/world.json', 'w'), indent=1, ensure_ascii=False)
print('nodes', len(nodes), 'edges', len(edges), 'lights', len(lights), 'smoke', len(smoke))
print({n['id']: n['at'] for n in nodes})
