"""Aldric as a small world-map walker: 16x24 frames, feet on row 22.
Sheet: rows = down, left, right, up; columns = idle, walk 1..4."""
import numpy as np
from PIL import Image

W, H = 16, 24
P = {
    'S': (138, 144, 152), 'L': (196, 202, 208), 's': (78, 82, 92), 'G': (201, 169, 97), 'g': (142, 111, 52),
    'T': (42, 46, 68), 't': (28, 30, 46), 'C': (122, 34, 30), 'c': (70, 18, 16), 'K': (200, 144, 112),
    'B': (46, 32, 24), 'P': (52, 50, 56), 'p': (34, 32, 38), 'D': (18, 16, 20), 'b': (90, 60, 34),
}
OUT = (12, 10, 14)


def canvas():
    return np.full((H, W), '.', dtype='<U1')


def rect(c, x0, y0, x1, y1, ch):
    c[max(0, y0):min(H, y1 + 1), max(0, x0):min(W, x1 + 1)] = ch


def frame(dir_, ph):
    """ph: 0 idle, 1..4 walk; returns char grid"""
    c = canvas()
    bob = 1 if ph in (2, 4) else 0
    sw = {0: 0, 1: 1, 2: 0, 3: -1, 4: 0}[ph]          # leg/arm swing
    y = bob
    if dir_ in ('down', 'up'):
        # cloak behind (down) / in front (up)
        if dir_ == 'down':
            rect(c, 3, 8 + y, 12, 17 + y, 'c')
        # legs
        rect(c, 5, 16 + y, 7, 20 + y - max(0, sw), 'P'); rect(c, 8, 16 + y, 10, 20 + y - max(0, -sw), 'P')
        rect(c, 7, 16 + y, 7, 20 + y, 'p')
        rect(c, 5, 21 + y - max(0, sw), 7, 22 - max(0, sw) + (0 if sw <= 0 else 0), 'B'); rect(c, 8, 21 + y - max(0, -sw), 10, 22 - max(0, -sw), 'B')
        # torso
        rect(c, 4, 8 + y, 11, 15 + y, 'T' if dir_ == 'down' else 'C')
        if dir_ == 'down':
            rect(c, 7, 9 + y, 8, 14 + y, 'G'); rect(c, 5, 10 + y, 10, 10 + y, 'G')
            rect(c, 4, 14 + y, 11, 14 + y, 'b'); rect(c, 7, 14 + y, 8, 14 + y, 'G')
            rect(c, 4, 8 + y, 4, 15 + y, 't')
        else:
            rect(c, 3, 8 + y, 12, 18 + y, 'C'); rect(c, 7, 9 + y, 7, 18 + y, 'c'); rect(c, 10, 10 + y, 10, 18 + y, 'c'); rect(c, 4, 11 + y, 4, 18 + y, 'c')
        # arms
        a1, a2 = (-sw, sw)
        rect(c, 2, 9 + y + a1, 3, 13 + y + a1, 'S'); rect(c, 12, 9 + y + a2, 13, 13 + y + a2, 'S')
        rect(c, 2, 9 + y + a1, 2, 13 + y + a1, 's'); rect(c, 13, 9 + y + a2, 13, 13 + y + a2, 's')
        if dir_ == 'down':
            rect(c, 2, 14 + y + a1, 3, 14 + y + a1, 'K'); rect(c, 12, 14 + y + a2, 13, 14 + y + a2, 'K')
            rect(c, 13, 13 + y + a2, 13, 19 + y + a2, 'L'); rect(c, 12, 14 + y + a2, 14, 14 + y + a2, 'g')    # sword at the side
        # pauldrons
        rect(c, 2, 7 + y, 5, 8 + y, 'L'); rect(c, 10, 7 + y, 13, 8 + y, 'S'); rect(c, 2, 8 + y, 5, 8 + y, 'S')
        # helmet
        rect(c, 5, 1 + y, 10, 6 + y, 'S'); c[1 + y, 5] = '.'; c[1 + y, 10] = '.'
        rect(c, 5, 2 + y, 6, 5 + y, 'L'); rect(c, 10, 2 + y, 10, 6 + y, 's')
        rect(c, 5, 6 + y, 10, 6 + y, 's')
        if dir_ == 'down':
            rect(c, 6, 4 + y, 9, 4 + y, 'D'); rect(c, 7, 5 + y, 8, 5 + y, 'D'); rect(c, 5, 3 + y, 10, 3 + y, 'G')
        else:
            rect(c, 7, 1 + y, 8, 6 + y, 'G')
        rect(c, 7, 0 + y, 8, 0 + y, 'G')
    else:   # facing left; right is the mirror
        rect(c, 8, 8 + y, 12, 18 + y, 'C'); rect(c, 11, 9 + y, 11, 18 + y, 'c'); rect(c, 12, 12 + y, 13, 19 + y, 'c')   # cloak trailing
        lf, lb = sw, -sw
        rect(c, 6 - lf, 16 + y, 7 - lf, 20 + y, 'P'); rect(c, 8 - lb, 16 + y, 9 - lb, 20 + y, 'p')
        rect(c, 5 - lf, 21 + y, 7 - lf, 22, 'B'); rect(c, 7 - lb, 21 + y, 9 - lb, 22, 'B')
        rect(c, 5, 8 + y, 10, 15 + y, 'T'); rect(c, 6, 9 + y, 7, 14 + y, 'G'); rect(c, 5, 14 + y, 10, 14 + y, 'b')
        rect(c, 9, 8 + y, 10, 15 + y, 't')
        rect(c, 7 + sw, 9 + y, 9 + sw, 13 + y, 'S'); rect(c, 7 + sw, 14 + y, 8 + sw, 14 + y, 'K'); rect(c, 9 + sw, 9 + y, 9 + sw, 13 + y, 's')
        rect(c, 7, 7 + y, 10, 8 + y, 'L')
        rect(c, 5, 1 + y, 10, 6 + y, 'S'); c[1 + y, 5] = '.'; c[1 + y, 10] = '.'
        rect(c, 6, 2 + y, 8, 3 + y, 'L'); rect(c, 10, 2 + y, 10, 6 + y, 's'); rect(c, 5, 6 + y, 10, 6 + y, 's')
        rect(c, 5, 4 + y, 7, 4 + y, 'D'); rect(c, 6, 3 + y, 10, 3 + y, 'G'); rect(c, 7, 0 + y, 9, 0 + y, 'G')
        rect(c, 3, 14 + y + sw, 4, 14 + y + sw, 'g'); rect(c, 2, 15 + y + sw, 2, 18 + y + sw, 'L')   # sword point
    return c


def to_rgba(c, flip=False):
    a = np.zeros((H, W, 4), np.uint8)
    for ch, col in P.items():
        a[c == ch] = (*col, 255)
    op = a[..., 3] > 0
    nb = np.zeros_like(op)
    for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        nb |= np.roll(np.roll(op, dy, 0), dx, 1)
    edge = nb & ~op
    a[edge] = (*OUT, 255)
    if flip: a = a[:, ::-1]
    return a


def sheet(path, preview):
    rows = []
    for d in ('down', 'left', 'right', 'up'):
        fr = [to_rgba(frame('left' if d == 'right' else d, ph), flip=(d == 'right')) for ph in range(5)]
        rows.append(np.concatenate(fr, 1))
    s = np.concatenate(rows, 0)
    Image.fromarray(s, 'RGBA').save(path)
    big = Image.fromarray(s, 'RGBA').resize((s.shape[1] * 6, s.shape[0] * 6), Image.NEAREST)
    bg = Image.new('RGBA', big.size, (40, 52, 40, 255)); bg.alpha_composite(big); bg.save(preview)


if __name__ == '__main__':
    sheet('/home/claude/ashford/out/aldric_map_walker.png', '/home/claude/ashford/out/aldric_map_walker_x6.png')
