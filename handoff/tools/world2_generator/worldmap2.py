"""THE ASHEN VOW: expanded world map (from the user's second painted reference, 1674x940).
Rendered at 3840x2160 (same detail per building as the first world map) in 2x2 overlapping world tiles,
composited per pixel by depth and hit ownership.

Usage:
  python worldmap2.py preview            low-res whole-world render (VS=4) for layout checks
  python worldmap2.py tile I J           render tile (I,J) -> out/wm2_tile_I_J.npz
  python worldmap2.py composite          merge tiles + sky, mist, overlays -> out/world_map2.png
"""
import math, random, json, sys, time, os
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
from matplotlib.path import Path as MPath
from vox import Scene, Mat, B4
import tex as T
from props import m
from town2 import roof, poly_dist
import town2, wmb, wmb2
from worldmap import rock_tex, snow_tex, calm_water, furrow_tex

WG = 4096; NZ = 384
CX0, CY0, CW, CH = 2176, 1328, 3840, 2160
K2 = 3840 / 1674
TILE, MARGIN = 2048, 256
OUT = '/home/claude/ashford/out'
SMOKE = []; DETAIL = {}


def R(u, v, z=24):
    sx, sy = u * K2, v * K2
    a = sx - 1920; b = sy + z + 944
    return (b + a / 2, b - a / 2)


def toscreen(x, y, z):
    return x - y + 1920, (x + y) / 2 - z - 944


def refc(X, Y, z=24):
    return (X - Y + 1920) / K2, ((X + Y) / 2 - z - 944) / K2


def murk_tex():
    def f(x, y, z, fc, sx, sy):
        n = T.fbm2(x, y, 26, 7)
        c = T.col('#3E4C4C')[None] * (.8 + .4 * n[:, None])
        scum = T.vn2(x, y, 9, 8) > .72
        rip = (np.sin(x * .3 + y * .1 + T.vn2(x, y, 26, 47) * 7) > .95)
        c = np.where(rip[:, None], c * 1.35 + .03, c)
        return np.where(scum[:, None], T.col('#4C5A40')[None] * (.8 + .3 * n[:, None]), c)
    return f


# ------------------------------------------------------------------ layout (reference-screen coordinates)
LAKE = [(905, 196), (935, 188), (990, 186), (1050, 180), (1100, 172), (1150, 182), (1185, 210), (1203, 252), (1196, 296), (1165, 330),
        (1100, 346), (1010, 352), (940, 346), (893, 326), (872, 292), (880, 250), (893, 222)]
RIVERS = [   # (ref polyline, water z, half-width world units, R z)
    ([(790, 40), (800, 80), (812, 112), (840, 140), (880, 162), (930, 178), (975, 186)], 12, 24, 12),                        # upper river into the lake
    ([(880, 330), (840, 352), (790, 368), (720, 382), (650, 384), (580, 380), (510, 392), (455, 412), (410, 445), (378, 490), (360, 545), (345, 600), (330, 640)], 12, 18, 12),  # west river, through the gorge
    ([(330, 640), (300, 680), (305, 720), (335, 765), (380, 815), (430, 855), (480, 890), (530, 935), (560, 990)], 12, 22, 12),  # below the Fallen Shrine falls
    ([(1720, 352), (1640, 360), (1560, 368), (1480, 384), (1410, 400), (1362, 410)], 58, 20, 58),                            # east upper river, on the plateau
    ([(1350, 420), (1300, 438), (1240, 452), (1185, 470), (1140, 495), (1110, 540), (1095, 590), (1110, 635), (1160, 670), (1230, 700)], 12, 20, 12),  # east lower river to the marsh
    ([(225, 470), (240, 520), (230, 560), (220, 580)], 70, 8, 70),                                                           # stream on the west plateau (feeds a fall)
]
FALLS = [   # (ref x, y of the top edge, top z, bottom z, width)
    (220, 584, 70, 12, 22), (292, 618, 70, 12, 26), (362, 648, 64, 12, 18), (1356, 414, 58, 12, 34), (1205, 432, 34, 12, 16), (1120, 528, 30, 12, 20),
]
MARSH = [(1075, 705), (1170, 690), (1290, 700), (1410, 690), (1560, 700), (1700, 712), (1700, 905), (1560, 905), (1450, 885), (1310, 895), (1180, 875), (1100, 845), (1058, 780)]
ROADS = {   # ref polylines with z hints
    'church': [(700, 255, 24), (655, 238, 24), (632, 222, 60)],
    'whisper': [(760, 222, 24), (820, 205, 24), (880, 196, 24), (912, 192, 24)],
    'shadowed': [(1050, 175, 30), (1040, 140, 30), (1050, 100, 40), (1075, 60, 50), (1100, 20, 60), (1110, -20, 60)],
    'ridge': [(1050, 175, 30), (1110, 152, 40), (1150, 125, 60), (1230, 135, 90), (1320, 160, 110), (1420, 185, 125), (1520, 205, 130), (1570, 212, 130)],
    'lakeside': [(720, 300, 24), (790, 322, 24), (858, 342, 14), (930, 362, 24), (1020, 372, 24), (1110, 368, 24), (1180, 345, 24), (1225, 300, 24), (1232, 250, 30), (1215, 200, 36), (1170, 170, 50), (1150, 125, 60)],
    'keep': [(660, 300, 24), (630, 345, 24), (585, 382, 14), (540, 412, 24), (505, 445, 40), (488, 470, 70)],
    'ironspine': [(700, 300, 24), (712, 350, 24), (722, 384, 14), (745, 430, 24), (790, 480, 24), (820, 520, 24), (850, 575, 24), (880, 610, 24)],
    'keep_south': [(500, 520, 60), (560, 545, 24), (630, 560, 24), (700, 560, 24), (760, 580, 24), (800, 610, 24), (850, 640, 24), (880, 610, 24)],
    'greenholt': [(850, 640, 24), (800, 660, 24), (740, 668, 24), (690, 680, 24), (640, 700, 24), (560, 705, 24), (480, 700, 24), (410, 695, 24)],
    'mill': [(800, 660, 24), (820, 700, 24), (830, 740, 24), (850, 800, 24), (850, 860, 24), (840, 960, 24)],
    'marsh': [(850, 760, 24), (930, 775, 24), (1000, 760, 24), (1060, 740, 24)],
    'ruins': [(880, 610, 24), (960, 560, 24), (1040, 560, 24), (1095, 575, 14), (1150, 585, 24), (1220, 575, 24), (1270, 560, 40)],
    'east': [(1180, 345, 24), (1260, 330, 30), (1320, 345, 50), (1340, 400, 58), (1360, 440, 70)],
}
BRIDGES = [('stone', (912, 192, 24), (1050, 175, 30)), ('wood', (858, 342, 14)), ('wood', (585, 382, 14)), ('wood', (722, 384, 14)), ('wood', (1095, 575, 14))]


def S_(f):  # smoothstep
    f = np.clip(f, 0, 1); return f * f * (3 - 2 * f)


def hfield(X, Y):
    """Height field and masks as pure functions of world position (identical in every tile)."""
    ug, vg = refc(X, Y)
    H = 24 + (T.fbm2(X, Y, 90, 1) - .5) * 9
    ridge = 1 - np.abs(2 * T.fbm2(X, Y, 55, 5, 4) - 1)
    ridge2 = 1 - np.abs(2 * T.fbm2(X, Y, 40, 15, 4) - 1)
    # mountains as clusters of sharp peaks: (screen u, screen v of the summit, height, footprint radius in ref px)
    crag = 1 - np.abs(2 * T.fbm2(X, Y, 26, 25, 4) - 1)
    def peaks(lst, sharp=1.15):
        out = np.zeros_like(ug)
        for (cu, cv, h, r) in lst:
            vfoot = cv + (h - 24) / K2
            d = np.hypot((ug - cu) / r, (vg - vfoot) / (r * .55))
            out = np.maximum(out, h * np.clip(1 - d, 0, 1) ** sharp * (.72 + .4 * crag))
        return out
    north = [(110, 120, 150, 90), (200, 105, 165, 90), (300, 70, 200, 90), (380, 45, 240, 85), (432, 28, 285, 90), (500, 42, 245, 80), (562, 14, 305, 95),
             (618, 44, 250, 80), (680, 60, 222, 80), (735, 62, 200, 70), (40, 140, 140, 80),
             (1300, 92, 200, 90), (1395, 62, 225, 95), (1350, 132, 170, 70), (1460, 118, 190, 85), (1540, 132, 170, 80), (1640, 110, 190, 90), (1500, 70, 200, 80)]
    frost = [(222, 228, 330, 105), (152, 270, 285, 90), (292, 262, 292, 95), (88, 308, 245, 85), (360, 298, 252, 85), (36, 350, 200, 75), (430, 330, 200, 75),
             (205, 322, 232, 80), (300, 340, 205, 75), (128, 378, 165, 70), (415, 378, 150, 65), (250, 382, 160, 70)]
    H = np.maximum(H, 24 + peaks(north))
    pf = peaks(frost, 1.05)
    H = np.maximum(H, 24 + pf)
    base = S_((vg - 24) / 50) * S_((170 - vg) / 70) * (ug < 790)
    H = np.maximum(H, 24 + 70 * base * (.5 + .6 * ridge))
    # Splitwood hills (wooded) and the far north-east crags
    sw = S_((150 - vg) / 90) * S_((ug - 790) / 40) * S_((1250 - ug) / 60)
    H = np.maximum(H, 24 + 60 * sw * (.4 + .6 * ridge))
    ne = S_((ug - 1230) / 90) * S_((330 - vg) / 120)
    H = np.maximum(H, 24 + ne * (40 + 70 * ridge2))
    cut = np.interp(ug, [-200, 100, 280, 560, 740, 790, 820, 1180, 1240, 1400, 1800], [110, 100, 92, 92, 80, 40, 8, 8, 70, 95, 100])
    beyond = vg < cut - 14 * T.vn2(X, Y, 40, 12)
    # Morlaine plateau (north-east crag)
    e = ((ug - 1585) / 80) ** 2 + ((vg - 262) / 46) ** 2 + .2 * T.vn2(X, Y, 20, 61)
    H = np.where(e < 1, np.maximum(np.minimum(H, 140), 130), np.where(e < 1.4, np.maximum(H, 130 - (e - 1) / .4 * 80), H))
    # Saint Jude's plateau
    e = ((ug - 545) / 128) ** 2 + ((vg - 192) / 58) ** 2 + .22 * T.vn2(X, Y, 30, 6)
    H = np.where(e < 1, np.maximum(np.minimum(H, 74), 72), np.where(e < 1.32, np.maximum(H, 72 - (e - 1) / .32 * 44 + 6 * T.vn2(X, Y, 6, 2)), H))
    # west plateau (above the shrine falls) and the Watcher's Keep hill
    wp = S_(1 - np.maximum(np.abs(ug - 290) / 165, np.abs(vg - 548) / 72) + .15 * (T.vn2(X, Y, 30, 22) - .5))
    H = np.maximum(H, 24 + 46 * wp * (wp > .02))
    kh = np.clip(1 - ((ug - 482) / 96) ** 2 - ((vg - 528) / 62) ** 2, 0, 1)
    H = np.maximum(H, np.where(kh > .55, 108 + 4 * T.vn2(X, Y, 8, 31), 24 + 150 * kh * (.7 + .5 * ridge2)))
    # Ironspine rocks
    H = np.maximum(H, 24 + peaks([(800, 522, 140, 48), (848, 505, 168, 55), (892, 532, 128, 44), (826, 548, 118, 50), (770, 548, 96, 40)], 1.0))
    # south outcrops
    for (cu, cv, ru, rv, a_) in ((820, 900, 70, 40, 80), (1120, 940, 90, 45, 90), (130, 650, 70, 50, 70)):
        o = np.clip(1 - ((ug - cu) / ru) ** 2 - ((vg - cv) / rv) ** 2, 0, 1)
        H = np.maximum(H, 24 + a_ * o ** .8 * (.4 + .8 * ridge))
    # east plateau of the Drowned Ruins, cliffs down to the marsh
    ep = S_(np.minimum((ug - 1262) / 40, np.minimum((vg - 382) / 30, (652 - vg) / 40)) + .25 * (T.vn2(X, Y, 25, 23) - .5))
    H = np.maximum(H, 24 + 46 * ep)
    # water
    pts = np.stack([np.ravel(ug), np.ravel(vg)], 1)
    lake = MPath(LAKE).contains_points(pts).reshape(ug.shape)
    dl = poly_dist(ug, vg, LAKE + LAKE[:1])
    lake = lake ^ ((dl < 3.5) & (T.vn2(X, Y, 16, 9) > .5))
    marsh = MPath(MARSH).contains_points(pts).reshape(ug.shape)
    dm = poly_dist(ug, vg, MARSH + MARSH[:1])
    marsh = marsh ^ ((dm < 8) & (T.vn2(X, Y, 20, 41) > .5))
    isle = marsh & (T.fbm2(X, Y, 30, 42, 3) > .69)
    water = lake.copy(); wl = np.where(lake, 12, 0).astype(np.float32)
    rdist = np.full(ug.shape, 1e9, np.float32)
    for (pl, wz, hw, rz) in RIVERS:
        P = [R(u, v, rz) for u, v in pl]
        d = poly_dist(X, Y, P)
        rv = d < hw + 5 * T.vn2(X, Y, 14, int(wz) + len(pl))
        water |= rv; wl = np.where(rv, np.maximum(wl, wz), wl); rdist = np.minimum(rdist, d - hw)
    mw = marsh & ~isle
    H = np.where(water, wl, H)
    H = np.where(mw, 12, H)
    H = np.where(marsh & isle, 16 + 4 * T.vn2(X, Y, 6, 43), H)
    H = np.where(marsh & ~water, np.minimum(H, 22), H)
    # gorge walls: keep river banks steep inside plateaus, gentle elsewhere
    near = (rdist > 0) & (rdist < 26) & (H > 30)
    H = np.where(near & (H < 50), 12 + (H - 12) * S_(rdist / 26), H)
    shore = ((dl < 9) & ~lake) | ((rdist > 0) & (rdist < 7)) | ((dm < 6) & ~marsh)
    H = np.where(shore & (H < 40) & ~water, np.minimum(H, 20), H)
    snow = (H > 175 + 35 * T.vn2(X, Y, 25, 3)) | ((pf > 70) & (H > 100) & (T.vn2(X, Y, 9, 33) > .28)) | ((H > 140) & (vg < 200) & (T.vn2(X, Y, 7, 34) > .55))
    return dict(H=H.astype(np.float32), water=water, wl=wl, marsh=mw, marshland=marsh & ~mw, lake=lake, shore=shore & ~water, beyond=beyond, snow=snow, ug=ug, vg=vg)


def ground_z(x, y):
    f = hfield(np.array([[float(x)]]), np.array([[float(y)]]))
    return float(f['H'][0, 0]), bool(f['water'][0, 0] or f['marsh'][0, 0])


# ------------------------------------------------------------------ build one tile (or the whole world at low resolution)
def build(ox, oy, n, v=1):
    S = Scene(n, n, NZ, vs=v, ox=ox, oy=oy)
    town2.mats(S); wmb.mats(S); rnd = random.Random(7); D2 = max(1, int(round(2 / v)))
    S.mat('rock', rock_tex('#6A665E')); S.mat('rock_dark', rock_tex('#4C4844')); S.mat('snow', snow_tex())
    S.mat('gravel', T.dirt('#6A625A', .12, pebbles=.08)); S.mat('statue', T.ashlar('#8A8680', '#4A4844', bh=20)); S.mat('glass_green', T.window_lit('#70C060', '#1A2014', 1.0))
    S.mat('torchflame', T.glow('#FFB040', 1.8), block=False, outline=False); S.mat('mud', T.dirt('#3A3428', .2, pebbles=.02)); S.mat('rock_high', rock_tex('#86827A'))
    S.mat('mstone_moss', T.ashlar('#5E6658', '#2C302A', bh=3, var=.16))
    S.byname.pop('grass', None); S.byname.pop('water', None)
    for nm, tx_ in (('grass', T.grass('#3A5232', .3, dry='#5A5A34', flowers=.0)), ('water', calm_water()), ('murk', murk_tex()),
                    ('leaf', T.leaves('#2A4424', '#46683A', '#14220F')), ('leaf2', T.leaves('#243C28', '#3E5E42', '#101C12')),
                    ('pine', T.leaves('#1C3424', '#30523A', '#0C1A10')), ('leaf_aut', T.leaves('#6A4A22', '#9A7034', '#3A2410')),
                    ('grass_marsh', T.grass('#3A4432', .3, dry='#4A4A34', flowers=.0))):
        i_ = len(S.mats); S.mats.append(Mat(i_, nm, tx_)); S.byname[nm] = i_
    nx = S.nx
    Xw, Yw = np.meshgrid((np.arange(nx) + .5) * v + ox, (np.arange(nx) + .5) * v + oy, indexing='ij')
    F_ = hfield(Xw, Yw)
    H, water, beyond = F_['H'], F_['water'], F_['beyond']
    marsh = F_['marsh']; wl = F_['wl']
    zv = np.clip((H / v).astype(int), 1, S.nz - 1)
    slope = np.hypot(*np.gradient(H, v))
    rk = m(S, 'rock')
    for k_ in range(int(zv.max())): S.g[:, :, k_][zv > k_] = rk
    top = np.full((nx, nx), m(S, 'grass'), np.uint8)
    top[(slope > .9) | (H > 140 + 30 * T.vn2(Xw, Yw, 30, 2))] = m(S, 'rock')
    top[(H > 150) & (slope > .9)] = m(S, 'rock_high')
    top[slope > 1.6] = m(S, 'rock_dark')
    snow = F_['snow'] & (slope < 2.8)
    top[snow] = m(S, 'snow')
    top[F_['shore'] & (H < 30)] = m(S, 'gravel')
    top[F_['marshland']] = m(S, 'grass_marsh')
    top[F_['marshland'] & (T.vn2(Xw, Yw, 7, 44) > .6)] = m(S, 'mud')
    ii, jj = np.indices((nx, nx))
    S.g[ii, jj, zv - 1] = top
    for d_ in range(2, 2 + D2): S.g[ii[snow], jj[snow], np.clip(zv[snow] - d_, 0, None)] = m(S, 'snow')
    wzv = (wl / v).astype(int)
    S.g[water, :] = 0
    for lvl in np.unique(wzv[water]):
        sel = water & (wzv == lvl)
        S.g[sel, :lvl] = rk; S.g[sel, max(0, lvl - D2):lvl] = m(S, 'water')
    S.g[marsh, :] = 0; S.g[marsh, :int(12 / v)] = m(S, 'murk')
    S.g[beyond, :] = 0
    def ground(x, y):
        i_, j_ = int((x - ox) // v), int((y - oy) // v)
        if not (0 <= i_ < nx and 0 <= j_ < nx): return None
        return int(zv[i_, j_] * v)
    def intile(x, y, pad=0):
        return ox - pad <= x < ox + nx * v + pad and oy - pad <= y < oy + nx * v + pad
    # ------------------------------------------------------------------ roads
    rdmask = np.zeros((nx, nx), bool)
    RD = {k: [R(u, vv, z) for (u, vv, z) in p] for k, p in ROADS.items()}
    for k, p in RD.items():
        rdmask |= poly_dist(Xw, Yw, p) < (11 if k not in ('church', 'marsh', 'east') else 8) + 3 * T.vn2(Xw, Yw, 10, 11)
    rdmask &= ~water & ~marsh
    S.g[ii[rdmask], jj[rdmask], zv[rdmask] - 1] = m(S, 'road')
    # ------------------------------------------------------------------ Ashford (the town map in miniature)
    F = 6.0
    AC = R(688, 262, 24)
    def A(xm, ym): return (AC[0] + (xm - 67) * F, AC[1] + (ym - 18) * F)
    def town_poly(orig_pts):
        out = []
        for p in orig_pts:
            wx, wy = town2.O(*p); out.append(A(wx / 32 - town2.OXm, wy / 32 - town2.OYm))
        return out
    tb = (A(28, -18), A(104, 52))
    town_area = (Xw > tb[0][0]) & (Xw < tb[1][0]) & (Yw > tb[0][1]) & (Yw < tb[1][1])
    rd_town = {
        'R_tl': [(150, 122), (233, 160), (300, 190), (400, 240), (480, 276), (500, 283)],
        'R_hall': [(500, 283), (560, 312), (615, 342), (650, 372), (655, 392)],
        'R_low': [(650, 395), (760, 430), (860, 470), (960, 512), (1035, 550), (1120, 590), (1200, 628), (1300, 678), (1420, 735)],
        'R_br': [(650, 395), (630, 415), (612, 432), (598, 452), (592, 480), (600, 512), (625, 535), (660, 548), (700, 556)],
        'R_up': [(500, 283), (560, 282), (620, 280), (660, 277), (700, 266), (760, 250), (815, 247), (880, 262), (930, 285), (1000, 302), (1100, 345), (1200, 393), (1300, 445), (1400, 493), (1560, 575)]}
    T_riv = town_poly([(110, 168), (185, 200), (293, 247), (360, 293), (427, 327), (493, 360), (560, 397), (603, 420), (643, 453), (700, 490), (760, 520), (830, 540), (880, 565), (980, 615), (1080, 655), (1160, 690), (1230, 720), (1330, 765)])
    trv = (poly_dist(Xw, Yw, T_riv) < 10 + 3 * T.vn2(Xw, Yw, 14, 5)) & town_area
    S.g[trv, :] = 0; S.g[trv, :int(10 / v)] = rk; S.g[trv, int(10 / v) - 1:int(12 / v)] = m(S, 'water')
    tr = np.zeros((nx, nx), bool)
    for k, p in rd_town.items(): tr |= poly_dist(Xw, Yw, town_poly(p)) < 9
    tr &= ~water & ~trv & town_area
    S.g[ii[tr], jj[tr], zv[tr] - 1] = m(S, 'road')
    xm = (Xw - AC[0]) / F + 67; ym = (Yw - AC[1]) / F + 18
    yf = 17.9 - (xm - 38.7) * .127
    sq = ((((xm > 34) & (xm < 51.5) & (ym > 11) & (ym < yf)) | ((xm > 50.5) & (xm < 92) & (ym < yf) & (ym > -12.5))) & ~((xm > 34) & (xm < 51) & (ym < 11.5) & (ym > -3)) & ~((xm > 84) & (ym > yf - 2.5)))
    sq &= ~trv
    S.mat('flag_w', T.flagstone('#8C8880', '#3A3834', s=8, var=.12, worn=.1))
    S.g[ii[sq], jj[sq], zv[sq] - 1] = m(S, 'flag_w')
    G0 = 24
    def bx(x0m, y0m, x1m, y1m):
        a = A(x0m, y0m); b = A(x1m, y1m); return a[0], a[1], b[0], b[1]
    if intile(*AC, 400):
        wmb.town_hall(S, bx(35.5, -1.8, 50.5, 11.8), G0, SMOKE)
        for k_, (bb, c_, lo, up_, ridge_) in enumerate(((bx(64.6, 1.6, 74.9, 9.7), '#6A3226', 'mstone', 'mtudor2', 'x'), (bx(55.7, -11, 64.5, -4.5), '#6E3428', 'mstone', 'mtudor1', 'x'),
                                                        (bx(66.5, -11, 75.5, -3), '#2E3446', 'mplaster', 'mtudor2', 'y'))):
            wmb.house(S, (bb[0], bb[1], bb[2] - 2, bb[3] - 2), G0, ridge_, c_, lo, up_, f'w_h{k_}', SMOKE, sign=(k_ == 0))
        wmb.market(S, bx(56, 2.2, 64.4, 9.2), G0, SMOKE)
        wmb.hut(S, bx(50.3, 18.6, 57.2, 24), G0, SMOKE)
        wmb.chapel_small(S, bx(37.5, 36.3, 48.7, 46.3), G0)
        crnd = random.Random(21)
        for k_, (x0m, y0m) in enumerate(((22, 2), (24, 24), (98, 10), (100, 28), (84, 40), (26, 44), (30, -12))):
            cottage_b = bx(x0m, y0m, x0m + 8 + (k_ % 2) * 2, y0m + 6 + (k_ % 3))
            wmb2.cottage(S, cottage_b, G0, SMOKE, crnd, k_)
        gb = bx(63.7, 27, 88.5, 48)
        S.box(gb[0], gb[1], G0 - 2, gb[2], gb[3], G0, m(S, 'grass_dark'))
        for x in np.arange(gb[0], gb[2], 4):
            for yy in (gb[1], gb[3] - 2): S.box(x, yy, G0, x + 2, yy + 2, G0 + 6, m(S, 'iron'))
        for y in np.arange(gb[1], gb[3], 4):
            for xx in (gb[0], gb[2] - 2): S.box(xx, y, G0, xx + 2, y + 2, G0 + 6, m(S, 'iron'))
        wmb.graveyard_dressing(S, gb, None, G0, [], random.Random(11))
        for p in ((656, 370), (807, 402), (1030, 515), (1182, 460), (1265, 430), (704, 535), (579, 515), (950, 470)):
            q = town_poly([p])[0]; S.box(q[0] - 1, q[1] - 1, G0, q[0] + 1, q[1] + 1, G0 + 12, m(S, 'iron')); S.box(q[0] - 2, q[1] - 2, G0 + 12, q[0] + 2, q[1] + 2, G0 + 16, m(S, 'lamp_glass'))
            S.light(q[0], q[1], G0 + 14, '#FFB060', 1.7, 100, 2)
        for p in town_poly([(612, 432), (598, 452)]):
            S.box(p[0] - 10, p[1] - 10, 12, p[0] + 10, p[1] + 10, 26, m(S, 'pine_plank'))
    # ------------------------------------------------------------------ Saint Jude's on its plateau
    cc = R(540, 170, 72); PZ = 72
    if intile(*cc, 300):
        tw = wmb.saint_jude(S, cc, PZ, rnd)
        S.light(tw[2] + 14, (tw[1] + tw[3]) / 2, PZ + 16, '#FFB060', 1.5, 110, 3)
        gw = (cc[0] - 130, cc[1] - 90, cc[0] + 140, cc[1] + 120)
        wall = m(S, 'ashlar')
        for (a0, b0, a1, b1) in ((gw[0], gw[1], gw[2], gw[1] + 4), (gw[0], gw[3] - 4, gw[2], gw[3]), (gw[0], gw[1], gw[0] + 4, gw[3]), (gw[2] - 4, gw[1], gw[2], gw[3])):
            S.box(a0, b0, PZ, a1, b1, PZ + 10, wall); S.box(a0 - 1, b0 - 1, PZ + 10, a1 + 1, b1 + 1, PZ + 12, m(S, 'ashlar_dark'))
        for x in np.arange(gw[0], gw[2], 30): S.box(x - 2, gw[3] - 5, PZ, x + 3, gw[3] + 1, PZ + 15, m(S, 'ashlar_dark'))
        gate = (gw[2] - 4, cc[1] + 70)
        S.box(gate[0] - 2, gate[1] - 14, PZ, gate[0] + 6, gate[1] + 14, PZ + 12, 0)
        for dy in (-16, 12): S.box(gate[0] - 2, gate[1] + dy, PZ, gate[0] + 6, gate[1] + dy + 6, PZ + 22, m(S, 'ashlar_dark'))
        for x in np.arange(gate[1] - 10, gate[1] + 10, 3): S.box(gate[0] + 1, x, PZ, gate[0] + 2, x + 1, PZ + 16, m(S, 'iron'))
        for i in range(12):
            S.box(gate[0] + 4 + i * 4, gate[1] - 10, 20, gate[0] + 8 + i * 4, gate[1] + 10, PZ - i * 4, m(S, 'ashlar'))
        wmb.graveyard_dressing(S, gw, cc, PZ, [(cc[0] - 56, cc[1] - 26, tw[2] + 6, cc[1] + 32)], rnd)
        DETAIL['saint_jude_gate'] = (gate[0] + 50, gate[1], 24)
    # ------------------------------------------------------------------ bridges
    for br in BRIDGES:
        if br[0] == 'stone':
            p0, p1 = R(*br[1]), R(*br[2])
            if not (intile(*p0, 300) or intile(*p1, 300)): continue
            L = math.dist(p0, p1); ux, uy = (p1[0] - p0[0]) / L, (p1[1] - p0[1]) / L; qx, qy = -uy, ux
            BZ = 40; NA = 5
            def on_bridge(X, Y, wdt, p0=p0, ux=ux, uy=uy, qx=qx, qy=qy, L=L):
                t = (X - p0[0]) * ux + (Y - p0[1]) * uy; s = (X - p0[0]) * qx + (Y - p0[1]) * qy
                return t, s, (t > -10) & (t < L + 10) & (np.abs(s) < wdt)
            bbx = (min(p0[0], p1[0]) - 30, min(p0[1], p1[1]) - 30, 0, max(p0[0], p1[0]) + 30, max(p0[1], p1[1]) + 30, BZ + 14)
            def deck(X, Y, Z, on_bridge=on_bridge, L=L):
                t, s, ok = on_bridge(X, Y, 13)
                arch = np.zeros_like(X, bool)
                for k in range(NA):
                    c = L * (k + .5) / NA; arch |= ((t - c) / (L / (NA * 2.4))) ** 2 + ((Z - 8) / 24) ** 2 < 1
                return ok & (Z < BZ) & ~arch
            S.fill_fn(bbx, deck, m(S, 'ashlar'))
            # ramps down to the banks at both ends (walkable approach)
            RL = 30
            def ramp_top(t, L=L):
                return np.where(t < 0, BZ - (-t) * .62, np.where(t > L, BZ - (t - L) * .62, BZ))
            rbx = (min(p0[0], p1[0]) - 60, min(p0[1], p1[1]) - 60, 10, max(p0[0], p1[0]) + 60, max(p0[1], p1[1]) + 60, BZ)
            def ramp(X, Y, Z, p0=p0, ux=ux, uy=uy, qx=qx, qy=qy, L=L):
                t = (X - p0[0]) * ux + (Y - p0[1]) * uy; s_ = (X - p0[0]) * qx + (Y - p0[1]) * qy
                return (((t > -RL) & (t < -8)) | ((t > L + 8) & (t < L + RL))) & (np.abs(s_) < 11) & (Z < ramp_top(t))
            S.fill_fn(rbx, ramp, m(S, 'ashlar'))
            def ramp_road(X, Y, Z, p0=p0, ux=ux, uy=uy, qx=qx, qy=qy, L=L):
                t = (X - p0[0]) * ux + (Y - p0[1]) * uy; s_ = (X - p0[0]) * qx + (Y - p0[1]) * qy
                tp = ramp_top(t)
                return (((t > -RL) & (t < -8)) | ((t > L + 8) & (t < L + RL))) & (np.abs(s_) < 8) & (Z < tp) & (Z >= tp - 2)
            S.fill_fn(rbx, ramp_road, m(S, 'road'))
            S.fill_fn(bbx, lambda X, Y, Z, on_bridge=on_bridge: on_bridge(X, Y, 13)[2] & (np.abs(on_bridge(X, Y, 13)[1]) > 10) & (Z >= BZ) & (Z < BZ + 8), m(S, 'ashlar_dark'))
            S.fill_fn(bbx, lambda X, Y, Z, on_bridge=on_bridge: on_bridge(X, Y, 10)[2] & (Z >= BZ - 2) & (Z < BZ), m(S, 'road'))
            for t in (0, L / 2, L):
                for sgn in (-1, 1):
                    x, y = p0[0] + ux * t + qx * 12 * sgn, p0[1] + uy * t + qy * 12 * sgn
                    S.box(x - 2, y - 2, BZ, x + 2, y + 2, BZ + 16, m(S, 'ashlar_dark')); S.light(x, y, BZ + 18, '#FFB060', 1.6, 100, 2)
                    S.box(x - 1.5, y - 1.5, BZ + 16, x + 1.5, y + 1.5, BZ + 20, m(S, 'lamp_glass'))
            DETAIL['stonebridge'] = ((p0[0] + p1[0]) / 2, (p0[1] + p1[1]) / 2, BZ)
        else:
            q = R(*br[1])
            if not intile(*q, 160): continue
            # orient the deck along the road that crosses here and make it span the river
            road_ = next(p for p in ROADS.values() if any(abs(pt[0] - br[1][0]) < .5 and abs(pt[1] - br[1][1]) < .5 for pt in p))
            k_ = [i for i, pt in enumerate(road_) if abs(pt[0] - br[1][0]) < .5 and abs(pt[1] - br[1][1]) < .5][0]
            pa, pb = R(*road_[max(0, k_ - 1)]), R(*road_[min(len(road_) - 1, k_ + 1)])
            L_ = math.dist(pa, pb); ux, uy = (pb[0] - pa[0]) / L_, (pb[1] - pa[1]) / L_; qx, qy = -uy, ux
            HL, HW = 44, 9
            def wdeck(X, Y, Z, q=q, ux=ux, uy=uy, qx=qx, qy=qy):
                t = (X - q[0]) * ux + (Y - q[1]) * uy; s_ = (X - q[0]) * qx + (Y - q[1]) * qy
                return (np.abs(t) < HL) & (np.abs(s_) < HW) & (Z >= 17) & (Z < 21)
            def wrail(X, Y, Z, q=q, ux=ux, uy=uy, qx=qx, qy=qy):
                t = (X - q[0]) * ux + (Y - q[1]) * uy; s_ = (X - q[0]) * qx + (Y - q[1]) * qy
                return (np.abs(t) < HL - 10) & (np.abs(s_) > HW - 1.5) & (np.abs(s_) < HW + .5) & (((Z >= 21) & (Z < 27) & ((np.abs(t) % 10) < 1.5)) | ((Z >= 25) & (Z < 27)))
            def wpost(X, Y, Z, q=q, ux=ux, uy=uy, qx=qx, qy=qy):
                t = (X - q[0]) * ux + (Y - q[1]) * uy; s_ = (X - q[0]) * qx + (Y - q[1]) * qy
                return (np.abs(np.abs(t) - 16) < 1.5) & (np.abs(np.abs(s_) - 6) < 1.5) & (Z >= 2) & (Z < 17)
            bb_ = (q[0] - 60, q[1] - 60, 0, q[0] + 60, q[1] + 60, 28)
            S.fill_fn(bb_, wdeck, m(S, 'pine_plank')); S.fill_fn(bb_, wrail, m(S, 'darkwood')); S.fill_fn(bb_, wpost, m(S, 'darkwood'))
    # ------------------------------------------------------------------ Morlaine House on the north-east crag
    mh = R(1585, 232, 130)
    if intile(*mh, 300):
        mz = ground(*mh) or 130
        wmb.morlaine(S, mh, mz, rnd)
        DETAIL['morlaine'] = (mh[0], mh[1], mz + 60)
    # ------------------------------------------------------------------ The Watcher's Keep
    kp = R(470, 438, 108)
    if intile(*kp, 300):
        kz = 108
        S.box(kp[0] - 66, kp[1] - 58, kz - 30, kp[0] + 66, kp[1] + 54, kz, rk)
        wmb2.watchers_keep(S, kp, kz, SMOKE)
        for i in range(16):        # switchback stair down the cliff toward the road
            S.box(kp[0] - 12 + i * 2, kp[1] + 56 + i * 4, kz - (i + 1) * 5, kp[0] + 4 + i * 2, kp[1] + 62 + i * 4, kz - i * 5, m(S, 'ashlar'))
        DETAIL['keep'] = (kp[0], kp[1] + 60, kz)
    # ------------------------------------------------------------------ The Drowned Ruins
    dr = R(1400, 498, 70)
    if intile(*dr, 300):
        dz = ground(*dr) or 70
        wmb2.drowned_ruins(S, dr, dz, random.Random(33))
        DETAIL['ruins'] = (dr[0], dr[1], dz)
    # ------------------------------------------------------------------ The Fallen Shrine (by the pool below the falls) + a ruin up the slope
    fs = R(345, 690, 24)
    if intile(*fs, 300):
        fz = ground(*fs) or 24
        wmb2.fallen_shrine(S, fs, fz, random.Random(44))
        DETAIL['shrine'] = (fs[0], fs[1], fz)
    for (u, vv, w_, h_, ax_, br_) in ((512, 608, 18, 48, 'x', .3), (540, 612, 12, 30, 'y', .5)):
        p = R(u, vv, 24)
        if intile(*p, 100):
            gz_ = ground(*p) or 24; wmb2.ruined_arch(S, p[0], p[1], gz_, w_, h_, ax_, S.byname['mstone_l'], int(u), broken=br_)
    # ------------------------------------------------------------------ Greenholt: village, windmill, fields
    fieldmask = np.zeros((nx, nx), bool)
    S.mat('furrow', furrow_tex()); S.mat('furrow2', furrow_tex('#3E3020', '#6A6430', 3, 'y')); S.mat('furrow3', furrow_tex('#33281C', '#2E4424', 5, 'x'))
    for k_, (u, vv, fw, fd, fm_) in enumerate(((745, 728, 90, 60, 'furrow'), (900, 722, 110, 56, 'furrow2'), (880, 780, 80, 50, 'furrow3'), (690, 770, 70, 44, 'furrow2'),
                                                (585, 268, 70, 46, 'furrow'), (612, 300, 56, 40, 'furrow3'), (770, 304, 60, 40, 'furrow'))):
        c_ = R(u, vv); x0_, y0_, x1_, y1_ = c_[0] - fw / 2, c_[1] - fd / 2, c_[0] + fw / 2, c_[1] + fd / 2
        msk = (Xw > x0_) & (Xw < x1_) & (Yw > y0_) & (Yw < y1_) & ~water & ~rdmask & ~tr & ~sq & ~town_area
        if not msk.any(): continue
        fieldmask |= msk
        S.g[ii[msk], jj[msk], zv[msk] - 1] = m(S, fm_)
        for (a0, b0, a1, b1) in ((x0_, y0_, x1_, y0_), (x0_, y1_, x1_, y1_), (x0_, y0_, x0_, y1_), (x1_, y0_, x1_, y1_)):
            n_ = int(max(abs(a1 - a0), abs(b1 - b0)) // 8) + 1
            for t_ in np.linspace(0, 1, n_):
                px_, py_ = a0 + (a1 - a0) * t_, b0 + (b1 - b0) * t_; g_ = ground(px_, py_)
                if g_ is not None: S.box(px_ - 1, py_ - 1, g_, px_ + 1, py_ + 1, g_ + 8, m(S, 'darkwood'))
        for t_ in range(5):
            hx_, hy_ = c_[0] + random.Random(k_ * 10 + t_).uniform(-fw / 3, fw / 3), c_[1] + random.Random(k_ * 10 + t_ + 5).uniform(-fd / 3, fd / 3)
            g_ = ground(hx_, hy_)
            if g_ is not None and k_ < 4: wmb2.haystack(S, hx_, hy_, g_)
    wmp = R(832, 742, 24)
    if intile(*wmp, 200): wmb2.windmill(S, wmp, ground(*wmp) or 24); DETAIL['mill'] = (wmp[0], wmp[1], 24)
    grnd = random.Random(55)
    for k_, (u, vv) in enumerate(((600, 650), (640, 640), (690, 645), (735, 652), (770, 700), (575, 720), (645, 720), (705, 690), (790, 655))):
        p = R(u, vv)
        w_, d_ = grnd.uniform(18, 26), grnd.uniform(14, 20)
        if intile(*p, 100):
            g_ = ground(*p)
            if g_ is not None: wmb2.cottage(S, (p[0] - w_ / 2, p[1] - d_ / 2, p[0] + w_ / 2, p[1] + d_ / 2), g_, SMOKE, grnd, k_)
        else:
            grnd.random(); grnd.random()
    DETAIL['greenholt'] = R(690, 680)
    # ------------------------------------------------------------------ the Sorrowing Marsh: wreck, ruined arches, dead trees, stumps
    wk = R(1475, 795, 12)
    if intile(*wk, 150): wmb2.wreck(S, wk[0], wk[1], 12, .6)
    for (u, vv, w_, h_, ax_, br_) in ((1440, 655, 22, 64, 'x', .0), (1478, 668, 18, 54, 'x', .4), (1578, 690, 20, 60, 'y', .2), (1620, 700, 16, 44, 'y', .5), (1505, 640, 14, 40, 'x', .3)):
        p = R(u, vv, 16)
        if intile(*p, 100): wmb2.ruined_arch(S, p[0], p[1], 14, w_, h_, ax_, S.byname['mstone_moss'], int(u), broken=br_)
    DETAIL['marsh'] = R(1300, 800, 12)
    # ------------------------------------------------------------------ torches along the roads, wayside shrines, camp, dock
    for (u, vv, z) in ((760, 222, 24), (860, 198, 24), (1060, 170, 30), (1155, 128, 60), (1300, 158, 100), (1480, 198, 125), (790, 322, 24), (930, 362, 24), (1110, 368, 24),
                       (1228, 275, 24), (630, 345, 24), (520, 430, 30), (745, 430, 24), (850, 575, 24), (630, 560, 24), (800, 660, 24), (560, 705, 24), (1040, 560, 24),
                       (1220, 575, 24), (1000, 760, 24), (850, 800, 24)):
        x, y = R(u, vv, z)
        if not intile(x, y, 10): continue
        zz = ground(x, y)
        if zz is None: continue
        S.box(x - 1, y - 1, zz, x + 1, y + 1, zz + 14, m(S, 'darkwood')); S.box(x - 1.5, y - 1.5, zz + 14, x + 1.5, y + 1.5, zz + 18, m(S, 'torchflame'))
        S.light(x, y, zz + 18, '#FF9A40', 2.1, 120, 2)
    for (u, vv, z) in ((760, 222, 24), (1050, 175, 30), (850, 640, 24), (880, 610, 24), (500, 520, 60)):
        x, y = R(u, vv, z); z0 = ground(x + 12, y) if intile(x, y, 20) else None
        if z0 is None: continue
        S.box(x + 10, y - 2, z0, x + 14, y + 2, z0 + 14, m(S, 'ashlar')); S.box(x + 11, y - .5, z0 + 14, x + 13, y + .5, z0 + 24, m(S, 'bone')); S.box(x + 11, y - 4, z0 + 19, x + 13, y + 4, z0 + 21, m(S, 'bone'))
        S.light(x + 12, y + 4, z0 + 10, '#FFC070', .9, 50, 2)
    cp = R(862, 228, 24)
    if intile(*cp, 60):
        cz_ = ground(*cp) or 36
        for (dx, dy, cl) in ((-16, -10, 'linen'), (12, -16, 'redcloth')):
            tx_, ty_ = cp[0] + dx, cp[1] + dy
            S.fill_fn((tx_ - 10, ty_ - 8, cz_, tx_ + 10, ty_ + 8, cz_ + 12), lambda X, Y, Z, tx_=tx_, ty_=ty_: np.abs(Y - ty_) < 8 - (Z - cz_) * .66, m(S, cl))
        S.cyl(cp[0], cp[1] + 6, cz_, cz_ + 2, 4, m(S, 'ash')); S.box(cp[0] - 1.5, cp[1] + 4.5, cz_ + 2, cp[0] + 1.5, cp[1] + 7.5, cz_ + 7, m(S, 'torchflame'))
        S.light(cp[0], cp[1] + 6, cz_ + 6, '#FF8A30', 2.2, 130, 3)
        DETAIL['camp'] = (cp[0], cp[1], cz_)
    dk0, dk1 = R(1000, 352, 14), R(1012, 318, 14)
    if intile(*dk0, 100):
        L_ = math.dist(dk0, dk1); ux_, uy_ = (dk1[0] - dk0[0]) / L_, (dk1[1] - dk0[1]) / L_
        for t_ in np.arange(0, L_, 3):
            S.box(dk0[0] + ux_ * t_ - 5, dk0[1] + uy_ * t_ - 5, 18, dk0[0] + ux_ * t_ + 5, dk0[1] + uy_ * t_ + 5, 20, m(S, 'pine_plank'))
            if int(t_) % 18 == 0: S.box(dk0[0] + ux_ * t_ - 6, dk0[1] + uy_ * t_ - 6, 10, dk0[0] + ux_ * t_ - 4, dk0[1] + uy_ * t_ - 4, 22, m(S, 'darkwood'))
        S.box(dk1[0] - 1, dk1[1] - 1, 20, dk1[0] + 1, dk1[1] + 1, 34, m(S, 'darkwood')); S.box(dk1[0] - 2, dk1[1] - 2, 34, dk1[0] + 2, dk1[1] + 2, 38, m(S, 'lamp_glass'))
        S.light(dk1[0], dk1[1], 36, '#FFB060', 1.6, 100, 2)
        for (bx_, by_, an) in ((dk1[0] - 16, dk1[1] + 4, 1.0), (dk1[0] + 18, dk1[1] - 6, .9)):
            S.fill_fn((bx_ - 18, by_ - 18, 12, bx_ + 18, by_ + 18, 18), lambda X, Y, Z, bx_=bx_, by_=by_, an=an: ((((X - bx_) * math.cos(an) + (Y - by_) * math.sin(an)) / 9) ** 2 + ((-(X - bx_) * math.sin(an) + (Y - by_) * math.cos(an)) / 3.5) ** 2 < 1) & ((Z < 14) | ((((X - bx_) * math.cos(an) + (Y - by_) * math.sin(an)) / 9) ** 2 + ((-(X - bx_) * math.sin(an) + (Y - by_) * math.cos(an)) / 3.5) ** 2 > .55)), m(S, 'oak'))
        DETAIL['dock'] = (dk1[0], dk1[1], 20)
    # ------------------------------------------------------------------ waterfalls
    falls = S.mat('falls', T.stripes('#9AB0C4', '#5A7890', 3, 'x'), outline=False)
    foam = S.mat('foam', T.solid('#C4D0DA', .1), outline=False)
    for (u, vv, zt_, zb_, w_) in FALLS:
        p = R(u, vv, zt_)
        if not intile(*p, 80): continue
        gt_ = ground(p[0] - 14, p[1] - 14)
        if gt_ is None or gt_ < zt_ - 16: continue          # only where there is a real cliff edge
        S.fill_fn((p[0] - w_, p[1] - w_, zb_, p[0] + w_ + 12, p[1] + w_ + 12, zt_ + 2),
                  lambda X, Y, Z, p=p, w_=w_: (np.abs((X - p[0]) - (Y - p[1])) < w_) & (np.abs((X - p[0]) + (Y - p[1]) - 8 - (zt_ - Z) * .12) < 4), falls)
        for k_ in range(12):
            S.ell(p[0] + random.Random(k_ + u).uniform(-w_, w_) + 10, p[1] + random.Random(k_ + vv).uniform(-w_, w_) + 10, zb_ + 1, 6, 6, 3, foam)
    # ------------------------------------------------------------------ forest (hash-placed, identical in every tile)
    def stamp_pine(h, r):
        hz, rr = int(h / v), max(2, int(r / v))
        Z, Y, X = np.mgrid[0:hz, -rr:rr + 1, -rr:rr + 1]
        rad = rr * (1 - Z / hz) * (.85 + .3 * ((Z % 3) == 0))
        sh = (X ** 2 + Y ** 2) <= rad ** 2
        sh[:2] = (X[:2] == 0) & (Y[:2] == 0)
        return np.transpose(sh, (2, 1, 0))
    def stamp_round(h, r, seed):
        rs = np.random.default_rng(seed)
        hz, rr = int(h / v), max(2, int(r / v))
        Z, Y, X = np.mgrid[0:hz, -rr:rr + 1, -rr:rr + 1]
        cz = hz * .62
        n = rs.random(Z.shape) * .35
        sh = (X ** 2 + Y ** 2) / rr ** 2 + ((Z - cz) / (hz * .42)) ** 2 <= 1 + n - .1
        trunk = (X == 0) & (Y == 0) & (Z < cz)
        return np.transpose(sh, (2, 1, 0)), np.transpose(trunk, (2, 1, 0))
    srnd = random.Random(1)
    pines = [stamp_pine(srnd.uniform(26, 42), srnd.uniform(7, 10)) for i in range(8)]
    rounds = [stamp_round(srnd.uniform(22, 32), srnd.uniform(8, 12), i) for i in range(8)]
    clearing = water | marsh | rdmask | tr | sq | trv | (slope > 1.2) | (H > 175) | fieldmask | F_['shore']
    clearing |= town_area & ~((xm < 18) | (xm > 108) | (ym < -20) | (ym > 54))
    for key, rad in (('ruins', 150), ('keep', 110), ('shrine', 70), ('mill', 50), ('camp', 40), ('morlaine', 170), ('saint_jude_gate', 40)):
        if key in DETAIL: clearing |= np.hypot(Xw - DETAIL[key][0], Yw - DETAIL[key][1]) < rad
    if intile(*cc, 300):
        clearing |= (Xw > cc[0] - 150) & (Xw < cc[0] + 160) & (Yw > cc[1] - 110) & (Yw < cc[1] + 140)
    for (u, vv, r_) in ((690, 690, 130), (640, 650, 60), (740, 650, 60)):
        p = R(u, vv); clearing |= np.hypot(Xw - p[0], Yw - p[1]) < r_
    clearing = ndi.binary_dilation(clearing, iterations=2 * D2)
    clearing |= beyond | ndi.binary_dilation(beyond, iterations=8 * D2)
    bark = m(S, 'bark')
    cnt = 0; spacing = 13
    gx0 = int((ox - 40) // spacing); gx1 = int((ox + nx * v + 40) // spacing) + 1
    gy0 = int((oy - 40) // spacing); gy1 = int((oy + nx * v + 40) // spacing) + 1
    for gi in range(gx0, gx1):
        for gj in range(gy0, gy1):
            h_ = (gi * 73856093) ^ (gj * 19349663) ^ 0x5bd1e995
            rr_ = random.Random(h_)
            x = gi * spacing + rr_.uniform(-5, 5); y = gj * spacing + rr_.uniform(-5, 5)
            i, j = int((x - ox) // v), int((y - oy) // v)
            if not (2 <= i < nx - 2 and 2 <= j < nx - 2) or clearing[i, j]: continue
            hh = H[i, j]
            if hh > 115 and rr_.random() < .5: continue
            ug_, vg_ = F_['ug'][i, j], F_['vg'][i, j]
            if 780 < ug_ < 1260 and vg_ < 150: dens = 1.0            # Splitwood: dense
            elif F_['marshland'][i, j]: dens = 0.
            else: dens = .85
            if rr_.random() > dens: continue
            sx_, sy_ = toscreen(x, y, hh)
            if not (-60 < sx_ < CW + 60 and -200 < sy_ < CH + 60): continue
            z0 = zv[i, j]
            if rr_.random() < .55 or hh > 70:
                st = pines[rr_.randrange(8)]; mm = m(S, 'pine'); tk = None
            else:
                st, tk = rounds[rr_.randrange(8)]; mm = m(S, 'leaf_aut' if rr_.random() < .1 else rr_.choice(('leaf', 'leaf2')))
            sx, sy, sz = st.shape; r0 = sx // 2
            a0, b0 = i - r0, j - r0
            if a0 < 0 or b0 < 0 or a0 + sx > nx or b0 + sy > nx or z0 + sz >= S.nz: continue
            sub = S.g[a0:a0 + sx, b0:b0 + sy, z0:z0 + sz]
            sub[st & (sub == 0)] = mm
            if tk is not None: sub[tk] = bark
            cnt += 1
    print('trees', cnt, flush=True)
    # dead trees in the marsh, around Morlaine and the ruins; boulders; reeds; lily pads
    drnd = random.Random(77)
    pts = []
    for k_ in range(170):
        u, vv = drnd.uniform(1070, 1650), drnd.uniform(700, 900); pts.append((u, vv, drnd.uniform(20, 42)))
    for k_ in range(18):
        a_ = drnd.uniform(0, 6.28); pts.append((1585 + math.cos(a_) * drnd.uniform(50, 110), 232 + math.sin(a_) * drnd.uniform(30, 60), drnd.uniform(26, 40)))
    for (u, vv, h_) in pts:
        x, y = R(u, vv, 16)
        if not intile(x, y): continue
        i_, j_ = int((x - ox) // v), int((y - oy) // v)
        if not (0 <= i_ < nx and 0 <= j_ < nx): continue
        if (water[i_, j_] and not marsh[i_, j_]) or rdmask[i_, j_]: continue
        wmb2.dead_tree(S, x, y, int(zv[i_, j_] * v), h_, int(u * 7 + vv))
    brnd = random.Random(88)
    for k_ in range(900):
        u, vv, rr_ = brnd.uniform(0, 1674), brnd.uniform(60, 940), brnd.uniform(3, 8); sq_ = brnd.uniform(.7, 1.1); mt_ = brnd.choice(('rock', 'rock_dark'))
        x, y = R(u, vv)
        if not intile(x, y): continue
        i_, j_ = int((x - ox) // v), int((y - oy) // v)
        if not (0 <= i_ < nx and 0 <= j_ < nx) or water[i_, j_] or rdmask[i_, j_] or tr[i_, j_] or sq[i_, j_] or beyond[i_, j_] or town_area[i_, j_] or fieldmask[i_, j_]: continue
        S.ell(x, y, zv[i_, j_] * v, rr_, rr_ * sq_, rr_ * .7, m(S, mt_))
    reed = S.mat('reed', T.leaves('#3A4626', '#5A6436', '#1C2414'), outline=False)
    edge = (ndi.binary_dilation(water | marsh, iterations=2 * D2) & ~(water | marsh) & ~rdmask & ~tr) | (F_['marshland'] & (T.vn2(Xw, Yw, 5, 45) > .55))
    ei, ej = np.where(edge)
    hsh = ((ei + ox // v) * 7 + (ej + oy // v) * 13) % 100
    pick = hsh < 35 // D2
    for i_, j_ in zip(ei[pick], ej[pick]):
        h_ = (2 + (int(i_ + ox // v) * 7 + int(j_ + oy // v) * 3) % 3) * D2; S.g[i_, j_, zv[i_, j_]:zv[i_, j_] + h_] = reed
    pad = S.mat('lily', T.leaves('#2E4A26', '#4A6A36', '#18281A'), outline=False)
    lw = F_['lake'] & ~ndi.binary_dilation(~F_['lake'], iterations=D2) & ndi.binary_dilation(~F_['lake'], iterations=5 * D2)
    wi, wj = np.where(lw)
    sel = (((wi + ox // v) * 31 + (wj + oy // v) * 17) % 997) < 4
    for i_, j_ in zip(wi[sel], wj[sel]):
        S.g[i_:i_ + D2, j_:j_ + D2, int(12 / v)] = pad
    # ------------------------------------------------------------------ light: stormy night (as on the first world map)
    S.sun((.25, .62, .74), '#8CA2D4', .85, soft=.06)
    S.ambient('#2E3548', 1., sky=.75, ao=.75)
    return S, F_, DETAIL


# ------------------------------------------------------------------ tiles
def tile_origin(I, J):
    return I * TILE - MARGIN, J * TILE - MARGIN


def run_tile(I, J):
    ox, oy = tile_origin(I, J); n = TILE + 2 * MARGIN
    t = time.time(); S, F_, D = build(ox, oy, n, 1); print('built', I, J, round(time.time() - t), 'lights', len(S.lights), flush=True)
    walk_extract(S, F_, I, J)
    S.keep_pos = True
    # local rows that show global rows 0..CH
    r0 = CY0 - (ox + oy) // 2; y0, y1 = max(0, r0), min((S.nx + S.ny) // 2 + S.nz, r0 + CH)
    t = time.time()
    tmp = f'{OUT}/wm2_tile_{I}_{J}.png'
    S.render(tmp, exposure=1.0, shafts=0, levels=8, band=160, crop=(y0, y1))
    print('render', I, J, round(time.time() - t), flush=True)
    img = np.array(Image.open(tmp))
    c0 = WG - CX0 + (ox - oy) - S.ny               # global col = local col + c0
    gy0 = y0 - r0
    names = [mm.name if mm else '' for mm in S.mats]
    core_x = (-1e9 if I == 0 else I * TILE, 1e9 if I == 1 else (I + 1) * TILE)
    core_y = (-1e9 if J == 0 else J * TILE, 1e9 if J == 1 else (J + 1) * TILE)
    pos = S.pos
    own = (S.matbuf > 0) & (pos[..., 0] >= core_x[0]) & (pos[..., 0] < core_x[1]) & (pos[..., 1] >= core_y[0]) & (pos[..., 1] < core_y[1])
    lc0, lc1 = max(0, -c0), min(img.shape[1], CW - c0)
    np.savez_compressed(f'{OUT}/wm2_tile_{I}_{J}.npz', rgb=img[:, lc0:lc1, :3], own=own[:, lc0:lc1], depth=S.depth[:, lc0:lc1].astype(np.float32),
                        mat=S.matbuf[:, lc0:lc1], names=np.array(names), gx0=lc0 + c0, gy0=gy0,
                        lights=np.array(S.lights, np.float32).reshape(-1, 8), smoke=np.array(SMOKE, np.float32).reshape(-1, 3),
                        detail=json.dumps({k: list(map(float, v_)) for k, v_ in D.items()}))
    os.remove(tmp)


MOON = (1660, 66, 34)


def composite():
    rgb = np.zeros((CH, CW, 3), np.uint8); depth = np.full((CH, CW), -1e9, np.float32); mat = np.zeros((CH, CW), np.uint8)   # 1 water, 2 murk
    lights, smoke, detail = [], [], {}
    for I in (0, 1):
        for J in (0, 1):
            d = np.load(f'{OUT}/wm2_tile_{I}_{J}.npz')
            gx0, gy0 = int(d['gx0']), int(d['gy0']); h, w = d['own'].shape
            ys, xs = slice(gy0, gy0 + h), slice(gx0, gx0 + w)
            own = d['own']; dp = d['depth']
            better = own & (dp > depth[ys, xs])
            rgb[ys, xs][better] = d['rgb'][better]; depth[ys, xs][better] = dp[better]
            names = list(d['names']); code = np.zeros(256, np.uint8)
            for nm_, c_ in (('water', 1), ('murk', 2)):
                if nm_ in names: code[names.index(nm_)] = c_
            mat[ys, xs][better] = code[d['mat'][better]]
            lights += [tuple(l) for l in d['lights']]; smoke += [tuple(s) for s in d['smoke']]; detail.update(json.loads(str(d['detail'])))
    lights = list(dict.fromkeys(lights)); smoke = list(dict.fromkeys(smoke))
    alpha = (depth > -1e8).astype(np.uint8) * 255
    np.savez_compressed(f'{OUT}/wm2_merged.npz', rgb=rgb, depth=depth, alpha=alpha, water=mat > 0)
    return rgb, depth, alpha, mat, lights, smoke, detail


def post(rgb, depth, alpha, mat, lights, smoke, detail):
    a = np.dstack([rgb.astype(np.float32), alpha.astype(np.float32)])
    H_, W_ = CH, CW
    ys, xs = np.mgrid[0:H_, 0:W_]
    bay = B4[ys % 4, xs % 4]
    xf, yf = xs.astype(np.float32), ys.astype(np.float32)
    t = ys / 700
    sky = np.array([12, 14, 22]) * (1 - np.clip(t, 0, 1)[..., None]) + np.array([40, 44, 58]) * np.clip(t, 0, 1)[..., None]
    mx, my, mr = MOON
    dm = np.hypot(xs - mx, ys - my)
    glow = np.clip(1 - dm / 420, 0, 1) ** 2
    sky += np.array([70, 80, 104]) * (np.floor(glow * 6 + bay) / 6)[..., None] * .6
    cl = T.fbm2(xf, yf * 2.4, 260, 21, 4)
    cq = np.floor(np.clip((cl - .42) * 2.2, 0, 1) * 4 + bay) / 4
    rim = np.clip(1 - dm / 560, 0, 1)
    sky = sky * (1 - cq[..., None] * .45) + (np.array([30, 32, 42]) + np.array([90, 100, 120]) * rim[..., None]) * cq[..., None] * .45
    moon = dm < mr
    craters = T.vn2(xf, yf, 8, 31) > .62
    sky[moon] = np.where(craters[moon][:, None], [176, 184, 196], [214, 220, 228])
    over = moon & (cq > .5); sky[over] = sky[over] * .55 + np.array([60, 64, 80]) * .45
    empty = a[..., 3] == 0
    a[empty, :3] = sky[empty]; a[..., 3] = 255
    d = depth.copy(); d[empty] = d[~empty].min()
    f = np.clip((4300 - d) / 2400, 0, 1) ** 1.4 * .5
    fq = np.floor(f * 8 + bay) / 8
    a[..., :3] = np.where(empty[..., None], a[..., :3], a[..., :3] * (1 - fq[..., None]) + np.array([54, 62, 82]) * fq[..., None])
    def mist(cu, cv, ru, rv, k, col=(96, 104, 122)):
        cx, cy, rx, ry = cu * K2, cv * K2, ru * K2, rv * K2
        x0, x1, y0, y1 = int(max(0, cx - rx)), int(min(W_, cx + rx)), int(max(0, cy - ry)), int(min(H_, cy + ry))
        if x1 <= x0 or y1 <= y0: return
        yy, xx = ys[y0:y1, x0:x1], xs[y0:y1, x0:x1]
        g = np.clip(1 - (((xx - cx) / rx) ** 2 + ((yy - cy) / ry) ** 2), 0, 1) * (.55 + .45 * T.fbm2(xx.astype(np.float32), yy.astype(np.float32), 60, int(cu) % 97))
        q = np.floor(g * k * .8 * 6 + B4[yy % 4, xx % 4]) / 6
        a[y0:y1, x0:x1, :3] = a[y0:y1, x0:x1, :3] * (1 - q[..., None] * .5) + np.array(col) * q[..., None] * .5
    for (cu, cv, ru, rv, k) in ((110, 200, 170, 70, .7), (60, 470, 120, 90, .7), (90, 730, 110, 70, .6), (1700, 330, 110, 110, .6), (1640, 560, 120, 160, .75),
                               (1640, 820, 120, 110, .7), (1420, 140, 200, 50, .55), (1280, 780, 260, 50, .45), (300, 300, 160, 40, .45), (980, 420, 220, 30, .35),
                               (520, 120, 220, 30, .35), (1510, 690, 150, 40, .5), (360, 640, 90, 30, .5), (1350, 420, 80, 30, .45)):
        mist(cu, cv, ru, rv, k)
    # reflections of lights on water
    wmask = mat > 0
    for l in lights:
        sx, sy = toscreen(l[0], l[1], 12)
        if not (0 <= sx < W_ and 0 <= sy < H_): continue
        yA, yB, xA, xB = int(max(0, sy - 30)), int(min(H_, sy + 60)), int(max(0, sx - 6)), int(min(W_, sx + 6))
        if not wmask[yA:yB, xA:xB].any(): continue
        c = np.array(l[3:6]) / max(l[3:6]) * 255
        for y in range(int(max(0, sy)), int(min(H_, sy + 46))):
            jit = int(3 * math.sin(y * .9 + sx))
            for x in range(int(sx - 2.5) + jit, int(sx + 3.5) + jit):
                if 0 <= x < W_ and wmask[y, x] and ((x + y) % 2 == 0 or abs(x - sx - jit) < 1):
                    a[y, x, :3] += c * .45 * (1 - (y - sy) / 46)
    # chimney smoke
    rng = np.random.default_rng(9)
    for (x, y, z) in smoke:
        sx, sy = toscreen(x, y, z)
        for k in range(9):
            px_, py_ = sx + k * 4 + rng.uniform(-2, 2), sy - 6 - k * 9; r = 4 + k * 1.6
            x0_, x1_, y0_, y1_ = int(max(0, px_ - r)), int(min(W_, px_ + r)), int(max(0, py_ - r)), int(min(H_, py_ + r))
            if x1_ <= x0_ or y1_ <= y0_: continue
            yy, xx = np.mgrid[y0_:y1_, x0_:x1_]
            g = np.clip(1 - np.hypot(xx - px_, yy - py_) / r, 0, 1) * (1 - k / 10) * .55
            q = np.floor(g * 4 + B4[yy % 4, xx % 4]) / 4
            a[y0_:y1_, x0_:x1_, :3] = a[y0_:y1_, x0_:x1_, :3] * (1 - q[..., None]) + np.array([92, 96, 108]) * q[..., None]
    # bats and red mist at Morlaine, blue haze at the Drowned Ruins, marsh fog
    def tint_blob(sx, sy, r, ry, col, k_):
        x0_, x1_, y0_, y1_ = int(max(0, sx - r)), int(min(W_, sx + r)), int(max(0, sy - ry)), int(min(H_, sy + ry))
        yy, xx = np.mgrid[y0_:y1_, x0_:x1_]
        g = np.clip(1 - np.hypot((xx - sx) / r, (yy - sy) / ry), 0, 1) ** 1.5 * k_
        q = np.floor(g * 5 + B4[yy % 4, xx % 4]) / 5
        a[y0_:y1_, x0_:x1_, :3] = a[y0_:y1_, x0_:x1_, :3] * (1 - q[..., None]) + np.array(col) * q[..., None]
    if 'morlaine' in detail:
        sx, sy = toscreen(*detail['morlaine'])
        for k in range(18):
            ang = rng.uniform(0, 6.28); rr = rng.uniform(30, 130)
            bx_, by_ = int(sx + math.cos(ang) * rr), int(sy - 60 + math.sin(ang) * rr * .5)
            for (dx, dy) in ((0, 0), (-1, -1), (1, -1), (-2, -1), (2, -1), (-3, 0), (3, 0)):
                if 0 <= by_ + dy < H_ and 0 <= bx_ + dx < W_: a[by_ + dy, bx_ + dx, :3] = (8, 6, 10)
        tint_blob(sx, sy + 20, 170, 80, (110, 24, 22), .35)
    if 'ruins' in detail:
        sx, sy = toscreen(*detail['ruins']); tint_blob(sx - 10, sy - 30, 180, 90, (60, 110, 170), .22)
    # light glows
    for l in lights:
        sx, sy = toscreen(*l[:3]); r = 16 if l[6] < 130 else 26
        x0_, x1_, y0_, y1_ = int(max(0, sx - r)), int(min(W_, sx + r)), int(max(0, sy - r)), int(min(H_, sy + r))
        if x1_ <= x0_ or y1_ <= y0_: continue
        yy, xx = np.mgrid[y0_:y1_, x0_:x1_]
        g = np.clip(1 - np.hypot(xx - sx, yy - sy) / r, 0, 1) ** 2 * .8
        gq = np.floor(g * 5 + B4[yy % 4, xx % 4]) / 5
        a[y0_:y1_, x0_:x1_, :3] += np.array(l[3:6]) / max(l[3:6]) * 255 * gq[..., None] * .6
    v_ = np.clip(1.15 - (((xs - W_ / 2) / (W_ * .66)) ** 2 + ((ys - H_ / 2) / (H_ * .7)) ** 2), .55, 1)
    a[..., :3] *= (np.floor(v_ * 10 + bay) / 10)[..., None]
    return np.clip(a[..., :3], 0, 255).astype(np.uint8), wmask


# ------------------------------------------------------------------ walk data for free exploration
FOREST = {'leaf', 'leaf2', 'pine', 'leaf_aut', 'bark'}
IGNORE = {'reed', 'lily', 'torchflame', 'foam', 'falls'}
SURF = {'grass', 'grass_dark', 'road', 'flag', 'flag_w', 'gravel', 'mud', 'grass_marsh', 'furrow', 'furrow2', 'furrow3', 'ashlar', 'pine_plank',
        'mstone', 'mstone_l', 'snow', 'rock', 'rock_dark', 'rock_high', 'murk', 'cobble'}
CELL = 4


def walk_tile(I, J):
    ox, oy = tile_origin(I, J); n = TILE + 2 * MARGIN
    t = time.time(); S, F_, D = build(ox, oy, n, 1); print('built', I, J, round(time.time() - t), flush=True)
    walk_extract(S, F_, I, J)


def walk_extract(S, F_, I, J):
    names = [mm.name if mm else '' for mm in S.mats]
    forest = np.zeros(256, bool); ign = np.zeros(256, bool); surf = np.zeros(256, bool)
    for i, nm in enumerate(names):
        forest[i] = nm in FOREST; ign[i] = nm in IGNORE; surf[i] = nm in SURF
    c0 = MARGIN; c1 = MARGIN + TILE
    g = S.g[c0:c1, c0:c1]
    zs = np.full((TILE, TILE), -1, np.int16); ms = np.zeros((TILE, TILE), np.uint8); canopy = np.zeros((TILE, TILE), bool)
    for k in range(S.nz - 1, -1, -1):
        sl = g[:, :, k]
        solid = (sl != 0) & ~forest[sl] & ~ign[sl]
        new = solid & (zs < 0)
        zs[new] = k; ms[new] = sl[new]
        canopy |= forest[sl] & (zs < 0)
    msn = np.array(names + [''] * (256 - len(names)))[ms]
    water = (msn == 'water'); murk = (msn == 'murk'); road = (msn == 'road'); deck = np.isin(msn, ['road', 'pine_plank', 'ashlar'])
    Hc = F_['H'][c0:c1, c0:c1]
    walk = surf[ms] & (zs >= 0) & ~water & ~F_['beyond'][c0:c1, c0:c1] & (zs < 200)
    floor = (zs + 1).astype(np.float32)
    bridge = deck & (F_['water'][c0:c1, c0:c1] | (zs > Hc + 6))       # decks over water or raised
    cls = np.zeros((TILE, TILE), np.uint8)
    cls[walk] = 2                                         # open ground
    cls[walk & canopy] = 3                                # forest (passable, slow, hidden)
    cls[walk & murk] = 4; floor[murk] = 12                # marsh: wading
    paved = np.isin(msn, ['ashlar', 'mstone', 'mstone_l', 'flag', 'flag_w', 'cobble', 'pine_plank'])
    cls[walk & paved & ~canopy] = 6                       # paved / stairs / decks on land
    cls[walk & road] = 1                                  # road
    cls[walk & bridge & F_['water'][c0:c1, c0:c1]] = 5    # bridge
    # 4x4 reduction
    r = lambda a: a.reshape(TILE // CELL, CELL, TILE // CELL, CELL).transpose(0, 2, 1, 3).reshape(TILE // CELL, TILE // CELL, CELL * CELL)
    cr = r(cls); fr = r(floor)
    ok = (cr > 0).sum(-1) >= 12
    out_cls = np.zeros(cr.shape[:2], np.uint8)
    for c in (2, 3, 4, 6, 1, 5):
        out_cls = np.where(ok & ((cr == c).sum(-1) >= 4), c, out_cls)
    fl = np.where(cr > 0, fr, np.nan)
    out_floor = np.nan_to_num(np.nanmedian(fl, -1), nan=0).astype(np.float32)
    np.savez_compressed(f'{OUT}/wm2_walk_{I}_{J}.npz', cls=out_cls, floor=out_floor, ix=I * TILE // CELL, iy=J * TILE // CELL)
    print('walk', I, J, {c: int((out_cls == c).sum()) for c in range(6)}, flush=True)


if __name__ == '__main__':
    cmd = sys.argv[1]
    if cmd == 'preview':
        v = 4; n = WG + 512
        S, F_, D = build(-256, -256, n, v)
        r0 = CY0 - (-512) // 2
        S.render(f'{OUT}/wm2_preview_raw.png', exposure=1.0, shafts=0, levels=8, band=200)
        im = Image.open(f'{OUT}/wm2_preview_raw.png')
        c0 = WG - CX0 + 0 - S.ny * v
        im = im.crop((-c0, r0, -c0 + CW, r0 + CH))
        bg = Image.new('RGBA', im.size, (40, 44, 58, 255)); bg.alpha_composite(im)
        bg.convert('RGB').resize((1920, 1080)).save(f'{OUT}/wm2_preview.png')
        print('preview ok', D)
    elif cmd == 'walk':
        walk_tile(int(sys.argv[2]), int(sys.argv[3]))
    elif cmd == 'tile':
        run_tile(int(sys.argv[2]), int(sys.argv[3]))
    elif cmd == 'composite':
        rgb, depth, alpha, mat, lights, smoke, detail = composite()
        out, wmask = post(rgb, depth, alpha, mat, lights, smoke, detail)
        Image.fromarray(out).save(f'{OUT}/world_map2.png')
        Image.fromarray((wmask * 255).astype(np.uint8)).save(f'{OUT}/world_map2_water.png')
        json.dump({'lights': [list(map(float, l)) for l in lights], 'smoke': [list(map(float, s)) for s in smoke], 'detail': detail},
                  open(f'{OUT}/world_map2_meta.json', 'w'))
        print('composite ok')
