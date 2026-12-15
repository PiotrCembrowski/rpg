"""Export the expanded world map for the game: bg.png, water_mask.png and world.json (travel graph, banners, labels,
ambient emitters), all in pixels of bg.png (1920x1080). Usage: python3 export_world_expanded.py OUT_DIR"""
import json, math, os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(__file__))
import worldmap_expanded as W
from worldmap_expanded import R, Rg, toscreen, K

OUT = sys.argv[1] if len(sys.argv) > 1 else '.'
os.makedirs(OUT, exist_ok=True)

S, an, H, water, WL = W.build()
img, mb = W.render(S, f'{OUT}/world_raw.png')
img.save(f'{OUT}/bg.png')
Image.fromarray((mb == S.byname['water']).astype(np.uint8) * 255, 'L').save(f'{OUT}/water_mask.png')
os.remove(f'{OUT}/world_raw.png')

nx, ny = H.shape
def gz(x, y):
    i, j = int(np.clip(x, 0, nx - 1)), int(np.clip(y, 0, ny - 1))
    return float(H[i, j])
def scr(x, y, z=None):
    z = gz(x, y) if z is None else z
    sx, sy = toscreen(x, y, z)
    return [round(sx, 1), round(sy, 1)]
def ref(u, v): return scr(*Rg(u, v))
def ui(u, v): return [round(u * K, 1), round(v * K, 1)]       # a concept pixel as a UI pixel (banners)
D = W.DETAIL

AC = an['AC']; cc = an['cc']; gw = an['gw']; gate = an['gate']; mh = an['mh']
ASH = scr(AC[0], AC[1], 24)
SJ = scr(gate[0] + 8, gate[1], cc[2])
MAUS = scr(gw[0] + 45, gw[1] + 40, cc[2])
MOR = scr(mh[0], mh[1] + 20 + 44 + 6, mh[2])
B1 = Rg(928, 172); B2 = Rg(1046, 154)
BRIDGE = scr((B1[0] + B2[0]) / 2, (B1[1] + B2[1]) / 2, 40)

def label_under(p, dy=16): return [p[0], round(p[1] + dy, 1)]

nodes = [
    dict(id='ashford', name='Ashford', subtitle='Your town · 200 souls', kind='town', at=ASH, banner=ui(693, 312), bannerSize='large',
         enter={'scene': 'ashford', 'spawnByRoad': {'church': 'gate_church', 'whisper': 'gate_east', 'lakeside': 'gate_south', 'mill': 'gate_church'}},
         rest=True, icon='location'),
    dict(id='saint_jude', name='Saint Jude’s Church & Graveyard', subtitle='The old church on the hill', kind='location', at=SJ, banner=ui(640, 118),
         examine='Saint Jude’s, the old church above Ashford. Its graveyard is older than the town.', rest=True, icon='location'),
    dict(id='undercroft', name='The Undercroft', subtitle='Beneath Saint Jude’s graveyard', kind='dungeon', at=MAUS, label=label_under(MAUS, 14),
         enter={'scene': 'undercroft'}, icon='dungeon'),
    dict(id='whispering_path', name='The Whispering Path', kind='road', at=ref(822, 206), banner=ui(820, 181), icon=None),
    dict(id='stonebridge', name='Stonebridge Crossing', kind='landmark', at=BRIDGE, banner=ui(1055, 181), icon=None),
    dict(id='travellers_camp', name='Traveller’s Camp', kind='location', at=scr(D['camp'][0], D['camp'][1]), label=label_under(scr(D['camp'][0], D['camp'][1]), 12),
         examine='Two tents and a fire that never quite goes out. Pilgrims rest here before the bridge.', rest=True, shop=True, icon='shop'),
    dict(id='shadowed_trail', name='The Shadowed Trail', kind='road', at=ref(1036, 116), banner=ui(960, 78), icon=None),
    dict(id='splitwood', name='The Splitwood Forest', kind='dungeon', at=ref(1006, 72), banner=ui(1020, 40),
         examine='The trees grow too close here, and nothing sings.', icon='dungeon'),
    dict(id='hollow_ridge', name='The Hollow Ridge Path', kind='road', at=ref(1212, 112), banner=ui(1177, 108), icon=None),
    dict(id='morlaine', name='Morlaine House', subtitle='The vampire’s estate', kind='quest', at=MOR, banner=None,
         enter={'manorNode': 'E1'}, icon='main_quest'),
    dict(id='ruined_watchtower', name='Ruined Watchtower', kind='location', at=scr(D['ruin'][0], D['ruin'][1]), label=None,
         examine='Half a tower and a staircase to nowhere. Someone has been sleeping in it.', icon='location'),
    dict(id='lake_veridian', name='Lake Veridian', subtitle='The Great Lake', kind='landmark', at=None, banner=ui(1052, 245), bannerSize='large', icon=None),
    dict(id='lakeside_road', name='Lakeside Road', kind='road', at=ref(940, 350), banner=ui(935, 300), icon=None),
    dict(id='fishers_dock', name='Fisher’s Dock', kind='location', at=scr(D['dock'][0], D['dock'][1], 20), label=None,
         examine='Three boats, one of them sound. The fisherman will not row out after dark.', shop=True, icon='shop'),
    dict(id='old_mill', name='The Old Mill', kind='location', at=scr(D['mill'][0], D['mill'][1], D['mill'][2]), label=None,
         examine='The Hollin boy was taken here. The sails still turn, though no one works them.', icon='side_quest'),
    # the concept's new places
    dict(id='frostcrown', name='Frostcrown Ridge', subtitle='The frozen pass', kind='dungeon', at=scr(D['frost'][0], D['frost'][1]), banner=ui(262, 352),
         examine='Snow all year above the tree line. The pass over the ridge is older than any map of it.', icon='dungeon'),
    dict(id='watchers_keep', name='The Watcher’s Keep', subtitle='The last garrison', kind='location', at=scr(D['keep'][0], D['keep'][1], D['keep'][2]),
         banner=ui(507, 474), examine='A beacon burns on the tower every night. Few remember who ordered it lit.', rest=True, icon='location'),
    dict(id='ironspine', name='The Ironspine Pass', kind='road', at=ref(812, 528), banner=ui(840, 566), icon=None),
    dict(id='greenholt', name='Greenholt Fields', subtitle='Farms and a windmill', kind='location', at=scr(D['greenholt'][0], D['greenholt'][1]),
         banner=ui(723, 763), examine='Barley, sheep and a mill that still works. The farmers bar their doors at dusk.', rest=True, shop=True, icon='location'),
    dict(id='fallen_shrine', name='The Fallen Shrine', subtitle='A saint’s broken altar', kind='location', at=scr(D['shrine'][0], D['shrine'][1]),
         banner=ui(380, 716), examine='A broken arch over a statue no one can name. Someone still lights the candles.', rest=True, icon='location'),
    dict(id='drowned_ruins', name='The Drowned Ruins', subtitle='Ancient relics', kind='dungeon', at=scr(D['ruins'][0], D['ruins'][1], D['ruins'][2]),
         banner=ui(1473, 566), examine='A castle the river took back. Blue light moves in the flooded hall.', icon='dungeon'),
    dict(id='sorrowing_marsh', name='The Sorrowing Marsh', subtitle='Where the drowned walk', kind='dungeon', at=ref(1186, 778), banner=ui(1368, 810),
         examine='Dead trees and black water. Lights move out on the marsh where no one walks.', icon='dungeon'),
    # junctions (no stop, no label)
    dict(id='j_east', kind='junction', at=ref(1062, 150)),
    dict(id='j_south', kind='junction', at=ref(758, 322)),
    dict(id='j_shore', kind='junction', at=ref(1258, 244)),
    dict(id='j_cross', kind='junction', at=ref(690, 440)),
    dict(id='j_fields', kind='junction', at=ref(746, 660)),
]
N = {n['id']: n for n in nodes}
# Banners sit beside what they name on the rendered map, clear of the map's panels (compass and objective top-left,
# title top-right, legend and scale bottom-right, flavour bottom-left, controls bottom-centre).
BANNERS = {'saint_jude': [420, 178], 'ashford': [566, 282], 'whispering_path': [1000, 282], 'stonebridge': [1128, 214],
           'shadowed_trail': [1000, 74], 'splitwood': [1210, 28], 'hollow_ridge': [1290, 112], 'morlaine': [1612, 258],
           'lake_veridian': [1270, 282], 'lakeside_road': [1078, 446], 'frostcrown': [214, 330], 'watchers_keep': [628, 470],
           'ironspine': [944, 652], 'drowned_ruins': [1640, 652], 'fallen_shrine': [430, 832], 'greenholt': [812, 872],
           'sorrowing_marsh': [1404, 944]}
for k_, b_ in BANNERS.items(): N[k_]['banner'] = b_
for k_, dy in (('ruined_watchtower', 14), ('fishers_dock', 14), ('old_mill', 16)):
    N[k_]['label'] = label_under(N[k_]['at'], dy)
for n in nodes:
    for k in [k for k, v in n.items() if v is None]: del n[k]

def poly(*pts):
    out = []
    for p in pts:
        out.append(N[p]['at'] if isinstance(p, str) else ref(*p))
    return out

edges = [
    dict(id='church_road', a='ashford', b='saint_jude', road='church', hours=0.5, danger=1, painted=True,
         points=[ASH] + poly((678, 258)) + [scr(*D['stairs_foot'], 24), scr(gate[0] + 30, gate[1], 40)] + [SJ]),
    dict(id='graveyard_steps', a='saint_jude', b='undercroft', hours=0.1, danger=0, painted=False, points=[SJ, MAUS]),
    dict(id='whisper_1', a='ashford', b='whispering_path', road='whisper', hours=0.75, danger=1, painted=True,
         points=[ASH] + poly((735, 252), (770, 236), 'whispering_path')),
    dict(id='whisper_2', a='whispering_path', b='stonebridge', hours=0.5, danger=2, painted=True,
         points=poly('whispering_path', (880, 188), (928, 172)) + [BRIDGE]),
    dict(id='bridge_east', a='stonebridge', b='j_east', hours=0.25, danger=1, painted=True, points=[BRIDGE] + poly((1046, 154), 'j_east')),
    dict(id='camp_spur', a='j_east', b='travellers_camp', hours=0.1, danger=0, painted=False, points=poly('j_east', 'travellers_camp')),
    dict(id='shadowed_1', a='j_east', b='shadowed_trail', hours=0.75, danger=3, painted=True, points=poly('j_east', 'shadowed_trail')),
    dict(id='shadowed_2', a='shadowed_trail', b='splitwood', hours=1.0, danger=3, painted=True, points=poly('shadowed_trail', (1018, 92), 'splitwood')),
    dict(id='ridge_1', a='j_east', b='hollow_ridge', hours=0.75, danger=2, painted=True, points=poly('j_east', (1110, 136), (1170, 118), 'hollow_ridge')),
    dict(id='ridge_2', a='hollow_ridge', b='morlaine', hours=0.75, danger=3, painted=True, points=poly('hollow_ridge', (1262, 140), (1312, 172), (1356, 202)) + [MOR]),
    dict(id='lakeside_1', a='ashford', b='j_south', road='lakeside', hours=0.25, danger=0, painted=True, points=[ASH] + poly((712, 282), (735, 305), 'j_south')),
    dict(id='lakeside_2', a='j_south', b='lakeside_road', hours=1.0, danger=1, painted=True, points=poly('j_south', (800, 340), (842, 350), (890, 348), 'lakeside_road')),
    dict(id='lakeside_3', a='lakeside_road', b='j_shore', hours=2.0, danger=2, painted=True,
         points=poly('lakeside_road', (1000, 352), (1080, 352), (1160, 342), (1222, 316), (1250, 278), 'j_shore')),
    dict(id='lakeside_4', a='j_shore', b='morlaine', hours=0.75, danger=3, painted=True, points=poly('j_shore', (1306, 236), (1360, 230)) + [MOR]),
    dict(id='tower_spur', a='morlaine', b='ruined_watchtower', hours=0.5, danger=2, painted=False, points=[MOR] + poly((1490, 248), 'ruined_watchtower')),
    dict(id='dock_spur', a='lakeside_road', b='fishers_dock', hours=0.25, danger=0, painted=False, points=poly('lakeside_road', (990, 352), 'fishers_dock')),
    dict(id='mill_path', a='ashford', b='old_mill', road='mill', hours=0.5, danger=1, painted=False, points=[ASH] + poly((680, 272), (640, 284), 'old_mill')),
    dict(id='south_1', a='j_south', b='j_cross', hours=0.5, danger=1, painted=True, points=poly('j_south', (728, 352), (700, 380), (686, 410), 'j_cross')),
    dict(id='keep_road', a='j_cross', b='watchers_keep', hours=1.0, danger=2, painted=True,
         points=poly('j_cross', (640, 456), (586, 470), (530, 488), (486, 504), 'watchers_keep')),
    dict(id='frost_road', a='watchers_keep', b='frostcrown', hours=1.5, danger=3, painted=True, points=poly('watchers_keep', (420, 516), (386, 522), 'frostcrown')),
    dict(id='south_2', a='j_cross', b='ironspine', hours=1.0, danger=2, painted=True, points=poly('j_cross', (720, 480), (760, 510), 'ironspine')),
    dict(id='south_3', a='ironspine', b='j_fields', hours=0.75, danger=1, painted=True, points=poly('ironspine', (832, 570), (812, 620), (774, 650), 'j_fields')),
    dict(id='fields_spur', a='j_fields', b='greenholt', hours=0.25, danger=0, painted=True, points=poly('j_fields', (716, 682), 'greenholt')),
    dict(id='shrine_road', a='j_fields', b='fallen_shrine', hours=1.25, danger=2, painted=True,
         points=poly('j_fields', (690, 668), (620, 680), (540, 694), (470, 700), (404, 696), 'fallen_shrine')),
    dict(id='ruins_road', a='ironspine', b='drowned_ruins', hours=2.0, danger=3, painted=True,
         points=poly('ironspine', (880, 540), (960, 536), (1040, 526), (1100, 520), (1176, 524), (1250, 536), (1316, 546), 'drowned_ruins')),
    dict(id='marsh_road', a='j_fields', b='sorrowing_marsh', hours=1.75, danger=3, painted=True,
         points=poly('j_fields', (800, 690), (880, 716), (960, 738), (1040, 756), (1120, 770), 'sorrowing_marsh')),
]
PX_PER_HOUR = 360          # one rate for the whole map; the two short walks on foot keep their 0.1 h
for e in edges:
    pts = e['points']; e['length'] = round(sum(math.dist(p, q) for p, q in zip(pts[:-1], pts[1:])), 1)
    if e['id'] not in ('graveyard_steps', 'camp_spur'):
        e['hours'] = max(0.25, round(e['length'] / PX_PER_HOUR * 4) / 4)

lights = []
for l in S.lights:
    sx, sy = toscreen(*l[:3])
    if not (0 <= sx < 1920 and 0 <= sy < 1080): continue
    c = np.array(l[3:6]); warm = bool(c[0] > c[1] > c[2]); red = bool(c[0] > 2.5 * c[1])
    lights.append(dict(at=[round(sx, 1), round(sy, 1)], color='#%02X%02X%02X' % tuple(int(v) for v in np.clip(c / max(c) * 255, 0, 255)),
                       radius=16 if l[6] < 130 else 26, kind='red' if red else ('warm' if warm else 'cold')))
smoke = [[round(v, 1) for v in toscreen(*p)] for p in W.SMOKE]
smoke = [p for p in smoke if 0 <= p[0] < 1920 and 0 <= p[1] < 1080]
ms = toscreen(*W.DETAIL['morlaine'])

world = dict(
    id='world', title='The Ashen Vow · World map', image='res://assets/world/bg.png', size=[1920, 1080], waterMask='res://assets/world/water_mask.png',
    projection=dict(formula=f'screen = (x - y + {W.WY} - {W.CX0}, (x + y)/2 - z + {W.NZ} - {W.CY0}) for the generator world; the game only needs screen pixels',
                    note='All coordinates in this file are pixels of bg.png (1920x1080, top-left origin).'),
    playerStart='ashford', nodes=nodes, edges=edges,
    travel=dict(pxPerSecond=120, hoursPerPixel=None, note='hours per edge are in the edge (its length at 360 px an hour, in quarter hours); the token moves at pxPerSecond along the polyline'),
    ambient=dict(lights=lights, smoke=smoke, moon=list(W.MOON[:2]), bats={'center': [round(ms[0], 1), round(ms[1] - 60, 1)], 'radius': [120, 60], 'count': 10},
                 note='Smoke, bats, glows and reflections are already baked into bg.png. Runtime effects only ADD subtle motion: flicker on warm lights, water shimmer, 6-10 moving bat sprites.'),
    ui=dict(
        objectiveDefault='Follow the road to Morlaine House. Reach his gate before dusk.',
        legend=[['main_quest', 'Main Quest'], ['side_quest', 'Side Quest'], ['location', 'Location'], ['dungeon', 'Dungeon'], ['shop', 'Shop'], ['rest', 'Rest Point']],
        controls=[['E', 'Travel'], ['Q', 'Legend'], ['Tab', 'Quests'], ['Esc', 'Close']],
        flavour=['A world on the brink…', 'Where faith is the last beacon', 'and Hell never sleeps.'],
        title=['The Ashen Vow', 'Drive back the forces of Hell']),
    bannerNote='Expanded map (reference/world/world_map_expanded_concept.png): banner = the centre of the parchment banner in UI pixels, '
               'placed beside what it names on the rendered map and clear of the map panels. Ashford stands where the concept says '
               '"Elderwood Village"; Morlaine House is not on the concept and sits at the end of the Hollow Ridge Path.',
    labelNote='label = the centre-top of the small label in UI pixels, just under the place.',
)
json.dump(world, open(f'{OUT}/world.json', 'w'), indent=1, ensure_ascii=False)
print('nodes', len(nodes), 'edges', len(edges), 'lights', len(lights), 'smoke', len(smoke))
print({n['id']: n.get('at') for n in nodes})
