"""Package the expanded world map for free exploration in Godot.
Reads out/world_map2.png, out/wm2_merged.npz, out/wm2_walk_*.npz, out/world_map2_meta.json.
Writes OUTDIR/godot/assets/world2/*, OUTDIR/godot/data/world2.json, OUTDIR/reference/world2/*."""
import json, math, os, sys, shutil
from collections import deque
import numpy as np
from PIL import Image
sys.path.insert(0, '/home/claude/ashford')
import worldmap2 as W

OUT = sys.argv[1] if len(sys.argv) > 1 else '/home/claude/gout/ashen-vow-world2-handoff'
SRC = '/home/claude/ashford/out'
A = f'{OUT}/godot/assets/world2'; D_ = f'{OUT}/godot/data'; REF = f'{OUT}/reference/world2'
for d in (A, D_, REF, f'{A}/bg_chunks'): os.makedirs(d, exist_ok=True)
K = W.K2
CELL, N = 4, 1024
STEP, STEP_PAVED = 6, 10
CLASSES = {0: 'blocked', 1: 'road', 2: 'open', 3: 'forest', 4: 'marsh', 5: 'bridge', 6: 'paved'}

# ---------------------------------------------------------------- art: chunks, depth, water, overview
bg = Image.open(f'{SRC}/world_map2.png').convert('RGB')
C = 512; cols, rows = (3840 + C - 1) // C, (2160 + C - 1) // C
for r in range(rows):
    for c in range(cols):
        bg.crop((c * C, r * C, min(3840, (c + 1) * C), min(2160, (r + 1) * C))).save(f'{A}/bg_chunks/bg_{r}_{c}.png')
mg = np.load(f'{SRC}/wm2_merged.npz')
dep = mg['depth']; dep16 = np.where(dep > 0, np.clip(np.round(dep), 1, 65535), 0).astype('<u2')
dep16.tofile(f'{A}/depth.bin')
Image.open(f'{SRC}/world_map2_water.png').save(f'{A}/water_mask.png')
bg.resize((1920, 1080), Image.LANCZOS).save(f'{A}/overview_1920x1080.png')
shutil.copy('/home/claude/ashford/out/aldric_map_walker.png', f'{A}/aldric_map_walker.png')

# ---------------------------------------------------------------- walk grid
cls = np.zeros((N, N), np.uint8); fl = np.zeros((N, N), np.float32)
for I in (0, 1):
    for J in (0, 1):
        d = np.load(f'{SRC}/wm2_walk_{I}_{J}.npz'); ix, iy = int(d['ix']), int(d['iy'])
        cls[ix:ix + 512, iy:iy + 512] = d['cls']; fl[ix:ix + 512, iy:iy + 512] = d['floor']
gx = np.abs(np.roll(fl, -1, 0) - np.roll(fl, 1, 0)); gy = np.abs(np.roll(fl, -1, 1) - np.roll(fl, 1, 1))
slope = np.maximum(gx, gy) / (2 * CELL)
fl[cls == 4] = 18                                     # wading: feet below the surface
easy = np.isin(cls, [1, 5, 6])
cls[((slope > .7) | (fl > 160)) & ~easy & (cls > 0)] = 0
# only cells whose ground lies inside the picture (with a small margin)
I_, J_ = np.indices((N, N)); xw = I_ * CELL + 2.; yw = J_ * CELL + 2.
sx = xw - yw + 1920; sy = (xw + yw) / 2 - fl - 944
cls[(sx < 12) | (sx > 3828) | (sy < 24) | (sy > 2150)] = 0
walk = cls > 0


def step_ok(a, b, ca, cb):
    lim = STEP_PAVED if ((ca in (1, 5, 6) and cb in (1, 5, 6)) or ca == 4 or cb == 4) else STEP
    return abs(fl[a] - fl[b]) <= lim


start = W.R(728, 292, 24); si, sj = int(start[0] // CELL), int(start[1] // CELL)
if not walk[si, sj]:
    ii, jj = np.where(walk); k = np.argmin((ii - si) ** 2 + (jj - sj) ** 2); si, sj = ii[k], jj[k]
seen = np.zeros((N, N), bool); seen[si, sj] = True; q = deque([(si, sj)])
while q:
    i, j = q.popleft()
    for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        a, b = i + di, j + dj
        if 0 <= a < N and 0 <= b < N and walk[a, b] and not seen[a, b] and step_ok((i, j), (a, b), cls[i, j], cls[a, b]):
            seen[a, b] = True; q.append((a, b))
cls[~seen] = 0
# grids are stored row = y / cell, col = x / cell (same convention as the baked scenes)
Image.fromarray(np.where(cls.T > 0, 255, 0).astype(np.uint8), 'L').save(f'{A}/walk.png')
Image.fromarray(cls.T.astype(np.uint8), 'L').save(f'{A}/terrain.png')
Image.fromarray(np.clip(np.round(fl.T), 0, 255).astype(np.uint8), 'L').save(f'{A}/floor.png')

# ---------------------------------------------------------------- locations, spawns, regions
meta = json.load(open(f'{SRC}/world_map2_meta.json')); DT = meta['detail']


def snap(x, y, r=40):
    """nearest reachable cell centre to a world point"""
    i, j = int(x // CELL), int(y // CELL); best = None
    for rr in range(0, r):
        a0, a1, b0, b1 = max(0, i - rr), min(N, i + rr + 1), max(0, j - rr), min(N, j + rr + 1)
        sub = cls[a0:a1, b0:b1] > 0
        if sub.any():
            ii, jj = np.where(sub); k = np.argmin((ii + a0 - i) ** 2 + (jj + b0 - j) ** 2)
            best = (ii[k] + a0, jj[k] + b0); break
    if best is None: return None
    i, j = best; return [i * CELL + 2.0, j * CELL + 2.0, float(fl[i, j])]


def wp(u, v, z=24): x, y = W.R(u, v, z); return snap(x, y)


def scr(p): return [round(p[0] - p[1] + 1920, 1), round((p[0] + p[1]) / 2 - p[2] - 944, 1)]


ash_center = W.R(688, 262, 24)
locs = [
    dict(id='ashford', name='Ashford', subtitle='Your town · 200 souls', kind='town', icon='location', rest=True,
         trigger=dict(center=wp(700, 262), radius=150), enter=dict(scene='ashford', spawnFromGate=True),
         note='Entering from the world uses the town gate nearest to where Aldric stands (see spawns: ashford_gate_*).'),
    dict(id='saint_jude', name='Saint Jude’s Church & Graveyard', subtitle='The old church on the hill', kind='location', icon='location', rest=True,
         trigger=dict(center=snap(*DT['saint_jude_gate'][:2]), radius=60), panel=True,
         examine='Saint Jude’s, the old church above Ashford. Its graveyard is older than the town.'),
    dict(id='undercroft', name='The Undercroft', subtitle='Beneath Saint Jude’s graveyard', kind='dungeon', icon='dungeon',
         trigger=dict(center=wp(500, 214, 72), radius=36), enter=dict(scene='undercroft'), returnSpawn='undercroft_stairs'),
    dict(id='stonebridge', name='Stonebridge Crossing', kind='landmark', trigger=dict(center=snap(*DT['stonebridge'][:2]), radius=90)),
    dict(id='travellers_camp', name='Traveller’s Camp', kind='location', icon='shop', rest=True, shop=True,
         trigger=dict(center=snap(*DT['camp'][:2]), radius=50), panel=True,
         examine='Two tents and a fire that never quite goes out. Pilgrims rest here before the bridge.'),
    dict(id='fishers_dock', name='Fisher’s Dock', kind='location', icon='shop', shop=True, trigger=dict(center=wp(1000, 356, 24), radius=40), panel=True,
         examine='Three boats, one of them sound. The fisherman will not row out after dark.'),
    dict(id='splitwood', name='The Splitwood Forest', kind='dungeon', icon='dungeon', trigger=dict(center=wp(1100, 25, 60), radius=60), panel=True,
         examine='The trees grow too close here, and nothing sings.'),
    dict(id='morlaine', name='Morlaine House', subtitle='The vampire’s estate', kind='quest', icon='main_quest',
         trigger=dict(center=snap(DT['morlaine'][0], DT['morlaine'][1] + 70), radius=40), enter=dict(manorNode='E1'), returnSpawn='morlaine_gate'),
    dict(id='watchers_keep', name='The Watcher’s Keep', subtitle='Fortress of the old order', kind='location', icon='location',
         trigger=dict(center=snap(*DT['keep'][:2]), radius=50), panel=True, examine='The old order’s fortress. The gate is barred; someone still lights the windows.'),
    dict(id='ironspine', name='The Ironspine Pass', kind='landmark', trigger=dict(center=wp(850, 575), radius=80)),
    dict(id='greenholt', name='Greenholt Fields', subtitle='Farms and the old mill', kind='location', icon='side_quest', rest=True, shop=True,
         trigger=dict(center=wp(690, 690), radius=110), panel=True, examine='Farmsteads around a crossroads. The Hollin boy was taken from the mill.'),
    dict(id='old_mill', name='The Old Mill', kind='location', icon='side_quest', trigger=dict(center=snap(*DT['mill'][:2]), radius=40), panel=True,
         examine='The sails still turn, though no one works them.'),
    dict(id='fallen_shrine', name='The Fallen Shrine', kind='ancient', icon='ancient', trigger=dict(center=snap(*DT['shrine'][:2]), radius=50), panel=True,
         examine='A broken arch and a robed saint with no face. The candles are fresh.'),
    dict(id='drowned_ruins', name='The Drowned Ruins', subtitle='Ancient relics', kind='dungeon', icon='ancient',
         trigger=dict(center=wp(1290, 560, 40), radius=60), panel=True, examine='Blue light moves behind the broken windows.'),
    dict(id='sorrowing_marsh', name='The Sorrowing Marsh', kind='dungeon', icon='dungeon', trigger=dict(center=wp(1300, 790, 12), radius=120), panel=True,
         examine='Black water to the knee. A wreck lies on its side among the dead trees.'),
]
for L in locs:
    c = L['trigger']['center']
    if c is None: print('WARNING unreachable trigger', L['id'])
    else: L['labelScreen'] = scr(c)
spawns = {
    'ashford_gate_church': wp(655, 240), 'ashford_gate_east': wp(792, 212), 'ashford_gate_south': wp(700, 318),
    'undercroft_stairs': wp(512, 222, 72), 'morlaine_gate': snap(DT['morlaine'][0], DT['morlaine'][1] + 90), 'new_game_after_prologue': wp(700, 318),
}
for k, v_ in spawns.items():
    if v_ is None: print('WARNING spawn', k)


def poly(*uv): return [list(map(lambda t: round(t, 1), W.R(u, v, 24))) for u, v in uv]


regions = [
    dict(id='ashford', name='Ashford', danger=0, poly=poly((560, 190), (820, 190), (830, 330), (560, 330))),
    dict(id='saint_jude', name='Saint Jude’s', danger=0, poly=poly((420, 110), (680, 110), (680, 220), (420, 220))),
    dict(id='whispering', name='The Whispering Path', danger=1, poly=poly((820, 150), (920, 150), (920, 250), (820, 250))),
    dict(id='lake', name='Lake Veridian', danger=1, poly=poly((860, 140), (1240, 140), (1250, 400), (840, 400))),
    dict(id='splitwood', name='The Splitwood Forest', danger=3, poly=poly((800, -40), (1200, -40), (1200, 140), (800, 140))),
    dict(id='hollow_ridge', name='The Hollow Ridge', danger=2, poly=poly((1120, 60), (1500, 60), (1500, 190), (1120, 190))),
    dict(id='morlaine', name='Morlaine Grounds', danger=3, poly=poly((1500, 150), (1700, 150), (1700, 320), (1500, 320))),
    dict(id='frostcrown', name='Frostcrown Foothills', danger=2, poly=poly((0, 220), (470, 220), (470, 430), (0, 430))),
    dict(id='keep', name='The Watcher’s Keep', danger=1, poly=poly((400, 380), (580, 380), (580, 560), (400, 560))),
    dict(id='gorge', name='The West Gorge', danger=2, poly=poly((150, 430), (400, 430), (420, 640), (150, 640))),
    dict(id='shrine', name='The Fallen Shrine', danger=2, poly=poly((200, 640), (460, 640), (460, 760), (200, 760))),
    dict(id='ironspine', name='The Ironspine Pass', danger=2, poly=poly((740, 470), (940, 470), (940, 620), (740, 620))),
    dict(id='greenholt', name='Greenholt Fields', danger=0, poly=poly((560, 620), (940, 620), (940, 800), (560, 800))),
    dict(id='east_woods', name='The Eastern Woods', danger=2, poly=poly((940, 380), (1250, 380), (1250, 700), (940, 700))),
    dict(id='ruins', name='The Drowned Ruins', danger=3, poly=poly((1250, 380), (1700, 380), (1700, 660), (1250, 660))),
    dict(id='marsh', name='The Sorrowing Marsh', danger=3, poly=poly((1050, 680), (1700, 680), (1700, 940), (1050, 940))),
    dict(id='south_woods', name='The Southern Woods', danger=2, poly=poly((0, 760), (1050, 760), (1050, 960), (0, 960))),
    dict(id='wilds', name='The Wilds', danger=2, poly=poly((-100, -100), (1800, -100), (1800, 1000), (-100, 1000)), note='fallback: last in the list'),
]
lights = [dict(pos=[round(l[0], 1), round(l[1], 1), round(l[2], 1)], color=[round(l[3], 3), round(l[4], 3), round(l[5], 3)], radius=round(l[6], 1))
          for l in meta['lights']]
world = dict(
    id='world2', title='The Ashen Vow · expanded world map', kind='world_explore',
    size=[3840, 2160],
    projection=dict(formula='sx = x - y + 1920 ; sy = (x + y) / 2 - z - 944', note='world units -> pixels of the full map image; 1 unit = 1 px'),
    chunks=dict(dir='res://assets/world2/bg_chunks', size=C, cols=cols, rows=rows, pattern='bg_{row}_{col}.png'),
    depth=dict(bin='res://assets/world2/depth.bin', width=3840, height=2160, encoding='uint16 little-endian, row-major; depth = x + y + z of the visible surface; 0 = sky. Higher = closer to the camera.'),
    walk=dict(image='res://assets/world2/walk.png', terrain='res://assets/world2/terrain.png', floor='res://assets/world2/floor.png', cell=CELL, grid=[N, N],
              convention='row = y / cell, col = x / cell (top-down world grid); walk 255 = walkable; floor = ground height in world units',
              terrainCodes={str(k): v_ for k, v_ in CLASSES.items()}, stepUp=STEP, stepUpPaved=STEP_PAVED,
              note='Only cells reachable from Ashford are walkable. A move between two cells is allowed when |floor difference| <= stepUp, or <= stepUpPaved when both cells are road, bridge or paved, or when either cell is marsh.'),
    terrain={
        'road':   dict(speed=1.25, encounter=.3, footstep='dirt'),
        'open':   dict(speed=1.0, encounter=1.0, footstep='grass'),
        'forest': dict(speed=.7, encounter=1.6, footstep='leaves', occluded=True),
        'marsh':  dict(speed=.5, encounter=2.0, footstep='water', wading=4),
        'bridge': dict(speed=1.25, encounter=0., footstep='wood'),
        'paved':  dict(speed=1.0, encounter=.3, footstep='stone')},
    player=dict(sheet='res://assets/world2/aldric_map_walker.png', frame=[16, 24], feetRow=22, rows=['down', 'left', 'right', 'up'], cols=['idle', 'walk1', 'walk2', 'walk3', 'walk4'],
                walkSpeed=56, runMult=1.6, radius=3, shadow=[9, 3], fps=8),
    stage=dict(size=[960, 540], note='Pixel stage for exploring: 2x at 1080p, 4x at 4K. The art is drawn 1:1.'),
    camera=dict(follow=.12, deadzone=[48, 28], clamp=True),
    ambient=dict(color=[0.208, 0.251, 0.353], lights=lights, smoke=meta['smoke'], waterMask='res://assets/world2/water_mask.png',
                 bats=dict(center=scr([DT['morlaine'][0], DT['morlaine'][1], DT['morlaine'][2]]), radius=[140, 60], count=10)),
    locations=locs, spawns=spawns, regions=regions,
    encounters=dict(rollEveryUnits=48, base=.035, graceSeconds=6, noneWhenDanger=0,
                    pools={'1': [['skeleton', 'skeleton'], ['skeleton', 'skeleton', 'skeleton']],
                           '2': [['skeleton', 'ghoul'], ['ghoul', 'ghoul'], ['skeleton', 'skeleton', 'ghoul']],
                           '3': [['ghoul', 'wraith'], ['skeleton', 'ghoul', 'wraith'], ['wraith', 'wraith']]},
                    note='chance per roll = base x region danger x terrain encounter; no rolls in danger 0 regions, on bridges, or during the grace period'),
    time=dict(hoursPerUnit=1 / 640, note='walking advances the clock: about one hour per 640 world units'),
    overview=dict(image='res://assets/world2/overview_1920x1080.png', scale=.5, note='full-map screen (M): the art at half size, banners and the player marker on top'),
    objective=dict(q_ashen_vow=dict(road='morlaine')),
)
json.dump(world, open(f'{D_}/world2.json', 'w'), indent=1, ensure_ascii=False)

# ---------------------------------------------------------------- reference images
shutil.copy(f'{SRC}/world_map2.png', f'{REF}/world2_art_3840x2160.png')
shutil.copy('/home/claude/ashford/out/aldric_map_walker_x6.png', f'{REF}/aldric_map_walker_x6.png')
art = np.array(bg).astype(np.float32); ov = np.zeros_like(art); hit = np.zeros(art.shape[:2], bool)
col = {1: (255, 210, 60), 2: (90, 220, 90), 3: (30, 120, 40), 4: (70, 140, 200), 5: (255, 120, 255), 6: (230, 230, 230)}
Ii, Jj = np.nonzero(cls > 0); cc = cls[Ii, Jj]; x = Ii * CELL + 2.; y = Jj * CELL + 2.; z = fl[Ii, Jj]
px = (x - y + 1920).astype(int); py = ((x + y) / 2 - z - 944).astype(int)
for k, c_ in col.items():
    mk = cc == k
    for dx in range(-3, 4):
        for dy in range(-1, 2):
            X = px[mk] + dx; Y = py[mk] + dy; ok = (X >= 0) & (X < 3840) & (Y >= 0) & (Y < 2160)
            ov[Y[ok], X[ok]] = c_; hit[Y[ok], X[ok]] = True
o = art.copy(); o[hit] = art[hit] * .45 + ov[hit] * .55
from PIL import ImageDraw
im = Image.fromarray(o.astype(np.uint8)); dr = ImageDraw.Draw(im)
for L in locs:
    c = L['trigger']['center']
    if c is None: continue
    s_ = scr(c); r = L['trigger']['radius']
    dr.ellipse((s_[0] - r, s_[1] - r / 2, s_[0] + r, s_[1] + r / 2), outline=(255, 60, 60), width=3); dr.text((s_[0] + 6, s_[1] - 8), L['id'], fill=(255, 255, 255))
for k, v_ in spawns.items():
    if v_ is None: continue
    s_ = scr(v_); dr.rectangle((s_[0] - 5, s_[1] - 5, s_[0] + 5, s_[1] + 5), outline=(0, 255, 255), width=2); dr.text((s_[0] + 7, s_[1] + 2), k, fill=(0, 255, 255))
im.save(f'{REF}/world2_walk_debug.png')
im.resize((1920, 1080), Image.LANCZOS).save(f'{REF}/world2_walk_debug_small.png')
print('reachable', int((cls > 0).sum()), {CLASSES[k]: int((cls == k).sum()) for k in range(1, 7)})
print('locations', {L['id']: L['trigger']['center'] is not None for L in locs})
