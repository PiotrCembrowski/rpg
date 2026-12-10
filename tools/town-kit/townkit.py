"""Outdoor iso kit: a large night map drawn per pixel (ground) plus depth-sorted
props (buildings, trees, graves, fences, lamps), lit with the same 7-step
dithered light as the interior kit, exported as a scene folder.

Coordinates: grid (gx, gy) on the ground; screen = (ox + (gx-gy)*16, oy + (gx+gy)*8 - z).
"""
import json
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw

B4 = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16


def hx(c):
    return tuple(int(c[i:i + 2], 16) for i in (1, 3, 5))


def sh(c, f):
    r, g, b = hx(c) if isinstance(c, str) else c
    return (max(0, min(255, int(r * f))), max(0, min(255, int(g * f))), max(0, min(255, int(b * f))))


def hull(pts):
    pts = sorted(set((int(round(x)), int(round(y))) for x, y in pts))
    if len(pts) < 3:
        return [list(p) for p in pts]

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lo, up = [], []
    for p in pts:
        while len(lo) >= 2 and cross(lo[-2], lo[-1], p) <= 0:
            lo.pop()
        lo.append(p)
    for p in reversed(pts):
        while len(up) >= 2 and cross(up[-2], up[-1], p) <= 0:
            up.pop()
        up.append(p)
    return [list(p) for p in lo[:-1] + up[:-1]]


def smooth(points, steps=10):
    """Catmull-Rom through the points (ends repeated)."""
    pts = [points[0]] + list(points) + [points[-1]]
    out = []
    for i in range(1, len(pts) - 2):
        p0, p1, p2, p3 = pts[i - 1], pts[i], pts[i + 1], pts[i + 2]
        for k in range(steps):
            t = k / steps
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * ((2 * p1[j]) + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2
                                     + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3) for j in (0, 1)))
    out.append(tuple(points[-1]))
    return out


def polyline_dist(gx, gy, line):
    d = np.full(gx.shape, 1e9)
    for (ax, ay), (bx, by) in zip(line, line[1:]):
        vx, vy = bx - ax, by - ay
        L = vx * vx + vy * vy or 1e-9
        t = np.clip(((gx - ax) * vx + (gy - ay) * vy) / L, 0, 1)
        dx, dy = gx - (ax + t * vx), gy - (ay + t * vy)
        d = np.minimum(d, np.sqrt(dx * dx + dy * dy))
    return d


def value_noise(shape, cell, seed):
    rng = np.random.default_rng(seed)
    h, w = shape
    gh, gw = h // cell + 2, w // cell + 2
    g = rng.random((gh, gw))
    ys, xs = np.mgrid[0:h, 0:w]
    fy, fx = ys / cell, xs / cell
    y0, x0 = np.floor(fy).astype(int), np.floor(fx).astype(int)
    ty, tx = fy - y0, fx - x0
    ty, tx = ty * ty * (3 - 2 * ty), tx * tx * (3 - 2 * tx)
    a, b = g[y0, x0], g[y0, x0 + 1]
    c, d = g[y0 + 1, x0], g[y0 + 1, x0 + 1]
    return (a * (1 - tx) + b * tx) * (1 - ty) + (c * (1 - tx) + d * tx) * ty


class World:
    def __init__(s, W, H, nx, ny, ox, oy, seed=1):
        s.W, s.H, s.nx, s.ny, s.ox, s.oy = W, H, nx, ny, ox, oy
        s.rng = random.Random(seed)
        s.im = Image.new('RGB', (W, H), (8, 9, 12))
        s.d = ImageDraw.Draw(s.im)
        ys, xs = np.mgrid[0:H, 0:W]
        u = (xs - ox) / 16.0
        v = (ys - oy) / 8.0
        s.gx, s.gy = (u + v) / 2, (v - u) / 2
        s.xs, s.ys = xs, ys
        s.props, s.pinfo, s.lights, s.emissive = [], [], [], []
        s.blocks = []          # (kind, data) blocked areas for the walk mask
        s.hots, s.exits, s.zones = [], [], []
        s.cur = None

    def P(s, gx, gy, z=0):
        return (s.ox + (gx - gy) * 16, s.oy + (gx + gy) * 8 - z)

    def Pi(s, gx, gy, z=0):
        x, y = s.P(gx, gy, z)
        return [int(round(x)), int(round(y))]

    # ---- ground ----------------------------------------------------------
    def set_ground(s, arr):
        s.im = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8))
        s.d = ImageDraw.Draw(s.im)

    # ---- blocking --------------------------------------------------------
    def block_rect(s, x, y, w, d, pad=0.12):
        s.blocks.append(('rect', (x - pad, y - pad, w + 2 * pad, d + 2 * pad)))

    def block_mask(s, m):
        s.blocks.append(('mask', m))

    def block_disc(s, x, y, r):
        s.blocks.append(('disc', (x, y, r)))

    # ---- props -----------------------------------------------------------
    def prop(s, gx, gy, fn, name, fg=False, depth=None):
        s.props.append((depth if depth is not None else s.P(gx, gy)[1], fn, name, fg))

    def draw_props(s):
        for depth, fn, name, fg in sorted(s.props, key=lambda t: t[0]):
            before = np.array(s.im)
            e0 = len(s.emissive)
            s.cur = {'name': name, 'fg': fg, 'depth': depth}
            fn()
            after = np.array(s.im)
            s.cur['mask'] = np.any(before != after, axis=2)
            s.cur['em'] = (e0, len(s.emissive))
            s.pinfo.append(s.cur)
            s.cur = None

    def poly(s, pts, fill):
        s.d.polygon([tuple(p) for p in pts], fill=fill)

    def box(s, x0, y0, w, d, h, top, left=None, right=None, z=0, outline=True, top_on=True):
        x1, y1 = x0 + w, y0 + d
        T = [s.P(x0, y0, z + h), s.P(x1, y0, z + h), s.P(x1, y1, z + h), s.P(x0, y1, z + h)]
        L = [s.P(x0, y1, z), s.P(x1, y1, z), s.P(x1, y1, z + h), s.P(x0, y1, z + h)]
        R = [s.P(x1, y0, z), s.P(x1, y1, z), s.P(x1, y1, z + h), s.P(x1, y0, z + h)]
        s.poly(L, sh(left or top, 0.8))
        s.poly(R, sh(right or top, 0.6))
        if top_on:
            s.poly(T, sh(top, 1.0))
            if outline:
                s.d.line(T + [T[0]], fill=sh(top, 0.45))

    # Face helpers: 'L' = the +gy face (y = y1), 'R' = the +gx face (x = x1).
    def fpt(s, face, b, u, z):
        x0, y0, x1, y1 = b
        return s.P(x0 + u, y1, z) if face == 'L' else s.P(x1, y0 + u, z)

    def fpoly(s, face, b, pts, fill):
        s.poly([s.fpt(face, b, u, z) for u, z in pts], fill)

    def fline(s, face, b, a, c, fill, width=1):
        s.d.line([s.fpt(face, b, *a), s.fpt(face, b, *c)], fill=fill, width=width)

    def light(s, pos, r, strength, tint='warm'):
        s.lights.append((pos, r, strength, tint))

    def glow_poly(s, pts, color):
        """Emissive polygon: repainted after lighting so it stays bright."""
        s.emissive.append(('poly', [tuple(p) for p in pts], color))

    def glow_px(s, x, y, color):
        s.emissive.append(('px', (int(x), int(y)), color))

    # ---- lighting --------------------------------------------------------
    def finish(s, ambient=0.3, levels=7, moon_tint=(-0.07, 0.0, 0.12)):
        a = np.array(s.im).astype(float)
        xs, ys = s.xs, s.ys
        L = np.full((s.H, s.W), ambient)
        tint = np.ones((s.H, s.W, 3)) + np.array(moon_tint)
        tints = {'warm': [0.34, 0.1, -0.18], 'cool': [-0.08, 0.02, 0.16], 'red': [0.42, -0.12, -0.1],
                 'gold': [0.25, 0.15, -0.1], 'green': [-0.1, 0.18, -0.02]}
        for (pos, r, st, t) in s.lights:
            x0, x1 = int(max(0, pos[0] - r)), int(min(s.W, pos[0] + r + 1))
            y0, y1 = int(max(0, pos[1] - r)), int(min(s.H, pos[1] + r + 1))
            sx, sy = xs[y0:y1, x0:x1], ys[y0:y1, x0:x1]
            dd = np.sqrt(((sx - pos[0]) / r) ** 2 + ((sy - pos[1]) / (r * 0.6)) ** 2)
            v = st * np.clip(1 - dd, 0, 1) ** 1.3
            L[y0:y1, x0:x1] += v
            tint[y0:y1, x0:x1] += v[..., None] * np.array(tints[t])
        Lq = np.floor(np.clip(L, 0, 1.3) * levels + B4[ys % 4, xs % 4]) / levels
        a = a * Lq[..., None] * 2.0 * tint
        s.im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
        s.d = ImageDraw.Draw(s.im)
        s.Lq = Lq
        for e in s.emissive:
            if e[0] == 'poly':
                s.d.polygon(e[1], fill=hx(e[2]) if isinstance(e[2], str) else e[2])
            else:
                s.d.point(e[1], fill=hx(e[2]))

    # ---- scene data --------------------------------------------------------
    def hot(s, id, pts3d, at, text):
        """Examine area: the outline of the box spanned by the given (gx, gy, z) points."""
        xs, ys, zs = zip(*pts3d)
        corners = [(x, y, z) for x in (min(xs), max(xs)) for y in (min(ys), max(ys)) for z in (min(zs), max(zs))]
        s.hots.append(dict(id=id, polygon=hull([s.P(*p) for p in corners]), interactPoint=s.Pi(*at), examine=text))

    def hot_screen(s, id, poly, at, text):
        s.hots.append(dict(id=id, polygon=[[int(x), int(y)] for x, y in poly], interactPoint=s.Pi(*at), examine=text))

    def exit(s, id, to, quad, spawn, label, locked=None):
        s.exits.append(dict(id=id, to=to, polygon=[s.Pi(*p) for p in quad], spawnPoint=s.Pi(*spawn), label=label, locked=locked))

    def zone(s, id, table, poly_grid):
        s.zones.append(dict(id=id, table=table, polygon=[s.Pi(*p) for p in poly_grid]))

    def ribbon(s, line, half):
        """Polygon (grid) around a polyline, `half` wide on each side."""
        left, right = [], []
        for i, (x, y) in enumerate(line):
            ax, ay = line[max(0, i - 1)]
            bx, by = line[min(len(line) - 1, i + 1)]
            dx, dy = bx - ax, by - ay
            n = math.hypot(dx, dy) or 1
            px, py = -dy / n * half, dx / n * half
            left.append((x + px, y + py))
            right.append((x - px, y - py))
        return left + right[::-1]

    def walkmask(s, area):
        walk = area.copy()
        gx, gy = s.gx, s.gy
        for kind, data in s.blocks:
            if kind == 'rect':
                x, y, w, d = data
                walk &= ~((gx >= x) & (gx <= x + w) & (gy >= y) & (gy <= y + d))
            elif kind == 'disc':
                x, y, r = data
                walk &= ~(((gx - x) ** 2 + (gy - y) ** 2) <= r * r)
            else:
                walk &= ~data
        return walk

    def export(s, outdir, meta, walk):
        os.makedirs(outdir, exist_ok=True)
        for f in os.listdir(outdir):
            if f.startswith('prop_') and f.endswith('.png'):
                os.remove(os.path.join(outdir, f))
        s.im.save(f'{outdir}/bg.png')
        Image.fromarray(np.clip(s.Lq / 1.3 * 255, 0, 255).astype(np.uint8), 'L').save(f'{outdir}/lightmap.png')
        Image.fromarray((walk * 255).astype(np.uint8)).convert('1').save(f'{outdir}/walkmask.png')
        final = np.array(s.im.convert('RGBA'))
        props = []
        for pi in s.pinfo:
            m = pi['mask'].copy()
            for e in s.emissive[pi['em'][0]:pi['em'][1]]:
                if e[0] == 'px':
                    x, y = e[1]
                    if 0 <= x < s.W and 0 <= y < s.H:
                        m[y, x] = True
            if not m.any():
                continue
            ys, xs = np.where(m)
            x0, x1, y0, y1 = xs.min(), xs.max(), ys.min(), ys.max()
            cut = np.zeros((y1 - y0 + 1, x1 - x0 + 1, 4), np.uint8)
            sub = final[y0:y1 + 1, x0:x1 + 1]
            mm = m[y0:y1 + 1, x0:x1 + 1]
            cut[mm] = sub[mm]
            cut[mm, 3] = 255
            name = pi['name']
            Image.fromarray(cut, 'RGBA').save(f'{outdir}/prop_{name}.png')
            base = int(pi['depth'])
            props.append(dict(id=name, sprite=f'prop_{name}.png', x=int(x0), y=int(y0), baseY=base, foreground=pi['fg']))
        scene = dict(meta, logicalSize=dict(w=s.W, h=s.H),
                     layers=dict(background='bg.png', walkMask='walkmask.png', lightMap='lightmap.png'),
                     iso=dict(tileW=32, tileH=16, originX=s.ox, originY=s.oy, tilesX=s.nx, tilesY=s.ny, wallHeight=0,
                              note='screen = (originX + (gx-gy)*16, originY + (gx+gy)*8 - z)'),
                     props=props, hotspots=s.hots, exits=s.exits, encounters=s.zones)
        with open(f'{outdir}/scene.json', 'w') as f:
            json.dump(scene, f, indent=1)
        return scene
