"""Battle stages: layered 320x180 night backdrops for the fight screen.

    python3 stages.py ../../assets/battle/stages [--preview sheet.png]

The fight is drawn on a 320x180 pixel grid (shown at 2x), so every layer is
authored at that size. Each stage is five layers, drawn back to front with
parallax as the battle camera drifts (+-16 px):

    sky.png     opaque: gradient, stars, moon and halo, clouds  (parallax 0.1)
    far.png     distant hills / treeline / buildings             (0.3)
    mid.png     the nearer scenery standing on the horizon       (0.6)
    ground.png  the ground plane the fighters stand on           (1.0)
    front.png   dark foreground framing at the edges             (1.4)

Each layer is 320 + 2*pad wide (pad = ceil(16*parallax) + 2) and is drawn at
x = -pad - camX*parallax. Scenery is lit by the stage's moon; the fighters get
their light from the battle art itself (battle/stage.ts STAGES[...].moon
must match the moon_at given to sky() here, for the water glints). Colours come from a small ramp per stage and
are blended with 4x4 ordered dithering only.
"""
import math, os, random, sys

import numpy as np
from PIL import Image, ImageDraw

W, H = 320, 180
HORIZON = 104
CAM = 16
PARALLAX = dict(sky=0.1, far=0.3, mid=0.6, ground=1.0, front=1.4)
B4 = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16


def pad_for(name):
    return math.ceil(CAM * PARALLAX[name]) + 2


def hx(c):
    return np.array([int(c[i:i + 2], 16) for i in (1, 3, 5)], float)


def rgb(c):
    return tuple(int(c[i:i + 2], 16) for i in (1, 3, 5))


def noise(seed, scale, w, h, octaves=1):
    rng = np.random.default_rng(seed)
    total = np.zeros((h, w)); amp = 1.0; norm = 0
    for o in range(octaves):
        sc = max(1, scale / (2 ** o))
        gh, gw = int(h / sc) + 3, int(w / sc) + 3
        g = rng.random((gh, gw))
        ys, xs = np.mgrid[0:h, 0:w] / sc
        y0, x0 = ys.astype(int), xs.astype(int)
        fy, fx = ys - y0, xs - x0
        fy = fy * fy * (3 - 2 * fy); fx = fx * fx * (3 - 2 * fx)
        a = g[y0, x0] * (1 - fx) + g[y0, x0 + 1] * fx
        b = g[y0 + 1, x0] * (1 - fx) + g[y0 + 1, x0 + 1] * fx
        total += (a * (1 - fy) + b * fy) * amp; norm += amp; amp *= 0.5
    return total / norm


def ramp(t, colors, ox=0):
    """Map t (HxW, 0..1) onto a colour ramp with ordered dithering between steps."""
    h, w = t.shape
    ys, xs = np.mgrid[0:h, 0:w]
    n = len(colors) - 1
    v = np.clip(t, 0, 1) * n
    i = np.floor(v).astype(int); f = v - i
    i = np.clip(i, 0, n)
    up = f > B4[ys % 4, (xs + ox) % 4]
    idx = np.clip(np.where(up, i + 1, i), 0, n)
    pal = np.array([hx(c) for c in colors])
    return pal[idx]


class Layer:
    def __init__(s, name, opaque=False):
        s.name = name; s.pad = pad_for(name); s.w = W + 2 * s.pad
        s.a = np.zeros((H, s.w, 4), np.uint8)
        if opaque: s.a[..., 3] = 255
        s.sync()

    def sync(s):
        s.im = Image.fromarray(s.a, 'RGBA'); s.d = ImageDraw.Draw(s.im)

    def pull(s):
        s.a = np.array(s.im)

    def X(s, x):
        """Screen x (0..320 when the camera is centred) -> layer x."""
        return x + s.pad

    def paint(s, mask, col):
        s.pull(); s.a[mask, :3] = col[mask] if col.ndim == 3 else col; s.a[mask, 3] = 255; s.sync()

    def px(s, x, y, c):
        if 0 <= x < s.w and 0 <= y < H: s.im.putpixel((int(x), int(y)), rgb(c) + (255,))

    def save(s, path):
        s.im.save(path)


# ---------------------------------------------------------------------------- shapes
def shade_blob(L, cx, cy, rx, ry, ramp_cols, rng, light=(-0.6, -0.8), rough=0.18):
    """A lumpy round clump lit from the upper left, shaded on a colour ramp."""
    x0, x1 = int(cx - rx - 2), int(cx + rx + 3); y0, y1 = int(cy - ry - 2), int(cy + ry + 3)
    ys, xs = np.mgrid[y0:y1, x0:x1]
    dx = (xs - cx) / rx; dy = (ys - cy) / ry
    ang = np.arctan2(dy, dx)
    wob = 1 + rough * (np.sin(ang * 5 + rng.random() * 6) * 0.6 + np.sin(ang * 9 + rng.random() * 6) * 0.4)
    r = np.sqrt(dx * dx + dy * dy) / wob
    m = r <= 1
    nz = np.sqrt(np.clip(1 - r * r, 0, 1))
    lit = np.clip(-(dx * light[0] + dy * light[1]) * 0.7 + nz * 0.5, 0, 1)
    cols = ramp(lit, ramp_cols, ox=x0)
    L.pull()
    sub = L.a[max(0, y0):y1, max(0, x0):x1]
    mm = m[max(0, -y0):, max(0, -x0):][:sub.shape[0], :sub.shape[1]]
    cc = cols[max(0, -y0):, max(0, -x0):][:sub.shape[0], :sub.shape[1]]
    sub[mm, :3] = cc[mm]; sub[mm, 3] = 255
    L.sync()


def pine(L, x, base, h, cols, rng, rim=None):
    """Pixel pine: stacked tiers, the moon (left) side one step lighter."""
    dark, mid, light = cols
    w = max(5, int(h * 0.42))
    tiers = max(3, h // 7)
    L.d.rectangle((x - 1, base - h * 0.25, x, base), fill=rgb(dark))
    for k in range(tiers):
        t = k / tiers
        ty = base - h * (0.18 + t * 0.78)
        tw = w * (1 - t * 0.78) / 2
        tb = ty + h * 0.26
        L.d.polygon([(x - tw, tb), (x + tw, tb), (x, ty)], fill=rgb(mid))
        L.d.polygon([(x - tw, tb), (x - tw * 0.2, tb), (x, ty)], fill=rgb(light))
        L.d.polygon([(x + tw * 0.35, tb), (x + tw, tb), (x, ty)], fill=rgb(dark))
        for j in range(int(tw)):
            if rng.random() < 0.35: L.d.point((x - tw + j * 2, tb), fill=rgb(dark))
        if rim:
            L.d.line((x - tw, tb - 1, x - 1, ty + 1), fill=rgb(rim))


def bare_tree(L, x, base, h, col, rng, rim=None):
    L.d.polygon([(x - 3, base), (x + 3, base), (x + 1, base - h), (x - 1, base - h)], fill=rgb(col))
    if rim: L.d.line((x - 3, base, x - 1, base - h), fill=rgb(rim))

    def branch(px, py, ang, length, width):
        if length < 3: return
        ex, ey = px + math.cos(ang) * length, py + math.sin(ang) * length
        L.d.line((px, py, ex, ey), fill=rgb(col), width=max(1, int(width)))
        if rim and width >= 1.5: L.d.line((px - 1, py, ex - 1, ey), fill=rgb(rim))
        for da in (-0.5, 0.45):
            if rng.random() < 0.85: branch(ex, ey, ang + da + rng.uniform(-0.2, 0.2), length * 0.68, width * 0.7)
    for k in range(4):
        branch(x, base - h * (0.55 + k * 0.12), -math.pi / 2 + rng.uniform(-1.1, 1.1), h * 0.35, 2.2)


def grass_strokes(L, n, y0, y1, cols, rng, x0=0, x1=None, tall=(1, 3)):
    x1 = x1 or L.w
    for _ in range(n):
        x = rng.randrange(x0, x1); y = rng.randrange(y0, y1)
        h = rng.randint(*tall) + (y - HORIZON) // 22
        c = rng.choice(cols)
        L.d.line((x, y, x + rng.choice((-1, 0, 0, 1)), y - h), fill=rgb(c))


def stars(L, rng, n, y1, cols=('#d8deef', '#8f9ab8', '#5d6585')):
    for _ in range(n):
        x, y = rng.randrange(L.w), rng.randrange(y1)
        c = rng.choice(cols); L.px(x, y, c)
    for _ in range(max(2, n // 25)):
        x, y = rng.randrange(L.w), rng.randrange(int(y1 * 0.7))
        L.px(x, y, '#ffffff')
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)): L.px(x + dx, y + dy, '#7e88aa')


def moon(L, mx, my, r=9, halo='#2a3352'):
    mx = L.X(mx)
    L.pull(); ys, xs = np.mgrid[0:H, 0:L.w]
    d = np.sqrt((xs - mx) ** 2 + (ys - my) ** 2)
    for rad, col, k in ((r * 4.2, halo, 0.55), (r * 2.6, '#3c4a72', 0.75), (r * 1.6, '#5a6b98', 0.9)):
        t = np.clip(1 - (d - r) / (rad - r), 0, 1) * k
        m = (d < rad) & (d >= r) & (t > B4[ys % 4, xs % 4])
        L.a[m, :3] = hx(col)
    L.sync()
    L.d.ellipse((mx - r, my - r, mx + r, my + r), fill=rgb('#e9e6d2'))
    L.d.chord((mx - r, my - r, mx + r, my + r), 300, 120, fill=rgb('#cfcab0'))
    for (cx, cy, cr) in ((-3, -2, 2), (3, 3, 2), (2, -4, 1), (-2, 4, 1)):
        L.d.ellipse((mx + cx - cr, my + cy - cr, mx + cx + cr, my + cy + cr), fill=rgb('#bdb79c'))
    L.d.arc((mx - r, my - r, mx + r, my + r), 150, 260, fill=rgb('#fbf8ea'))


def clouds(L, seed, y0, y1, body, lit, dark, cover=0.55):
    L.pull()
    n = noise(seed, 26, L.w, H, 3)
    ys, xs = np.mgrid[0:H, 0:L.w]
    band = np.clip(1 - np.abs((ys - (y0 + y1) / 2) / ((y1 - y0) / 2)), 0, 1)
    stretch = noise(seed + 1, 60, L.w, H, 1)
    v = n * (0.6 + 0.6 * stretch) * band
    m = v > cover * 0.6
    above = np.roll(m, 2, axis=0); above[:2] = False
    below = np.roll(m, -2, axis=0); below[-2:] = False
    col = np.where((m & ~above)[..., None], hx(lit), np.where((m & ~below)[..., None], hx(dark), hx(body)))
    dith = m & ~(v > cover * 0.6 + 0.04) & (B4[ys % 4, xs % 4] > 0.5)
    m = m & ~dith
    L.a[m, :3] = col[m]
    L.sync()


def sky(seed, cols, moon_at, cloud=None, nstars=70):
    L = Layer('sky', opaque=True)
    ys, xs = np.mgrid[0:H, 0:L.w]
    L.a[..., :3] = ramp(np.clip(ys / (HORIZON + 6), 0, 1) ** 1.15, cols).astype(np.uint8)
    L.sync()
    rng = random.Random(seed)
    stars(L, rng, nstars, HORIZON - 20)
    if moon_at: moon(L, *moon_at)
    if cloud: clouds(L, seed, *cloud)
    return L


def ground(seed, cols, lit=None, top=HORIZON, fog=None):
    """Ground plane from `top` down (transparent above). Large clean tonal patches
    (posterized noise, no speckle), darker far away, a moonlit pool where the
    fighters stand, and a dithered fade into `fog` along the far edge."""
    L = Layer('ground')
    ys, xs = np.mgrid[0:H, 0:L.w]
    t = np.clip((ys - top) / (H - top), 0, 1)
    n = noise(seed, 18, L.w, H, 2)
    v = t * 0.7 + (n - 0.5) * 0.55 + 0.12
    if lit:
        d = ((xs - L.X(160)) / 140) ** 2 + ((ys - 133) / 22) ** 2
        v = v + np.clip(1 - d, 0, 1) * 0.35
    k = len(cols)
    idx = np.clip(np.floor(v * k), 0, k - 1).astype(int)
    pal = np.array([hx(c) for c in cols])
    col = pal[idx]
    if fog:
        f = np.clip(1 - (ys - top) / 10, 0, 1)
        fm = f > B4[ys % 4, xs % 4]
        col = np.where(fm[..., None], hx(fog), col)
    m = ys >= top
    L.a[m, :3] = col[m]; L.a[m, 3] = 255
    L.sync()
    return L


def tuft(L, x, y, cols, size=3, rng=random):
    """A clump of blades: tallest in the middle, the left (moonlit) blade lightest."""
    light, mid, dark = cols
    n = rng.randint(3, 5)
    for k in range(n):
        off = k - (n - 1) / 2
        h = max(1, int(size - abs(off) * 0.8 + rng.choice((0, 0, 1))))
        lean = 0 if abs(off) < 0.6 else (1 if off > 0 else -1)
        c = light if k == 0 else dark if k == n - 1 else mid
        L.d.line((x + off, y, x + off + lean, y - h), fill=rgb(c))


def tufts(L, n, y0, y1, cols, rng, avoid=None, size=(2, 4)):
    for _ in range(n):
        x = rng.randrange(0, L.w); y = rng.randrange(y0, y1)
        if avoid and avoid(x - L.pad, y): continue
        sz = rng.randint(*size) + (y - HORIZON) // 30
        tuft(L, x, y, cols, sz, rng)


def stone(L, x, y, r, cols):
    light, mid, dark = cols
    L.d.ellipse((x - r, y - r * 0.7, x + r, y + r * 0.4), fill=rgb(mid))
    L.d.chord((x - r, y - r * 0.7, x + r, y + r * 0.4), 200, 330, fill=rgb(light))
    L.d.line((x - r + 1, y + r * 0.4, x + r - 1, y + r * 0.4), fill=rgb(dark))


def in_stage(x, y):
    return ((x - 160) / 135) ** 2 + ((y - 133) / 16) ** 2 < 1


def save_stage(out, name, layers):
    os.makedirs(os.path.join(out, name), exist_ok=True)
    for L in layers: L.save(os.path.join(out, name, f'{L.name}.png'))


def compose(layers, cam=0):
    im = Image.new('RGBA', (W, H), (0, 0, 0, 255))
    for L in layers:
        x = -L.pad - int(round(cam * PARALLAX[L.name]))
        im.alpha_composite(L.im, (x, 0)) if x >= 0 else im.alpha_composite(L.im.crop((-x, 0, -x + W, H)))
    return im


# ---------------------------------------------------------------------------- stages
def forest():
    rng = random.Random(1)
    S = sky(1, ['#05060d', '#0b1020', '#142036', '#1f3148'], (70, 30), cloud=(40, 70, '#1b2840', '#3c5272', '#10172a', 0.62), nstars=50)
    F = Layer('far')
    for x in range(-4, F.w + 4, 5):
        pine(F, x + rng.randint(-1, 1), HORIZON + 2, rng.randint(22, 34), ('#0c1622', '#132132', '#1b2d40'), rng)
    M = Layer('mid')
    for x in range(-6, M.w + 6, 11):
        pine(M, x + rng.randint(-3, 3), HORIZON + 6, rng.randint(40, 58), ('#08100c', '#0f1d16', '#1a2e22'), rng, rim='#2c4636')
    for x in (30, 130, 250, 300):
        shade_blob(M, M.X(x), HORIZON - 10, 16, 12, ['#08100c', '#10201a', '#1c3426', '#2d4a34'], rng)
    G = ground(1, ['#0d1712', '#132219', '#1a2e20', '#223a28', '#2c4a32'], lit=True, fog='#1a2a30')
    tufts(G, 420, HORIZON + 4, H, ('#4a6e46', '#2e4a30', '#1c3022'), rng, avoid=in_stage)
    tufts(G, 60, HORIZON + 4, H, ('#4a6e46', '#2e4a30', '#1c3022'), rng, size=(1, 2))
    for (x, y, r) in ((40, 152, 4), (150, 166, 5), (270, 150, 3), (120, 116, 2), (215, 115, 2), (300, 168, 6)):
        stone(G, G.X(x), y, r, ('#5a6066', '#3a4046', '#1c2024'))
    for (x, y) in ((70, 160), (230, 168), (300, 128)):
        X = G.X(x); G.d.line((X, y, X, y - 3), fill=rgb('#b8ae96')); G.d.rectangle((X - 2, y - 5, X + 2, y - 4), fill=rgb('#8a2e2a')); G.px(X - 1, y - 5, '#d0a090')
    # fallen log
    X = G.X(12); G.d.polygon([(X, 146), (X + 40, 141), (X + 41, 146), (X + 1, 151)], fill=rgb('#1e1812')); G.d.line((X, 146, X + 40, 141), fill=rgb('#3c3022'))
    Fr = Layer('front')
    for (x, w, top) in ((-8, 22, -10), (318, 26, -10)):
        X = Fr.X(x)
        Fr.d.polygon([(X, H), (X + w, H), (X + w - 4, top), (X + 4, top)], fill=rgb('#06090a'))
        Fr.d.line((X + 4, top, X, H), fill=rgb('#1a2622'))
    for (x, y, r) in ((6, 6, 30), (326, 2, 34), (40, -10, 24), (290, -12, 26)):
        shade_blob(Fr, Fr.X(x), y, r, r * 0.7, ['#040706', '#08100c', '#0f1c16'], rng)
    grass_strokes(Fr, 260, H - 6, H, ['#060a08', '#0c1410'], rng, tall=(3, 8))
    return [S, F, M, G, Fr]


def lakeshore():
    rng = random.Random(2)
    S = sky(2, ['#05070f', '#0c1226', '#17223e', '#28385c'], (160, 34), cloud=(18, 46, '#1e2a48', '#4a5e88', '#121a30', 0.6), nstars=80)
    F = Layer('far')
    for x in range(-10, F.w + 10, 14):
        shade_blob(F, x, HORIZON - 6, rng.randint(9, 14), rng.randint(5, 8), ['#0b1222', '#111b30', '#18243c'], rng)
    F.d.rectangle((0, HORIZON - 3, F.w, HORIZON + 1), fill=rgb('#0b1222'))
    M = Layer('mid')
    # the lake: from the horizon to y=124, with the moon's road
    ys, xs = np.mgrid[0:H, 0:M.w]
    water = (ys >= HORIZON - 1) & (ys < 124)
    t = (ys - HORIZON) / 20
    wc = ramp(np.clip(t, 0, 1), ['#0c1428', '#122040', '#182a4e'])
    ripple = ((np.sin(xs * 0.45 + ys * 2.1) + np.sin(xs * 0.11 - ys * 1.3)) > 1.55) & water
    wc = np.where(ripple[..., None], hx('#3a5486'), wc)
    road = water & (np.abs(xs - M.X(160)) < 3 + (ys - HORIZON) * 0.9) & (((ys * 3 + xs // 3) % 4) == 0)
    wc = np.where(road[..., None], hx('#b9c4dc'), wc)
    M.a[water, :3] = wc[water]; M.a[water, 3] = 255
    M.sync()
    for x in (8, 300):
        for k in range(9):
            X = M.X(x) + rng.randint(-12, 12); y = 122 + rng.randint(-2, 2); h = rng.randint(8, 18)
            M.d.line((X, y, X + rng.choice((-1, 1)), y - h), fill=rgb('#1c2618'))
            M.d.rectangle((X, y - h, X + 1, y - h + 3), fill=rgb('#3a2a1c'))
    G = ground(2, ['#14130f', '#1b1914', '#23201a', '#2c2820', '#363027'], lit=True, top=124)
    G.d.line((0, 124, G.w, 124), fill=rgb('#4a4434'))
    for x in range(0, G.w, 3):
        if rng.random() < 0.5: G.d.line((x, 125, x + rng.randint(1, 4), 125), fill=rgb('#556a8a'))
    tufts(G, 260, 127, H, ('#5a5a3a', '#3a3a26', '#24241a'), rng, avoid=in_stage)
    for (x, y, r) in ((110, 168, 4), (250, 134, 2), (20, 130, 3)):
        stone(G, G.X(x), y, r, ('#5a5a58', '#3a3a3a', '#1c1c1e'))
    for (x, y, w) in ((60, 156, 18), (200, 165, 22), (290, 148, 14)):
        X = G.X(x); G.d.ellipse((X - w, y - 3, X + w, y + 3), fill=rgb('#141c30')); G.d.line((X - w // 2, y, X + w // 3, y), fill=rgb('#3a5486'))
    X = G.X(30); G.d.polygon([(X - 18, 140), (X + 22, 137), (X + 16, 146), (X - 12, 148)], fill=rgb('#1a140e')); G.d.line((X - 18, 140, X + 22, 137), fill=rgb('#4a3a28'))
    Fr = Layer('front')
    for _ in range(140):
        X = rng.choice((rng.randrange(0, 40), rng.randrange(Fr.w - 40, Fr.w))); y = H - rng.randint(0, 4); h = rng.randint(12, 34)
        Fr.d.line((X, y, X + rng.choice((-2, -1, 1, 2)), y - h), fill=rgb(rng.choice(['#070a08', '#0c120e'])))
        if rng.random() < 0.25: Fr.d.rectangle((X, y - h, X + 1, y - h + 4), fill=rgb('#140e0a'))
    return [S, F, M, G, Fr]


def graveyard():
    rng = random.Random(3)
    S = sky(3, ['#07060c', '#120e1c', '#1f1830', '#2e2440'], (54, 32), cloud=(26, 60, '#251d36', '#54476e', '#150f22', 0.58), nstars=60)
    F = Layer('far')
    # chapel on a rise
    X = F.X(228)
    F.d.polygon([(F.X(150), HORIZON + 2), (F.X(200), HORIZON - 8), (F.X(280), HORIZON - 6), (F.X(330), HORIZON + 2)], fill=rgb('#120f1a'))
    F.d.rectangle((X - 16, HORIZON - 30, X + 16, HORIZON - 6), fill=rgb('#141020'))
    F.d.polygon([(X - 19, HORIZON - 30), (X + 19, HORIZON - 30), (X, HORIZON - 44)], fill=rgb('#100c18'))
    F.d.rectangle((X + 8, HORIZON - 56, X + 14, HORIZON - 30), fill=rgb('#141020')); F.d.polygon([(X + 6, HORIZON - 56), (X + 16, HORIZON - 56), (X + 11, HORIZON - 64)], fill=rgb('#100c18'))
    F.d.line((X + 11, HORIZON - 68, X + 11, HORIZON - 63), fill=rgb('#2a2236')); F.d.line((X + 9, HORIZON - 66, X + 13, HORIZON - 66), fill=rgb('#2a2236'))
    for wx in (X - 10, X - 2, X + 6): F.d.rectangle((wx, HORIZON - 22, wx + 2, HORIZON - 16), fill=rgb('#b0402c')); F.px(wx, HORIZON - 22, '#e07a4a')
    for x in range(-8, F.w, 9):
        shade_blob(F, x, HORIZON - 3, 7, 5, ['#0d0b14', '#141020', '#1c1730'], rng)
    M = Layer('mid')
    # wall and railings
    M.d.rectangle((0, HORIZON - 2, M.w, HORIZON + 4), fill=rgb('#1e1c24')); M.d.line((0, HORIZON - 2, M.w, HORIZON - 2), fill=rgb('#3a3644'))
    for x in range(0, M.w, 4):
        M.d.line((x, HORIZON - 12, x, HORIZON - 2), fill=rgb('#100e14')); M.px(x, HORIZON - 13, '#3c3848')
    M.d.line((0, HORIZON - 9, M.w, HORIZON - 9), fill=rgb('#100e14'))
    bare_tree(M, M.X(288), HORIZON + 4, 62, '#0c0a0e', rng, rim='#2c2838')
    G = ground(3, ['#11120f', '#181b14', '#20251b', '#293023', '#323a2b'], lit=True, fog='#2a2438')
    graves = []
    for _ in range(26):
        x = rng.randrange(-10, 330); y = rng.randrange(HORIZON + 6, H)
        if 20 < x < 300 and 118 < y < 146: continue
        graves.append((y, x))
    for y, x in sorted(graves):
        X = G.X(x); sc = 0.6 + (y - HORIZON) / 70; w = max(2, int(4 * sc)); h = int(7 * sc)
        G.d.ellipse((X - w - 2, y - 1, X + w + 2, y + 1), fill=rgb('#0c0d0a'))
        if rng.random() < 0.65:
            G.d.rectangle((X - w, y - h, X + w, y), fill=rgb('#4a4a52')); G.d.chord((X - w, y - h - w, X + w, y - h + w), 180, 360, fill=rgb('#4a4a52'))
            G.d.rectangle((X + 1, y - h, X + w, y), fill=rgb('#34343c')); G.d.line((X - w, y - h, X - w, y), fill=rgb('#6c6c76'))
            G.d.line((X - w + 1, y - h - w + 1, X - 1, y - h - w + 1), fill=rgb('#6c6c76'))
        else:
            G.d.rectangle((X, y - h - 3, X + 1, y), fill=rgb('#56565e')); G.d.rectangle((X - 2, y - h, X + 3, y - h + 1), fill=rgb('#56565e')); G.px(X, y - h - 3, '#7a7a84')
    X = G.X(160); G.d.polygon([(X - 20, 160), (X + 18, 157), (X + 22, 166), (X - 16, 169)], fill=rgb('#070605')); G.d.polygon([(X - 26, 158), (X - 20, 160), (X - 16, 169), (X - 30, 166)], fill=rgb('#2a2418'))
    tufts(G, 260, HORIZON + 4, H, ('#56604a', '#363e2e', '#22281e'), rng, avoid=in_stage)
    Fr = Layer('front')
    for x in range(-2, Fr.w, 7):
        if 50 < x < Fr.w - 50: continue
        Fr.d.line((x, H - 30, x, H), fill=rgb('#08070a')); Fr.d.polygon([(x - 1, H - 30), (x + 1, H - 30), (x, H - 34)], fill=rgb('#08070a'))
        Fr.px(x - 1, H - 31, '#262230')
    for xs_ in ((0, 52), (Fr.w - 52, Fr.w)):
        Fr.d.line((xs_[0], H - 24, xs_[1], H - 24), fill=rgb('#08070a')); Fr.d.line((xs_[0], H - 8, xs_[1], H - 8), fill=rgb('#08070a'))
    return [S, F, M, G, Fr]


def outskirts():
    rng = random.Random(4)
    S = sky(4, ['#06070f', '#0d1222', '#18203a', '#283456'], (250, 28), cloud=(34, 62, '#1c2540', '#45577e', '#111828', 0.6), nstars=75)
    F = Layer('far')
    pts = [(x, HORIZON - 14 - 8 * math.sin(x * 0.02 + 1)) for x in range(0, F.w + 4, 4)]
    F.d.polygon(pts + [(F.w, HORIZON + 2), (0, HORIZON + 2)], fill=rgb('#0f1424'))
    F.d.line(pts, fill=rgb('#1f2a44'))
    # Ashford's roofs, lit windows
    for (x, w, h) in ((26, 20, 12), (48, 14, 9), (64, 24, 15), (90, 14, 8), (106, 18, 11)):
        X = F.X(x); y = HORIZON + 1
        F.d.rectangle((X, y - h, X + w, y), fill=rgb('#0c0d16')); F.d.polygon([(X - 2, y - h), (X + w + 2, y - h), (X + w // 2, y - h - 7)], fill=rgb('#0a0a12'))
        F.d.line((X - 2, y - h, X + w // 2, y - h - 7), fill=rgb('#22263a'))
        if rng.random() < 0.85: F.d.rectangle((X + w // 3, y - h // 2 - 2, X + w // 3 + 1, y - h // 2), fill=rgb('#e8a850'))
    X = F.X(76); F.d.rectangle((X, HORIZON - 34, X + 5, HORIZON - 14), fill=rgb('#0c0d16')); F.d.rectangle((X + 1, HORIZON - 30, X + 3, HORIZON - 27), fill=rgb('#d8b060'))
    M = Layer('mid')
    pts = [(x, HORIZON - 3 - 4 * math.sin(x * 0.035 + 2.2)) for x in range(0, M.w + 4, 4)]
    M.d.polygon(pts + [(M.w, HORIZON + 3), (0, HORIZON + 3)], fill=rgb('#0e1810'))
    M.d.line(pts, fill=rgb('#22362a'))
    for x in (M.X(196), M.X(214)):
        M.d.line((x, HORIZON + 2, x, HORIZON - 9), fill=rgb('#1c1610'))
    M.d.line((M.X(196), HORIZON - 7, M.X(214), HORIZON - 6), fill=rgb('#1c1610'))
    for (x, r) in ((150, 14), (300, 18)):
        M.d.rectangle((M.X(x) - 1, HORIZON - r, M.X(x) + 1, HORIZON + 2), fill=rgb('#0c0a08'))
        shade_blob(M, M.X(x), HORIZON - r - 6, r, r * 0.8, ['#08100a', '#102014', '#1a3020', '#28462e'], rng)
    G = ground(4, ['#10170e', '#162114', '#1d2c19', '#26391f', '#304826'], lit=True, fog='#1c2638')
    # the road out of town, toward the viewer
    G.pull(); ys, xs = np.mgrid[0:H, 0:G.w]
    cx = G.X(150) + (ys - HORIZON) * 0.35; half = 3 + (ys - HORIZON) * 0.55
    road = (ys >= HORIZON) & (np.abs(xs - cx) < half)
    rc = ramp(np.clip((ys - HORIZON) / 76 + (noise(9, 6, G.w, H) - 0.5) * 0.4, 0, 1), ['#1c1a12', '#262218', '#302a1e'])
    G.a[road, :3] = rc[road]
    rut = road & ((np.abs(xs - (cx - half * 0.45)) < 0.6) | (np.abs(xs - (cx + half * 0.45)) < 0.6))
    G.a[rut, :3] = hx('#16140e')
    G.sync()
    tufts(G, 380, HORIZON + 4, H, ('#56743e', '#344a28', '#20301a'), rng, avoid=lambda x, y: in_stage(x, y) or abs(x - (150 + (y - HORIZON) * 0.35)) < 4 + (y - HORIZON) * 0.55)
    X = G.X(40); G.d.rectangle((X - 3, 140, X + 3, 151), fill=rgb('#5a5a52')); G.d.chord((X - 3, 137, X + 3, 143), 180, 360, fill=rgb('#5a5a52')); G.d.line((X - 3, 140, X - 3, 151), fill=rgb('#7a7a70'))
    Fr = Layer('front')
    for (x, w) in ((-6, 14), (326, 18)):
        X = Fr.X(x); Fr.d.polygon([(X, H), (X + w, H), (X + w - 3, -4), (X + 3, -4)], fill=rgb('#06080a'))
    for (x, y, r) in ((4, 4, 26), (330, 8, 30)):
        shade_blob(Fr, Fr.X(x), y, r, r * 0.7, ['#040706', '#08100c', '#0f1c16'], rng)
    grass_strokes(Fr, 300, H - 5, H, ['#060a06', '#0a120c'], rng, tall=(2, 7))
    return [S, F, M, G, Fr]


# The graveyard fight uses the hand-made arena in assets/battle/arena/ instead.
STAGES = dict(forest=forest, lakeshore=lakeshore, outskirts=outskirts)

if __name__ == '__main__':
    out = sys.argv[1]
    sheet = Image.new('RGBA', (W * 2, H * 2))
    for i, (name, fn) in enumerate(STAGES.items()):
        layers = fn()
        save_stage(out, name, layers)
        sheet.alpha_composite(compose(layers), ((i % 2) * W, (i // 2) * H))
    if '--preview' in sys.argv:
        p = sys.argv[sys.argv.index('--preview') + 1]
        sheet.resize((W * 4, H * 4), Image.NEAREST).save(p)
    print('ok')
