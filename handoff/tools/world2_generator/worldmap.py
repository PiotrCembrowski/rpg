"""World map of THE ASHEN VOW: layout from the user's painted reference, Ashford (the town map) placed before Saint Jude's Church.
Lit voxel diorama, rendered at 1920x1080."""
import math, random, json, time
import numpy as np
from PIL import Image
from scipy import ndimage as ndi
from vox import Scene, hx, B4
import tex as T
import props as Pp
from props import m
from town2 import roof, poly_dist
import town2

WX = WY = 2048; NZ = 440; VS = 1
CX0, CY0, CW, CH = 1088, 927, 1920, 1080
K = 1920 / 1344


def R(u, v, z=24):
    sx = CX0 + u * K; sy = CY0 + v * K
    a = sx - 2048; b = sy - 440 + z
    return (b + a / 2, b - a / 2)


def toscreen(x, y, z):
    return x - y + 2048 - CX0, (x + y) / 2 - z + 440 - CY0


def rock_tex(c='#6A6660'):
    C = T.col(c)
    def f(x, y, z, fc, sx, sy):
        n = T.vn3(x, y, z, 6, 1) * .6 + T.vn3(x, y, z, 2, 2) * .4
        strata = (np.sin(z * .45 + T.vn2(x, y, 20, 3) * 6) > .75)
        base = C[None] * (.7 + .5 * n[:, None])
        base = np.where(strata[:, None], base * .72, base)
        return base * np.where((fc == 2)[:, None], 1.1, np.where((fc == 0)[:, None], .95, .82))
    return f


def snow_tex():
    def f(x, y, z, fc, sx, sy):
        n = T.vn2(x + z, y, 5, 4)
        c = T.col('#AEB6C6')[None] * (.86 + .2 * n[:, None])
        return np.where((fc != 2)[:, None], c * .85, c)
    return f


def calm_water():
    def f(x, y, z, fc, sx, sy):
        n = T.fbm2(x, y, 40, 3)
        c = T.col('#2A4A64')[None] * (.82 + .3 * n[:, None])
        rip = (np.sin(x * .35 + y * .12 + T.vn2(x, y, 30, 4) * 8) > .96) & (T.h(np.floor(x / 3), np.floor(y / 2), 5) > .5)
        return np.where(rip[:, None], c * 1.5 + .05, c)
    return f


SMOKE = []
DETAIL = {}


def furrow_tex(a='#3A2C1E', b='#4A5A2A', w=4, axis='x'):
    A_, B_ = T.col(a), T.col(b)
    def f(x, y, z, fc, sx, sy):
        u = y if axis == 'x' else x
        st = (np.floor(u / w) % 2)[:, None]
        n = T.vn2(x, y, 6, 3)[:, None]
        return (A_[None] * (1 - st) + B_[None] * st) * (.8 + .35 * n)
    return f


def build():
    S = Scene(WX, WY, NZ, vs=VS)
    town2.mats(S); rnd = random.Random(7); v = VS; D2 = int(round(2 / v))
    import wmb; wmb.mats(S)
    S.mat('rock', rock_tex('#5C5852')); S.mat('rock_dark', rock_tex('#45413D')); S.mat('snow', snow_tex())
    S.mat('gravel', T.dirt('#6A625A', .12, pebbles=.08)); S.mat('statue', T.ashlar('#8A8680', '#4A4844', bh=20)); S.mat('glass_green', T.window_lit('#70C060', '#1A2014', 1.0))
    S.byname.pop('grass', None); S.byname.pop('water', None)
    from vox import Mat
    for nm, tx_ in (('grass', T.grass('#3A5232', .3, dry='#5A5A34', flowers=.0)), ('water', calm_water()),
                    ('leaf', T.leaves('#2A4424', '#46683A', '#14220F')), ('leaf2', T.leaves('#243C28', '#3E5E42', '#101C12')),
                    ('pine', T.leaves('#1C3424', '#30523A', '#0C1A10')), ('leaf_aut', T.leaves('#6A4A22', '#9A7034', '#3A2410'))):
        i_ = len(S.mats); S.mats.append(Mat(i_, nm, tx_)); S.byname[nm] = i_
    nx, ny, nz = S.nx, S.ny, S.nz
    Xw, Yw = np.meshgrid((np.arange(nx) + .5) * v, (np.arange(ny) + .5) * v, indexing='ij')
    # ------------------------------------------------------------------ height field
    H = np.full((nx, ny), 24., np.float32)
    H += (T.fbm2(Xw, Yw, 90, 1) - .5) * 10
    # mountains rise toward the back of the map (small ground-screen v), with a valley where the upper river comes from
    vg = ((Xw + Yw) / 2 - 24 + 440 - CY0) / K
    ug = (Xw - Yw + 2048 - CX0) / K
    ridge = 1 - np.abs(2 * T.fbm2(Xw, Yw, 55, 5, 4) - 1)
    tl = np.clip((300 - vg) / 135, 0, 1)
    valley = 1 - .8 * np.exp(-((ug - 635) / 105) ** 2)
    amp = np.interp(ug, [-100, 300, 560, 760, 900, 1100, 1450], [250, 270, 250, 230, 160, 120, 140])
    Hm = 24 + (tl ** 1.2) * amp * (.42 + .75 * ridge) * valley
    H = np.maximum(H, Hm)
    beyond = vg < 150 - 30 * T.vn2(Xw, Yw, 40, 12)          # nothing behind the ridge: open sky
    # church plateau
    pc = R(215, 385, 64)
    e = ((Xw - pc[0]) / 190) ** 2 + ((Yw - pc[1]) / 140) ** 2 + .25 * T.vn2(Xw, Yw, 30, 6)
    H = np.where(e < 1, np.maximum(H, 64), np.where(e < 1.35, np.maximum(H, 64 - (e - 1) / .35 * 40 + 6 * T.vn2(Xw, Yw, 6, 2)), H))
    # hollow ridge plateau (right)
    hr = R(1260, 235, 84)
    e2 = ((Xw - hr[0]) / 430) ** 2 + ((Yw - hr[1]) / 230) ** 2 + .3 * T.vn2(Xw, Yw, 40, 7)
    H = np.where(e2 < 1, np.maximum(H, 84 + 20 * T.fbm2(Xw, Yw, 60, 8)), np.where(e2 < 1.3, np.maximum(H, 84 - (e2 - 1) / .3 * 60 + 10 * T.vn2(Xw, Yw, 5, 3)), H))
    # ------------------------------------------------------------------ water: lake, upper river, outflow
    lake_ref = [(720, 380), (790, 362), (880, 360), (960, 352), (1060, 352), (1140, 365), (1190, 400), (1205, 470), (1195, 540), (1165, 600), (1110, 640),
                (1010, 655), (900, 660), (800, 650), (735, 620), (712, 570), (722, 500), (715, 440)]
    from matplotlib.path import Path as MPath
    lp = MPath([R(u, vv, 12) for u, vv in lake_ref])
    pts = np.stack([Xw.ravel(), Yw.ravel()], 1)
    lake = lp.contains_points(pts).reshape(nx, ny)
    lake = ndi.binary_opening(lake, iterations=2 * D2)
    jit = T.vn2(Xw, Yw, 16, 9) > .5
    lake = (lake | (ndi.binary_dilation(lake, iterations=4 * D2) & jit)) & ~(ndi.binary_erosion(~lake, iterations=0) & False)
    up_river = [R(u, vv, 14) for u, vv in [(625, 150), (612, 200), (585, 240), (565, 275), (595, 305), (655, 322), (725, 332), (795, 345), (870, 348)]]
    # Ashford (the town map) scaled into the world: centre of the town core at ref (430, 545)
    F = 6.0
    AC = R(425, 560, 24)
    def A(xm, ym): return (AC[0] + (xm - 67) * F, AC[1] + (ym - 18) * F)
    def Am(pts): return [A(*p) for p in pts]
    def town_poly(orig_pts):       # town-map polyline (orig px) -> world
        out = []
        for p in orig_pts:
            wx, wy = town2.O(*p); out.append(A(wx / 32 - town2.OXm, wy / 32 - town2.OYm))
        return out
    T_riv = town_poly([(110, 168), (185, 200), (293, 247), (360, 293), (427, 327), (493, 360), (560, 397), (603, 420), (643, 453), (700, 490), (760, 520), (830, 540), (880, 565), (980, 615), (1080, 655), (1160, 690), (1230, 720), (1330, 765)])
    out_river = [R(700, 640, 12), R(700, 688, 12), R(660, 712, 12)] + T_riv[::-1][:1]
    rv1 = poly_dist(Xw, Yw, up_river); rv2 = poly_dist(Xw, Yw, out_river); rv3 = poly_dist(Xw, Yw, T_riv)
    rw1 = 22 + 18 * np.clip((Xw + Yw - 1600) / 600, 0, 1)
    river = (rv1 < rw1 + 6 * T.vn2(Xw, Yw, 14, 3)) | (rv2 < 16 + 4 * T.vn2(Xw, Yw, 14, 4)) | (rv3 < 10 + 3 * T.vn2(Xw, Yw, 14, 5))
    water = lake | river
    H = np.where(water, 12, H)
    shore = ndi.binary_dilation(water, iterations=4 * D2) & ~water
    H = np.where(shore & (H < 40), np.minimum(H, 20), H)
    # ------------------------------------------------------------------ town ground (flatten)
    tb = (A(28, -18), A(104, 52))
    town_area = (Xw > tb[0][0]) & (Xw < tb[1][0]) & (Yw > tb[0][1]) & (Yw < tb[1][1])
    H = np.where(town_area & ~water & (H < 60), 24, H)
    # ------------------------------------------------------------------ fill columns
    zv = np.clip((H / v).astype(int), 1, nz - 1)
    slope = np.hypot(*np.gradient(H, v))
    zi = np.arange(nz)[None, None, :]
    S.g[:] = 0
    rk = m(S, 'rock')
    for k_ in range(int(zv.max())): S.g[:, :, k_][zv > k_] = rk
    top = np.full((nx, ny), m(S, 'grass'), np.uint8)
    top[(slope > .9) | (H > 150 + 30 * T.vn2(Xw, Yw, 30, 2))] = m(S, 'rock')
    top[(slope > 1.6)] = m(S, 'rock_dark')
    snow = (H > 235 + 40 * T.vn2(Xw, Yw, 25, 3)) & (slope < 1.8)
    top[snow] = m(S, 'snow')
    top[shore & (H < 30)] = m(S, 'gravel')
    ii, jj = np.indices((nx, ny))
    S.g[ii, jj, zv - 1] = top
    for d_ in range(2, 2 + D2): S.g[ii[snow], jj[snow], np.clip(zv[snow] - d_, 0, None)] = m(S, 'snow')
    S.g[water, :] = 0
    S.g[water, :int(12 / v)] = m(S, 'water')
    S.g[beyond, :] = 0
    # ------------------------------------------------------------------ roads
    roads = {
        'whisper': [R(560, 470), R(620, 425), R(690, 392), R(760, 365), R(800, 352)],
        'east': [R(930, 318, 30), R(965, 302, 40)],
        'shadowed': [R(965, 302, 40), R(930, 255, 50), R(885, 218, 60), R(905, 180, 70), R(950, 150, 80), R(965, 110, 90), R(990, 60, 100)],
        'ridge': [R(965, 302, 40), R(1040, 285, 70), R(1120, 262, 84), R(1200, 236, 90), R(1280, 205, 95), R(1400, 175, 100)],
        'lakeside': [R(560, 600), R(625, 615), R(675, 650), R(700, 690, 14), R(760, 712), R(850, 722), R(960, 726), R(1080, 712), R(1180, 672), R(1250, 610), R(1275, 520), R(1262, 440), R(1230, 370), R(1170, 300, 84)],
        'church': [R(470, 500), R(400, 470), R(350, 452, 40), R(310, 440, 64), R(250, 420, 64)],
    }
    rdmask = np.zeros((nx, ny), bool)
    for k, p in roads.items():
        rdmask |= poly_dist(Xw, Yw, p) < (12 if k != 'church' else 9) + 3 * T.vn2(Xw, Yw, 10, 11)
    rdmask &= ~water
    S.g[ii[rdmask], jj[rdmask], zv[rdmask] - 1] = m(S, 'road')
    # ------------------------------------------------------------------ Ashford in miniature (same layout as the town map)
    rd_town = {
        'R_tl': [(150, 122), (233, 160), (300, 190), (400, 240), (480, 276), (500, 283)],
        'R_hall': [(500, 283), (560, 312), (615, 342), (650, 372), (655, 392)],
        'R_low': [(650, 395), (760, 430), (860, 470), (960, 512), (1035, 550), (1120, 590), (1200, 628), (1300, 678), (1420, 735)],
        'R_br': [(650, 395), (630, 415), (612, 432), (598, 452), (592, 480), (600, 512), (625, 535), (660, 548), (700, 556)],
        'R_up': [(500, 283), (560, 282), (620, 280), (660, 277), (700, 266), (760, 250), (815, 247), (880, 262), (930, 285), (1000, 302), (1100, 345), (1200, 393), (1300, 445), (1400, 493), (1560, 575)]}
    tr = np.zeros((nx, ny), bool)
    for k, p in rd_town.items():
        tr |= poly_dist(Xw, Yw, town_poly(p)) < 9
    tr &= ~water
    S.g[ii[tr], jj[tr], zv[tr] - 1] = m(S, 'road')
    # square (flagstones): same polygon rule as the town map
    xm = (Xw - AC[0]) / F + 67; ym = (Yw - AC[1]) / F + 18
    yf = 17.9 - (xm - 38.7) * .127
    sq = ((((xm > 34) & (xm < 51.5) & (ym > 11) & (ym < yf)) | ((xm > 50.5) & (xm < 92) & (ym < yf) & (ym > -12.5))) & ~((xm > 34) & (xm < 51) & (ym < 11.5) & (ym > -3)) & ~((xm > 84) & (ym > yf - 2.5)))
    S.mat('flag_w', T.flagstone('#8C8880', '#3A3834', s=8, var=.12, worn=.1))
    S.g[ii[sq], jj[sq], zv[sq] - 1] = m(S, 'flag_w')
    G0 = 24
    def bx(x0m, y0m, x1m, y1m):
        a = A(x0m, y0m); b = A(x1m, y1m); return a[0], a[1], b[0], b[1]
    def lit_windows(b, face, n, z0, rows=1, dz=16):
        x0, y0, x1, y1 = b
        for r_ in range(rows):
            for i in range(n):
                t = (i + .5) / n
                if face == 'y': xx = x0 + (x1 - x0) * t; S.box(xx - 2, y1 - 2, z0 + r_ * dz, xx + 2, y1, z0 + r_ * dz + 6, m(S, 'glass_lit'))
                else: yy = y0 + (y1 - y0) * t; S.box(x1 - 2, yy - 2, z0 + r_ * dz, x1, yy + 2, z0 + r_ * dz + 6, m(S, 'glass_lit'))
    zt = wmb.town_hall(S, bx(35.5, -1.8, 50.5, 11.8), G0, SMOKE)
    for k_, (bb, c_, lo, up_, ridge_) in enumerate(((bx(64.6, 1.6, 74.9, 9.7), '#6A3226', 'mstone', 'mtudor2', 'x'), (bx(55.7, -11, 64.5, -4.5), '#6E3428', 'mstone', 'mtudor1', 'x'),
                                                    (bx(66.5, -11, 75.5, -3), '#2E3446', 'mplaster', 'mtudor2', 'y'))):
        bb = (bb[0], bb[1], bb[2] - 2, bb[3] - 2)
        wmb.house(S, bb, G0, ridge_, c_, lo, up_, f'w_h{k_}', SMOKE, sign=(k_ == 0))
    wmb.market(S, bx(56, 2.2, 64.4, 9.2), G0, SMOKE)
    wmb.hut(S, bx(50.3, 18.6, 57.2, 24), G0, SMOKE)
    wmb.chapel_small(S, bx(37.5, 36.3, 48.7, 46.3), G0)
    gb = bx(63.7, 27, 88.5, 48)
    S.box(gb[0], gb[1], G0 - 2, gb[2], gb[3], G0, m(S, 'grass_dark'))
    for x in np.arange(gb[0], gb[2], 4):
        for yy in (gb[1], gb[3] - 2): S.box(x, yy, G0, x + 2, yy + 2, G0 + 6, m(S, 'iron'))
    for y in np.arange(gb[1], gb[3], 4):
        for xx in (gb[0], gb[2] - 2): S.box(xx, y, G0, xx + 2, y + 2, G0 + 6, m(S, 'iron'))
    wmb.graveyard_dressing(S, gb, None, G0, [], random.Random(11))
    pk = bx(84.2, -10.6, 99.8, 2.4); S.box(pk[0], pk[1], G0 - 2, pk[2], pk[3], G0, m(S, 'grass'))
    S.box(pk[0], (pk[1] + pk[3]) / 2 - 4, G0 - 2, pk[2], (pk[1] + pk[3]) / 2 + 4, G0, m(S, 'flag')); S.box((pk[0] + pk[2]) / 2 - 4, pk[1], G0 - 2, (pk[0] + pk[2]) / 2 + 4, pk[3], G0, m(S, 'flag'))
    S.box((pk[0] + pk[2]) / 2 - 3, (pk[1] + pk[3]) / 2 - 3, G0, (pk[0] + pk[2]) / 2 + 3, (pk[1] + pk[3]) / 2 + 3, G0 + 12, m(S, 'statue') if 'statue' in S.byname else m(S, 'ashlar'))
    for (pa_, pb_, bw_) in (((470, 195), (625, 255), 3.0), ((1097, 550), (1237, 613), 2.6)):
        p1, p2 = town_poly([pa_])[0], town_poly([pb_])[0]
        cxp, cyp = (p1[0] + p2[0]) / 2, (p1[1] + p2[1]) / 2; a_ = math.dist(p1, p2) / 2; ang = math.atan2(p2[1] - p1[1], p2[0] - p1[0])
        ca, sa = math.cos(ang), math.sin(ang)
        uu = (Xw - cxp) * ca + (Yw - cyp) * sa; ww = -(Xw - cxp) * sa + (Yw - cyp) * ca
        pmask = (uu / a_) ** 2 + (ww / (bw_ * F)) ** 2 < 1
        S.g[pmask, :] = 0; S.g[pmask, :int(12 / v)] = m(S, 'water')
    # town lamps and wooden bridge on the town road
    for p in ((656, 370), (807, 402), (1030, 515), (1182, 460), (1265, 430), (704, 535), (579, 515), (950, 470)):
        q = town_poly([p])[0]; S.box(q[0] - 1, q[1] - 1, G0, q[0] + 1, q[1] + 1, G0 + 12, m(S, 'iron')); S.box(q[0] - 2, q[1] - 2, G0 + 12, q[0] + 2, q[1] + 2, G0 + 16, m(S, 'lamp_glass'))
        S.light(q[0], q[1], G0 + 14, '#FFB060', 1.7, 100, 2)
    for p in town_poly([(612, 432), (598, 452)]):
        S.box(p[0] - 10, p[1] - 10, 12, p[0] + 10, p[1] + 10, 26, m(S, 'pine_plank'))
    # ------------------------------------------------------------------ Saint Jude's Church & graveyard on the plateau
    cc = R(170, 330, 64)
    PZ = 64
    tw = wmb.saint_jude(S, cc, PZ, rnd)
    S.light(tw[2] + 14, (tw[1] + tw[3]) / 2, PZ + 16, '#FFB060', 1.5, 110, 3)
    # graveyard walls around the church grounds, gate, stairs down toward Ashford
    gw = (cc[0] - 120, cc[1] - 80, cc[0] + 130, cc[1] + 110)
    wall = m(S, 'ashlar')
    for (a0, b0, a1, b1) in ((gw[0], gw[1], gw[2], gw[1] + 4), (gw[0], gw[3] - 4, gw[2], gw[3]), (gw[0], gw[1], gw[0] + 4, gw[3]), (gw[2] - 4, gw[1], gw[2], gw[3])):
        S.box(a0, b0, PZ, a1, b1, PZ + 10, wall); S.box(a0 - 1, b0 - 1, PZ + 10, a1 + 1, b1 + 1, PZ + 12, m(S, 'ashlar_dark'))
    for x in np.arange(gw[0], gw[2], 30): S.box(x - 2, gw[3] - 5, PZ, x + 3, gw[3] + 1, PZ + 15, m(S, 'ashlar_dark'))
    gate = (gw[2] - 4, cc[1] + 60)
    S.box(gate[0] - 2, gate[1] - 14, PZ, gate[0] + 6, gate[1] + 14, PZ + 12, 0)
    for dy in (-16, 12): S.box(gate[0] - 2, gate[1] + dy, PZ, gate[0] + 6, gate[1] + dy + 6, PZ + 22, m(S, 'ashlar_dark'))
    for x in np.arange(gate[1] - 10, gate[1] + 10, 3): S.box(gate[0] + 1, x, PZ, gate[0] + 2, x + 1, PZ + 16, m(S, 'iron'))
    for i in range(10):
        S.box(gate[0] + 4 + i * 4, gate[1] - 10, 24, gate[0] + 8 + i * 4, gate[1] + 10, PZ - i * 4, m(S, 'ashlar'))
    wmb.graveyard_dressing(S, gw, cc, PZ, [(cc[0] - 56, cc[1] - 26, tw[2] + 6, cc[1] + 32)], rnd)
    S.box(gw[0] + 8, cc[1] + 34, PZ - 1, gate[0], cc[1] + 44, PZ, m(S, 'road'))
    # ------------------------------------------------------------------ Stonebridge Crossing (arched stone bridge)
    p0, p1 = R(798, 352, 30), R(932, 318, 30)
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
    # small wooden bridge on the lakeside road
    q = R(698, 688, 14)
    S.box(q[0] - 16, q[1] - 8, 16, q[0] + 16, q[1] + 8, 20, m(S, 'pine_plank'))
    for yy in (q[1] - 9, q[1] + 7): S.box(q[0] - 16, yy, 20, q[0] + 16, yy + 2, 26, m(S, 'darkwood'))
    # ------------------------------------------------------------------ Morlaine House on the Hollow Ridge (main quest)
    mh = R(1150, 255, 96)
    mz = int(H[int(mh[0] // v), int(mh[1] // v)]) if 0 <= mh[0] < WX and 0 <= mh[1] < WY else 96
    wmb.morlaine(S, mh, mz, rnd)
    # ------------------------------------------------------------------ torches along the roads
    for (u, vv, z) in ((620, 425, 24), (700, 390, 24), (765, 360, 26), (690, 632, 24), (735, 700, 24), (880, 722, 24), (1010, 724, 24), (1205, 655, 24),
                       (1270, 520, 24), (995, 296, 40), (920, 250, 50), (1080, 274, 84), (1235, 380, 40), (540, 610, 24), (380, 468, 30)):
        x, y = R(u, vv, z); i, j = int(x // v), int(y // v)
        if not (0 <= i < nx and 0 <= j < ny) or water[i, j]: continue
        zz = int(zv[i, j] * v)
        S.box(x - 1, y - 1, zz, x + 1, y + 1, zz + 14, m(S, 'darkwood')); S.box(x - 1.5, y - 1.5, zz + 14, x + 1.5, y + 1.5, zz + 18, S.mat('torchflame', T.glow('#FFB040', 1.8), block=False, outline=False))
        S.light(x, y, zz + 18, '#FF9A40', 2.1, 120, 2)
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
    pines = [stamp_pine(rnd.uniform(26, 42), rnd.uniform(7, 10), i) for i in range(8)]
    rounds = [stamp_round(rnd.uniform(22, 32), rnd.uniform(8, 12), i) for i in range(8)]
    # farm fields with fences + a windmill west of Ashford
    fieldmask = np.zeros((nx, ny), bool)
    S.mat('furrow', furrow_tex()); S.mat('furrow2', furrow_tex('#3E3020', '#6A6430', 3, 'y')); S.mat('furrow3', furrow_tex('#33281C', '#2E4424', 5, 'x'))
    for k_, (u, vv, fw, fd, fm_) in enumerate(((115, 650, 80, 54, 'furrow'), (205, 700, 62, 46, 'furrow2'), (70, 735, 66, 44, 'furrow3'), (240, 615, 54, 36, 'furrow'), (160, 760, 58, 40, 'furrow2'))):
        c_ = R(u, vv); x0_, y0_, x1_, y1_ = c_[0] - fw / 2, c_[1] - fd / 2, c_[0] + fw / 2, c_[1] + fd / 2
        msk = (Xw > x0_) & (Xw < x1_) & (Yw > y0_) & (Yw < y1_) & ~water & ~rdmask
        fieldmask |= msk
        S.g[ii[msk], jj[msk], zv[msk] - 1] = m(S, fm_)
        for (a0, b0, a1, b1) in ((x0_, y0_, x1_, y0_), (x0_, y1_, x1_, y1_), (x0_, y0_, x0_, y1_), (x1_, y0_, x1_, y1_)):
            n_ = int(max(abs(a1 - a0), abs(b1 - b0)) // 8) + 1
            for t_ in np.linspace(0, 1, n_):
                px_, py_ = a0 + (a1 - a0) * t_, b0 + (b1 - b0) * t_; i_, j_ = int(px_ // v), int(py_ // v)
                if 0 <= i_ < nx and 0 <= j_ < ny and not water[i_, j_]:
                    zz_ = zv[i_, j_] * v; S.box(px_ - 1, py_ - 1, zz_, px_ + 1, py_ + 1, zz_ + 8, m(S, 'darkwood'))
            S.fill_fn((min(a0, a1) - 1, min(b0, b1) - 1, 24, max(a0, a1) + 1, max(b0, b1) + 1, 40),
                      lambda X, Y, Z, a0=a0, b0=b0, a1=a1, b1=b1: (np.abs(Z - 24 - 5) < 1) & (np.abs((X - a0) * (b1 - b0) - (Y - b0) * (a1 - a0)) < 1.5 * max(abs(a1 - a0), abs(b1 - b0))), m(S, 'oak'))
    wm = R(165, 610); wz = 24
    S.cone(wm[0], wm[1], wz, wz + 46, 11, 7, m(S, 'plaster')); S.cone(wm[0], wm[1], wz + 46, wz + 60, 9, 1, S.mat('w_millroof', T.roof('#3A2C22')))
    hub = (wm[0], wm[1] + 9, wz + 44)
    for ang in (.4, .4 + math.pi / 2, .4 + math.pi, .4 + 3 * math.pi / 2):
        ex_, ez_ = hub[0] + math.cos(ang) * 34, hub[2] + math.sin(ang) * 34
        S.fill_fn((min(hub[0], ex_) - 6, hub[1] - 1, min(hub[2], ez_) - 6, max(hub[0], ex_) + 6, hub[1] + 2, max(hub[2], ez_) + 6),
                  lambda X, Y, Z, ang=ang: (np.abs(-(X - hub[0]) * math.sin(ang) + (Z - hub[2]) * math.cos(ang)) < 3.5) & (((X - hub[0]) * math.cos(ang) + (Z - hub[2]) * math.sin(ang)) > 3) & (((X - hub[0]) * math.cos(ang) + (Z - hub[2]) * math.sin(ang)) < 34), m(S, 'linen'))
        S.fill_fn((min(hub[0], ex_) - 2, hub[1] - 1, min(hub[2], ez_) - 2, max(hub[0], ex_) + 2, hub[1] + 3, max(hub[2], ez_) + 2),
                  lambda X, Y, Z, ang=ang: (np.abs(-(X - hub[0]) * math.sin(ang) + (Z - hub[2]) * math.cos(ang)) < 1) & (((X - hub[0]) * math.cos(ang) + (Z - hub[2]) * math.sin(ang)) > 0) & (((X - hub[0]) * math.cos(ang) + (Z - hub[2]) * math.sin(ang)) < 35), m(S, 'darkwood'))
    S.box(wm[0] - 2, wm[1] + 6, wz + 10, wm[0] + 2, wm[1] + 11, wz + 18, m(S, 'glass_lit')); S.light(wm[0], wm[1] + 18, wz + 14, '#FFB060', 1.2, 80, 2)
    barn = R(245, 680); S.box(barn[0] - 18, barn[1] - 12, 24, barn[0] + 18, barn[1] + 12, 44, m(S, 'pine_plank'))
    roof(S, barn[0] - 18, barn[1] - 12, barn[0] + 18, barn[1] + 12, 44, 'w_barn', '#4A2A20', 'gable', 'x', slope=.9, oh=2, thick=3, wall=m(S, 'pine_plank'))
    for k_ in range(6): S.ell(barn[0] + 24 + (k_ % 3) * 7, barn[1] - 6 + (k_ // 3) * 8, 27, 4, 4, 3.5, m(S, 'straw'))
    clearing = water | rdmask | tr | sq | ndi.binary_dilation(water, iterations=3 * D2) | (H > 190) | (slope > 1.2) | ndi.binary_dilation(fieldmask, iterations=4 * D2)
    clearing |= np.hypot(Xw - wm[0], Yw - wm[1]) < 50
    clearing |= np.hypot(Xw - barn[0], Yw - barn[1]) < 50
    clearing |= town_area & ~((xm < 30) | (xm > 102) | (ym < -16) | (ym > 50))
    cg = ((Xw > gw[0] - 20) & (Xw < gw[2] + 30) & (Yw > gw[1] - 20) & (Yw < gw[3] + 20)); clearing |= cg
    clearing |= np.hypot(Xw - mh[0], Yw - mh[1]) < 70
    clearing = ndi.binary_dilation(clearing, iterations=2 * D2)
    bark = m(S, 'bark')
    cnt = 0
    spacing = 13
    for gx in np.arange(0, WX, spacing):
        for gy in np.arange(0, WY, spacing):
            x = gx + rnd.uniform(-5, 5); y = gy + rnd.uniform(-5, 5)
            i, j = int(x // v), int(y // v)
            if not (2 <= i < nx - 8 and 2 <= j < ny - 8) or clearing[i, j] or beyond[max(0, i - 6 * D2):i + 7 * D2, max(0, j - 6 * D2):j + 7 * D2].any(): continue
            sx_, sy_ = toscreen(x, y, H[i, j])
            if not (-60 < sx_ < CW + 60 and -200 < sy_ < CH + 60): continue
            if H[i, j] > 120 and rnd.random() < .5: continue
            z0 = zv[i, j]
            if rnd.random() < .55 or H[i, j] > 70:
                st = pines[rnd.randrange(8)]; mm = m(S, 'pine'); tk = None
            else:
                st, tk = rounds[rnd.randrange(8)]; mm = m(S, 'leaf_aut' if rnd.random() < .08 else rnd.choice(('leaf', 'leaf2')))
            sx, sy, sz = st.shape; r0 = sx // 2
            a0, b0 = i - r0, j - r0
            if a0 < 0 or b0 < 0 or a0 + sx > nx or b0 + sy > ny or z0 + sz >= nz: continue
            sub = S.g[a0:a0 + sx, b0:b0 + sy, z0:z0 + sz]
            sub[st & (sub == 0)] = mm
            if tk is not None: sub[tk] = bark
            cnt += 1
    # a few lone trees in the meadows and town edges
    for (u, vv) in ((520, 520), (600, 560), (480, 640), (640, 500), (360, 560), (560, 660), (300, 600), (650, 455), (430, 430)):
        x, y = R(u, vv); i, j = int(x // v), int(y // v)
        if clearing[i, j] and not (water[i, j] or rdmask[i, j] or tr[i, j] or sq[i, j]):
            st, tk = rounds[rnd.randrange(8)]; sx, sy, sz = st.shape; r0 = sx // 2; z0 = zv[i, j]
            sub = S.g[i - r0:i - r0 + sx, j - r0:j - r0 + sy, z0:z0 + sz]; sub[st & (sub == 0)] = m(S, rnd.choice(('leaf', 'leaf_aut'))); sub[tk] = bark
    print('trees', cnt)
    # rocks in the lake
    for (u, vv, r_) in ((1100, 440, 8), (1185, 560, 10), (1210, 590, 7), (760, 660, 6), (1150, 420, 5), (850, 380, 6)):
        x, y = R(u, vv, 14); S.ell(x, y, 14, r_, r_ * .8, r_ * .7, m(S, 'rock'))
    # ------------------------------------------------------------------ extra details
    def ground(x, y):
        i_, j_ = int(x // v), int(y // v)
        if not (0 <= i_ < nx and 0 <= j_ < ny): return None
        return int(zv[i_, j_] * v)
    # dead trees (bare, crooked) near Morlaine, the graveyard and scattered in the woods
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
        a_ = rnd.uniform(0, 6.28); r_ = rnd.uniform(80, 170); dead_tree(mh[0] + math.cos(a_) * r_, mh[1] + math.sin(a_) * r_, rnd.uniform(26, 40), k_)
    for (u, vv) in ((60, 320), (330, 300), (395, 410), (1230, 420), (1310, 380), (1020, 250), (1170, 340), (760, 720), (930, 740), (1330, 600), (470, 360), (40, 470)):
        x, y = R(u, vv, 40 if vv < 420 else 24); dead_tree(x, y, rnd.uniform(24, 36), int(u * vv))
    # boulders
    for k_ in range(160):
        x, y = rnd.uniform(0, WX), rnd.uniform(0, WY); i_, j_ = int(x // v), int(y // v)
        if water[i_, j_] or rdmask[i_, j_] or tr[i_, j_] or sq[i_, j_] or beyond[i_, j_] or town_area[i_, j_]: continue
        sx_, sy_ = toscreen(x, y, H[i_, j_])
        if not (0 < sx_ < CW and 0 < sy_ < CH): continue
        rr_ = rnd.uniform(3, 8); S.ell(x, y, zv[i_, j_] * v, rr_, rr_ * rnd.uniform(.7, 1.1), rr_ * .7, m(S, rnd.choice(('rock', 'rock_dark'))))
    # reeds along the shores, lily pads
    reed = S.mat('reed', T.leaves('#3A4626', '#5A6436', '#1C2414'), outline=False)
    edge = ndi.binary_dilation(water, iterations=2 * D2) & ~water & ~rdmask & ~tr
    ei, ej = np.where(edge)
    pick = np.random.default_rng(3).random(len(ei)) < .35 / D2
    for i_, j_ in zip(ei[pick], ej[pick]):
        h_ = (2 + (i_ * 7 + j_ * 3) % 3) * D2; S.g[i_, j_, zv[i_, j_]:zv[i_, j_] + h_] = reed
    wi, wj = np.where(water & ndi.binary_dilation(~water, iterations=4 * D2) & ~ndi.binary_dilation(~water, iterations=D2))
    pad = S.mat('lily', T.leaves('#2E4A26', '#4A6A36', '#18281A'), outline=False)
    for k_ in np.random.default_rng(4).choice(len(wi), 160, replace=False):
        S.g[wi[k_], wj[k_], int(12 / v):int(12 / v) + 1] = pad
        if D2 > 1: S.g[wi[k_] + 1, wj[k_], int(12 / v)] = pad; S.g[wi[k_], wj[k_] + 1, int(12 / v)] = pad; S.g[wi[k_] + 1, wj[k_] + 1, int(12 / v)] = pad
    # waterfall where the river leaves the gorge
    wf = up_river[0]; i_, j_ = int(wf[0] // v), int(wf[1] // v)
    falls = S.mat('falls', T.stripes('#9AB0C4', '#5A7890', 3, 'x'), outline=False)
    top_ = int(np.percentile(H[max(0, i_ - 14):i_ + 14, max(0, j_ - 14):j_ + 14], 60))
    S.fill_fn((wf[0] - 24, wf[1] - 24, 12, wf[0] + 24, wf[1] + 24, min(top_, 300)), lambda X, Y, Z: (np.abs((X - wf[0]) - (Y - wf[1])) < 18) & (np.abs((X - wf[0]) + (Y - wf[1]) + 10) < 5), falls)
    for k_ in range(10): S.ell(wf[0] + rnd.uniform(-14, 14) + 14, wf[1] + rnd.uniform(-14, 14) + 14, 13, 6, 6, 3, S.mat('foam', T.solid('#C4D0DA', .1), outline=False))
    # dock and boats on the west shore of the lake, a boat out on the water
    dk0, dk1 = R(712, 545, 14), R(790, 560, 14)
    L_ = math.dist(dk0, dk1); ux_, uy_ = (dk1[0] - dk0[0]) / L_, (dk1[1] - dk0[1]) / L_
    for t_ in np.arange(0, L_, 3):
        S.box(dk0[0] + ux_ * t_ - 5, dk0[1] + uy_ * t_ - 5, 18, dk0[0] + ux_ * t_ + 5, dk0[1] + uy_ * t_ + 5, 20, m(S, 'pine_plank'))
        if int(t_) % 18 == 0: S.box(dk0[0] + ux_ * t_ - 6, dk0[1] + uy_ * t_ - 6, 10, dk0[0] + ux_ * t_ - 4, dk0[1] + uy_ * t_ - 4, 22, m(S, 'darkwood'))
    def boat(x, y, ang, L=18, Wd=7):
        ca, sa = math.cos(ang), math.sin(ang)
        S.fill_fn((x - L, y - L, 12, x + L, y + L, 18), lambda X, Y, Z: (((((X - x) * ca + (Y - y) * sa) / (L / 2)) ** 2 + ((-(X - x) * sa + (Y - y) * ca) / (Wd / 2)) ** 2) < 1) & ((Z < 14) | ((((X - x) * ca + (Y - y) * sa) / (L / 2)) ** 2 + ((-(X - x) * sa + (Y - y) * ca) / (Wd / 2)) ** 2 > .55)), m(S, 'oak'))
    boat(dk1[0] - 12, dk1[1] + 14, math.atan2(uy_, ux_)); boat(dk1[0] - 30, dk1[1] - 14, math.atan2(uy_, ux_)); boat(*R(1010, 470, 12), .5)
    S.box(dk1[0] - 1, dk1[1] - 1, 20, dk1[0] + 1, dk1[1] + 1, 34, m(S, 'darkwood')); S.box(dk1[0] - 2, dk1[1] - 2, 34, dk1[0] + 2, dk1[1] + 2, 38, m(S, 'lamp_glass'))
    S.light(dk1[0], dk1[1], 36, '#FFB060', 1.6, 100, 2)
    # traveller's camp by Stonebridge: tents and a campfire
    cp = R(1000, 330, 40); cz_ = ground(*cp) or 40
    for (dx, dy, cl) in ((-16, -10, 'linen'), (12, -16, 'redcloth')):
        tx_, ty_ = cp[0] + dx, cp[1] + dy
        S.fill_fn((tx_ - 10, ty_ - 8, cz_, tx_ + 10, ty_ + 8, cz_ + 12), lambda X, Y, Z, tx_=tx_, ty_=ty_: np.abs(Y - ty_) < 8 - (Z - cz_) * .66, m(S, cl))
    S.cyl(cp[0], cp[1] + 6, cz_, cz_ + 2, 4, m(S, 'ash')); S.box(cp[0] - 1.5, cp[1] + 4.5, cz_ + 2, cp[0] + 1.5, cp[1] + 7.5, cz_ + 7, m(S, 'torchflame'))
    S.light(cp[0], cp[1] + 6, cz_ + 6, '#FF8A30', 2.2, 130, 3)
    for dxy in ((-8, 6), (8, 8)): S.cylx(cp[0] + dxy[0] - 5, cp[0] + dxy[0] + 5, cp[1] + 6 + dxy[1], cz_ + 2, 1.6, m(S, 'oak'))
    # wayside shrines (stone post with a cross and a candle) at junctions
    for (u, vv, z) in ((560, 470, 24), (965, 302, 40), (690, 640, 24), (1230, 380, 40)):
        x, y = R(u, vv, z); z0 = ground(x + 12, y)
        if z0 is None: continue
        S.box(x + 10, y - 2, z0, x + 14, y + 2, z0 + 14, m(S, 'ashlar')); S.box(x + 11, y - .5, z0 + 14, x + 13, y + .5, z0 + 24, m(S, 'bone')); S.box(x + 11, y - 4, z0 + 19, x + 13, y + 4, z0 + 21, m(S, 'bone'))
        S.light(x + 12, y + 4, z0 + 10, '#FFC070', .9, 50, 2)
    # ruined watchtower on the eastern forest hill
    rt = R(1335, 330, 60); rz = ground(*rt) or 60
    S.fill_fn((rt[0] - 18, rt[1] - 18, rz, rt[0] + 18, rt[1] + 18, rz + 60), lambda X, Y, Z: (np.abs(np.hypot(X - rt[0], Y - rt[1]) - 13) < 3.5) & (Z < rz + 30 + 28 * T.vn2(X, Y, 6, 9) * (np.arctan2(Y - rt[1], X - rt[0]) > -1)), m(S, 'ashlar_dark'))
    for k_ in range(8): S.ell(rt[0] + rnd.uniform(-30, 30), rt[1] + rnd.uniform(-30, 30), rz, rnd.uniform(3, 6), rnd.uniform(3, 5), 3, m(S, 'ashlar_dark'))
    for k_ in range(5):
        a_ = k_ * 1.25; S.box(rt[0] + 34 * math.cos(a_) - 3, rt[1] + 34 * math.sin(a_) - 2, rz, rt[0] + 34 * math.cos(a_) + 3, rt[1] + 34 * math.sin(a_) + 2, rz + rnd.uniform(14, 24), m(S, 'rock_dark'))
    DETAIL['ruin'] = (rt[0], rt[1], rz + 40); DETAIL['camp'] = (cp[0], cp[1], cz_); DETAIL['dock'] = (dk1[0], dk1[1], 20); DETAIL['mill'] = (wm[0], wm[1], 24)
    # ------------------------------------------------------------------ light: stormy night
    S.sun((.25, .62, .74), '#8CA2D4', .85, soft=.06)
    S.ambient('#2E3548', 1., sky=.75, ao=.75)
    anchors = {
        'Ashford': A(60, 20), 'Saint Jude': (cc[0], cc[1], PZ + 40), 'Whispering': R(690, 392), 'Stonebridge': R(865, 335, 40),
        'Lake': R(960, 500, 12), 'Lakeside': R(800, 712), 'Shadowed': R(900, 200, 60), 'Splitwood': R(980, 80, 100), 'Ridge': R(1180, 240, 90), 'Morlaine': (mh[0], mh[1], mz + 60),
        'player': A(48, 15),
    }
    return S, anchors, H


MOON = (1735, 58, 24)


def sky_and_mist(img, depth):
    a = np.array(img).astype(np.float32)
    H_, W_ = a.shape[:2]
    ys, xs = np.mgrid[0:H_, 0:W_]
    bay = B4[ys % 4, xs % 4]
    xf, yf = xs.astype(np.float32), ys.astype(np.float32)
    # night sky: deep storm gradient, moon glow, dithered cloud banks lit at their edges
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
    # aerial perspective: far = small depth; night haze
    d = depth.astype(np.float32); d[d <= 0] = d[d > 0].min()
    f = np.clip((2300 - d) / 1400, 0, 1) ** 1.2 * .6
    fq = np.floor(f * 8 + bay) / 8
    haze = np.array([54, 62, 82])
    a[..., :3] = np.where(empty[..., None], a[..., :3], a[..., :3] * (1 - fq[..., None]) + haze * fq[..., None])
    # mist banks (dithered, cold)
    def mist(cx, cy, rx, ry, k, col=(96, 104, 122)):
        g = np.clip(1 - (((xs - cx) / rx) ** 2 + ((ys - cy) / ry) ** 2), 0, 1) * (.55 + .45 * T.fbm2(xf, yf, 40, int(cx) % 97))
        q = np.floor(g * k * 6 + bay) / 6
        a[..., :3] = a[..., :3] * (1 - q[..., None] * .5) + np.array(col) * q[..., None] * .5
    for (cx, cy, rx, ry, k) in ((870, 370, 260, 60, .6), (180, 380, 200, 50, .5), (1850, 330, 260, 90, .65), (1500, 220, 220, 50, .45), (740, 300, 300, 40, .45),
                                (1150, 980, 300, 50, .4), (420, 1040, 260, 40, .35), (1880, 760, 160, 80, .5), (240, 470, 220, 40, .45), (1400, 880, 260, 40, .3)):
        mist(cx, cy, rx, ry, k)
    return a


def overlays(a, S, matbuf):
    H_, W_ = a.shape[:2]
    ys, xs = np.mgrid[0:H_, 0:W_]
    bay = B4[ys % 4, xs % 4]
    wid = S.byname.get('water')
    wmask = matbuf == wid
    # moonlight path on the lake (column under the moon) + light reflections of torches and windows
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
    # chimney smoke: dithered puffs drifting up and to the right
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
    # bats circling Morlaine House
    mh = DETAIL.get('morlaine')
    if mh:
        sx, sy = toscreen(*mh)
        for k in range(16):
            ang = rng.uniform(0, 6.28); rr = rng.uniform(30, 120)
            bx_, by_ = int(sx + math.cos(ang) * rr), int(sy - 60 + math.sin(ang) * rr * .5)
            for (dx, dy) in ((0, 0), (-1, -1), (1, -1), (-2, -1), (2, -1), (-3, 0), (3, 0)):
                if 0 <= by_ + dy < H_ and 0 <= bx_ + dx < W_: a[by_ + dy, bx_ + dx, :3] = (8, 6, 10)
        # red mist around the estate
        r = 150
        x0_, x1_, y0_, y1_ = int(max(0, sx - r)), int(min(W_, sx + r)), int(max(0, sy - 40 - r / 2)), int(min(H_, sy + 60))
        yy, xx = np.mgrid[y0_:y1_, x0_:x1_]
        g = np.clip(1 - np.hypot((xx - sx) / r, (yy - sy - 10) / (r * .45)), 0, 1) ** 1.5 * .35
        q = np.floor(g * 5 + B4[yy % 4, xx % 4]) / 5
        a[y0_:y1_, x0_:x1_, :3] = a[y0_:y1_, x0_:x1_, :3] * (1 - q[..., None]) + np.array([110, 24, 22]) * q[..., None]
    # light glows
    for l in S.lights:
        sx, sy = toscreen(*l[:3]); r = 16 if l[6] < 130 else 26
        x0_, x1_, y0_, y1_ = int(max(0, sx - r)), int(min(W_, sx + r)), int(max(0, sy - r)), int(min(H_, sy + r))
        if x1_ <= x0_ or y1_ <= y0_: continue
        yy, xx = np.mgrid[y0_:y1_, x0_:x1_]
        g = np.clip(1 - np.hypot(xx - sx, yy - sy) / r, 0, 1) ** 2 * .8
        gq = np.floor(g * 5 + B4[yy % 4, xx % 4]) / 5
        a[y0_:y1_, x0_:x1_, :3] += np.array(l[3:6]) / max(l[3:6]) * 255 * gq[..., None] * .6
    # vignette
    v = np.clip(1.15 - (((xs - W_ / 2) / (W_ * .66)) ** 2 + ((ys - H_ / 2) / (H_ * .7)) ** 2), .55, 1)
    a[..., :3] *= (np.floor(v * 10 + bay) / 10)[..., None]
    return a


if __name__ == '__main__':
    t = time.time(); S, anchors, Hf = build(); print('built', round(time.time() - t), 'lights', len(S.lights))
    t = time.time()
    DETAIL['morlaine'] = anchors['Morlaine']
    S.render('/home/claude/ashford/out/world_raw.png', exposure=1.0, shafts=0, levels=8, band=180, crop=(CY0, CY0 + CH))
    print('render', round(time.time() - t))
    im = Image.open('/home/claude/ashford/out/world_raw.png').crop((CX0, 0, CX0 + CW, CH))
    dep = S.depth[:, CX0:CX0 + CW]
    from town import halos
    im2 = Image.new('RGBA', im.size, (0, 0, 0, 0)); im2.alpha_composite(im)
    arr = sky_and_mist(im2, dep)
    arr = overlays(arr, S, S.matbuf[:, CX0:CX0 + CW])
    out = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8))
    out.convert('RGB').save('/home/claude/ashford/out/world_map.png')
    A2 = {k: [round(c, 1) for c in toscreen(*(p if len(p) == 3 else (p[0], p[1], 24)))] for k, p in anchors.items()}
    json.dump(A2, open('/home/claude/ashford/out/world_anchors.json', 'w'), indent=1)
    print(A2)
