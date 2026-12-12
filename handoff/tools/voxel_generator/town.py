"""Ashford town centre at gameplay scale (32 units per metre)."""
import math, random, time
import numpy as np
from PIL import Image
from vox import Scene, hx, B4
import tex as T
import props as Pp
from props import m
import chars
from rooms import tint_at, OUT

U = 32
GZ = 6
TX, TY, TZ = 56 * U, 40 * U, 540


def u(v): return int(round(v * U))


def mats(S):
    S.mat('grass', T.grass('#26381F', flowers=.0005))
    S.mat('grass_dark', T.grass('#1E2C1A', .3, dry='#2E3222'))
    S.mat('road', T.dirt('#4A3E30', pebbles=.04))
    S.mat('cobble', T.cobble('#56544E', moss='#22301C'))
    S.mat('water', T.water('#14222E'))
    S.mat('tudor1', T.tudor('#B0A286', lines=(GZ + 96, GZ + 98 + 88, GZ + 200)))
    S.mat('tudor2', T.tudor('#A8A08E', lines=(GZ + 90, GZ + 92 + 84, GZ + 190)))
    S.mat('awning', T.stripes(), normal=(0, .55, .83))
    S.mat('awning2', T.stripes('#2A3A5A', '#C8BC9C'), normal=(0, .55, .83))
    S.mat('clock', T.clockface())
    S.mat('glass_red_lit', T.window_lit('#C03028', '#1A0E0C', 1.1, mull=False))
    S.mat('lamp_glass', T.window_lit('#FFC878', '#1A1410', 1.5, mull=False), outline=False, block=False)
    S.mat('thatch', T.thatch('#6E5A32'), normal=(.6, 0, .8))
    S.mat('leaf', T.leaves('#1E3019', '#34502A', '#0E180C'))
    S.mat('leaf2', T.leaves('#1A2C1E', '#2E4834', '#0C160E'))
    S.mat('pine', T.leaves('#14261C', '#24402C', '#08120C'))
    S.mat('bark', T.bark())
    S.mat('headstone', T.ashlar('#6A6864', '#3A3836', bh=40))


def roof_mats(S, name, c, axis):
    out = {}
    for side, nrm in (('px', (.7, 0, .7)), ('mx', (-.7, 0, .7)), ('py', (0, .7, .7)), ('my', (0, -.7, .7))):
        ax = 'y' if side[1] == 'x' else 'x'
        out[side] = S.mat(f'{name}_{side}', T.roof(c, axis=ax), normal=nrm)
    return out


def gable(S, x0, y0, x1, y1, z0, ridge, rm, wall, slope=1.0, oh=4, thick=4):
    """gable roof over [x0,x1]x[y0,y1] starting at z0; ridge along 'x' or 'y'"""
    R = roof_mats(S, rm[0], rm[1], ridge)
    X0, Y0, X1, Y1 = x0 - oh, y0 - oh, x1 + oh, y1 + oh
    xs = np.arange(max(0, X0), min(S.nx, X1)) + .5; ys = np.arange(max(0, Y0), min(S.ny, Y1)) + .5
    XX, YY = np.meshgrid(xs, ys, indexing='ij')
    if ridge == 'x':
        c = (y0 + y1) / 2; half = (y1 - y0) / 2 + oh
        zr = z0 + (half - np.abs(YY - c)) * slope; side = np.where(YY > c, R['py'], R['my'])
        inwall = (XX >= x0) & (XX < x1) & (YY >= y0) & (YY < y1)
    else:
        c = (x0 + x1) / 2; half = (x1 - x0) / 2 + oh
        zr = z0 + (half - np.abs(XX - c)) * slope; side = np.where(XX > c, R['px'], R['mx'])
        inwall = (XX >= x0) & (XX < x1) & (YY >= y0) & (YY < y1)
    sl = (slice(int(xs[0]), int(xs[-1]) + 1), slice(int(ys[0]), int(ys[-1]) + 1))
    zmax = int(zr.max()) + 1
    for z in range(int(z0) - int(oh * slope), min(zmax, S.nz)):
        zc = z + .5
        sub = S.g[sl[0], sl[1], z]
        shell = (zc <= zr) & (zc > zr - thick * slope)
        sub[shell] = side[shell]
        wl = inwall & (zc <= zr - thick * slope) & (zc >= z0)
        sub[wl] = wall
        S.g[sl[0], sl[1], z] = sub
    return zr.max()


def hipped(S, x0, y0, x1, y1, z0, rm, slope=.8, oh=4, thick=4, wall=None):
    R = roof_mats(S, rm[0], rm[1], 'x')
    X0, Y0, X1, Y1 = x0 - oh, y0 - oh, x1 + oh, y1 + oh
    xs = np.arange(X0, X1) + .5; ys = np.arange(Y0, Y1) + .5
    XX, YY = np.meshgrid(xs, ys, indexing='ij')
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2; hxh, hyh = (x1 - x0) / 2 + oh, (y1 - y0) / 2 + oh
    dx = hxh - np.abs(XX - cx); dy = hyh - np.abs(YY - cy)
    zr = z0 + np.minimum(dx, dy) * slope
    side = np.where(dx < dy, np.where(XX > cx, R['px'], R['mx']), np.where(YY > cy, R['py'], R['my']))
    for z in range(int(z0 - oh * slope), int(zr.max()) + 1):
        zc = z + .5; sub = S.g[X0:X1, Y0:Y1, z]
        shell = (zc <= zr) & (zc > zr - thick * slope); sub[shell] = side[shell]
        if wall is not None:
            wl = (zc <= zr - thick * slope) & (zc >= z0) & (XX >= x0) & (XX < x1) & (YY >= y0) & (YY < y1); sub[wl] = wall
        S.g[X0:X1, Y0:Y1, z] = sub
    return zr.max()


def win(S, face, a, z, w=14, h=22, plane=None, glass='glass_lit', shutters=True, arch=False, lightk=.5):
    g = m(S, glass); fr = m(S, 'darkwood')
    if face == 'y':
        y = plane
        S.box(a, y - 3, z, a + w, y, z + h, 0); S.box(a, y - 3, z, a + w, y - 2, z + h, g)
        if arch: S.fill_fn((a, y - 3, z + h, a + w, y, z + h + w / 2), lambda X, Y, Z: (X - a - w / 2) ** 2 + (Z - z - h) ** 2 <= (w / 2) ** 2, g)
        S.box(a - 1, y - 1, z - 2, a + w + 1, y + 2, z, m(S, 'ashlar'))
        S.box(a + w / 2 - .5, y - 3, z, a + w / 2 + .5, y - 1.5, z + h, fr); S.box(a, y - 3, z + h * .55, a + w, y - 1.5, z + h * .55 + 1, fr)
        if shutters:
            S.box(a - w / 2 - 1, y, z, a - 1, y + 1, z + h, m(S, 'pine_plank')); S.box(a + w + 1, y, z, a + w + w / 2 + 1, y + 1, z + h, m(S, 'pine_plank'))
        if glass.startswith('glass_lit') and lightk: S.light(a + w / 2, y + 6, z + h / 2, '#FFB060', lightk, 150, 6)
    else:
        x = plane
        S.box(x - 3, a, z, x, a + w, z + h, 0); S.box(x - 3, a, z, x - 2, a + w, z + h, g)
        if arch: S.fill_fn((x - 3, a, z + h, x, a + w, z + h + w / 2), lambda X, Y, Z: (Y - a - w / 2) ** 2 + (Z - z - h) ** 2 <= (w / 2) ** 2, g)
        S.box(x - 1, a - 1, z - 2, x + 2, a + w + 1, z, m(S, 'ashlar'))
        S.box(x - 3, a + w / 2 - .5, z, x - 1.5, a + w / 2 + .5, z + h, fr); S.box(x - 3, a, z + h * .55, x - 1.5, a + w, z + h * .55 + 1, fr)
        if shutters:
            S.box(x, a - w / 2 - 1, z, x + 1, a - 1, z + h, m(S, 'pine_plank')); S.box(x, a + w + 1, z, x + 1, a + w + w / 2 + 1, z + h, m(S, 'pine_plank'))
        if glass.startswith('glass_lit') and lightk: S.light(x + 6, a + w / 2, z + h / 2, '#FFB060', lightk, 150, 6)


def tdoor(S, face, a, w=22, h=50, plane=None, arch=True, z=GZ):
    d = m(S, 'oak_plank_y' if face == 'y' else 'oak_plank'); ir = m(S, 'iron')
    if face == 'y':
        y = plane
        S.box(a, y - 4, z, a + w, y, z + h, 0)
        S.fill_fn((a, y - 4, z, a + w, y - 2, z + h + (w / 2 if arch else 0)), lambda X, Y, Z: (Z < z + h) | ((X - a - w / 2) ** 2 + (Z - z - h) ** 2 <= (w / 2) ** 2), d)
        if arch: S.fill_fn((a, y - 4, z + h, a + w, y, z + h + w / 2), lambda X, Y, Z: ((X - a - w / 2) ** 2 + (Z - z - h) ** 2 <= (w / 2) ** 2), d)
        S.box(a - 4, y, z - 1, a + w + 4, y + 8, z + 1, m(S, 'ashlar'))
        for zz in (z + 10, z + h - 14): S.box(a + 1, y - 2, zz, a + w - 3, y - 1, zz + 2, ir)
    else:
        x = plane
        S.box(x - 4, a, z, x, a + w, z + h, 0)
        S.box(x - 4, a, z, x - 2, a + w, z + h, d)
        if arch: S.fill_fn((x - 4, a, z + h, x - 2, a + w, z + h + w / 2), lambda X, Y, Z: ((Y - a - w / 2) ** 2 + (Z - z - h) ** 2 <= (w / 2) ** 2), d)
        S.box(x, a - 4, z - 1, x + 8, a + w + 4, z + 1, m(S, 'ashlar'))
        for zz in (z + 10, z + h - 14): S.box(x - 2, a + 1, zz, x - 1, a + w - 3, zz + 2, ir)


def lamp(S, x, y, k=1.25, h=84):
    ir = m(S, 'iron')
    S.box(x - 1.5, y - 1.5, GZ, x + 1.5, y + 1.5, GZ + h, ir); S.box(x - 3, y - 3, GZ, x + 3, y + 3, GZ + 4, ir)
    S.box(x - 3.5, y - 3.5, GZ + h, x + 3.5, y + 3.5, GZ + h + 9, m(S, 'lamp_glass'))
    for dx, dy in ((-3.5, -3.5), (2.5, -3.5), (-3.5, 2.5), (2.5, 2.5)): S.box(x + dx, y + dy, GZ + h, x + dx + 1, y + dy + 1, GZ + h + 9, ir)
    S.box(x - 4.5, y - 4.5, GZ + h + 9, x + 4.5, y + 4.5, GZ + h + 11, ir); S.box(x - 1.5, y - 1.5, GZ + h + 11, x + 1.5, y + 1.5, GZ + h + 14, ir)
    S.light(x, y, GZ + h + 4.5, '#FFB060', k * 2.2, 360, 5)


def tree(S, x, y, s=1., rnd=None, mat='leaf'):
    rnd = rnd or random.Random(int(x * 7 + y))
    th = 60 * s
    S.cyl(x, y, GZ, GZ + th, 5 * s, m(S, 'bark'))
    for i in range(5):
        cx = x + rnd.uniform(-22, 22) * s; cy = y + rnd.uniform(-22, 22) * s; cz = GZ + th + rnd.uniform(0, 40) * s
        rx = rnd.uniform(22, 32) * s; rz = rx * .85; seed = rnd.randint(0, 999)
        mm = m(S, mat)
        S.fill_fn((cx - rx - 4, cy - rx - 4, cz - rz - 4, cx + rx + 4, cy + rx + 4, cz + rz + 4),
                  lambda X, Y, Z, cx=cx, cy=cy, cz=cz, rx=rx, rz=rz, seed=seed: ((X - cx) / rx) ** 2 + ((Y - cy) / rx) ** 2 + ((Z - cz) / rz) ** 2 <= .82 + .45 * T.vn3(X, Y, Z, 5, seed), mm)


def pine(S, x, y, s=1., rnd=None):
    rnd = rnd or random.Random(int(x * 3 + y))
    S.cyl(x, y, GZ, GZ + 30 * s, 3.5 * s, m(S, 'bark'))
    seed = rnd.randint(0, 999)
    for i, (z0, h, r) in enumerate(((20, 70, 30), (55, 60, 22), (88, 50, 14))):
        z0, h, r = GZ + z0 * s, h * s, r * s
        S.fill_fn((x - r - 3, y - r - 3, z0, x + r + 3, y + r + 3, z0 + h),
                  lambda X, Y, Z, z0=z0, h=h, r=r: np.sqrt((X - x) ** 2 + (Y - y) ** 2) <= r * (1 - (Z - z0) / h) * (.8 + .4 * T.vn3(X, Y, Z, 3, seed)), m(S, 'pine'))


def house(S, x0, y0, x1, y1, lower='ashlar', upper='tudor1', ridge='x', roof=('slate', '#3A3E48'), h1=96, h2=88, jetty=3, slope=1.0,
          wins_y=(), wins_x=(), door=None, chimney=None):
    S.box(x0, y0, GZ, x1, y1, GZ + h1, m(S, lower))
    S.box(x0, y0, GZ + h1, x1 + jetty, y1 + jetty, GZ + h1 + h2, m(S, upper))
    S.box(x0, y1, GZ + h1 - 3, x1 + jetty, y1 + jetty, GZ + h1, m(S, 'darkwood')); S.box(x1, y0, GZ + h1 - 3, x1 + jetty, y1 + jetty, GZ + h1, m(S, 'darkwood'))
    top = GZ + h1 + h2
    zt = gable(S, x0, y0, x1 + jetty, y1 + jetty, top, ridge, roof, m(S, upper), slope=slope)
    for (a, z, w, h) in wins_y: win(S, 'y', a, z, w, h, plane=(y1 + jetty if z > GZ + h1 else y1))
    for (a, z, w, h) in wins_x: win(S, 'x', a, z, w, h, plane=(x1 + jetty if z > GZ + h1 else x1))
    if door: tdoor(S, door[0], door[1], plane=(y1 if door[0] == 'y' else x1), arch=False, w=22, h=50)
    if chimney:
        cx, cy = chimney
        S.box(cx, cy, GZ + h1, cx + 12, cy + 12, int(zt) + 18, m(S, 'redbrick')); S.box(cx - 1, cy - 1, int(zt) + 18, cx + 13, cy + 13, int(zt) + 21, m(S, 'ashlar'))
        S.box(cx + 3, cy + 3, int(zt) + 19, cx + 9, cy + 9, int(zt) + 21, m(S, 'soot'))
    return zt


def build():
    S = Scene(TX, TY, TZ)
    mats(S); rnd = random.Random(21)
    g = S.g
    # ---------------- terrain
    S.box(0, 0, 0, TX, TY, GZ, m(S, 'grass'))
    # road, with ragged edges
    S.fill_fn((0, u(18.6), GZ - 1, TX, u(23.4), GZ), lambda X, Y, Z: np.abs(Y - u(21) - 6 * np.sin(X / 90)) < u(2) + 6 * T.vn2(X, Y, 18, 3), m(S, 'road'))
    S.fill_fn((u(5.5), u(12), GZ - 1, u(9.5), u(21), GZ), lambda X, Y, Z: np.abs(X - u(7.5)) < u(1.4) + 4 * T.vn2(X, Y, 12, 4), m(S, 'road'))
    # cobbled square
    S.fill_fn((u(19.5), u(10.5), GZ - 1, u(46), u(33), GZ), lambda X, Y, Z: (np.abs(X - u(32.7)) < u(12.8) - 8 * T.vn2(X, Y, 20, 5) * (Y > u(28))) & (Y < u(32.5) - 10 * T.vn2(X, Y, 25, 6)), m(S, 'cobble'))
    # river with stone banks, bridge
    rx0, rx1 = u(13.2), u(17.6)
    S.box(rx0, 0, 0, rx1, TY, GZ, 0)
    S.box(rx0, 0, 0, rx1, TY, 2, m(S, 'water'))
    S.box(rx0 - 3, 0, 0, rx0, TY, GZ, m(S, 'ashlar_dark')); S.box(rx1, 0, 0, rx1 + 3, TY, GZ, m(S, 'ashlar_dark'))
    by0, by1 = u(19.2), u(22.8)
    S.box(rx0 - 6, by0, 0, rx1 + 6, by1, GZ + 4, m(S, 'ashlar'))
    S.fill_fn((rx0, by0, 0, rx1, by1, GZ + 2), lambda X, Y, Z: ((X - (rx0 + rx1) / 2) / ((rx1 - rx0) / 2 - 4)) ** 2 + (Z / (GZ + 1)) ** 2 < 1, 0)
    S.box(rx0 - 6, by0 + 4, GZ + 3, rx1 + 6, by1 - 4, GZ + 4, m(S, 'road'))
    for yy in (by0, by1 - 4):
        S.box(rx0 - 8, yy, GZ + 4, rx1 + 8, yy + 4, GZ + 20, m(S, 'ashlar')); S.box(rx0 - 9, yy - .5, GZ + 20, rx1 + 9, yy + 4.5, GZ + 22, m(S, 'ashlar_dark'))
    # pond
    pcx, pcy = u(48), u(34.5)
    S.fill_fn((pcx - u(5), pcy - u(4), 0, pcx + u(5), pcy + u(4), GZ), lambda X, Y, Z: ((X - pcx) / u(4.4)) ** 2 + ((Y - pcy) / u(3.2)) ** 2 + .25 * T.vn2(X, Y, 20, 9) < 1, 0)
    S.fill_fn((pcx - u(5), pcy - u(4), 0, pcx + u(5), pcy + u(4), 2), lambda X, Y, Z: ((X - pcx) / u(4.4)) ** 2 + ((Y - pcy) / u(3.2)) ** 2 + .25 * T.vn2(X, Y, 20, 9) < 1, m(S, 'water'))
    for i in range(70):
        a = rnd.uniform(0, 6.28); r = 1 + rnd.uniform(-.02, .05)
        x, y = pcx + u(4.4) * r * math.cos(a), pcy + u(3.2) * r * math.sin(a)
        S.ell(x, y, GZ - 1, rnd.uniform(3, 5), rnd.uniform(3, 5), rnd.uniform(2, 3), m(S, 'ashlar_dark'))
    # ---------------- town hall + clock tower (facade faces +y)
    hx0, hy0, hx1, hy1 = u(24), u(1.5), u(39), u(10.5)
    S.box(hx0, hy0, GZ, hx1, hy1, GZ + 224, m(S, 'ashlar'))
    S.box(hx0 - 2, hy0, GZ, hx1 + 2, hy1 + 2, GZ + 14, m(S, 'ashlar_dark'))
    S.box(hx0 - 2, hy0, GZ + 112, hx1 + 2, hy1 + 2, GZ + 116, m(S, 'ashlar_dark'))
    S.box(hx0 - 2, hy0, GZ + 220, hx1 + 2, hy1 + 3, GZ + 226, m(S, 'ashlar_dark'))
    zt = hipped(S, hx0, hy0, hx1, hy1, GZ + 226, ('slate_th', '#34383F'), slope=.75, oh=6, wall=m(S, 'ashlar'))
    for a in range(hx0 + 16, hx1 - 16, 36):
        if abs(a - (hx0 + hx1) / 2) < 50: continue
        win(S, 'y', a, GZ + 34, 16, 40, plane=hy1, arch=True, shutters=False, lightk=.45)
        win(S, 'y', a, GZ + 140, 16, 40, plane=hy1, arch=True, shutters=False, lightk=.35)
    for a in range(hy0 + 30, hy1 - 20, 44):
        win(S, 'x', a, GZ + 34, 16, 40, plane=hx1, arch=True, shutters=False, lightk=.4)
        win(S, 'x', a, GZ + 140, 16, 40, plane=hx1, arch=True, shutters=False, lightk=.3)
    tx0, tx1 = u(29.5), u(33.5); ty0, ty1 = u(8.5), u(12)
    S.box(tx0, ty0, GZ, tx1, ty1, GZ + 400, m(S, 'ashlar'))
    for zz in (GZ + 116, GZ + 226, GZ + 396): S.box(tx0 - 2, ty0, zz, tx1 + 2, ty1 + 2, zz + 4, m(S, 'ashlar_dark'))
    hipped(S, tx0, ty0, tx1, ty1, GZ + 400, ('slate_tw', '#2E3238'), slope=1.3, oh=5)
    S.box((tx0 + tx1) / 2 - 1, (ty0 + ty1) / 2 - 1, GZ + 400 + 88, (tx0 + tx1) / 2 + 1, (ty0 + ty1) / 2 + 1, GZ + 400 + 112, m(S, 'iron'))
    tdoor(S, 'y', (tx0 + tx1) / 2 - 18, w=36, h=64, plane=ty1, arch=True)
    S.box(tx0 - 10, ty1, GZ - 1, tx1 + 10, ty1 + 14, GZ + 2, m(S, 'ashlar')); S.box(tx0 - 14, ty1 + 10, GZ - 1, tx1 + 14, ty1 + 20, GZ, m(S, 'ashlar'))
    ccx, ccz = (tx0 + tx1) / 2, GZ + 350
    S.fill_fn((ccx - 26, ty1, ccz - 26, ccx + 26, ty1 + 2, ccz + 26), lambda X, Y, Z: (X - ccx) ** 2 + (Z - ccz) ** 2 <= 23 ** 2, m(S, 'clock'))
    S.fill_fn((ccx - 26, ty1, ccz - 26, ccx + 26, ty1 + 3, ccz + 26), lambda X, Y, Z: np.abs(np.sqrt((X - ccx) ** 2 + (Z - ccz) ** 2) - 24) < 1.5, m(S, 'gold'))
    S.box(ccx - .8, ty1 + 2, ccz, ccx + .8, ty1 + 3, ccz + 16, m(S, 'iron')); S.fill_fn((ccx, ty1 + 2, ccz - 2, ccx + 12, ty1 + 3, ccz + 2), lambda X, Y, Z: np.abs((Z - ccz) - (X - ccx) * -.15) < 1, m(S, 'iron'))
    for a in range(12):
        ang = a * math.pi / 6; S.box(ccx + 20 * math.cos(ang) - .5, ty1 + 2, ccz + 20 * math.sin(ang) - .5, ccx + 20 * math.cos(ang) + .5, ty1 + 2.6, ccz + 20 * math.sin(ang) + .5, m(S, 'iron'))
    S.light(ccx, ty1 + 30, ccz, '#E8E0C0', .35, 120, 10)
    win(S, 'y', (tx0 + tx1) / 2 - 8, GZ + 150, 16, 34, plane=ty1, arch=True, shutters=False, lightk=.3)
    win(S, 'y', (tx0 + tx1) / 2 - 8, GZ + 250, 16, 34, plane=ty1, arch=True, shutters=False, lightk=.2)
    win(S, 'x', (ty0 + ty1) / 2 - 8, GZ + 250, 16, 34, plane=tx1, arch=True, shutters=False, lightk=.2)
    for b in (1, -1):
        S.box(ccx + b * 52 - 3, ty1, GZ + 226, ccx + b * 52 + 3, ty1 + 6, GZ + 234, m(S, 'ashlar_dark'))
    for (bx, by) in ((u(26), u(10.5) + 8), (u(37), u(10.5) + 8)):
        S.box(bx - 6, by, GZ, bx + 6, by + 6, GZ + 26, m(S, 'ashlar'))                  # planters
        S.ell(bx, by + 3, GZ + 30, 7, 4, 6, m(S, 'leaf'))
    # banners on the hall facade
    for bx in (u(27.5), u(35.5)):
        S.box(bx, hy1, GZ + 150, bx + 16, hy1 + 1, GZ + 210, m(S, 'redcloth')); S.box(bx + 7, hy1, GZ + 160, bx + 9, hy1 + 1.5, GZ + 200, m(S, 'gold')); S.box(bx + 2, hy1, GZ + 186, bx + 14, hy1 + 1.5, GZ + 188, m(S, 'gold'))
    # ---------------- houses on the north side (facades face +y)
    house(S, u(40.5), u(2.5), u(47), u(9.5), wins_y=((u(41.5), GZ + 36, 14, 22), (u(44.5), GZ + 36, 14, 22), (u(41.5), GZ + 130, 14, 22), (u(44.5), GZ + 130, 14, 22)),
          wins_x=((u(4), GZ + 130, 14, 22), (u(6.5), GZ + 130, 14, 22)), door=('y', u(43.2)), chimney=(u(41.5), u(4)), roof=('slate_h1', '#3E3A40'))
    # the tavern: red tile roof, sign
    zt2 = house(S, u(48), u(2), u(55.5), u(11), lower='plaster', upper='tudor2', roof=('tile_h2', '#6A3226'),
                wins_y=((u(48.8), GZ + 34, 16, 24), (u(53.4), GZ + 34, 16, 24), (u(48.8), GZ + 124, 14, 22), (u(51.2), GZ + 124, 14, 22), (u(53.6), GZ + 124, 14, 22)),
                wins_x=((u(3.5), GZ + 34, 16, 24), (u(6.5), GZ + 34, 16, 24), (u(3.5), GZ + 124, 14, 22), (u(6.5), GZ + 124, 14, 22), (u(9), GZ + 124, 14, 22)),
                door=('y', u(51)), chimney=(u(53), u(3)))
    S.box(u(50.6), u(11) + 3, GZ + 74, u(50.6) + 1, u(11) + 22, GZ + 76, m(S, 'iron'))
    S.box(u(50.6) - 1, u(11) + 8, GZ + 52, u(50.6) + 2, u(11) + 22, GZ + 72, m(S, 'oak'))
    S.cyl(u(50.6) + .5, u(11) + 15, GZ + 58, GZ + 66, 4, m(S, 'pewter'))
    # cottage west of the square, thatched, facade +x
    S.box(u(19), u(34), GZ, u(24.5), u(39), GZ + 78, m(S, 'plaster'))
    gable(S, u(19), u(34), u(24.5), u(39), GZ + 78, 'y', ('thatch_c', '#6E5A32'), m(S, 'plaster'), slope=1.2, oh=6, thick=8)
    for g_ in S.mats:
        pass
    win(S, 'x', u(35), GZ + 30, 14, 20, plane=u(24.5), lightk=.5); tdoor(S, 'x', u(36.8), w=20, h=48, plane=u(24.5), arch=False)
    win(S, 'y', u(20.5), GZ + 30, 14, 20, plane=u(39), lightk=.4)
    # ---------------- chapel (front with door faces +x, nave along x)
    cx0, cy0, cx1, cy1 = u(2.5), u(5.5), u(10.5), u(12)
    S.box(cx0, cy0, GZ, cx1, cy1, GZ + 150, m(S, 'ashlar_dark'))
    gable(S, cx0, cy0, cx1, cy1, GZ + 150, 'x', ('slate_ch', '#2E3036'), m(S, 'ashlar_dark'), slope=1.35, oh=5)
    for a in (u(3.6), u(5.6), u(7.6)):
        win(S, 'y', a, GZ + 44, 14, 56, plane=cy1, glass='glass_red_lit', arch=True, shutters=False, lightk=0)
        S.light(a + 7, cy1 + 8, GZ + 76, '#C03028', .55, 140, 6)
    bt0, bt1 = u(10.5), u(13); by_0, by_1 = u(7.2), u(10.3)
    S.box(bt0, by_0, GZ, bt1, by_1, GZ + 260, m(S, 'ashlar_dark'))
    S.box(bt0 - 2, by_0 - 2, GZ + 256, bt1 + 2, by_1 + 2, GZ + 262, m(S, 'ashlar'))
    hipped(S, bt0, by_0, bt1, by_1, GZ + 262, ('slate_bt', '#2A2C32'), slope=2.2, oh=4)
    for yy in (by_0 + 30, ):
        S.fill_fn((bt1 - 3, yy - 14, GZ + 190, bt1, yy + 14, GZ + 236), lambda X, Y, Z, yy=yy: (Z < GZ + 222) | ((Y - yy) ** 2 + (Z - GZ - 222) ** 2 < 14 ** 2), m(S, 'soot'))
    S.ell(bt1 - 10, by_0 + 49, GZ + 206, 8, 8, 10, m(S, 'brass'))
    ctop = GZ + 262 + 2.2 * ((bt1 - bt0) / 2 + 4)
    S.box((bt0 + bt1) / 2 - 1.5, (by_0 + by_1) / 2 - 1.5, ctop - 6, (bt0 + bt1) / 2 + 1.5, (by_0 + by_1) / 2 + 1.5, ctop + 34, m(S, 'gold'))
    S.box((bt0 + bt1) / 2 - 1.5, (by_0 + by_1) / 2 - 10, ctop + 18, (bt0 + bt1) / 2 + 1.5, (by_0 + by_1) / 2 + 10, ctop + 22, m(S, 'gold'))
    tdoor(S, 'x', (by_0 + by_1) / 2 - 15, w=30, h=62, plane=bt1, arch=True)
    S.box(bt1 + 6, (by_0 + by_1) / 2 + 20, GZ + 50, bt1 + 10, (by_0 + by_1) / 2 + 24, GZ + 62, m(S, 'lamp_glass')); S.light(bt1 + 8, (by_0 + by_1) / 2 + 22, GZ + 56, '#FFB868', 1.0, 240, 4)
    S.box(bt1, (by_0 + by_1) / 2 + 21, GZ + 62, bt1 + 10, (by_0 + by_1) / 2 + 23, GZ + 64, m(S, 'iron'))
    # ---------------- graveyard
    gx0, gy0, gx1, gy1 = u(1.5), u(24.5), u(12.5), u(38.5)
    S.box(gx0, gy0, GZ - 1, gx1, gy1, GZ, m(S, 'grass_dark'))
    ir = m(S, 'iron')
    for x in range(gx0, gx1, 5):
        for yy in (gy0, gy1 - 2):
            S.box(x, yy, GZ, x + 1.4, yy + 1.4, GZ + 30, ir); S.box(x, yy, GZ + 30, x + 1.4, yy + 1.4, GZ + 33, m(S, 'iron'))
    for y in range(gy0, gy1, 5):
        if abs(y - (gy0 + gy1) / 2) < 20: continue
        for xx in (gx0, gx1 - 2):
            S.box(xx, y, GZ, xx + 1.4, y + 1.4, GZ + 30, ir)
    for yy in (gy0, gy1 - 2): S.box(gx0, yy, GZ + 26, gx1, yy + 1.4, GZ + 28, ir)
    for xx in (gx0, gx1 - 2): S.box(xx, gy0, GZ + 26, xx + 1.4, gy1, GZ + 28, ir)
    for yy in ((gy0 + gy1) / 2 - 24, (gy0 + gy1) / 2 + 20):
        S.box(gx1 - 4, yy, GZ, gx1 + 4, yy + 8, GZ + 40, m(S, 'ashlar')); S.box(gx1 - 5, yy - 1, GZ + 40, gx1 + 5, yy + 9, GZ + 43, m(S, 'ashlar_dark'))
    S.box(gx0 + 4, (gy0 + gy1) / 2 - 4, GZ - 1, gx1 - 2, (gy0 + gy1) / 2 + 4, GZ, m(S, 'road'))
    for row in range(4):
        for col_ in range(6):
            x = gx0 + 22 + col_ * 54 + rnd.uniform(-5, 5); y = gy0 + 30 + row * 108 + rnd.uniform(-6, 6)
            if abs(y - (gy0 + gy1) / 2) < 22: continue
            k = rnd.random()
            if k < .55:
                lean = rnd.uniform(-.25, .25)
                S.fill_fn((x - 1, y - 9, GZ, x + 4, y + 9, GZ + 24), lambda X, Y, Z, y=y, lean=lean: (np.abs(Y - y - lean * (Z - GZ)) < 7) & ((Z < GZ + 16) | ((Y - y - lean * (Z - GZ)) ** 2 + (Z - GZ - 16) ** 2 < 49)), m(S, 'headstone'))
                S.box(x + 4, y - 9, GZ - 1, x + 26, y + 9, GZ, m(S, 'road'))
            elif k < .85:
                S.box(x, y - 1.5, GZ, x + 3, y + 1.5, GZ + 30, m(S, 'darkwood')); S.box(x, y - 8, GZ + 20, x + 3, y + 8, GZ + 23, m(S, 'darkwood'))
                S.box(x + 4, y - 8, GZ - 1, x + 24, y + 8, GZ + 1, m(S, 'grass_dark'))
            else:
                S.box(x - 4, y - 10, GZ, x + 22, y + 10, GZ + 10, m(S, 'ashlar')); S.box(x - 2, y - 3, GZ + 10, x + 1, y + 3, GZ + 36, m(S, 'ashlar')); S.box(x - 2, y - 10, GZ + 26, x + 1, y + 10, GZ + 29, m(S, 'ashlar'))
    # dead tree in the graveyard
    dt = (u(3), u(36))
    S.cyl(dt[0], dt[1], GZ, GZ + 90, 4, m(S, 'bark'))
    for (dx, dy, dz, l) in ((1, .3, .8, 40), (-1, .2, .9, 36), (.2, 1, .7, 30), (.4, -1, 1, 30), (.9, -.6, .5, 26)):
        n = math.sqrt(dx * dx + dy * dy + dz * dz)
        for t in np.linspace(0, l, int(l)):
            S.box(dt[0] + dx / n * t - 1, dt[1] + dy / n * t - 1, GZ + 70 + dz / n * t - 1, dt[0] + dx / n * t + 1, dt[1] + dy / n * t + 1, GZ + 70 + dz / n * t + 1, m(S, 'bark'))
    # ---------------- square furniture: well, market stalls, cart, benches, crates
    wcx, wcy = u(32), u(23.5)
    S.fill_fn((wcx - 22, wcy - 22, GZ, wcx + 22, wcy + 22, GZ + 26), lambda X, Y, Z: np.abs(np.sqrt((X - wcx) ** 2 + (Y - wcy) ** 2) - 17) < 4, m(S, 'ashlar'))
    S.cyl(wcx, wcy, GZ - 6, GZ + 2, 13, m(S, 'water'))
    for dx in (-17, 15):
        S.box(wcx + dx, wcy - 1.5, GZ + 26, wcx + dx + 3, wcy + 1.5, GZ + 72, m(S, 'oak'))
    S.box(wcx - 19, wcy - 1, GZ + 60, wcx + 19, wcy + 1, GZ + 62, m(S, 'oak'))
    gable(S, wcx - 22, wcy - 14, wcx + 22, wcy + 14, GZ + 70, 'x', ('shingle_w', '#4A3A2C'), m(S, 'oak'), slope=.9, oh=2, thick=3)
    S.cyl(wcx, wcy, GZ + 40, GZ + 48, 4, m(S, 'oak')); S.box(wcx - .5, wcy - .5, GZ + 48, wcx + .5, wcy + .5, GZ + 61, m(S, 'iron'))
    def stall(x, y, aw='awning'):
        o = m(S, 'oak')
        for dx, dy in ((0, 0), (60, 0), (0, 40), (60, 40)): S.box(x + dx, y + dy, GZ, x + dx + 3, y + dy + 3, GZ + 70 + (0 if dy else 12), o)
        S.box(x, y + 26, GZ, x + 63, y + 43, GZ + 28, m(S, 'pine_plank'))
        S.fill_fn((x - 4, y - 6, GZ + 64, x + 67, y + 50, GZ + 90), lambda X, Y, Z: np.abs((Z - GZ - 84) + (Y - y) * .45) < 1.3, m(S, aw))
        for i in range(4):
            xx = x + 4 + i * 15; kind = rnd.choice(('apple', 'herb', 'bread', 'cheese'))
            S.box(xx, y + 28, GZ + 28, xx + 13, y + 41, GZ + 32, m(S, 'pine'))
            for j in range(6): S.ell(xx + 3 + (j % 3) * 4, y + 31 + (j // 3) * 5, GZ + 33, 2.2, 2.2, 2, m(S, kind))
        S.light(x + 30, y + 50, GZ + 60, '#FFB060', .45, 120, 6)
    stall(u(21.5), u(12.5)); stall(u(39), u(13), 'awning2')
    # cart
    cxx, cyy = u(44.5), u(16)
    S.box(cxx, cyy, GZ + 14, cxx + 44, cyy + 26, GZ + 18, m(S, 'pine')); S.box(cxx, cyy, GZ + 18, cxx + 44, cyy + 2, GZ + 30, m(S, 'pine')); S.box(cxx, cyy + 24, GZ + 18, cxx + 44, cyy + 26, GZ + 30, m(S, 'pine')); S.box(cxx + 42, cyy, GZ + 18, cxx + 44, cyy + 26, GZ + 30, m(S, 'pine'))
    for yy in (cyy - 2, cyy + 26):
        S.fill_fn((cxx + 10, yy, GZ, cxx + 34, yy + 2, GZ + 24), lambda X, Y, Z: np.abs(np.sqrt((X - cxx - 22) ** 2 + (Z - GZ - 12) ** 2) - 10.5) < 1.6, m(S, 'darkwood'))
        S.box(cxx + 21, yy, GZ + 2, cxx + 23, yy + 2, GZ + 22, m(S, 'darkwood')); S.box(cxx + 12, yy, GZ + 11, cxx + 32, yy + 2, GZ + 13, m(S, 'darkwood'))
    S.box(cxx - 40, cyy + 11, GZ + 14, cxx, cyy + 13, GZ + 16, m(S, 'darkwood'))
    for i in range(5): S.ell(cxx + 8 + i * 7, cyy + 13, GZ + 26, 6, 9, 6, m(S, 'burlap'))
    Pp.FZ = GZ
    Pp.barrel(S, u(47.5), u(12.5), r=7, h=20, z=GZ); Pp.barrel(S, u(48.1), u(13.1), r=7, h=20, z=GZ)
    Pp.crate(S, u(54), u(12), 14, 14, z=GZ); Pp.crate(S, u(54.2), u(12.2), 12, 12, z=GZ + 14)
    for (bx, by) in ((u(21), u(30)), (u(41), u(30))):
        S.box(bx, by, GZ + 12, bx + 40, by + 10, GZ + 14, m(S, 'oak')); S.box(bx, by, GZ + 14, bx + 40, by + 2, GZ + 26, m(S, 'oak'))
        for xx in (bx + 3, bx + 34): S.box(xx, by, GZ, xx + 3, by + 10, GZ + 12, m(S, 'iron'))
    # ---------------- lamps
    for (x, y) in ((u(19), u(18.3)), (u(19), u(23.7)), (u(12), u(18.3)), (u(26), u(18)), (u(38), u(18)), (u(46), u(18.4)), (u(52), u(23.8)),
                   (u(26), u(29)), (u(38), u(29)), (u(32), u(13.6)), (u(5), u(18.3)), (u(9.8), u(23.7))):
        lamp(S, x, y)
    # ---------------- trees
    for (x, y, s) in ((u(17), u(35.5), 1.0), (u(43), u(37.5), 1.1), (u(53), u(30), 1.0), (u(28), u(36.5), .9), (u(20.5), u(5), .9), (u(14), u(2.5), 1.0)):
        tree(S, x, y, s, rnd, 'leaf' if rnd.random() < .5 else 'leaf2')
    for x in range(u(1), TX, u(3.3)):
        if u(23) < x < u(40): continue
        pine(S, x + rnd.uniform(-20, 20), u(.8) + rnd.uniform(-10, 14), rnd.uniform(1.05, 1.5), rnd)
    for y in range(u(14), TY, u(3.6)):
        pine(S, u(.8) + rnd.uniform(-8, 10), y + rnd.uniform(-20, 20), rnd.uniform(.9, 1.3), rnd)
    for (x, y) in ((u(50.5), u(38.5)), (u(45), u(30.5)), (u(55), u(36))): pine(S, x, y, .8, rnd)
    # bushes along the square and the river
    for i in range(40):
        x, y = rnd.choice(((u(18.2), rnd.uniform(u(24), u(38))), (rnd.uniform(u(44), u(55)), u(32.5)), (u(12.8), rnd.uniform(u(2), u(18)))))
        S.ell(x, y, GZ + 5, rnd.uniform(6, 10), rnd.uniform(6, 10), rnd.uniform(5, 8), m(S, rnd.choice(('leaf', 'leaf2'))))
    # ---------------- ground clutter: grass tufts, stones, puddles
    gid, gdk, road, cob = m(S, 'grass'), m(S, 'grass_dark'), m(S, 'road'), m(S, 'cobble')
    tuft = S.mat('tuft', T.leaves('#2A4022', '#40602E', '#162412'), outline=False)
    tuft2 = S.mat('tuft2', T.leaves('#3A4026', '#56603A', '#1E2414'), outline=False)
    R = np.random.default_rng(5)
    xs = R.integers(0, TX, 90000); ys = R.integers(0, TY, 90000)
    top = S.g[xs, ys, GZ - 1]; free = S.g[xs, ys, GZ] == 0
    ok = ((top == gid) | (top == gdk)) & free
    hs = R.integers(1, 5, ok.sum())
    for k_, (x, y, hh) in enumerate(zip(xs[ok], ys[ok], hs)):
        S.g[x, y, GZ:GZ + hh] = tuft if k_ % 3 else tuft2
    for i in range(260):
        x, y = R.integers(0, TX), R.integers(0, TY)
        if S.g[x, y, GZ - 1] in (gid, road, gdk) and S.g[x, y, GZ] == 0:
            S.ell(x, y, GZ, R.uniform(1.5, 3.5), R.uniform(1.5, 3), R.uniform(1, 2.2), m(S, 'ashlar_dark'))
    for i in range(22):
        x, y = R.integers(0, TX), R.integers(u(19), u(23))
        if S.g[x, y, GZ - 1] == road:
            rx_, ry_ = R.uniform(6, 14), R.uniform(4, 8)
            S.fill_fn((x - rx_, y - ry_, GZ - 1, x + rx_, y + ry_, GZ), lambda X, Y, Z, x=x, y=y, rx_=rx_, ry_=ry_: (((X - x) / rx_) ** 2 + ((Y - y) / ry_) ** 2 < 1) & (S.g[X.astype(int), Y.astype(int), GZ - 1] == road), m(S, 'water'))
    # ---------------- light & atmosphere
    S.sun((.35, .78, .62), '#9AB0E0', .62, soft=.05)
    S.ambient('#2A3346', 1., sky=.7, ao=.75)
    # people
    def person(name, x, y, **kw):
        img = chars.make(name, **kw); S.sprite(img, x, y, GZ, tint=tint_at(S, x, y, GZ + 40, k=1.9))
    person('aldric', u(30), u(21))
    person('watchman', u(19.8), u(20))
    person('priest', u(13.6), u(9.3))
    person('oldwoman', u(34.5), u(26))
    person('boy', u(36), u(25.2))
    person('maid', u(50), u(12.2))
    person('patron', u(23), u(17))
    return S


def halos(img, S, k=.55, ox=0, oy=0):
    """screen-space dithered glow around lamps / lit windows (atmospheric haze)"""
    a = np.array(img).astype(np.float32)
    H, W = a.shape[:2]
    for l in S.lights:
        if l[6] < 200: continue
        sx, sy = S.screen(l[0], l[1], l[2]); sx -= ox; sy -= oy
        r = 34
        x0, x1, y0, y1 = int(max(0, sx - r)), int(min(W, sx + r)), int(max(0, sy - r)), int(min(H, sy + r))
        if x1 <= x0 or y1 <= y0: continue
        ys, xs = np.mgrid[y0:y1, x0:x1]
        d = np.sqrt((xs - sx) ** 2 + (ys - sy) ** 2) / r
        g = np.clip(1 - d, 0, 1) ** 2.2 * k
        gq = np.floor(g * 6 + B4[ys % 4, xs % 4]) / 6
        a[y0:y1, x0:x1, :3] += (np.array(l[3:6]) / max(l[3:6]) * 255 * gq[..., None] * .6)
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


if __name__ == '__main__':
    import os; os.makedirs(OUT, exist_ok=True)
    t = time.time(); S = build(); print('built', time.time() - t, 'lights', len(S.lights))
    t = time.time()
    S.render(f'{OUT}/town_full.png', exposure=1.0, shafts=0, levels=7, band=256)
    print('render', time.time() - t)
    im = Image.open(f'{OUT}/town_full.png'); bg = Image.new('RGBA', im.size, (6, 8, 12, 255)); bg.alpha_composite(im)
    bg = halos(bg, S); bg.save(f'{OUT}/town_full.png')
    import pickle
    pickle.dump({'lights': S.lights, 'nx': S.nx, 'ny': S.ny, 'nz': S.nz}, open(f'{OUT}/town_meta.pkl', 'wb'))
