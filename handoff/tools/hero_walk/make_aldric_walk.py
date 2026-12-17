#!/usr/bin/env python3
"""Walk and idle frames for Aldric (the Knight), drawn at the sprite's own 40x64 scale.

Nothing is resampled, filtered or recoloured: every frame uses only the 17 colours of
godot/assets/heroes/aldric.png.
  s (front) - aldric.png itself, with the legs, cape and body moved pixel by pixel
  n (back)  - the same silhouette with the coif's back, the cape over the back, the boots
  e (side)  - new pixel art in the same palette and outline style (shapes rasterised
              without anti-aliasing, then outlined)
  w         - the e frames mirrored

The walk cycle is 4 frames: contact, passing (a foot lifted), contact, passing (the
other foot), with a 1 px body bob and the cape swinging.

usage: python3 make_aldric_walk.py [--preview out.png]
writes godot/assets/heroes/aldric_walk/{idle,walk}_{dir}[_{i}].png
"""
from __future__ import annotations

import argparse
import math
import os
import sys

from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
SRC = os.path.join(ROOT, "godot", "assets", "heroes", "aldric.png")
OUT = os.path.join(ROOT, "godot", "assets", "heroes", "aldric_walk")
W, H = 40, 64

PAL = {
    "a": "#0e0c0b", "b": "#6a625a", "c": "#8e5a48", "d": "#c9a58a", "e": "#5e554c",
    "f": "#9e7a62", "g": "#9a958c", "h": "#6e6a64", "i": "#d8d4cc", "j": "#c9a961",
    "k": "#857f75", "l": "#625c54", "m": "#4a4641", "n": "#3e1e1a", "o": "#5a2a24",
    "p": "#3b2e24", "q": "#a8a39a",
}
RGB = {k: tuple(int(v[i:i + 2], 16) for i in (1, 3, 5)) for k, v in PAL.items()}
KEY = {v: k for k, v in RGB.items()}

Grid = list  # list[list[str]], "." = transparent


# --- grid helpers ------------------------------------------------------------

def load(path: str) -> Grid:
    im = Image.open(path).convert("RGBA")
    assert im.size == (W, H), im.size
    g = [["."] * W for _ in range(H)]
    for y in range(H):
        for x in range(W):
            p = im.getpixel((x, y))
            if p[3] == 0:
                continue
            if p[:3] not in KEY:
                sys.exit("unknown colour %s at %d,%d" % (p, x, y))
            g[y][x] = KEY[p[:3]]
    return g


def save(g: Grid, path: str) -> None:
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    for y in range(H):
        for x in range(W):
            if g[y][x] != ".":
                im.putpixel((x, y), RGB[g[y][x]] + (255,))
    im.save(path)


def copy(g: Grid) -> Grid:
    return [row[:] for row in g]


def mirror(g: Grid) -> Grid:
    return [row[::-1] for row in g]


def drop_row(g: Grid, row: int) -> Grid:
    """Removes `row` and adds a blank row on top: everything above it moves down 1 px."""
    out = copy(g)
    del out[row]
    out.insert(0, ["."] * W)
    return out


def lift_columns(g: Grid, c0: int, c1: int, cut: int, k: int, keep_above: int = -1) -> Grid:
    """Columns c0..c1: removes k rows at `cut` and moves what was below up by k (a leg
    bending as its foot leaves the ground). Rows above keep_above are not written
    (something in front hides the leg there)."""
    out = copy(g)
    for x in range(c0, c1 + 1):
        col = [g[y][x] for y in range(H)]
        new = col[:cut] + col[cut + k:] + ["."] * k
        for y in range(max(cut, keep_above), H):
            out[y][x] = new[y]
    return out


def shift_span(g: Grid, rows: range, c0: int, c1: int, dx: int) -> Grid:
    """Moves the pixels of columns c0..c1 sideways by dx on the given rows; the column
    that is left behind keeps its old pixel (cloth stretching rather than a hole)."""
    out = copy(g)
    for y in rows:
        src = g[y]
        for x in range(c0, c1 + 1):
            sx = x - dx
            if c0 <= sx <= c1:
                out[y][x] = src[sx]
            elif not (0 <= sx < W):
                out[y][x] = "."
    return out


def outside(g: Grid) -> set:
    """Transparent pixels reachable from the canvas border."""
    seen = set()
    stack = [(x, y) for x in range(W) for y in (0, H - 1)] + [(x, y) for y in range(H) for x in (0, W - 1)]
    while stack:
        x, y = stack.pop()
        if (x, y) in seen or not (0 <= x < W and 0 <= y < H) or g[y][x] != ".":
            continue
        seen.add((x, y))
        stack += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
    return seen


# --- front (s) ----------------------------------------------------------------

L_LEG = (12, 18)
R_LEG = (21, 27)
L_CAPE = (0, 13)
R_CAPE = (27, 39)


def front_frame(base: Grid, step: int) -> Grid:
    """step 0: contact (down 1, cape left), 1: left foot up, 2: contact (cape right),
    3: right foot up."""
    g = copy(base)
    if step in (0, 2):
        dx = -1 if step == 0 else 1
        g = shift_span(g, range(52, 59), *L_CAPE, dx)
        g = shift_span(g, range(52, 59), *R_CAPE, dx)
        g = drop_row(g, 52)
    else:
        c0, c1 = L_LEG if step == 1 else R_LEG
        g = lift_columns(g, c0, c1, 50, 2)
    return g


# --- back (n) -----------------------------------------------------------------

def cape_key(x: int, y: int) -> str:
    if y >= 56:
        return "n"
    if x <= 8 or x >= 30:
        return "n"
    if y >= 26 and x in (13, 19, 25):
        return "n"
    if y >= 40 and x in (16, 22):
        return "n"
    return "o"


def back_base(front: Grid) -> Grid:
    g = copy(front)
    out = outside(g)
    # the back of the mail coif
    for y in range(2, 14):
        for x in range(14, 26):
            if g[y][x] != "." and (x, y) not in out and not _edge(g, x, y, out):
                g[y][x] = "e" if (x >= 24 or y >= 12) else "b"
    # the cape collar and the cape between and below the pauldrons
    for y in range(14, 58):
        for x in range(W):
            if g[y][x] == "." or _edge(g, x, y, out):
                continue
            pauldron = y <= 21 and (x <= 14 or x >= 25)
            if pauldron:
                continue
            g[y][x] = "n" if y <= 15 else cape_key(x, y)
    # the boots under the hem; the sword is in front of him, out of sight
    for y in range(58, H):
        for x in (19, 20):
            g[y][x] = "a" if y <= 60 else "."
    return g


def _edge(g: Grid, x: int, y: int, out: set) -> bool:
    if g[y][x] != "a":
        return False
    return any((x + dx, y + dy) in out for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))


def back_frame(base: Grid, step: int) -> Grid:
    g = copy(base)
    if step in (0, 2):
        dx = -1 if step == 0 else 1
        g = shift_span(g, range(50, 59), 0, W - 1, dx)
        # the boots stay planted under the swinging hem
        for y in range(59, H):
            g[y] = base[y][:]
        g = drop_row(g, 52)
    else:
        c0, c1 = L_LEG if step == 1 else R_LEG
        g = lift_columns(g, c0 + 1, c1 - 1, 58, 2, keep_above=58)
        for y in range(58, H):
            for x in range(c0 + 1, c1):
                if g[y][x] == "." and base[y][x] != "." and y <= 59:
                    g[y][x] = "a"
    return g


# --- side (e) -----------------------------------------------------------------
# Drawn as flat shapes (no anti-aliasing), shaded by column, each outlined in "a",
# then stacked back to front, like the hand-drawn front sprite.

class Canvas:
    def __init__(self) -> None:
        self.g: Grid = [["."] * W for _ in range(H)]

    def put(self, layer: dict, outline: bool = True) -> None:
        if outline:
            for (x, y) in list(layer):
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    p = (x + dx, y + dy)
                    if p not in layer and 0 <= p[0] < W and 0 <= p[1] < H:
                        self.g[p[1]][p[0]] = "a"
        for (x, y), k in layer.items():
            if 0 <= x < W and 0 <= y < H:
                self.g[y][x] = k


def raster(points: list, offset=(0, 0)) -> set:
    im = Image.new("L", (W, H), 0)
    ImageDraw.Draw(im).polygon([(px + offset[0], py + offset[1]) for px, py in points], fill=1)
    return {(x, y) for y in range(H) for x in range(W) if im.getpixel((x, y))}


def ellipse(cx: float, cy: float, rx: float, ry: float) -> set:
    return {(x, y) for y in range(H) for x in range(W)
            if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1.0}


def shade_x(px: set, light: str, mid: str, dark: str, a: float = 0.3, b: float = 0.75) -> dict:
    """Light from the upper left: the left of a shape is lit, its right side in shade."""
    out = {}
    rows: dict = {}
    for x, y in px:
        rows.setdefault(y, []).append(x)
    for y, xs in rows.items():
        lo, hi = min(xs), max(xs)
        span = max(1, hi - lo)
        for x in xs:
            t = (x - lo) / span
            out[(x, y)] = light if t < a else (mid if t < b else dark)
    return out


def limb(p0, p1, w0: float, w1: float) -> list:
    dx, dy = p1[0] - p0[0], p1[1] - p0[1]
    n = math.hypot(dx, dy) or 1.0
    nx, ny = -dy / n, dx / n
    return [(p0[0] + nx * w0 / 2, p0[1] + ny * w0 / 2), (p1[0] + nx * w1 / 2, p1[1] + ny * w1 / 2),
            (p1[0] - nx * w1 / 2, p1[1] - ny * w1 / 2), (p0[0] - nx * w0 / 2, p0[1] - ny * w0 / 2)]


def leg(c: Canvas, hip, knee, ankle, near: bool, toe_down: bool = False) -> None:
    light, mid, dark = ("g", "h", "l") if near else ("h", "l", "m")
    thigh = raster(limb(hip, knee, 6.0, 5.0)) | ellipse(knee[0], knee[1], 2.6, 2.6)
    shin = raster(limb(knee, ankle, 5.0, 4.0))
    ax, ay = ankle
    if toe_down:  # heel up, pushing off
        foot = raster([(ax - 2, ay - 2), (ax + 2, ay - 2), (ax + 5, ay + 2), (ax + 4, ay + 3), (ax, ay + 2), (ax - 2, ay)])
    else:
        foot = raster([(ax - 2, ay - 1), (ax + 2, ay - 1), (ax + 5, ay + 1), (ax + 5, ay + 3), (ax - 2, ay + 3)])
    body = shade_x(thigh | shin, light, mid, dark)
    # the knee cop and a band at the shin, like the front sprite's "g" knee rows
    for (x, y) in list(body):
        if abs(y - knee[1]) <= 1:
            body[(x, y)] = "g" if near else "h"
    for p in foot:
        body[p] = "m" if near else "p"
    c.put(body)


def side_frame(step: int, idle: bool = False) -> Grid:
    """step 0: contact, near leg forward; 1: passing, far foot up; 2: contact, far leg
    forward; 3: passing, near foot up. Ground: soles on row 60, outline row 61."""
    c = Canvas()
    bob = 0 if (idle or step in (1, 3)) else 1
    sway = {0: -2, 1: -1, 2: -2, 3: -1}.get(step, 0) if not idle else 0
    hip_y = 44 + bob

    # cape behind everything: from the shoulder, down the back, hem flaring behind
    cape = raster([(13, 14 + bob), (18, 15 + bob), (17, 30 + bob), (18, 44 + bob), (17, 56), (14, 58),
                   (4 + sway, 58), (5 + sway, 50), (8, 38 + bob), (10, 24 + bob)])
    cl = {}
    for (x, y) in cape:
        rel = x - (4 + sway)
        cl[(x, y)] = "n" if (rel <= 0 or y >= 56 or x >= 15 or (y > 30 and rel in (4, 8))) else "o"
    c.put(cl)

    # legs (far first)
    if idle:
        far = ((19, hip_y), (18, 51), (17, 57), False)
        near = ((21, hip_y), (21, 51), (21, 57), False)
        legs = [(far, False), (near, True)]
    else:
        fwd = ((21, hip_y), (24, 51), (26, 57), False)
        back = ((19, hip_y), (17, 51), (13, 56), True)
        stand = ((20, hip_y), (21, 51), (20, 57), False)
        swing = ((20, hip_y), (23, 50), (18, 54), True)
        if step == 0:
            legs = [(back, False), (fwd, True)]
        elif step == 1:
            legs = [(swing, False), (stand, True)]
        elif step == 2:
            legs = [(fwd, False), (back, True)]
        else:
            legs = [(stand, False), (swing, True)]
    for (hp, kn, an, toe), near_leg in legs:
        leg(c, hp, kn, an, near_leg, toe)

    o = bob
    # tassets: the plate skirt over the hips
    tas = raster([(14, 37 + o), (26, 37 + o), (27, 45 + o), (13, 45 + o)])
    tl = shade_x(tas, "k", "h", "l")
    for (x, y) in tl:
        if y == 41 + o:
            tl[(x, y)] = "g"
    c.put(tl)

    # torso: back plate on the left, breastplate bulging to the right
    torso = raster([(14, 16 + o), (24, 16 + o), (27, 24 + o), (27, 31 + o), (25, 36 + o), (14, 36 + o), (13, 26 + o)])
    tt = shade_x(torso, "g", "h", "m", 0.25, 0.8)
    c.put(tt)
    belt = {(x, y): ("p" if y == 35 + o else "p") for x in range(14, 27) for y in (35 + o, 36 + o)}
    for x in (20, 21):
        belt[(x, 35 + o)] = "j"
    c.put(belt)

    # the sword, carried point down in front of him
    sw = {}
    for y in range(39 + o, 57 + o):
        sw[(27, y)] = "i"
        sw[(28, y)] = "q"
    sw[(27, 57 + o)] = "i"
    for y in range(32 + o, 38 + o):
        sw[(27, y)] = "p"
        sw[(28, y)] = "p"
    for x in range(24, 32):
        sw[(x, 38 + o)] = "g"
    sw[(24, 38 + o)] = "j"
    sw[(31, 38 + o)] = "j"
    sw[(27, 31 + o)] = "j"
    sw[(28, 31 + o)] = "j"
    c.put(sw)

    # the arm: upper arm down from the pauldron, forearm forward to the hilt
    arm = raster(limb((18, 21 + o), (19, 29 + o), 5.0, 4.5)) | raster(limb((19, 29 + o), (25, 33 + o), 4.5, 4.0)) \
        | ellipse(19, 29.5 + o, 2.4, 2.4)
    al = shade_x(arm, "k", "h", "l")
    c.put(al)
    hand = raster([(24, 31 + o), (29, 31 + o), (30, 36 + o), (24, 36 + o)])
    c.put({p: ("l" if p[0] < 27 else "m") for p in hand})

    # pauldron: a dome over the shoulder, gold-trimmed
    pa = ellipse(18.5, 18.5 + o, 6.6, 5.2)
    pl = shade_x(pa, "g", "g", "h", 0.4, 0.8)
    ys = [y for _, y in pa]
    bottom = max(ys)
    for (x, y) in list(pl):
        if y == bottom or (x, y + 1) not in pa:
            pl[(x, y)] = "j"
    for p in ((15, 15 + o), (16, 15 + o), (14, 16 + o), (15, 16 + o)):
        if p in pl:
            pl[p] = "i"
    c.put(pl)

    # head: coif, face looking right, the beard of the front sprite
    head = [
        (1, 17, "aaaaa"),
        (2, 15, "aabbbbbaa"),
        (3, 14, "abbbbbbbbba"),
        (4, 13, "abbbbbbbbbbba"),
        (5, 13, "abbbbbbbbddddda"),
        (6, 13, "abbbbbbbbdeeeda"),
        (7, 13, "abbbbbbbbddadda"),
        (8, 13, "abbbbbbbbdddddda"),
        (9, 13, "abbbbbbbbddddfa"),
        (10, 13, "abbbbbbbeeeeeeea"),
        (11, 13, "abbbbbbeeeeeaaea"),
        (12, 13, "abbbbbbeeeeeeeea"),
        (13, 14, "abbbbeeeeeeeea"),
        (14, 16, "aaaeeeeeeea"),
        (15, 19, "aaaaaaa"),
    ]
    for y, x0, s in head:
        for i, ch in enumerate(s):
            if ch != ".":
                c.g[y + o][x0 + i] = ch
    return c.g


# --- main ---------------------------------------------------------------------

def frames() -> dict:
    front = load(SRC)
    back = back_base(front)
    side = {"idle": side_frame(0, idle=True), "walk": [side_frame(i) for i in range(4)]}
    return {
        "idle_n": back,
        "idle_e": side["idle"],
        "idle_w": mirror(side["idle"]),
        **{"walk_s_%d" % i: front_frame(front, i) for i in range(4)},
        **{"walk_n_%d" % i: back_frame(back, i) for i in range(4)},
        **{"walk_e_%d" % i: side["walk"][i] for i in range(4)},
        **{"walk_w_%d" % i: mirror(side["walk"][i]) for i in range(4)},
    }


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--preview", help="also write an 8x contact sheet here")
    args = ap.parse_args()
    os.makedirs(OUT, exist_ok=True)
    fr = frames()
    for name, g in fr.items():
        save(g, os.path.join(OUT, name + ".png"))
    print("wrote %d frames to %s" % (len(fr), OUT))
    if args.preview:
        order = ["idle_e", "walk_e_0", "walk_e_1", "walk_e_2", "walk_e_3",
                 "idle_n", "walk_n_0", "walk_n_1", "walk_n_2", "walk_n_3",
                 None, "walk_s_0", "walk_s_1", "walk_s_2", "walk_s_3"]
        sheet = Image.new("RGBA", (W * 5 + 4 * 2, H * 3 + 2 * 2), (40, 44, 52, 255))
        front = load(SRC)
        for i, name in enumerate(order):
            g = front if name is None else fr[name]
            tmp = os.path.join(OUT, "_tmp.png")
            save(g, tmp)
            im = Image.open(tmp)
            sheet.alpha_composite(im, ((i % 5) * (W + 2), (i // 5) * (H + 2)))
            os.remove(tmp)
        sheet.resize((sheet.width * 8, sheet.height * 8), Image.NEAREST).save(args.preview)
        print("preview", args.preview)


if __name__ == "__main__":
    main()
