"""Expanded world map of THE ASHEN VOW: layout from the user's expanded painted concept
(reference/world/world_map_expanded_concept.png, 1674x940). Same diorama as worldmap.py: lit voxels rendered at
1920x1080, the same materials, buildings, night light, sky and mist. The old map's places keep their names (Ashford
stands where the concept says "Elderwood Village"; Morlaine House sits on the Hollow Ridge, off the concept); the
concept adds Frostcrown Ridge, the Watcher's Keep, the Ironspine Pass, the Fallen Shrine, Greenholt Fields, the
Drowned Ruins and the Sorrowing Marsh.

All layout positions are concept pixels (u, v). Rg(u, v) is the ground point that would show at concept (u, v) if it
stood at z = 24 (the lowland); raised ground shows higher on screen by (z - 24) / K concept pixels."""
import math, random, time
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
from matplotlib.path import Path as MPath
from vox import Scene, B4, Mat
import tex as T
from props import m
from town2 import roof, poly_dist
import town2
import wmb
from worldmap import rock_tex, snow_tex, calm_water, furrow_tex

WX = WY = 2112; NZ = 440; VS = 1
CX0, CY0, CW, CH = 1152, 932, 1920, 1080
K = 1920 / 1674
SMOKE = []
DETAIL = {}
MOON = (232, 46, 22)


def R(u, v, z=24):
    """World (x, y) of the point at height z that shows at concept pixel (u, v)."""
    a = u * K - WY + CX0
    b = v * K + z - NZ + CY0
    return (b + a / 2, b - a / 2)


def Rg(u, v):
    return R(u, v, 24)


def toscreen(x, y, z):
    return x - y + WY - CX0, (x + y) / 2 - z + NZ - CY0


def mud_tex():
    def f(x, y, z, fc, sx, sy):
        n = T.vn2(x, y, 5, 41) * .6 + T.vn2(x, y, 17, 42) * .4
        a, b = T.col('#2E3024'), T.col('#46482E')
        c = a[None] * (1 - n[:, None]) + b[None] * n[:, None]
        return c * (.85 + .25 * T.vn2(x, y, 2, 43)[:, None])
    return f


# ---------------------------------------------------------------------------------------------- layout (concept px)
LAKE = [(880, 196), (914, 182), (944, 166), (988, 150), (1032, 160), (1062, 178), (1120, 184), (1180, 198), (1224, 224),
        (1238, 262), (1218, 302), (1160, 326), (1060, 336), (960, 332), (892, 320), (866, 290), (874, 250), (866, 216)]
# rivers: (points, width in world units, water level)
RIVERS = [
    ([(915, -30), (922, 30), (940, 90), (965, 128), (990, 156)], 16, 12),                                   # from the north gorge
    ([(874, 312), (842, 338), (796, 366), (742, 384), (686, 396), (630, 412), (588, 440), (556, 482), (520, 530),
      (472, 566), (414, 590), (364, 614), (326, 646), (306, 668), (314, 704), (336, 752), (364, 800), (360, 860), (336, 950)], 14, 12),
    ([(-20, 590), (80, 596), (160, 606), (226, 618), (276, 632)], 11, 58),                                 # on the west plateau
    ([(1720, 296), (1610, 318), (1500, 344), (1408, 368)], 16, 68),                                         # east highland
    ([(1408, 368), (1340, 390), (1272, 410), (1206, 432)], 15, 40),                                         # east shelf
    ([(1206, 432), (1166, 468), (1138, 514), (1146, 572), (1186, 616), (1240, 656), (1300, 700), (1350, 742)], 15, 12),
]
FALLS = [((1408, 368), 68, 40, 30), ((1206, 432), 40, 12, 28), ((276, 632), 58, 12, 38)]   # (where, from, to, width)
POOL = (304, 664, 30, 22)            # plunge pool under the west falls (u, v, ru, rv)
MARSH = [(1036, 744), (1120, 712), (1240, 706), (1330, 712), (1430, 700), (1560, 716), (1660, 752), (1680, 900),
         (1520, 912), (1320, 904), (1160, 886), (1066, 846), (1030, 792)]

AC_UV = (705, 262)           # Ashford square (concept "Elderwood Village")
CHURCH_UV = (535, 145)       # Saint Jude's, as seen on the plateau (z 64)
MOR_UV = (1404, 226)         # Morlaine House ground (plateau z 84)
KEEP_UV = (436, 522)         # Watcher's Keep crag
IRON_UV = (786, 588)         # Ironspine crag
RUINS_UV = (1402, 542)       # Drowned Ruins plateau
SHRINE_UV = (376, 690)
MILL_UV = (836, 734)         # Greenholt windmill
OLD_MILL_UV = (596, 290)     # the Old Mill by Ashford
CAMP_UV = (1100, 156)
TOWER_UV = (1562, 262)
MARSH_UV = (1186, 778)
FROST_UV = (344, 524)

ROADS = {   # concept px at ground level (z argument only where the road climbs a plateau)
    'church': [(678, 258), (640, 252)],
    'whisper': [(735, 252), (770, 236), (822, 206), (880, 188), (928, 172)],
    'east': [(1046, 154), (1062, 150)],
    'shadowed': [(1062, 150), (1046, 120), (1018, 92), (998, 58), (1000, 10)],
    'ridge': [(1062, 150), (1110, 136), (1170, 118), (1212, 112), (1262, 140), (1312, 172), (1356, 202)],
    'lakeside': [(712, 282), (735, 305), (758, 322), (800, 340), (842, 350), (890, 348), (940, 350), (1000, 352), (1080, 352),
                 (1160, 342), (1222, 316), (1250, 278), (1258, 244), (1306, 236), (1360, 230)],
    'mill': [(680, 272), (640, 284), (606, 292)],
    'south': [(758, 322), (728, 352), (700, 380), (686, 410), (690, 440), (720, 480), (760, 510), (812, 528), (832, 570),
              (812, 620), (774, 650), (746, 660), (716, 682)],
    'keep': [(690, 440), (640, 456), (586, 470), (530, 488), (486, 504), (462, 514)],
    'frost': [(420, 516), (386, 522), (352, 524)],
    'shrine': [(746, 660), (690, 668), (620, 680), (540, 694), (470, 700), (404, 696)],
    'ruins': [(812, 528), (880, 540), (960, 536), (1040, 526), (1100, 520), (1176, 524), (1250, 536), (1316, 546)],
    'marsh': [(746, 660), (800, 690), (880, 716), (960, 738), (1040, 756), (1120, 770), (1186, 778)],
    'dock': [(990, 352), (996, 336)],
    'camp': [(1062, 150), (1092, 156)],
    'tower': [(1440, 236), (1490, 248), (1536, 258)],
}
BRIDGES = [((842, 350), (890, 348)), ((700, 380), (686, 410)), ((586, 470), (530, 488)), ((1100, 520), (1176, 524))]


def build():
    S = Scene(WX, WY, NZ, vs=VS)
    town2.mats(S); rnd = random.Random(7); v = VS; D2 = int(round(2 / v))
    wmb.mats(S)
    S.mat('rock', rock_tex('#5C5852')); S.mat('rock_dark', rock_tex('#45413D')); S.mat('rock_light', rock_tex('#7E7A74')); S.mat('snow', snow_tex())
    S.mat('gravel', T.dirt('#6A625A', .12, pebbles=.08)); S.mat('statue', T.ashlar('#8A8680', '#4A4844', bh=20))
    S.mat('glass_green', T.window_lit('#70C060', '#1A2014', 1.0)); S.mat('mud', mud_tex())
    S.mat('glass_blue', T.window_lit('#70A8FF', '#141A24', 1.0))
    S.byname.pop('grass', None); S.byname.pop('water', None)
    for nm, tx_ in (('grass', T.grass('#3A5232', .3, dry='#5A5A34', flowers=.0)), ('water', calm_water()),
                    ('leaf', T.leaves('#2A4424', '#46683A', '#14220F')), ('leaf2', T.leaves('#243C28', '#3E5E42', '#101C12')),
                    ('pine', T.leaves('#1C3424', '#30523A', '#0C1A10')), ('leaf_aut', T.leaves('#6A4A22', '#9A7034', '#3A2410')),
                    ('marshgrass', T.grass('#34402C', .3, dry='#4A4A30', flowers=.0))):
        i_ = len(S.mats); S.mats.append(Mat(i_, nm, tx_)); S.byname[nm] = i_
    nx, ny, nz = S.nx, S.ny, S.nz
    Xw, Yw = np.meshgrid((np.arange(nx) + .5) * v, (np.arange(ny) + .5) * v, indexing='ij')
    UG = (Xw - Yw + WY - CX0) / K
    VG = ((Xw + Yw) / 2 - 24 + NZ - CY0) / K
    pts2 = np.stack([Xw.ravel(), Yw.ravel()], 1)
    def inside(poly_uv, z=24):
        return MPath([R(u, vv, z) for u, vv in poly_uv]).contains_points(pts2).reshape(nx, ny)
    def clip01(a): return np.clip(a, 0, 1)
    # ------------------------------------------------------------------ height field
    H = np.full((nx, ny), 24., np.float32) + (T.fbm2(Xw, Yw, 90, 1) - .5) * 10
    ridge = 1 - np.abs(2 * T.fbm2(Xw, Yw, 55, 5, 4) - 1)
    ridge2 = 1 - np.abs(2 * T.fbm2(Xw, Yw, 38, 6, 4) - 1)
    # mountain wall along the back, broken by the north gorge; lower forest hills over the Splitwood
    amp = np.interp(UG, [-60, 200, 330, 460, 600, 760, 860, 960, 1100, 1250, 1400, 1750],
                    [46, 50, 110, 140, 130, 120, 100, 60, 50, 70, 120, 140])
    start = np.interp(UG, [-60, 240, 420, 900, 1000, 1220, 1320, 1750], [250, 250, 165, 165, 150, 150, 200, 200])
    span = np.interp(UG, [-60, 240, 420, 900, 1000, 1220, 1320, 1750], [150, 150, 60, 60, 160, 160, 110, 110])
    tn = clip01((start - VG) / span)
    gorge = 1 - .8 * np.exp(-((UG - 930) / 55) ** 2)
    H = np.maximum(H, 24 + tn ** 1.1 * amp * (.42 + .72 * ridge) * gorge)
    beyond = VG < np.interp(UG, [-60, 260, 400, 900, 960, 1240, 1320, 1750], [100, 100, 50, 50, -400, -400, 54, 54]) + 22 * (T.vn2(Xw, Yw, 40, 12) - .5)
    # Frostcrown Ridge: the snowy massif on the west
    frost = np.zeros_like(H)
    for (u, vv, hh, ru, rv) in ((236, 448, 270, 104, 62), (140, 458, 240, 96, 60), (322, 474, 200, 74, 50), (52, 482, 200, 84, 56),
                                (192, 508, 150, 130, 44), (290, 420, 170, 80, 40), (100, 420, 150, 90, 40)):
        dd = np.hypot((UG - u) / ru, (VG - vv) / rv) + .16 * (T.vn2(Xw, Yw, 18, int(u) + 13) - .5)
        frost = np.maximum(frost, hh * clip01(1 - dd) ** 1.05 * (.62 + .5 * ridge2))
    H = np.maximum(H, 24 + frost)
    frost_zone = frost > 30
    # Saint Jude's plateau
    cc = R(CHURCH_UV[0], CHURCH_UV[1], 64); PZ = 64
    pc = (cc[0] - 6, cc[1] + 4)
    e = ((Xw - pc[0]) / 150) ** 2 + ((Yw - pc[1]) / 124) ** 2 + .22 * T.vn2(Xw, Yw, 30, 6)
    H = np.where(e < 1, np.maximum(H, PZ), np.where(e < 1.35, np.maximum(H, PZ - (e - 1) / .35 * 40 + 6 * T.vn2(Xw, Yw, 6, 2)), H))
    # Morlaine plateau on the Hollow Ridge
    mh = Rg(*MOR_UV)
    e2 = ((Xw - mh[0]) / 140) ** 2 + ((Yw - mh[1]) / 112) ** 2 + .3 * T.vn2(Xw, Yw, 40, 7)
    H = np.where(e2 < 1, np.maximum(H, 84 + 14 * T.fbm2(Xw, Yw, 60, 8)), np.where(e2 < 1.9, np.maximum(H, 84 - (e2 - 1) / .9 * 60 + 10 * T.vn2(Xw, Yw, 5, 3)), H))
    # the east: highland (80), a shelf above the lake (50), the ruins' plateau (56)
    noise_e = 10 * (T.vn2(Xw, Yw, 22, 14) - .5)
    hi = clip01((UG - 1398 + noise_e) / 10) * clip01((450 - VG + noise_e) / 16)
    H = np.maximum(H, 24 + (66 + 10 * T.fbm2(Xw, Yw, 40, 15)) * hi)
    shelf = clip01((UG - 1198 + noise_e) / 8) * clip01((480 - VG + noise_e) / 14) * clip01((VG - 300) / 24)
    H = np.maximum(H, 24 + 26 * shelf)
    rp = Rg(*RUINS_UV)
    e3 = ((Xw - rp[0]) / 122) ** 2 + ((Yw - rp[1]) / 96) ** 2 + .25 * T.vn2(Xw, Yw, 24, 16)
    H = np.where(e3 < 1, np.maximum(H, 56), np.where(e3 < 1.25, np.maximum(H, 56 - (e3 - 1) / .25 * 32), H))
    # the west plateau above the falls
    wp = clip01((286 - UG + 2 * noise_e) / 6) * clip01((VG - 540) / 24) * clip01((704 - VG + 2 * noise_e) / 10)
    H = np.maximum(H, 24 + (42 + 6 * T.fbm2(Xw, Yw, 30, 17)) * wp)
    # crags: the Watcher's Keep and the Ironspine Pass
    kc = Rg(*KEEP_UV)
    dk = np.hypot((Xw - kc[0]) / 46, (Yw - kc[1]) / 46) + .2 * (T.vn2(Xw, Yw, 9, 18) - .5)
    H = np.maximum(H, np.where(dk < .55, 96, 24 + 72 * clip01((1.3 - dk) / .75) ** 1.4))
    ic = Rg(*IRON_UV)
    di = np.hypot((Xw - ic[0]) / 70, (Yw - ic[1]) / 52) + .35 * (T.vn2(Xw, Yw, 12, 19) - .5)
    H = np.maximum(H, 24 + 92 * clip01(1 - di) ** .9 * (.6 + .5 * ridge2))
    # rocky hills along the bottom edge
    for (u, vv, ru, rv, hh) in ((790, 936, 150, 40, 70), (1610, 940, 130, 50, 62), (60, 930, 120, 40, 50)):
        dd = np.hypot((UG - u) / ru, (VG - vv) / rv) + .25 * (T.vn2(Xw, Yw, 14, int(u)) - .5)
        H = np.maximum(H, 24 + hh * clip01(1 - dd) * (.6 + .5 * ridge))
    # the marsh: low, wet ground
    marsh = inside(MARSH)
    marsh_soft = ndi.gaussian_filter(marsh.astype(np.float32), 8)
    H = np.where(marsh_soft > .05, H * (1 - marsh_soft) + (14 + 3 * T.vn2(Xw, Yw, 7, 20)) * marsh_soft, H)
    # ------------------------------------------------------------------ water (a level per cell)
    WL = np.full((nx, ny), 12., np.float32)
    lake = inside(LAKE, 12)
    lake = ndi.binary_opening(lake, iterations=2 * D2)
    jit = T.vn2(Xw, Yw, 16, 9) > .5
    lake = lake | (ndi.binary_dilation(lake, iterations=3 * D2) & jit)
    water = lake.copy()
    for (pts, wdt, lvl) in RIVERS:
        wp_ = [R(u, vv, lvl) for u, vv in pts]
        rmask = poly_dist(Xw, Yw, wp_) < wdt + 4 * T.vn2(Xw, Yw, 14, int(wdt * 7 + lvl))
        WL = np.where(rmask, lvl, WL)
        water |= rmask
    pc_ = R(POOL[0], POOL[1], 12)
    pool = np.hypot((Xw - pc_[0]) / (POOL[2] * K), (Yw - pc_[1]) / (POOL[2] * K)) + .2 * T.vn2(Xw, Yw, 8, 21) < 1
    water |= pool; WL = np.where(pool, 12, WL)
    marsh_water = marsh & (T.fbm2(Xw, Yw, 18, 22, 3) > .49) & ~ndi.binary_dilation(~marsh, iterations=6)
    water |= marsh_water
    # ruins: a drowned court
    court = (np.abs(Xw - rp[0]) < 30) & (np.abs(Yw - rp[1] - 8) < 22)
    water |= court; WL = np.where(court, 53, WL)
    H = np.where(water, WL, H)
    shore = ndi.binary_dilation(water, iterations=4 * D2) & ~water
    H = np.where(shore & (H < 40), np.minimum(H, 20), H)
    # ------------------------------------------------------------------ Ashford ground
    AC = Rg(*AC_UV)
    def V(dx, dy): return (AC[0] + dx, AC[1] + dy)
    town_area = (np.abs(Xw - AC[0]) < 110) & (np.abs(Yw - AC[1]) < 110)
    H = np.where(town_area & ~water & (H < 60), 24, H)
    # ------------------------------------------------------------------ fill columns
    zv = np.clip((H / v).astype(int), 1, nz - 1)
    slope = np.hypot(*np.gradient(H, v))
    S.g[:] = 0
    rk = m(S, 'rock')
    for k_ in range(int(zv.max())): S.g[:, :, k_][zv > k_] = rk
    top = np.full((nx, ny), m(S, 'grass'), np.uint8)
    top[(slope > .9) | (H > 120 + 30 * T.vn2(Xw, Yw, 30, 2)) | ((tn > .45) & (H > 70 + 20 * T.vn2(Xw, Yw, 14, 24)))] = m(S, 'rock')
    top[(slope > 1.6)] = m(S, 'rock_dark')
    top[frost_zone & (top == m(S, 'rock_dark'))] = m(S, 'rock')
    top[(frost_zone | ((tn > .45) & (H > 60))) & (top == m(S, 'rock'))] = m(S, 'rock_light')
    snow = ((H > 150 + 34 * T.vn2(Xw, Yw, 25, 3)) | (frost_zone & (H > 74 + 46 * T.vn2(Xw, Yw, 9, 25))) | ((tn > .45) & (H > 104 + 36 * T.vn2(Xw, Yw, 9, 27)))) & (slope < 3.2)
    top[snow] = m(S, 'snow')
    top[shore & (H < 30)] = m(S, 'gravel')
    wet = (marsh_soft > .5) & ~water
    top[wet & (T.vn2(Xw, Yw, 6, 23) > .45)] = m(S, 'mud')
    top[wet & (T.vn2(Xw, Yw, 6, 23) <= .45)] = m(S, 'marshgrass')
    ii, jj = np.indices((nx, ny))
    S.g[ii, jj, zv - 1] = top
    for d_ in range(2, 2 + D2): S.g[ii[snow], jj[snow], np.clip(zv[snow] - d_, 0, None)] = m(S, 'snow')
    S.g[water, :] = 0
    wl = WL.astype(int)
    for lvl in np.unique(wl[water]):
        sel = water & (wl == lvl)
        S.g[sel, :max(1, lvl - 3)] = rk
        S.g[sel, max(1, lvl - 3):lvl] = m(S, 'water')
    S.g[beyond, :] = 0
    def ground(x, y):
        i_, j_ = int(x // v), int(y // v)
        if not (0 <= i_ < nx and 0 <= j_ < ny): return None
        return int(zv[i_, j_] * v)
    # ------------------------------------------------------------------ roads
    rdmask = np.zeros((nx, ny), bool)
    for k, p in ROADS.items():
        rdmask |= poly_dist(Xw, Yw, [Rg(*q) for q in p]) < (10 if k not in ('church', 'mill', 'dock', 'camp', 'tower') else 7) + 3 * T.vn2(Xw, Yw, 10, 11)
    rdmask &= ~water
    S.g[ii[rdmask], jj[rdmask], zv[rdmask] - 1] = m(S, 'road')
    # ------------------------------------------------------------------ Ashford: a hall, a market, a chapel and houses round a square
    sq = (np.abs(Xw - AC[0]) < 28) & (np.abs(Yw - AC[1]) < 22)
    S.mat('flag_w', T.flagstone('#8C8880', '#3A3834', s=8, var=.12, worn=.1))
    S.g[ii[sq], jj[sq], zv[sq] - 1] = m(S, 'flag_w')
    G0 = 24
    def vb(x0, y0, x1, y1): a = V(x0, y0); b = V(x1, y1); return a[0], a[1], b[0], b[1]
    wmb.town_hall(S, vb(-52, -70, -6, -30), G0, SMOKE)
    wmb.market(S, vb(0, -64, 30, -42), G0, SMOKE)
    wmb.chapel_small(S, vb(38, -52, 82, -26), G0)
    for k_, (bb, c_, lo, up_, ridge_) in enumerate((
            (vb(-92, -40, -62, -18), '#6A3226', 'mstone', 'mtudor2', 'x'),
            (vb(32, 2, 62, 24), '#6E3428', 'mstone', 'mtudor1', 'x'),
            (vb(-36, 30, -8, 52), '#2E3446', 'mplaster', 'mtudor2', 'y'),
            (vb(6, 40, 34, 62), '#5A2E24', 'mstone', 'mtudor1', 'x'),
            (vb(70, -6, 98, 16), '#2E3446', 'mplaster', 'mtudor2', 'y'),
            (vb(-70, 26, -44, 46), '#6A3226', 'mstone', 'mtudor1', 'x'))):
        wmb.house(S, bb, G0, ridge_, c_, lo, up_, f'w_h{k_}', SMOKE, sign=(k_ == 1))
    for (dx, dy) in ((-28, -22), (28, -22), (-28, 22), (28, 22)):
        q = V(dx, dy); S.box(q[0] - 1, q[1] - 1, G0, q[0] + 1, q[1] + 1, G0 + 12, m(S, 'iron'))
        S.box(q[0] - 2, q[1] - 2, G0 + 12, q[0] + 2, q[1] + 2, G0 + 16, m(S, 'lamp_glass')); S.light(q[0], q[1], G0 + 14, '#FFB060', 1.7, 100, 2)
    q = V(0, 0); S.box(q[0] - 4, q[1] - 4, G0, q[0] + 4, q[1] + 4, G0 + 3, m(S, 'ashlar')); S.cyl(q[0], q[1], G0 + 3, G0 + 6, 3, m(S, 'water'))
    # ------------------------------------------------------------------ Saint Jude's Church & graveyard
    tw = wmb.saint_jude(S, cc, PZ, rnd)
    S.light(tw[2] + 14, (tw[1] + tw[3]) / 2, PZ + 16, '#FFB060', 1.5, 110, 3)
    gw = (cc[0] - 100, cc[1] - 75, cc[0] + 95, cc[1] + 80)
    wall = m(S, 'ashlar')
    for (a0, b0, a1, b1) in ((gw[0], gw[1], gw[2], gw[1] + 4), (gw[0], gw[3] - 4, gw[2], gw[3]), (gw[0], gw[1], gw[0] + 4, gw[3]), (gw[2] - 4, gw[1], gw[2], gw[3])):
        S.box(a0, b0, PZ, a1, b1, PZ + 10, wall); S.box(a0 - 1, b0 - 1, PZ + 10, a1 + 1, b1 + 1, PZ + 12, m(S, 'ashlar_dark'))
    for x in np.arange(gw[0], gw[2], 30): S.box(x - 2, gw[3] - 5, PZ, x + 3, gw[3] + 1, PZ + 15, m(S, 'ashlar_dark'))
    gate = (gw[2] - 4, cc[1] + 10)
    S.box(gate[0] - 2, gate[1] - 14, PZ, gate[0] + 6, gate[1] + 14, PZ + 12, 0)
    for dy in (-16, 12): S.box(gate[0] - 2, gate[1] + dy, PZ, gate[0] + 6, gate[1] + dy + 6, PZ + 22, m(S, 'ashlar_dark'))
    for x in np.arange(gate[1] - 10, gate[1] + 10, 3): S.box(gate[0] + 1, x, PZ, gate[0] + 2, x + 1, PZ + 16, m(S, 'iron'))
    for i in range(10):
        S.box(gate[0] + 4 + i * 4, gate[1] - 10, 24, gate[0] + 8 + i * 4, gate[1] + 10, PZ - i * 4, m(S, 'ashlar'))
    wmb.graveyard_dressing(S, gw, cc, PZ, [(cc[0] - 56, cc[1] - 26, tw[2] + 6, cc[1] + 32)], rnd)
    S.box(cc[0] + 34, gate[1] - 4, PZ - 1, gate[0], gate[1] + 4, PZ, m(S, 'road'))
    stairs_foot = (gate[0] + 46, gate[1])
    DETAIL['stairs_foot'] = stairs_foot
    sf = stairs_foot; ac = V(-28, -4)
    road_cs = poly_dist(Xw, Yw, [sf, ac]) < 7
    road_cs &= ~water
    S.g[ii[road_cs], jj[road_cs], zv[road_cs] - 1] = m(S, 'road')
    # ------------------------------------------------------------------ Stonebridge Crossing
    p0, p1 = Rg(928, 172), Rg(1046, 154)
    L = math.dist(p0, p1); ux, uy = (p1[0] - p0[0]) / L, (p1[1] - p0[1]) / L; qx, qy = -uy, ux
    BZ = 40
    def on_bridge(X, Y, wdt):
        t = (X - p0[0]) * ux + (Y - p0[1]) * uy; s = (X - p0[0]) * qx + (Y - p0[1]) * qy
        return t, s, (t > -10) & (t < L + 10) & (np.abs(s) < wdt)
    bbx = (min(p0[0], p1[0]) - 30, min(p0[1], p1[1]) - 30, 0, max(p0[0], p1[0]) + 30, max(p0[1], p1[1]) + 30, BZ + 14)
    def deck(X, Y, Z):
        t, s, ok = on_bridge(X, Y, 13)
        arch = np.zeros_like(X, bool)
        for k in range(3):
            c = L * (k + .5) / 3; arch |= ((t - c) / (L / 7.2)) ** 2 + ((Z - 8) / 24) ** 2 < 1
        return ok & (Z < BZ) & ~arch
    S.fill_fn(bbx, deck, m(S, 'ashlar'))
    S.fill_fn(bbx, lambda X, Y, Z: on_bridge(X, Y, 13)[2] & (np.abs(on_bridge(X, Y, 13)[1]) > 10) & (Z >= BZ) & (Z < BZ + 8), m(S, 'ashlar_dark'))
    S.fill_fn(bbx, lambda X, Y, Z: on_bridge(X, Y, 10)[2] & (Z >= BZ - 2) & (Z < BZ), m(S, 'road'))
    for t in (0, L):
        for sgn in (-1, 1):
            x, y = p0[0] + ux * t + qx * 12 * sgn, p0[1] + uy * t + qy * 12 * sgn
            S.box(x - 2, y - 2, BZ, x + 2, y + 2, BZ + 16, m(S, 'ashlar_dark')); S.light(x, y, BZ + 18, '#FFB060', 1.6, 100, 2)
            S.box(x - 1.5, y - 1.5, BZ + 16, x + 1.5, y + 1.5, BZ + 20, m(S, 'lamp_glass'))
    # ------------------------------------------------------------------ wooden bridges
    def plank_bridge(a_uv, b_uv, z=20, half=9):
        a, b = Rg(*a_uv), Rg(*b_uv)
        L_ = math.dist(a, b); ux_, uy_ = (b[0] - a[0]) / L_, (b[1] - a[1]) / L_; qx_, qy_ = -uy_, ux_
        for t_ in np.arange(-4, L_ + 4, 2):
            x, y = a[0] + ux_ * t_, a[1] + uy_ * t_
            S.fill_fn((x - half - 2, y - half - 2, z - 2, x + half + 2, y + half + 2, z),
                      lambda X, Y, Z, x=x, y=y: (np.abs((X - x) * qx_ + (Y - y) * qy_) < half) & (np.abs((X - x) * ux_ + (Y - y) * uy_) < 1.2), m(S, 'pine_plank'))
            for sgn in (-1, 1):
                rx_, ry_ = x + qx_ * half * sgn, y + qy_ * half * sgn
                S.box(rx_ - 1, ry_ - 1, z + 4, rx_ + 1, ry_ + 1, z + 5, m(S, 'darkwood'))
                if int(t_) % 10 == 0:
                    S.box(rx_ - 1, ry_ - 1, 8, rx_ + 1, ry_ + 1, z + 5, m(S, 'darkwood'))
    for a_uv, b_uv in BRIDGES:
        plank_bridge(a_uv, b_uv)
    # ------------------------------------------------------------------ Morlaine House on the Hollow Ridge
    mz = ground(*mh) or 90
    wmb.morlaine(S, mh, mz, rnd)
    DETAIL['morlaine'] = (mh[0], mh[1], mz + 60)
    # ------------------------------------------------------------------ the Watcher's Keep
    kz = ground(*kc) or 96
    st, sd = m(S, 'ashlar'), m(S, 'ashlar_dark')
    x, y = kc
    S.box(x - 30, y - 24, kz, x + 30, y + 26, kz + 3, sd)
    for (a0, b0, a1, b1) in ((x - 30, y - 24, x + 30, y - 20), (x - 30, y + 22, x + 30, y + 26), (x - 30, y - 24, x - 26, y + 26), (x + 26, y - 24, x + 30, y + 26)):
        S.box(a0, b0, kz, a1, b1, kz + 16, st)
        for t_ in np.arange(0, max(a1 - a0, b1 - b0), 5):
            if a1 - a0 > b1 - b0: S.box(a0 + t_, b0, kz + 16, a0 + t_ + 3, b1, kz + 19, st)
            else: S.box(a0, b0 + t_, kz + 16, a1, b0 + t_ + 3, kz + 19, st)
    S.box(x + 26, y - 2, kz, x + 30, y + 10, kz + 12, 0)                 # gate
    S.box(x - 22, y - 18, kz, x + 2, y + 6, kz + 108, st)                 # the tall tower
    for z in (kz + 30, kz + 60, kz + 90): S.box(x - 23, y - 19, z, x + 3, y + 7, z + 2, sd)
    S.box(x - 24, y - 20, kz + 104, x + 4, y + 8, kz + 108, sd)
    for t_ in np.arange(0, 28, 6):
        S.box(x - 24 + t_, y + 6, kz + 108, x - 21 + t_, y + 8, kz + 113, sd); S.box(x - 24 + t_, y - 20, kz + 108, x - 21 + t_, y - 18, kz + 113, sd)
        S.box(x + 2, y - 20 + t_, kz + 108, x + 4, y - 17 + t_, kz + 113, sd); S.box(x - 24, y - 20 + t_, kz + 108, x - 22, y - 17 + t_, kz + 113, sd)
    for z_ in (kz + 40, kz + 70, kz + 96):
        wmb.win(S, 'y', x - 13, z_, 4, 8, y + 6, arch=True, light=.4 if z_ == kz + 96 else 0)
        wmb.win(S, 'x', y - 9, z_, 4, 8, x + 2, arch=True, light=.4 if z_ == kz + 70 else 0)
    S.light(x - 10, y - 6, kz + 116, '#FF9A40', 2.4, 140, 3)
    S.box(x - 12, y - 8, kz + 108, x - 8, y - 4, kz + 112, S.mat('beacon', T.glow('#FFB040', 1.8), block=False, outline=False))
    S.box(x + 4, y - 8, kz, x + 22, y + 18, kz + 30, st)                 # hall in the bailey
    roof(S, x + 4, y - 8, x + 22, y + 18, kz + 30, 'w_keep', '#2E3240', 'gable', 'y', slope=1.0, oh=2, thick=3, wall=st)
    for a in (y - 2, y + 8): wmb.win(S, 'x', a, kz + 12, 3, 7, x + 22, light=.5)
    DETAIL['keep'] = (x + 30, y + 4, kz)
    # ------------------------------------------------------------------ the Drowned Ruins
    rz = 56
    x, y = rp
    def broken_wall(a, b, h0, h1, th=4, seed=0):
        L_ = math.dist(a, b); ux_, uy_ = (b[0] - a[0]) / L_, (b[1] - a[1]) / L_
        bb_ = (min(a[0], b[0]) - th, min(a[1], b[1]) - th, rz - 2, max(a[0], b[0]) + th, max(a[1], b[1]) + th, rz + h1)
        def f(X, Y, Z):
            t = (X - a[0]) * ux_ + (Y - a[1]) * uy_; s = -(X - a[0]) * uy_ + (Y - a[1]) * ux_
            top = rz + h0 + (h1 - h0) * T.vn2(t, t * 0 + seed, 9, seed + 30)
            win_ = ((t % 18) > 7) & ((t % 18) < 12) & (Z > rz + 10) & (Z < rz + 22)
            return (t >= 0) & (t <= L_) & (np.abs(s) < th / 2) & (Z < top) & ~win_
        S.fill_fn(bb_, f, sd)
    corners = [(x - 48, y - 40), (x + 48, y - 40), (x + 48, y + 40), (x - 48, y + 40)]
    for k_ in range(4):
        broken_wall(corners[k_], corners[(k_ + 1) % 4], 6, 34, seed=k_)
    for k_, (cx_, cy_) in enumerate(corners):
        hh = (70, 46, 58, 30)[k_]
        S.fill_fn((cx_ - 10, cy_ - 10, rz - 2, cx_ + 10, cy_ + 10, rz + hh + 4),
                  lambda X, Y, Z, cx_=cx_, cy_=cy_, hh=hh: (np.hypot(X - cx_, Y - cy_) < 9) & (np.hypot(X - cx_, Y - cy_) > 5.5) & (Z < rz + hh - 14 * T.vn2(np.arctan2(Y - cy_, X - cx_) * 3, Z * 0, 1, 40 + k_)), st)
        S.cyl(cx_, cy_, rz - 2, rz + 2, 9, sd)
    S.fill_fn((x - 34, y - 30, rz - 2, x - 10, y - 6, rz + 74),
              lambda X, Y, Z: ((np.abs(X - x + 22) > 9) | (np.abs(Y - y + 18) > 9)) & (Z < rz + 74 - 30 * (T.vn2(X, Y, 4, 44) > .5)), st)
    for (ax_, ay_) in ((x + 10, y - 16), (x + 26, y - 16)):
        S.fill_fn((ax_ - 6, ay_ - 3, rz - 2, ax_ + 6, ay_ + 3, rz + 44),
                  lambda X, Y, Z, ax_=ax_: ~((np.abs(X - ax_) < 3.5) & (Z < rz + 30 + 3.5 * np.sqrt(np.clip(1 - ((X - ax_) / 3.5) ** 2, 0, 1)))), st)
        S.box(ax_ - 3, ay_ - .5, rz + 2, ax_ + 3, ay_ + .5, rz + 30, S.mat('blueglow', T.glow('#80C0FF', 1.6), block=False, outline=False))
        S.light(ax_, ay_ + 8, rz + 16, '#5AA0FF', 1.8, 110, 3)
    S.light(x, y + 8, rz + 2, '#5AA0FF', 1.4, 130, 3)
    for k_ in range(16):
        S.ell(x + rnd.uniform(-60, 60), y + rnd.uniform(-50, 50), rz, rnd.uniform(2, 5), rnd.uniform(2, 4), 2.5, sd)
    for k_ in range(6):                                                  # steps down from the plateau toward the road
        S.box(x - 62 - k_ * 5, y + 26, rz - k_ * 5 - 5, x - 56 - k_ * 5, y + 40, rz - k_ * 5, st)
    DETAIL['ruins'] = (x - 70, y + 34, rz - 30)
    # ------------------------------------------------------------------ the Fallen Shrine
    sx_, sy_ = Rg(*SHRINE_UV); sz_ = ground(sx_, sy_) or 24
    S.box(sx_ - 16, sy_ - 12, sz_, sx_ + 16, sy_ + 12, sz_ + 2, st)
    for (ax_, h_) in ((sx_ - 10, 40), (sx_ + 10, 28)):
        S.box(ax_ - 3, sy_ - 3, sz_, ax_ + 3, sy_ + 3, sz_ + h_, st)
    S.fill_fn((sx_ - 14, sy_ - 3, sz_ + 30, sx_ + 2, sy_ + 3, sz_ + 46),
              lambda X, Y, Z: (np.abs(np.hypot(X - sx_, Z - sz_ - 30) - 10) < 3) & (X < sx_ + 1), st)
    for k_ in range(5): S.ell(sx_ + rnd.uniform(-20, 22), sy_ + rnd.uniform(-14, 16), sz_, rnd.uniform(2, 4), rnd.uniform(2, 3), 2, st)
    S.box(sx_ - 3, sy_ + 6, sz_ + 2, sx_ + 3, sy_ + 10, sz_ + 6, st); S.cyl(sx_, sy_ + 8, sz_ + 6, sz_ + 22, 2.2, m(S, 'statue'))
    S.ell(sx_, sy_ + 8, sz_ + 24, 2.4, 2.4, 2.4, m(S, 'statue'))
    for (dx, dy) in ((-6, 12), (6, 12), (0, 14)):
        S.box(sx_ + dx - .6, sy_ + dy - .6, sz_ + 2, sx_ + dx + .6, sy_ + dy + .6, sz_ + 5, m(S, 'wax'))
    S.light(sx_, sy_ + 14, sz_ + 6, '#FFC070', 1.4, 70, 2)
    DETAIL['shrine'] = (sx_ + 12, sy_ + 16, sz_)
    # ------------------------------------------------------------------ gothic ruins in the marsh, a ruined arch in the woods
    def ruin_arch(u, vv, h_, w_=10, axis='x', seed=0):
        x, y = Rg(u, vv); z0 = ground(x, y) or 14
        rr = random.Random(seed)
        def f(X, Y, Z):
            t = (X - x) if axis == 'x' else (Y - y); s = (Y - y) if axis == 'x' else (X - x)
            half = w_ / 2; zs = z0 + h_ * .55
            op = (np.abs(t) < half) & ((Z < zs) | (np.abs(t) < half * np.sqrt(np.clip(1 - ((Z - zs) / (h_ * .3)) ** 2, 0, 1))))
            body = (np.abs(t) < half + 5) & (np.abs(s) < 3) & (Z < z0 + h_ - (h_ * .35) * (T.vn2(t, s, 5, seed) > .55) * (t > 0))
            return body & ~op
        S.fill_fn((x - w_ - 8, y - w_ - 8, z0 - 2, x + w_ + 8, y + w_ + 8, z0 + h_ + 2), f, sd)
        for k_ in range(4): S.ell(x + rr.uniform(-16, 16), y + rr.uniform(-16, 16), z0, rr.uniform(2, 4), rr.uniform(2, 3), 2, sd)
    ruin_arch(1440, 728, 62, 12, 'x', 1); ruin_arch(1468, 742, 48, 10, 'y', 2); ruin_arch(1586, 756, 56, 12, 'x', 3)
    ruin_arch(1618, 772, 36, 9, 'y', 4); ruin_arch(530, 622, 30, 8, 'x', 5); ruin_arch(1500, 356, 40, 10, 'x', 6)
    # ------------------------------------------------------------------ torches along the roads
    for (u, vv) in ((735, 252), (822, 206), (880, 188), (800, 340), (940, 350), (1080, 352), (1160, 342), (1250, 278), (1110, 136),
                    (1212, 112), (720, 480), (812, 528), (640, 456), (960, 536), (1250, 536), (774, 650), (620, 680), (880, 716),
                    (1040, 756), (380, 500), (470, 700), (1018, 92), (1470, 246)):
        x, y = Rg(u, vv); i, j = int(x // v), int(y // v)
        if not (0 <= i < nx and 0 <= j < ny) or water[i, j]: continue
        x += 9; y -= 9; zz = ground(x, y)
        S.box(x - 1, y - 1, zz, x + 1, y + 1, zz + 14, m(S, 'darkwood')); S.box(x - 1.5, y - 1.5, zz + 14, x + 1.5, y + 1.5, zz + 18, S.mat('torchflame', T.glow('#FFB040', 1.8), block=False, outline=False))
        S.light(x, y, zz + 18, '#FF9A40', 2.1, 120, 2)
    # ------------------------------------------------------------------ farms: Greenholt and the Old Mill
    fieldmask = np.zeros((nx, ny), bool)
    S.mat('furrow', furrow_tex()); S.mat('furrow2', furrow_tex('#3E3020', '#6A6430', 3, 'y')); S.mat('furrow3', furrow_tex('#33281C', '#2E4424', 5, 'x'))
    def field(u, vv, fw, fd, fm_):
        c_ = Rg(u, vv); x0_, y0_, x1_, y1_ = c_[0] - fw / 2, c_[1] - fd / 2, c_[0] + fw / 2, c_[1] + fd / 2
        msk = (Xw > x0_) & (Xw < x1_) & (Yw > y0_) & (Yw < y1_) & ~water & ~rdmask
        fieldmask[msk] = True
        S.g[ii[msk], jj[msk], zv[msk] - 1] = m(S, fm_)
        for (a0, b0, a1, b1) in ((x0_, y0_, x1_, y0_), (x0_, y1_, x1_, y1_), (x0_, y0_, x0_, y1_), (x1_, y0_, x1_, y1_)):
            n_ = int(max(abs(a1 - a0), abs(b1 - b0)) // 8) + 1
            for t_ in np.linspace(0, 1, n_):
                px_, py_ = a0 + (a1 - a0) * t_, b0 + (b1 - b0) * t_; i_, j_ = int(px_ // v), int(py_ // v)
                if 0 <= i_ < nx and 0 <= j_ < ny and not water[i_, j_]:
                    zz_ = zv[i_, j_] * v; S.box(px_ - 1, py_ - 1, zz_, px_ + 1, py_ + 1, zz_ + 8, m(S, 'darkwood'))
    for (u, vv, fw, fd, fm_) in ((780, 712, 60, 44, 'furrow'), (872, 754, 56, 40, 'furrow2'), (700, 730, 50, 40, 'furrow3'),
                                 (900, 690, 46, 36, 'furrow'), (620, 616, 44, 34, 'furrow2'), (560, 270, 40, 30, 'furrow3'), (640, 312, 40, 28, 'furrow')):
        field(u, vv, fw, fd, fm_)
    def windmill(u, vv, ang0=.4):
        wm = Rg(u, vv); wz = ground(*wm) or 24
        S.cone(wm[0], wm[1], wz, wz + 46, 11, 7, m(S, 'plaster')); S.cone(wm[0], wm[1], wz + 46, wz + 60, 9, 1, S.mat('w_millroof', T.roof('#3A2C22')))
        hub = (wm[0], wm[1] + 9, wz + 44)
        for ang in (ang0, ang0 + math.pi / 2, ang0 + math.pi, ang0 + 3 * math.pi / 2):
            ex_, ez_ = hub[0] + math.cos(ang) * 34, hub[2] + math.sin(ang) * 34
            S.fill_fn((min(hub[0], ex_) - 6, hub[1] - 1, min(hub[2], ez_) - 6, max(hub[0], ex_) + 6, hub[1] + 2, max(hub[2], ez_) + 6),
                      lambda X, Y, Z, ang=ang: (np.abs(-(X - hub[0]) * math.sin(ang) + (Z - hub[2]) * math.cos(ang)) < 3.5) & (((X - hub[0]) * math.cos(ang) + (Z - hub[2]) * math.sin(ang)) > 3) & (((X - hub[0]) * math.cos(ang) + (Z - hub[2]) * math.sin(ang)) < 34), m(S, 'linen'))
            S.fill_fn((min(hub[0], ex_) - 2, hub[1] - 1, min(hub[2], ez_) - 2, max(hub[0], ex_) + 2, hub[1] + 3, max(hub[2], ez_) + 2),
                      lambda X, Y, Z, ang=ang: (np.abs(-(X - hub[0]) * math.sin(ang) + (Z - hub[2]) * math.cos(ang)) < 1) & (((X - hub[0]) * math.cos(ang) + (Z - hub[2]) * math.sin(ang)) > 0) & (((X - hub[0]) * math.cos(ang) + (Z - hub[2]) * math.sin(ang)) < 35), m(S, 'darkwood'))
        S.box(wm[0] - 2, wm[1] + 6, wz + 10, wm[0] + 2, wm[1] + 11, wz + 18, m(S, 'glass_lit')); S.light(wm[0], wm[1] + 18, wz + 14, '#FFB060', 1.2, 80, 2)
        return (wm[0], wm[1], wz)
    DETAIL['mill'] = windmill(*OLD_MILL_UV)
    DETAIL['greenholt_mill'] = windmill(*MILL_UV, ang0=.9)
    gh = Rg(680, 668)
    for k_, (dx, dy, w_, d_, c_) in enumerate(((-30, -20, 26, 20, '#5A2E24'), (10, -34, 24, 18, '#6A3226'), (16, 4, 22, 18, '#4A3A2A'), (-46, 14, 20, 16, '#5A2E24'))):
        b_ = (gh[0] + dx, gh[1] + dy, gh[0] + dx + w_, gh[1] + dy + d_)
        if k_ == 2: wmb.hut(S, b_, ground(*gh) or 24, SMOKE)
        else: wmb.house(S, b_, ground(*gh) or 24, 'x', c_, 'mstone', 'mtudor1', f'w_g{k_}', SMOKE, h1=12, h2=10)
    barn = Rg(920, 722); bz_ = ground(*barn) or 24
    S.box(barn[0] - 18, barn[1] - 12, bz_, barn[0] + 18, barn[1] + 12, bz_ + 20, m(S, 'pine_plank'))
    roof(S, barn[0] - 18, barn[1] - 12, barn[0] + 18, barn[1] + 12, bz_ + 20, 'w_barn', '#4A2A20', 'gable', 'x', slope=.9, oh=2, thick=3, wall=m(S, 'pine_plank'))
    for k_ in range(6): S.ell(barn[0] + 24 + (k_ % 3) * 7, barn[1] - 6 + (k_ // 3) * 8, bz_ + 3, 4, 4, 3.5, m(S, 'straw'))
    DETAIL['greenholt'] = (gh[0] + 20, gh[1] + 30, ground(*gh) or 24)
    # ------------------------------------------------------------------ dock, camp, watchtower, marsh boat, Frostcrown cairn
    dk0, dk1 = Rg(996, 352), R(1000, 322, 14)
    L_ = math.dist(dk0, dk1); ux_, uy_ = (dk1[0] - dk0[0]) / L_, (dk1[1] - dk0[1]) / L_
    for t_ in np.arange(0, L_, 3):
        S.box(dk0[0] + ux_ * t_ - 5, dk0[1] + uy_ * t_ - 5, 18, dk0[0] + ux_ * t_ + 5, dk0[1] + uy_ * t_ + 5, 20, m(S, 'pine_plank'))
        if int(t_) % 18 == 0: S.box(dk0[0] + ux_ * t_ - 6, dk0[1] + uy_ * t_ - 6, 10, dk0[0] + ux_ * t_ - 4, dk0[1] + uy_ * t_ - 4, 22, m(S, 'darkwood'))
    def boat(x, y, ang, L=18, Wd=7, z=12):
        ca, sa = math.cos(ang), math.sin(ang)
        S.fill_fn((x - L, y - L, z, x + L, y + L, z + 6), lambda X, Y, Z: (((((X - x) * ca + (Y - y) * sa) / (L / 2)) ** 2 + ((-(X - x) * sa + (Y - y) * ca) / (Wd / 2)) ** 2) < 1) & ((Z < z + 2) | ((((X - x) * ca + (Y - y) * sa) / (L / 2)) ** 2 + ((-(X - x) * sa + (Y - y) * ca) / (Wd / 2)) ** 2 > .55)), m(S, 'oak'))
    boat(dk1[0] - 12, dk1[1] + 14, math.atan2(uy_, ux_)); boat(dk1[0] + 14, dk1[1] + 4, math.atan2(uy_, ux_))
    S.box(dk1[0] - 1, dk1[1] - 1, 20, dk1[0] + 1, dk1[1] + 1, 34, m(S, 'darkwood')); S.box(dk1[0] - 2, dk1[1] - 2, 34, dk1[0] + 2, dk1[1] + 2, 38, m(S, 'lamp_glass'))
    S.light(dk1[0], dk1[1], 36, '#FFB060', 1.6, 100, 2)
    DETAIL['dock'] = (dk1[0], dk1[1], 20)
    bt = R(1482, 804, 12); boat(bt[0], bt[1], .9, L=30, Wd=10)
    cp = Rg(*CAMP_UV); cz_ = ground(*cp) or 30
    for (dx, dy, cl) in ((-16, -10, 'linen'), (12, -16, 'redcloth')):
        tx_, ty_ = cp[0] + dx, cp[1] + dy
        S.fill_fn((tx_ - 10, ty_ - 8, cz_, tx_ + 10, ty_ + 8, cz_ + 12), lambda X, Y, Z, tx_=tx_, ty_=ty_: np.abs(Y - ty_) < 8 - (Z - cz_) * .66, m(S, cl))
    S.cyl(cp[0], cp[1] + 6, cz_, cz_ + 2, 4, m(S, 'ash')); S.box(cp[0] - 1.5, cp[1] + 4.5, cz_ + 2, cp[0] + 1.5, cp[1] + 7.5, cz_ + 7, m(S, 'torchflame'))
    S.light(cp[0], cp[1] + 6, cz_ + 6, '#FF8A30', 2.2, 130, 3)
    for dxy in ((-8, 6), (8, 8)): S.cylx(cp[0] + dxy[0] - 5, cp[0] + dxy[0] + 5, cp[1] + 6 + dxy[1], cz_ + 2, 1.6, m(S, 'oak'))
    DETAIL['camp'] = (cp[0], cp[1], cz_)
    rt = Rg(*TOWER_UV); rz_ = ground(*rt) or 80
    S.fill_fn((rt[0] - 18, rt[1] - 18, rz_, rt[0] + 18, rt[1] + 18, rz_ + 64), lambda X, Y, Z: (np.abs(np.hypot(X - rt[0], Y - rt[1]) - 13) < 3.5) & (Z < rz_ + 32 + 28 * T.vn2(X, Y, 6, 9) * (np.arctan2(Y - rt[1], X - rt[0]) > -1)), m(S, 'ashlar_dark'))
    for k_ in range(8): S.ell(rt[0] + rnd.uniform(-30, 30), rt[1] + rnd.uniform(-30, 30), rz_, rnd.uniform(3, 6), rnd.uniform(3, 5), 3, m(S, 'ashlar_dark'))
    DETAIL['ruin'] = (rt[0], rt[1], rz_ + 40)
    fc = Rg(*FROST_UV); fz = ground(*fc) or 30
    for k_ in range(5): S.ell(fc[0] + 10, fc[1] - 10, fz + k_ * 4, 6 - k_, 6 - k_, 2.5, m(S, 'rock'))
    S.box(fc[0] + 2, fc[1] - 16, fz, fc[0] + 4, fc[1] - 14, fz + 16, m(S, 'darkwood')); S.box(fc[0] + 1.5, fc[1] - 16.5, fz + 16, fc[0] + 4.5, fc[1] - 13.5, fz + 20, m(S, 'torchflame'))
    S.light(fc[0] + 3, fc[1] - 15, fz + 20, '#FF9A40', 1.8, 100, 2)
    DETAIL['frost'] = (fc[0], fc[1], fz)
    DETAIL['iron'] = (*Rg(812, 528), ground(*Rg(812, 528)) or 24)
    # ------------------------------------------------------------------ falls
    falls = S.mat('falls', T.stripes('#9AB0C4', '#5A7890', 3, 'x'), outline=False)
    foam = S.mat('foam', T.solid('#C4D0DA', .1), outline=False)
    for (uv, hi_, lo_, wdt) in FALLS:
        fx, fy = R(uv[0], uv[1], hi_)
        # the slab faces the viewer: across the flow, which runs toward +x+y on screen-left
        for riv in RIVERS:
            if riv[2] == lo_ and math.dist(riv[0][0], uv) < 2:
                nxt = R(riv[0][1][0], riv[0][1][1], lo_); break
        else:
            nxt = R(POOL[0], POOL[1], lo_)
        dx_, dy_ = nxt[0] - fx, nxt[1] - fy; dl = math.hypot(dx_, dy_); dx_, dy_ = dx_ / dl, dy_ / dl
        S.fill_fn((fx - wdt, fy - wdt, lo_ - 2, fx + wdt, fy + wdt, hi_ + 1),
                  lambda X, Y, Z: (np.abs((X - fx) * dx_ + (Y - fy) * dy_ - 3) < 3) & (np.abs(-(X - fx) * dy_ + (Y - fy) * dx_) < wdt / 2 + 2 * T.vn2(X, Z, 3, 7)), falls)
        for k_ in range(8):
            S.ell(fx + dx_ * 10 + rnd.uniform(-wdt / 2, wdt / 2) * -dy_, fy + dy_ * 10 + rnd.uniform(-wdt / 2, wdt / 2) * dx_, lo_ + 1, 5, 5, 2.5, foam)
    # ------------------------------------------------------------------ forest
    def stamp_pine(h, r, seed):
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
    pines = [stamp_pine(rnd.uniform(24, 40), rnd.uniform(6, 9), i) for i in range(8)]
    rounds = [stamp_round(rnd.uniform(20, 30), rnd.uniform(7, 11), i) for i in range(8)]
    clearing = water | rdmask | road_cs | sq | ndi.binary_dilation(water, iterations=3 * D2) | (H > 170) | (slope > 1.2) | ndi.binary_dilation(fieldmask, iterations=4 * D2)
    clearing |= (tn > .45) & (H > 64)
    clearing |= frost_zone & (H > 90)
    meadow = (T.fbm2(Xw, Yw, 46, 26, 3) > .6) & ~marsh & ~clearing
    clearing |= town_area & (np.abs(Xw - AC[0]) < 104) & (np.abs(Yw - AC[1]) < 84)
    clearing |= (Xw > gw[0] - 20) & (Xw < stairs_foot[0] + 10) & (Yw > gw[1] - 20) & (Yw < gw[3] + 20)
    clearing |= np.hypot(Xw - mh[0], Yw - mh[1]) < 80
    clearing |= np.hypot(Xw - kc[0], Yw - kc[1]) < 44
    clearing |= np.hypot(Xw - rp[0], Yw - rp[1]) < 76
    clearing |= np.hypot(Xw - gh[0], Yw - gh[1]) < 64
    clearing |= np.hypot(Xw - sx_, Yw - sy_) < 30
    clearing |= np.hypot(Xw - cp[0], Yw - cp[1]) < 30
    for key in ('mill', 'greenholt_mill'): clearing |= np.hypot(Xw - DETAIL[key][0], Yw - DETAIL[key][1]) < 44
    clearing |= np.hypot(Xw - barn[0], Yw - barn[1]) < 40
    clearing |= marsh & (marsh_soft > .6)
    clearing = ndi.binary_dilation(clearing, iterations=2 * D2)
    meadow &= ~clearing
    clearing |= meadow
    bark = m(S, 'bark')
    cnt = 0
    for gx in np.arange(0, WX, 12):
        for gy in np.arange(0, WY, 12):
            x = gx + rnd.uniform(-5, 5); y = gy + rnd.uniform(-5, 5)
            i, j = int(x // v), int(y // v)
            if not (2 <= i < nx - 8 and 2 <= j < ny - 8) or (clearing[i, j] and not (meadow[i, j] and rnd.random() < .06)) or beyond[max(0, i - 6 * D2):i + 7 * D2, max(0, j - 6 * D2):j + 7 * D2].any(): continue
            sx2, sy2 = toscreen(x, y, H[i, j])
            if not (-60 < sx2 < CW + 60 and -200 < sy2 < CH + 60): continue
            if H[i, j] > 110 and rnd.random() < .55: continue
            z0 = zv[i, j]
            if rnd.random() < .6 or H[i, j] > 60:
                st_ = pines[rnd.randrange(8)]; mm = m(S, 'pine'); tk = None
            else:
                st_, tk = rounds[rnd.randrange(8)]; mm = m(S, 'leaf_aut' if rnd.random() < .1 else rnd.choice(('leaf', 'leaf2')))
            a_, b_, c_ = st_.shape; r0 = a_ // 2
            a0, b0 = i - r0, j - r0
            if a0 < 0 or b0 < 0 or a0 + a_ > nx or b0 + b_ > ny or z0 + c_ >= nz: continue
            sub = S.g[a0:a0 + a_, b0:b0 + b_, z0:z0 + c_]
            sub[st_ & (sub == 0)] = mm
            if tk is not None: sub[tk] = bark
            cnt += 1
    print('trees', cnt)
    # dead trees: around Morlaine, in the marsh, by the ruins
    def dead_tree(x, y, hgt, seed):
        z0 = ground(x, y)
        if z0 is None: return
        rr = random.Random(seed); bk = m(S, 'bark')
        S.box(x - 1.5, y - 1.5, z0, x + 1.5, y + 1.5, z0 + hgt, bk)
        for b_ in range(5):
            a_ = rr.uniform(0, 6.28); zb = z0 + hgt * rr.uniform(.45, .95); ln = hgt * rr.uniform(.25, .5); up = rr.uniform(.3, .9)
            for t_ in np.linspace(0, ln, int(ln)):
                S.box(x + math.cos(a_) * t_ - 1, y + math.sin(a_) * t_ - 1, zb + up * t_ - 1, x + math.cos(a_) * t_ + 1, y + math.sin(a_) * t_ + 1, zb + up * t_ + 1, bk)
    for k_ in range(14):
        a_ = rnd.uniform(0, 6.28); r_ = rnd.uniform(90, 170); dead_tree(mh[0] + math.cos(a_) * r_, mh[1] + math.sin(a_) * r_, rnd.uniform(26, 40), k_)
    mi, mj = np.where(marsh & ~water & (marsh_soft > .5))
    for k_ in np.random.default_rng(5).choice(len(mi), 34, replace=False):
        dead_tree(mi[k_] * v, mj[k_] * v, rnd.uniform(18, 34), 100 + int(k_))
    for k_ in range(8):
        a_ = rnd.uniform(0, 6.28); r_ = rnd.uniform(80, 120); dead_tree(rp[0] + math.cos(a_) * r_, rp[1] + math.sin(a_) * r_, rnd.uniform(20, 30), 300 + k_)
    # boulders
    for k_ in range(200):
        x, y = rnd.uniform(0, WX), rnd.uniform(0, WY); i_, j_ = int(x // v), int(y // v)
        if water[i_, j_] or rdmask[i_, j_] or sq[i_, j_] or beyond[i_, j_] or town_area[i_, j_]: continue
        sx2, sy2 = toscreen(x, y, H[i_, j_])
        if not (0 < sx2 < CW and 0 < sy2 < CH): continue
        rr_ = rnd.uniform(3, 8); S.ell(x, y, zv[i_, j_] * v, rr_, rr_ * rnd.uniform(.7, 1.1), rr_ * .7, m(S, rnd.choice(('rock', 'rock_dark'))))
    # reeds and lily pads
    reed = S.mat('reed', T.leaves('#3A4626', '#5A6436', '#1C2414'), outline=False)
    edge = ndi.binary_dilation(water, iterations=2 * D2) & ~water & ~rdmask
    ei, ej = np.where(edge)
    pick = np.random.default_rng(3).random(len(ei)) < .35 / D2
    for i_, j_ in zip(ei[pick], ej[pick]):
        h_ = (2 + (i_ * 7 + j_ * 3) % 3) * D2; S.g[i_, j_, zv[i_, j_]:zv[i_, j_] + h_] = reed
    wi, wj = np.where(water & (wl == 12) & ndi.binary_dilation(~water, iterations=4 * D2) & ~ndi.binary_dilation(~water, iterations=D2))
    pad = S.mat('lily', T.leaves('#2E4A26', '#4A6A36', '#18281A'), outline=False)
    for k_ in np.random.default_rng(4).choice(len(wi), 220, replace=False):
        S.g[wi[k_], wj[k_], 12:13] = pad
        if D2 > 1: S.g[wi[k_] + 1, wj[k_], 12] = pad; S.g[wi[k_], wj[k_] + 1, 12] = pad; S.g[wi[k_] + 1, wj[k_] + 1, 12] = pad
    # ------------------------------------------------------------------ light: stormy night
    S.sun((.25, .62, .74), '#8CA2D4', .85, soft=.06)
    S.ambient('#2E3548', 1., sky=.75, ao=.75)
    anchors = dict(AC=AC, cc=(cc[0], cc[1], PZ), gw=gw, gate=gate, mh=(mh[0], mh[1], mz), kc=kc, rp=rp)
    return S, anchors, H, water, WL


def sky_and_mist(img, depth):
    a = np.array(img).astype(np.float32)
    H_, W_ = a.shape[:2]
    ys, xs = np.mgrid[0:H_, 0:W_]
    bay = B4[ys % 4, xs % 4]
    xf, yf = xs.astype(np.float32), ys.astype(np.float32)
    t = ys / 420
    sky = np.array([12, 14, 22]) * (1 - t[..., None]) + np.array([40, 44, 58]) * t[..., None]
    mx, my, mr = MOON
    dm = np.hypot(xs - mx, ys - my)
    glow = np.clip(1 - dm / 260, 0, 1) ** 2
    sky += np.array([70, 80, 104]) * (np.floor(glow * 6 + bay) / 6)[..., None] * .6
    cl = T.fbm2(xf, yf * 2.4, 150, 21, 4)
    cq = np.floor(np.clip((cl - .42) * 2.2, 0, 1) * 4 + bay) / 4
    rim = np.clip(1 - dm / 340, 0, 1)
    sky = sky * (1 - cq[..., None] * .45) + (np.array([30, 32, 42]) + np.array([90, 100, 120]) * rim[..., None]) * cq[..., None] * .45
    moon = dm < mr
    craters = T.vn2(xf, yf, 5, 31) > .62
    sky[moon] = np.where(craters[moon][:, None], [176, 184, 196], [214, 220, 228])
    over = moon & (cq > .5)
    sky[over] = sky[over] * .55 + np.array([60, 64, 80]) * .45
    empty = a[..., 3] == 0
    a[empty, :3] = sky[empty]; a[..., 3] = 255
    d = depth.astype(np.float32); d[d <= 0] = d[d > 0].min()
    f = np.clip((2380 - d) / 1400, 0, 1) ** 1.2 * .6
    fq = np.floor(f * 8 + bay) / 8
    haze = np.array([54, 62, 82])
    a[..., :3] = np.where(empty[..., None], a[..., :3], a[..., :3] * (1 - fq[..., None]) + haze * fq[..., None])
    def mist(cx, cy, rx, ry, k, col=(96, 104, 122)):
        g = np.clip(1 - (((xs - cx) / rx) ** 2 + ((ys - cy) / ry) ** 2), 0, 1) * (.55 + .45 * T.fbm2(xf, yf, 40, int(cx) % 97))
        q = np.floor(g * k * 6 + bay) / 6
        a[..., :3] = a[..., :3] * (1 - q[..., None] * .5) + np.array(col) * q[..., None] * .5
    for (cx, cy, rx, ry, k) in ((1860, 220, 260, 110, .75), (1800, 520, 220, 120, .7), (1900, 820, 140, 120, .55), (1560, 140, 220, 60, .5),
                                (1500, 420, 180, 50, .45), (120, 180, 260, 60, .55), (60, 560, 160, 90, .6), (80, 900, 200, 80, .5),
                                (980, 30, 260, 40, .4), (420, 120, 220, 36, .35), (700, 430, 200, 26, .3),
                                (1200, 640, 160, 30, .3), (250, 300, 240, 40, .4)):
        mist(cx, cy, rx, ry, k)
    return a


def overlays(a, S, matbuf):
    H_, W_ = a.shape[:2]
    ys, xs = np.mgrid[0:H_, 0:W_]
    bay = B4[ys % 4, xs % 4]
    wmask = matbuf == S.byname.get('water')
    def streak(cx, y0, y1, w, col, k):
        x0_, x1_ = int(max(0, cx - w)), int(min(W_, cx + w + 1))
        for y in range(int(max(0, y0)), int(min(H_, y1))):
            jit = int(3 * math.sin(y * .9 + cx))
            for x in range(x0_ + jit, x1_ + jit):
                if 0 <= x < W_ and wmask[y, x] and ((x + y) % 2 == 0 or abs(x - cx - jit) < w * .4):
                    fall = 1 - (y - y0) / max(1, y1 - y0)
                    a[y, x, :3] = a[y, x, :3] + np.array(col) * k * fall
    for l in S.lights:
        sx, sy = toscreen(l[0], l[1], 12)
        if not (0 <= sx < W_ and 0 <= sy < H_): continue
        near = wmask[int(max(0, sy - 30)):int(min(H_, sy + 60)), int(max(0, sx - 6)):int(min(W_, sx + 6))]
        if near.any():
            c = np.array(l[3:6]) / max(l[3:6]) * 255
            streak(sx, sy, sy + 46, 2.5, c, .45)
    rng = np.random.default_rng(9)
    for (x, y, z) in SMOKE:
        sx, sy = toscreen(x, y, z)
        for k in range(9):
            px_, py_ = sx + k * 4 + rng.uniform(-2, 2), sy - 6 - k * 9; r = 4 + k * 1.6
            x0_, x1_, y0_, y1_ = int(max(0, px_ - r)), int(min(W_, px_ + r)), int(max(0, py_ - r)), int(min(H_, py_ + r))
            if x1_ <= x0_ or y1_ <= y0_: continue
            yy, xx = np.mgrid[y0_:y1_, x0_:x1_]
            g = np.clip(1 - np.hypot(xx - px_, yy - py_) / r, 0, 1) * (1 - k / 10) * .55
            q = np.floor(g * 4 + B4[yy % 4, xx % 4]) / 4
            a[y0_:y1_, x0_:x1_, :3] = a[y0_:y1_, x0_:x1_, :3] * (1 - q[..., None]) + np.array([92, 96, 108]) * q[..., None]
    mh = DETAIL.get('morlaine')
    if mh:
        sx, sy = toscreen(*mh)
        for k in range(16):
            ang = rng.uniform(0, 6.28); rr = rng.uniform(30, 120)
            bx_, by_ = int(sx + math.cos(ang) * rr), int(sy - 60 + math.sin(ang) * rr * .5)
            for (dx, dy) in ((0, 0), (-1, -1), (1, -1), (-2, -1), (2, -1), (-3, 0), (3, 0)):
                if 0 <= by_ + dy < H_ and 0 <= bx_ + dx < W_: a[by_ + dy, bx_ + dx, :3] = (8, 6, 10)
        r = 150
        x0_, x1_, y0_, y1_ = int(max(0, sx - r)), int(min(W_, sx + r)), int(max(0, sy - 40 - r / 2)), int(min(H_, sy + 60))
        yy, xx = np.mgrid[y0_:y1_, x0_:x1_]
        g = np.clip(1 - np.hypot((xx - sx) / r, (yy - sy - 10) / (r * .45)), 0, 1) ** 1.5 * .35
        q = np.floor(g * 5 + B4[yy % 4, xx % 4]) / 5
        a[y0_:y1_, x0_:x1_, :3] = a[y0_:y1_, x0_:x1_, :3] * (1 - q[..., None]) + np.array([110, 24, 22]) * q[..., None]
    for l in S.lights:
        sx, sy = toscreen(*l[:3]); r = 16 if l[6] < 130 else 26
        x0_, x1_, y0_, y1_ = int(max(0, sx - r)), int(min(W_, sx + r)), int(max(0, sy - r)), int(min(H_, sy + r))
        if x1_ <= x0_ or y1_ <= y0_: continue
        yy, xx = np.mgrid[y0_:y1_, x0_:x1_]
        g = np.clip(1 - np.hypot(xx - sx, yy - sy) / r, 0, 1) ** 2 * .8
        gq = np.floor(g * 5 + B4[yy % 4, xx % 4]) / 5
        a[y0_:y1_, x0_:x1_, :3] += np.array(l[3:6]) / max(l[3:6]) * 255 * gq[..., None] * .6
    v = np.clip(1.15 - (((xs - W_ / 2) / (W_ * .7)) ** 2 + ((ys - H_ / 2) / (H_ * .74)) ** 2), .66, 1)
    a[..., :3] *= (np.floor(v * 10 + bay) / 10)[..., None]
    return a


def render(S, raw_path):
    S.render(raw_path, exposure=1.0, shafts=0, levels=8, band=180, crop=(CY0, CY0 + CH))
    im = Image.open(raw_path).crop((CX0, 0, CX0 + CW, CH))
    dep = S.depth[:, CX0:CX0 + CW]
    mb = S.matbuf[:, CX0:CX0 + CW]
    im2 = Image.new('RGBA', im.size, (0, 0, 0, 0)); im2.alpha_composite(im)
    arr = sky_and_mist(im2, dep)
    arr = overlays(arr, S, mb)
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8)).convert('RGB'), mb


if __name__ == '__main__':
    import sys
    out = sys.argv[1] if len(sys.argv) > 1 else '.'
    t = time.time(); S, anchors, Hf, water, WL = build(); print('built', round(time.time() - t), 'lights', len(S.lights))
    t = time.time(); img, mb = render(S, f'{out}/world_raw.png'); print('render', round(time.time() - t))
    img.save(f'{out}/world_map_expanded.png')
