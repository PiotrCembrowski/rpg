"""Add the flickering-light data the game needs to a room's scene.json.

    python3 lights.py foyer ../../assets/scenes/foyer/scene.json

Re-runs the room from rooms2.py (nothing is written but the `lights` key of
the given scene.json, so hand edits to the rest of the file are kept) and
records, in background pixels:
  candles  every flame pixel (the game cycles them #F0D080/#E09A6A/#D9694F)
  embers   fireplace ember pixels (cycled the same way)
  glows    small warm glows that pulse ±2 px: one per fireplace and one per
           candle-carrying prop (chandeliers excepted; they hang in the air)
"""
import json, os, runpy, sys, tempfile

import numpy as np

import iso

FIRE = {(0xF0, 0xD0, 0x80), (0xE0, 0x9A, 0x6A), (0xD9, 0x69, 0x4F), (0xB5, 0x47, 0x3A)}
GLOW_COLOR = '#E09A6A'


def build(room):
    captured = {}
    orig_finish = iso.Room.finish

    def finish(self, *a, **k):
        captured['room'] = self
        return orig_finish(self, *a, **k)

    iso.Room.finish = finish
    script = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'rooms2.py')
    sys.argv = [script, room]
    cwd = os.getcwd()
    with tempfile.TemporaryDirectory() as tmp:
        os.chdir(tmp)  # rooms2.py also saves preview PNGs into the working folder
        try:
            runpy.run_path(script, run_name='__main__')
        finally:
            iso.Room.finish = orig_finish
            os.chdir(cwd)
    return captured['room']


def lights_for(r):
    im = np.array(r.im)
    candles, embers, glows = [], [], []
    for e in r.emissive:
        if e[0] == 'flame':
            x, y = int(e[1][0]), int(e[1][1])
            for yy in (y, y - 1):
                if 0 <= yy < iso.H and 0 <= x < iso.W and [x, yy] not in candles:
                    candles.append([x, yy])
        elif e[0] == 'fire':
            _, wall, u, w = e
            pts = [r.wpt(wall, uu, zz) for uu, zz in ((u + 0.3, 0), (u + w - 0.3, 0), (u + w - 0.3, 38), (u + 0.3, 38))]
            xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
            for y in range(int(min(ys)), int(max(ys)) + 1):
                for x in range(int(min(xs)), int(max(xs)) + 1):
                    if tuple(int(c) for c in im[y, x]) in FIRE and [x, y] not in candles:
                        embers.append([x, y])
            g = r.P(u + w / 2, 0.9) if wall == 'A' else r.P(0.9, u + w / 2)
            glows.append(dict(x=int(g[0]), y=int(g[1]), radius=36, color=GLOW_COLOR))
    for pi in r.pinfo:
        if pi['fg']:
            continue
        flames = [e[1] for e in r.emissive[pi['em'][0]:pi['em'][1]] if e[0] == 'flame']
        if flames:
            cx = sum(f[0] for f in flames) / len(flames); cy = sum(f[1] for f in flames) / len(flames)
            glows.append(dict(x=int(round(cx)), y=int(round(cy)) + 2, radius=14, color=GLOW_COLOR))
    return dict(candles=candles, embers=embers, glows=glows)


if __name__ == '__main__':
    room, path = sys.argv[1], os.path.abspath(sys.argv[2])
    r = build(room)
    scene = json.load(open(path))
    scene['lights'] = lights_for(r)
    json.dump(scene, open(path, 'w'), indent=2, ensure_ascii=True)
    l = scene['lights']
    print(room, len(l['candles']), 'flame px', len(l['embers']), 'embers', len(l['glows']), 'glows')
