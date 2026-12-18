"""Particle source points for the living world map, from the fx chunks and the art chunks.
Run after export_fx2.py whenever the art changes:
    python3 export_fx_points.py <godot project dir>
Writes <project>/assets/world2/fx_points.json (flat [x, y, ...] lists in map pixels):
  falls   waterfall feet: x, y, w per waterfall (centre column, lowest row, width; one per
          connected class-6 area, so trees in front of a fall do not split its foot)
  marsh   marsh-water pixels at least 2 px from the shore, every 6 px
  river   river pixels every 6 px: x, y, flow byte (0..255 = 0..2pi), component id
  leaves  lower canopy edge pixels (the pixel below is not foliage), every 6th column: x, y, autumn
          (1 when the art pixel is orange)
  flies   grass pixels within 40 px of water or a forest edge, every 10 px
"""
import json, os, sys
import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = sys.argv[1] if len(sys.argv) > 1 else 'godot'
DOC = json.load(open(os.path.join(ROOT, 'data/world2.json')))
CH = DOC['chunks']
W, H = DOC['size'] if 'size' in DOC else (3840, 2160)


def mosaic(dirname, pattern, mode):
    out = None
    for r in range(CH['rows']):
        for c in range(CH['cols']):
            p = os.path.join(ROOT, dirname, pattern.format(row=r, col=c))
            im = np.asarray(Image.open(p).convert(mode))
            if out is None:
                out = np.zeros((H, W) + im.shape[2:], im.dtype)
            y, x = r * CH['size'], c * CH['size']
            out[y:y + im.shape[0], x:x + im.shape[1]] = im
    return out


fx = mosaic('assets/world2/fx_chunks', 'fx_{row}_{col}.png', 'RGBA')
art = mosaic('assets/world2/bg_chunks', 'bg_{row}_{col}.png', 'RGB').astype(int)
cls, flow, dist = fx[..., 0], fx[..., 1], fx[..., 2]


def grid_mask(m, step):
    g = np.zeros_like(m)
    g[::step, ::step] = True
    return m & g


def flat(ys, xs, *extra):
    cols = [xs, ys] + list(extra)
    return np.stack(cols, 1).astype(int).ravel().tolist()


out = {'note': 'Made by handoff/tools/water/export_fx_points.py from fx_chunks and bg_chunks; do not edit.'}
# Waterfall feet: one per connected waterfall (holes where trees stand in front are ignored).
lab, n = ndimage.label(cls == 6, structure=np.ones((3, 3)))
feet = []
for i, sl in enumerate(ndimage.find_objects(lab)):
    ys, xs = np.nonzero(lab[sl] == i + 1)
    feet += [int(sl[1].start + (xs.min() + xs.max()) // 2), int(sl[0].start + ys.max()), int(xs.max() - xs.min() + 1)]
out['falls'] = feet
ys, xs = np.nonzero(grid_mask((cls == 5) & (dist >= 16), 6))
out['marsh'] = flat(ys, xs)
river = cls == 4
rlab, _ = ndimage.label(river, structure=np.ones((3, 3)))
ys, xs = np.nonzero(grid_mask(river, 6))
out['river'] = flat(ys, xs, flow[ys, xs], rlab[ys, xs])
fol = cls == 2
fol_below = np.zeros_like(fol)
fol_below[:-1] = fol[1:]
lower = fol & ~fol_below
lower[:, np.arange(W) % 6 != 0] = False
ys, xs = np.nonzero(lower)
px = art[ys, xs]
autumn = ((px[:, 0] > px[:, 1] * 1.15) & (px[:, 0] > 60)).astype(int)
out['leaves'] = flat(ys, xs, autumn)
wet = np.isin(cls, [3, 4, 5, 6])
foliage = cls == 2
edge = foliage & ~ndimage.binary_erosion(foliage, iterations=1)
near = ndimage.distance_transform_edt(~(wet | edge)) <= 40
ys, xs = np.nonzero(grid_mask((cls == 1) & near, 10))
out['flies'] = flat(ys, xs)
path = os.path.join(ROOT, 'assets/world2/fx_points.json')
json.dump(out, open(path, 'w'), separators=(',', ':'))
print(path, {k: len(v) for k, v in out.items() if k != 'note'}, os.path.getsize(path), 'bytes')
