"""Ashford town (night), laid out from the hand-drawn town plan:

  north-west: a wood and a lake          north-east: the park, Miller's Pond
  centre: the town hall on its square    the block: two houses, the merchant, the inn
  the main road runs west to east; the west road curves north into the north road
  south of the road: a deep wood (west), the creek and its bridge, Old Mag's hut,
  the chapel, and the walled graveyard.

    python3 town.py ../../assets/scenes/ashford_town [--preview out.png]

Writes bg.png, prop_*.png, walkmask.png, lightmap.png and scene.json (with
`encounters`: invisible zones that start random fights).
"""
import math
import sys

import numpy as np
from PIL import Image

from townkit import World, hx, sh, smooth, polyline_dist, value_noise, hull

NX, NY = 58, 34
W, H = 1504, 832
w = World(W, H, NX, NY, ox=16 + NY * 16, oy=64, seed=7)
rng = w.rng
gx, gy = w.gx, w.gy
shape = (H, W)

# ---------------------------------------------------------------- layout ----
MAIN_ROAD = smooth([(9.5, 16.35), (20, 16.25), (32, 16.1), (45, 15.95), (62, 15.8)], 6)
WEST_ROAD = smooth([(-5, 16.25), (3, 16.3), (9.5, 16.35), (13.5, 15.4), (16.3, 12.6), (17.6, 9.2), (19.3, 5.4),
                    (22.2, 2.7), (26.5, 1.6), (31, 1.5), (40, 1.5), (62, 1.5)], 6)
LANES = [smooth([(33.0, 1.5), (33.0, 8.8), (33.0, 15.9)], 4),
         smooth([(33.0, 8.8), (39, 8.8), (45.0, 8.8)], 4),
         smooth([(45.0, 1.5), (45.0, 8.8), (45.1, 11.2), (44.2, 13.6), (42.2, 15.2), (39.5, 15.9)], 6)]
BRIDGE_ROAD = smooth([(24.2, 16.3), (24.8, 18.6), (25.4, 21.1), (26.6, 23.4), (29.0, 25.6), (32.5, 27.2), (36.4, 27.9)], 6)
PATHS = [smooth([(29.0, 25.6), (29.7, 27.6), (29.5, 30.0)], 5),            # to the chapel door
         smooth([(29.5, 30.0), (29.9, 32.2), (28.4, 34.8)], 5),            # round the chapel to the square
         smooth([(33.5, 19.4), (34.4, 18.3), (34.6, 16.5)], 5)]            # hut door to the main road
CREEK = smooth([(-5, 20.5), (4, 20.0), (10, 20.7), (16, 20.2), (21, 20.9), (25.4, 21.1), (28.6, 22.6),
                (33.5, 22.5), (39, 21.7), (45, 21.9), (51, 21.0), (63, 20.6)], 8)

LAKE_NW = (9.3, 10.4, 4.4, 1.9)
LAKE_E = (51.3, 13.3, 4.2, 1.35)

SQUARE = (21.0, 6.6, 12.0, 9.1)       # x, y, w, d (cobbles round the town hall)
BLOCK = (33.0, 1.6, 12.6, 14.2)
PARK = (47.5, 2.6, 7.5, 7.5)
YARD = (36.0, 23.6, 14.0, 9.6)        # graveyard
GATE = (27.2, 28.6)                   # graveyard gate (gy range on the west wall)

HALL = (22.0, 7.6, 7.5, 7.2)
HOUSE_A = (33.8, 3.2, 3.8, 4.2)
HOUSE_B = (38.4, 3.2, 4.0, 4.2)
MERCHANT = (33.8, 10.2, 3.8, 4.0)
INN = (38.4, 10.0, 4.2, 4.2)
HUT = (29.8, 17.9, 3.0, 2.9)
CHAPEL = (24.6, 27.6, 4.0, 4.8)

noise = value_noise(shape, 22, 1)
noise2 = value_noise(shape, 7, 2)
fine = np.random.default_rng(3).random(shape)
inside = (gx >= 0) & (gy >= 0) & (gx <= NX) & (gy <= NY)


def rect_mask(r, pad=0.0):
    x, y, ww, dd = r
    return (gx >= x - pad) & (gx <= x + ww + pad) & (gy >= y - pad) & (gy <= y + dd + pad)


def lake_mask(l, grow=0.0):
    cx, cy, rx, ry = l
    wob = (noise2 - 0.5) * 0.25
    return ((gx - cx) / (rx + grow)) ** 2 + ((gy - cy) / (ry + grow)) ** 2 + wob <= 1


d_main = np.minimum(polyline_dist(gx, gy, MAIN_ROAD), polyline_dist(gx, gy, WEST_ROAD))
d_lane = np.min([polyline_dist(gx, gy, l) for l in LANES], axis=0)
d_bridge = polyline_dist(gx, gy, BRIDGE_ROAD)
d_path = np.min([polyline_dist(gx, gy, p) for p in PATHS], axis=0)
d_creek = polyline_dist(gx, gy, CREEK)

road = (d_main <= 1.0 + (noise2 - 0.5) * 0.15) | (d_bridge <= 0.85 + (noise2 - 0.5) * 0.12)
path = d_path <= 0.45 + (noise2 - 0.5) * 0.1
lane = d_lane <= 0.7
creek = d_creek <= 0.62 + (noise - 0.5) * 0.35
lakes = lake_mask(LAKE_NW) | lake_mask(LAKE_E)
water = creek | lakes
shore = (~water) & ((d_creek <= 0.9 + (noise - 0.5) * 0.35) | lake_mask(LAKE_NW, 0.45) | lake_mask(LAKE_E, 0.45))
bridge_deck = (d_bridge <= 0.95) & (d_creek <= 1.05)
square = rect_mask(SQUARE) | rect_mask(BLOCK)
park = rect_mask(PARK)
yard = rect_mask(YARD)

# ---------------------------------------------------------------- ground ----
def col(c):
    return np.array(hx(c), float)


img = np.zeros((H, W, 3))
grass = col('#3a4d2b') * (0.86 + 0.24 * noise[..., None]) * (0.94 + 0.12 * noise2[..., None])
img[:] = grass
tuft = fine < 0.07
img[tuft] = img[tuft] * 1.22
img[(fine > 0.93)] *= 0.78
# Forest floor (outside the town, the woods): darker, leaf litter.
NW_WOOD = [(0.3, 0.3), (15.6, 0.3), (15.4, 4.8), (13.6, 7.6), (6.0, 7.9), (0.3, 8.6)]
SW_WOOD = [(0.3, 17.6), (14.0, 17.7), (21.6, 17.8), (23.3, 19.0), (23.5, 24.0), (23.6, 33.7), (0.3, 33.7)]


def poly_mask(poly):
    from matplotlib.path import Path as MPath  # noqa: F401  (not used: fallback below)


def point_in_poly_mask(poly):
    x, y = gx, gy
    m = np.zeros(shape, bool)
    n = len(poly)
    j = n - 1
    for i in range(n):
        xi, yi = poly[i]
        xj, yj = poly[j]
        cond = ((yi > y) != (yj > y)) & (x < (xj - xi) * (y - yi) / ((yj - yi) or 1e-9) + xi)
        m ^= cond
        j = i
    return m


nw_wood = point_in_poly_mask(NW_WOOD)
sw_wood = point_in_poly_mask(SW_WOOD)
outside = ~inside
woods = nw_wood | sw_wood | outside
litter = woods & (fine < 0.12)
img[woods] = img[woods] * 0.82 + col('#2a2a1c') * 0.1
img[litter] = col('#4a3c26') * (0.8 + 0.4 * noise2[litter][..., None])
# Park lawn, graveyard turf.
img[park] = col('#40552f') * (0.9 + 0.15 * noise[park][..., None])
img[yard] = col('#30402a') * (0.85 + 0.2 * noise[yard][..., None])
# Cobbles: the square and the block.
row = np.floor(gy * 2.2)
off = (row % 2) * 0.5
seam = ((gy * 2.2) % 1 < 0.16) | (((gx * 2.2 + off) % 1) < 0.14)
tone = 1 + 0.1 * np.sin(np.floor(gx * 2.2 + off) * 7.1 + row * 3.3)
cob = col('#7f786c')[None, None, :] * tone[..., None]
cob = np.where(seam[..., None], col('#4a4540'), cob)
cm = square | lane
img[cm] = cob[cm]
# Dirt roads and paths: ruts and pebbles.
dirt = col('#76624a') * (0.88 + 0.2 * noise2[..., None])
rut = road & (np.abs((np.minimum(d_main, d_bridge)) - 0.45) < 0.07)
peb = (fine < 0.05)
img[road | path] = dirt[road | path]
img[rut & ~cm] *= 0.82
img[(road | path) & peb] = col('#9a8e7a')
# Graveyard gravel paths.
gpath = yard & ((np.abs(gy - 27.9) < 0.55) | (np.abs(gx - 43.0) < 0.5))
img[gpath] = col('#857c6e') * (0.9 + 0.2 * fine[gpath][..., None])
# Park gravel paths.
ppath = park & ((np.abs(gx - 51.25) < 0.55) | (np.abs(gy - 6.35) < 0.55))
img[ppath] = col('#8a8273') * (0.9 + 0.2 * fine[ppath][..., None])
# Shore mud and reeds, water with moonlit ripples.
img[shore] = col('#3d3527') * (0.85 + 0.3 * noise2[shore][..., None])
reeds = shore & (fine < 0.18)
img[reeds] = col('#4f5a2e')
wcol = col('#22384f')[None, None, :] * (0.85 + 0.25 * noise[..., None])
ripple = (np.sin((gx * 3 + gy * 1.2) * 4 + noise2 * 6) > 0.92) & (fine < 0.6)
wcol = np.where(ripple[..., None], col('#5b7d96'), wcol)
img[water] = wcol[water]
# The bridge deck.
plank = (((gx - gy * 0.15) * 3.2) % 1 < 0.14)
deck = np.where(plank[..., None], col('#3e2c1e'), col('#7a5a3c') * (0.9 + 0.15 * noise2[..., None]))
img[bridge_deck] = deck[bridge_deck]
w.set_ground(img)

# ---------------------------------------------------------------- blocking ----
w.block_mask(water & ~bridge_deck)
w.block_mask(bridge_deck & (d_bridge > 0.75))   # the rails
area = (gx >= 0.4) & (gy >= 0.4) & (gx <= NX - 0.4) & (gy <= NY - 0.4)

# ---------------------------------------------------------------- shadows ----
SHADOWS = []


def shadow(x, y, rx, ry):
    SHADOWS.append((x, y, rx, ry))


# ---------------------------------------------------------------- trees ----
TREE_ROWS = {}


def tree_art(x, y, kind, size, seed):
    r = __import__('random').Random(seed)
    d = w.d
    if kind == 'pine':
        d.rectangle((x - 1, y - 6, x + 1, y), fill=hx('#3a2a1c'))
        tiers = 4
        base = 9 * size
        for t in range(tiers):
            ty = y - 5 - t * 7 * size
            half = base * (1 - t / (tiers + 0.6))
            top = ty - 11 * size
            d.polygon([(x - half - 1, ty + 1), (x + half + 1, ty + 1), (x, top - 1)], fill=hx('#0e140f'))
            d.polygon([(x - half, ty), (x + half, ty), (x, top)], fill=hx('#1e3322'))
            d.polygon([(x - half, ty), (x - 1, ty), (x, top)], fill=hx('#2b4a2f'))
            for k in range(int(half)):
                px = x - half + r.random() * half * 2
                d.point((px, ty - r.random() * 3), fill=hx('#16261a'))
    elif kind == 'oak':
        d.polygon([(x - 2, y), (x + 2, y), (x + 1, y - 12 * size), (x - 1, y - 12 * size)], fill=hx('#3e2c1e'))
        d.line([(x - 2, y), (x - 1, y - 12 * size)], fill=hx('#56402a'))
        cy = y - 20 * size
        blobs = [(0, 0, 9), (-7, 3, 7), (7, 3, 7), (-4, -6, 7), (5, -6, 7), (0, -10, 6)]
        for bx, by, br in blobs:
            br = br * size
            d.ellipse((x + bx * size - br - 1, cy + by * size - br - 1, x + bx * size + br + 1, cy + by * size + br + 1), fill=hx('#0f150f'))
        for bx, by, br in blobs:
            br = br * size
            d.ellipse((x + bx * size - br, cy + by * size - br, x + bx * size + br, cy + by * size + br), fill=hx('#273d22'))
        for bx, by, br in blobs:
            br = br * size * 0.55
            d.ellipse((x + bx * size - br - 2, cy + by * size - br - 2, x + bx * size + br - 2, cy + by * size + br - 2), fill=hx('#35532c'))
        for k in range(26):
            a = r.random() * 6.28
            rr = r.random() * 12 * size
            d.point((x + math.cos(a) * rr, cy + math.sin(a) * rr * 0.9), fill=hx(r.choice(['#1a2a18', '#41623a'])))
    elif kind == 'dead':
        d.polygon([(x - 2, y), (x + 2, y), (x + 1, y - 26), (x - 1, y - 26)], fill=hx('#4a4038'))
        for (sx, sy, ex, ey) in [(0, -16, -9, -26), (0, -20, 8, -30), (-5, -21, -11, -22), (4, -25, 10, -24),
                                 (0, -26, -3, -34), (-8, -25, -9, -31)]:
            d.line([(x + sx, y + sy), (x + ex, y + ey)], fill=hx('#4a4038'))
        d.line([(x - 2, y), (x - 1, y - 26)], fill=hx('#6a5e52'))


def plant(x, y, kind=None, size=None, front=False, row_key=None, bg=False):
    """A tree with its foot at grid (x, y). Trees in a wood share row props."""
    kind = kind or rng.choice(['pine', 'pine', 'oak'])
    size = size or rng.uniform(0.85, 1.15)
    sx, sy = w.P(x, y)
    sx, sy = int(round(sx)), int(round(sy))
    seed = rng.randrange(1 << 30)
    shadow(x + 0.2, y + 0.15, 0.7 * size, 0.45 * size)
    if inside[min(H - 1, max(0, sy)), min(W - 1, max(0, sx))] and not front:
        w.block_disc(x, y, 0.32)
    key = row_key if row_key is not None else ('front' if front else ('bg' if bg else sy // 6))
    TREE_ROWS.setdefault(key, []).append((sy, sx, kind, size, seed))


def clear(x, y, r=1.0):
    """Is (x, y) free for a tree?"""
    if not (0 <= x <= NX and 0 <= y <= NY):
        return True
    for d_ in (d_main, d_bridge):
        pass
    sx, sy = w.P(x, y)
    ix, iy = int(sx), int(sy)
    if not (0 <= ix < W and 0 <= iy < H):
        return False
    if water[iy, ix] or road[iy, ix] or path[iy, ix] or lane[iy, ix] or shore[iy, ix]:
        return False
    if min(d_main[iy, ix], d_bridge[iy, ix]) < 1.0 + r or d_path[iy, ix] < 0.5 + r * 0.6 or d_creek[iy, ix] < 0.8 + r * 0.5:
        return False
    for b in (HALL, HOUSE_A, HOUSE_B, MERCHANT, INN, HUT, CHAPEL, SQUARE, BLOCK, PARK, YARD):
        bx, by, bw, bd = b
        if bx - r <= x <= bx + bw + r and by - r <= y <= by + bd + r:
            return False
    return True


def wood(poly_grid, spacing, keep=0.85):
    xs_ = [p[0] for p in poly_grid]
    ys_ = [p[1] for p in poly_grid]
    m = point_in_poly_mask(poly_grid)
    s_ = min(xs_) + min(ys_)
    while s_ < max(xs_) + max(ys_):
        t = min(xs_) - max(ys_) + rng.uniform(0, spacing)
        while t < max(xs_) - min(ys_):
            x = (s_ + t) / 2
            y = (s_ - t) / 2
            sx, sy = w.P(x, y)
            if 0 <= int(sx) < W and 0 <= int(sy) < H and m[int(sy), int(sx)] and rng.random() < keep and clear(x, y, 0.3):
                plant(x, y, row_key=('wood', round(s_ * 8)))
            t += spacing * rng.uniform(0.8, 1.5)
        s_ += spacing * 0.75


wood(NW_WOOD, 1.9)
wood(SW_WOOD, 1.8)
# Lone trees round the town, in the meadows.
for (x, y) in [(18.5, 13.8), (14.5, 2.5), (20.2, 18.4), (44.5, 18.5), (52.5, 19.0), (56.8, 4.0), (56.5, 10.5),
               (51.5, 24.0), (54.5, 27.5), (52.0, 31.5), (56.0, 30.5), (31.5, 33.0), (34.0, 31.5), (2.5, 13.0)]:
    if clear(x, y, 0.3):
        plant(x, y, kind=rng.choice(['oak', 'pine']))
# Park trees.
for (x, y) in [(49.0, 4.0), (53.6, 4.0), (49.0, 8.7), (53.6, 8.7)]:
    plant(x, y, kind='oak', size=0.95)
# The graveyard's dead tree.
plant(47.6, 25.0, kind='dead', size=1.0)
# The forest beyond the map's edges: behind (baked into the background) or in front (foreground).
for s_ in np.arange(-24, NX + NY + 24, 1.3):
    for t in np.arange(-NY - 24, NX + 24, 1.6):
        x = (s_ + t) / 2 + rng.uniform(-0.3, 0.3)
        y = (s_ - t) / 2 + rng.uniform(-0.3, 0.3)
        sx, sy = w.P(x, y)
        if not (-30 <= sx < W + 30 and 0 <= sy < H + 70):
            continue
        out_by = max(-x, -y, x - NX, y - NY)
        if out_by < 0.6:
            continue
        # Leave the roads, the creek and the chapel path open where they leave the map.
        if any(math.hypot(x - ex, y - ey) < er for ex, ey, er in [(NX + 1, 15.9, 2.6), (NX + 1, 1.5, 2.4), (-1, 16.2, 2.6),
                                                                     (28.2, NY + 1, 2.4), (-1, 20.5, 1.6), (NX + 1, 20.6, 1.6)]):
            continue
        front = x > NX or y > NY
        plant(x, y, front=front, bg=not front)

# ---------------------------------------------------------------- buildings ----
WINDOW_GLASS = '#e8b060'


def roof_gable(b, h, rh, ridge, colr, o=0.3, style='slate'):
    """Gable roof over box b=(x0,y0,x1,y1), wall height h, ridge height rh above it."""
    x0, y0, x1, y1 = b
    if ridge == 'x':
        ym = (y0 + y1) / 2
        back = [w.P(x0 - o, ym, h + rh), w.P(x1 + o, ym, h + rh), w.P(x1 + o, y0 - o, h), w.P(x0 - o, y0 - o, h)]
        front = [w.P(x0 - o, y1 + o, h), w.P(x1 + o, y1 + o, h), w.P(x1 + o, ym, h + rh), w.P(x0 - o, ym, h + rh)]
        gable = [w.P(x1, y0, h), w.P(x1, y1, h), w.P(x1, ym, h + rh)]
        w.poly(back, sh(colr, 0.55))
        w.poly(gable, None)
        return front, gable, 'x', ym
    xm = (x0 + x1) / 2
    back = [w.P(xm, y0 - o, h + rh), w.P(xm, y1 + o, h + rh), w.P(x0 - o, y1 + o, h), w.P(x0 - o, y0 - o, h)]
    front = [w.P(x1 + o, y0 - o, h), w.P(x1 + o, y1 + o, h), w.P(xm, y1 + o, h + rh), w.P(xm, y0 - o, h + rh)]
    gable = [w.P(x0, y1, h), w.P(x1, y1, h), w.P(xm, y1, h + rh)]
    return front, gable, 'y', xm


def draw_roof(b, h, rh, ridge, colr, style, o=0.3):
    x0, y0, x1, y1 = b
    if ridge == 'x':
        ym = (y0 + y1) / 2
        back = [w.P(x0 - o, ym, h + rh), w.P(x1 + o, ym, h + rh), w.P(x1 + o, y0 - o, h), w.P(x0 - o, y0 - o, h)]
        front = [w.P(x0 - o, y1 + o, h), w.P(x1 + o, y1 + o, h), w.P(x1 + o, ym, h + rh), w.P(x0 - o, ym, h + rh)]
        w.poly(back, sh(colr, 0.5))
        w.poly(front, sh(colr, 0.95))
        # Courses along the slope.
        n = 6
        for k in range(1, n):
            t = k / n
            a = (x0 - o, y1 + o + (ym - (y1 + o)) * t, h + rh * t)
            c = (x1 + o, a[1], a[2])
            w.d.line([w.P(*a), w.P(*c)], fill=sh(colr, 0.7))
        if style == 'thatch':
            for k in range(int((x1 - x0 + 2 * o) * 7)):
                u = x0 - o + k / 7
                w.d.line([w.P(u, y1 + o, h), w.P(u + 0.05, ym, h + rh)], fill=sh(colr, 0.8 if k % 2 else 1.08))
        w.d.line([w.P(x0 - o, ym, h + rh), w.P(x1 + o, ym, h + rh)], fill=sh(colr, 1.25))
        w.d.line([w.P(x0 - o, y1 + o, h), w.P(x1 + o, y1 + o, h)], fill=sh(colr, 0.4))
        # The +gx end: the gable wall is drawn by the caller; the roof's end edge.
        w.d.line([w.P(x1 + o, y1 + o, h), w.P(x1 + o, ym, h + rh), w.P(x1 + o, y0 - o, h)], fill=sh(colr, 0.45))
    else:
        xm = (x0 + x1) / 2
        back = [w.P(xm, y0 - o, h + rh), w.P(xm, y1 + o, h + rh), w.P(x0 - o, y1 + o, h), w.P(x0 - o, y0 - o, h)]
        front = [w.P(x1 + o, y0 - o, h), w.P(x1 + o, y1 + o, h), w.P(xm, y1 + o, h + rh), w.P(xm, y0 - o, h + rh)]
        w.poly(back, sh(colr, 0.85))
        w.poly(front, sh(colr, 0.62))
        n = 6
        for k in range(1, n):
            t = k / n
            a = (x1 + o + (xm - (x1 + o)) * t, y0 - o, h + rh * t)
            c = (a[0], y1 + o, a[2])
            w.d.line([w.P(*a), w.P(*c)], fill=sh(colr, 0.5))
            a2 = (x0 - o + (xm - (x0 - o)) * t, y0 - o, h + rh * t)
            c2 = (a2[0], y1 + o, a2[2])
            w.d.line([w.P(*a2), w.P(*c2)], fill=sh(colr, 0.7))
        if style == 'thatch':
            for k in range(int((y1 - y0 + 2 * o) * 7)):
                v = y0 - o + k / 7
                w.d.line([w.P(x0 - o, v, h), w.P(xm, v + 0.05, h + rh)], fill=sh(colr, 0.78 if k % 2 else 1.0))
        w.d.line([w.P(xm, y0 - o, h + rh), w.P(xm, y1 + o, h + rh)], fill=sh(colr, 1.25))
        w.d.line([w.P(x0 - o, y1 + o, h), w.P(xm, y1 + o, h + rh), w.P(x1 + o, y1 + o, h)], fill=sh(colr, 0.4))


def walls(b, h, style, c, trim='#3a2a1c'):
    x0, y0, x1, y1 = b
    L = [w.P(x0, y1, 0), w.P(x1, y1, 0), w.P(x1, y1, h), w.P(x0, y1, h)]
    R = [w.P(x1, y0, 0), w.P(x1, y1, 0), w.P(x1, y1, h), w.P(x1, y0, h)]
    w.poly(L, sh(c, 0.92))
    w.poly(R, sh(c, 0.66))
    for face, length, f in (('L', x1 - x0, 0.92), ('R', y1 - y0, 0.66)):
        if style == 'stone':
            for z in range(4, int(h), 6):
                w.fline(face, b, (0, z), (length, z), sh('#5a554c', f))
                off = (z // 6) % 2 * 0.25
                u = off
                while u < length:
                    w.fline(face, b, (u, z), (u, min(h, z + 6)), sh('#5a554c', f))
                    u += 0.5
        elif style == 'timber':
            for u in (0.05, length - 0.05):
                w.fline(face, b, (u, 0), (u, h), sh(trim, f), 2)
            w.fline(face, b, (0, h * 0.5), (length, h * 0.5), sh(trim, f), 2)
            w.fline(face, b, (0, h - 1), (length, h - 1), sh(trim, f), 2)
            k = 1.0
            while k < length - 0.4:
                w.fline(face, b, (k, 0), (k, h), sh(trim, f), 1)
                w.fline(face, b, (k - 0.6, h * 0.5), (k, h - 1), sh(trim, f), 1)
                k += 1.3
        elif style == 'planks':
            u = 0.0
            while u < length:
                w.fline(face, b, (u, 0), (u, h), sh('#3a2a1c', f))
                u += 0.28
        w.fline(face, b, (0, 0), (length, 0), sh('#1c1612', f), 1)
    w.d.line([w.P(x1, y1, 0), w.P(x1, y1, h)], fill=sh(c, 0.4))


def window(b, face, u, z, ww=0.55, hh=11, lit=True, glass=None):
    pts = [(u, z), (u + ww, z), (u + ww, z + hh), (u, z + hh)]
    w.fpoly(face, b, [(u - 0.08, z - 2), (u + ww + 0.08, z - 2), (u + ww + 0.08, z + hh + 2), (u - 0.08, z + hh + 2)], hx('#2a1e16'))
    g = glass or (WINDOW_GLASS if lit else '#1a2230')
    scr = [w.fpt(face, b, a, c) for a, c in pts]
    w.poly(scr, hx(g))
    if lit:
        w.glow_poly(scr, g)
    w.fline(face, b, (u + ww / 2, z), (u + ww / 2, z + hh), hx('#2a1e16'))
    w.fline(face, b, (u, z + hh / 2), (u + ww, z + hh / 2), hx('#2a1e16'))
    if lit:
        mid = w.fpt(face, b, u + ww / 2, z)
        # Spill on the ground in front of the face.
        x0, y0, x1, y1 = b
        gp = w.P(x0 + u + ww / 2, y1 + 1.0) if face == 'L' else w.P(x1 + 1.0, y0 + u + ww / 2)
        w.light(gp, 46, 0.32, 'warm')
        w.light(mid, 24, 0.25, 'warm')


def door(b, face, u, ww=0.8, hh=18, colr='#4a3020', arch=True, lit_gap=True):
    w.fpoly(face, b, [(u - 0.12, 0), (u + ww + 0.12, 0), (u + ww + 0.12, hh + 2), (u + ww / 2, hh + 6), (u - 0.12, hh + 2)], hx('#2a2018'))
    w.fpoly(face, b, [(u, 0), (u + ww, 0), (u + ww, hh), (u + ww / 2, hh + (4 if arch else 0)), (u, hh)], hx(colr))
    w.fline(face, b, (u + ww / 2, 0), (u + ww / 2, hh + 3), hx('#1c140e'))
    for z in (5, hh - 5):
        w.fline(face, b, (u, z), (u + ww, z), hx('#2a1e16'))
    p = w.fpt(face, b, u + ww * 0.32, hh * 0.45)
    w.d.point(p, fill=hx('#c9a961'))
    if lit_gap:
        g0 = w.fpt(face, b, u, 0)
        g1 = w.fpt(face, b, u + ww, 0)
        w.glow_poly([g0, g1, (g1[0], g1[1] - 1), (g0[0], g0[1] - 1)], '#e8a050')


def chimney(x, y, h_base, hh=12):
    w.box(x, y, 0.45, 0.45, hh, '#6a625a', z=h_base)
    w.box(x - 0.05, y - 0.05, 0.55, 0.55, 2, '#4a4540', z=h_base + hh)


def building_box(r, h):
    x, y, ww, dd = r
    w.block_rect(x, y, ww, dd, pad=0.15)
    return (x, y, x + ww, y + dd)


def town_hall():
    b = building_box(HALL, 0)
    x0, y0, x1, y1 = b
    h = 58
    walls(b, h, 'stone', '#a39d90')
    # A plinth and string course.
    w.fline('L', b, (0, 3), (x1 - x0, 3), hx('#4a4640'), 2)
    w.fline('R', b, (0, 3), (y1 - y0, 3), hx('#3a3630'), 2)
    w.fline('L', b, (0, 30), (x1 - x0, 30), hx('#6e6a60'), 2)
    w.fline('R', b, (0, 30), (y1 - y0, 30), hx('#4a4640'), 2)
    for k in range(6):
        u = 0.6 + k * 1.15
        if abs(u + 0.3 - (x1 - x0) / 2) < 0.9:
            continue
        window(b, 'L', u, 9, ww=0.6, hh=14, lit=k in (1, 4))
        window(b, 'L', u, 36, ww=0.6, hh=14, lit=k in (0, 2, 5))
    for k in range(5):
        u = 0.6 + k * 1.3
        window(b, 'R', u, 9, ww=0.6, hh=14, lit=k == 3)
        window(b, 'R', u, 36, ww=0.6, hh=14, lit=k in (1, 2))
    door(b, 'L', (x1 - x0) / 2 - 0.55, ww=1.1, hh=22, colr='#3e2618')
    # Banners either side of the door.
    for u in ((x1 - x0) / 2 - 1.5, (x1 - x0) / 2 + 1.05):
        w.fpoly('L', b, [(u, 34), (u + 0.45, 34), (u + 0.45, 16), (u + 0.225, 12), (u, 16)], hx('#7a2a24'))
        w.fpoly('L', b, [(u + 0.15, 30), (u + 0.3, 30), (u + 0.3, 20), (u + 0.15, 20)], hx('#c9a961'))
    draw_roof(b, h, 26, 'x', '#4b4855', 'slate')
    # Clock tower on the ridge, over the door.
    tx, ty = (x0 + x1) / 2 - 0.9, (y0 + y1) / 2 - 0.9
    tb = (tx, ty, tx + 1.8, ty + 1.8)
    th0 = h + 8
    w.box(tx, ty, 1.8, 1.8, 34, '#a39d90', z=th0, top_on=False)
    for face in ('L', 'R'):
        c = w.fpt(face, tb, 0.9, th0 + 20)
        w.d.ellipse((c[0] - 6, c[1] - 6, c[0] + 6, c[1] + 6), fill=hx('#2a2420'))
        w.d.ellipse((c[0] - 5, c[1] - 5, c[0] + 5, c[1] + 5), fill=hx('#e6dcc0'))
        w.glow_poly([(c[0] - 3, c[1] - 4), (c[0] + 3, c[1] - 4), (c[0] + 4, c[1]), (c[0] + 3, c[1] + 4), (c[0] - 3, c[1] + 4), (c[0] - 4, c[1])], '#efe2b8')
        w.d.line([c, (c[0], c[1] - 4)], fill=hx('#1c1612'))
        w.d.line([c, (c[0] + 3, c[1] + 1)], fill=hx('#1c1612'))
        w.glow_px(c[0], c[1] - 3, '#1c1612')
        w.glow_px(c[0], c[1] - 2, '#1c1612')
        w.glow_px(c[0] + 1, c[1], '#1c1612')
        w.glow_px(c[0] + 2, c[1] + 1, '#1c1612')
    top = th0 + 34
    apex = w.P(tx + 0.9, ty + 0.9, top + 26)
    w.poly([w.P(tx - 0.15, ty + 1.95, top), w.P(tx + 1.95, ty + 1.95, top), apex], sh('#3e3b48', 0.95))
    w.poly([w.P(tx + 1.95, ty - 0.15, top), w.P(tx + 1.95, ty + 1.95, top), apex], sh('#3e3b48', 0.6))
    w.d.line([apex, (apex[0], apex[1] - 6)], fill=hx('#8e6f34'))
    w.d.line([(apex[0] - 2, apex[1] - 4), (apex[0] + 2, apex[1] - 4)], fill=hx('#8e6f34'))
    w.light(w.P((x0 + x1) / 2, y1 + 1.2), 70, 0.35, 'warm')
    # Steps before the door.
    for k in range(2):
        w.box((x0 + x1) / 2 - 0.9 + k * 0.1, y1 + 0.05, 1.8 - k * 0.2, 0.35 - k * 0.12, 3 - k, '#8a857a', z=k * 3)


def house(r, h, wall_c, roof_c, ridge, lit, door_u, style='timber', roof_style='slate', extra=None, chim=None):
    b = building_box(r, 0)
    x0, y0, x1, y1 = b
    walls(b, h, style, wall_c)
    lw, rw = x1 - x0, y1 - y0
    for k, u in enumerate(np.arange(0.5, lw - 0.6, 1.25)):
        if abs(u + 0.3 - door_u - 0.4) < 0.7:
            continue
        window(b, 'L', u, 6, lit=lit[0] and k % 2 == 0)
        if h > 30:
            window(b, 'L', u, h - 16, lit=lit[0] and k % 2 == 1)
    for k, u in enumerate(np.arange(0.6, rw - 0.6, 1.4)):
        window(b, 'R', u, 6, lit=lit[1] and k == 0)
        if h > 30:
            window(b, 'R', u, h - 16, lit=lit[1] and k == 1)
    door(b, 'L', door_u, lit_gap=lit[0])
    if extra:
        extra(b, h)
    if ridge == 'y':
        rh = 20
        xm = (x0 + x1) / 2
        gable = [w.P(x0, y1, h), w.P(x1, y1, h), w.P(xm, y1, h + rh)]
        w.poly(gable, sh(wall_c, 0.92))
        if style == 'timber':
            w.d.line([w.P(x0, y1, h), w.P(xm, y1, h + rh), w.P(x1, y1, h)], fill=hx('#3a2a1c'), width=2)
            w.d.line([w.P(xm, y1, h), w.P(xm, y1, h + rh)], fill=hx('#3a2a1c'))
        draw_roof(b, h, rh, 'y', roof_c, roof_style)
    else:
        rh = 18
        ym = (y0 + y1) / 2
        gable = [w.P(x1, y0, h), w.P(x1, y1, h), w.P(x1, ym, h + rh)]
        w.poly(gable, sh(wall_c, 0.66))
        draw_roof(b, h, rh, 'x', roof_c, roof_style)
    if chim:
        chimney(*chim, h + 4)
    return b


def merchant_extra(b, h):
    x0, y0, x1, y1 = b
    # Striped awning over the front.
    for k in range(8):
        u0 = 0.2 + k * (x1 - x0 - 0.4) / 8
        u1 = u0 + (x1 - x0 - 0.4) / 8
        c = '#8a2e26' if k % 2 == 0 else '#d8ccb0'
        w.poly([w.P(x0 + u0, y1, h - 8), w.P(x0 + u1, y1, h - 8), w.P(x0 + u1, y1 + 0.9, h - 16), w.P(x0 + u0, y1 + 0.9, h - 16)], hx(c))
    w.d.line([w.P(x0 + 0.2, y1 + 0.9, h - 16), w.P(x1 - 0.2, y1 + 0.9, h - 16)], fill=hx('#3a2a1c'))
    # Hanging sign: a set of scales.
    p = w.fpt('R', b, 1.2, h - 10)
    w.d.rectangle((p[0] + 2, p[1], p[0] + 12, p[1] + 7), fill=hx('#5a3e26'))
    w.d.line([(p[0] + 4, p[1] + 2), (p[0] + 10, p[1] + 2)], fill=hx('#c9a961'))
    w.d.line([(p[0] + 7, p[1] + 1), (p[0] + 7, p[1] + 5)], fill=hx('#c9a961'))


def inn_extra(b, h):
    x0, y0, x1, y1 = b
    # Bracket and a lantern sign over the door.
    p = w.fpt('L', b, 2.8, h - 14)
    w.d.line([p, (p[0] + 10, p[1] + 5)], fill=hx('#2a2420'), width=2)
    w.d.rectangle((p[0] + 6, p[1] + 6, p[0] + 16, p[1] + 14), fill=hx('#5a3e26'))
    w.d.rectangle((p[0] + 7, p[1] + 7, p[0] + 15, p[1] + 13), fill=hx('#3a2818'))
    w.glow_poly([(p[0] + 10, p[1] + 8), (p[0] + 12, p[1] + 8), (p[0] + 12, p[1] + 12), (p[0] + 10, p[1] + 12)], '#f0c060')
    w.light((p[0] + 11, p[1] + 30), 60, 0.45, 'warm')


def hut_extra(b, h):
    x0, y0, x1, y1 = b
    # Bundles of herbs and a skull hung by the door.
    for u in (0.4, 0.9, 2.1, 2.5):
        p = w.fpt('R', b, u, h - 3)
        w.d.line([p, (p[0], p[1] + 4)], fill=hx('#2a2018'))
        w.d.ellipse((p[0] - 2, p[1] + 4, p[0] + 2, p[1] + 9), fill=hx(rng.choice(['#5a6a2e', '#6e5a2e', '#7a4a3a'])))
    p = w.fpt('R', b, 0.3, 14)
    w.d.ellipse((p[0] - 2, p[1] - 2, p[0] + 2, p[1] + 2), fill=hx('#d8d4c4'))
    w.d.point((p[0] - 1, p[1]), fill=hx('#1c1916'))
    w.d.point((p[0] + 1, p[1]), fill=hx('#1c1916'))


def chapel():
    b = building_box(CHAPEL, 0)
    x0, y0, x1, y1 = b
    h = 36
    walls(b, h, 'stone', '#9a958a')
    for k in range(3):
        u = 0.7 + k * 1.35
        window(b, 'L', u, 10, ww=0.5, hh=16, glass='#a8323a')
        w.glow_poly([w.fpt('L', b, u + 0.1, 18), w.fpt('L', b, u + 0.4, 18), w.fpt('L', b, u + 0.4, 21), w.fpt('L', b, u + 0.1, 21)], '#4a6ab0')
    door(b, 'R', (y1 - y0) / 2 - 0.55, ww=1.1, hh=20, colr='#5a2a1c')
    # Rose window over the door.
    c = w.fpt('R', b, (y1 - y0) / 2, h - 6)
    w.d.ellipse((c[0] - 4, c[1] - 4, c[0] + 4, c[1] + 4), fill=hx('#2a2420'))
    w.glow_poly([(c[0] - 3, c[1] - 1), (c[0] - 1, c[1] - 3), (c[0] + 1, c[1] - 3), (c[0] + 3, c[1] - 1), (c[0] + 3, c[1] + 1),
                 (c[0] + 1, c[1] + 3), (c[0] - 1, c[1] + 3), (c[0] - 3, c[1] + 1)], '#b8323a')
    rh = 22
    ym = (y0 + y1) / 2
    w.poly([w.P(x1, y0, h), w.P(x1, y1, h), w.P(x1, ym, h + rh)], sh('#9a958a', 0.66))
    draw_roof(b, h, rh, 'x', '#46434e', 'slate')
    # Bell-cote and cross at the front gable.
    ax, ay, az = x1 - 0.2, ym, h + rh
    w.box(ax - 0.5, ay - 0.5, 1.0, 1.0, 14, '#9a958a', z=az - 2)
    arch = w.P(ax + 0.5, ay, az + 4)
    w.d.rectangle((arch[0] - 2, arch[1] - 7, arch[0] + 2, arch[1]), fill=hx('#141012'))
    w.d.point((arch[0], arch[1] - 3), fill=hx('#8e6f34'))
    tip = w.P(ax, ay, az + 12)
    w.poly([w.P(ax - 0.6, ay + 0.6, az + 12), w.P(ax + 0.6, ay + 0.6, az + 12), w.P(ax, ay, az + 24)], sh('#46434e', 0.9))
    w.poly([w.P(ax + 0.6, ay - 0.6, az + 12), w.P(ax + 0.6, ay + 0.6, az + 12), w.P(ax, ay, az + 24)], sh('#46434e', 0.6))
    top = w.P(ax, ay, az + 24)
    w.d.line([top, (top[0], top[1] - 8)], fill=hx('#c9a961'))
    w.d.line([(top[0] - 2, top[1] - 6), (top[0] + 2, top[1] - 6)], fill=hx('#c9a961'))
    w.light(w.P(x1 + 1.0, ym), 60, 0.4, 'red')
    w.light(w.P(x0 + 2, y1 + 1.2), 60, 0.3, 'red')


w.prop(HALL[0] + HALL[2], HALL[1] + HALL[3], town_hall, 'town_hall')
w.prop(HOUSE_A[0] + HOUSE_A[2], HOUSE_A[1] + HOUSE_A[3],
       lambda: house(HOUSE_A, 30, '#cfc2a2', '#7a3a2e', 'y', (False, False), 1.5, roof_style='tile', chim=(34.6, 4.0)), 'cobb_house')
w.prop(HOUSE_B[0] + HOUSE_B[2], HOUSE_B[1] + HOUSE_B[3],
       lambda: house(HOUSE_B, 30, '#c8bea4', '#4b4855', 'y', (True, True), 1.6, chim=(41.4, 4.0)), 'hollin_house')
w.prop(MERCHANT[0] + MERCHANT[2], MERCHANT[1] + MERCHANT[3],
       lambda: house(MERCHANT, 32, '#d2c6a8', '#4b4855', 'x', (True, False), 1.5, extra=merchant_extra), 'merchant')
w.prop(INN[0] + INN[2], INN[1] + INN[3],
       lambda: house(INN, 44, '#cbbd9c', '#7a3a2e', 'x', (True, True), 1.7, roof_style='tile', extra=inn_extra, chim=(41.6, 11.0)), 'inn')
w.prop(HUT[0] + HUT[2], HUT[1] + HUT[3],
       lambda: hut(), 'hut')
w.prop(CHAPEL[0] + CHAPEL[2], CHAPEL[1] + CHAPEL[3], chapel, 'chapel')


def hut():
    b = building_box(HUT, 0)
    x0, y0, x1, y1 = b
    h = 18
    walls(b, h, 'planks', '#6b5038')
    window(b, 'L', 0.6, 6, ww=0.45, hh=7, glass='#8ac06a')
    w.light(w.P(x0 + 1.0, y1 + 1.0), 40, 0.3, 'green')
    door(b, 'R', 1.1, ww=0.75, hh=14, colr='#3e2a1a', arch=False)
    hut_extra(b, h)
    rh = 20
    ym = (y0 + y1) / 2
    w.poly([w.P(x1, y0, h), w.P(x1, y1, h), w.P(x1, ym, h + rh)], sh('#6b5038', 0.6))
    draw_roof(b, h, rh, 'x', '#8a7442', 'thatch', o=0.45)


# ---------------------------------------------------------------- small props ----
def lamp(x, y, name):
    def draw():
        p = w.P(x, y)
        w.d.rectangle((p[0] - 1, p[1] - 22, p[0], p[1]), fill=hx('#1c1a1a'))
        w.d.rectangle((p[0] - 2, p[1] - 1, p[0] + 1, p[1]), fill=hx('#2a2626'))
        w.d.rectangle((p[0] - 3, p[1] - 28, p[0] + 2, p[1] - 22), fill=hx('#1c1a1a'))
        w.glow_poly([(p[0] - 2, p[1] - 27), (p[0] + 1, p[1] - 27), (p[0] + 1, p[1] - 23), (p[0] - 2, p[1] - 23)], '#f0c060')
        w.d.line([(p[0] - 3, p[1] - 29), (p[0] + 2, p[1] - 29)], fill=hx('#1c1a1a'))
        w.light((p[0], p[1] - 4), 58, 0.5, 'warm')
    w.block_disc(x, y, 0.18)
    w.prop(x, y, draw, name)


LAMPS = [(12.2, 14.9), (20.5, 15.1), (30.5, 14.95), (33.7, 15.1), (44.5, 14.8), (50.0, 15.0), (56.0, 14.8),
         (23.7, 17.6), (35.6, 26.6), (30.4, 29.2), (16.4, 8.4), (46.6, 2.5), (46.0, 9.6), (45.9, 6.9)]
for i, (x, y) in enumerate(LAMPS):
    lamp(x, y, f'lamp_{i}')


def grave(x, y, name, kind, mound=True):
    def draw():
        p = w.P(x, y)
        if mound:
            pass
        if kind == 'stone':
            w.box(x - 0.25, y - 0.06, 0.5, 0.12, 9, '#8a857c')
            t = w.P(x, y, 9)
            w.d.ellipse((t[0] - 5, t[1] - 3, t[0] + 3, t[1] + 3), fill=hx('#8a857c'))
            w.d.line([(t[0] - 3, t[1] + 4), (t[0], t[1] + 4)], fill=hx('#5a554c'))
        elif kind == 'cross':
            w.d.rectangle((p[0] - 1, p[1] - 14, p[0], p[1]), fill=hx('#9a958a'))
            w.d.rectangle((p[0] - 4, p[1] - 11, p[0] + 3, p[1] - 10), fill=hx('#9a958a'))
            w.d.line([(p[0] - 1, p[1] - 14), (p[0] - 1, p[1])], fill=hx('#c4beb0'))
        elif kind == 'wood':
            w.d.rectangle((p[0] - 1, p[1] - 12, p[0], p[1]), fill=hx('#5a4430'))
            w.d.rectangle((p[0] - 3, p[1] - 9, p[0] + 2, p[1] - 8), fill=hx('#5a4430'))
        elif kind == 'tall':
            w.box(x - 0.2, y - 0.2, 0.4, 0.4, 16, '#9a958a')
            w.box(x - 0.28, y - 0.28, 0.56, 0.56, 2, '#7a766f', z=16)
            t = w.P(x, y, 18)
            w.poly([(t[0] - 4, t[1]), (t[0] + 4, t[1]), (t[0], t[1] - 8)], hx('#8a857c'))
    w.block_rect(x - 0.28, y - 0.1, 0.56, 0.2, pad=0.08)
    w.prop(x, y, draw, name)


def grave_mounds():
    for (x, y, kind) in GRAVES:
        if kind == 'open':
            continue
        c = w.P(x, y + 0.55)
        w.d.polygon([w.P(x - 0.3, y + 0.15), w.P(x + 0.3, y + 0.15), w.P(x + 0.3, y + 0.95), w.P(x - 0.3, y + 0.95)], fill=hx('#3a3024'))


GRAVES = []
for gi, y in enumerate([24.6, 26.3, 29.4, 31.1, 32.6]):
    for x in np.arange(37.3, 49.5, 1.25):
        if abs(x - 43.0) < 0.9 or (47.0 < x < 48.6 and y < 26):
            continue
        r_ = rng.random()
        kind = 'open' if (gi, round(x, 2)) in {(1, 39.8), (3, 45.8), (4, 38.55)} else (
            'cross' if r_ < 0.3 else 'wood' if r_ < 0.45 else 'tall' if r_ < 0.55 else 'stone')
        GRAVES.append((x, y, kind))
for i, (x, y, kind) in enumerate(GRAVES):
    if kind == 'open':
        continue
    grave(x, y, f'grave_{i}', kind)


def fence_segments():
    x0, y0, ww, dd = YARD
    x1, y1 = x0 + ww, y0 + dd
    segs = []
    for k in range(int(ww)):
        segs.append(((x0 + k, y0), (x0 + k + 1, y0)))
        segs.append(((x0 + k, y1), (x0 + k + 1, y1)))
    for k in range(int(math.ceil(dd))):
        a, c = y0 + k, min(y1, y0 + k + 1)
        segs.append(((x1, a), (x1, c)))
        if not (GATE[0] - 0.3 < (a + c) / 2 < GATE[1] + 0.3):
            segs.append(((x0, a), (x0, c)))
    return segs


def wall_seg(a, c, name):
    def draw():
        (ax, ay), (cx, cy) = a, c
        # Low stone wall with iron railings.
        if ay == cy:
            w.box(ax, ay - 0.12, cx - ax, 0.24, 6, '#7a766f')
        else:
            w.box(ax - 0.12, ay, 0.24, cy - ay, 6, '#7a766f')
        n = 4
        for k in range(n + 1):
            t = k / n
            p = w.P(ax + (cx - ax) * t, ay + (cy - ay) * t, 6)
            w.d.line([p, (p[0], p[1] - 9)], fill=hx('#1c1a1a'))
            w.d.point((p[0], p[1] - 10), fill=hx('#4a4642'))
        w.d.line([w.P(ax, ay, 13), w.P(cx, cy, 13)], fill=hx('#1c1a1a'))
    (ax, ay), (cx, cy) = a, c
    if ay == cy:
        w.block_rect(ax, ay - 0.15, cx - ax, 0.3, pad=0.05)
    else:
        w.block_rect(ax - 0.15, ay, 0.3, cy - ay, pad=0.05)
    w.prop(max(ax, cx), max(ay, cy), draw, name)


for i, (a, c) in enumerate(fence_segments()):
    wall_seg(a, c, f'yard_wall_{i}')


def gate_pillars():
    for k, y in enumerate((GATE[0] - 0.25, GATE[1] + 0.25)):
        def draw(y=y):
            w.box(YARD[0] - 0.25, y - 0.25, 0.5, 0.5, 18, '#8a857c')
            w.box(YARD[0] - 0.32, y - 0.32, 0.64, 0.64, 3, '#6e6a62', z=18)
        w.block_rect(YARD[0] - 0.25, y - 0.25, 0.5, 0.5)
        w.prop(YARD[0] + 0.25, y + 0.25, draw, f'gate_pillar_{k}')


gate_pillars()


def well():
    x, y = 31.2, 12.2

    def draw():
        w.box(x - 0.5, y - 0.5, 1.0, 1.0, 7, '#7a766f')
        w.box(x - 0.35, y - 0.35, 0.7, 0.7, 1, '#1a2230', z=6, outline=False)
        for (px, py) in ((x - 0.45, y - 0.45), (x + 0.4, y + 0.4)):
            a = w.P(px, py, 6)
            w.d.line([a, (a[0], a[1] - 14)], fill=hx('#4a3424'))
        w.d.line([w.P(x - 0.45, y - 0.45, 20), w.P(x + 0.4, y + 0.4, 20)], fill=hx('#4a3424'), width=2)
        w.poly([w.P(x - 0.7, y - 0.7, 20), w.P(x + 0.65, y - 0.7, 20), w.P(x + 0.65, y + 0.65, 20), w.P(x - 0.7, y + 0.65, 20)], hx('#5a3e2c'))
    w.block_rect(x - 0.5, y - 0.5, 1.0, 1.0)
    w.prop(x + 0.5, y + 0.5, draw, 'well')
    w.hot('well', [(x - 0.5, y - 0.5, 0), (x + 0.5, y + 0.5, 0), (x - 0.5, y + 0.5, 22), (x + 0.5, y - 0.5, 22)], (x + 0.4, y + 1.2),
          'The town well. Someone has chalked a cross on the lid, and then another, and another.')


well()


def notice_board():
    x, y = 28.9, 15.4

    def draw():
        for dx in (-0.5, 0.5):
            a = w.P(x + dx, y)
            w.d.line([a, (a[0], a[1] - 18)], fill=hx('#3e2c1e'), width=2)
        w.poly([w.P(x - 0.65, y, 20), w.P(x + 0.65, y, 20), w.P(x + 0.65, y, 9), w.P(x - 0.65, y, 9)], hx('#5a3e26'))
        for k in range(3):
            q = w.P(x - 0.45 + k * 0.38, y, 18)
            w.d.rectangle((q[0], q[1], q[0] + 5, q[1] + 6), fill=hx('#d8ccb0'))
    w.block_rect(x - 0.6, y - 0.1, 1.2, 0.2)
    w.prop(x, y, draw, 'notice_board')
    w.hot('notice_board', [(x - 0.65, y, 0), (x + 0.65, y, 22)], (x, y + 0.8),
          'The reeve\'s notices. CURFEW AT DUSK. BAR YOUR DOORS. DO NOT ANSWER IF THE DEAD CALL YOUR NAME.')


notice_board()


def park_things():
    x0, y0, ww, dd = PARK
    cx, cy = x0 + ww / 2, y0 + dd / 2
    # Hedges round the park (low; baked into the ground), with four openings.
    hedge = []
    for k in np.arange(x0, x0 + ww, 0.25):
        if abs(k + 0.125 - cx) > 0.75:
            hedge.append((k, y0))
            hedge.append((k, y0 + dd))
    for k in np.arange(y0, y0 + dd, 0.25):
        if abs(k + 0.125 - cy) > 0.75:
            hedge.append((x0, k))
            hedge.append((x0 + ww, k))
    for (hx_, hy_) in hedge:
        w.box(hx_ - 0.13, hy_ - 0.13, 0.26, 0.26, 4, '#2e4a26', outline=False)
        w.block_rect(hx_ - 0.15, hy_ - 0.15, 0.3, 0.3, pad=0.02)

    def fountain():
        w.box(cx - 1.0, cy - 1.0, 2.0, 2.0, 5, '#8a857c')
        w.box(cx - 0.8, cy - 0.8, 1.6, 1.6, 1, '#2a3a2c', z=4, outline=False)
        w.box(cx - 0.18, cy - 0.18, 0.36, 0.36, 14, '#9a958a', z=4)
        w.box(cx - 0.4, cy - 0.4, 0.8, 0.8, 2, '#8a857c', z=18)
    w.block_rect(cx - 1.0, cy - 1.0, 2.0, 2.0)
    w.prop(cx + 1.0, cy + 1.0, fountain, 'fountain')
    w.hot('fountain', [(cx - 1, cy - 1, 0), (cx + 1, cy + 1, 0), (cx - 1, cy + 1, 20), (cx + 1, cy - 1, 20)], (cx + 0.2, cy + 1.6),
          'The fountain has been dry since the summer. Moss in the basin, and coins nobody has dared to take.')
    for i, (bx, by, along) in enumerate([(cx - 2.6, cy - 1.1, 'x'), (cx + 1.5, cy + 0.8, 'x'), (cx - 1.1, cy + 1.6, 'y'), (cx + 0.8, cy - 2.6, 'y')]):
        def bench(bx=bx, by=by, along=along):
            if along == 'x':
                w.box(bx, by, 1.1, 0.35, 4, '#5a4430')
                w.box(bx, by, 1.1, 0.08, 9, '#4a3424')
            else:
                w.box(bx, by, 0.35, 1.1, 4, '#5a4430')
                w.box(bx, by, 0.08, 1.1, 9, '#4a3424')
        ww_, dd_ = (1.1, 0.35) if along == 'x' else (0.35, 1.1)
        w.block_rect(bx, by, ww_, dd_)
        w.prop(bx + ww_, by + dd_, bench, f'bench_{i}')


def bridge_rail():
    pts = [p for p in BRIDGE_ROAD if (p[1] > 19.4 and p[1] < 22.9)]

    def draw():
        for side, col_ in ((1, '#6a4a30'),):
            prev = None
            for (x, y) in pts:
                k = BRIDGE_ROAD.index((x, y))
                ax, ay = BRIDGE_ROAD[max(0, k - 1)]
                bx, by = BRIDGE_ROAD[min(len(BRIDGE_ROAD) - 1, k + 1)]
                dx, dy = bx - ax, by - ay
                n = math.hypot(dx, dy) or 1
                px, py = -dy / n * 0.92 * side, dx / n * 0.92 * side
                p = w.P(x + px, y + py, 0)
                w.d.line([p, (p[0], p[1] - 8)], fill=hx('#3a2a1c'))
                if prev:
                    w.d.line([(prev[0], prev[1] - 8), (p[0], p[1] - 8)], fill=hx(col_), width=2)
                prev = p
    xs_ = [p[0] for p in pts]
    ys_ = [p[1] for p in pts]
    w.prop(max(xs_), max(ys_), draw, 'bridge_rail')
    # The far rail is behind everyone: drawn into the ground.
    prev = None
    for (x, y) in pts:
        k = BRIDGE_ROAD.index((x, y))
        ax, ay = BRIDGE_ROAD[max(0, k - 1)]
        bx, by = BRIDGE_ROAD[min(len(BRIDGE_ROAD) - 1, k + 1)]
        dx, dy = bx - ax, by - ay
        n = math.hypot(dx, dy) or 1
        px, py = dy / n * 0.92, -dx / n * 0.92
        p = w.P(x + px, y + py, 0)
        w.d.line([p, (p[0], p[1] - 8)], fill=hx('#3a2a1c'))
        if prev:
            w.d.line([(prev[0], prev[1] - 8), (p[0], p[1] - 8)], fill=hx('#6a4a30'), width=2)
        prev = p
    w.hot('bridge', [(25.0, 20.2, 0), (26.2, 22.4, 0), (25.0, 20.2, 10), (26.2, 22.4, 10)], (25.2, 19.3),
          'Fresh scratches on the rail, deep ones, as if something climbed out of the creek.')


def cart_and_barrels():
    x, y = 37.0, 15.0

    def barrels():
        for k, (bx, by) in enumerate([(42.9, 14.6), (43.4, 14.9), (42.9, 15.15)]):
            w.box(bx - 0.18, by - 0.18, 0.36, 0.36, 7, '#6a4a30')
            w.d.line([w.P(bx - 0.18, by + 0.18, 2), w.P(bx + 0.18, by + 0.18, 2)], fill=hx('#2a2420'))
            w.d.line([w.P(bx - 0.18, by + 0.18, 5), w.P(bx + 0.18, by + 0.18, 5)], fill=hx('#2a2420'))
    for (bx, by) in [(42.9, 14.6), (43.4, 14.9), (42.9, 15.15)]:
        w.block_rect(bx - 0.18, by - 0.18, 0.36, 0.36)
    w.prop(43.6, 15.35, barrels, 'inn_barrels')

    def crates():
        w.box(33.95, 14.45, 0.5, 0.5, 6, '#7a5a3a')
        w.box(34.0, 14.5, 0.4, 0.4, 5, '#7a5a3a', z=6)
        w.d.line([w.P(33.95, 14.95, 0), w.P(34.45, 14.95, 6)], fill=hx('#4a3424'))
    w.block_rect(33.95, 14.45, 0.5, 0.5)
    w.prop(34.45, 14.95, crates, 'merchant_crates')


park_things()
bridge_rail()
cart_and_barrels()

# Shadows of trees go on the ground before any prop is drawn.
for (x, y, rx, ry) in SHADOWS:
    pts = [w.P(x + math.cos(a) * rx, y + math.sin(a) * ry) for a in np.linspace(0, 6.28, 12)]
    w.d.polygon(pts, fill=(14, 20, 14))
grave_mounds()
# Open graves.
for (x, y, kind) in GRAVES:
    if kind == 'open':
        w.d.polygon([w.P(x - 0.32, y - 0.1), w.P(x + 0.32, y - 0.1), w.P(x + 0.32, y + 0.85), w.P(x - 0.32, y + 0.85)], fill=hx('#4a3a28'))
        w.d.polygon([w.P(x - 0.22, y), w.P(x + 0.22, y), w.P(x + 0.22, y + 0.7), w.P(x - 0.22, y + 0.7)], fill=hx('#0e0b09'))
        w.block_rect(x - 0.3, y - 0.1, 0.6, 0.95)
w.hot('open_graves', [(39.5, 26.2, 0), (40.1, 27.2, 0), (39.5, 26.2, 6), (40.1, 27.2, 6)], (39.8, 27.6),
      'Another grave dug out from below. The earth is thrown outwards, like Old Wenna\'s at the chapel.')

# Trees: the far forest is part of the ground; the rest are depth-sorted row props.
for key, trees in TREE_ROWS.items():
    if key == 'bg':
        for (sy, sx, kind, size, seed) in sorted(trees):
            tree_art(sx, sy, kind, size, seed)
TREE_ROWS.pop('bg', None)
front = TREE_ROWS.pop('front', [])
rows = {}
for key, trees in TREE_ROWS.items():
    rows.setdefault(key, []).extend(trees)
for i, (key, trees) in enumerate(sorted(rows.items(), key=lambda kv: max(t[0] for t in kv[1]))):
    def draw(trees=trees):
        for (sy, sx, kind, size, seed) in sorted(trees):
            tree_art(sx, sy, kind, size, seed)
    w.prop(0, 0, draw, f'trees_{i:02d}', depth=max(t[0] for t in trees))


def draw_front():
    for (sy, sx, kind, size, seed) in sorted(front):
        tree_art(sx, sy, kind, size, seed)


w.prop(0, 0, draw_front, 'wood_edge', fg=True, depth=9999)

# Lake hotspots.
w.hot_screen('black_mere', hull([w.P(LAKE_NW[0] + math.cos(a) * LAKE_NW[2], LAKE_NW[1] + math.sin(a) * LAKE_NW[3]) for a in np.linspace(0, 6.28, 16)]),
             (LAKE_NW[0] + 1.0, LAKE_NW[1] + LAKE_NW[3] + 0.9),
             'Blackmere. The reeds lean in towards the shore, though there is no wind.')
w.hot_screen('millers_pond', hull([w.P(LAKE_E[0] + math.cos(a) * LAKE_E[2], LAKE_E[1] + math.sin(a) * LAKE_E[3]) for a in np.linspace(0, 6.28, 16)]),
             (LAKE_E[0] - 1.5, LAKE_E[1] + LAKE_E[3] + 0.8),
             'Miller\'s Pond. The miller\'s boy swam here every summer. Tonight the water is too still.')

w.draw_props()

# ---------------------------------------------------------------- lights ----
w.light(w.P(30, 12), 140, 0.12, 'warm')        # the square
w.light(w.P(39, 9), 150, 0.12, 'warm')         # the block
w.light(w.P(43, 28), 160, 0.06, 'green')       # grave-light
w.finish(ambient=0.33)

# ---------------------------------------------------------------- exits ----
w.exit('road_east', 'E1', [(57.2, 14.6), (58.8, 14.6), (58.8, 17.1), (57.2, 17.1)], (56.0, 15.8), 'The road to Morlaine House')
w.exit('road_west', 'ashford_west_road', [(-0.8, 15.0), (0.75, 15.0), (0.75, 17.4), (-0.8, 17.4)], (1.8, 16.3), 'The west road',
       'The west road runs to Kettle Ford, and the ford is in flood. Not tonight.')
w.exit('road_north', 'ashford_north_road', [(57.2, 0.2), (58.8, 0.2), (58.8, 2.7), (57.2, 2.7)], (56.0, 1.5), 'The north road',
       'The north road climbs to the shepherds\' huts. Morlaine House comes first.')
w.exit('to_chapel_square', 'chapel_square', [(26.9, 33.25), (29.7, 33.25), (29.7, 34.6), (26.9, 34.6)], (29.8, 32.3), 'Chapel square')
DOORS = [
    ('to_town_hall', 'ashford_town_hall', 'L', HALL, 3.75, 'Ashford Town Hall'),
    ('to_cobb_house', 'ashford_cobb_house', 'L', HOUSE_A, 1.9, 'The Cobb house'),
    ('to_hollin_house', 'ashford_hollin_house', 'L', HOUSE_B, 2.0, 'The Hollin house'),
    ('to_merchant', 'ashford_merchant', 'L', MERCHANT, 1.9, "Tamsin's Goods"),
    ('to_inn', 'ashford_inn', 'L', INN, 2.1, 'The Lantern Inn'),
    ('to_hut', 'ashford_hut', 'R', HUT, 1.5, "Old Mag's hut"),
    ('to_chapel', 'ashford_chapel', 'R', CHAPEL, 2.4, 'Ashford Chapel'),
]
for (id_, to, face, r, u, label) in DOORS:
    x, y, ww, dd = r
    if face == 'L':
        q = [(x + u - 0.6, y + dd + 0.02), (x + u + 0.6, y + dd + 0.02), (x + u + 0.6, y + dd + 0.55), (x + u - 0.6, y + dd + 0.55)]
        spawn = (x + u, y + dd + 1.1)
    else:
        q = [(x + ww + 0.02, y + u - 0.6), (x + ww + 0.55, y + u - 0.6), (x + ww + 0.55, y + u + 0.6), (x + ww + 0.02, y + u + 0.6)]
        spawn = (x + ww + 1.1, y + u)
    w.exit(id_, to, q, spawn, label)

# ---------------------------------------------------------------- encounters ----
# First zone containing the hero wins. `null` = safe.
w.zone('graveyard', 'graveyard', [(YARD[0] + 0.1, YARD[1] + 0.1), (YARD[0] + YARD[2] - 0.1, YARD[1] + 0.1),
                                  (YARD[0] + YARD[2] - 0.1, YARD[1] + YARD[3] - 0.1), (YARD[0] + 0.1, YARD[1] + YARD[3] - 0.1)])
for i, line in enumerate([MAIN_ROAD, WEST_ROAD, BRIDGE_ROAD] + LANES + PATHS):
    half = 0.55 if line in PATHS else 1.15
    w.zone(f'road_{i}', None, w.ribbon(line[::3] + [line[-1]], half))
w.zone('town', None, [(20.6, 0.4), (46.0, 0.4), (46.0, 16.0), (20.6, 16.0)])
w.zone('park', None, [(PARK[0] - 0.3, PARK[1] - 0.3), (PARK[0] + PARK[2] + 0.3, PARK[1] - 0.3),
                      (PARK[0] + PARK[2] + 0.3, PARK[1] + PARK[3] + 0.3), (PARK[0] - 0.3, PARK[1] + PARK[3] + 0.3)])
for i, (cx, cy, rx, ry) in enumerate([LAKE_NW, LAKE_E]):
    w.zone(f'lake_{i}', 'water', [(cx + math.cos(a) * (rx + 1.6), cy + math.sin(a) * (ry + 1.4)) for a in np.linspace(0, 6.2832, 20)[:-1]])
w.zone('creek', 'water', w.ribbon(CREEK[::3] + [CREEK[-1]], 1.5))
w.zone('north_wood', 'forest', NW_WOOD)
w.zone('south_wood', 'forest', SW_WOOD)
w.zone('outskirts', 'outskirts', [(-1, -1), (NX + 1, -1), (NX + 1, NY + 1), (-1, NY + 1)])

walk = w.walkmask(area)
meta = dict(id='ashford_town', name='Ashford', subtitle='The town, at night',
            player=dict(hero='aldric', facing='S', start=[806, 440]))
scene = w.export(sys.argv[1], meta, walk)

# Checks: every spawn and interact point is walkable; report the prop count.
wm = np.array(Image.open(f'{sys.argv[1]}/walkmask.png').convert('L')) > 127
bad = []
for e in scene['exits']:
    x, y = e['spawnPoint']
    if not wm[y, x]:
        bad.append(('spawn', e['id']))
for h_ in scene['hotspots']:
    x, y = h_['interactPoint']
    if not wm[y, x]:
        bad.append(('interact', h_['id']))
print('props', len(scene['props']), 'bad', bad)

if '--preview' in sys.argv:
    out = sys.argv[sys.argv.index('--preview') + 1]
    im = Image.open(f'{sys.argv[1]}/bg.png').convert('RGB')
    im.save(out)
