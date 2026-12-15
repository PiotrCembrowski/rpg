"""preview_baked_scene.py adapted to the Godot assets (depth.bin instead of depth_rg.png).
Same rules, same drawing order. Used for the M5 visual check, never part of the game.

python3 preview_baked_bin.py <scene dir> <out.png> [--no-dots] [--no-exits] [--no-player]
    [--player x,y,z] [--crop x,y,w,h] [--scale 3]
"""
import argparse, json, os, sys
import numpy as np
from PIL import Image
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import preview_baked_scene as P


def load(d):
    sc = json.load(open(f'{d}/scene.json'))
    W, H = sc['depth']['width'], sc['depth']['height']
    depth = np.fromfile(f'{d}/{sc["depth"]["bin"]}', dtype='<u2').reshape(H, W).astype(np.float32)
    if sc.get('image'):
        bg = np.array(Image.open(f'{d}/{sc["image"]}').convert('RGB')).astype(np.float32) / 255
    else:
        ch = sc['chunks']
        bg = np.zeros((H, W, 3), np.float32)
        for r in range(ch['rows']):
            for c in range(ch['cols']):
                t = np.array(Image.open(f'{d}/{ch["dir"]}/' + ch['pattern'].replace('{row}', str(r)).replace('{col}', str(c))).convert('RGB')).astype(np.float32) / 255
                bg[r * ch['size']:r * ch['size'] + t.shape[0], c * ch['size']:c * ch['size'] + t.shape[1]] = t
    walk = np.array(Image.open(f'{d}/{sc["walk"]["image"]}').convert('L'))
    floor = np.array(Image.open(f'{d}/{sc["floor"]["image"]}').convert('L'))
    return sc, bg, depth, walk, floor


def sprite_path(root, f):
    if f.startswith('res://'):
        return os.path.join(root, f[len('res://'):])
    return os.path.join(root, 'assets', f)


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('scene'); ap.add_argument('out')
    ap.add_argument('--no-dots', action='store_true'); ap.add_argument('--no-exits', action='store_true')
    ap.add_argument('--no-player', action='store_true'); ap.add_argument('--player')
    ap.add_argument('--crop'); ap.add_argument('--scale', type=int, default=1)
    a = ap.parse_args()
    d = a.scene
    sc, bg, depth, walk, floor = load(d)
    img = bg.copy()
    if not a.no_dots:
        cell = sc['walk']['cell']
        ys, xs = np.where(walk > 0)
        for (j, i) in zip(ys[::3], xs[::3]):
            x, y = (i + .5) * cell, (j + .5) * cell; z = floor[j, i]
            sx, sy = P.project(sc, x, y, z)
            if 0 <= int(sy) < img.shape[0] and 0 <= int(sx) < img.shape[1]:
                img[int(sy), int(sx)] = img[int(sy), int(sx)] * .4 + np.array([.2, .9, .3]) * .6
    if not a.no_exits:
        for ex in sc['exits']:
            x0, y0, x1, y1 = ex['rect']
            for (x, y) in ((x0, y0), (x1, y0), (x1, y1), (x0, y1)):
                sx, sy = P.project(sc, x, y, sc['groundZ'])
                if 0 <= int(sy) < img.shape[0] and 0 <= int(sx) < img.shape[1]:
                    img[int(sy) - 1:int(sy) + 2, int(sx) - 1:int(sx) + 2] = [1, .2, .2]
    root = os.path.abspath(os.path.join(d, '..', '..', '..', '..'))  # godot/
    items = [(n['x'], n['y'], n['z'], sprite_path(root, n['sprite'])) for n in sc['npcs']]
    if not a.no_player:
        sp = [float(v) for v in a.player.split(',')] if a.player else (sc['spawn'].get('start') or sc['spawn'].get('door'))
        items.append((sp[0], sp[1], sp[2], os.path.join(root, 'assets/sprites/npc/player_aldric_idle.png')))
    for x, y, z, f in sorted(items, key=lambda t: t[0] + t[1]):
        P.draw_sprite(sc, img, depth, Image.open(f).convert('RGBA'), x, y, z)
    out = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))
    if a.crop:
        x, y, w, h = [int(v) for v in a.crop.split(',')]
        canvas = Image.new('RGB', (w, h), (5, 5, 5))
        canvas.paste(out.crop((max(x, 0), max(y, 0), min(x + w, out.width), min(y + h, out.height))), (max(-x, 0), max(-y, 0)))
        out = canvas
    if a.scale != 1:
        out = out.resize((out.width * a.scale, out.height * a.scale), Image.NEAREST)
    out.save(a.out)
    print('wrote', a.out)
