"""Checks world-map captures for the "Ambient motion" rules (living-water prompt, capture mode).
usage: python3 -I check_motion_captures.py <godot project> <captures dir> x,y [x,y ...]
Expects lw_off_<i>.png and lw_full_<i>.png (art_only, 1920x1080 = stage 960x540 at 2x, time
frozen at t = 0) for each camera corner x,y, in order. Checks that:
  - Off equals the art crop exactly;
  - Full differs from Off only on pixels with an fx class;
  - no Full pixel is more than +28 brighter than every art pixel within 4 px (the cap applies
    to the art pixel shown, which may be a neighbour after a sway or wobble offset).
Exits 1 on any failure."""
import glob, os, re, sys
import numpy as np
from PIL import Image

proj, caps, corners = sys.argv[1], sys.argv[2], [tuple(map(int, c.split(','))) for c in sys.argv[3:]]
H = W = None
art = np.zeros((2160, 3840, 3), int)
cls = np.zeros((2160, 3840), np.uint8)
for kind, dest in (('bg', art), ('fx', cls)):
    for f in glob.glob(os.path.join(proj, f'assets/world2/{kind}_chunks/{kind}_*_*.png')):
        r, c = map(int, re.findall(r'_(\d+)_(\d+)\.png$', f)[0])
        a = np.asarray(Image.open(f).convert('RGBA'))
        if kind == 'bg':
            dest[r * 512:r * 512 + a.shape[0], c * 512:c * 512 + a.shape[1]] = a[..., :3]
        else:
            dest[r * 512:r * 512 + a.shape[0], c * 512:c * 512 + a.shape[1]] = a[..., 0]
ok = True
for i, (x, y) in enumerate(corners):
    off = np.asarray(Image.open(os.path.join(caps, f'lw_off_{i}.png')).convert('RGB')).astype(int)[::2, ::2]
    full = np.asarray(Image.open(os.path.join(caps, f'lw_full_{i}.png')).convert('RGB')).astype(int)[::2, ::2]
    h, w, _ = off.shape
    ref, c = art[y:y + h, x:x + w], cls[y:y + h, x:x + w]
    off_bad = int((np.abs(off - ref).max(-1) > 0).sum())
    changed = np.abs(full - off).max(-1) > 0
    outside = int((changed & (c == 0)).sum())
    R = 4
    pad = np.pad(off, ((R, R), (R, R), (0, 0)), mode='edge')
    best = np.full((h, w), 999)
    for dy in range(-R, R + 1):
        for dx in range(-R, R + 1):
            best = np.minimum(best, (full - pad[R + dy:R + dy + h, R + dx:R + dx + w]).max(-1))
    over = int((best > 28).sum())
    print(f'({x}, {y}): off≠art {off_bad} px; full changes {changed.mean() * 100:.1f}% of pixels, '
          f'{outside} outside fx classes; {over} px over the +28 cap')
    ok = ok and off_bad == 0 and outside == 0 and over == 0
print('OK' if ok else 'FAILED')
sys.exit(0 if ok else 1)
