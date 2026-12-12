"""Procedural pixel textures. Every texture is f(x,y,z,face,sx,sy) -> albedo (N,3) [or (albedo, emit)].
face: 0 = +x wall face, 1 = +y wall face, 2 = top."""
import numpy as np
from vox import hx

U32 = np.uint32


def h(*a):
    v = np.full(np.broadcast(*a).shape, 2166136261, np.uint64)
    for i, k in enumerate(a):
        v = (v ^ (np.asarray(k).astype(np.int64).astype(np.uint64) + np.uint64(0x9E3779B9 * (i + 1)))) * np.uint64(16777619)
        v &= np.uint64(0xFFFFFFFF)
    v = v ^ (v >> np.uint64(15)); v = (v * np.uint64(2246822519)) & np.uint64(0xFFFFFFFF); v = v ^ (v >> np.uint64(13))
    return (v & np.uint64(0xFFFFFF)).astype(np.float32) / 16777216.


def _sm(t): return t * t * (3 - 2 * t)


def vn2(u, v, s=1., seed=0):
    u = u / s; v = v / s
    iu, iv = np.floor(u), np.floor(v); fu, fv = _sm(u - iu), _sm(v - iv)
    a, b, c, d = h(iu, iv, seed), h(iu + 1, iv, seed), h(iu, iv + 1, seed), h(iu + 1, iv + 1, seed)
    return (a * (1 - fu) + b * fu) * (1 - fv) + (c * (1 - fu) + d * fu) * fv


def vn3(x, y, z, s=1., seed=0):
    x, y, z = x / s, y / s, z / s
    ix, iy, iz = np.floor(x), np.floor(y), np.floor(z)
    fx, fy, fz = _sm(x - ix), _sm(y - iy), _sm(z - iz)
    r = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (fx if dx else 1 - fx) * (fy if dy else 1 - fy) * (fz if dz else 1 - fz)
                r = r + w * h(ix + dx, iy + dy, iz + dz, seed)
    return r


def fbm2(u, v, s, seed=0, oct=3):
    r, a, t = 0, 1, 0
    for o in range(oct):
        r = r + vn2(u, v, s / 2 ** o, seed + o) * a; t += a; a *= .5
    return r / t


def uvp(x, y, z, f):
    u = np.where(f == 0, y, x)
    v = np.where(f == 2, y, z)
    return u, v


def col(c): return hx(c) if isinstance(c, str) else np.array(c, np.float32)


def mix(a, b, t):
    t = np.asarray(t, np.float32)[..., None] if np.ndim(t) else t
    return a * (1 - t) + b * t


def px(x): return np.floor(x)


# ---------------------------------------------------------------- masonry
def brick(c='#6E6A66', mortar='#3A3634', bw=12, bh=5, var=.16, cap=None, dirt=0.):
    C, Mo = col(c), col(mortar)
    def f(x, y, z, fc, sx, sy):
        u, v = uvp(x, y, z, fc)
        row = px(v / bh); off = (row % 2) * bw / 2
        cl = px((u + off) / bw); fu = (u + off) % bw; fv = v % bh
        r = h(cl, row, fc)
        base = C[None] * (1 - var + 2 * var * r[:, None])
        base = base * (1 + .06 * (h(cl, row, 7)[:, None] - .5) * np.array([1, .3, -1]))
        n = h(px(u), px(v), fc)
        base *= (.92 + .12 * (n > .85) - .1 * (n < .08))[:, None]
        base *= np.where(fv[:, None] > bh - 1.1, 1.1, 1.)
        base *= np.where(fv[:, None] < 1.9, .9, 1.)
        mo = (fu < 1) | (fv < 1)
        out = np.where(mo[:, None], Mo[None] * (.9 + .2 * n[:, None]), base)
        if dirt: out *= (1 - dirt * np.clip(1 - z / 40, 0, 1))[:, None]
        if cap is not None:
            out = np.where((fc == 2)[:, None], col(cap)[None] * (.85 + .25 * vn2(x, y, 3)[:, None]), out)
        return out
    return f


def ashlar(c='#77736C', mortar='#3C3936', bh=8, var=.14):
    C, Mo = col(c), col(mortar)
    def f(x, y, z, fc, sx, sy):
        u, v = uvp(x, y, z, fc)
        row = px(v / bh)
        w = 10 + 10 * h(row, 3)
        off = h(row, 5) * 20
        cl = px((u + off) / w); fu = (u + off) % w; fv = v % bh
        r = h(cl, row)
        base = C[None] * (1 - var + 2 * var * r[:, None]) * (.9 + .2 * fbm2(u, v, 4, 3)[:, None])
        base *= np.where(fv[:, None] > bh - 1.1, 1.12, 1.); base *= np.where(fu[:, None] < 2, .92, 1.)
        n = h(px(u), px(v), 11); base *= (1 - .15 * (n < .06))[:, None]
        mo = (fu < 1) | (fv < 1)
        out = np.where(mo[:, None], Mo[None], base)
        return np.where((fc == 2)[:, None], C[None] * (.95 + .2 * vn2(x, y, 4)[:, None]), out)
    return f


def plaster(c='#B8AC92', var=.08, stain='#6E6250', stain_k=.35, timber=None):
    C, S = col(c), col(stain)
    def f(x, y, z, fc, sx, sy):
        u, v = uvp(x, y, z, fc)
        n = fbm2(u, v, 6, 1); n2 = h(px(u), px(v), 2)
        base = C[None] * (1 - var + 2 * var * n[:, None]) * (.96 + .06 * n2[:, None])
        st = np.clip((1 - v / 50) * (fbm2(u, v, 10, 4) - .35) * 2, 0, 1) * stain_k
        return mix(base, S[None], st)
    return f


# ---------------------------------------------------------------- wood
def planks(c='#5A4030', pw=6, along='x', seg=56, var=.22, worn=0.):
    C = col(c)
    def f(x, y, z, fc, sx, sy):
        a = x if along == 'x' else y; b = y if along == 'x' else x
        a = np.where(fc == 2, a, np.where(fc == 0, y, x)); b = np.where(fc == 2, b, z)
        pl = px(b / pw); off = h(pl, 1) * seg
        sg = px((a + off) / seg)
        r = h(pl, sg)
        grain = vn2(a / 6, b * 1.6, 1, 4) * .6 + vn2(a / 2, b * 3, 1, 6) * .4
        base = C[None] * (1 - var + 2 * var * r[:, None]) * (.85 + .3 * grain[:, None])
        seam = (b % pw) < .9
        joint = ((a + off) % seg) < .9
        base = np.where((seam | joint)[:, None], base * .45, base)
        base = np.where(((b % pw) > pw - 1.1)[:, None], base * 1.08, base)
        nail = (((a + off) % seg) > 2) & (((a + off) % seg) < 3) & ((b % pw) > 2) & ((b % pw) < 3)
        base = np.where(nail[:, None], base * .5, base)
        if worn: base *= (1 + worn * (fbm2(x, y, 30, 9)[:, None] - .5))
        return base
    return f


def wood(c='#5A4030', var=.12, grain_axis=None):
    C = col(c)
    def f(x, y, z, fc, sx, sy):
        if grain_axis == 'z':
            a, b = z, np.where(fc == 0, y, x)
        else:
            a = np.where(fc == 1, x, np.where(fc == 0, y, x if grain_axis != 'y' else y)); b = np.where(fc == 2, y if grain_axis != 'y' else x, z)
        g = vn2(a / 5, b * 2, 1, 3) * .7 + h(px(a), px(b), 5) * .3
        base = C[None] * (1 - var + 2 * var * g[:, None])
        return base * np.where((fc == 2)[:, None], 1.12, 1.)
    return f


def panels(c='#3E2C20', pw=16, ph=20, z0=4):
    C = col(c)
    def f(x, y, z, fc, sx, sy):
        u, v = uvp(x, y, z, fc)
        fu = u % pw; fv = (v - z0) % (ph + 4)
        frame = (fu < 2.2) | (fu > pw - 1) | (fv < 2) | (fv > ph + 1) | (v < z0)
        g = vn2(u / 3, v * 1.5, 1, 7)
        base = C[None] * (.8 + .35 * g[:, None])
        base = np.where(frame[:, None], base * 1.15, base * .9)
        base = np.where(((fu > 2.2) & (fu < 3.2) & ~frame)[:, None], base * .6, base)
        base = np.where(((fv > 2) & (fv < 3) & ~frame)[:, None], base * .6, base)
        return np.where((fc == 2)[:, None], C[None] * 1.3, base)
    return f


# ---------------------------------------------------------------- floors / ground
def flagstone(c='#5E5A54', gap='#26231F', s=14, var=.16, worn=.15):
    C, Gp = col(c), col(gap)
    def f(x, y, z, fc, sx, sy):
        u = x + 2.5 * fbm2(x, y, 9, 1); v = y + 2.5 * fbm2(x, y, 9, 2)
        row = px(v / s); off = (row % 2) * s * .5 + h(row, 3) * 4
        cl = px((u + off) / (s + 4 * h(row, 4))); fu = (u + off) % (s + 4 * h(row, 4)); fv = v % s
        r = h(cl, row)
        base = C[None] * (1 - var + 2 * var * r[:, None]) * (.88 + .24 * fbm2(x, y, 3, 5)[:, None])
        base *= (1 + worn * (fbm2(x, y, 40, 8) - .4))[:, None]
        cr = h(px(x), px(y), 6) < .025
        g = (fu < 1.2) | (fv < 1.2)
        out = np.where(g[:, None], Gp[None], np.where(cr[:, None], base * .7, base))
        out = np.where(((fv > s - 1.5) & ~g)[:, None], out * 1.08, out)
        return np.where((fc != 2)[:, None], C[None] * .7, out)
    return f


def cobble(c='#5C5A58', gap='#1E1E1C', sw=6, sh=4, var=.22, moss=None):
    C, Gp = col(c), col(gap)
    def f(x, y, z, fc, sx, sy):
        u = x + 1.2 * vn2(x, y, 5, 1); v = y + 1.2 * vn2(x, y, 5, 2)
        row = px(v / sh); off = h(row, 2) * sw
        cl = px((u + off) / sw); fu = (u + off) % sw / sw; fv = v % sh / sh
        r = h(cl, row)
        d = np.sqrt((fu - .5) ** 2 * 1.3 + (fv - .5) ** 2)
        base = C[None] * (1 - var + 2 * var * r[:, None]) * (1.15 - .7 * d[:, None])
        base *= np.where((fv < .4)[:, None], 1.08, 1.)       # light from above-ish on the upper edge
        g = d > .52
        gap = Gp[None] if moss is None else mix(Gp[None], col(moss)[None], (h(cl, row, 9) > .6).astype(np.float32))
        out = np.where(g[:, None], gap, base)
        return np.where((fc != 2)[:, None], C[None] * .65, out)
    return f


def grass(c='#2E4426', var=.25, dry='#4A4A2A', flowers=0.):
    C, D = col(c), col(dry)
    def f(x, y, z, fc, sx, sy):
        n = fbm2(x, y, 24, 1)
        base = mix(C[None] * np.ones((len(x), 1)), D[None], np.clip((n - .55) * 2.5, 0, 1))
        r = h(px(sx), px(sy), 3)
        base *= (1 - var / 2 + var * fbm2(x, y, 5, 2))[:, None]
        base = np.where((r > .9)[:, None], base * 1.35, np.where((r < .12)[:, None], base * .7, base))
        if flowers:
            fl = h(px(x / 2), px(y / 2), 8) < flowers
            base = np.where(fl[:, None], np.array([.75, .72, .55], np.float32)[None], base)
        return np.where((fc != 2)[:, None], col('#3A2E20')[None] * (.8 + .3 * r[:, None]), base)
    return f


def dirt(c='#5A4A36', var=.18, pebbles=.03, ruts=None):
    C = col(c)
    def f(x, y, z, fc, sx, sy):
        n = fbm2(x, y, 10, 4)
        base = C[None] * (1 - var + 2 * var * n[:, None])
        r = h(px(x), px(y), 9)
        base = np.where((r < pebbles)[:, None], base * 1.45, np.where((r > .97)[:, None], base * .7, base))
        return np.where((fc != 2)[:, None], C[None] * .7, base)
    return f


def water(c='#1A2A3A'):
    C = col(c)
    def f(x, y, z, fc, sx, sy):
        rip = np.sin((x * .9 + y * .35) + 3 * vn2(x, y, 14, 3) * 6.28)
        base = C[None] * (.85 + .25 * fbm2(x, y, 16, 2)[:, None])
        base = np.where((rip > .93)[:, None], base * 1.8 + .04, base)
        return base
    return f


def roof(c='#3A3E4A', axis='x', tw=4, rh=3, var=.18, moss='#3E4A30', moss_k=.06):
    C, Ms = col(c), col(moss)
    def f(x, y, z, fc, sx, sy):
        a = x if axis == 'x' else y
        row = px(z / rh); fz = z % rh
        tl = px((a + (row % 2) * tw / 2) / tw)
        r = h(tl, row)
        base = C[None] * (1 - var + 2 * var * r[:, None])
        base *= np.where((fz < 1)[:, None], .55, np.where((fz > rh - 1.2)[:, None], 1.12, 1.))
        base *= np.where((((a + (row % 2) * tw / 2) % tw) < .8)[:, None], .7, 1.)
        mo = (fbm2(x + z * .5, y + z * .5, 7, 5) > 1 - moss_k * 2.2) & (h(px(x / 2), px(y / 2), px(z / 2)) > .3)
        return np.where(mo[:, None], mix(base, Ms[None] * 1.0, .6), base)
    return f


def thatch(c='#7A6638'):
    C = col(c)
    def f(x, y, z, fc, sx, sy):
        a = np.where(fc == 0, y, x)
        g = vn2(a * 1.5, z / 6, 1, 2) * .6 + h(px(a), px(z / 2), 3) * .4
        row = (z % 6) < 1
        base = C[None] * (.7 + .5 * g[:, None])
        return np.where(row[:, None], base * .65, base)
    return f


def timber(c='#2A1E16'):
    return wood(c, .2)


# ---------------------------------------------------------------- nature
def leaves(c='#24391F', light='#3E5A2E', dark='#121E10'):
    C, Lc, D = col(c), col(light), col(dark)
    def f(x, y, z, fc, sx, sy):
        n = vn3(x, y, z, 3, 1) * .6 + vn3(x, y, z, 1.4, 2) * .4
        base = np.where((n > .6)[:, None], Lc[None], np.where((n < .38)[:, None], D[None], C[None]))
        r = h(px(sx), px(sy), 5)
        return base * (.9 + .2 * r[:, None])
    return f


def bark(c='#3A2C22'):
    C = col(c)
    def f(x, y, z, fc, sx, sy):
        u = np.where(fc == 0, y, x)
        g = vn2(u * 2, z / 6, 1, 3)
        return C[None] * (.7 + .5 * g[:, None])
    return f


# ---------------------------------------------------------------- textiles, misc
def fabric(c='#5A1E22', var=.1, weave=True):
    C = col(c)
    def f(x, y, z, fc, sx, sy):
        u, v = uvp(x, y, z, fc)
        w = ((px(u) + px(v)) % 2) * .06 if weave else np.zeros(len(x), np.float32)
        return C[None] * (1 - var + 2 * var * fbm2(u, v, 5, 3)[:, None] + w[:, None])
    return f


def rug(x0, y0, x1, y1, c='#5A1A22', border='#B08A3A', field='#2A1E3A'):
    C, Bd, Fd = col(c), col(border), col(field)
    def f(x, y, z, fc, sx, sy):
        u, v = x - x0, y - y0; W, H = x1 - x0, y1 - y0
        e = np.minimum(np.minimum(u, W - u), np.minimum(v, H - v))
        base = np.where((e < 2)[:, None], Fd[None], np.where((e < 3)[:, None], Bd[None], np.where((e < 7)[:, None], C[None] * .8, C[None])))
        cu, cv = np.abs(u - W / 2), np.abs(v - H / 2)
        dm = ((cu / (W / 2) + cv / (H / 2)) % .25) < .04
        base = np.where((dm & (e > 7))[:, None], Bd[None] * .8, base)
        md = (cu / 10 + cv / 6) < 1
        base = np.where((md & ((cu / 10 + cv / 6) > .7))[:, None], Bd[None], base)
        fr = (e < 1) & ((u < 1) | (u > W - 1)) & (h(px(v), 3) > .4)
        base = np.where(fr[:, None], col('#C8B890')[None], base)
        return base * (.9 + .15 * h(px(x), px(y), 2)[:, None])
    return f


def books(seed=0):
    pal = np.array([hx(c) for c in ('#5A1E1A', '#2A3A4A', '#3E4A2A', '#6A4A24', '#2A2028', '#7A6A4A', '#4A2A3A', '#1E2A24')], np.float32)
    def f(x, y, z, fc, sx, sy):
        u = np.where(fc == 0, y, x)
        b = px(u / 2); r = h(b, px(z / 10), seed)
        c = pal[(r * len(pal)).astype(int) % len(pal)]
        tall = (z % 10) < 6 + 3 * h(b, 5)
        c = np.where(tall[:, None], c, c * .25)
        band = ((z % 10) > 1.5) & ((z % 10) < 2.4)
        c = np.where(band[:, None], col('#B09050')[None] * .8, c)
        c = c * np.where((u % 2 < .7)[:, None], .7, 1.)
        return np.where((fc == 2)[:, None], col('#6A5A44')[None], c)
    return f


def solid(c, var=.05, emit=None):
    C = col(c)
    def f(x, y, z, fc, sx, sy):
        base = C[None] * (1 - var + 2 * var * h(px(x), px(y), px(z))[:, None])
        if emit is not None: return base, np.tile(col(emit)[None], (len(x), 1))
        return base
    return f


def metal(c='#4A4A50', var=.15):
    C = col(c)
    def f(x, y, z, fc, sx, sy):
        n = h(px(x), px(y), px(z))
        base = C[None] * (1 - var + 2 * var * n[:, None])
        return base * np.where((fc == 2)[:, None], 1.25, np.where((fc == 0)[:, None], 1.0, .85))
    return f


def window_night(frame='#2A2420', sky1='#0E1630', sky2='#1E2E58', lead=6, zt=None):
    F, S1, S2 = col(frame), col(sky1), col(sky2)
    def f(x, y, z, fc, sx, sy):
        u, v = uvp(x, y, z, fc)
        t = np.clip((v % 64) / 64, 0, 1)
        sky = mix(S1[None], S2[None], t)
        st = h(px(u), px(v), 4) > .965
        sky = np.where(st[:, None], col('#C8D4F0')[None], sky)
        ld = (((u + v) % lead) < .8) | (((u - v) % lead) < .8)
        c = np.where(ld[:, None], F[None] * .6, sky)
        return c, c * .55
    return f


def window_lit(c='#F0B060', frame='#2A1E16', k=1.0, mull=True):
    Cc, F = col(c), col(frame)
    def f(x, y, z, fc, sx, sy):
        u, v = uvp(x, y, z, fc)
        n = fbm2(u, v, 4, 3)
        glow = Cc[None] * (.75 + .45 * n[:, None]) * k
        bar = ((u % 7) < 1) | ((v % 9) < 1) if mull else np.zeros(len(x), bool)
        albedo = np.where(bar[:, None], F[None], glow * .3)
        emit = np.where(bar[:, None], 0, glow)
        return albedo, emit
    return f


def fire(z0, zh, k=1.4):
    def f(x, y, z, fc, sx, sy):
        t = np.clip((z - z0) / zh, 0, 1) + (vn3(x, y, z, 2, 9) - .5) * .5
        c = np.where((t < .3)[:, None], col('#FFE8A0')[None], np.where((t < .6)[:, None], col('#FFA040')[None], col('#C04018')[None]))
        return c * .2, c * k
    return f


def glow(c, k=1.2):
    C = col(c)
    def f(x, y, z, fc, sx, sy):
        return C[None] * .3 * np.ones((len(x), 1)), C[None] * k * (.9 + .2 * h(px(x), px(z))[:, None])
    return f


def embers(c='#2A1A14'):
    C = col(c)
    def f(x, y, z, fc, sx, sy):
        r = h(px(x), px(y), px(z))
        e = np.where((r > .7)[:, None], col('#FF7A2A')[None] * (r[:, None] - .6) * 3, 0)
        return C[None] * np.ones((len(x), 1)), e
    return f


def tudor(plc='#B4A88E', beam='#2A1E16', post=18, lines=(), brace=True, stain_k=.3):
    plaster_f = plaster(plc, .07, stain_k=stain_k)
    Bm = wood(beam, .2)
    def f(x, y, z, fc, sx, sy):
        u, v = uvp(x, y, z, fc)
        base = plaster_f(x, y, z, fc, sx, sy)
        bw = Bm(x, y, z, fc, sx, sy)
        fu = u % post
        m = (fu < 2.2)
        for L in lines: m |= np.abs(z - L) < 1.6
        if brace and len(lines) >= 2:
            for a, b in zip(lines[:-1], lines[1:]):
                inb = (z > a) & (z < b)
                bay = np.floor(u / post) % 2
                t = (z - a) / (b - a) * post
                d = np.where(bay == 0, np.abs(fu - t), np.abs(fu - (post - t)))
                m |= inb & (d < 1.3) & (np.floor(u / post) % 3 == 0)
        out = np.where(m[:, None], bw, base)
        return np.where((fc == 2)[:, None], bw, out)
    return f


def stripes(a='#7A2020', b='#C8BC9C', w=5, axis='x'):
    A, Bc = col(a), col(b)
    def f(x, y, z, fc, sx, sy):
        u = x if axis == 'x' else y
        s = (np.floor(u / w) % 2)[:, None]
        base = A[None] * (1 - s) + Bc[None] * s
        return base * (.9 + .15 * fbm2(x, y + z, 6, 2)[:, None])
    return f


def clockface():
    def f(x, y, z, fc, sx, sy):
        u, v = uvp(x, y, z, fc)
        c = col('#D8D0B0')[None] * np.ones((len(x), 1))
        return c * .5, c * .55
    return f
