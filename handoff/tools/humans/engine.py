"""Shaded pixel-sprite engine for THE ASHEN VOW battle sprites (grim pass).
Parts are drawn back-to-front; each part is shaded as a rounded volume lit by the
moon (upper right), textured per material, then quantised to a 6-tone ramp with
Bayer dithering. Outlines are selective (darkest tone of the touching material),
overlaps get 1px contact shadows, light-facing silhouette edges get a cold rim."""
import math
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi

W, H = 128, 128
FOOT = (64, 124)            # anchor: bottom centre
B4 = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16
YS, XS = np.mgrid[0:H, 0:W]
BAY = B4[YS % 4, XS % 4]
L = np.array([0.62, -0.62, 0.48]); L = L / np.linalg.norm(L)
MOON = np.array([186, 200, 226], float)


def hx(c):
    return tuple(int(c[i:i + 2], 16) for i in (1, 3, 5))


def ramp(*cs):
    return np.array([hx(c) for c in cs], float)


MATS = {
    # name: ramp (dark -> light), texture kind, texture amplitude
    'steel':   (ramp('#0E1013', '#1C1F24', '#2E333A', '#474D56', '#6B727C', '#A0A7AF'), 'metal', .10),
    'bsteel':  (ramp('#0B0C0E', '#15171A', '#22252A', '#33373E', '#4C5159', '#727881'), 'metal', .10),
    'mail':    (ramp('#0C0D0F', '#181A1E', '#272A30', '#3A3E45', '#575C64', '#7E848C'), 'mail', .16),
    'rust':    (ramp('#120A07', '#24130C', '#3A2114', '#52301C', '#6C4226', '#8A5834'), 'metal', .14),
    'gold':    (ramp('#1E150A', '#3A2A12', '#5C451E', '#80622C', '#A88540', '#CDAE62'), 'metal', .08),
    'skin':    (ramp('#140D0B', '#2A1B16', '#47302A', '#664539', '#87604D', '#A57E66'), 'flesh', .07),
    'oldskin': (ramp('#120D0C', '#261B19', '#41302B', '#5E4740', '#7E6256', '#9C7E70'), 'flesh', .08),
    'oxblood': (ramp('#0C0505', '#1A0A09', '#2C110F', '#401915', '#58231C', '#702F25'), 'cloth', .12),
    'leather': (ramp('#0D0907', '#1A120D', '#2A1E14', '#3C2B1C', '#523C27', '#6B5034'), 'cloth', .12),
    'moss':    (ramp('#080B09', '#111712', '#1B231C', '#273128', '#354236', '#475747'), 'cloth', .12),
    'cassock': (ramp('#070606', '#0F0D0E', '#181516', '#221E20', '#2F2A2C', '#403A3C'), 'cloth', .10),
    'stole':   (ramp('#0E070E', '#1B0E1C', '#2A162B', '#3B1F3B', '#4F2A4D', '#653860'), 'cloth', .10),
    'rustcl':  (ramp('#100806', '#1E100C', '#301A13', '#43251A', '#5A3223', '#72402D'), 'cloth', .12),
    'gambe':   (ramp('#120F0B', '#221D16', '#342D22', '#484030', '#5E5440', '#766A52'), 'cloth', .12),
    'wood':    (ramp('#0F0A07', '#1E150E', '#2F2117', '#422F20', '#58402B', '#705438'), 'wood', .14),
    'linen':   (ramp('#1A1814', '#302C25', '#4A4439', '#665E50', '#857B69', '#A49984'), 'cloth', .08),
    'bone':    (ramp('#15130F', '#2E2920', '#4D4535', '#70674F', '#968B6E', '#BDB394'), 'bone', .12),
    'rot':     (ramp('#0B0D0B', '#161A16', '#232922', '#323A30', '#455040', '#5D6955'), 'flesh', .16),
    'bruise':  (ramp('#0E080C', '#1C1018', '#2B1824', '#3A2231', '#4C2D40', '#5E3A50'), 'flesh', .10),
    'rags':    (ramp('#08090A', '#101315', '#191D20', '#23292D', '#2F373C', '#3E474D'), 'cloth', .14),
    'hair':    (ramp('#050606', '#0B0D0D', '#121616', '#1A1F1E', '#242A28', '#303733'), 'cloth', .14),
    'grey':    (ramp('#141414', '#262524', '#3C3A38', '#56534F', '#75716B', '#98938B'), 'cloth', .10),
    'shroud':  (ramp('#050607', '#0A0C0F', '#101419', '#171D24', '#202A33', '#2C3A46'), 'cloth', .14),
    'ghost':   (ramp('#1A2226', '#2C383E', '#425258', '#5C6E74', '#7C9096', '#A6BAC0'), 'bone', .10),
    'blood':   (ramp('#140404', '#260707', '#3A0B0A', '#4E100E', '#621612', '#781E18'), 'flesh', .05),
    'rmail':   (ramp('#100A07', '#20140D', '#342115', '#4A2F1D', '#634028', '#7E5534'), 'mail', .20),
    'bloat':   (ramp('#101413', '#1F2724', '#323D38', '#4A5751', '#66746C', '#87958B'), 'flesh', .14),
    'teeth':   (ramp('#1C1A14', '#363226', '#55503E', '#787158', '#9A9276', '#BAB296'), 'bone', .06),
    'drown':   (ramp('#0A0E10', '#152024', '#22333A', '#344B52', '#4C666C', '#6F888A'), 'flesh', .14),
    'weed':    (ramp('#060805', '#0D120A', '#162010', '#212E16', '#2E3E1E', '#3E5028'), 'cloth', .18),
    'net':     (ramp('#100D08', '#211B11', '#352C1C', '#4B3F28', '#635535', '#7D6D45'), 'cloth', .10),
    'soot':    (ramp('#070606', '#100E0D', '#1A1715', '#26221E', '#342E28', '#453D35'), 'cloth', .14),
    'silver':  (ramp('#16171A', '#2C2E33', '#4A4D54', '#6E727A', '#9A9EA6', '#C8CCD2'), 'metal', .08),
    'fur':     (ramp('#0C0A08', '#1A1611', '#2A241C', '#3C3428', '#504636', '#685C48'), 'cloth', .20),
    'woolred': (ramp('#120707', '#240C0C', '#3A1514', '#521F1C', '#6A2A26', '#843A32'), 'cloth', .12),
    'mustard': (ramp('#120F06', '#241E0C', '#3A3114', '#52451E', '#6A5A2A', '#847138'), 'cloth', .12),
    'woolbl':  (ramp('#0A0C12', '#141A26', '#20293A', '#2E3A50', '#3E4E68', '#536682'), 'cloth', .12),
    'glass':   (ramp('#06100A', '#0C2014', '#14341F', '#1E4A2C', '#2C6640', '#4A8A5C'), 'metal', .06),
    'oilskin': (ramp('#070908', '#0E1311', '#161E1B', '#202B27', '#2C3A35', '#3A4B45'), 'cloth', .10),
}

_tex_cache = {}


def texture(kind, seed):
    key = (kind, seed)
    if key in _tex_cache:
        return _tex_cache[key]
    rng = np.random.default_rng(seed)
    n = rng.standard_normal((H, W))
    if kind == 'cloth':
        t = ndi.gaussian_filter(n, (2.6, 0.7)) * 2.4 + ndi.gaussian_filter(rng.standard_normal((H, W)), 0.6) * .5
    elif kind == 'metal':
        t = ndi.gaussian_filter(n, 0.6) * 1.2
        sc = rng.random((H, W)) < 0.012          # scratches / pits
        t[sc] -= 2.2
        t += ndi.gaussian_filter(rng.standard_normal((H, W)), 3) * 2.5
    elif kind == 'mail':
        t = np.where(((XS + (YS // 2) % 2) % 2 == 0), 1.0, -1.0) * np.where(YS % 2 == 0, 1, .4)
    elif kind == 'bone':
        t = ndi.gaussian_filter(n, 0.9) * 2 + ndi.gaussian_filter(rng.standard_normal((H, W)), 3.5) * 3
        t[rng.random((H, W)) < 0.03] -= 1.8      # pitting
    elif kind == 'flesh':
        t = ndi.gaussian_filter(n, 1.8) * 3.2 + ndi.gaussian_filter(rng.standard_normal((H, W)), 0.7) * .5
    elif kind == 'wood':
        t = ndi.gaussian_filter(n, (4, 0.5)) * 3
    else:
        t = n * 0
    t = t / (t.std() + 1e-6)
    _tex_cache[key] = t
    return t


class Part:
    __slots__ = ('mask', 'mat', 'tone', 'bulge', 'flat', 'edge', 'emit', 'alpha', 'tex', 'light')


class Fig:
    def __init__(self, ox=16, oy=0, seed=1):
        self.ox, self.oy, self.seed = ox, oy, seed
        self.parts, self.lights = [], []

    # ---- geometry helpers (coordinates in the 96-wide design frame, shifted by ox)
    def _sh(self, pts):
        return [(x + self.ox, y + self.oy) for x, y in pts]

    def _mask(self, fn):
        m = Image.new('L', (W, H), 0); fn(ImageDraw.Draw(m)); return np.array(m) > 127

    def add(self, mask, mat, tone=0., bulge=3., flat=None, edge=True, emit=None, alpha=1., tex=1., light=1.):
        p = Part(); p.mask = mask; p.mat = mat; p.tone = tone; p.bulge = bulge; p.flat = flat
        p.edge = edge; p.emit = emit; p.alpha = alpha; p.tex = tex; p.light = light
        self.parts.append(p); return p

    def poly(self, pts, mat, **kw):
        s = self._sh(pts); return self.add(self._mask(lambda d: d.polygon(s, fill=255)), mat, **kw)

    def line(self, pts, mat, w=1, **kw):
        s = self._sh(pts); return self.add(self._mask(lambda d: d.line(s, fill=255, width=w, joint='curve')), mat, **kw)

    def ell(self, box, mat, **kw):
        x0, y0, x1, y1 = box; s = (x0 + self.ox, y0 + self.oy, x1 + self.ox, y1 + self.oy)
        return self.add(self._mask(lambda d: d.ellipse(s, fill=255)), mat, **kw)

    def pix(self, pts, mat, **kw):
        s = self._sh(pts); return self.add(self._mask(lambda d: [d.point(q, fill=255) for q in s]), mat, **kw)

    def limb(self, a, b, wa, wb, mat, **kw):
        """Tapered limb segment from a to b with half-widths wa, wb."""
        (x0, y0), (x1, y1) = a, b
        dx, dy = x1 - x0, y1 - y0; n = math.hypot(dx, dy) or 1; qx, qy = -dy / n, dx / n
        return self.poly([(x0 + qx * wa, y0 + qy * wa), (x1 + qx * wb, y1 + qy * wb),
                          (x1 - qx * wb, y1 - qy * wb), (x0 - qx * wa, y0 - qy * wa)], mat, **kw)

    def glow(self, x, y, r, col, k=1.):
        self.lights.append((x + self.ox, y + self.oy, r, col, k))

    # ---- render
    def render(self, outline=True, rim=True, ambient=.26, diff=.74):
        idx = np.full((H, W), -1, int); mat = np.full((H, W), '', object); pid = np.full((H, W), -1, int)
        alpha = np.zeros((H, W)); emitc = np.zeros((H, W, 3)); isem = np.zeros((H, W), bool)
        for z, p in enumerate(self.parts):
            m = p.mask
            if not m.any():
                continue
            if p.emit is not None:
                emitc[m] = hx(p.emit); isem[m] = True; alpha[m] = p.alpha
                if p.edge: pid[m] = z
                continue
            isem[m] = False
            rp, kind, amp = MATS[p.mat]; n = len(rp)
            if p.flat is not None:
                val = np.full((H, W), p.flat / (n - 1))
            else:
                dt = ndi.distance_transform_edt(m)
                h = np.sqrt(np.minimum(dt, p.bulge) / p.bulge)
                h = ndi.gaussian_filter(h, .7)
                gy, gx = np.gradient(h)
                k = p.bulge * .9
                nx, ny, nz = -gx * k, -gy * k, np.ones_like(h)
                nn = np.sqrt(nx ** 2 + ny ** 2 + nz ** 2)
                lam = (nx * L[0] + ny * L[1] + nz * L[2]) / nn
                val = ambient + diff * np.clip(lam, 0, 1) * p.light
                val = val - .27 + p.tone
            val = val + texture(kind, self.seed + len(p.mat)) * amp * p.tex
            q = np.clip(np.floor(np.clip(val, 0, 1) * (n - 1) + BAY), 0, n - 1).astype(int)
            idx[m] = q[m]; mat[m] = p.mat; alpha[m] = p.alpha
            if p.edge:
                pid[m] = z
        op = alpha > 0
        # contact shadows: back pixel touching a front part gets darker; also a short cast shadow down-left
        dark = np.zeros((H, W), int)
        for dx, dy, amt in ((1, 0, 2), (-1, 0, 2), (0, 1, 2), (0, -1, 2), (1, -1, 1), (2, -2, 1)):
            sp = np.roll(np.roll(pid, -dy, 0), -dx, 1)
            so = np.roll(np.roll(op, -dy, 0), -dx, 1)
            hit = op & so & (sp > pid) & (pid >= 0)
            dark = np.maximum(dark, np.where(hit, amt, 0))
        idx = np.where(op & ~isem, np.maximum(idx - dark, 0), idx)
        col = np.zeros((H, W, 3))
        for name in set(mat[op & ~isem].ravel()):
            sel = (mat == name) & op & ~isem
            col[sel] = MATS[name][0][idx[sel]]
        col[isem] = emitc[isem]
        # rim light on silhouette edges facing the moon
        if rim:
            right = np.roll(op, -1, 1); left = np.roll(op, 1, 1); up = np.roll(op, 1, 0); down = np.roll(op, -1, 0)
            left2 = np.roll(op, 2, 1); down2 = np.roll(op, -2, 0)
            thick = (~right & left & left2) | (~up & down & down2 & left & right)
            edge = op & ~isem & thick
            col[edge] = col[edge] * .52 + MOON * .48
        rgba = np.zeros((H, W, 4))
        rgba[..., :3] = col; rgba[..., 3] = alpha * 255
        if outline:
            dil = ndi.binary_dilation(op, structure=[[0, 1, 0], [1, 1, 1], [0, 1, 0]]) & ~op
            # outline colour: darkest tone of the touching material, pushed to near-black
            base = np.zeros((H, W, 3)); cnt = np.zeros((H, W))
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                sc = np.roll(np.roll(col, -dy, 0), -dx, 1); so = np.roll(np.roll(op, -dy, 0), -dx, 1)
                base[so] += sc[so]; cnt[so] += 1
            oc = base / np.maximum(cnt, 1)[..., None] * .18 + np.array([6, 5, 7]) * .82
            sa = np.roll(alpha, 1, 0)
            rgba[dil, :3] = oc[dil]; rgba[dil, 3] = 255 * np.maximum(np.maximum.reduce([np.roll(alpha, s, a) for s in (1, -1) for a in (0, 1)]), 0)[dil]
        # self-glow from lights onto own pixels
        for (x, y, r, c, k) in self.lights:
            d2 = np.sqrt((XS - x) ** 2 + (YS - y) ** 2)
            g = np.clip(1 - d2 / r, 0, 1) ** 2.2 * k
            gq = np.floor(g * 4 + BAY) / 4
            m = (rgba[..., 3] > 0) & ~isem
            rgba[..., :3][m] = rgba[..., :3][m] + (np.array(hx(c), float) * gq[..., None] * .4)[m]
        return Image.fromarray(np.clip(rgba, 0, 255).astype(np.uint8)), list(self.lights)
