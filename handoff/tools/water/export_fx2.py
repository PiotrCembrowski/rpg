"""Effects maps for the expanded world map: per-pixel surface class, river flow, shore / leaf-edge distance,
chunked like the art (512 px tiles), plus a near-water grid on the walk grid for encounters.
fx_{row}_{col}.png (RGBA8):
  R = surface class   0 none · 1 grass · 2 foliage · 3 lake · 4 river · 5 marsh water · 6 waterfall · 7 foam · 8 reeds · 9 lily pads · 10 field crops
  G = flow angle      river/waterfall: screen-space direction, 0..255 = 0..2pi (0 = +x, 64 = +y down the screen)
  B = distance        water: px to the nearest shore (cap 31) x 8 · foliage: px to the leaf edge (cap 15) x 16 · else 0
  A = 255
"""
import json, math, os, sys
import numpy as np
import cv2
from PIL import Image
from scipy.spatial import cKDTree
from matplotlib.path import Path as MPath
sys.path.insert(0, '/home/claude/ashford')
import worldmap2 as W

OUT = sys.argv[1]
SRC = '/home/claude/ashford/out'
os.makedirs(f'{OUT}/fx_chunks', exist_ok=True)
CH, CW = 2160, 3840
GROUPS = {1: ('grass', 'grass_dark', 'grass_marsh', 'mflower'), 2: ('leaf', 'leaf2', 'pine', 'leaf_aut'), 3: ('water',), 5: ('murk',),
          6: ('falls',), 7: ('foam',), 8: ('reed',), 9: ('lily',), 10: ('furrow', 'furrow2', 'furrow3', 'straw')}
cls = np.zeros((CH, CW), np.uint8); depth = np.full((CH, CW), -1e9, np.float32)
for I in (0, 1):
    for J in (0, 1):
        d = np.load(f'{SRC}/wm2_tile_{I}_{J}.npz')
        gx0, gy0 = int(d['gx0']), int(d['gy0']); h, w = d['own'].shape
        names = list(d['names']); code = np.zeros(256, np.uint8)
        for c, grp in GROUPS.items():
            for i, nm in enumerate(names):
                if nm in grp: code[i] = c
        ys, xs = slice(gy0, gy0 + h), slice(gx0, gx0 + w)
        better = d['own'] & (d['depth'] > depth[ys, xs])
        depth[ys, xs][better] = d['depth'][better]
        cls[ys, xs][better] = code[d['mat'][better]]
# lake vs river: water inside the lake outline (projected at the water surface) is lake
lake_poly = [W.toscreen(*W.R(u, v, 24), 12) for u, v in W.LAKE]
wy, wx = np.nonzero(cls == 3)
inlake = MPath(lake_poly).contains_points(np.c_[wx, wy], radius=-14)
river = ~inlake
cls[wy[river], wx[river]] = 4
# flow: nearest projected river polyline segment (rivers listed in flow order)
P, A = [], []
for (pl, wz, hw, rz) in W.RIVERS:
    pts = [W.toscreen(*W.R(u, v, rz), wz) for u, v in pl]
    for (x0, y0), (x1, y1) in zip(pts[:-1], pts[1:]):
        L = math.hypot(x1 - x0, y1 - y0); n = max(2, int(L / 3))
        ang = math.atan2(y1 - y0, x1 - x0)
        for t in np.linspace(0, 1, n): P.append((x0 + (x1 - x0) * t, y0 + (y1 - y0) * t)); A.append(ang)
tree = cKDTree(np.array(P)); A = np.array(A)
G = np.zeros((CH, CW), np.uint8)
ry, rx = np.nonzero(cls == 4)
_, idx = tree.query(np.c_[rx, ry]); G[ry, rx] = (np.mod(A[idx], 2 * math.pi) / (2 * math.pi) * 255).astype(np.uint8)
fy, fx_ = np.nonzero(cls == 6); G[fy, fx_] = 64                       # waterfalls fall straight down the screen
# distances (OpenCV, uint8 masks)
B = np.zeros((CH, CW), np.uint8)
wet = np.isin(cls, [3, 4, 5, 9]).astype(np.uint8)
dw = cv2.distanceTransform(wet, cv2.DIST_L2, 3)
B[wet > 0] = (np.minimum(dw[wet > 0], 31) * 8).astype(np.uint8)
leaf = (cls == 2).astype(np.uint8)
dl = cv2.distanceTransform(leaf, cv2.DIST_L2, 3)
B[leaf > 0] = (np.minimum(dl[leaf > 0], 15) * 16).astype(np.uint8)
fx = np.dstack([cls, G, B, np.full((CH, CW), 255, np.uint8)])
C = 512
for r in range((CH + C - 1) // C):
    for c in range((CW + C - 1) // C):
        Image.fromarray(fx[r * C:(r + 1) * C, c * C:(c + 1) * C], 'RGBA').save(f'{OUT}/fx_chunks/fx_{r}_{c}.png')
stats = {k: int((cls == k).sum()) for k in range(11)}
print('fx classes', stats)

# ---------------------------------------------------------------- near-water grid (world, 4-unit cells, like walk.png)
N, CELL = 1024, 4
I_, J_ = np.meshgrid(np.arange(N) * CELL + 2., np.arange(N) * CELL + 2., indexing='ij')
F = W.hfield(I_, J_)
wetc = (F['water'] | F['marsh']).astype(np.uint8)
dist = cv2.distanceTransform(1 - wetc, cv2.DIST_L2, 3)               # cells to the nearest water / marsh water
nw = np.minimum(dist, 255).astype(np.uint8)
kind = np.zeros((N, N), np.uint8)                                      # 1 lake · 2 river · 3 marsh: kind of the nearest water
lab_src = np.where(F['marsh'], 3, np.where(F['lake'], 1, np.where(F['water'], 2, 0))).astype(np.uint8)
_, lbl = cv2.distanceTransformWithLabels(1 - wetc, cv2.DIST_L2, 3, labelType=cv2.DIST_LABEL_PIXEL)
ys, xs = np.nonzero(wetc == 1)
lut = np.zeros(lbl.max() + 1, np.uint8)
lut[lbl[ys, xs]] = lab_src[ys, xs]
kind = lut[lbl]
Image.fromarray(nw.T, 'L').save(f'{OUT}/near_water.png')
Image.fromarray(kind.T, 'L').save(f'{OUT}/near_water_kind.png')
print('near-water cells <= 10:', int((nw <= 10).sum()))

# ---------------------------------------------------------------- debug pictures
pal = np.array([[0, 0, 0], [80, 200, 80], [20, 110, 40], [60, 120, 230], [80, 200, 255], [120, 90, 200], [255, 255, 255], [255, 220, 120], [200, 200, 60], [60, 220, 160], [200, 150, 60]], np.uint8)
bg = np.array(Image.open(f'{SRC}/world_map2.png').convert('RGB'))
dbg = bg.copy(); m = cls > 0
dbg[m] = (bg[m] * .35 + pal[cls[m]] * .65).astype(np.uint8)
dbg = np.ascontiguousarray(dbg)
for k in range(0, len(ry), 900):          # flow arrows
    y, x = ry[k], rx[k]; a = G[y, x] / 255 * 2 * math.pi
    cv2.arrowedLine(dbg, (int(x), int(y)), (int(x + 16 * math.cos(a)), int(y + 16 * math.sin(a))), (255, 255, 255), 1, cv2.LINE_AA, tipLength=.4)
Image.fromarray(dbg).save(f'{OUT}/fx_debug.png')
Image.fromarray(dbg).resize((1920, 1080), Image.LANCZOS).save(f'{OUT}/fx_debug_small.png')
heat = bg.copy()
cl = (cv2.resize(np.clip(1 - nw.T.astype(np.float32) / 12, 0, 1), (N, N)))
# project near-water cells (<=10 cells = 40 units) onto the art in red
Ii, Jj = np.nonzero((nw <= 10) & (wetc == 0)); x = Ii * CELL + 2.; y = Jj * CELL + 2.
z = F['H'][Ii, Jj]; px = (x - y + 1920).astype(int); py = ((x + y) / 2 - z - 944).astype(int)
ok = (px >= 0) & (px < CW) & (py >= 0) & (py < CH)
for dx in range(-3, 4):
    for dy in range(-1, 2):
        X = np.clip(px[ok] + dx, 0, CW - 1); Y = np.clip(py[ok] + dy, 0, CH - 1)
        heat[Y, X] = (heat[Y, X] * .4 + np.array([230, 60, 60]) * .6).astype(np.uint8)
Image.fromarray(heat).resize((1920, 1080), Image.LANCZOS).save(f'{OUT}/near_water_debug_small.png')
