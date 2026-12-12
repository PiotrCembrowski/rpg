"""Prop kit for Ashford interiors and town. All sizes in world units (32 per metre)."""
import math, random
import numpy as np
import tex as T

FZ = 4   # floor top

REG = {
    'oak': lambda: T.wood('#5A4030'), 'darkwood': lambda: T.wood('#36261A'), 'pine': lambda: T.wood('#7A5C3E'),
    'oak_plank': lambda: T.planks('#4E3828', along='x', worn=.25), 'pine_plank': lambda: T.planks('#6A4E34', along='y', worn=.2),
    'oak_plank_y': lambda: T.planks('#4A3426', along='y', worn=.25),
    'brick': lambda: T.brick('#6A625C', '#2E2A28', cap='#4A4440', dirt=.25), 'redbrick': lambda: T.brick('#6E4436', '#2C2420', cap='#4A3A32'),
    'ashlar': lambda: T.ashlar('#77736C', '#36332F'), 'ashlar_dark': lambda: T.ashlar('#5A5650', '#2A2724'),
    'plaster': lambda: T.plaster('#A89C84'), 'plaster_w': lambda: T.plaster('#BEB49C', stain_k=.25),
    'panel': lambda: T.panels('#3E2C20'), 'flag': lambda: T.flagstone('#5A5650'), 'flag_warm': lambda: T.flagstone('#6A5E50'),
    'iron': lambda: T.metal('#33343A'), 'brass': lambda: T.metal('#8A6A32'), 'gold': lambda: T.metal('#B8904A', .1),
    'pewter': lambda: T.metal('#7A7A7E'), 'copper': lambda: T.metal('#8A5232'),
    'wax': lambda: T.solid('#D8CCA8'), 'linen': lambda: T.fabric('#B8AE96'), 'redcloth': lambda: T.fabric('#6A1E20'),
    'bluecloth': lambda: T.fabric('#2A3A5A'), 'greencloth': lambda: T.fabric('#2E4A30'), 'purplecloth': lambda: T.fabric('#3E2244'),
    'burlap': lambda: T.fabric('#7A6A4A', .14), 'straw': lambda: T.thatch('#8A7440'), 'leather': lambda: T.wood('#4A2E1E', .08),
    'books': lambda: T.books(), 'ceramic': lambda: T.solid('#8A7A66', .1), 'bread': lambda: T.solid('#9A6A3A', .12),
    'apple': lambda: T.solid('#8A2A20', .1), 'cheese': lambda: T.solid('#C8A848', .08), 'meat': lambda: T.solid('#7A3A2A', .1),
    'bottle_g': lambda: T.solid('#2A4A30', .12), 'bottle_b': lambda: T.solid('#3A2418', .12), 'bottle_c': lambda: T.solid('#5A6A6A', .12),
    'ash': lambda: T.embers(), 'soot': lambda: T.solid('#141210'), 'bone': lambda: T.solid('#BDB394', .1),
    'herb': lambda: T.leaves('#3A4A26', '#5A6A34', '#1E2614'), 'paper': lambda: T.solid('#C8BC9C', .06),
    'mapcloth': lambda: T.plaster('#9A8A64', .12, stain_k=.5),
}
SPECIAL = {
    'flame': dict(tex=lambda: T.glow('#FFD890', 1.7), block=False, outline=False),
    'glass_night': dict(tex=lambda: T.window_night(), block=False, tint=(.5, .62, .95)),
    'glass_red': dict(tex=lambda: T.window_night('#2A1A1A', '#3A0A10', '#6A1420', lead=5), block=False, tint=(.8, .25, .25)),
    'glass_lit': dict(tex=lambda: T.window_lit(), block=True),
    'glass_lit_dim': dict(tex=lambda: T.window_lit('#D8904A', k=.7), block=True),
    'blocker': dict(tex=None, view=False, block=True),
    'holy': dict(tex=lambda: T.glow('#FFE6A8', 1.3), block=False, outline=False),
    'green_glow': dict(tex=lambda: T.glow('#8AE070', 1.3), block=False, outline=False),
}


def m(S, name):
    if name in S.byname: return S.byname[name]
    if name in SPECIAL:
        d = dict(SPECIAL[name]); t = d.pop('tex'); return S.mat(name, t() if t else None, **d)
    return S.mat(name, REG[name]())


# ------------------------------------------------------------------ shell
def room(S, W, D, H=120, wall='brick', floor='oak_plank', Tk=8, wainscot=None, wz=28, base=None):
    S.box(0, 0, 0, W, D, FZ, m(S, floor))
    S.box(0, 0, 0, Tk, D, H, m(S, wall)); S.box(0, 0, 0, W, Tk, H, m(S, wall))
    if wainscot:
        S.box(Tk, Tk, FZ, Tk + 1, D, FZ + wz, m(S, wainscot)); S.box(Tk, Tk, FZ, W, Tk + 1, FZ + wz, m(S, wainscot))
        S.box(Tk, Tk, FZ + wz, Tk + 2, D, FZ + wz + 2, m(S, 'darkwood')); S.box(Tk, Tk, FZ + wz, W, Tk + 2, FZ + wz + 2, m(S, 'darkwood'))
    if base:
        S.box(Tk, Tk, FZ, Tk + 1, D, FZ + 3, m(S, base)); S.box(Tk, Tk, FZ, W, Tk + 1, FZ + 3, m(S, base))
    bl = m(S, 'blocker')
    S.box(0, 0, H, W, D, H + 4, bl)          # ceiling (casts shadow, invisible)
    S.box(W - 2, 0, 0, W, D, H + 44, bl); S.box(0, D - 2, 0, W, D, H + 44, bl)


def beams(S, W, D, H, axis='x', every=48, mat='darkwood'):
    """ceiling beams are invisible but cast shadow lines; plus visible stubs where they meet the back wall"""
    pass


def window(S, wall, pos, z0, w, h, glass='glass_night', arch=True, Tk=8, frame='darkwood', sill='ashlar'):
    g = m(S, glass); fr = m(S, frame)
    if wall == 'x':
        def inside(Y, Z): return (Z < z0 + h - w / 2) | (((Y - (pos + w / 2)) ** 2 + (Z - (z0 + h - w / 2)) ** 2) <= (w / 2) ** 2) if arch else np.ones_like(Y, bool)
        S.fill_fn((0, pos, z0, Tk, pos + w, z0 + h), lambda X, Y, Z: inside(Y, Z), 0)
        S.fill_fn((Tk // 2 - 1, pos, z0, Tk // 2 + 1, pos + w, z0 + h), lambda X, Y, Z: inside(Y, Z), g)
        S.box(Tk // 2 - 1, pos + w // 2, z0, Tk // 2 + 1, pos + w // 2 + 1, z0 + h, fr)
        S.box(Tk - 1, pos - 1, z0 - 3, Tk + 3, pos + w + 1, z0, m(S, sill))
    else:
        def inside(X, Z): return (Z < z0 + h - w / 2) | (((X - (pos + w / 2)) ** 2 + (Z - (z0 + h - w / 2)) ** 2) <= (w / 2) ** 2) if arch else np.ones_like(X, bool)
        S.fill_fn((pos, 0, z0, pos + w, Tk, z0 + h), lambda X, Y, Z: inside(X, Z), 0)
        S.fill_fn((pos, Tk // 2 - 1, z0, pos + w, Tk // 2 + 1, z0 + h), lambda X, Y, Z: inside(X, Z), g)
        S.box(pos + w // 2, Tk // 2 - 1, z0, pos + w // 2 + 1, Tk // 2 + 1, z0 + h, fr)
        S.box(pos - 1, Tk - 1, z0 - 3, pos + w + 1, Tk + 3, z0, m(S, sill))


def door(S, wall, pos, w=26, h=56, Tk=8, mat='oak_plank_y', arch=True):
    d = m(S, mat); ir = m(S, 'iron')
    if wall == 'x':
        S.fill_fn((Tk - 2, pos, FZ, Tk, pos + w, FZ + h), lambda X, Y, Z: (Z < FZ + h - w / 2) | ((Y - pos - w / 2) ** 2 + (Z - FZ - h + w / 2) ** 2 <= (w / 2) ** 2) if arch else Z > 0, d)
        for zz in (FZ + 12, FZ + h - 20): S.box(Tk, pos + 2, zz, Tk + 1, pos + w - 6, zz + 2, ir)
        S.box(Tk, pos + w - 5, FZ + 26, Tk + 2, pos + w - 3, FZ + 29, ir)
    else:
        S.fill_fn((pos, Tk - 2, FZ, pos + w, Tk, FZ + h), lambda X, Y, Z: (Z < FZ + h - w / 2) | ((X - pos - w / 2) ** 2 + (Z - FZ - h + w / 2) ** 2 <= (w / 2) ** 2) if arch else Z > 0, d)
        for zz in (FZ + 12, FZ + h - 20): S.box(pos + 2, Tk, zz, pos + w - 6, Tk + 1, zz + 2, ir)


# ------------------------------------------------------------------ furniture
def table(S, x, y, w, d, h=26, mat='oak', top=None, trestle=False):
    o = m(S, mat); tp = m(S, top or mat)
    S.box(x - 1, y - 1, FZ + h - 3, x + w + 1, y + d + 1, FZ + h, tp)
    if trestle:
        for xx in (x + 4, x + w - 7):
            S.box(xx, y + d / 2 - 1.5, FZ + 2, xx + 3, y + d / 2 + 1.5, FZ + h - 3, o)
            S.box(xx - 1, y + 2, FZ, xx + 4, y + d - 2, FZ + 3, o)
            S.box(xx - 1, y + 3, FZ + h - 6, xx + 4, y + d - 3, FZ + h - 3, o)
        S.box(x + 4, y + d / 2 - 1, FZ + 8, x + w - 4, y + d / 2 + 1, FZ + 10, o)
    else:
        for xx, yy in ((x + 1, y + 1), (x + w - 4, y + 1), (x + 1, y + d - 4), (x + w - 4, y + d - 4)):
            S.box(xx, yy, FZ, xx + 3, yy + 3, FZ + h - 3, o)
        S.box(x + 1, y + 2, FZ + h - 7, x + w - 1, y + 3, FZ + h - 3, o); S.box(x + 2, y + 1, FZ + h - 7, x + 3, y + d - 1, FZ + h - 3, o)


def chair(S, x, y, face='+x', mat='oak', h=15, back=20):
    o = m(S, mat)
    S.box(x, y, FZ + h - 2, x + 10, y + 10, FZ + h, o)
    for xx, yy in ((x, y), (x + 8, y), (x, y + 8), (x + 8, y + 8)): S.box(xx, yy, FZ, xx + 2, yy + 2, FZ + h - 2, o)
    if face == '+x': S.box(x, y, FZ + h, x + 2, y + 10, FZ + h + back, o); S.box(x, y + 2, FZ + h + back - 4, x + 2, y + 8, FZ + h + back + 1, o)
    if face == '-x': S.box(x + 8, y, FZ + h, x + 10, y + 10, FZ + h + back, o)
    if face == '+y': S.box(x, y, FZ + h, x + 10, y + 2, FZ + h + back, o); S.box(x + 2, y, FZ + h + back - 4, x + 8, y + 2, FZ + h + back + 1, o)
    if face == '-y': S.box(x, y + 8, FZ + h, x + 10, y + 10, FZ + h + back, o)


def stool(S, x, y, h=15, mat='oak'):
    o = m(S, mat)
    S.cyl(x, y, FZ + h - 2, FZ + h, 4.5, o)
    for a in (0, 2.1, 4.2): S.box(x + 3 * math.cos(a) - 1, y + 3 * math.sin(a) - 1, FZ, x + 3 * math.cos(a) + 1, y + 3 * math.sin(a) + 1, FZ + h - 2, o)


def bench(S, x, y, L, axis='x', h=14, mat='oak'):
    o = m(S, mat)
    if axis == 'x':
        S.box(x, y, FZ + h - 3, x + L, y + 8, FZ + h, o)
        for xx in (x + 3, x + L - 6): S.box(xx, y + 1, FZ, xx + 3, y + 7, FZ + h - 3, o)
    else:
        S.box(x, y, FZ + h - 3, x + 8, y + L, FZ + h, o)
        for yy in (y + 3, y + L - 6): S.box(x + 1, yy, FZ, x + 7, yy + 3, FZ + h - 3, o)


def counter(S, x, y, L, axis='x', d=12, h=32):
    body = m(S, 'panel'); top = m(S, 'oak')
    if axis == 'x':
        S.box(x, y, FZ, x + L, y + d, FZ + h - 3, body); S.box(x - 2, y - 2, FZ + h - 3, x + L + 2, y + d + 2, FZ + h, top)
        S.box(x, y + d, FZ, x + L, y + d + 1, FZ + 3, m(S, 'darkwood'))
    else:
        S.box(x, y, FZ, x + d, y + L, FZ + h - 3, body); S.box(x - 2, y - 2, FZ + h - 3, x + d + 2, y + L + 2, FZ + h, top)
        S.box(x + d, y, FZ, x + d + 1, y + L, FZ + 3, m(S, 'darkwood'))


def shelf(S, wall, pos, w, z0=FZ, h=80, depth=9, levels=5, content='books', Tk=8, rnd=None):
    rnd = rnd or random.Random(pos)
    o = m(S, 'darkwood'); bk = m(S, 'books')
    step = (h - 4) / levels
    if wall == 'x':
        S.box(Tk, pos, z0, Tk + depth, pos + 2, z0 + h, o); S.box(Tk, pos + w - 2, z0, Tk + depth, pos + w, z0 + h, o)
        S.box(Tk, pos, z0 + h - 3, Tk + depth + 1, pos + w, z0 + h, o)
        for i in range(levels):
            zz = z0 + 2 + i * step
            S.box(Tk, pos, zz, Tk + depth, pos + w, zz + 2, o)
            if content == 'books':
                yy = pos + 2
                while yy < pos + w - 3:
                    gap = rnd.random() < .12
                    bw = rnd.choice((4, 6, 8, 10))
                    if not gap: S.box(Tk + 1, yy, zz + 2, Tk + depth - 1 - rnd.randint(0, 2), min(yy + bw, pos + w - 2), zz + 2 + step - 3 - rnd.randint(0, 3), bk)
                    yy += bw
            else:
                items(S, 'x', Tk + depth / 2, pos + 4, pos + w - 4, zz + 2, rnd, content)
    else:
        S.box(pos, Tk, z0, pos + 2, Tk + depth, z0 + h, o); S.box(pos + w - 2, Tk, z0, pos + w, Tk + depth, z0 + h, o)
        S.box(pos, Tk, z0 + h - 3, pos + w, Tk + depth + 1, z0 + h, o)
        for i in range(levels):
            zz = z0 + 2 + i * step
            S.box(pos, Tk, zz, pos + w, Tk + depth, zz + 2, o)
            if content == 'books':
                xx = pos + 2
                while xx < pos + w - 3:
                    gap = rnd.random() < .12
                    bw = rnd.choice((4, 6, 8, 10))
                    if not gap: S.box(xx, Tk + 1, zz + 2, min(xx + bw, pos + w - 2), Tk + depth - 1 - rnd.randint(0, 2), zz + 2 + step - 3 - rnd.randint(0, 3), bk)
                    xx += bw
            else:
                items(S, 'y', Tk + depth / 2, pos + 4, pos + w - 4, zz + 2, rnd, content)


def items(S, axis, c, a0, a1, z, rnd, kind):
    a = a0
    while a < a1:
        k = rnd.choice(('bottle_g', 'bottle_b', 'bottle_c', 'ceramic')) if kind == 'bottles' else rnd.choice(('ceramic', 'copper', 'herb', 'bottle_g', 'bone'))
        hgt = rnd.randint(5, 10); r = rnd.choice((1.5, 2, 2.5))
        x, y = (c, a) if axis == 'x' else (a, c)
        S.cyl(x, y, z, z + hgt, r, m(S, k))
        if kind == 'bottles' and k != 'ceramic': S.cyl(x, y, z + hgt, z + hgt + 3, .8, m(S, k))
        a += 2 * r + rnd.randint(1, 3)


def barrel(S, x, y, r=7, h=20, z=FZ, lying=None):
    o = m(S, 'oak'); ir = m(S, 'iron')
    if lying == 'x':
        S.cylx(x - h / 2, x + h / 2, y, z + r, r, o)
        for t in (-h / 2 + 3, h / 2 - 5): S.cylx(x + t, x + t + 2, y, z + r, r + .6, ir)
        S.cylx(x + h / 2 - .5, x + h / 2, y, z + r, r - 1.5, m(S, 'darkwood'))
        return
    S.fill_fn((x - r - 1, y - r - 1, z, x + r + 1, y + r + 1, z + h), lambda X, Y, Z: (X - x) ** 2 + (Y - y) ** 2 <= (r * (1 + .1 * np.sin(np.pi * (Z - z) / h))) ** 2, o)
    for zz in (z + 3, z + h - 5): S.fill_fn((x - r - 2, y - r - 2, zz, x + r + 2, y + r + 2, zz + 2), lambda X, Y, Z: (X - x) ** 2 + (Y - y) ** 2 <= (r * 1.08 + .6) ** 2, ir)
    S.cyl(x, y, z + h, z + h + .8, r - 1, m(S, 'darkwood'))


def crate(S, x, y, s=12, h=12, z=FZ, mat='pine'):
    o = m(S, mat); f = m(S, 'darkwood')
    S.box(x, y, z, x + s, y + s, z + h, o)
    for (a, b, c, d) in ((x, y, x + 2, y + s), (x + s - 2, y, x + s, y + s), (x, y, x + s, y + 2), (x, y + s - 2, x + s, y + s)):
        S.box(a, b, z, c, d, z + 2, f); S.box(a, b, z + h - 2, c, d, z + h, f)
    for (a, b) in ((x, y), (x + s - 2, y), (x, y + s - 2), (x + s - 2, y + s - 2)): S.box(a, b, z, a + 2, b + 2, z + h, f)


def sack(S, x, y, z=FZ, r=6):
    b = m(S, 'burlap')
    S.ell(x, y, z + r * .9, r, r * .85, r, b); S.ell(x, y, z + r * 1.8, r * .45, r * .45, r * .5, b)


def candle(S, x, y, z, k=1., rad=120, holder='brass', h=6):
    S.cyl(x, y, z, z + 1, 2, m(S, holder))
    S.box(x - .8, y - .8, z + 1, x + 1.2, y + 1.2, z + 1 + h, m(S, 'wax'))
    S.box(x - .5, y - .5, z + 1 + h, x + 1, y + 1, z + 4 + h, m(S, 'flame'))
    S.light(x + .2, y + .2, z + h + 3.5, '#FFC070', k, rad, 2)


def candelabra(S, x, y, h=40, k=1.2):
    b = m(S, 'brass')
    S.cyl(x, y, FZ, FZ + 2, 4, b); S.box(x - .8, y - .8, FZ, x + .8, y + .8, FZ + h, b)
    S.box(x - 7, y - .8, FZ + h - 2, x + 8, y + .8, FZ + h, b)
    for dx in (-6, 0, 6): candle(S, x + dx, y, FZ + h, k=k / 2, rad=120, holder='brass', h=5)


def chandelier(S, x, y, z, r=14, n=6, k=1.6, top=None):
    ir = m(S, 'iron')
    S.fill_fn((x - r - 1, y - r - 1, z, x + r + 1, y + r + 1, z + 2), lambda X, Y, Z: np.abs(np.sqrt((X - x) ** 2 + (Y - y) ** 2) - r) < 1.2, ir)
    S.box(x - .5, y - .5, z, x + .5, y + .5, (top or z + 40), ir)
    for i in range(n):
        a = 2 * math.pi * i / n; cx, cy = x + r * math.cos(a), y + r * math.sin(a)
        S.box(cx - .8, cy - .8, z + 2, cx + 1, cy + 1, z + 6, m(S, 'wax')); S.box(cx - .5, cy - .5, z + 6, cx + .7, cy + .7, z + 8, m(S, 'flame'))
    S.light(x, y, z + 4, '#FFC070', k, 300, r * 1.6)


def rug(S, x0, y0, x1, y1, c='#5A1A22', border='#B08A3A', field='#2A1E3A'):
    name = f'rug_{x0}_{y0}'
    mid = S.mat(name, T.rug(x0, y0, x1, y1, c, border, field), outline=False)
    S.box(x0, y0, FZ, x1, y1, FZ + 1, mid)


def bed(S, x, y, L=64, W=36, blanket='redcloth', axis='x'):
    o = m(S, 'darkwood'); ln = m(S, 'linen'); bl = m(S, blanket)
    if axis == 'x':
        S.box(x, y, FZ, x + L, y + W, FZ + 10, o); S.box(x + 1, y + 1, FZ + 10, x + L - 1, y + W - 1, FZ + 15, ln)
        S.box(x + 14, y, FZ + 13, x + L, y + W, FZ + 17, bl); S.box(x + L - 10, y - .5, FZ + 4, x + L, y + W + .5, FZ + 16, bl)
        S.ell(x + 7, y + W / 2, FZ + 17, 5, W / 2 - 4, 3, ln)
        S.box(x - 2, y, FZ, x + 2, y + W, FZ + 34, o); S.box(x + L - 2, y, FZ, x + L + 2, y + W, FZ + 20, o)
    else:
        S.box(x, y, FZ, x + W, y + L, FZ + 10, o); S.box(x + 1, y + 1, FZ + 10, x + W - 1, y + L - 1, FZ + 15, ln)
        S.box(x, y + 14, FZ + 13, x + W, y + L, FZ + 17, bl); S.box(x - .5, y + L - 10, FZ + 4, x + W + .5, y + L, FZ + 16, bl)
        S.ell(x + W / 2, y + 7, FZ + 17, W / 2 - 4, 5, 3, ln)
        S.box(x, y - 2, FZ, x + W, y + 2, FZ + 34, o); S.box(x, y + L - 2, FZ, x + W, y + L + 2, FZ + 20, o)


def chest(S, x, y, w=18, d=12, h=12, axis='x'):
    o = m(S, 'oak'); ir = m(S, 'iron')
    S.box(x, y, FZ, x + w, y + d, FZ + h, o)
    S.cylx(x, x + w, y + d / 2, FZ + h, d / 2, o) if axis == 'x' else S.cyly(y, y + d, x + w / 2, FZ + h, w / 2, o)
    for t in (3, w - 5):
        S.box(x + t, y - .5, FZ, x + t + 2, y + d + .5, FZ + h + d / 2 + .5, ir)
    S.box(x + w / 2 - 1.5, y + d, FZ + h - 4, x + w / 2 + 1.5, y + d + 1, FZ + h, m(S, 'brass'))


def stairs(S, x, y, w, steps=12, rise=7, run=8, direction='-y', mat='oak'):
    o = m(S, mat)
    for i in range(steps):
        if direction == '-y':
            S.box(x, y - (i + 1) * run, FZ, x + w, y - i * run, FZ + (i + 1) * rise, o)
            S.box(x, y - (i + 1) * run, FZ + (i + 1) * rise - 1, x + w, y - i * run + 1, FZ + (i + 1) * rise, m(S, 'darkwood'))
        else:
            S.box(x - (i + 1) * run, y, FZ, x - i * run, y + w, FZ + (i + 1) * rise, o)
            S.box(x - (i + 1) * run, y, FZ + (i + 1) * rise - 1, x - i * run + 1, y + w, FZ + (i + 1) * rise, m(S, 'darkwood'))


def banner(S, wall, pos, z, w=18, h=44, c='redcloth', emblem='gold', Tk=8):
    cl = m(S, c); gd = m(S, emblem)
    if wall == 'x':
        S.box(Tk, pos, z, Tk + 1, pos + w, z + h, cl)
        S.fill_fn((Tk, pos, z - 8, Tk + 1, pos + w, z), lambda X, Y, Z: Z > z - 8 + 8 * np.abs(Y - pos - w / 2) / (w / 2), cl)
        S.box(Tk, pos + w / 2 - 1, z + 10, Tk + 1.5, pos + w / 2 + 1, z + h - 8, gd); S.box(Tk, pos + 4, z + h - 18, Tk + 1.5, pos + w - 4, z + h - 16, gd)
        S.box(Tk, pos - 2, z + h, Tk + 3, pos + w + 2, z + h + 2, m(S, 'darkwood'))
    else:
        S.box(pos, Tk, z, pos + w, Tk + 1, z + h, cl)
        S.fill_fn((pos, Tk, z - 8, pos + w, Tk + 1, z), lambda X, Y, Z: Z > z - 8 + 8 * np.abs(X - pos - w / 2) / (w / 2), cl)
        S.box(pos + w / 2 - 1, Tk, z + 10, pos + w / 2 + 1, Tk + 1.5, z + h - 8, gd); S.box(pos + 4, Tk, z + h - 18, pos + w - 4, Tk + 1.5, z + h - 16, gd)
        S.box(pos - 2, Tk, z + h, pos + w + 2, Tk + 3, z + h + 2, m(S, 'darkwood'))


def painting(S, wall, pos, z, w=28, h=22, canvas='#2A3A2A', Tk=8):
    fr = m(S, 'gold'); cv = S.mat(f'canvas_{pos}_{z}', T.plaster(canvas, .25, stain='#0E0E0A', stain_k=.6), outline=False)
    if wall == 'x':
        S.box(Tk, pos, z, Tk + 2, pos + w, z + h, fr); S.box(Tk + 1, pos + 2, z + 2, Tk + 2.5, pos + w - 2, z + h - 2, cv)
    else:
        S.box(pos, Tk, z, pos + w, Tk + 2, z + h, fr); S.box(pos + 2, Tk + 1, z + 2, pos + w - 2, Tk + 2.5, z + h - 2, cv)


def fireplace(S, wall, pos, w=60, h=66, depth=16, Tk=8, mat='ashlar', pot=False, k=2.6):
    st = m(S, mat); dk = m(S, 'soot'); ash = m(S, 'ash')
    fm = S.mat(f'fire_{pos}', T.fire(FZ + 2, 16), block=False, outline=False)
    if wall == 'y':
        S.box(pos, Tk, FZ, pos + w, Tk + depth, FZ + h, st)
        S.box(pos - 3, Tk, FZ + h - 10, pos + w + 3, Tk + depth + 4, FZ + h - 6, m(S, 'darkwood'))          # mantel
        S.box(pos + 8, Tk, FZ, pos + w - 8, Tk + depth, FZ + h - 22, 0)
        S.box(pos + 8, Tk, FZ, pos + w - 8, Tk + 3, FZ + h - 22, dk)
        S.box(pos + 10, Tk + 3, FZ, pos + w - 10, Tk + depth - 2, FZ + 3, ash)
        S.box(pos + 14, Tk + 6, FZ + 3, pos + w - 14, Tk + 11, FZ + 5, m(S, 'darkwood'))
        S.fill_fn((pos + 14, Tk + 4, FZ + 3, pos + w - 14, Tk + 13, FZ + 22), lambda X, Y, Z: Z - FZ - 3 < 18 * (1 - np.abs(X - pos - w / 2) / (w / 2 - 14)) * (0.6 + 0.4 * np.sin(X * 1.7) ** 2), fm)
        S.box(pos + w / 2 - 14, Tk + depth, FZ, pos + w / 2 + 14, Tk + depth + 8, FZ + 1, m(S, 'flag'))
        if pot:
            S.box(pos + w / 2 - .5, Tk + 8, FZ + 20, pos + w / 2 + .5, Tk + 9, FZ + h - 22, m(S, 'iron'))
            S.ell(pos + w / 2, Tk + 8.5, FZ + 16, 7, 6, 6, m(S, 'iron'))
        S.light(pos + w / 2, Tk + depth + 2, FZ + 12, '#FF8A3A', k, 300, 10)
    else:
        S.box(Tk, pos, FZ, Tk + depth, pos + w, FZ + h, st)
        S.box(Tk, pos - 3, FZ + h - 10, Tk + depth + 4, pos + w + 3, FZ + h - 6, m(S, 'darkwood'))
        S.box(Tk, pos + 8, FZ, Tk + depth, pos + w - 8, FZ + h - 22, 0)
        S.box(Tk, pos + 8, FZ, Tk + 3, pos + w - 8, FZ + h - 22, dk)
        S.box(Tk + 3, pos + 10, FZ, Tk + depth - 2, pos + w - 10, FZ + 3, ash)
        S.fill_fn((Tk + 4, pos + 14, FZ + 3, Tk + 13, pos + w - 14, FZ + 22), lambda X, Y, Z: Z - FZ - 3 < 18 * (1 - np.abs(Y - pos - w / 2) / (w / 2 - 14)) * (0.6 + 0.4 * np.sin(Y * 1.7) ** 2), fm)
        S.box(Tk + depth, pos + w / 2 - 14, FZ, Tk + depth + 8, pos + w / 2 + 14, FZ + 1, m(S, 'flag'))
        if pot:
            S.ell(Tk + 8.5, pos + w / 2, FZ + 16, 6, 7, 6, m(S, 'iron'))
        S.light(Tk + depth + 2, pos + w / 2, FZ + 12, '#FF8A3A', k, 300, 10)


def pew(S, x, y, L, axis='x', mat='darkwood'):
    o = m(S, mat)
    if axis == 'x':
        S.box(x, y, FZ + 11, x + L, y + 9, FZ + 13, o)
        S.box(x, y, FZ + 13, x + L, y + 2, FZ + 30, o)
        for xx in (x, x + L - 2): S.box(xx, y, FZ, xx + 2, y + 10, FZ + 24, o)
    else:
        S.box(x, y, FZ + 11, x + 9, y + L, FZ + 13, o)
        S.box(x, y, FZ + 13, x + 2, y + L, FZ + 30, o)
        for yy in (y, y + L - 2): S.box(x, yy, FZ, x + 10, yy + 2, FZ + 24, o)


def tableware(S, x, y, z, rnd, kinds=('tankard', 'plate', 'bread', 'candle')):
    k = rnd.choice(kinds)
    if k == 'tankard':
        S.cyl(x, y, z, z + 5, 2, m(S, 'pewter')); S.box(x + 2, y - .5, z + 1, x + 3.5, y + .5, z + 4, m(S, 'pewter'))
    elif k == 'plate':
        S.cyl(x, y, z, z + .6, 4, m(S, 'pewter')); S.ell(x, y, z + 1.5, 2, 2.5, 1.5, m(S, rnd.choice(('bread', 'meat', 'cheese', 'apple'))))
    elif k == 'bread':
        S.ell(x, y, z + 1.5, 4, 2.5, 2, m(S, 'bread'))
    elif k == 'bottle':
        S.cyl(x, y, z, z + 8, 1.8, m(S, 'bottle_g')); S.cyl(x, y, z + 8, z + 11, .8, m(S, 'bottle_g'))
    elif k == 'candle':
        candle(S, x, y, z, k=.7, rad=110)
