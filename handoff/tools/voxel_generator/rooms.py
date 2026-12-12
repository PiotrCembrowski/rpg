import math, random, sys, time
import numpy as np
from PIL import Image
from vox import Scene, hx
import tex as T
import props as Pp
from props import m, FZ
import chars

OUT = '/home/claude/ashford/out'


def tint_at(S, x, y, z, k=1.7):
    c = S.amb[:3].copy() * 1.2
    for l in S.lights:
        d = math.dist((x, y, z), l[:3])
        if d < l[6]:
            f = 1 - d / l[6]; q = d / (.5 * l[6]); c += np.array(l[3:6]) * f * math.sqrt(f) / (1 + q * q) * .9
    return np.clip(c * k, .25, 1.35)


def npc(S, name, x, y, z=FZ, **kw):
    img = chars.make(name, **kw)
    if chars.PRESETS[name].get('hold') == 'lantern' and kw.get('hold', 'lantern') == 'lantern':
        S.light(x + 6, y + 6, z + 20, '#FFB050', 1.4, 220, 3)
    S.sprite(img, x, y, z, tint=tint_at(S, x, y, z + 40))


def timber_wall(S, W, D, H, every=72, Tk=8):
    dw = m(S, 'darkwood')
    for y in range(Tk, D, every): S.box(Tk, y, FZ, Tk + 2, y + 5, H, dw)
    for x in range(Tk, W, every): S.box(x, Tk, FZ, x + 5, Tk + 2, H, dw)
    S.box(Tk, Tk, H - 8, Tk + 3, D, H - 3, dw); S.box(Tk, Tk, H - 8, W, Tk + 3, H - 3, dw)


def finish(S, name, focus, exposure=1.0, shafts=.0035, levels=7):
    t = time.time()
    p = S.render(f'{OUT}/{name}_full.png', exposure=exposure * 1.12, shafts=shafts, levels=levels)
    im = Image.open(p)
    bg = Image.new('RGBA', im.size, (7, 7, 10, 255)); bg.alpha_composite(im); bg.save(f'{OUT}/{name}_full.png')
    sx, sy = S.screen(*focus)
    x0 = int(min(max(0, sx - 320), im.width - 640)); y0 = int(min(max(0, sy - 190), max(0, im.height - 360)))
    view = Image.new('RGBA', (640, 360), (7, 7, 10, 255)); view.alpha_composite(bg.crop((x0, y0, x0 + 640, y0 + 360)))
    view.save(f'{OUT}/{name}_view.png')
    view.resize((1920, 1080), Image.NEAREST).save(f'{OUT}/{name}_view_x3.png')
    print(name, im.size, f'{time.time() - t:.1f}s')


# =====================================================================================  TAVERN
def tavern():
    W, D, H = 384, 288, 132
    S = Scene(W, D, H + 48)
    rnd = random.Random(4)
    Pp.room(S, W, D, H, wall='plaster', floor='oak_plank', wainscot='panel', wz=26)
    timber_wall(S, W, D, H)
    # stone chimney breast + fireplace on the back-right wall
    S.box(130, 8, FZ, 206, 14, H, m(S, 'ashlar'))
    Pp.fireplace(S, 'y', 138, w=60, h=70, depth=16, mat='ashlar', pot=True, k=2.4)
    Pp.painting(S, 'y', 150, FZ + 80, 36, 22, canvas='#2E3A2A', Tk=14)
    # windows on the back-left wall
    for y in (150, 220): Pp.window(S, 'x', y, FZ + 44, 22, 46, arch=False, sill='oak')
    # stairs up along the back-right wall, with a rail
    Pp.stairs(S, 376, 9, 30, steps=11, rise=8, run=8, direction='-x')
    for i in range(0, 11, 2):
        S.box(376 - i * 8 - 6, 38, FZ + (i + 1) * 8, 376 - i * 8 - 4, 40, FZ + (i + 1) * 8 + 22, m(S, 'darkwood'))
    S.box(286, 38, 0, 376, 40, 1, 0)
    for i in range(11):
        S.box(376 - (i + 1) * 8, 38, FZ + (i + 1) * 8 + 20, 376 - i * 8, 40, FZ + (i + 1) * 8 + 23, m(S, 'oak'))
    # bar: shelves of bottles behind, counter in front
    Pp.shelf(S, 'x', 16, 118, z0=FZ + 34, h=58, depth=8, levels=3, content='bottles', rnd=rnd)
    for yy in (26, 52, 78, 104):
        Pp.barrel(S, 18, yy + 10, r=8, h=18, lying='x')
    S.box(10, 14, FZ, 30, 136, FZ + 2, m(S, 'darkwood'))
    Pp.counter(S, 62, 14, 130, axis='y', d=14, h=32)
    S.box(62, 144, FZ, 104, 158, FZ + 29, m(S, 'panel')); S.box(60, 142, FZ + 29, 106, 160, FZ + 32, m(S, 'oak'))
    for yy in (30, 60, 96, 120):
        Pp.tableware(S, 68, yy, FZ + 32, rnd, ('tankard', 'bottle', 'tankard'))
    Pp.candle(S, 70, 132, FZ + 32, k=.8)
    for yy in (40, 80, 120): Pp.stool(S, 88, yy)
    # tables with chairs, food and candles
    def tset(x, y, w=40, d=26):
        Pp.table(S, x, y, w, d, h=26)
        Pp.chair(S, x + 6, y - 12, '+y'); Pp.chair(S, x + w - 16, y - 12, '+y')
        Pp.chair(S, x + 8, y + d + 3, '-y'); Pp.chair(S, x - 13, y + 8, '+x')
        Pp.candle(S, x + w / 2, y + d / 2, FZ + 26, k=.9)
        for dx, dy in ((6, 6), (w - 8, 8), (10, d - 6), (w - 10, d - 6)): Pp.tableware(S, x + dx, y + dy, FZ + 26, rnd, ('tankard', 'plate', 'bread', 'plate'))
    tset(150, 120); tset(250, 160, 44, 28); tset(160, 214)
    # long bench by the window wall
    Pp.bench(S, 14, 176, 80, axis='y')
    # barrels, crates and sacks in the corner under the stairs
    Pp.barrel(S, 340, 60, r=8, h=22); Pp.barrel(S, 322, 62, r=8, h=22); Pp.barrel(S, 331, 76, r=8, h=22)
    Pp.crate(S, 350, 76, 14, 14); Pp.crate(S, 351, 77, 12, 12, z=FZ + 14)
    Pp.sack(S, 300, 64); Pp.sack(S, 306, 74)
    # chandelier, wall sconces
    Pp.chandelier(S, 210, 170, FZ + 96, r=16, n=6, k=1.5, top=H)
    for (y, z) in ((122, FZ + 58),):
        S.box(8, y - 1, z - 4, 12, y + 1, z, m(S, 'iron')); Pp.candle(S, 11, y, z, k=.9, holder='iron')
    S.light(-60, 185, 160, '#8EA6D8', 0, 1)  # placeholder
    S.lights.pop()
    S.sun((-.8, -.15, .55), '#7E96CC', .55, soft=.05)
    S.ambient('#2C2A36', 1., ao=.7)
    # lived-in detail
    for i, (x, y) in enumerate(((112, 24), (118, 24), (124, 24), (115, 24), (121, 24))):
        z = FZ + 2 + (i // 3) * 5
        S.cyly(14, 30, x, z + 2.5, 2.6, m(S, 'oak'))                                   # log pile beside the hearth
    S.box(210, 14, FZ, 212, 16, FZ + 30, m(S, 'iron')); S.box(207, 14, FZ + 2, 215, 18, FZ + 3, m(S, 'iron'))
    for yy in range(26, 130, 12):                                                            # mugs hanging over the bar
        S.box(40, yy, FZ + 96, 41, yy + 1, FZ + 104, m(S, 'iron')); S.cyl(40.5, yy + .5, FZ + 90, FZ + 96, 2, m(S, 'pewter'))
    S.box(36, 18, FZ + 104, 44, 132, FZ + 106, m(S, 'darkwood'))
    S.box(8, 182, FZ + 64, 9, 210, FZ + 66, 0)
    S.cyly(186, 206, 10, FZ + 76, 9, 0)
    S.fill_fn((8, 186, FZ + 66, 11, 206, FZ + 86), lambda X, Y, Z: (Y - 196) ** 2 + (Z - FZ - 76) ** 2 <= 81, m(S, 'redcloth'))   # shield
    S.box(9.5, 195, FZ + 66, 11.5, 197, FZ + 86, m(S, 'gold')); S.box(9.5, 187, FZ + 75, 11.5, 205, FZ + 77, m(S, 'gold'))
    for a in (1, -1):
        S.fill_fn((8, 180, FZ + 58, 12, 212, FZ + 96), lambda X, Y, Z, a=a: np.abs((Y - 196) - a * (Z - FZ - 76) * 1.0) < 1.1, m(S, 'darkwood'))
    Pp.door(S, 'x', 248, w=28, h=60, arch=False, mat='oak_plank_y')
    S.box(8, 228, FZ + 40, 10, 244, FZ + 60, m(S, 'darkwood'))
    for (yy, zz) in ((230, FZ + 50), (236, FZ + 46), (238, FZ + 54)): S.box(10, yy, zz, 10.6, yy + 5, zz + 6, m(S, 'paper'))
    straw = S.mat('strawbits', T.thatch('#8A7440'), outline=False)
    for i in range(140):
        x, y = rnd.uniform(110, 370), rnd.uniform(80, 280)
        if S.g[int(x), int(y), FZ] == 0: S.box(x, y, FZ, x + rnd.choice((2, 3)), y + 1, FZ + 1, straw)
    S.box(209, 169, FZ + 102, 211, 171, H, m(S, 'iron'))
    # people
    npc(S, 'barkeep', 40, 78)
    npc(S, 'patron', 172, 108)
    npc(S, 'maid', 228, 210)
    npc(S, 'hooded', 300, 250)
    npc(S, 'watchman', 130, 245)
    npc(S, 'aldric', 220, 262)
    finish(S, 'tavern', (220, 200, 30))
    return S


def herbs(S, axis, c, a0, a1, z, rnd):
    hb = m(S, 'herb'); st = m(S, 'darkwood')
    if axis == 'y': S.box(c - 1, a0, z, c + 1, a1, z + 2, st)
    else: S.box(a0, c - 1, z, a1, c + 1, z + 2, st)
    a = a0 + 4
    while a < a1 - 4:
        ln = rnd.randint(8, 14)
        x, y = (c, a) if axis == 'y' else (a, c)
        S.box(x - .3, y - .3, z - 3, x + .3, y + .3, z, m(S, 'linen'))
        S.ell(x, y, z - 3 - ln / 2, 2.5, 2.5, ln / 2, hb)
        a += rnd.randint(6, 10)


# =====================================================================================  CHAPEL
def chapel():
    W, D, H = 384, 256, 170
    S = Scene(W, D, H + 48); rnd = random.Random(7)
    Pp.room(S, W, D, H, wall='ashlar_dark', floor='flag', base='ashlar')
    for y in (40, 120, 200 - 10):
        Pp.window(S, 'x', y, FZ + 50, 22, 84, glass='glass_red', arch=True, sill='ashlar')
    Pp.door(S, 'x', 218, w=30, h=70, arch=True)
    # sanctuary: raised dais, altar, crucifix on the back-right wall
    S.box(120, 8, FZ, 300, 60, FZ + 6, m(S, 'ashlar'))
    S.box(130, 60, FZ, 290, 66, FZ + 3, m(S, 'ashlar'))
    S.box(170, 22, FZ + 6, 250, 42, FZ + 36, m(S, 'ashlar'))
    S.box(168, 20, FZ + 36, 252, 44, FZ + 38, m(S, 'linen'))
    S.box(168, 42, FZ + 14, 252, 44.5, FZ + 38, m(S, 'linen')); S.box(200, 43, FZ + 14, 220, 45, FZ + 36, m(S, 'redcloth'))
    S.box(207, 43.5, FZ + 20, 213, 45.5, FZ + 32, m(S, 'gold')); S.box(204, 43.5, FZ + 26, 216, 45.5, FZ + 28, m(S, 'gold'))
    S.box(200, 28, FZ + 38, 222, 38, FZ + 40, m(S, 'holy')); S.light(211, 33, FZ + 46, '#FFE0A0', 1.0, 160, 6)
    S.box(208, 8, FZ + 60, 214, 11, FZ + 150, m(S, 'darkwood')); S.box(190, 8, FZ + 118, 232, 11, FZ + 124, m(S, 'darkwood'))
    S.box(209.5, 10, FZ + 100, 212.5, 12, FZ + 126, m(S, 'bone'))
    S.box(180, 8, FZ + 56, 242, 9, FZ + 160, m(S, 'redcloth'))
    S.box(186, 8.5, FZ + 64, 236, 9.5, FZ + 152, m(S, 'ashlar_dark'))
    S.box(180, 8, FZ + 56, 242, 9, FZ + 60, m(S, 'gold'))
    for x in (150, 270):
        Pp.candelabra(S, x, 50, h=44, k=1.1)
    for x in (176, 244):
        Pp.candle(S, x, 32, FZ + 38, k=.8, h=10)
    # pews in two columns facing the altar, carpet down the aisle
    S.box(194, 66, FZ, 228, D - 10, FZ + 1, m(S, 'redcloth'))
    S.box(194, 66, FZ, 196, D - 10, FZ + 1.4, m(S, 'gold')); S.box(226, 66, FZ, 228, D - 10, FZ + 1.4, m(S, 'gold'))
    for i, y in enumerate(range(90, D - 20, 30)):
        Pp.pew(S, 110, y, 78, 'x'); Pp.pew(S, 236, y, 78, 'x')
    # side: font, votive stand, statue niche
    S.cyl(60, 150, FZ, FZ + 26, 9, m(S, 'ashlar')); S.cyl(60, 150, FZ + 26, FZ + 32, 13, m(S, 'ashlar')); S.cyl(60, 150, FZ + 30, FZ + 32, 10, m(S, 'water' if 'water' in S.byname else 'bottle_c'))
    S.box(40, 66, FZ, 76, 78, FZ + 24, m(S, 'darkwood'))
    for i in range(7): Pp.candle(S, 44 + i * 5, 70 + (i % 2) * 4, FZ + 24, k=.35, h=4 + i % 3, rad=90)
    for x in (330, 360):
        S.box(x, 8, FZ, x + 4, 20, H, m(S, 'ashlar'))
    S.sun((-.75, -.2, .6), '#A0B4E8', 1.25, soft=.04)
    S.ambient('#262634', 1., ao=.7)
    npc(S, 'priest', 212, 62, FZ + 6)
    npc(S, 'oldwoman', 140, 160)
    npc(S, 'aldric', 212, 210)
    finish(S, 'chapel', (212, 130, 20), shafts=.0022)
    return S


# =====================================================================================  COUNCIL HALL
def council():
    W, D, H = 384, 288, 150
    S = Scene(W, D, H + 48); rnd = random.Random(8)
    Pp.room(S, W, D, H, wall='ashlar', floor='flag_warm', wainscot='panel', wz=34)
    for y in (60, 150):
        Pp.window(S, 'x', y, FZ + 54, 24, 70, arch=True, sill='ashlar')
    Pp.fireplace(S, 'y', 266, w=64, h=76, depth=16, mat='ashlar_dark', k=2.4)
    Pp.banner(S, 'y', 60, FZ + 70, 22, 56, 'redcloth'); Pp.banner(S, 'y', 110, FZ + 70, 22, 56, 'bluecloth')
    Pp.painting(S, 'y', 170, FZ + 70, 48, 36, canvas='#3A2A20')
    S.box(8, 214, FZ + 56, 10, 270, FZ + 104, m(S, 'darkwood')); S.box(9, 216, FZ + 58, 10.6, 268, FZ + 102, m(S, 'mapcloth'))
    for (yy, zz) in ((230, FZ + 80), (250, FZ + 70), (240, FZ + 92)): S.box(10.4, yy, zz, 11, yy + 2, zz + 2, m(S, 'redcloth'))
    Pp.rug(S, 90, 96, 300, 200, c='#4A1828', border='#A88440', field='#20182E')
    Pp.table(S, 120, 126, 150, 40, h=28, mat='darkwood', trestle=True)
    for x in range(128, 262, 26):
        Pp.chair(S, x, 112, '+y', mat='darkwood', back=26); Pp.chair(S, x, 170, '-y', mat='darkwood', back=26)
    Pp.chair(S, 100, 140, '+x', mat='darkwood', back=34)
    for x, kind in ((140, 'paper'), (180, 'candle'), (214, 'paper'), (240, 'candle')):
        if kind == 'candle': Pp.candle(S, x, 146, FZ + 28, k=.8, h=8)
        else: S.box(x, 136, FZ + 28, x + 12, 146, FZ + 28.6, m(S, 'paper'))
    S.box(196, 148, FZ + 28, 210, 158, FZ + 31, m(S, 'oxblood' if 'oxblood' in S.byname else 'redcloth'))
    Pp.tableware(S, 160, 154, FZ + 28, rnd, ('tankard',)); Pp.tableware(S, 226, 136, FZ + 28, rnd, ('bottle',))
    Pp.chandelier(S, 195, 146, FZ + 110, r=20, n=8, k=1.6, top=H)
    Pp.chest(S, 30, 30, 24, 14); Pp.shelf(S, 'x', 96, 40, z0=FZ, h=60, depth=10, levels=3, rnd=rnd)
    S.box(350, 220, FZ, 362, 232, FZ + 40, m(S, 'darkwood'))
    for x in (330, 352):
        S.box(x, 60, FZ, x + 10, 70, FZ + 6, m(S, 'iron')); S.box(x + 3, 63, FZ + 6, x + 7, 67, FZ + 54, m(S, 'iron'))
        S.ell(x + 5, 65, FZ + 62, 6, 5, 8, m(S, 'iron'))
    S.sun((-.75, -.2, .6), '#8EA6D8', .8, soft=.04)
    S.ambient('#26262F', 1., ao=.7)
    npc(S, 'elder', 110, 152)
    npc(S, 'watchman', 330, 100, hold=None)
    npc(S, 'aldric', 220, 236)
    finish(S, 'council', (210, 170, 20))
    return S


# =====================================================================================  LIBRARY
def library():
    W, D, H = 320, 256, 160
    S = Scene(W, D, H + 48); rnd = random.Random(9)
    Pp.room(S, W, D, H, wall='plaster', floor='oak_plank_y', wainscot='panel', wz=20)
    timber_wall(S, W, D, H, every=96)
    for p in (12, 64, 116):
        Pp.shelf(S, 'y', p, 50, z0=FZ, h=130, depth=12, levels=7, rnd=rnd)
    Pp.shelf(S, 'x', 12, 60, z0=FZ, h=130, depth=12, levels=7, rnd=rnd)
    Pp.shelf(S, 'x', 72, 60, z0=FZ, h=130, depth=12, levels=7, rnd=rnd)
    Pp.window(S, 'x', 160, FZ + 50, 24, 70, arch=True, sill='oak')
    Pp.window(S, 'y', 220, FZ + 50, 24, 70, arch=True, sill='oak')
    # rolling ladder
    for yy in (40, 52):
        S.fill_fn((20, yy, FZ, 40, yy + 2, FZ + 132), lambda X, Y, Z: np.abs(X - (36 - (Z - FZ) * .12)) < 1.2, m(S, 'oak'))
    for zz in range(FZ + 10, FZ + 130, 12):
        x = 36 - (zz - FZ) * .12; S.box(x - 1, 40, zz, x + 1, 54, zz + 1.5, m(S, 'oak'))
    # big reading desk with open books, candles, inkwell, scrolls
    Pp.table(S, 120, 110, 90, 40, h=28, mat='darkwood', trestle=True)
    S.box(150, 120, FZ + 28, 172, 136, FZ + 29, m(S, 'paper')); S.box(160.5, 120, FZ + 28, 161.5, 136, FZ + 30, m(S, 'darkwood'))
    for i in range(4): S.box(126 + i, 140, FZ + 28 + i * 2.2, 142 - i, 148, FZ + 30 + i * 2.2, m(S, 'books'))
    S.cyl(186, 140, FZ + 28, FZ + 31, 1.8, m(S, 'bottle_b')); S.box(186, 140, FZ + 31, 186.5, 144, FZ + 38, m(S, 'linen'))
    for (x, y) in ((190, 118), (196, 126)): S.cylx(x, x + 16, y, FZ + 30, 2, m(S, 'paper'))
    Pp.candle(S, 140, 118, FZ + 28, k=1.0, h=10); Pp.candle(S, 200, 146, FZ + 28, k=.8, h=6)
    Pp.chair(S, 160, 154, '-y', mat='darkwood', back=24)
    # globe stand, chest of scrolls, sacks of parchment
    S.cyl(250, 200, FZ, FZ + 2, 6, m(S, 'darkwood')); S.box(249, 199, FZ + 2, 251, 201, FZ + 24, m(S, 'darkwood'))
    S.ell(250, 200, FZ + 32, 9, 9, 9, S.mat('globe', T.plaster('#6A7A5A', .25, stain='#2A3A4A', stain_k=.8)))
    S.fill_fn((238, 188, FZ + 20, 262, 212, FZ + 44), lambda X, Y, Z: np.abs(np.sqrt((X - 250) ** 2 + (Z - FZ - 32) ** 2) - 11) < 1, m(S, 'brass'))
    Pp.chest(S, 260, 30, 26, 16); Pp.sack(S, 250, 70); Pp.sack(S, 262, 76); Pp.crate(S, 280, 60, 16, 16)
    for i in range(6): S.cylx(286, 300, 62 + i * 2.5, FZ + 18 + (i % 2) * 2, 1.6, m(S, 'paper'))
    Pp.rug(S, 100, 90, 230, 180, c='#2A3A2A', border='#9A7A40', field='#1A221A')
    Pp.chandelier(S, 165, 130, FZ + 100, r=14, n=6, k=1.2, top=H)
    for (wall, p) in (('x', 150), ('y', 200)):
        if wall == 'x': S.box(8, p - 1, FZ + 66, 12, p + 1, FZ + 70, m(S, 'iron')); Pp.candle(S, 11, p, FZ + 70, k=.8, holder='iron')
        else: S.box(p - 1, 8, FZ + 66, p + 1, 12, FZ + 70, m(S, 'iron')); Pp.candle(S, p, 11, FZ + 70, k=.8, holder='iron')
    S.sun((-.75, -.25, .6), '#8EA6D8', .8, soft=.04)
    S.ambient('#2E2A36', 1., ao=.75)
    npc(S, 'scholar', 165, 100)
    npc(S, 'aldric', 220, 200)
    finish(S, 'library', (180, 150, 20), shafts=.0022)
    return S


# =====================================================================================  COTTAGE (old woman's house)
def cottage():
    W, D, H = 320, 256, 120
    S = Scene(W, D, H + 48); rnd = random.Random(10)
    Pp.room(S, W, D, H, wall='plaster_w', floor='pine_plank', wainscot=None, base='darkwood')
    timber_wall(S, W, D, H, every=80)
    Pp.fireplace(S, 'y', 150, w=56, h=64, depth=14, mat='ashlar', pot=True, k=2.2)
    Pp.window(S, 'x', 70, FZ + 40, 22, 38, arch=False, sill='oak')
    Pp.bed(S, 30, 150, L=60, W=34, blanket='bluecloth', axis='x')
    Pp.bed(S, 240, 30, L=60, W=34, blanket='redcloth', axis='y')
    Pp.table(S, 120, 120, 48, 30, h=24, mat='pine')
    Pp.stool(S, 112, 160); Pp.stool(S, 180, 130); Pp.chair(S, 140, 160, '-y', mat='pine')
    Pp.tableware(S, 130, 128, FZ + 24, rnd, ('bread',)); Pp.tableware(S, 152, 140, FZ + 24, rnd, ('plate',)); Pp.candle(S, 160, 128, FZ + 24, k=.8)
    S.cyl(136, 142, FZ + 24, FZ + 30, 5, m(S, 'ceramic'))
    Pp.shelf(S, 'y', 80, 54, z0=FZ + 40, h=40, depth=8, levels=2, content='jars', rnd=rnd)
    Pp.shelf(S, 'x', 110, 40, z0=FZ + 50, h=30, depth=8, levels=2, content='jars', rnd=rnd)
    herbs(S, 'x', 40, 30, 120, FZ + 100, rnd)
    Pp.barrel(S, 30, 30, 8, 22); Pp.sack(S, 48, 26); Pp.sack(S, 30, 48)
    S.box(214, 20, FZ, 222, 28, FZ + 20, m(S, 'oak'))
    for i in range(3): S.cyly(18, 34, 220 + i * 5, FZ + 3 + (i % 2) * 4, 2.5, m(S, 'oak'))
    # spinning wheel
    S.fill_fn((200, 170, FZ + 6, 204, 200, FZ + 36), lambda X, Y, Z: np.abs(np.sqrt((Y - 185) ** 2 + (Z - FZ - 21) ** 2) - 13) < 1.2, m(S, 'oak'))
    S.box(196, 170, FZ, 206, 200, FZ + 6, m(S, 'oak')); S.box(201, 184, FZ + 6, 203, 186, FZ + 22, m(S, 'oak'))
    Pp.rug(S, 100, 100, 200, 190, c='#4A3020', border='#7A6A3A', field='#2A2018')
    S.sun((-.8, -.2, .55), '#8EA6D8', .7, soft=.05)
    S.ambient('#28242C', 1., ao=.7)
    npc(S, 'oldwoman', 190, 70)
    npc(S, 'boy', 104, 140)
    npc(S, 'aldric', 220, 200)
    finish(S, 'cottage', (160, 130, 20))
    return S


# =====================================================================================  STOREROOM
def storeroom():
    W, D, H = 288, 256, 120
    S = Scene(W, D, H + 48); rnd = random.Random(11)
    Pp.room(S, W, D, H, wall='brick', floor='flag', base=None)
    S.box(8, 8, H - 14, W, D, H - 8, 0)
    for x in range(40, W, 64): S.box(x, 8, FZ, x + 8, 16, H, m(S, 'darkwood'))
    Pp.window(S, 'x', 110, FZ + 70, 18, 22, arch=False, sill='ashlar')
    for i, (x, y) in enumerate(((20, 20), (20, 36), (20, 52), (36, 20), (52, 20))):
        Pp.barrel(S, x + 4, y + 4, 7, 20)
    Pp.barrel(S, 22, 28, 7, 20, z=FZ + 20); Pp.barrel(S, 40, 22, 7, 20, z=FZ + 20)
    for (x, y, s, z) in ((90, 16, 18, FZ), (110, 16, 18, FZ), (92, 18, 16, FZ + 18), (130, 16, 16, FZ), (200, 16, 20, FZ), (222, 16, 16, FZ), (202, 18, 16, FZ + 20)):
        Pp.crate(S, x, y, s, s, z=z)
    for (x, y) in ((160, 22), (172, 24), (166, 34), (240, 70), (252, 76), (246, 88)): Pp.sack(S, x, y)
    Pp.shelf(S, 'x', 150, 70, z0=FZ, h=80, depth=10, levels=4, content='jars', rnd=rnd)
    Pp.table(S, 120, 120, 44, 26, h=24, mat='pine')
    S.box(130, 126, FZ + 24, 150, 140, FZ + 25, m(S, 'paper')); S.box(132, 130, FZ + 25, 146, 132, FZ + 25.5, m(S, 'darkwood'))
    S.ell(156, 132, FZ + 28, 4, 3, 4, m(S, 'apple'))
    Pp.barrel(S, 200, 160, 8, 20, lying='x')
    for i in range(8):
        S.box(60 + i * 18, 230, FZ, 60 + i * 18 + 14, 244, FZ + rnd.randint(1, 3), m(S, 'straw'))
    S.sun((-.85, -.2, .5), '#8EA6D8', .9, soft=.03)
    S.ambient('#24242C', 1., ao=.75)
    npc(S, 'watchman', 150, 170)
    finish(S, 'storeroom', (150, 120, 20), shafts=.0025)
    return S


# =====================================================================================  HERBALIST
def herbalist():
    W, D, H = 288, 224, 120
    S = Scene(W, D, H + 48); rnd = random.Random(12)
    Pp.room(S, W, D, H, wall='plaster', floor='flag', base='darkwood')
    timber_wall(S, W, D, H, every=64)
    Pp.window(S, 'x', 120, FZ + 44, 20, 34, glass='glass_night', arch=False, sill='oak')
    Pp.shelf(S, 'y', 40, 70, z0=FZ, h=96, depth=10, levels=5, content='jars', rnd=rnd)
    Pp.shelf(S, 'y', 120, 50, z0=FZ + 40, h=56, depth=8, levels=3, content='jars', rnd=rnd)
    for i, x in enumerate((48, 64, 82, 96)):
        S.ell(x, 13, FZ + 99, 3.5, 3, 3.5, m(S, 'bone')); S.pix if False else None
        S.box(x - 2, 15.5, FZ + 98, x - 1, 16.2, FZ + 99, m(S, 'soot')); S.box(x + 1, 15.5, FZ + 98, x + 2, 16.2, FZ + 99, m(S, 'soot'))
    herbs(S, 'y', 40, 20, 200, FZ + 100, rnd); herbs(S, 'x', 60, 120, 270, FZ + 100, rnd)
    # cauldron with a green glow over a small fire
    S.box(150, 110, FZ, 182, 142, FZ + 2, m(S, 'ash'))
    for a in (0, 2.1, 4.2): S.box(166 + 14 * math.cos(a) - 1, 126 + 14 * math.sin(a) - 1, FZ, 166 + 14 * math.cos(a) + 1, 126 + 14 * math.sin(a) + 1, FZ + 30, m(S, 'iron'))
    S.ell(166, 126, FZ + 16, 12, 12, 10, m(S, 'iron')); S.cyl(166, 126, FZ + 22, FZ + 26, 9, m(S, 'iron')); S.cyl(166, 126, FZ + 24, FZ + 27, 8, m(S, 'green_glow'))
    S.light(166, 126, FZ + 34, '#7AE060', 1.8, 220, 6)
    fm = S.mat('fire_h', T.fire(FZ + 1, 8), block=False, outline=False)
    S.fill_fn((156, 116, FZ + 1, 176, 136, FZ + 8), lambda X, Y, Z: (X - 166) ** 2 + (Y - 126) ** 2 < 60 - (Z - FZ) * 6, fm)
    S.light(166, 126, FZ + 6, '#FF8A3A', .9, 140, 6)
    for i in range(5): S.ell(166 + rnd.uniform(-6, 6), 126 + rnd.uniform(-6, 6), FZ + 34 + i * 7, 3, 3, 2.5, S.mat('vapour', T.glow('#6AB060', .5), block=False, outline=False))
    # work table with mortar, jars, open book, candle; straw bed; stool
    Pp.table(S, 200, 40, 50, 26, h=26, mat='darkwood')
    S.cyl(212, 50, FZ + 26, FZ + 31, 4, m(S, 'ashlar')); S.cyl(212, 50, FZ + 29, FZ + 31, 2.5, m(S, 'herb'))
    for (x, y) in ((228, 48), (236, 56), (240, 46)): S.cyl(x, y, FZ + 26, FZ + 33, 2.2, m(S, 'bottle_g'))
    S.box(214, 58, FZ + 26, 228, 64, FZ + 27, m(S, 'paper')); Pp.candle(S, 244, 60, FZ + 26, k=.7)
    S.box(30, 140, FZ, 90, 176, FZ + 6, m(S, 'straw')); S.box(32, 142, FZ + 6, 70, 174, FZ + 9, m(S, 'burlap'))
    Pp.stool(S, 190, 90)
    Pp.rug(S, 120, 90, 210, 160, c='#2A2A1A', border='#5A6A3A', field='#1A1A12')
    for (x, y) in ((60, 60), (250, 120), (240, 180)): S.cyl(x, y, FZ, FZ + 12, 6, m(S, 'ceramic')); S.ell(x, y, FZ + 18, 8, 8, 8, m(S, 'herb'))
    S.sun((-.8, -.2, .55), '#8EA6D8', .5, soft=.05)
    S.ambient('#222824', 1., ao=.75)
    npc(S, 'herbalist', 170, 160)
    finish(S, 'herbalist', (160, 120, 20), shafts=.0035)
    return S


if __name__ == '__main__':
    import os; os.makedirs(OUT, exist_ok=True)
    for n in sys.argv[1:]: globals()[n]()
