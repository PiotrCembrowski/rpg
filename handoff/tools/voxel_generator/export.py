"""Export game-ready scenes: background (no people), 16-bit depth map, top-down walk grid + floor heights, scene.json."""
import json, math, os, sys, time, pickle
import numpy as np
from PIL import Image
import rooms, town2, chars
from vox import Scene

PK = '/home/claude/pack6/ashford-handoff'
NONSOLID = {'tuft', 'tuft2', 'strawbits', 'flame', 'holy', 'green_glow', 'vapour', 'web', '_proxy', 'blocker'}
NONWALK = {'water'}


def nav(S, base_z, cell, clear_h=48, max_step=16, origin=(0, 0), extent=None):
    """walk grid in world space: cell size `cell` units. returns (walk uint8, floor uint8 heights in units)"""
    vs = S.vs
    nsolid = np.zeros(256, bool); nwalk = np.zeros(256, bool)
    for mm in S.mats[1:]:
        if mm.name in NONSOLID or mm.name.startswith('rug_') or not (mm.view or mm.block): nsolid[mm.id] = True
        if mm.name in NONWALK: nwalk[mm.id] = True
    nsolid[0] = True
    W = int((extent[0] if extent else S.nx * vs) // cell); H = int((extent[1] if extent else S.ny * vs) // cell)
    walk = np.zeros((H, W), np.uint8); floor = np.zeros((H, W), np.uint8)
    cx = ((np.arange(W) + .5) * cell + origin[0]) // vs; cy = ((np.arange(H) + .5) * cell + origin[1]) // vs
    zmax = int((base_z + max_step + clear_h) // vs) + 2
    for j, yy in enumerate(cy.astype(int)):
        if not 0 <= yy < S.ny: continue
        xs = cx.astype(int); ok = (xs >= 0) & (xs < S.nx); xs = np.clip(xs, 0, S.nx - 1)
        col = S.g[xs, yy, :zmax]                        # (W, z)
        solid = ~nsolid[col]
        # floor = highest solid voxel at or below base+max_step
        lim = int((base_z + max_step) // vs)
        sub = solid[:, :lim + 1]
        idx = np.where(sub.any(1), lim - np.argmax(sub[:, ::-1], 1), -1)
        fz = (idx + 1) * vs
        fm = col[np.arange(W), np.clip(idx, 0, None)]
        clear = np.ones(W, bool)
        for k in range(1, int(clear_h // vs) + 1):
            zz = np.clip(idx + k, 0, zmax - 1); clear &= ~solid[np.arange(W), zz]
        w = ok & (idx >= 0) & clear & ~nwalk[fm] & (fz >= base_z - 8) & (fz <= base_z + max_step)
        walk[j] = w * 255; floor[j] = np.clip(fz, 0, 255)
    return walk, floor


def save_depth(S, path, crop=None):
    d = S.depth.copy()
    if crop: d = d[:, crop[0]:crop[2]]
    d[d < 0] = 0
    d16 = np.clip(np.round(d), 0, 65535).astype(np.uint16)
    Image.fromarray(d16).save(path)
    return int(d16.max())


def sprite_png(name, out):
    im = chars.make(name); im.save(out); return im.size


def export_room(key, fn, title, exits, spawn, links):
    os.makedirs(f'{PK}/scenes/{key}', exist_ok=True)
    rooms.finish = lambda *a, **k: None
    npcs = []
    orig_npc = rooms.npc
    def rec(S, name, x, y, z=rooms.FZ, **kw):
        if name == 'aldric': return
        if chars.PRESETS[name].get('hold') == 'lantern' and kw.get('hold', 'lantern') == 'lantern':
            S.light(x + 6, y + 6, z + 20, '#FFB050', 1.4, 220, 3)
        npcs.append({'sprite': f'sprites/npc_{name}.png', 'preset': name, 'x': x, 'y': y, 'z': z})
    rooms.npc = rec
    S = fn()
    rooms.npc = orig_npc
    t = time.time()
    p = S.render(f'{PK}/scenes/{key}/bg.png', exposure=1.12, shafts={'chapel': .0022, 'library': .0022, 'storeroom': .0025, 'herbalist': .0035}.get(key, .0035), levels=7)
    im = Image.open(p); bg = Image.new('RGBA', im.size, (7, 7, 10, 255)); bg.alpha_composite(im); bg.convert('RGB').save(p)
    dmax = save_depth(S, f'{PK}/scenes/{key}/depth.png')
    walk, floor = nav(S, rooms.FZ, 4)
    for ex in exits:   # door triggers are walkable
        x0, y0, x1, y1 = [int(v // 4) for v in ex['rect']]; walk[y0:y1, x0:x1] = 255
    Image.fromarray(walk).save(f'{PK}/scenes/{key}/walk.png'); Image.fromarray(floor).save(f'{PK}/scenes/{key}/floor.png')
    sc = {'id': key, 'title': title, 'kind': 'interior', 'image': 'bg.png', 'size': list(im.size),
          'projection': {'ox': S.ny * S.vs, 'oy': S.nz * S.vs, 'formula': 'sx = x - y + ox ; sy = (x + y) / 2 - z + oy'},
          'unitsPerMetre': 32, 'world': [S.nx * S.vs, S.ny * S.vs], 'groundZ': rooms.FZ,
          'depth': {'image': 'depth.png', 'encoding': 'uint16 = x + y + z of the visible surface (world units); 0 = nothing'},
          'walk': {'image': 'walk.png', 'cell': 4, 'note': 'top-down world grid, row = y / cell, col = x / cell; 255 = walkable'},
          'floor': {'image': 'floor.png', 'note': 'floor height (world units) per walk cell, for feet z'},
          'lights': [{'x': round(l[0], 1), 'y': round(l[1], 1), 'z': round(l[2], 1), 'color': [round(float(c), 3) for c in l[3:6]], 'radius': l[6]} for l in S.lights],
          'ambient': [round(float(c), 3) for c in S.amb[:3]],
          'npcs': npcs, 'spawn': spawn, 'exits': exits, 'links': links}
    json.dump(sc, open(f'{PK}/scenes/{key}/scene.json', 'w'), indent=1)
    print(key, im.size, f'{time.time() - t:.1f}s', 'npcs', len(npcs))
    return npcs


def export_town(render=True):
    key = 'ashford'; os.makedirs(f'{PK}/scenes/{key}', exist_ok=True)
    t = time.time(); S = town2.build(people=False); print('town built', round(time.time() - t))
    U, O, Bx, Mt = town2.U, town2.O, town2.Bx, town2.Mt
    def scr(sx_o, sy_o):
        return (town2.S_ * (sx_o - 480) + (town2.OXm - town2.OYm) * U + S.ny * S.vs, town2.S_ * (sy_o - 160) + (town2.OXm + town2.OYm) * U / 2 + S.nz * S.vs)
    fx0, fy0 = scr(300, 130); fx1, fy1 = scr(1400, 760)
    fx0, fy0, fx1, fy1 = int(fx0), int(fy0) - 60, int(fx1), int(fy1)
    t = time.time()
    if render:
        S.render(f'{PK}/scenes/{key}/bg.png', exposure=1.15, shafts=0, levels=7, band=160, crop=(fy0, fy1))
        im = Image.open(f'{PK}/scenes/{key}/bg.png').crop((fx0, 0, fx1, fy1 - fy0))
        bg = Image.new('RGBA', im.size, (0, 0, 0, 255)); bg.alpha_composite(im)
        bg = town2.halos(bg, S, ox=fx0, oy=fy0); bg.convert('RGB').save(f'{PK}/scenes/{key}/bg.png')
        save_depth(S, f'{PK}/scenes/{key}/depth.png', crop=(fx0, 0, fx1, fy1 - fy0))
    else:
        bg = Image.open(f'{PK}/scenes/{key}/bg.png')
    print('town render', round(time.time() - t))
    ox, oy = S.ny * S.vs - fx0, S.nz * S.vs - fy0
    walk, floor = nav(S, town2.GZ, 8)
    # the forest is impassable: block every cell with tree canopy overhead
    leaf = np.zeros(256, bool)
    for mm in S.mats[1:]:
        if mm.name in ('leaf', 'leaf2', 'pine', 'bark'): leaf[mm.id] = True
    canopy = leaf[S.g].any(2)                        # (nx, ny) voxel columns
    cv = 8 // S.vs
    cc = canopy[:canopy.shape[0] // cv * cv, :canopy.shape[1] // cv * cv].reshape(canopy.shape[0] // cv, cv, canopy.shape[1] // cv, cv).any((1, 3)).T
    hh, ww = min(walk.shape[0], cc.shape[0]), min(walk.shape[1], cc.shape[1])
    walk[:hh, :ww][cc[:hh, :ww]] = 0
    # mask out cells whose ground point is off the image
    Hc, Wc = walk.shape
    X = (np.arange(Wc) + .5) * 8; Y = (np.arange(Hc) + .5) * 8
    XX, YY = np.meshgrid(X, Y)
    sx = XX - YY + ox; sy = (XX + YY) / 2 - town2.GZ + oy
    inside = (sx > 24) & (sx < bg.width - 24) & (sy > 40) & (sy < bg.height - 16)
    walk[~inside] = 0
    # doors (world units). each: rect = trigger area in front of the door
    hx0, hy0, hx1, hy1 = Bx(35.5, -1.8, 50.5, 11.8); dxh = hx0 + .42 * (hx1 - hx0)
    tv = Bx(64.6, 1.6, 74.9, 9.7); br = Bx(55.7, -11, 64.5, -4.5); bl = Bx(66.5, -11, 75.5, -3.0)
    ch = Bx(37.5, 36.3, 48.7, 46.3); chy = (ch[1] + ch[3]) / 2; hb = Bx(50.3, 18.6, 57.2, 24.0)
    mk = Bx(56, 2.2, 64.4, 9.2)
    r = lambda a, b, c, d: [round(a), round(b), round(c), round(d)]
    exits = [
        {'id': 'hall_door', 'rect': r(dxh - 22, hy1 + 2, dxh + 22, hy1 + 34), 'to': 'council', 'spawn': 'door', 'prompt': 'Enter the Town Hall'},
        {'id': 'tavern_door', 'rect': r(tv[0] + 104, tv[3] + 2, tv[0] + 140, tv[3] + 30), 'to': 'tavern', 'spawn': 'door', 'prompt': 'Enter the Ashen Cup'},
        {'id': 'chapel_door', 'rect': r(ch[2] + 2, chy - 22, ch[2] + 30, chy + 22), 'to': 'chapel', 'spawn': 'door', 'prompt': 'Enter the chapel'},
        {'id': 'herbalist_door', 'rect': r(hb[2] + 2, hb[1] + 56, hb[2] + 28, hb[1] + 86), 'to': 'herbalist', 'spawn': 'door', 'prompt': "Enter the herbalist's hut"},
        {'id': 'library_door', 'rect': r(br[0] + 54, br[3] + 2, br[0] + 90, br[3] + 30), 'to': 'library', 'spawn': 'door', 'prompt': 'Enter'},
        {'id': 'cottage_door', 'rect': r(bl[0] + 114, bl[3] + 2, bl[0] + 150, bl[3] + 30), 'to': 'cottage', 'spawn': 'door', 'prompt': "Enter Widow Hale's house"},
        {'id': 'storeroom_door', 'rect': r(mk[0] + 10, mk[3] + 2, mk[2] - 10, mk[3] + 26), 'to': 'storeroom', 'spawn': 'door', 'prompt': 'Enter the market store'},
    ]
    for ex in exits:
        x0, y0, x1, y1 = [int(v // 8) for v in ex['rect']]; walk[y0:y1, x0:x1] = 255
    Image.fromarray(walk).save(f'{PK}/scenes/{key}/walk.png'); Image.fromarray(floor).save(f'{PK}/scenes/{key}/floor.png')
    P = lambda sx_o, sy_o: [round(v) for v in O(sx_o, sy_o)]
    npcs = [{'sprite': f'sprites/npc_{n}.png', 'preset': n, 'x': P(*p)[0], 'y': P(*p)[1], 'z': town2.GZ}
            for n, p in (('watchman', (640, 445)), ('priest', (560, 528)), ('oldwoman', (890, 470)), ('boy', (905, 474)), ('maid', (985, 505)),
                         ('patron', (1060, 470)), ('herbalist', (790, 480)), ('elder', (760, 404)))]
    spawns = {'start': P(705, 398) + [town2.GZ]}
    for ex in exits:
        a = ex['rect']; spawns[ex['id']] = [round((a[0] + a[2]) / 2), round((a[1] + a[3]) / 2) + 10, town2.GZ]
    sc = {'id': key, 'title': 'Ashford', 'kind': 'exterior', 'image': 'bg.png', 'size': list(bg.size),
          'projection': {'ox': ox, 'oy': oy, 'formula': 'sx = x - y + ox ; sy = (x + y) / 2 - z + oy'},
          'unitsPerMetre': 32, 'world': [S.nx * S.vs, S.ny * S.vs], 'groundZ': town2.GZ,
          'depth': {'image': 'depth.png', 'encoding': 'uint16 = x + y + z of the visible surface (world units); 0 = nothing'},
          'walk': {'image': 'walk.png', 'cell': 8, 'note': 'top-down world grid, row = y / cell, col = x / cell; 255 = walkable'},
          'floor': {'image': 'floor.png', 'note': 'floor height (world units) per walk cell (bridge deck and steps are higher)'},
          'lights': [{'x': round(l[0], 1), 'y': round(l[1], 1), 'z': round(l[2], 1), 'color': [round(float(c), 3) for c in l[3:6]], 'radius': l[6]} for l in S.lights],
          'ambient': [round(float(c), 3) for c in S.amb[:3]], 'moon': {'dir': [round(float(v), 3) for v in S.dirl[:3]], 'color': [round(float(v), 3) for v in S.dirl[3:6]]},
          'npcs': npcs, 'spawn': spawns, 'exits': exits}
    json.dump(sc, open(f'{PK}/scenes/{key}/scene.json', 'w'), indent=1)
    print('town exported', bg.size)
    return exits


if __name__ == '__main__':
    os.makedirs(f'{PK}/sprites', exist_ok=True)
    what = sys.argv[1:] or ['rooms', 'town']
    if 'rooms' in what:
        R = {
            'tavern': (rooms.tavern, 'The Ashen Cup', [{'id': 'door', 'rect': [8, 246, 34, 278], 'to': 'ashford', 'spawn': 'tavern_door', 'prompt': 'Leave'}], {'door': [40, 262, 4]}),
            'chapel': (rooms.chapel, 'Chapel of St. Ashford', [{'id': 'door', 'rect': [8, 216, 34, 250], 'to': 'ashford', 'spawn': 'chapel_door', 'prompt': 'Leave'}], {'door': [40, 233, 4]}),
            'council': (rooms.council, 'Council Hall', [{'id': 'door', 'rect': [180, 270, 240, 288], 'to': 'ashford', 'spawn': 'hall_door', 'prompt': 'Leave', 'edge': True}], {'door': [210, 262, 4]}),
            'library': (rooms.library, 'The Library', [{'id': 'door', 'rect': [180, 238, 240, 256], 'to': 'ashford', 'spawn': 'library_door', 'prompt': 'Leave', 'edge': True}], {'door': [210, 230, 4]}),
            'cottage': (rooms.cottage, "Widow Hale's cottage", [{'id': 'door', 'rect': [180, 238, 240, 256], 'to': 'ashford', 'spawn': 'cottage_door', 'prompt': 'Leave', 'edge': True}], {'door': [210, 228, 4]}),
            'storeroom': (rooms.storeroom, 'The market store', [{'id': 'door', 'rect': [140, 238, 200, 256], 'to': 'ashford', 'spawn': 'storeroom_door', 'prompt': 'Leave', 'edge': True}], {'door': [170, 228, 4]}),
            'herbalist': (rooms.herbalist, "The herbalist's hut", [{'id': 'door', 'rect': [130, 206, 190, 224], 'to': 'ashford', 'spawn': 'herbalist_door', 'prompt': 'Leave', 'edge': True}], {'door': [160, 196, 4]}),
        }
        allnpc = set()
        for k, (fn, title, ex, sp) in R.items():
            for n in export_room(k, fn, title, ex, sp, None): allnpc.add(n['preset'])
        pickle.dump(allnpc, open('/tmp/npcset.pkl', 'wb'))
    if 'town' in what:
        export_town()
    if 'townnav' in what:
        export_town(render=False)
    for n in chars.PRESETS:
        chars.make(n).save(f'{PK}/sprites/npc_{n}.png')
    chars.make('aldric').save(f'{PK}/sprites/player_aldric_idle.png')
    print('sprites done')
