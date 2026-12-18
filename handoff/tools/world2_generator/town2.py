"""Ashford, rebuilt on the user's original town layout (same locations and structure), at gameplay scale.
Positions are taken from the original map image (orig screen px) and converted to world units."""
import math, random, time, pickle, sys
import numpy as np
from PIL import Image
from vox import Scene, hx, B4
import tex as T
import props as Pp
from props import m
import chars
from rooms import tint_at, OUT
from town import mats, lamp, tree, pine, halos

U = 32; GZ = 6; VS = 2
OXm, OYm = 16, 62
TX, TY, TZ = 148 * U, 148 * U, 480
S_ = 3.9


def O(sx, sy):
    dx, dy = sx - 480, sy - 160
    return (S_ * (dx + 2 * dy) / 2 + OXm * U, S_ * (2 * dy - dx) / 2 + OYm * U)


def Mt(xm, ym): return ((xm + OXm) * U, (ym + OYm) * U)


def Bx(x0m, y0m, x1m, y1m):
    a = Mt(x0m, y0m); b = Mt(x1m, y1m); return a[0], a[1], b[0], b[1]


def poly_dist(X, Y, pts):
    d = np.full(X.shape, 1e9, np.float32)
    for (ax, ay), (bx, by) in zip(pts[:-1], pts[1:]):
        vx, vy = bx - ax, by - ay; L2 = vx * vx + vy * vy
        t = np.clip(((X - ax) * vx + (Y - ay) * vy) / L2, 0, 1)
        d = np.minimum(d, np.hypot(X - ax - t * vx, Y - ay - t * vy))
    return d


def roof(S, x0, y0, x1, y1, z0, name, c, kind='gable', ridge='x', slope=1.0, oh=6, thick=6, wall=None):
    vs = S.vs
    R = {}
    for side, nrm in (('px', (.7, 0, .7)), ('mx', (-.7, 0, .7)), ('py', (0, .7, .7)), ('my', (0, -.7, .7))):
        R[side] = S.mat(f'{name}_{side}', T.roof(c, axis='y' if side[1] == 'x' else 'x'), normal=nrm)
    ox_, oy_ = getattr(S, 'ox', 0), getattr(S, 'oy', 0)
    i0, i1 = max(0, int((x0 - oh - ox_) // vs)), min(S.nx, int(math.ceil((x1 + oh - ox_) / vs)))
    j0, j1 = max(0, int((y0 - oh - oy_) // vs)), min(S.ny, int(math.ceil((y1 + oh - oy_) / vs)))
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    hxh, hyh = (x1 - x0) / 2 + oh, (y1 - y0) / 2 + oh
    ztop = z0 + (min(hxh, hyh) if kind == 'hip' else (hyh if ridge == 'x' else hxh)) * slope
    if i1 <= i0 or j1 <= j0: return float(ztop)
    XX, YY = np.meshgrid((np.arange(i0, i1) + .5) * vs + ox_, (np.arange(j0, j1) + .5) * vs + oy_, indexing='ij')
    dx, dy = hxh - np.abs(XX - cx), hyh - np.abs(YY - cy)
    if kind == 'hip':
        zr = z0 + np.minimum(dx, dy) * slope
        side = np.where(dx < dy, np.where(XX > cx, R['px'], R['mx']), np.where(YY > cy, R['py'], R['my']))
    elif ridge == 'x':
        zr = z0 + dy * slope; side = np.where(YY > cy, R['py'], R['my'])
    else:
        zr = z0 + dx * slope; side = np.where(XX > cx, R['px'], R['mx'])
    inw = (XX >= x0) & (XX < x1) & (YY >= y0) & (YY < y1)
    for k in range(max(0, int((z0 - oh * slope) // vs)), min(S.nz, int(zr.max() // vs) + 1)):
        zc = (k + .5) * vs
        sub = S.g[i0:i1, j0:j1, k]
        sh = (zc <= zr) & (zc > zr - thick * slope); sub[sh] = side[sh]
        if wall is not None:
            wl = inw & (zc <= zr - thick * slope) & (zc >= z0); sub[wl] = wall
    return float(ztop) if ox_ or oy_ else float(zr.max())


def win2(S, face, a, z, w, h, plane, glass='glass_lit', shutters=True, arch=False, lightk=.45, sill='ashlar'):
    v = S.vs; g = m(S, glass); fr = m(S, 'darkwood')
    if face == 'y':
        S.box(a, plane - 2 * v, z, a + w, plane, z + h, 0); S.box(a, plane - 2 * v, z, a + w, plane - v, z + h, g)
        if arch: S.fill_fn((a, plane - 2 * v, z + h, a + w, plane - v, z + h + w / 2), lambda X, Y, Z: (X - a - w / 2) ** 2 + (Z - z - h) ** 2 <= (w / 2) ** 2, g)
        S.box(a - v, plane - v, z - v, a + w + v, plane + v, z, m(S, sill))
        if shutters:
            S.box(a - w / 2 - v, plane, z, a - v, plane + v, z + h, m(S, 'pine_plank')); S.box(a + w + v, plane, z, a + w + w / 2 + v, plane + v, z + h, m(S, 'pine_plank'))
        if lightk: S.light(a + w / 2, plane + 8, z + h / 2, '#FFB060', lightk, 150, 6)
    else:
        S.box(plane - 2 * v, a, z, plane, a + w, z + h, 0); S.box(plane - 2 * v, a, z, plane - v, a + w, z + h, g)
        if arch: S.fill_fn((plane - 2 * v, a, z + h, plane - v, a + w, z + h + w / 2), lambda X, Y, Z: (Y - a - w / 2) ** 2 + (Z - z - h) ** 2 <= (w / 2) ** 2, g)
        S.box(plane - v, a - v, z - v, plane + v, a + w + v, z, m(S, sill))
        if shutters:
            S.box(plane, a - w / 2 - v, z, plane + v, a - v, z + h, m(S, 'pine_plank')); S.box(plane, a + w + v, z, plane + v, a + w + w / 2 + v, z + h, m(S, 'pine_plank'))
        if lightk: S.light(plane + 8, a + w / 2, z + h / 2, '#FFB060', lightk, 150, 6)


def door2(S, face, a, w, h, plane, arch=False, z=GZ, step=True):
    v = S.vs; d = m(S, 'oak_plank_y' if face == 'y' else 'oak_plank')
    if face == 'y':
        S.box(a, plane - 2 * v, z, a + w, plane, z + h, 0); S.box(a, plane - 2 * v, z, a + w, plane - v, z + h, d)
        if arch: S.fill_fn((a, plane - 2 * v, z + h, a + w, plane - v, z + h + w / 2), lambda X, Y, Z: (X - a - w / 2) ** 2 + (Z - z - h) ** 2 <= (w / 2) ** 2, d)
        if step: S.box(a - 6, plane, z - 2, a + w + 6, plane + 10, z + 2, m(S, 'ashlar'))
    else:
        S.box(plane - 2 * v, a, z, plane, a + w, z + h, 0); S.box(plane - 2 * v, a, z, plane - v, a + w, z + h, d)
        if arch: S.fill_fn((plane - 2 * v, a, z + h, plane - v, a + w, z + h + w / 2), lambda X, Y, Z: (Y - a - w / 2) ** 2 + (Z - z - h) ** 2 <= (w / 2) ** 2, d)
        if step: S.box(plane, a - 6, z - 2, plane + 10, a + w + 6, z + 2, m(S, 'ashlar'))


def house2(S, box, lower, upper, roofc, ridge='x', h1=96, h2=88, jetty=4, slope=1.0, door=None, chimney=None, wy=(), wx=(), name='h'):
    x0, y0, x1, y1 = box
    S.box(x0, y0, GZ, x1, y1, GZ + h1, m(S, lower))
    S.box(x0, y0, GZ + h1, x1 + jetty, y1 + jetty, GZ + h1 + h2, m(S, upper))
    S.box(x0, y1, GZ + h1 - 4, x1 + jetty, y1 + jetty, GZ + h1, m(S, 'darkwood')); S.box(x1, y0, GZ + h1 - 4, x1 + jetty, y1 + jetty, GZ + h1, m(S, 'darkwood'))
    zt = roof(S, x0, y0, x1 + jetty, y1 + jetty, GZ + h1 + h2, name, roofc, 'gable', ridge, slope=slope, wall=m(S, upper))
    for (a, z, w, h) in wy: win2(S, 'y', a, z, w, h, y1 + jetty if z > GZ + h1 else y1)
    for (a, z, w, h) in wx: win2(S, 'x', a, z, w, h, x1 + jetty if z > GZ + h1 else x1)
    if door: door2(S, door[0], door[1], 24, 52, y1 if door[0] == 'y' else x1)
    if chimney:
        cx, cy = chimney
        S.box(cx, cy, GZ + h1, cx + 14, cy + 14, zt + 20, m(S, 'redbrick')); S.box(cx - 2, cy - 2, zt + 20, cx + 16, cy + 16, zt + 24, m(S, 'ashlar'))
    return zt


def build(people=True):
    S = Scene(TX, TY, TZ, vs=VS)
    mats(S); rnd = random.Random(31); v = VS
    S.mat('gravel', T.dirt('#5A5048', .12, pebbles=.08))
    S.mat('hedge', T.leaves('#1C3018', '#2E4A26', '#0E1A0C'))
    S.mat('statue', T.ashlar('#8A8680', '#4A4844', bh=60))
    S.byname.pop('cobble', None)
    cid = len(S.mats); S.mats.append(None)
    from vox import Mat
    S.mats[cid] = Mat(cid, 'cobble', T.flagstone('#8C8880', '#3A3834', s=16, var=.12, worn=.1)); S.byname['cobble'] = cid
    S.mat('chapelstone', T.ashlar('#9A968E', '#4A4744'))
    S.byname.pop('leaf', None); S.byname.pop('leaf2', None); S.byname.pop('pine', None)
    for nm, tx_ in (('leaf', T.leaves('#24401E', '#3E6430', '#10200C')), ('leaf2', T.leaves('#1E3A22', '#36583A', '#0C1A10')), ('pine', T.leaves('#183020', '#2C4C32', '#0A160C'))):
        i_ = len(S.mats); S.mats.append(Mat(i_, nm, tx_)); S.byname[nm] = i_
    nx, ny = S.nx, S.ny
    Xw, Yw = np.meshgrid((np.arange(nx) + .5) * v, (np.arange(ny) + .5) * v, indexing='ij')
    gz = GZ // v  # ground voxel count
    # ---------------------------------------------------------------- terrain
    S.g[:, :, :gz] = m(S, 'grass')
    L = lambda pts: [O(*p) for p in pts]
    R_tl = L([(150, 122), (233, 160), (300, 190), (400, 240), (480, 276), (500, 283)])
    R_hall = L([(500, 283), (560, 312), (615, 342), (650, 372), (655, 392)])
    R_low = L([(650, 395), (760, 430), (860, 470), (960, 512), (1035, 550), (1120, 590), (1200, 628), (1300, 678), (1420, 735)])
    R_br = L([(650, 395), (630, 415), (612, 432), (598, 452), (592, 480), (600, 512), (625, 535), (660, 548), (700, 556)])
    R_ch = L([(600, 512), (575, 522), (548, 532)])
    R_up = L([(500, 283), (560, 282), (620, 280), (660, 277), (700, 266), (760, 250), (815, 247), (880, 262), (930, 285), (1000, 302), (1100, 345), (1200, 393), (1300, 445), (1400, 493), (1560, 575)])
    RIV = L([(110, 168), (185, 200), (293, 247), (360, 293), (427, 327), (493, 360), (560, 397), (603, 420), (643, 453), (700, 490), (760, 520), (830, 540), (880, 565), (980, 615), (1080, 655), (1160, 690), (1230, 720), (1330, 765)])
    nz2 = T.vn2(Xw, Yw, 40, 3) * 26 + T.vn2(Xw, Yw, 9, 4) * 8
    road = (poly_dist(Xw, Yw, R_tl) < 50 + nz2 - 17) | (poly_dist(Xw, Yw, R_hall) < 56 + nz2 - 17) | (poly_dist(Xw, Yw, R_low) < 58 + nz2 - 17) | \
           (poly_dist(Xw, Yw, R_up) < 54 + nz2 - 17) | (poly_dist(Xw, Yw, R_br) < 44 + nz2 - 17) | (poly_dist(Xw, Yw, R_ch) < 30 + nz2 - 17)
    S.g[:, :, gz - 1][road] = m(S, 'road')
    # cobbled square
    xm = Xw / U - OXm; ym = Yw / U - OYm
    yf = 17.9 - (xm - 38.7) * .127
    dup = poly_dist(Xw, Yw, R_up) / U
    cob = (((xm > 34) & (xm < 51.5) & (ym > 11) & (ym < yf)) | ((xm > 50.5) & (xm < 92) & (ym < yf) & (dup > 1.2))) & ~((xm > 34) & (xm < 51) & (ym < 11.5) & (ym > -3))
    cob &= ~((xm > 84) & (ym > yf - 2.5))
    cob &= (ym + .6 * T.vn2(Xw, Yw, 30, 7) > -13.5)
    S.g[:, :, gz - 1][cob] = m(S, 'cobble')
    # river
    rd = poly_dist(Xw, Yw, RIV); riv = rd < 40 + T.vn2(Xw, Yw, 30, 8) * 14
    bank = (rd < 50 + T.vn2(Xw, Yw, 30, 8) * 14) & ~riv
    S.g[riv, :] = 0; S.g[riv, 0] = m(S, 'water')
    S.g[:, :, gz - 1][bank] = m(S, 'gravel')
    # ponds
    def pond(c, a, b, ang):
        ca, sa = math.cos(ang), math.sin(ang)
        u_ = (Xw - c[0]) * ca + (Yw - c[1]) * sa; w_ = -(Xw - c[0]) * sa + (Yw - c[1]) * ca
        e = (u_ / a) ** 2 + (w_ / b) ** 2 + .18 * T.vn2(Xw, Yw, 22, 11)
        S.g[e < 1, :] = 0; S.g[e < 1, 0] = m(S, 'water')
        S.g[:, :, gz - 1][(e >= 1) & (e < 1.25)] = m(S, 'gravel')
        return e
    pa, pb = O(470, 195), O(625, 255)
    pond(((pa[0] + pb[0]) / 2, (pa[1] + pb[1]) / 2), math.dist(pa, pb) / 2, 3.0 * U, math.atan2(pb[1] - pa[1], pb[0] - pa[0]))
    qa, qb = O(1097, 550), O(1237, 613)
    pond(((qa[0] + qb[0]) / 2, (qa[1] + qb[1]) / 2), math.dist(qa, qb) / 2, 2.6 * U, math.atan2(qb[1] - qa[1], qb[0] - qa[0]))
    # ---------------------------------------------------------------- bridge (wooden, on the hall-to-cemetery road)
    bdeck = (poly_dist(Xw, Yw, R_br) < 46) & (rd < 70)
    bi = np.argwhere(bdeck)
    for (i, j) in bi: S.g[i, j, gz:gz + 3] = m(S, 'pine_plank')
    edge = (poly_dist(Xw, Yw, R_br) >= 46) & (poly_dist(Xw, Yw, R_br) < 52) & (rd < 70)
    for k_, (i, j) in enumerate(np.argwhere(edge)):
        S.g[i, j, gz + 3:gz + 4 + 8] = m(S, 'darkwood') if (i + j) % 6 == 0 else 0
        S.g[i, j, gz + 11:gz + 12] = m(S, 'oak')
    # ---------------------------------------------------------------- town hall (hipped roof, clock cupola on the ridge)
    hx0, hy0, hx1, hy1 = Bx(35.5, -1.8, 50.5, 11.8)
    S.box(hx0, hy0, GZ, hx1, hy1, GZ + 220, m(S, 'ashlar'))
    for zz in (GZ, GZ + 108, GZ + 214):
        S.box(hx0 - 2, hy0 - 2, zz, hx1 + 4, hy1 + 4, zz + (14 if zz == GZ else 6), m(S, 'ashlar_dark'))
    zt = roof(S, hx0, hy0, hx1, hy1, GZ + 220, 'hallroof', '#2E3240', 'hip', slope=.55, oh=8, wall=m(S, 'ashlar'))
    cx, cy = (hx0 + hx1) / 2, (hy0 + hy1) / 2
    S.box(cx - 48, cy - 48, GZ + 260, cx + 48, cy + 48, GZ + 380, m(S, 'ashlar'))
    S.box(cx - 52, cy - 52, GZ + 376, cx + 52, cy + 52, GZ + 384, m(S, 'ashlar_dark'))
    roof(S, cx - 48, cy - 48, cx + 48, cy + 48, GZ + 384, 'cuproof', '#2A2C34', 'hip', slope=1.1, oh=6)
    S.box(cx - 2, cy - 2, GZ + 384 + 58, cx + 2, cy + 2, GZ + 384 + 82, m(S, 'gold')); S.box(cx - 2, cy - 10, GZ + 384 + 70, cx + 2, cy + 10, GZ + 384 + 74, m(S, 'gold'))
    for face in ('x', 'y'):
        cz = GZ + 322
        if face == 'y':
            S.fill_fn((cx - 34, cy + 46, cz - 34, cx + 34, cy + 50, cz + 34), lambda X, Y, Z: (X - cx) ** 2 + (Z - cz) ** 2 <= 30 ** 2, m(S, 'clock'))
            S.fill_fn((cx - 36, cy + 46, cz - 36, cx + 36, cy + 52, cz + 36), lambda X, Y, Z: np.abs(np.hypot(X - cx, Z - cz) - 32) < 2.5, m(S, 'gold'))
            S.box(cx - 1, cy + 48, cz, cx + 1, cy + 52, cz + 22, m(S, 'iron')); S.fill_fn((cx, cy + 48, cz - 3, cx + 16, cy + 52, cz + 3), lambda X, Y, Z: np.abs(Z - cz + (X - cx) * .1) < 1.5, m(S, 'iron'))
        else:
            S.fill_fn((cx + 46, cy - 34, cz - 34, cx + 50, cy + 34, cz + 34), lambda X, Y, Z: (Y - cy) ** 2 + (Z - cz) ** 2 <= 30 ** 2, m(S, 'clock'))
            S.fill_fn((cx + 46, cy - 36, cz - 36, cx + 52, cy + 36, cz + 36), lambda X, Y, Z: np.abs(np.hypot(Y - cy, Z - cz) - 32) < 2.5, m(S, 'gold'))
            S.box(cx + 48, cy - 1, cz, cx + 52, cy + 1, cz + 22, m(S, 'iron'))
    S.light(cx, cy + 90, GZ + 322, '#E8E0C0', .4, 140, 10); S.light(cx + 90, cy, GZ + 322, '#E8E0C0', .4, 140, 10)
    for a in np.linspace(hx0 + 30, hx1 - 70, 5):
        if abs(a + 20 - (hx0 + 0.42 * (hx1 - hx0))) < 50: continue
        win2(S, 'y', a, GZ + 32, 38, 52, hy1, shutters=False, arch=False, lightk=.5)
        win2(S, 'y', a, GZ + 136, 38, 52, hy1, shutters=False, arch=False, lightk=.35)
    for a in np.linspace(hy0 + 30, hy1 - 70, 4):
        win2(S, 'x', a, GZ + 32, 38, 52, hx1, shutters=False, arch=False, lightk=.5)
        win2(S, 'x', a, GZ + 136, 38, 52, hx1, shutters=False, arch=False, lightk=.35)
    dxh = hx0 + 0.42 * (hx1 - hx0)
    door2(S, 'y', dxh - 22, 44, 70, hy1, arch=True, step=False)
    for i in range(3): S.box(dxh - 34 - i * 4, hy1 + i * 8, GZ - 2, dxh + 34 + i * 4, hy1 + 8 + i * 8, GZ + 8 - i * 4, m(S, 'ashlar'))
    for bxx in (dxh - 56, dxh + 38):
        S.box(bxx, hy1, GZ + 120, bxx + 18, hy1 + 2, GZ + 196, m(S, 'redcloth')); S.box(bxx + 8, hy1, GZ + 130, bxx + 10, hy1 + 4, GZ + 186, m(S, 'gold')); S.box(bxx + 3, hy1, GZ + 168, bxx + 15, hy1 + 4, GZ + 170, m(S, 'gold'))
    S.box(dxh - 48, hy1, GZ + 84, dxh + 48, hy1 + 4, GZ + 90, m(S, 'ashlar_dark'))
    # small stall (orange awning) by the hall
    sx_, sy_ = Mt(51.2, 3.0)
    for dx_, dy_ in ((0, 0), (64, 0), (0, 48), (64, 48)): S.box(sx_ + dx_, sy_ + dy_, GZ, sx_ + dx_ + 4, sy_ + dy_ + 4, GZ + 72, m(S, 'oak'))
    S.mat('awning3', T.stripes('#A0501E', '#C8A060', 6), normal=(0, .55, .83))
    S.fill_fn((sx_ - 6, sy_ - 6, GZ + 64, sx_ + 74, sy_ + 60, GZ + 96), lambda X, Y, Z: np.abs((Z - GZ - 90) + (Y - sy_) * .45) < 2, m(S, 'awning3'))
    S.box(sx_ + 4, sy_ + 30, GZ, sx_ + 64, sy_ + 50, GZ + 28, m(S, 'pine_plank'))
    for i in range(4):
        xx = sx_ + 8 + i * 14; k_ = rnd.choice(('apple', 'bread', 'cheese', 'herb'))
        for j in range(4): S.ell(xx + (j % 2) * 5, sy_ + 36 + (j // 2) * 6, GZ + 31, 3, 3, 2.6, m(S, k_))
    # ---------------------------------------------------------------- market hall with striped awning
    mx0, my0, mx1, my1 = Bx(56, 2.2, 64.4, 9.2)
    S.box(mx0, my0, GZ, mx1, my1, GZ + 110, m(S, 'tudor2'))
    roof(S, mx0, my0, mx1, my1, GZ + 110, 'mkt', '#2E3448', 'gable', 'x', slope=.8, oh=8, wall=m(S, 'tudor2'))
    S.box(mx0 + 10, my1 - 8, GZ, mx1 - 10, my1, GZ + 70, 0)
    S.box(mx0 + 10, my1 - 8, GZ, mx1 - 10, my1 - 6, GZ + 70, m(S, 'glass_lit_dim'))
    S.light((mx0 + mx1) / 2, my1 + 20, GZ + 40, '#FFB060', .7, 200, 10)
    S.fill_fn((mx0 - 4, my1, GZ + 60, mx1 + 4, my1 + 60, GZ + 100), lambda X, Y, Z: np.abs((Z - GZ - 92) + (Y - my1) * .5) < 2, m(S, 'awning'))
    for xx in (mx0, mx1 - 4): S.box(xx, my1 + 52, GZ, xx + 4, my1 + 56, GZ + 68, m(S, 'oak'))
    S.box(mx0 + 8, my1 + 30, GZ, mx1 - 8, my1 + 48, GZ + 26, m(S, 'pine_plank'))
    for i in range(6):
        xx = mx0 + 14 + i * 40; k_ = rnd.choice(('apple', 'herb', 'bread', 'cheese', 'meat'))
        S.box(xx, my1 + 32, GZ + 26, xx + 30, my1 + 46, GZ + 30, m(S, 'pine'))
        for j in range(8): S.ell(xx + 5 + (j % 4) * 7, my1 + 36 + (j // 4) * 6, GZ + 32, 3, 3, 2.6, m(S, k_))
    # ---------------------------------------------------------------- houses around the square
    W1 = lambda a, b, z: (a, z, 18, 26)
    b = Bx(64.6, 1.6, 74.9, 9.7)  # front red house: the tavern
    house2(S, b, 'plaster', 'tudor2', '#6A3226', 'x', door=('y', b[0] + 110), chimney=(b[0] + 210, b[1] + 60), name='tav',
           wy=[(b[0] + 30, GZ + 34, 20, 28), (b[0] + 160, GZ + 34, 20, 28), (b[0] + 250, GZ + 34, 20, 28), (b[0] + 40, GZ + 128, 18, 26), (b[0] + 120, GZ + 128, 18, 26), (b[0] + 200, GZ + 128, 18, 26), (b[0] + 280, GZ + 128, 18, 26)],
           wx=[(b[1] + 40, GZ + 34, 20, 28), (b[1] + 160, GZ + 34, 20, 28), (b[1] + 40, GZ + 128, 18, 26), (b[1] + 160, GZ + 128, 18, 26)])
    S.box(b[0] + 150, b[3] + 4, GZ + 76, b[0] + 152, b[3] + 26, GZ + 78, m(S, 'iron'))
    S.box(b[0] + 148, b[3] + 8, GZ + 52, b[0] + 154, b[3] + 26, GZ + 74, m(S, 'oak')); S.cyl(b[0] + 151, b[3] + 17, GZ + 58, GZ + 68, 5, m(S, 'pewter'))
    S.box(b[0] + 96, b[3] + 4, GZ + 62, b[0] + 102, b[3] + 10, GZ + 72, m(S, 'lamp_glass')); S.light(b[0] + 99, b[3] + 14, GZ + 66, '#FFB060', 1.2, 220, 4)
    for i in range(3): Pp.crate(S, b[0] + 180 + i * 18, b[3] + 14, 16, 14, z=GZ)
    Pp.barrel(S, b[0] + 20, b[3] + 20, 8, 22, z=GZ)
    b = Bx(55.7, -11, 64.5, -4.5)  # back red house
    house2(S, b, 'ashlar', 'tudor1', '#6E3428', 'x', door=('y', b[0] + 60), chimney=(b[0] + 220, b[1] + 50), name='brh',
           wy=[(b[0] + 120, GZ + 34, 18, 26), (b[0] + 200, GZ + 34, 18, 26), (b[0] + 40, GZ + 128, 18, 26), (b[0] + 130, GZ + 128, 18, 26), (b[0] + 220, GZ + 128, 18, 26)])
    b = Bx(66.5, -11, 75.5, -3.0)  # blue house, gable to the square
    house2(S, b, 'plaster', 'tudor1', '#2E3446', 'y', door=('y', b[0] + 120), chimney=(b[0] + 200, b[1] + 30), name='blh',
           wy=[(b[0] + 30, GZ + 34, 18, 26), (b[0] + 220, GZ + 34, 18, 26), (b[0] + 40, GZ + 128, 18, 26), (b[0] + 130, GZ + 128, 18, 26), (b[0] + 220, GZ + 128, 18, 26)],
           wx=[(b[1] + 40, GZ + 34, 18, 26), (b[1] + 160, GZ + 34, 18, 26), (b[1] + 60, GZ + 128, 18, 26), (b[1] + 180, GZ + 128, 18, 26)])
    # ---------------------------------------------------------------- herbalist's thatched cottage (between the road and the river)
    b = Bx(50.3, 18.6, 57.2, 24.0)
    S.box(b[0], b[1], GZ, b[2], b[3], GZ + 80, m(S, 'pine_plank'))
    S.box(b[0], b[1], GZ, b[2], b[3], GZ + 10, m(S, 'ashlar_dark'))
    S.mat('thatchroof', T.thatch('#6E5A32'))
    roof(S, b[0], b[1], b[2], b[3], GZ + 80, 'thc', '#6E5A32', 'gable', 'x', slope=1.0, oh=10, thick=10, wall=m(S, 'pine_plank'))
    for side in ('py', 'my'):
        S.mats[S.byname[f'thc_{side}']].tex = T.thatch('#6A5630')
    S.mat('glass_green', T.window_lit('#70C060', '#1A2014', 1.0, mull=True))
    win2(S, 'y', b[0] + 40, GZ + 30, 18, 22, b[3], glass='glass_green', lightk=0)
    S.light(b[0] + 49, b[3] + 10, GZ + 40, '#70C060', .6, 140, 6)
    door2(S, 'x', b[1] + 60, 22, 52, b[2])
    S.box(b[2], b[1] + 30, GZ + 60, b[2] + 14, b[1] + 32, GZ + 62, m(S, 'iron')); S.ell(b[2] + 12, b[1] + 31, GZ + 52, 5, 4, 5, m(S, 'bone'))
    win2(S, 'x', b[1] + 120, GZ + 30, 16, 22, b[2], glass='glass_green', lightk=.3)
    # ---------------------------------------------------------------- chapel (nave along x, facade with door on +x)
    b = Bx(37.5, 36.3, 48.7, 46.3)
    S.box(b[0], b[1], GZ, b[2], b[3], GZ + 140, m(S, 'chapelstone'))
    S.box(b[0] - 2, b[1] - 2, GZ, b[2] + 2, b[3] + 2, GZ + 12, m(S, 'ashlar_dark'))
    chr_top = roof(S, b[0], b[1], b[2], b[3], GZ + 140, 'chr', '#2E3242', 'gable', 'x', slope=.85, oh=8, wall=m(S, 'chapelstone'))
    for a in np.linspace(b[0] + 40, b[2] - 90, 3):
        win2(S, 'y', a, GZ + 36, 22, 56, b[3], glass='glass_red_lit', shutters=False, arch=True, lightk=0, sill='ashlar_dark')
        S.light(a + 9, b[3] + 10, GZ + 74, '#C03028', .6, 150, 6)
    my_ = (b[1] + b[3]) / 2
    door2(S, 'x', my_ - 18, 36, 64, b[2], arch=True)
    S.fill_fn((b[2] - 4, my_ - 16, GZ + 100, b[2] + 2, my_ + 16, GZ + 132), lambda X, Y, Z: (Y - my_) ** 2 + (Z - GZ - 116) ** 2 < 15 ** 2, m(S, 'glass_red_lit'))
    S.light(b[2] + 14, my_, GZ + 116, '#C03028', .5, 140, 6)
    tb = (b[2] - 76, my_ - 30, b[2] - 16, my_ + 30)
    tz = int(chr_top) + 50
    S.box(tb[0], tb[1], GZ + 140, tb[2], tb[3], tz, m(S, 'chapelstone'))
    S.box(tb[2] - 4, my_ - 14, tz - 44, tb[2], my_ + 14, tz - 8, m(S, 'soot'))
    S.ell(tb[2] - 14, my_, tz - 30, 9, 9, 11, m(S, 'brass'))
    roof(S, tb[0], tb[1], tb[2], tb[3], tz, 'chtw', '#2A2C36', 'hip', slope=1.5, oh=6)
    ttop = tz + 1.5 * ((tb[2] - tb[0]) / 2 + 6)
    S.box((tb[0] + tb[2]) / 2 - 2, my_ - 2, ttop - 6, (tb[0] + tb[2]) / 2 + 2, my_ + 2, ttop + 36, m(S, 'gold')); S.box((tb[0] + tb[2]) / 2 - 2, my_ - 12, ttop + 20, (tb[0] + tb[2]) / 2 + 2, my_ + 12, ttop + 24, m(S, 'gold'))
    # ---------------------------------------------------------------- graveyard
    gx0, gy0, gx1, gy1 = Bx(63.7, 27.0, 88.5, 48.0)
    S.box(gx0, gy0, GZ - 2, gx1, gy1, GZ, m(S, 'grass_dark'))
    gxc, gyc = (gx0 + gx1) / 2, (gy0 + gy1) / 2
    S.box(gx0, gyc - 28, GZ - 2, gx1, gyc + 28, GZ, m(S, 'flag')); S.box(gxc - 28, gy0, GZ - 2, gxc + 28, gy1, GZ, m(S, 'flag'))
    for x in np.arange(gx0, gx1, 8):
        for yy in (gy0, gy1 - 2):
            S.box(x, yy, GZ, x + 2, yy + 2, GZ + 34, m(S, 'iron'))
    gate_y = Mt(0, 34.1)[1]
    for y in np.arange(gy0, gy1, 8):
        for xx in (gx0, gx1 - 2):
            if xx == gx0 and abs(y - gate_y) < 30: continue
            S.box(xx, y, GZ, xx + 2, y + 2, GZ + 34, m(S, 'iron'))
    for yy in (gy0, gy1 - 2): S.box(gx0, yy, GZ + 28, gx1, yy + 2, GZ + 30, m(S, 'iron'))
    S.box(gx1 - 2, gy0, GZ + 28, gx1, gy1, GZ + 30, m(S, 'iron'))
    for y in (gy0, gate_y - 30): S.box(gx0, y, GZ + 28, gx0 + 2, (gate_y - 30) if y == gy0 else gy1, GZ + 30, m(S, 'iron'))
    S.box(gx0, gate_y + 30, GZ + 28, gx0 + 2, gy1, GZ + 30, m(S, 'iron'))
    for yy in (gate_y - 36, gate_y + 28):
        S.box(gx0 - 6, yy, GZ, gx0 + 6, yy + 10, GZ + 50, m(S, 'ashlar')); S.box(gx0 - 8, yy - 2, GZ + 50, gx0 + 8, yy + 12, GZ + 54, m(S, 'ashlar_dark'))
        S.ell(gx0, yy + 5, GZ + 60, 6, 6, 6, m(S, 'ashlar'))
    S.box(gx0, gate_y - 26, GZ - 2, gxc, gate_y + 26, GZ, m(S, 'flag'))
    for qx in (0, 1):
        for qy in (0, 1):
            xa = gx0 + 30 + qx * ((gx1 - gx0) / 2 + 10); ya = gy0 + 30 + qy * ((gy1 - gy0) / 2 + 10)
            for r_ in range(3):
                for c_ in range(4):
                    x = xa + c_ * 80 + rnd.uniform(-6, 6); y = ya + r_ * 90 + rnd.uniform(-8, 8)
                    if x > gx1 - 30 or y > gy1 - 30: continue
                    k_ = rnd.random()
                    if k_ < .5:
                        lean = rnd.uniform(-.2, .2)
                        S.fill_fn((x - 2, y - 12, GZ, x + 6, y + 12, GZ + 30), lambda X, Y, Z, y=y, lean=lean: (np.abs(Y - y - lean * (Z - GZ)) < 9) & ((Z < GZ + 20) | ((Y - y - lean * (Z - GZ)) ** 2 + (Z - GZ - 20) ** 2 < 81)), m(S, 'headstone'))
                        S.box(x + 6, y - 10, GZ - 2, x + 34, y + 10, GZ, m(S, 'road'))
                    elif k_ < .82:
                        S.box(x, y - 2, GZ, x + 4, y + 2, GZ + 38, m(S, 'bone')); S.box(x, y - 11, GZ + 24, x + 4, y + 11, GZ + 28, m(S, 'bone'))
                    else:
                        S.box(x - 6, y - 14, GZ, x + 30, y + 14, GZ + 14, m(S, 'ashlar')); S.box(x - 2, y - 4, GZ + 14, x + 4, y + 4, GZ + 46, m(S, 'ashlar')); S.box(x - 2, y - 14, GZ + 32, x + 4, y + 14, GZ + 36, m(S, 'ashlar'))
    # ---------------------------------------------------------------- park with crossing paths and a statue
    px0, py0, px1, py1 = Bx(84.2, -10.6, 99.8, 2.4)
    pcx, pcy = (px0 + px1) / 2, (py0 + py1) / 2
    S.box(px0, py0, GZ - 2, px1, py1, GZ, m(S, 'grass'))
    S.box(px0, pcy - 26, GZ - 2, px1, pcy + 26, GZ, m(S, 'flag')); S.box(pcx - 26, py0, GZ - 2, pcx + 26, py1, GZ, m(S, 'flag'))
    S.box(pcx - 40, pcy - 40, GZ - 2, pcx + 40, pcy + 40, GZ, m(S, 'flag'))
    S.box(pcx - 16, pcy - 16, GZ, pcx + 16, pcy + 16, GZ + 20, m(S, 'ashlar')); S.box(pcx - 10, pcy - 10, GZ + 20, pcx + 10, pcy + 10, GZ + 40, m(S, 'ashlar_dark'))
    S.cyl(pcx, pcy, GZ + 40, GZ + 80, 7, m(S, 'statue')); S.ell(pcx, pcy, GZ + 88, 6, 6, 8, m(S, 'statue')); S.box(pcx - 1, pcy - 16, GZ + 70, pcx + 1, pcy + 16, GZ + 74, m(S, 'statue'))
    for (hx_, hy_, hw, hd) in ((px0, py0, px1 - px0, 10), (px0, py1 - 10, px1 - px0, 10), (px0, py0, 10, py1 - py0), (px1 - 10, py0, 10, py1 - py0)):
        S.fill_fn((hx_, hy_, GZ, hx_ + hw, hy_ + hd, GZ + 22), lambda X, Y, Z: (np.abs(X - pcx) > 34) & (np.abs(Y - pcy) > 34) & (Z < GZ + 16 + 6 * T.vn3(X, Y, Z, 3, 2)), m(S, 'hedge'))
    for (bx_, by_, ax_) in ((pcx - 120, pcy - 40, 'x'), (pcx + 60, pcy + 30, 'x'), (pcx - 40, pcy - 120, 'y'), (pcx + 30, pcy + 60, 'y')):
        if ax_ == 'x':
            S.box(bx_, by_, GZ + 12, bx_ + 52, by_ + 10, GZ + 14, m(S, 'oak')); S.box(bx_, by_, GZ + 14, bx_ + 52, by_ + 2, GZ + 28, m(S, 'oak'))
            for xx in (bx_ + 4, bx_ + 44): S.box(xx, by_, GZ, xx + 4, by_ + 10, GZ + 12, m(S, 'iron'))
        else:
            S.box(bx_, by_, GZ + 12, bx_ + 10, by_ + 52, GZ + 14, m(S, 'oak')); S.box(bx_, by_, GZ + 14, bx_ + 2, by_ + 52, GZ + 28, m(S, 'oak'))
            for yy in (by_ + 4, by_ + 44): S.box(bx_, yy, GZ, bx_ + 10, yy + 4, GZ + 12, m(S, 'iron'))
    for (tx_, ty_) in ((px0 + 50, py0 + 50), (px1 - 50, py0 + 50), (px0 + 50, py1 - 50), (px1 - 50, py1 - 50), (px0 + 140, py1 - 30), (px1 - 30, py0 + 160)):
        tree(S, tx_, ty_, .8, rnd, 'leaf')
    # ---------------------------------------------------------------- lamps (positions from the original map)
    for p in ((516, 255), (688, 240), (645, 325), (656, 370), (807, 402), (856, 430), (1030, 515), (1140, 485), (1182, 460), (1265, 430),
              (1119, 560), (1220, 607), (704, 535), (579, 515), (950, 470), (900, 300), (1080, 340), (430, 238), (610, 470)):
        x, y = O(*p)
        if S.g[int(x // v), int(y // v), gz - 1] == m(S, 'water'): continue
        lamp(S, x, y)
    # ---------------------------------------------------------------- forest + scattered trees
    clear = (poly_dist(Xw, Yw, R_tl) < 5 * U) | (poly_dist(Xw, Yw, R_hall) < 7 * U) | (poly_dist(Xw, Yw, R_low) < 8 * U) | \
            (poly_dist(Xw, Yw, R_up) < 6.5 * U) | (poly_dist(Xw, Yw, R_br) < 6 * U) | (rd < 3.2 * U)
    clear |= cob
    for bb, mg in ((Bx(37.5, 36.3, 48.7, 46.3), 5), (Bx(63.7, 27, 88.5, 48), 3), (Bx(84.2, -10.6, 99.8, 2.4), 3), (Bx(50.3, 18.6, 57.2, 24), 3),
                   (Bx(35.5, -1.8, 50.5, 11.8), 3), (Bx(48, 16, 90, 31), 0), (Bx(55, -12, 92, 0), 1), (Bx(2, -2, 22, 9), 3), (Bx(84, 5, 104, 14), 3)):
        clear |= (Xw > bb[0] - mg * U) & (Xw < bb[2] + mg * U) & (Yw > bb[1] - mg * U) & (Yw < bb[3] + mg * U)
    clear_s = clear
    spacing = 2.6 * U
    for gx in np.arange(0, TX, spacing):
        for gy in np.arange(0, TY, spacing * .87):
            x = gx + rnd.uniform(-.45, .45) * spacing + (spacing / 2 if int(gy / spacing) % 2 else 0); y = gy + rnd.uniform(-.4, .4) * spacing
            i, j = int(x // v), int(y // v)
            if not (0 <= i < nx and 0 <= j < ny) or clear_s[i, j]: continue
            if rnd.random() < .55: tree(S, x, y, rnd.uniform(1.0, 1.45), rnd, rnd.choice(('leaf', 'leaf2')))
            else: pine(S, x, y, rnd.uniform(1.1, 1.6), rnd)
    for p in ((620, 300), (737, 470), (720, 280), (1005, 565), (968, 600), (1300, 470), (1360, 560), (560, 550), (470, 560), (900, 720), (1010, 690), (450, 400), (1265, 510)):
        x, y = O(*p)
        i, j = int(x // v), int(y // v)
        if S.g[i, j, gz - 1] in (m(S, 'road'), m(S, 'cobble'), m(S, 'water')): continue
        (tree if rnd.random() < .6 else pine)(S, x, y, rnd.uniform(.8, 1.1), rnd)
    # ---------------------------------------------------------------- ground clutter
    tuft = S.mat('tuft', T.leaves('#2A4022', '#40602E', '#162412'), outline=False)
    R = np.random.default_rng(5)
    xs = R.integers(0, nx, 160000); ys = R.integers(0, ny, 160000)
    ok = (S.g[xs, ys, gz - 1] == m(S, 'grass')) & (S.g[xs, ys, gz] == 0)
    S.g[xs[ok], ys[ok], gz] = tuft
    ok2 = ok & (R.random(len(xs)) < .35)
    S.g[xs[ok2], ys[ok2], gz + 1] = tuft
    # ---------------------------------------------------------------- light
    S.sun((.35, .78, .62), '#A8BCE8', .85, soft=.05)
    S.ambient('#35405A', 1., sky=.7, ao=.75)
    if people:
        def person(name, p, **kw):
            x, y = O(*p) if isinstance(p, tuple) and p[0] < 2000 else p
            img = chars.make(name, **kw); S.sprite(img, x, y, GZ, tint=tint_at(S, x, y, GZ + 40, k=1.9))
        person('aldric', (705, 398))
        person('watchman', (640, 445))
        person('priest', (560, 528))
        person('oldwoman', (890, 470)); person('boy', (905, 474))
        person('maid', (985, 505))
        person('patron', (1060, 470))
        person('herbalist', (790, 480))
        person('elder', (760, 404))
    return S


if __name__ == '__main__':
    t = time.time(); S = build(); print('built', round(time.time() - t), 's; lights', len(S.lights), 'mats', len(S.mats))
    def scr(sx_o, sy_o):
        return (S_ * (sx_o - 480) + (OXm - OYm) * U + S.ny * S.vs, S_ * (sy_o - 160) + (OXm + OYm) * U / 2 + S.nz * S.vs)
    fx0, fy0 = scr(300, 130); fx1, fy1 = scr(1400, 760)
    fx0, fy0, fx1, fy1 = int(fx0), int(fy0) - 60, int(fx1), int(fy1)
    print('frame', fx0, fy0, fx1, fy1)
    t = time.time()
    S.render(f'{OUT}/town2_full.png', exposure=1.15, shafts=0, levels=7, band=160, crop=(fy0, fy1))
    print('render', round(time.time() - t), 's')
    im = Image.open(f'{OUT}/town2_full.png').crop((fx0, 0, fx1, fy1 - fy0))
    bg = Image.new('RGBA', im.size, (0, 0, 0, 255)); bg.alpha_composite(im)
    bg = halos(bg, S, ox=fx0, oy=fy0); bg.save(f'{OUT}/town2_full.png')
    pickle.dump({'frame': (fx0, fy0, fx1, fy1)}, open(f'{OUT}/town2_frame.pkl', 'wb'))
    pickle.dump({'nx': S.nx, 'ny': S.ny, 'nz': S.nz, 'vs': S.vs}, open(f'{OUT}/town2_meta.pkl', 'wb'))
