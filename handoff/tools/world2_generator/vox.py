"""Scene building + rendering front-end for the voxel raycaster (libvox.so).
World units: 32 per metre. Iso 2:1, 1 unit = 1 px across."""
import ctypes, math, os
import numpy as np
from PIL import Image

_lib = ctypes.CDLL(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'libvox.so'))
P = ctypes.c_void_p
_lib.render.argtypes = [P, ctypes.c_int, ctypes.c_int, ctypes.c_int, P, P, P, P, P, ctypes.c_int, P, P,
                        ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_int, P, P, P, P, P]
_lib.set_ps.argtypes = [ctypes.c_float]
_lib.shafts.argtypes = [ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_int, P, P, ctypes.c_int, ctypes.c_float, P]
M = 32  # units per metre
B4 = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]], np.float32) / 16


def ptr(a): return a.ctypes.data_as(P)


def hx(c):
    return np.array([int(c[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255.


class Mat:
    def __init__(self, mid, name, tex, view=True, block=True, tint=(1, 1, 1), normal=(0, 0, 0), emit=None, outline=True):
        self.id, self.name, self.tex = mid, name, tex
        self.view, self.block, self.tint, self.normal, self.emit, self.outline = view, block, tint, normal, emit, outline


class Scene:
    def __init__(self, nx, ny, nz, vs=1, ox=0, oy=0):
        self.vs = vs; self.ox, self.oy = ox, oy      # world origin of this grid (tiles of a larger world)
        nx, ny, nz = nx // vs, ny // vs, nz // vs
        self.nx, self.ny, self.nz = nx, ny, nz
        self.g = np.zeros((nx, ny, nz), np.uint8)
        self.mats = [None]; self.byname = {}
        self.lights = []
        self.dirl = np.zeros(8, np.float32)
        self.amb = np.array([.05, .05, .07, 0., .6], np.float32)
        self.sprites = []   # (img, feet_x, feet_y, feet_z)

    # ---------------- materials
    def mat(self, name, tex=None, **kw):
        if name in self.byname: return self.byname[name]
        m = Mat(len(self.mats), name, tex, **kw); self.mats.append(m); self.byname[name] = m.id
        assert m.id < 256
        return m.id

    # ---------------- primitives (all clipped to the grid)
    def _sl(self, a, b, n, o=0):
        a, b = int(round((a - o) / self.vs)), int(round((b - o) / self.vs))
        lo, hi = max(0, min(a, b)), min(n, max(a, b))
        return slice(lo, max(lo, hi))

    def box(self, x0, y0, z0, x1, y1, z1, m):
        self.g[self._sl(x0, x1, self.nx, self.ox), self._sl(y0, y1, self.ny, self.oy), self._sl(z0, z1, self.nz)] = m

    def clear(self, x0, y0, z0, x1, y1, z1):
        self.box(x0, y0, z0, x1, y1, z1, 0)

    def _region(self, x0, y0, z0, x1, y1, z1):
        xs, ys, zs = self._sl(x0, x1, self.nx, self.ox), self._sl(y0, y1, self.ny, self.oy), self._sl(z0, z1, self.nz)
        vs = self.vs
        X, Y, Z = np.meshgrid((np.arange(xs.start, xs.stop) + .5) * vs + self.ox, (np.arange(ys.start, ys.stop) + .5) * vs + self.oy,
                              (np.arange(zs.start, zs.stop) + .5) * vs, indexing='ij')
        return (xs, ys, zs), X, Y, Z

    def fill_fn(self, bbox, fn, m):
        """fn(X,Y,Z) -> bool mask inside bbox"""
        sl, X, Y, Z = self._region(*bbox)
        if X.size == 0: return
        mask = fn(X, Y, Z)
        sub = self.g[sl]; sub[mask] = m if not callable(m) else m(X, Y, Z)[mask]

    def cyl(self, cx, cy, z0, z1, r, m):
        self.fill_fn((cx - r, cy - r, z0, cx + r, cy + r, z1), lambda X, Y, Z: (X - cx) ** 2 + (Y - cy) ** 2 <= r * r, m)

    def cylx(self, x0, x1, cy, cz, r, m):
        self.fill_fn((x0, cy - r, cz - r, x1, cy + r, cz + r), lambda X, Y, Z: (Y - cy) ** 2 + (Z - cz) ** 2 <= r * r, m)

    def cyly(self, y0, y1, cx, cz, r, m):
        self.fill_fn((cx - r, y0, cz - r, cx + r, y1, cz + r), lambda X, Y, Z: (X - cx) ** 2 + (Z - cz) ** 2 <= r * r, m)

    def ell(self, cx, cy, cz, rx, ry, rz, m):
        self.fill_fn((cx - rx, cy - ry, cz - rz, cx + rx, cy + ry, cz + rz),
                     lambda X, Y, Z: ((X - cx) / rx) ** 2 + ((Y - cy) / ry) ** 2 + ((Z - cz) / rz) ** 2 <= 1, m)

    def cone(self, cx, cy, z0, z1, r0, r1, m):
        self.fill_fn((cx - max(r0, r1), cy - max(r0, r1), z0, cx + max(r0, r1), cy + max(r0, r1), z1),
                     lambda X, Y, Z: (X - cx) ** 2 + (Y - cy) ** 2 <= (r0 + (r1 - r0) * (Z - z0) / (z1 - z0)) ** 2, m)

    def light(self, x, y, z, col, k, rad, size=2.):
        c = hx(col) * k if isinstance(col, str) else np.array(col, np.float32) * k
        self.lights.append([x, y, z, c[0], c[1], c[2], rad, size])

    def sun(self, d, col, k, soft=.06):
        d = np.array(d, np.float32); d /= np.linalg.norm(d)
        c = hx(col) * k
        self.dirl[:] = [d[0], d[1], d[2], c[0], c[1], c[2], 1, soft]

    def ambient(self, col, k, sky=0., ao=.6):
        c = hx(col) * k; self.amb[:] = [c[0], c[1], c[2], sky, ao]

    def sprite(self, img, fx, fy, fz=0, tint=None, shadow_proxy=True, r=6, h=56):
        self.sprites.append((img, fx, fy, fz, tint))
        if shadow_proxy:
            pm = self.mat('_proxy', None, view=False, block=True)
            self.cyl(fx, fy, fz + 2, fz + h, r, pm)

    # ---------------- render
    def screen(self, x, y, z):
        return x - y + self.ny * self.vs, (x + y) / 2 - z + self.nz * self.vs

    def render(self, out, exposure=1.0, shafts=0., shaft_step=3., levels=7, outline=.55, grade=None, band=384, crop=None):
        vs = self.vs
        W, H = (self.nx + self.ny) * vs, ((self.nx + self.ny) // 2 + self.nz) * vs
        _lib.set_ps(1.0 / vs)
        n = len(self.mats)
        vis = np.zeros(256, np.uint8); blk = np.zeros(256, np.uint8)
        tint = np.ones((256, 3), np.float32); nrm = np.zeros((256, 3), np.float32)
        for m in self.mats[1:]:
            vis[m.id] = m.view; blk[m.id] = m.block; tint[m.id] = m.tint; nrm[m.id] = m.normal
        L = np.array(self.lights, np.float32).reshape(-1, 8).copy()
        L[:, 0] -= self.ox; L[:, 1] -= self.oy
        L[:, :3] /= vs; L[:, 6:8] /= vs
        g = np.ascontiguousarray(self.g)
        y0, y1 = (0, H) if crop is None else crop
        Hc = y1 - y0
        mat = np.zeros((Hc, W), np.uint8); face = np.zeros((Hc, W), np.uint8)
        depth = np.zeros((Hc, W), np.float32); rgb = np.zeros((Hc, W, 3), np.float32)
        keep_pos = getattr(self, 'keep_pos', False)
        pos = np.zeros((Hc, W, 2), np.float32) if keep_pos else None
        for b0 in range(y0, y1, band):
            b1 = min(y1, b0 + band); h = b1 - b0
            om = np.zeros((h, W), np.uint8); of = np.zeros((h, W), np.uint8)
            op = np.zeros((h, W, 3), np.float32); od = np.zeros((h, W), np.float32); ol = np.zeros((h, W, 3), np.float32)
            _lib.render(ptr(g), self.nx, self.ny, self.nz, ptr(vis), ptr(blk), ptr(tint), ptr(nrm), ptr(L), len(L),
                        ptr(self.dirl), ptr(self.amb), W, H, b0, b1, ptr(om), ptr(of), ptr(op), ptr(od), ptr(ol))
            op *= vs; od *= vs
            op[..., 0] += self.ox; op[..., 1] += self.oy          # world coordinates for textures
            od[om > 0] += self.ox + self.oy
            col = np.zeros((h, W, 3), np.float32)
            emit = np.zeros((h, W, 3), np.float32)
            ys, xs = np.mgrid[b0:b1, 0:W]
            for mid in np.unique(om):
                if mid == 0: continue
                mm = self.mats[mid]; sel = om == mid
                p = op[sel]; f = of[sel]
                a = mm.tex(p[:, 0], p[:, 1], p[:, 2], f, xs[sel], ys[sel]) if mm.tex else np.full((sel.sum(), 3), .5, np.float32)
                if isinstance(a, tuple): a, e = a; emit[sel] = e
                elif mm.emit is not None: emit[sel] = mm.emit
                col[sel] = a
            light = ol * exposure
            if shafts > 0:
                sh = np.zeros((h, W, 3), np.float32)
                _lib.shafts(W, H, b0, b1, ptr(self.dirl), ptr(L), len(L), shaft_step, ptr(sh))
                shafts_add = sh * shafts
            else:
                shafts_add = 0
            # quantise the light (pixel-art banding with ordered dither)
            lum = light.max(-1, keepdims=True) + 1e-5
            bay = B4[ys % 4, xs % 4][..., None]
            t = np.log2(lum * 8 + 1) / np.log2(9)        # perceptual-ish 0..1 for lum 0..1
            tq = np.floor(t * levels + bay) / levels
            lq = (np.power(9, tq) - 1) / 8
            light_q = light / lum * lq
            c = col * light_q + emit + shafts_add
            sel0 = om == 0
            c[sel0] = 0
            mat[b0 - y0:b1 - y0] = om; face[b0 - y0:b1 - y0] = of; depth[b0 - y0:b1 - y0] = od; rgb[b0 - y0:b1 - y0] = c
            if keep_pos: pos[b0 - y0:b1 - y0] = op[..., :2]
        # outlines on depth discontinuities (darken the farther pixel)
        if outline:
            dk = np.zeros(depth.shape, bool)
            for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
                nd = np.roll(np.roll(depth, dy, 0), dx, 1)
                nm = np.roll(np.roll(mat, dy, 0), dx, 1)
                ok = np.array([m is not None and m.outline for m in self.mats] + [False] * (256 - len(self.mats)))
                dk |= (nd - depth > 6) & (mat > 0) & ok[nm]
            rgb[dk] *= (1 - outline)
        self.depth, self.matbuf, self.facebuf, self.y0 = depth, mat, face, y0
        self.pos = pos; self.rgb_lin = rgb if getattr(self, 'keep_rgb', False) else None
        # sprites, depth-tested against the scene
        for img, fx, fy, fz, tint in self.sprites:
            a = np.asarray(img).astype(np.float32) / 255.
            sx, sy = self.screen(fx, fy, fz)
            hh, ww = a.shape[:2]
            ox, oy = int(round(sx - ww / 2)), int(round(sy - (hh - 4))) - y0
            for j in range(hh):
                py = oy + j
                if py < 0 or py >= rgb.shape[0]: continue
                zrow = (sy - y0) - py          # height above feet
                d = fx + fy + fz + zrow
                for i in range(ww):
                    px = ox + i
                    if px < 0 or px >= W or a[j, i, 3] == 0: continue
                    if depth[py, px] > d + 2: continue
                    cc = a[j, i, :3] * (tint if tint is not None else 1)
                    rgb[py, px] = rgb[py, px] * (1 - a[j, i, 3]) + cc * a[j, i, 3]
        rgb = np.nan_to_num(rgb)
        if grade: rgb = grade(rgb)
        out_img = (np.clip(rgb, 0, 1) * 255 + .5).astype(np.uint8)
        alpha = ((mat > 0) * 255).astype(np.uint8)
        Image.fromarray(np.dstack([out_img, alpha])).save(out)
        return out
