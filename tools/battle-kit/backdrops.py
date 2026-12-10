"""Battle backdrops: the screen a fight opens on (640x360, night).

    python3 backdrops.py ../../assets/battle [--preview sheet.png]

Writes forest.png, lakeshore.png, graveyard.png and outskirts.png. Each has a
night sky, a horizon at y=170, scenery for the encounter table, and a ground
plane with a lighter, flat "stage" where the fighters stand (enemies on the
left, the company on the right, feet around y=230-290). The bottom 64 px sit
under the command bar, so they stay dark and plain.
"""
import math, os, random, sys

import numpy as np
from PIL import Image, ImageDraw

W, H = 640, 360
HORIZON = 170
B4 = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16


def hx(c): return np.array([int(c[i:i + 2], 16) for i in (1, 3, 5)], float)
def rgb(c): return tuple(int(c[i:i + 2], 16) for i in (1, 3, 5))


def noise(seed, scale, shape=(H, W)):
    rng = np.random.default_rng(seed)
    gh, gw = shape[0] // scale + 2, shape[1] // scale + 2
    g = rng.random((gh, gw))
    ys, xs = np.mgrid[0:shape[0], 0:shape[1]] / scale
    y0, x0 = ys.astype(int), xs.astype(int); fy, fx = ys - y0, xs - x0
    fy = fy * fy * (3 - 2 * fy); fx = fx * fx * (3 - 2 * fx)
    a = g[y0, x0] * (1 - fx) + g[y0, x0 + 1] * fx
    b = g[y0 + 1, x0] * (1 - fx) + g[y0 + 1, x0 + 1] * fx
    return a * (1 - fy) + b * fy


def dither_mix(c0, c1, t, levels=6):
    """Blend two colours by t (H×W) in `levels` dithered steps."""
    ys, xs = np.mgrid[0:H, 0:W]
    q = np.floor(np.clip(t, 0, 1) * levels + B4[ys % 4, xs % 4]) / levels
    q = np.clip(q, 0, 1)[..., None]
    return hx(c0) * (1 - q) + hx(c1) * q


class Backdrop:
    def __init__(s, seed, sky=('#06070f', '#1a2036'), ground=('#141a12', '#2c3522'), moon=(500, 56)):
        s.rng = random.Random(seed); s.seed = seed
        ys, xs = np.mgrid[0:H, 0:W]
        sky_t = ys / HORIZON
        a = dither_mix(sky[0], sky[1], sky_t, 7)
        # ground: darker far, lighter near, noisy
        gt = (ys - HORIZON) / (H - HORIZON)
        n = noise(seed, 9)
        g = dither_mix(ground[0], ground[1], np.clip(gt * 1.2 + (n - 0.5) * 0.35, 0, 1), 6)
        a = np.where((ys >= HORIZON)[..., None], g, a)
        s.a = a
        s.im = None
        s.moon = moon
        # stars
        for _ in range(90):
            x, y = s.rng.randrange(W), s.rng.randrange(HORIZON - 30)
            s.a[y, x] = hx(s.rng.choice(['#8a90a8', '#c8ccd8', '#5a6078']))
        s.sync()
        if moon:
            mx, my = moon
            s.d.ellipse((mx - 30, my - 30, mx + 30, my + 30), fill=rgb('#141a2c'))
            s.d.ellipse((mx - 20, my - 20, mx + 20, my + 20), fill=rgb('#1e2640'))
            s.d.ellipse((mx - 12, my - 12, mx + 12, my + 12), fill=rgb('#d8d4c0'))
            s.d.ellipse((mx - 3, my - 7, mx + 4, my), fill=rgb('#bab6a2')); s.d.ellipse((mx + 3, my + 2, mx + 8, my + 7), fill=rgb('#bab6a2'))

    def sync(s):
        s.im = Image.fromarray(np.clip(s.a, 0, 255).astype(np.uint8)); s.d = ImageDraw.Draw(s.im)

    def pull(s):
        s.a = np.array(s.im).astype(float)

    # ------------------------------------------------------------ scenery
    def treeline(s, y, h, col, seed, kind='pine', density=1.0):
        rng = random.Random(seed)
        x = -20
        while x < W + 20:
            hh = h * (0.6 + rng.random() * 0.6); w = hh * (0.35 if kind == 'pine' else 0.6)
            if kind == 'pine':
                for k in range(4):
                    t = k / 4
                    s.d.polygon([(x - w * (1 - t * 0.7) / 2, y - hh * t * 0.9), (x + w * (1 - t * 0.7) / 2, y - hh * t * 0.9), (x, y - hh * (t + 0.35))], fill=rgb(col))
            else:
                for k in range(5):
                    cx = x + rng.uniform(-w / 3, w / 3); cy = y - hh * rng.uniform(0.45, 0.85); r = w * rng.uniform(0.28, 0.42)
                    s.d.ellipse((cx - r, cy - r * 0.85, cx + r, cy + r * 0.85), fill=rgb(col))
                s.d.rectangle((x - 2, y - hh * 0.45, x + 2, y), fill=rgb(col))
            s.d.rectangle((x - w / 2, y - 2, x + w / 2, y + 2), fill=rgb(col))
            x += w * (0.5 + rng.random() * 0.4) / density

    def trunk(s, x, top, bottom, w, col='#0c0e0a', light='#1c2016'):
        s.d.polygon([(x - w / 2, bottom), (x + w / 2, bottom), (x + w / 2 - 2, top), (x - w / 2 + 2, top)], fill=rgb(col))
        s.d.line((x - w / 2 + 2, top, x - w / 2 + 1, bottom), fill=rgb(light))
        for k in range(3):
            rx = x + s.rng.uniform(-w / 2, w / 2); s.d.line((rx, bottom, rx + s.rng.uniform(-14, 14), bottom + 6), fill=rgb(col), width=2)

    def canopy(s, cx, cy, r, col='#0a0f0a'):
        for k in range(14):
            a = s.rng.uniform(0, 2 * math.pi); d = s.rng.uniform(0, r)
            x, y = cx + math.cos(a) * d, cy + math.sin(a) * d * 0.5; rr = r * s.rng.uniform(0.3, 0.55)
            s.d.ellipse((x - rr, y - rr * 0.8, x + rr, y + rr * 0.8), fill=rgb(col))

    def stage(s, cx=320, cy=262, rx=300, ry=40, col='#3a4630', strength=0.5):
        """A flatter, lighter patch where the fighters stand."""
        s.pull()
        ys, xs = np.mgrid[0:H, 0:W]
        d = ((xs - cx) / rx) ** 2 + ((ys - cy) / ry) ** 2
        t = np.clip(1 - d, 0, 1) ** 0.7 * strength
        q = np.floor(t * 5 + B4[ys % 4, xs % 4]) / 5
        q = np.clip(q, 0, 1)[..., None] * (ys >= HORIZON)[..., None]
        s.a = s.a * (1 - q) + hx(col) * q
        s.sync()

    def mist(s, y0, y1, col='#5a6680', strength=0.35, seed=3):
        s.pull()
        ys, xs = np.mgrid[0:H, 0:W]
        n = noise(seed, 24)
        band = np.clip(1 - np.abs((ys - (y0 + y1) / 2) / ((y1 - y0) / 2)), 0, 1)
        t = band * (0.4 + n * 0.8) * strength
        q = np.floor(t * 5 + B4[ys % 4, xs % 4]) / 5
        q = np.clip(q, 0, 1)[..., None]
        s.a = s.a * (1 - q) + hx(col) * q
        s.sync()

    def footer(s):
        """Darken the bottom strip under the command bar."""
        s.pull()
        ys, xs = np.mgrid[0:H, 0:W]
        t = np.clip((ys - 290) / 40, 0, 1)
        q = np.floor(t * 4 + B4[ys % 4, xs % 4]) / 4
        s.a = s.a * (1 - np.clip(q, 0, 0.75)[..., None])
        s.sync()

    def grass_tufts(s, n, col='#3a4a2a', y0=HORIZON + 6, y1=330):
        for _ in range(n):
            x = s.rng.randrange(W); y = s.rng.randrange(y0, y1); h = 2 + (y - HORIZON) // 30
            for k in range(3): s.d.line((x + k * 2 - 2, y, x + k * 2 - 2 + s.rng.choice((-1, 0, 1)), y - h), fill=rgb(col))

    def save(s, path):
        s.im.save(path)


def forest():
    b = Backdrop(11, sky=('#05070c', '#141c26'), ground=('#0e130c', '#26301c'), moon=(560, 40))
    b.treeline(HORIZON + 4, 70, '#0c1418', 1, 'pine', 1.4)
    b.treeline(HORIZON + 10, 90, '#0a120e', 2, 'round', 1.1)
    b.mist(HORIZON - 10, HORIZON + 30, '#3a4858', 0.3, 5)
    b.treeline(HORIZON + 22, 120, '#080d08', 3, 'pine', 0.8)
    b.stage(col='#36422a', strength=0.55)
    b.grass_tufts(160)
    for (x, w) in ((18, 26), (92, 14), (604, 30), (540, 12)):
        b.trunk(x, -10, HORIZON + 60 + (w > 20) * 30, w)
    b.canopy(30, 10, 90); b.canopy(600, 0, 100); b.canopy(320, -30, 120)
    # mushrooms and a fallen log
    b.d.polygon([(150, 312), (260, 302), (262, 310), (152, 320)], fill=rgb('#1c1810')); b.d.line((150, 312, 260, 302), fill=rgb('#2e281c'))
    for (x, y) in ((182, 300), (196, 297), (420, 318)):
        b.d.line((x, y, x, y + 4), fill=rgb('#a8a090')); b.d.chord((x - 3, y - 3, x + 3, y + 2), 180, 360, fill=rgb('#7a2a2a'))
    b.footer(); return b


def lakeshore():
    b = Backdrop(12, sky=('#060810', '#1c2440'), ground=('#141410', '#2e2c22'), moon=(320, 46))
    b.treeline(HORIZON - 14, 40, '#0c1220', 1, 'round', 1.5)
    # water band with the moon's road
    b.pull(); ys, xs = np.mgrid[0:H, 0:W]
    water = (ys >= HORIZON - 14) & (ys < HORIZON + 46)
    t = (ys - (HORIZON - 14)) / 60
    wcol = dither_mix('#0e1628', '#18243e', t, 5)
    ripple = ((np.sin(xs * 0.21 + ys * 1.7) + np.sin(xs * 0.05 - ys * 0.9)) > 1.5) & water
    wcol = np.where(ripple[..., None], hx('#3a4c70'), wcol)
    road = water & (np.abs(xs - 320) < 6 + (ys - HORIZON + 14) * 0.5) & (((ys + xs // 7) % 3) == 0)
    wcol = np.where(road[..., None], hx('#a8b0c0'), wcol)
    b.a = np.where(water[..., None], wcol, b.a); b.sync()
    # shoreline mud and reeds
    b.d.polygon([(0, HORIZON + 46), (W, HORIZON + 40), (W, HORIZON + 52), (0, HORIZON + 56)], fill=rgb('#1e1c16'))
    b.stage(cy=268, col='#3a3828', strength=0.5)
    for _ in range(90):
        x = b.rng.randrange(W); y = HORIZON + 40 + b.rng.randrange(14); h = b.rng.randrange(10, 26)
        if 120 < x < 520 and b.rng.random() < 0.7: continue
        b.d.line((x, y, x + b.rng.choice((-2, -1, 1, 2)), y - h), fill=rgb(b.rng.choice(['#2a3020', '#1e2418', '#3a3a24'])))
        if b.rng.random() < 0.3: b.d.rectangle((x, y - h, x + 1, y - h + 4), fill=rgb('#3a2a1c'))
    b.mist(HORIZON + 20, HORIZON + 70, '#4a5a78', 0.4, 9)
    b.grass_tufts(60, '#3a3a26', HORIZON + 60)
    # a sunken boat and puddles
    b.d.polygon([(70, 300), (150, 296), (138, 310), (82, 312)], fill=rgb('#1a140e')); b.d.line((70, 300, 150, 296), fill=rgb('#3a2c1c'))
    for (x, y) in ((260, 318), (430, 300), (560, 322)):
        b.d.ellipse((x - 22, y - 4, x + 22, y + 4), fill=rgb('#161e30')); b.d.line((x - 10, y, x + 6, y), fill=rgb('#3a4c70'))
    b.footer(); return b


def graveyard():
    b = Backdrop(13, sky=('#07060c', '#221c2c'), ground=('#12130e', '#2a2c20'), moon=(120, 48))
    # chapel far off
    b.d.polygon([(430, HORIZON), (430, HORIZON - 40), (470, HORIZON - 62), (510, HORIZON - 40), (510, HORIZON)], fill=rgb('#0e0c14'))
    b.d.rectangle((488, HORIZON - 96, 500, HORIZON - 50), fill=rgb('#0e0c14')); b.d.polygon([(486, HORIZON - 96), (502, HORIZON - 96), (494, HORIZON - 108)], fill=rgb('#0e0c14'))
    b.d.rectangle((446, HORIZON - 30, 450, HORIZON - 22), fill=rgb('#a83a2a')); b.d.rectangle((466, HORIZON - 34, 472, HORIZON - 26), fill=rgb('#c84a2a'))
    b.treeline(HORIZON + 2, 34, '#0e0e16', 1, 'round', 1.0)
    # wall and iron fence
    b.d.rectangle((0, HORIZON - 4, W, HORIZON + 8), fill=rgb('#1e1e22')); b.d.line((0, HORIZON - 4, W, HORIZON - 4), fill=rgb('#2e2e34'))
    for x in range(0, W, 7):
        b.d.line((x, HORIZON - 22, x, HORIZON - 4), fill=rgb('#121216')); b.d.point((x, HORIZON - 23), fill=rgb('#2a2a30'))
    b.d.line((0, HORIZON - 18, W, HORIZON - 18), fill=rgb('#121216'))
    b.stage(col='#34362a', strength=0.5)
    # graves, near ones bigger
    for k in range(26):
        x = b.rng.randrange(W); y = b.rng.randrange(HORIZON + 14, 330)
        if 60 < x < 600 and 215 < y < 300: continue
        sc = 0.5 + (y - HORIZON) / 120
        w, h = int(8 * sc), int(14 * sc)
        kind = b.rng.choice(('stone', 'stone', 'cross'))
        if kind == 'stone':
            b.d.rectangle((x - w, y - h, x + w, y), fill=rgb('#3a3a3e')); b.d.chord((x - w, y - h - w, x + w, y - h + w), 180, 360, fill=rgb('#3a3a3e'))
            b.d.rectangle((x + w // 2, y - h, x + w, y), fill=rgb('#2a2a2e')); b.d.line((x - w, y - h, x - w, y), fill=rgb('#4e4e54'))
        else:
            b.d.rectangle((x - 1 * sc, y - h * 1.4, x + 1 * sc, y), fill=rgb('#4a4a50')); b.d.rectangle((x - 5 * sc, y - h, x + 5 * sc, y - h + 2 * sc), fill=rgb('#4a4a50'))
        b.d.ellipse((x - w - 3, y - 2, x + w + 3, y + 2), fill=rgb('#0e0f0a'))
    # open grave in front
    b.d.polygon([(250, 312), (330, 306), (340, 322), (258, 328)], fill=rgb('#0a0806')); b.d.polygon([(240, 310), (250, 312), (258, 328), (232, 326)], fill=rgb('#2a2418'))
    # dead tree
    b.trunk(590, 40, HORIZON + 80, 16, '#0e0c0c', '#1e1a1a')
    for (a, l) in ((-2.4, 60), (-0.9, 70), (-2.0, 40), (-1.2, 50)):
        x0, y0 = 590, 70 + l // 3
        b.d.line((x0, y0, x0 + math.cos(a) * l, y0 + math.sin(a) * l), fill=rgb('#0e0c0c'), width=3)
    b.mist(HORIZON + 10, HORIZON + 60, '#5a5a70', 0.35, 13)
    b.footer(); return b


def outskirts():
    b = Backdrop(14, sky=('#060710', '#1c2034'), ground=('#13170f', '#2c3420'), moon=(380, 44))
    # hills
    for (col, base, amp, f, ph) in (('#0e1220', HORIZON - 10, 18, 0.012, 1.0), ('#0c1410', HORIZON + 4, 12, 0.02, 2.2)):
        pts = [(x, base - amp * (0.5 + 0.5 * math.sin(x * f + ph))) for x in range(0, W + 8, 8)]
        b.d.polygon(pts + [(W, HORIZON + 20), (0, HORIZON + 20)], fill=rgb(col))
    # Ashford's roofs with lit windows
    for (x, w, h) in ((60, 40, 26), (104, 30, 20), (140, 46, 32), (196, 28, 18), (232, 36, 24)):
        y = HORIZON + 2
        b.d.rectangle((x, y - h, x + w, y), fill=rgb('#0c0c12')); b.d.polygon([(x - 4, y - h), (x + w + 4, y - h), (x + w // 2, y - h - 14)], fill=rgb('#0a0a10'))
        if b.rng.random() < 0.8: b.d.rectangle((x + w // 3, y - h // 2 - 3, x + w // 3 + 3, y - h // 2 + 1), fill=rgb('#e0a050'))
    b.d.rectangle((170, HORIZON - 64, 180, HORIZON - 30), fill=rgb('#0c0c12')); b.d.rectangle((172, HORIZON - 56, 177, HORIZON - 50), fill=rgb('#c8a060'))
    b.stage(col='#38422a', strength=0.5)
    # the road out of town
    b.d.polygon([(250, HORIZON + 4), (300, HORIZON + 4), (420, 360), (180, 360)], fill=rgb('#2a2618'))
    b.pull(); ys, xs = np.mgrid[0:H, 0:W]
    rut = (np.abs(xs - (275 + (ys - HORIZON) * 0.45)) < 1) | (np.abs(xs - (275 - (ys - HORIZON) * 0.25)) < 1)
    b.a = np.where((rut & (ys > HORIZON + 6))[..., None], hx('#1c1a10'), b.a); b.sync()
    b.stage(col='#3a3a28', strength=0.35)
    # fence, a milestone and lone trees
    for x in range(430, W, 22):
        y = HORIZON + 30 + (x - 430) // 12
        b.d.line((x, y, x, y - 18), fill=rgb('#2a2014')); b.d.line((x, y - 14, x + 22, y - 12), fill=rgb('#2a2014'))
    b.d.rectangle((120, 296, 132, 316), fill=rgb('#4a4a44')); b.d.chord((120, 290, 132, 302), 180, 360, fill=rgb('#4a4a44'))
    b.trunk(40, 90, HORIZON + 50, 10); b.canopy(40, 100, 46, '#0a100a')
    b.trunk(600, 60, HORIZON + 70, 14); b.canopy(600, 70, 60, '#0a100a')
    b.grass_tufts(140)
    b.mist(HORIZON, HORIZON + 40, '#3a4658', 0.25, 21)
    b.footer(); return b


ALL = dict(forest=forest, lakeshore=lakeshore, graveyard=graveyard, outskirts=outskirts)

if __name__ == '__main__':
    out = sys.argv[1]; os.makedirs(out, exist_ok=True)
    ims = []
    for name, fn in ALL.items():
        b = fn(); b.save(os.path.join(out, f'{name}.png')); ims.append(b.im)
    if '--preview' in sys.argv:
        sheet = Image.new('RGB', (W * 2, H * 2))
        for i, im in enumerate(ims): sheet.paste(im, ((i % 2) * W, (i // 2) * H))
        sheet.save(sys.argv[sys.argv.index('--preview') + 1])
    print('ok')
