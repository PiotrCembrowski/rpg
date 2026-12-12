"""Detailed miniature buildings for the world map (world units; render at 1 unit per voxel)."""
import math, random
import numpy as np
import tex as T
from props import m
from town2 import roof


def M(S, name, tex, **kw):
    return S.byname[name] if name in S.byname else S.mat(name, tex, **kw)


def mats(S, G=24):
    M(S, 'mstone', T.ashlar('#7E7A72', '#3A3734', bh=3, var=.12))
    M(S, 'mstone_d', T.ashlar('#56534E', '#262420', bh=3, var=.12))
    M(S, 'mstone_l', T.ashlar('#9A968E', '#4A4744', bh=3, var=.1))
    M(S, 'mquoin', T.ashlar('#A8A498', '#5A5650', bh=4, var=.06))
    M(S, 'mplaster', T.plaster('#B4A88E', .07, stain_k=.3))
    M(S, 'mtudor1', T.tudor('#B6AA8E', '#2A1E16', post=6, lines=(G + 16, G + 30)))
    M(S, 'mtudor2', T.tudor('#A8A08E', '#2E2018', post=5, lines=(G + 16, G + 30)))
    M(S, 'mdoor', T.planks('#4A3020', pw=2, along='y'))
    M(S, 'mbrick', T.brick('#6E4436', '#2C2420', bw=4, bh=2, var=.1))
    M(S, 'mflower', T.leaves('#3A5A2A', '#8A4A5A', '#1E2E16'), outline=False)
    M(S, 'mlouver', T.planks('#2A2018', pw=1.5, along='x'))
    M(S, 'mthatch', T.thatch('#6E5A32'))


def win(S, face, a, z, w, h, plane, glass='glass_lit', arch=False, shutters=False, mull=True, sill='mstone_d', light=0., col='#FFB060'):
    g = S.byname[glass] if glass in S.byname else m(S, glass)
    dw = m(S, 'darkwood'); sl = S.byname[sill] if sill in S.byname else m(S, sill)
    if face == 'y':
        S.box(a, plane - 1, z, a + w, plane, z + h, g)
        if arch: S.fill_fn((a, plane - 1, z + h, a + w, plane, z + h + w / 2 + 1), lambda X, Y, Z: (X - a - w / 2) ** 2 + (Z - z - h) ** 2 <= (w / 2) ** 2, g)
        if mull and w >= 4: S.box(a + w / 2 - .5, plane - .5, z, a + w / 2 + .5, plane, z + h + (w / 2 if arch else 0), dw)
        S.box(a - 1, plane, z - 1, a + w + 1, plane + 1, z, sl)
        if not arch: S.box(a - 1, plane, z + h, a + w + 1, plane + 1, z + h + 1, sl)
        if shutters:
            S.box(a - 2, plane, z, a - 1, plane + 1, z + h, m(S, 'pine_plank')); S.box(a + w + 1, plane, z, a + w + 2, plane + 1, z + h, m(S, 'pine_plank'))
        if light: S.light(a + w / 2, plane + 6, z + h / 2, col, light, 60, 2)
    else:
        S.box(plane - 1, a, z, plane, a + w, z + h, g)
        if arch: S.fill_fn((plane - 1, a, z + h, plane, a + w, z + h + w / 2 + 1), lambda X, Y, Z: (Y - a - w / 2) ** 2 + (Z - z - h) ** 2 <= (w / 2) ** 2, g)
        if mull and w >= 4: S.box(plane - .5, a + w / 2 - .5, z, plane, a + w / 2 + .5, z + h + (w / 2 if arch else 0), dw)
        S.box(plane, a - 1, z - 1, plane + 1, a + w + 1, z, sl)
        if not arch: S.box(plane, a - 1, z + h, plane + 1, a + w + 1, z + h + 1, sl)
        if shutters:
            S.box(plane, a - 2, z, plane + 1, a - 1, z + h, m(S, 'pine_plank')); S.box(plane, a + w + 1, z, plane + 1, a + w + 2, z + h, m(S, 'pine_plank'))
        if light: S.light(plane + 6, a + w / 2, z + h / 2, col, light, 60, 2)


def door(S, face, a, z, w, h, plane, arch=True, step=True):
    d = S.byname['mdoor']; dw = m(S, 'darkwood')
    if face == 'y':
        S.box(a, plane - 1, z, a + w, plane, z + h, d)
        if arch: S.fill_fn((a, plane - 1, z + h, a + w, plane, z + h + w / 2 + 1), lambda X, Y, Z: (X - a - w / 2) ** 2 + (Z - z - h) ** 2 <= (w / 2) ** 2, d)
        S.box(a - 1, plane, z, a, plane + 1, z + h, dw); S.box(a + w, plane, z, a + w + 1, plane + 1, z + h, dw)
        if step: S.box(a - 2, plane, z - 1, a + w + 2, plane + 3, z, S.byname['mstone'])
    else:
        S.box(plane - 1, a, z, plane, a + w, z + h, d)
        if arch: S.fill_fn((plane - 1, a, z + h, plane, a + w, z + h + w / 2 + 1), lambda X, Y, Z: (Y - a - w / 2) ** 2 + (Z - z - h) ** 2 <= (w / 2) ** 2, d)
        S.box(plane, a - 1, z, plane + 1, a, z + h, dw); S.box(plane, a + w, z, plane + 1, a + w + 1, z + h, dw)
        if step: S.box(plane, a - 2, z - 1, plane + 3, a + w + 2, z, S.byname['mstone'])


def chimney(S, x, y, z0, z1, smoke=None, mat='mbrick'):
    S.box(x, y, z0, x + 4, y + 4, z1, S.byname[mat]); S.box(x - 1, y - 1, z1, x + 5, y + 5, z1 + 2, S.byname['mstone_d'])
    S.box(x + 1, y + 1, z1 + 2, x + 3, y + 3, z1 + 4, m(S, 'copper'))
    if smoke is not None: smoke.append((x + 2, y + 2, z1 + 4))


def barge(S, b, z0, ridge, slope, oh):
    """dark barge boards along the visible gable edge"""
    x0, y0, x1, y1 = b; dw = m(S, 'darkwood')
    if ridge == 'x':
        yc, half = (y0 + y1) / 2, (y1 - y0) / 2 + oh
        S.fill_fn((x1 + oh - 1, y0 - oh, z0 - oh * slope - 2, x1 + oh + 1, y1 + oh, z0 + half * slope + 2),
                  lambda X, Y, Z: np.abs(Z - (z0 + (half - np.abs(Y - yc)) * slope) + 1.5) < 1.1, dw)
    else:
        xc, half = (x0 + x1) / 2, (x1 - x0) / 2 + oh
        S.fill_fn((x0 - oh, y1 + oh - 1, z0 - oh * slope - 2, x1 + oh, y1 + oh + 1, z0 + half * slope + 2),
                  lambda X, Y, Z: np.abs(Z - (z0 + (half - np.abs(X - xc)) * slope) + 1.5) < 1.1, dw)


# ------------------------------------------------------------------------------ Ashford
def town_hall(S, b, G, smoke):
    x0, y0, x1, y1 = b; st, sd, q = S.byname['mstone'], S.byname['mstone_d'], S.byname['mquoin']
    H = 44
    S.box(x0, y0, G, x1, y1, G + H, st)
    S.box(x0 - 1, y0 - 1, G, x1 + 1, y1 + 1, G + 5, sd)
    S.box(x0 - 1, y0 - 1, G + 21, x1 + 1, y1 + 1, G + 23, sd)
    S.box(x0 - 2, y0 - 2, G + H - 2, x1 + 2, y1 + 2, G + H + 1, sd)
    for z in range(G + 5, G + H - 2, 4):
        w = 4 if (z // 4) % 2 else 3
        for (cx, cy) in ((x1, y1), (x1, y0), (x0, y1)):
            S.box(cx - w, cy - 1, z, cx + 1, cy + 1, z + 3, q); S.box(cx - 1, cy - w, z, cx + 1, cy + 1, z + 3, q)
    xc = x0 + .5 * (x1 - x0)
    for row, z in enumerate((G + 8, G + 27)):
        for a in np.arange(x0 + 6, x1 - 8, 9):
            if abs(a + 2 - xc) < 16: continue
            win(S, 'y', a, z, 4, 9, y1, arch=True, light=.35 if row == 0 and int(a) % 2 else 0)
        for a in np.arange(y0 + 6, y1 - 8, 9):
            win(S, 'x', a, z, 4, 9, x1, arch=True, light=.35 if row == 0 and int(a) % 2 else 0)
    # portico with columns and a pediment, double door, steps
    px0, px1 = xc - 14, xc + 14
    S.box(px0, y1, G, px1, y1 + 8, G + 3, st)
    for i in range(3): S.box(px0 - 2 - i * 2, y1 + 8 + i * 3, G - i, px1 + 2 + i * 2, y1 + 11 + i * 3, G + 2 - i, st)
    for cx_ in np.linspace(px0 + 2, px1 - 2, 4): S.cyl(cx_, y1 + 6, G + 3, G + 22, 1.6, S.byname['mquoin'])
    S.box(px0 - 1, y1, G + 22, px1 + 1, y1 + 9, G + 25, sd)
    S.fill_fn((px0 - 1, y1, G + 25, px1 + 1, y1 + 9, G + 34), lambda X, Y, Z: (Z - G - 25) < 9 * (1 - np.abs(X - xc) / 15), st)
    S.fill_fn((px0 - 2, y1 + 8, G + 25, px1 + 2, y1 + 10, G + 35), lambda X, Y, Z: np.abs((Z - G - 25) - 9 * (1 - np.abs(X - xc) / 16)) < 1, sd)
    door(S, 'y', xc - 4, G + 3, 8, 11, y1, arch=True, step=False)
    win(S, 'y', xc - 3, G + 27, 6, 9, y1, arch=True, light=0)
    S.light(xc, y1 + 12, G + 10, '#FFB060', .9, 70, 3)
    for bx in (px0 - 6, px1 + 2):
        S.box(bx, y1, G + 24, bx + 4, y1 + 1, G + 40, m(S, 'redcloth')); S.box(bx + 1.5, y1, G + 28, bx + 2.5, y1 + 1.5, G + 36, m(S, 'gold'))
    zt = roof(S, x0, y0, x1, y1, G + H + 1, 'w_hall', '#2E3240', 'hip', slope=.55, oh=3, thick=4, wall=st)
    # dormers on the visible roof slopes
    for a in (x0 + 18, x1 - 24):
        S.box(a, y1 - 10, G + H, a + 6, y1 - 2, G + H + 9, st); win(S, 'y', a + 1, G + H + 1, 4, 5, y1 - 2, mull=False)
        roof(S, a, y1 - 10, a + 6, y1 - 2, G + H + 9, f'w_dm{int(a)}', '#2E3240', 'gable', 'y', slope=1.0, oh=1, thick=2)
    for a in (y0 + 18, y1 - 24):
        S.box(x1 - 10, a, G + H, x1 - 2, a + 6, G + H + 9, st); win(S, 'x', a + 1, G + H + 1, 4, 5, x1 - 2, mull=False)
        roof(S, x1 - 10, a, x1 - 2, a + 6, G + H + 9, f'w_dmx{int(a)}', '#2E3240', 'gable', 'x', slope=1.0, oh=1, thick=2)
    # clock cupola: base with clock faces, arched lantern, cap and gilded finial
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    base = int(zt) - 6
    S.box(cx - 10, cy - 10, G + H, cx + 10, cy + 10, base + 16, st)
    S.box(cx - 11, cy - 11, base + 16, cx + 11, cy + 11, base + 18, sd)
    for face in ('x', 'y'):
        cz = base + 9
        if face == 'y':
            S.fill_fn((cx - 6, cy + 9, cz - 6, cx + 6, cy + 11, cz + 6), lambda X, Y, Z: (X - cx) ** 2 + (Z - cz) ** 2 <= 25, m(S, 'clock'))
            S.fill_fn((cx - 7, cy + 9, cz - 7, cx + 7, cy + 12, cz + 7), lambda X, Y, Z: np.abs(np.hypot(X - cx, Z - cz) - 5.6) < .8, m(S, 'gold'))
            S.box(cx - .5, cy + 10.5, cz, cx + .5, cy + 11.2, cz + 4, m(S, 'iron')); S.box(cx, cy + 10.5, cz - .5, cx + 3, cy + 11.2, cz + .5, m(S, 'iron'))
        else:
            S.fill_fn((cx + 9, cy - 6, cz - 6, cx + 11, cy + 6, cz + 6), lambda X, Y, Z: (Y - cy) ** 2 + (Z - cz) ** 2 <= 25, m(S, 'clock'))
            S.fill_fn((cx + 9, cy - 7, cz - 7, cx + 12, cy + 7, cz + 7), lambda X, Y, Z: np.abs(np.hypot(Y - cy, Z - cz) - 5.6) < .8, m(S, 'gold'))
            S.box(cx + 10.5, cy - .5, cz, cx + 11.2, cy + .5, cz + 4, m(S, 'iron'))
    S.light(cx, cy + 20, base + 9, '#E8E0C0', .4, 40, 4); S.light(cx + 20, cy, base + 9, '#E8E0C0', .4, 40, 4)
    lz = base + 18
    for (dx, dy) in ((-8, -8), (6, -8), (-8, 6), (6, 6)): S.box(cx + dx, cy + dy, lz, cx + dx + 2, cy + dy + 2, lz + 12, st)
    S.box(cx - 5, cy - 5, lz, cx + 5, cy + 5, lz + 10, m(S, 'glass_lit_dim'))
    S.box(cx - 10, cy - 10, lz + 12, cx + 10, cy + 10, lz + 14, sd)
    roof(S, cx - 10, cy - 10, cx + 10, cy + 10, lz + 14, 'w_cup', '#2A2C34', 'hip', slope=1.6, oh=1, thick=3)
    ft = lz + 14 + 1.6 * 11
    S.box(cx - .5, cy - .5, ft - 2, cx + .5, cy + .5, ft + 8, m(S, 'gold')); S.ell(cx, cy, ft + 3, 1.6, 1.6, 1.6, m(S, 'gold'))
    for (x, y) in ((x0 + 8, y0 + 10), (x1 - 14, y0 + 8)): chimney(S, x, y, G + H, int(zt) - 4, smoke)
    return zt


def house(S, b, G, ridge, roofc, lower, upper, name, smoke, door_face='y', sign=False, h1=16, h2=14, jetty=2):
    x0, y0, x1, y1 = b
    lo, up = S.byname[lower], S.byname[upper]
    S.box(x0, y0, G, x1, y1, G + h1, lo)
    S.box(x0, y0, G, x1, y1, G + 2, S.byname['mstone_d'])
    S.box(x0, y0, G + h1, x1 + jetty, y1 + jetty, G + h1 + h2, up)
    dw = m(S, 'darkwood')
    S.box(x0, y1, G + h1 - 1, x1 + jetty, y1 + jetty, G + h1 + 1, dw); S.box(x1, y0, G + h1 - 1, x1 + jetty, y1 + jetty, G + h1 + 1, dw)
    for (cx, cy) in ((x1, y1),): S.box(cx - 1, cy - 1, G, cx + 1, cy + 1, G + h1, dw)
    W_, D_ = x1 - x0, y1 - y0
    dpos = x0 + W_ * .3
    door(S, 'y', dpos, G + 1, 5, 9, y1, arch=False)
    for a in np.arange(x0 + 4, x1 - 6, 9):
        if abs(a - dpos) < 8: continue
        win(S, 'y', a, G + 6, 4, 6, y1, shutters=True, light=.3)
    for a in np.arange(y0 + 4, y1 - 6, 9):
        win(S, 'x', a, G + 6, 4, 6, x1, shutters=True)
    for a in np.arange(x0 + 4, x1 - 4, 8):
        win(S, 'y', a, G + h1 + 4, 4, 6, y1 + jetty, sill='darkwood')
        S.box(a - .5, y1 + jetty, G + h1 + 2.5, a + 4.5, y1 + jetty + 1.5, G + h1 + 4, S.byname['mflower'])
    for a in np.arange(y0 + 4, y1 - 4, 8):
        win(S, 'x', a, G + h1 + 4, 4, 6, x1 + jetty, sill='darkwood')
    slope, oh = 1.0, 3
    bb = (x0, y0, x1 + jetty, y1 + jetty)
    zt = roof(S, *bb, G + h1 + h2, name, roofc, 'gable', ridge, slope=slope, oh=oh, thick=3, wall=up)
    barge(S, bb, G + h1 + h2, ridge, slope, oh)
    chimney(S, x0 + 3, y0 + 3, G + h1, int(zt) + 3, smoke)
    if sign:
        S.box(dpos + 7, y1, G + 13, dpos + 8, y1 + 7, G + 14, m(S, 'iron'))
        S.box(dpos + 7, y1 + 3, G + 8, dpos + 8.5, y1 + 7, G + 13, m(S, 'oak')); S.cyl(dpos + 7.7, y1 + 5, G + 9, G + 12, 1.2, m(S, 'pewter'))
        S.box(dpos - 3, y1, G + 9, dpos - 1, y1 + 2, G + 11, m(S, 'lamp_glass')); S.light(dpos - 2, y1 + 5, G + 10, '#FFB060', 1.1, 60, 2)
    return zt


def market(S, b, G, smoke):
    x0, y0, x1, y1 = b
    up = S.byname['mtudor2']; dw = m(S, 'darkwood')
    S.box(x0, y0, G, x1, y1 - 6, G + 15, S.byname['mstone'])
    for a in np.linspace(x0, x1 - 2, 6): S.box(a, y1 - 2, G, a + 2, y1, G + 15, dw)
    S.box(x0, y0, G + 15, x1, y1, G + 28, up); S.box(x0, y1 - 1, G + 14, x1, y1 + 1, G + 16, dw)
    for a in np.arange(x0 + 4, x1 - 4, 8): win(S, 'y', a, G + 19, 4, 6, y1, sill='darkwood')
    roof(S, x0, y0, x1, y1, G + 28, 'w_mk', '#2E3448', 'gable', 'x', slope=.9, oh=3, thick=3, wall=up)
    S.fill_fn((x0 - 1, y1, G + 9, x1 + 1, y1 + 12, G + 17), lambda X, Y, Z: np.abs((Z - G - 15) + (Y - y1) * .5) < .9, m(S, 'awning'))
    for a in np.linspace(x0 + 2, x1 - 8, 4):
        S.box(a, y1 - 5, G, a + 7, y1 - 1, G + 6, m(S, 'pine_plank'))
        k = random.Random(int(a)).choice(('apple', 'cheese', 'bread', 'herb'))
        for j in range(4): S.ell(a + 1.5 + (j % 2) * 3.5, y1 - 3.5 + (j // 2) * 1.5, G + 7, 1.4, 1, 1, m(S, k))
    S.light((x0 + x1) / 2, y1 + 4, G + 8, '#FFB060', .8, 60, 3)


def hut(S, b, G, smoke):
    x0, y0, x1, y1 = b
    S.box(x0, y0, G, x1, y1, G + 14, m(S, 'pine_plank')); S.box(x0, y0, G, x1, y1, G + 2, S.byname['mstone_d'])
    zt = roof(S, x0, y0, x1, y1, G + 14, 'w_th', '#6E5A32', 'gable', 'x', slope=1.1, oh=4, thick=5, wall=m(S, 'pine_plank'))
    for sd in ('py', 'my'): S.mats[S.byname[f'w_th_{sd}']].tex = T.thatch('#6A5630')
    win(S, 'y', x0 + (x1 - x0) * .55, G + 5, 4, 5, y1, glass='glass_green', light=.6, col='#70C060')
    door(S, 'x', y0 + (y1 - y0) * .35, G + 1, 4, 9, x1, arch=False)
    for i in range(6): S.box(x0 + 2 + i * .5, y0 + 2, G + 14 + i * 3, x0 + 6 + i * .5, y0 + 6, G + 17 + i * 3, S.byname['mstone_d'])
    smoke.append((x0 + 6, y0 + 4, G + 32))
    for r in range(3):
        for c in range(6): S.ell(x1 + 6 + c * 3, y0 + 4 + r * 5, G + 1, 1.2, 1.2, 1.3, m(S, 'herb'))
    S.ell(x1 + 6, y1 + 6, G + 3, 3, 3, 2.6, m(S, 'iron')); S.box(x1 + 4, y1 + 4, G + 5, x1 + 8, y1 + 8, G + 6, m(S, 'green_glow'))
    S.light(x1 + 6, y1 + 6, G + 9, '#70C060', 1.0, 50, 2)


def chapel_small(S, b, G):
    x0, y0, x1, y1 = b; sl = S.byname['mstone_l']
    S.box(x0, y0, G, x1, y1, G + 28, sl)
    for a in np.arange(x0 + 4, x1 - 20, 9):
        S.box(a - 1, y1, G, a + 2, y1 + 2, G + 22, sl)
        win(S, 'y', a + 3, G + 7, 3, 12, y1, glass='glass_red_lit', arch=True, mull=False, light=.35, col='#C03028')
    roof(S, x0, y0, x1, y1, G + 28, 'w_ch', '#2E3242', 'gable', 'x', slope=1.1, oh=2, thick=3, wall=sl)
    yc = (y0 + y1) / 2
    TT = G + 84
    S.box(x1 - 14, yc - 7, G, x1 - 1, yc + 7, TT, sl)
    for z in (G + 28, G + 60, TT - 2): S.box(x1 - 15, yc - 8, z, x1, yc + 8, z + 2, S.byname['mstone_d'])
    for d in (-4, 1): S.box(x1 - 1.5, yc + d, G + 66, x1, yc + d + 3, G + 78, S.byname['mlouver'])
    for d in (-11, -6): S.box(x1 - 14 - d - 3, yc + 6.5, G + 66, x1 - 14 - d, yc + 7, G + 78, S.byname['mlouver'])
    roof(S, x1 - 14, yc - 7, x1 - 1, yc + 7, TT, 'w_cht', '#2E3040', 'hip', slope=2.8, oh=1, thick=3)
    ct = TT + 2.8 * 8
    S.box(x1 - 8, yc - .5, ct - 2, x1 - 7, yc + .5, ct + 8, m(S, 'gold')); S.box(x1 - 8, yc - 3, ct + 4, x1 - 7, yc + 3, ct + 5, m(S, 'gold'))
    door(S, 'x', yc - 3, G + 1, 6, 10, x1 - 1, arch=True)
    S.fill_fn((x1 - 1.5, yc - 4, G + 18, x1, yc + 4, G + 26), lambda X, Y, Z: (Y - yc) ** 2 + (Z - G - 22) ** 2 <= 12, m(S, 'glass_red_lit'))


# ------------------------------------------------------------------------------ Saint Jude's
def saint_jude(S, cc, PZ, rnd):
    sd, st, q = S.byname['mstone_d'], S.byname['mstone'], S.byname['mquoin']
    x0, x1, y0, y1 = cc[0] - 50, cc[0] + 34, cc[1] - 18, cc[1] + 18
    WH = 40
    S.box(x0, y0, PZ, x1, y1, PZ + WH, sd)
    S.box(x0 - 1, y0 - 1, PZ, x1 + 1, y1 + 1, PZ + 4, st)
    S.box(x0 - 1, y0 - 1, PZ + WH - 2, x1 + 1, y1 + 1, PZ + WH, st)
    for i, a in enumerate(np.arange(x0 + 2, x1 - 4, 14)):
        for (yy, sgn) in ((y1, 1), (y0, -1)):
            yb0, yb1 = (yy, yy + 5) if sgn > 0 else (yy - 5, yy)
            S.box(a, yb0, PZ, a + 4, yb1, PZ + 28, st)
            S.box(a, yb0 + (0 if sgn > 0 else 2), PZ + 28, a + 4, yb1 - (2 if sgn > 0 else 0), PZ + 36, st)
            S.cone(a + 2, (yb0 + yb1) / 2, PZ + 36, PZ + 50, 2.2, .3, st)
        if a + 9 < x1 - 2:
            win(S, 'y', a + 7, PZ + 9, 5, 20, y1, glass='glass_red_lit', arch=True, light=.55, col='#C03028')
            S.fill_fn((a + 7, y1 - 1, PZ + 31, a + 12, y1, PZ + 34), lambda X, Y, Z, a=a: (X - a - 9.5) ** 2 + (Z - PZ - 32.5) ** 2 < 2, m(S, 'glass_red_lit'))
    zt = roof(S, x0, y0, x1, y1, PZ + WH, 'w_sj', '#2A2E3A', 'gable', 'x', slope=1.4, oh=3, thick=4, wall=sd)
    rz = PZ + WH + 1.4 * 21
    for a in np.arange(x0, x1, 5): S.box(a, cc[1] - .5, rz - 1, a + 1, cc[1] + .5, rz + 3, m(S, 'iron'))
    # side porch on the visible flank
    pa = x0 + 24
    S.box(pa, y1, PZ, pa + 14, y1 + 10, PZ + 18, st)
    roof(S, pa, y1, pa + 14, y1 + 10, PZ + 18, 'w_sjp', '#2A2E3A', 'gable', 'y', slope=1.2, oh=1, thick=2, wall=st)
    door(S, 'y', pa + 4, PZ + 1, 6, 10, y1 + 10, arch=True)
    # west tower: buttressed, rose window, clock, belfry, parapet with pinnacles, spire with lucarnes
    tx0, tx1, ty0, ty1 = x1, x1 + 28, cc[1] - 14, cc[1] + 14
    TH = 108
    S.box(tx0, ty0, PZ, tx1, ty1, PZ + TH, sd)
    for (cx, cy) in ((tx1, ty1), (tx1 - 28, ty1), (tx1, ty0)):
        S.box(cx - 2, cy - 2, PZ, cx + 3, cy + 3, PZ + 60, st); S.box(cx - 1.5, cy - 1.5, PZ + 60, cx + 2.5, cy + 2.5, PZ + 96, st)
    for z in (PZ + 4, PZ + 44, PZ + 76, PZ + TH - 2): S.box(tx0 - 1, ty0 - 1, z, tx1 + 1, ty1 + 1, z + 2, st)
    ym = (ty0 + ty1) / 2
    door(S, 'x', ym - 4, PZ + 1, 8, 13, tx1, arch=True)
    for i in range(4): S.box(tx1 + i * 3, ym - 8 - i, PZ - 1 - i * 2, tx1 + 3 + i * 3, ym + 8 + i, PZ + 1 - i * 2, st)
    rc = PZ + 32
    S.fill_fn((tx1 - 1.5, ym - 7, rc - 7, tx1, ym + 7, rc + 7), lambda X, Y, Z: (Y - ym) ** 2 + (Z - rc) ** 2 <= 42, m(S, 'glass_red_lit'))
    S.fill_fn((tx1 - 1, ym - 9, rc - 9, tx1 + 1, ym + 9, rc + 9), lambda X, Y, Z: np.abs(np.hypot(Y - ym, Z - rc) - 7.4) < 1.1, st)
    S.fill_fn((tx1 - .8, ym - 7, rc - 7, tx1 + .5, ym + 7, rc + 7), lambda X, Y, Z: (np.hypot(Y - ym, Z - rc) < 6.6) & ((np.abs(Y - ym) < .6) | (np.abs(Z - rc) < .6) | (np.abs(np.hypot(Y - ym, Z - rc) - 2.4) < .6)), st)
    S.light(tx1 + 8, ym, rc, '#C03028', .8, 70, 3)
    for face, a in (('x', ym), ('y', (tx0 + tx1) / 2)):
        cz = PZ + 62
        if face == 'x':
            S.fill_fn((tx1 - 1, a - 5, cz - 5, tx1 + 1, a + 5, cz + 5), lambda X, Y, Z: (Y - a) ** 2 + (Z - cz) ** 2 <= 16, m(S, 'pewter'))
            S.fill_fn((tx1 - 1, a - 6, cz - 6, tx1 + 1.5, a + 6, cz + 6), lambda X, Y, Z: np.abs(np.hypot(Y - a, Z - cz) - 4.6) < .7, m(S, 'gold'))
            S.box(tx1 + 1, a - .5, cz, tx1 + 1.6, a + .5, cz + 3, m(S, 'gold'))
            for d in (-5, 3): S.box(tx1 - 1.5, a + d, PZ + 82, tx1, a + d + 3, PZ + 100, S.byname['mlouver'])
        else:
            S.fill_fn((a - 5, ty1 - 1, cz - 5, a + 5, ty1 + 1, cz + 5), lambda X, Y, Z: (X - a) ** 2 + (Z - cz) ** 2 <= 16, m(S, 'pewter'))
            S.fill_fn((a - 6, ty1 - 1, cz - 6, a + 6, ty1 + 1.5, cz + 6), lambda X, Y, Z: np.abs(np.hypot(X - a, Z - cz) - 4.6) < .7, m(S, 'gold'))
            S.box(a - .5, ty1 + 1, cz, a + .5, ty1 + 1.6, cz + 3, m(S, 'gold'))
            for d in (-5, 3): S.box(a + d, ty1 - 1.5, PZ + 82, a + d + 3, ty1, PZ + 100, S.byname['mlouver'])
    S.box(tx0 - 1, ty0 - 1, PZ + TH, tx1 + 1, ty1 + 1, PZ + TH + 5, st)
    for x in np.arange(tx0, tx1, 4):
        for yy in (ty0 - 1, ty1): S.box(x, yy, PZ + TH + 5, x + 2, yy + 1, PZ + TH + 7, st)
    for (cx, cy) in ((tx0 + 1, ty0 + 1), (tx1 - 1, ty0 + 1), (tx0 + 1, ty1 - 1), (tx1 - 1, ty1 - 1)):
        S.cone(cx, cy, PZ + TH + 5, PZ + TH + 20, 2, .3, st)
    sx0, sx1, sy0, sy1 = tx0 + 3, tx1 - 3, ty0 + 3, ty1 - 3
    roof(S, sx0, sy0, sx1, sy1, PZ + TH + 5, 'w_sp', '#262830', 'hip', slope=4.2, oh=1, thick=4)
    for face in ('x', 'y'):
        if face == 'x':
            S.box(sx1 - 4, ym - 3, PZ + TH + 8, sx1 + 1, ym + 3, PZ + TH + 16, sd)
            roof(S, sx1 - 4, ym - 3, sx1 + 1, ym + 3, PZ + TH + 16, 'w_lucx', '#262830', 'gable', 'x', slope=1.2, oh=1, thick=2)
            S.box(sx1, ym - 1, PZ + TH + 9, sx1 + 1, ym + 1, PZ + TH + 14, S.byname['mlouver'])
        else:
            xm_ = (sx0 + sx1) / 2
            S.box(xm_ - 3, sy1 - 4, PZ + TH + 8, xm_ + 3, sy1 + 1, PZ + TH + 16, sd)
            roof(S, xm_ - 3, sy1 - 4, xm_ + 3, sy1 + 1, PZ + TH + 16, 'w_lucy', '#262830', 'gable', 'y', slope=1.2, oh=1, thick=2)
            S.box(xm_ - 1, sy1, PZ + TH + 9, xm_ + 1, sy1 + 1, PZ + TH + 14, S.byname['mlouver'])
    sp_top = PZ + TH + 5 + 4.2 * 12
    cxm = (tx0 + tx1) / 2
    S.box(cxm - .7, ym - .7, sp_top - 4, cxm + .7, ym + .7, sp_top + 14, m(S, 'gold')); S.box(cxm - .7, ym - 5, sp_top + 7, cxm + .7, ym + 5, sp_top + 9, m(S, 'gold'))
    S.ell(cxm, ym, sp_top - 3, 1.6, 1.6, 1.6, m(S, 'gold'))
    return (tx0, ty0, tx1, ty1)


def graveyard_dressing(S, gw, cc, PZ, avoid, rnd):
    st, sd = S.byname['mstone'], S.byname['mstone_d']
    for i in range(70):
        x = rnd.uniform(gw[0] + 10, gw[2] - 14); y = rnd.uniform(gw[1] + 10, gw[3] - 12)
        if any(a0 - 8 < x < a1 + 8 and b0 - 8 < y < b1 + 8 for (a0, b0, a1, b1) in avoid): continue
        k = rnd.random()
        if k < .45:
            lean = rnd.uniform(-.2, .2)
            S.fill_fn((x - 1, y - 2, PZ, x + 2, y + 2, PZ + 7), lambda X, Y, Z, y=y, lean=lean: (np.abs(Y - y - lean * (Z - PZ)) < 1.6) & ((Z < PZ + 5) | ((Y - y - lean * (Z - PZ)) ** 2 + (Z - PZ - 5) ** 2 < 2.6)), m(S, 'headstone'))
        elif k < .75:
            S.box(x, y - .6, PZ, x + 1.2, y + .6, PZ + 10, st); S.box(x, y - 3, PZ + 6, x + 1.2, y + 3, PZ + 7.2, st)
            S.fill_fn((x - .1, y - 2, PZ + 5, x + 1.3, y + 2, PZ + 9), lambda X, Y, Z, y=y: np.abs(np.hypot(Y - y, Z - PZ - 6.6) - 1.6) < .5, st)
        else:
            S.box(x - 3, y - 2, PZ, x + 5, y + 3, PZ + 4, sd); S.box(x - 2.5, y - 1.5, PZ + 4, x + 4.5, y + 2.5, PZ + 5, st)
    # mausoleum with columns and pediment
    mx, my = gw[0] + 34, gw[1] + 26
    S.box(mx, my, PZ, mx + 22, my + 16, PZ + 3, st); S.box(mx + 2, my + 1, PZ + 3, mx + 20, my + 11, PZ + 20, sd)
    for a in np.linspace(mx + 3, mx + 19, 4): S.cyl(a, my + 13.5, PZ + 3, PZ + 19, 1.1, st)
    S.box(mx + 1, my, PZ + 19, mx + 21, my + 16, PZ + 22, st)
    roof(S, mx + 1, my, mx + 21, my + 16, PZ + 22, 'w_maus', '#34363C', 'gable', 'y', slope=.6, oh=1, thick=2, wall=st)
    door(S, 'y', mx + 8, PZ + 3, 6, 10, my + 11, arch=True, step=False)
    S.light(mx + 11, my + 20, PZ + 8, '#C03028', .6, 40, 2)
    for (x, y) in ((gw[0] + 60, gw[3] - 26), (gw[2] - 30, gw[1] + 40)):
        S.box(x - .7, y - .7, PZ, x + .7, y + .7, PZ + 14, m(S, 'iron')); S.box(x - 1.5, y - 1.5, PZ + 14, x + 1.5, y + 1.5, PZ + 18, m(S, 'lamp_glass'))
        S.light(x, y, PZ + 16, '#FFB060', 1.0, 60, 2)


# ------------------------------------------------------------------------------ Morlaine House
def morlaine(S, mh, mz, rnd):
    sd, st = S.byname['mstone_d'], S.byname['mstone']
    x0, x1, y0, y1 = mh[0] - 42, mh[0] + 42, mh[1] - 26, mh[1] + 20
    H1 = 46
    S.box(x0, y0, mz, x1, y1, mz + H1, sd)
    S.box(x0 - 1, y0 - 1, mz, x1 + 1, y1 + 1, mz + 3, st)
    for z in (mz + 15, mz + 30, mz + H1 - 2): S.box(x0 - 1, y0 - 1, z, x1 + 1, y1 + 1, z + 1.5, st)
    zt = roof(S, x0, y0, x1, y1, mz + H1, 'w_mor', '#3A3A4A', 'gable', 'x', slope=1.3, oh=2, thick=4, wall=sd)
    rz = mz + H1 + 1.3 * 25
    for a in np.arange(x0, x1, 4): S.box(a, mh[1] - 3.5, rz - 1, a + 1, mh[1] - 2.5, rz + 3, m(S, 'iron'))
    # three gabled bays projecting on the front
    for bc in (x0 + 16, mh[0], x1 - 16):
        b0, b1 = bc - 8, bc + 8
        S.box(b0, y1, mz, b1, y1 + 6, mz + H1 + 4, sd)
        roof(S, b0, y0 + 20, b1, y1 + 6, mz + H1 + 4, f'w_mb{int(bc)}', '#3A3A4A', 'gable', 'y', slope=1.9, oh=1, thick=3, wall=sd)
        for row, z in enumerate((mz + 4, mz + 18, mz + 32)):
            win(S, 'y', bc - 2.5, z, 5, 9, y1 + 6, glass='glass_red_lit', arch=True, light=.55 if row == 1 else 0, col='#C02818')
        S.fill_fn((bc - 3, y1 + 5, mz + H1 + 6, bc + 3, y1 + 6, mz + H1 + 12), lambda X, Y, Z, bc=bc: (X - bc) ** 2 + (Z - mz - H1 - 9) ** 2 < 7, m(S, 'glass_red_lit'))
    for a in (x0 + 27, x1 - 33):
        for z in (mz + 4, mz + 18, mz + 32): win(S, 'y', a, z, 4, 8, y1, glass='glass_red_lit', arch=True, mull=False)
    for a in np.arange(y0 + 6, y1 - 6, 10):
        for z in (mz + 4, mz + 18, mz + 32): win(S, 'x', a, z, 4, 8, x1, glass='glass_red_lit', arch=True, mull=False)
    # round towers at the front corners with conical roofs
    for (cx, cy) in ((x0 - 2, y1 + 2), (x1 + 2, y1 + 2), (x1 + 2, y0 + 4)):
        S.cyl(cx, cy, mz, mz + 70, 9, sd)
        for z in (mz + 15, mz + 30, mz + 45, mz + 68): S.cyl(cx, cy, z, z + 1.5, 9.8, st)
        S.cone(cx, cy, mz + 70, mz + 104, 11, .4, S.mat('w_cone', T.roof('#40384C', axis='x', tw=3, rh=2)) if 'w_cone' not in S.byname else S.byname['w_cone'])
        S.box(cx - .5, cy - .5, mz + 102, cx + .5, cy + .5, mz + 114, m(S, 'iron'))
        for z in (mz + 22, mz + 37, mz + 52):
            S.box(cx + 7, cy - 1.5, z, cx + 9.5, cy + 1.5, z + 6, m(S, 'glass_red_lit')); S.box(cx - 1.5, cy + 7, z, cx + 1.5, cy + 9.5, z + 6, m(S, 'glass_red_lit'))
    # entrance: pointed arch, steps, balcony
    door(S, 'y', mh[0] - 4, mz + 1, 8, 12, y1 + 6, arch=True, step=False)
    for i in range(4): S.box(mh[0] - 8 - i * 2, y1 + 6 + i * 3, mz - i * 2, mh[0] + 8 + i * 2, y1 + 9 + i * 3, mz + 1 - i * 2, st)
    S.box(mh[0] - 9, y1 + 6, mz + 17, mh[0] + 9, y1 + 10, mz + 18, st)
    for a in np.arange(mh[0] - 9, mh[0] + 9, 2): S.box(a, y1 + 9, mz + 18, a + .6, y1 + 10, mz + 22, m(S, 'iron'))
    S.box(mh[0] - 9, y1 + 9, mz + 22, mh[0] + 9, y1 + 10, mz + 23, m(S, 'iron'))
    for (x, y) in ((x0 + 8, y0 + 8), (x0 + 12, y0 + 8), (x1 - 14, y0 + 10), (mh[0], y0 + 6)):
        S.box(x, y, mz + H1, x + 3, y + 3, int(zt) + 10, sd); S.box(x - .5, y - .5, int(zt) + 10, x + 3.5, y + 3.5, int(zt) + 12, st)
    # wrought-iron fence around the grounds, gate pillars with red lanterns, dead garden statues
    fx0, fx1, fy0, fy1 = x0 - 26, x1 + 26, y0 - 20, y1 + 44
    ir = m(S, 'iron')
    for x in np.arange(fx0, fx1, 3):
        for yy in (fy1,):
            if abs(x - mh[0]) < 9: continue
            S.box(x, yy, mz, x + .7, yy + .7, mz + 9, ir)
    for y in np.arange(fy0, fy1, 3): S.box(fx1, y, mz, fx1 + .7, y + .7, mz + 9, ir)
    S.box(fx0, fy1, mz + 7, mh[0] - 9, fy1 + .7, mz + 8, ir); S.box(mh[0] + 9, fy1, mz + 7, fx1, fy1 + .7, mz + 8, ir); S.box(fx1, fy0, mz + 7, fx1 + .7, fy1, mz + 8, ir)
    for gx in (mh[0] - 12, mh[0] + 9):
        S.box(gx, fy1 - 1, mz, gx + 3, fy1 + 2, mz + 16, st); S.box(gx - .5, fy1 - 1.5, mz + 16, gx + 3.5, fy1 + 2.5, mz + 17, sd)
        S.box(gx + .5, fy1 - .5, mz + 17, gx + 2.5, fy1 + 1.5, mz + 20, m(S, 'glass_red_lit')); S.light(gx + 1.5, fy1 + 4, mz + 18, '#C02818', 1.2, 70, 2)
    S.box(mh[0] - 3, y1 + 18, mz - 1, mh[0] + 3, fy1, mz, m(S, 'road'))
    for (x, y) in ((mh[0] - 24, y1 + 30), (mh[0] + 24, y1 + 30)):
        S.box(x - 2, y - 2, mz, x + 2, y + 2, mz + 5, st); S.ell(x, y, mz + 9, 2, 2, 4, S.byname['mstone_d']); S.box(x - 4, y - .5, mz + 9, x + 4, y + .5, mz + 11, sd)
    S.light(mh[0], y1 + 30, mz + 25, '#C02818', 1.6, 150, 4); S.light(x1 + 30, mh[1], mz + 20, '#C02818', 1.0, 110, 4)
    return zt
