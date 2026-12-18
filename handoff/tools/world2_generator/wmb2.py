"""More world-map buildings for the expanded map: Watcher's Keep, Drowned Ruins, ruined arches, Fallen Shrine,
Greenholt cottages, windmill, marsh wreck, dead trees. World units, 1 unit = 1 px at VS=1."""
import math, random
import numpy as np
import tex as T
from props import m
from town2 import roof
import wmb
from wmb import win, door, chimney


def jag(X, Y, seed, scale=5):
    return T.vn2(X, Y, scale, seed)


def crenel(S, x0, y0, x1, y1, z, mat, step=4, h=3):
    for x in np.arange(x0, x1, step):
        for yy in (y0, y1 - 1.5): S.box(x, yy, z, x + step / 2, yy + 1.5, z + h, mat)
    for y in np.arange(y0, y1, step):
        for xx in (x0, x1 - 1.5): S.box(xx, y, z, xx + 1.5, y + step / 2, z + h, mat)


def round_tower(S, cx, cy, z0, h, r, mat, cap='cone', capcol='#2E3040', name='w_rt'):
    S.cyl(cx, cy, z0, z0 + h, r, mat)
    S.cyl(cx, cy, z0 + h - 3, z0 + h, r + 1.2, S.byname['mstone_d'])
    if cap == 'cone':
        nm = name if name in S.byname else None
        mt = S.byname[name] if name in S.byname else S.mat(name, T.roof(capcol, axis='x', tw=3, rh=2))
        S.cone(cx, cy, z0 + h, z0 + h + r * 2.2, r + 2, .3, mt)
    else:
        for k in range(8):
            a = k * math.pi / 4
            S.box(cx + math.cos(a) * r - 1, cy + math.sin(a) * r - 1, z0 + h, cx + math.cos(a) * r + 1, cy + math.sin(a) * r + 1, z0 + h + 3, mat)


# ------------------------------------------------------------------------------ The Watcher's Keep
def watchers_keep(S, c, z0, smoke, cliff_dir=(0, 1)):
    st, sd, q = S.byname['mstone'], S.byname['mstone_d'], S.byname['mquoin']
    cx, cy = c
    x0, x1, y0, y1 = cx - 56, cx + 56, cy - 48, cy + 44
    WH = 26
    # curtain wall
    for (a0, b0, a1, b1) in ((x0, y0, x1, y0 + 5), (x0, y1 - 5, x1, y1), (x0, y0, x0 + 5, y1), (x1 - 5, y0, x1, y1)):
        S.box(a0, b0, z0, a1, b1, z0 + WH, st)
        S.box(a0 - .5, b0 - .5, z0 + WH - 2, a1 + .5, b1 + .5, z0 + WH, sd)
    crenel(S, x0, y0, x1, y1, z0 + WH, st)
    S.box(x0 + 5, y0 + 5, z0 - 1, x1 - 5, y1 - 5, z0 + 1, m(S, 'flag'))
    # corner towers
    for (tx, ty) in ((x0, y0), (x1, y0), (x0, y1), (x1, y1)):
        round_tower(S, tx, ty, z0, WH + 16, 8, st, cap='cone', capcol='#2A2C38', name='w_ktcone')
    # gatehouse on the +y face (towards the road)
    gx = cx - 6
    S.box(gx - 14, y1 - 8, z0, gx + 14, y1 + 6, z0 + WH + 12, st)
    crenel(S, gx - 14, y1 - 8, gx + 14, y1 + 6, z0 + WH + 12, st)
    door(S, 'y', gx - 5, z0 + 1, 10, 12, y1 + 6, arch=True, step=False)
    S.box(gx - 5, y1 + 5.5, z0 + 6, gx + 5, y1 + 6.5, z0 + 13, m(S, 'iron'))
    for bx_ in (gx - 12, gx + 9):
        S.box(bx_, y1 + 6, z0 + WH - 2, bx_ + 3, y1 + 7, z0 + WH + 10, m(S, 'redcloth'))
        S.box(bx_ - .5, y1 + 6, z0 + 14, bx_ + 3.5, y1 + 9, z0 + 18, m(S, 'lamp_glass')); S.light(bx_ + 1.5, y1 + 12, z0 + 16, '#FFB060', 1.4, 80, 2)
    # main keep: tall square tower with battlements and a corner turret
    kx0, kx1, ky0, ky1 = cx - 34, cx + 4, cy - 34, cy + 2
    KH = 96
    S.box(kx0, ky0, z0, kx1, ky1, z0 + KH, st)
    for z in (z0 + 30, z0 + 62, z0 + KH - 3): S.box(kx0 - 1, ky0 - 1, z, kx1 + 1, ky1 + 1, z + 2, sd)
    for z in range(z0 + 4, z0 + KH - 4, 4):
        w = 3 if (z // 4) % 2 else 2
        for (qx, qy) in ((kx1, ky1), (kx1, ky0), (kx0, ky1)):
            S.box(qx - w, qy - 1, z, qx + 1, qy + 1, z + 3, q); S.box(qx - 1, qy - w, z, qx + 1, qy + 1, z + 3, q)
    for row, z in enumerate((z0 + 36, z0 + 50, z0 + 68, z0 + 80)):
        for a in (kx0 + 8, kx0 + 22):
            win(S, 'y', a, z, 4, 8, ky1, arch=True, light=.5 if row in (1, 3) and a == kx0 + 8 else 0)
        for a in (ky0 + 8, ky0 + 22):
            win(S, 'x', a, z, 4, 8, kx1, arch=True, light=.5 if row == 2 and a == ky0 + 22 else 0)
    S.box(kx0 - 2, ky0 - 2, z0 + KH, kx1 + 2, ky1 + 2, z0 + KH + 3, sd)
    crenel(S, kx0 - 2, ky0 - 2, kx1 + 2, ky1 + 2, z0 + KH + 3, st, step=4, h=4)
    round_tower(S, kx1, ky1, z0 + KH - 20, 40, 6, st, cap='cone', capcol='#262834', name='w_ktcone2')
    S.box(kx1 - .5, ky1 - .5, z0 + KH + 20 + 13, kx1 + .5, ky1 + .5, z0 + KH + 20 + 26, m(S, 'iron'))
    S.box(kx1 + .5, ky1 - .5, z0 + KH + 34, kx1 + 7, ky1 + .5, z0 + KH + 39, m(S, 'redcloth'))
    # hall inside the bailey
    hx0, hx1, hy0, hy1 = cx + 10, cx + 46, cy - 36, cy - 8
    S.box(hx0, hy0, z0, hx1, hy1, z0 + 22, st)
    roof(S, hx0, hy0, hx1, hy1, z0 + 22, 'w_khall', '#2E3242', 'gable', 'x', slope=.9, oh=2, thick=3, wall=st)
    for a in (hx0 + 6, hx0 + 16, hx0 + 26): win(S, 'y', a, z0 + 8, 4, 8, hy1, arch=True, light=.4 if a == hx0 + 16 else 0)
    chimney(S, hx0 + 4, hy0 + 4, z0 + 22, z0 + 44, smoke)
    S.light(cx, cy + 10, z0 + 12, '#FFB060', 1.0, 90, 3)
    return (x0, y0, x1, y1)


# ------------------------------------------------------------------------------ ruined masonry helpers
def broken_wall(S, a, b, z0, h, th, mat, seed, gaps=True):
    (ax, ay), (bx_, by_) = a, b
    L = math.dist(a, b); ux, uy = (bx_ - ax) / L, (by_ - ay) / L
    def fn(X, Y, Z):
        t = (X - ax) * ux + (Y - ay) * uy; s = -(X - ax) * uy + (Y - ay) * ux
        top = z0 + h * (.35 + .75 * jag(X, Y, seed, 7))
        gap = (jag(X + 300, Y, seed + 1, 18) > .78) if gaps else False
        return (t > 0) & (t < L) & (np.abs(s) < th / 2) & (Z < top) & ~(gap & (Z > z0 + 3))
    S.fill_fn((min(ax, bx_) - th, min(ay, by_) - th, z0, max(ax, bx_) + th, max(ay, by_) + th, z0 + h * 1.15), fn, mat)


def broken_tower(S, cx, cy, z0, h, r, mat, seed, square=False):
    def fn(X, Y, Z):
        d = np.maximum(np.abs(X - cx), np.abs(Y - cy)) if square else np.hypot(X - cx, Y - cy)
        ring = (d < r) & (d > r - 3.5)
        top = z0 + h * (.55 + .5 * jag(X, Y, seed, 4)) * np.where(np.arctan2(Y - cy, X - cx) > .3, 1, .75)
        win_ = (np.abs(((Z - z0) % 22) - 11) < 4) & (np.abs(np.arctan2(Y - cy, X - cx) - 1.2) < .25)
        return ring & (Z < top) & ~win_
    S.fill_fn((cx - r, cy - r, z0, cx + r, cy + r, z0 + h * 1.1), fn, mat)


def ruined_arch(S, x, y, z0, w, h, axis, mat, seed, broken=.0, th=4):
    """pointed (gothic) arch: two piers and the pointed head; axis = 'x' -> arch spans along x"""
    def fn(X, Y, Z):
        u = (X - x) if axis == 'x' else (Y - y); s = (Y - y) if axis == 'x' else (X - x)
        inside = np.abs(s) < th / 2
        zz = Z - z0
        r = w * .62; cxl, cxr = -w / 2 + r, w / 2 - r          # two arc centres -> pointed head
        spring = h - w * .55
        outer = (np.abs(u) <= w / 2 + 3) & (zz < spring)
        head = (zz >= spring) & (np.hypot(u - cxl, zz - spring) <= r + 3) & (np.hypot(u - cxr, zz - spring) <= r + 3) & (zz < h + 3)
        hole_low = (np.abs(u) < w / 2) & (zz < spring)
        hole_head = (zz >= spring) & (np.hypot(u - cxl, zz - spring) <= r) & (np.hypot(u - cxr, zz - spring) <= r)
        solid = (outer | head) & ~(hole_low | hole_head)
        if broken > 0:
            solid &= ~((u > w * (.5 - broken)) & (zz > h * (.45 + .4 * jag(X, Y, seed, 3))))
        return inside & solid
    span = w / 2 + 4
    bb = (x - span, y - th, z0, x + span, y + th, z0 + h + 4) if axis == 'x' else (x - th, y - span, z0, x + th, y + span, z0 + h + 4)
    S.fill_fn(bb, fn, mat)


def column(S, x, y, z0, h, r, mat, broken=True, seed=0):
    top = z0 + h * (.6 + .4 * random.Random(seed).random()) if broken else z0 + h
    S.cyl(x, y, z0, top, r, mat); S.box(x - r - 1, y - r - 1, z0, x + r + 1, y + r + 1, z0 + 2, mat)
    if not broken: S.box(x - r - 1, y - r - 1, top, x + r + 1, y + r + 1, top + 2, mat)


# ------------------------------------------------------------------------------ The Drowned Ruins
def drowned_ruins(S, c, z0, rnd):
    st, sd = S.byname['mstone'], S.byname['mstone_d']
    moss = S.byname['mstone_moss'] if 'mstone_moss' in S.byname else S.mat('mstone_moss', T.ashlar('#5E6658', '#2C302A', bh=3, var=.16))
    cx, cy = c
    # outer broken curtain with towers
    ring = [(cx - 110, cy - 70), (cx + 60, cy - 90), (cx + 120, cy - 10), (cx + 90, cy + 80), (cx - 40, cy + 95), (cx - 120, cy + 30)]
    for k in range(len(ring)):
        a, b = ring[k], ring[(k + 1) % len(ring)]
        broken_wall(S, a, b, z0, 34, 6, st if k % 2 else moss, 50 + k)
        broken_tower(S, a[0], a[1], z0, 58 + 14 * (k % 3), 11, sd if k % 2 else st, 70 + k, square=(k % 3 == 1))
    # central hall: two tall ruined gable walls with great arched windows
    hx0, hx1, hy0, hy1 = cx - 50, cx + 30, cy - 34, cy + 6
    for yy, sh in ((hy0, 0), (hy1, 1)):
        S.fill_fn((hx0, yy - 3, z0, hx1, yy + 3, z0 + 110),
                  lambda X, Y, Z, yy=yy: (np.abs(Y - yy) < 3) & (Z < z0 + 70 + (40 - np.abs(X - (hx0 + hx1) / 2) * 1.0) * (1 - .6 * (jag(X, Y, 90, 6) > .7))) & (Z < z0 + 112), st)
        for a in np.linspace(hx0 + 10, hx1 - 18, 3):
            S.fill_fn((a, yy - 4, z0 + 14, a + 9, yy + 4, z0 + 60),
                      lambda X, Y, Z, a=a: ((Z < z0 + 44) | (np.hypot(X - a - 4.5, Z - z0 - 44) < 4.5 + 2) & (Z < z0 + 56)) & (np.abs(X - a - 4.5) < 4.5), 0)
    broken_wall(S, (hx0, hy0), (hx0, hy1), z0, 60, 5, st, 91)
    broken_wall(S, (hx1, hy0), (hx1, hy1), z0, 44, 5, st, 92, gaps=False)
    # big gate arch at the south-west, two flanking towers, a stair down to the river
    ruined_arch(S, cx - 40, cy + 95, z0, 22, 52, 'x', st, 5)
    for dx in (-58, -22): broken_tower(S, cx + dx, cy + 95, z0, 70, 9, sd, 80 + int(dx), square=True)
    for i in range(14):
        S.box(cx - 52 - i * 3, cy + 100 + i * 3, z0 - (i + 1) * 4, cx - 28 - i * 3, cy + 104 + i * 3, z0 - i * 4, st)
    # fallen columns, rubble
    for k in range(12):
        x, y = cx + rnd.uniform(-90, 80), cy + rnd.uniform(-60, 80)
        column(S, x, y, z0, rnd.uniform(14, 34), 2.6, rnd.choice((st, moss)), True, k)
    for k in range(30):
        S.ell(cx + rnd.uniform(-120, 120), cy + rnd.uniform(-90, 100), z0, rnd.uniform(2, 5), rnd.uniform(2, 4), 2.5, rnd.choice((st, sd, moss)))
    # the relic glow: blue light from inside the hall and the gate
    glow = S.mat('relic_glow', T.glow('#7FC8FF', 1.6), block=False, outline=False)
    for (gx, gy, gz) in ((cx - 10, cy - 14, z0 + 4), (cx - 40, cy + 92, z0 + 10)):
        S.ell(gx, gy, gz, 3, 3, 6, glow)
        S.light(gx, gy, gz + 8, '#6FB8FF', 2.6, 150, 3)
    S.light(cx - 10, cy - 14, z0 + 50, '#4A8AE0', 1.2, 200, 6)


# ------------------------------------------------------------------------------ The Fallen Shrine
def fallen_shrine(S, c, z0, rnd):
    st, moss = S.byname['mstone_l'], S.byname.get('mstone_moss') or S.mat('mstone_moss', T.ashlar('#5E6658', '#2C302A', bh=3, var=.16))
    cx, cy = c
    S.box(cx - 26, cy - 20, z0, cx + 26, cy + 20, z0 + 3, st)
    for i in range(3): S.box(cx - 30 - i * 3, cy + 20 + i * 3, z0 - i * 2, cx + 30 + i * 3, cy + 23 + i * 3, z0 + 3 - i * 2, st)
    ruined_arch(S, cx - 6, cy - 12, z0 + 3, 20, 56, 'x', st, 7, broken=.0)
    ruined_arch(S, cx + 18, cy + 6, z0 + 3, 14, 40, 'y', moss, 8, broken=.35)
    for (dx, dy) in ((-22, 10), (-22, -12), (22, -16)):
        column(S, cx + dx, cy + dy, z0 + 3, 30, 2.4, st, True, int(dx * dy))
    # robed statue under the arch and votive candles
    S.cyl(cx - 6, cy - 12, z0 + 3, z0 + 6, 4, st)
    S.cone(cx - 6, cy - 12, z0 + 6, z0 + 26, 4.5, 2.5, S.byname['statue'] if 'statue' in S.byname else st)
    S.ell(cx - 6, cy - 12, z0 + 29, 2.6, 2.6, 3.2, S.byname['statue'] if 'statue' in S.byname else st)
    for k in range(5):
        x, y = cx - 14 + k * 4, cy - 2 + (k % 2) * 3
        S.box(x - .5, y - .5, z0 + 3, x + .5, y + .5, z0 + 6, m(S, 'wax')); S.box(x - .5, y - .5, z0 + 6, x + .5, y + .5, z0 + 7, m(S, 'torchflame'))
    S.light(cx - 8, cy + 2, z0 + 10, '#FFD890', 1.4, 90, 2)
    for k in range(14):
        S.ell(cx + rnd.uniform(-40, 40), cy + rnd.uniform(-30, 34), z0 + 1, rnd.uniform(2, 4), rnd.uniform(2, 3), 2, rnd.choice((st, moss)))


# ------------------------------------------------------------------------------ Greenholt
def cottage(S, b, G, smoke, rnd, kind=0):
    x0, y0, x1, y1 = b
    walls = (S.byname['mplaster'], S.byname['mstone'], m(S, 'pine_plank'))[kind % 3]
    S.box(x0, y0, G, x1, y1, G + 14, walls); S.box(x0, y0, G, x1, y1, G + 2, S.byname['mstone_d'])
    ridge = 'x' if (x1 - x0) >= (y1 - y0) else 'y'
    rc = ('#6E5A32', '#5A3226', '#34384A')[rnd.randrange(3)]
    zt = roof(S, x0, y0, x1, y1, G + 14, f'w_cot{int(x0)}_{int(y0)}', rc, 'gable', ridge, slope=1.0, oh=3, thick=3, wall=walls)
    if rc == '#6E5A32':
        for sd in ('py', 'my', 'px', 'mx'):
            k = f'w_cot{int(x0)}_{int(y0)}_{sd}'
            if k in S.byname: S.mats[S.byname[k]].tex = T.thatch('#6A5630')
    wmb.barge(S, (x0, y0, x1, y1), G + 14, ridge, 1.0, 3)
    door(S, 'y', x0 + (x1 - x0) * .25, G + 1, 4, 8, y1, arch=False)
    win(S, 'y', x0 + (x1 - x0) * .6, G + 5, 4, 5, y1, shutters=True, light=.35 if rnd.random() < .7 else 0)
    win(S, 'x', y0 + (y1 - y0) * .4, G + 5, 4, 5, x1, shutters=True)
    chimney(S, x0 + 2, y0 + 2, G + 14, int(zt) + 2, smoke)


def windmill(S, wm, wz):
    S.cone(wm[0], wm[1], wz, wz + 46, 11, 7, m(S, 'plaster')); S.cone(wm[0], wm[1], wz + 46, wz + 60, 9, 1, S.mat('w_millroof', T.roof('#3A2C22')))
    hub = (wm[0], wm[1] + 9, wz + 44)
    for ang in (.4, .4 + math.pi / 2, .4 + math.pi, .4 + 3 * math.pi / 2):
        ex_, ez_ = hub[0] + math.cos(ang) * 34, hub[2] + math.sin(ang) * 34
        S.fill_fn((min(hub[0], ex_) - 6, hub[1] - 1, min(hub[2], ez_) - 6, max(hub[0], ex_) + 6, hub[1] + 2, max(hub[2], ez_) + 6),
                  lambda X, Y, Z, ang=ang: (np.abs(-(X - hub[0]) * math.sin(ang) + (Z - hub[2]) * math.cos(ang)) < 3.5) & (((X - hub[0]) * math.cos(ang) + (Z - hub[2]) * math.sin(ang)) > 3) & (((X - hub[0]) * math.cos(ang) + (Z - hub[2]) * math.sin(ang)) < 34), m(S, 'linen'))
        S.fill_fn((min(hub[0], ex_) - 2, hub[1] - 1, min(hub[2], ez_) - 2, max(hub[0], ex_) + 2, hub[1] + 3, max(hub[2], ez_) + 2),
                  lambda X, Y, Z, ang=ang: (np.abs(-(X - hub[0]) * math.sin(ang) + (Z - hub[2]) * math.cos(ang)) < 1) & (((X - hub[0]) * math.cos(ang) + (Z - hub[2]) * math.sin(ang)) > 0) & (((X - hub[0]) * math.cos(ang) + (Z - hub[2]) * math.sin(ang)) < 35), m(S, 'darkwood'))
    S.box(wm[0] - 2, wm[1] + 6, wz + 10, wm[0] + 2, wm[1] + 11, wz + 18, m(S, 'glass_lit')); S.light(wm[0], wm[1] + 18, wz + 14, '#FFB060', 1.2, 80, 2)


def haystack(S, x, y, z):
    S.ell(x, y, z + 3, 4, 4, 4.5, m(S, 'straw'))


# ------------------------------------------------------------------------------ marsh
def dead_tree(S, x, y, z0, hgt, seed):
    rr = random.Random(seed); bk = m(S, 'bark')
    S.box(x - 1.5, y - 1.5, z0 - 2, x + 1.5, y + 1.5, z0 + hgt, bk)
    for b_ in range(5):
        a_ = rr.uniform(0, 6.28); zb = z0 + hgt * rr.uniform(.45, .95); ln = hgt * rr.uniform(.25, .5); up = rr.uniform(.3, .9)
        for t_ in np.linspace(0, ln, max(2, int(ln))):
            S.box(x + math.cos(a_) * t_ - 1, y + math.sin(a_) * t_ - 1, zb + up * t_ - 1, x + math.cos(a_) * t_ + 1, y + math.sin(a_) * t_ + 1, zb + up * t_ + 1, bk)


def wreck(S, x, y, z, ang, L=56, Wd=18):
    ca, sa = math.cos(ang), math.sin(ang)
    oak = m(S, 'darkwood')
    def hull(X, Y, Z):
        u = ((X - x) * ca + (Y - y) * sa) / (L / 2); w = (-(X - x) * sa + (Y - y) * ca) / (Wd / 2)
        zz = Z - z + u * 3                      # tilted: bow raised
        shape = u ** 2 + w ** 2 / (1 - .5 * np.clip(zz / 10, 0, 1)) < 1
        shell = shape & ((u ** 2 + w ** 2 > .62) | (zz < 1))
        ribs = (np.floor((u + 1) * 7) % 2 == 0) | (zz < 6)
        broken = (u > .35) & (zz > 4) & (w > 0)
        return shell & (zz > -6) & (zz < 12) & ribs & ~broken
    S.fill_fn((x - L, y - L, z - 8, x + L, y + L, z + 16), hull, oak)
    S.box(x - 1, y - 1, z, x + 1, y + 1, z + 34, oak)
    S.fill_fn((x - 2, y - 14, z + 22, x + 2, y + 2, z + 34), lambda X, Y, Z: (np.abs(X - x) < .8) & (Y < y) & (Y > y - 12 + (Z - z - 22) * .4) & (T.vn2(Y, Z, 3, 4) > .35), m(S, 'linen'))
