"""Reference implementation of the runtime rules (projection, depth-tested sprites, walk grid, light tint).
python preview.py ../scenes/tavern  -> writes preview.png next to it. Mirrors what the game must do."""
import json, math, sys, os
import numpy as np
from PIL import Image

def load(d):
    sc = json.load(open(f'{d}/scene.json'))
    bg = np.array(Image.open(f'{d}/{sc["image"]}').convert('RGB')).astype(np.float32) / 255
    rg = np.array(Image.open(f'{d}/{sc["depth"]["png_rg"]}').convert('RGB')).astype(np.float32)
    depth = rg[..., 0] * 256 + rg[..., 1]          # same decode the game uses
    walk = np.array(Image.open(f'{d}/{sc["walk"]["image"]}'))
    floor = np.array(Image.open(f'{d}/{sc["floor"]["image"]}'))
    return sc, bg, depth, walk, floor

def project(sc, x, y, z):
    p = sc['projection']; return x - y + p['ox'], (x + y) / 2 - z + p['oy']

def tint(sc, x, y, z):
    c = np.array(sc['ambient']) * 1.2
    for l in sc['lights']:
        d = math.dist((x, y, z), (l['x'], l['y'], l['z']))
        if d < l['radius']:
            f = 1 - d / l['radius']; q = d / (.5 * l['radius']); c += np.array(l['color']) * f * math.sqrt(f) / (1 + q * q) * .9
    return np.clip(c * 1.8, .25, 1.35)

def draw_sprite(sc, img, depth, spr, x, y, z):
    s = np.array(spr).astype(np.float32) / 255
    h, w = s.shape[:2]
    fx, fy = project(sc, x, y, z)
    ox, oy = int(round(fx - w / 2)), int(round(fy - (h - 4)))
    t = tint(sc, x, y, z + 40)
    # contact shadow
    for j in range(-3, 4):
        for i in range(-12, 13):
            if (i / 12) ** 2 + (j / 3.5) ** 2 <= 1:
                px, py = int(fx) + i, int(fy) + j
                if 0 <= py < img.shape[0] and 0 <= px < img.shape[1]: img[py, px] *= .6
    for j in range(h):
        py = oy + j
        if not 0 <= py < img.shape[0]: continue
        d = x + y + z + (fy - py)            # sprite pixel depth (vertical billboard at the feet)
        for i in range(w):
            px = ox + i
            if not 0 <= px < img.shape[1] or s[j, i, 3] == 0: continue
            if depth[py, px] > d + 2: continue  # scene surface is in front: hide this pixel
            a = s[j, i, 3]; img[py, px] = img[py, px] * (1 - a) + s[j, i, :3] * t * a

if __name__ == '__main__':
    d = sys.argv[1]; sc, bg, depth, walk, floor = load(d)
    img = bg.copy()
    cell = sc['walk']['cell']
    ys, xs = np.where(walk > 0)
    for (j, i) in zip(ys[::3], xs[::3]):
        x, y = (i + .5) * cell, (j + .5) * cell; z = floor[j, i]
        sx, sy = project(sc, x, y, z)
        if 0 <= int(sy) < img.shape[0] and 0 <= int(sx) < img.shape[1]: img[int(sy), int(sx)] = img[int(sy), int(sx)] * .4 + np.array([.2, .9, .3]) * .6
    for ex in sc['exits']:
        x0, y0, x1, y1 = ex['rect']
        for (x, y) in ((x0, y0), (x1, y0), (x1, y1), (x0, y1)):
            sx, sy = project(sc, x, y, sc['groundZ'])
            if 0 <= int(sy) < img.shape[0] and 0 <= int(sx) < img.shape[1]: img[int(sy) - 1:int(sy) + 2, int(sx) - 1:int(sx) + 2] = [1, .2, .2]
    root = os.path.dirname(os.path.dirname(os.path.abspath(d)))
    items = [(n['x'], n['y'], n['z'], n['sprite']) for n in sc['npcs']]
    sp = sc['spawn'].get('start') or sc['spawn'].get('door')
    items.append((sp[0], sp[1], sp[2], 'sprites/player_aldric_idle.png'))
    for x, y, z, f in sorted(items, key=lambda t: t[0] + t[1]):
        draw_sprite(sc, img, depth, Image.open(f'{root}/{f}').convert('RGBA'), x, y, z)
    Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8)).save(f'{d}/preview.png')
    print('wrote', f'{d}/preview.png')
