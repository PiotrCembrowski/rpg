"""Ashford's interiors: every building on the town map that can be entered.

    python3 ashford.py <room> <outdir> [--preview out.png]
    python3 ashford.py all ../../assets/scenes          # writes ashford_<room>/ for each

Rooms: town_hall, cobb_house, hollin_house, merchant, inn, hut, chapel.

Built with iso.py / kit.py like the Morlaine House rooms. People are drawn by
person() (flat colours, 1 px dark outline, light from the left, like the hero
sprites) and named npc_<who>: the game makes props with that prefix talkable.
Each room's front-left edge leads back out to the town (ashford_town); the
chapel's front leads to the chapel square and its side door to the town.
The flickering-light data (`lights`) is written straight into scene.json.
"""
import json, math, os, sys

import numpy as np
from PIL import Image, ImageDraw

from kit import *
import lights as L

OUTLINE = (14, 12, 11)
TOWN = 'ashford_town'


# ---------------------------------------------------------------- people
def _shade(c, f=0.72):
    return sh(c, f)


def person(r, x, y, name, skin='#C8A07E', coat='#5A4632', legs='#2E2620', hair='#3A2A1C', hat=None,
           apron=None, skirt=False, hunch=0, beard=None, scale=1.0, hold=None, facing='S'):
    """A townsperson standing at grid (x, y). hold: 'lantern' | 'cane' | 'mug' | 'ledger' | 'spade' | None."""
    def f():
        im = Image.new('RGBA', (32, 64), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
        def rect(x0, y0, x1, y1, c): d.rectangle((x0, y0, x1, y1), fill=hx(c) if isinstance(c, str) else c)
        h = hunch
        # legs / skirt
        if skirt:
            d.polygon([(10, 59), (22, 59), (20, 36), (12, 36)], fill=hx(coat))
            d.polygon([(18, 59), (22, 59), (20, 36), (17, 36)], fill=_shade(coat))
            rect(11, 59, 15, 60, legs); rect(17, 59, 21, 60, _shade(legs))
        else:
            rect(12, 46, 15, 58, legs); rect(17, 46, 20, 58, _shade(legs))
            rect(11, 57, 15, 60, '#241C16'); rect(17, 57, 21, 60, _shade('#241C16'))
        # torso (leans forward with hunch)
        d.polygon([(11 + h // 2, 30 + h), (21 + h // 2, 30 + h), (21, 47), (11, 47)], fill=hx(coat))
        d.polygon([(18 + h // 2, 30 + h), (21 + h // 2, 30 + h), (21, 47), (18, 47)], fill=_shade(coat))
        if not skirt: rect(11, 44, 21, 45, '#2A1E16')
        if apron:
            rect(13, 36 + h // 2, 19, 54 if skirt else 50, apron); rect(17, 36 + h // 2, 19, 54 if skirt else 50, _shade(apron, 0.85))
        # arms
        ax = h // 2
        rect(9 + ax, 31 + h, 10 + ax, 44, coat); rect(9 + ax, 45, 10 + ax, 46, skin)
        if hold == 'lantern':
            rect(22 + ax, 31 + h, 23 + ax, 38, _shade(coat)); rect(24 + ax, 37, 25 + ax, 38, _shade(skin))
            rect(24 + ax, 39, 25 + ax, 40, '#2A231D'); rect(23 + ax, 41, 26 + ax, 46, '#3A3028'); rect(24 + ax, 42, 25 + ax, 45, '#F0D080')
        elif hold == 'mug':
            rect(22 + ax, 31 + h, 23 + ax, 40, _shade(coat)); rect(22 + ax, 39, 25 + ax, 43, '#7A5A36'); rect(22 + ax, 39, 25 + ax, 39, '#E8D8B0')
        elif hold == 'ledger':
            rect(22 + ax, 31 + h, 23 + ax, 38, _shade(coat)); rect(19 + ax, 36, 25 + ax, 41, '#5A2028'); rect(19 + ax, 36, 25 + ax, 36, '#C8B890')
        elif hold == 'cane':
            rect(22 + ax, 31 + h, 23 + ax, 42, _shade(coat)); d.line((25 + ax, 42, 25, 60), fill=hx('#5A4028')); rect(23 + ax, 42, 25 + ax, 43, _shade(skin))
        elif hold == 'spade':
            rect(22 + ax, 31 + h, 23 + ax, 42, _shade(coat)); d.line((25, 24, 25, 54), fill=hx('#5A4028'))
            d.polygon([(23, 54), (27, 54), (27, 60), (25, 61), (23, 60)], fill=hx('#6E6A64'))
            rect(23, 42, 25, 43, _shade(skin))
        else:
            rect(22 + ax, 31 + h, 23 + ax, 44, _shade(coat)); rect(22 + ax, 45, 23 + ax, 46, _shade(skin))
        # head
        hx0 = 12 + h
        rect(15 + h // 2, 28 + h, 17 + h // 2, 30 + h, _shade(skin, 0.85))
        d.ellipse((hx0, 18 + h, hx0 + 8, 28 + h), fill=hx(skin))
        d.rectangle((hx0 + 6, 20 + h, hx0 + 7, 26 + h), fill=_shade(skin, 0.82))
        if facing == 'S':
            d.point((hx0 + 2, 23 + h), fill=hx('#1A1410')); d.point((hx0 + 5, 23 + h), fill=hx('#1A1410'))
        # hair
        d.chord((hx0 - 1, 16 + h, hx0 + 9, 26 + h), 180, 360, fill=hx(hair))
        rect(hx0 - 1, 21 + h, hx0, 25 + h, hair); rect(hx0 + 8, 21 + h, hx0 + 9, 25 + h, _shade(hair))
        if skirt and not hat:
            rect(hx0 - 1, 25 + h, hx0, 33 + h, hair); rect(hx0 + 8, 25 + h, hx0 + 9, 33 + h, _shade(hair))
        if beard:
            d.polygon([(hx0 + 1, 25 + h), (hx0 + 7, 25 + h), (hx0 + 6, 31 + h), (hx0 + 4, 32 + h), (hx0 + 2, 31 + h)], fill=hx(beard))
        if hat == 'cap':
            d.chord((hx0 - 1, 15 + h, hx0 + 9, 25 + h), 180, 360, fill=hx('#4A3A2A')); rect(hx0 - 2, 20 + h, hx0 + 10, 20 + h, '#3A2C20')
        elif hat == 'brim':
            rect(hx0 + 1, 13 + h, hx0 + 7, 19 + h, '#2A2420'); rect(hx0 - 3, 19 + h, hx0 + 11, 20 + h, '#2A2420')
            rect(hx0 + 1, 17 + h, hx0 + 7, 17 + h, '#6E2A2A')
        elif hat == 'hood':
            d.polygon([(hx0 - 2, 31 + h), (hx0 - 2, 20 + h), (hx0 + 4, 14 + h), (hx0 + 10, 20 + h), (hx0 + 10, 31 + h), (hx0 + 8, 31 + h),
                       (hx0 + 8, 21 + h), (hx0 + 4, 18 + h), (hx0, 21 + h), (hx0, 31 + h)], fill=hx(coat))
        elif hat == 'coif':
            d.chord((hx0 - 1, 16 + h, hx0 + 9, 26 + h), 180, 360, fill=hx('#D8D0B8')); rect(hx0 - 1, 21 + h, hx0, 27 + h, '#D8D0B8')
            rect(hx0 + 8, 21 + h, hx0 + 9, 27 + h, _shade('#D8D0B8'))
        if scale != 1.0:
            w2, h2 = int(32 * scale), int(64 * scale)
            small = im.resize((w2, h2), Image.NEAREST); im = Image.new('RGBA', (32, 64), (0, 0, 0, 0))
            im.paste(small, (16 - w2 // 2, 60 - int(60 * scale)))
        # outline
        a = np.array(im); m = a[..., 3] > 0
        g = np.zeros_like(m)
        g[1:] |= m[:-1]; g[:-1] |= m[1:]; g[:, 1:] |= m[:, :-1]; g[:, :-1] |= m[:, 1:]
        edge = g & ~m
        a[edge] = (*OUTLINE, 255)
        out = Image.fromarray(a, 'RGBA')
        px, py = r.P(x, y, 0); px, py = int(px), int(py)
        r.d.ellipse((px - 9, py - 3, px + 9, py + 3), fill=hx('#0A0908'))
        r.im.paste(out, (px - 16, py - 60), out); r.d = ImageDraw.Draw(r.im)
        if hold == 'lantern':
            r.emissive.append(('glow', px + 9 + hunch // 2, py - 17, '#F0D080')); r.emissive.append(('glow', px + 9 + hunch // 2, py - 16, '#F0D080'))
            r.light((px + 9, py - 16), 70, 0.35, 'warm')
        r.foot(x - 0.25, y - 0.25, 0.5, 0.5)
    r.prop(x + y, f, name=f'npc_{name}')


# ---------------------------------------------------------------- furniture
def bed(r, x, y, w=1.2, d=2.2, blanket='#5A2028', name=None):
    def f():
        r.box(x, y, w, d, 10, '#4A3220')
        r.box(x + 0.05, y + 0.35, w - 0.1, d - 0.4, 4, blanket, z=10)
        r.box(x + 0.15, y + 0.05, w - 0.3, 0.35, 5, '#D8D0B8', z=10)
        r.box(x, y, w, 0.12, 22, '#3B2A1C')
    r.prop(x + y + w / 2 + d / 2, f, name=name or f'bed_{x}_{y}')


def barrel(r, x, y, name=None, col='#6B4A2E'):
    def f():
        px, py = r.P(x + 0.4, y + 0.4, 0); px, py = int(px), int(py)
        r.d.rectangle((px - 7, py - 18, px + 7, py - 2), fill=hx(col))
        r.d.rectangle((px + 2, py - 18, px + 7, py - 2), fill=sh(col, 0.65))
        r.d.ellipse((px - 7, py - 5, px + 7, py + 1), fill=hx(col)); r.d.ellipse((px - 7, py - 21, px + 7, py - 15), fill=sh(col, 1.15))
        for yy in (py - 14, py - 6): r.d.line((px - 7, yy, px + 7, yy), fill=hx('#3A3632'))
        r.d.ellipse((px - 5, py - 20, px + 5, py - 16), outline=sh(col, 0.6))
        r.foot(x, y, 0.8, 0.8)
    r.prop(x + y + 0.8, f, name=name or f'barrel_{x}_{y}')


def crate(r, x, y, s=0.8, h=14, col='#7A5A36', z=0, name=None):
    def f():
        r.box(x, y, s, s, h, col, z=z)
        a = r.P(x, y + s, z); b = r.P(x + s, y + s, z + h); r.d.line((a, b), fill=sh(col, 0.45))
        a = r.P(x + s, y, z); b = r.P(x + s, y + s, z + h); r.d.line((a, b), fill=sh(col, 0.35))
    r.prop(x + y + s, f, name=name or f'crate_{x}_{y}_{z}')


def jar_shelf(r, wall, u, w, h=90, depth=0.6, col='#3B2A1C', jars=('#4A6A4A', '#8E6F34', '#6E2A2A', '#A8A090', '#3A4A5E', '#C8B890')):
    def f():
        if wall == 'B': r.box(0, u, depth, w, h, col)
        else: r.box(u, 0, w, depth, h, col)
        for zz in range(8, h - 4, 16):
            k = 0.15
            while k < w - 0.2:
                uu = u + k
                x, y = r.P(depth, uu, zz) if wall == 'B' else r.P(uu, depth, zz)
                c = r.rng.choice(jars); hh = r.rng.randint(5, 9); ww = r.rng.choice((2, 3, 3, 4))
                if r.rng.random() < 0.85:
                    r.d.rectangle((x - ww // 2, y - hh, x + ww - ww // 2, y), fill=sh(c, 0.9 if wall == 'A' else 0.75))
                    r.d.point((x - ww // 2, y - hh + 1), fill=sh(c, 1.4))
                k += 0.28 + r.rng.random() * 0.12
            a = r.P(depth, u, zz - 1) if wall == 'B' else r.P(u, depth, zz - 1)
            b = r.P(depth, u + w, zz - 1) if wall == 'B' else r.P(u + w, depth, zz - 1)
            r.d.line((a, b), fill=sh(col, 0.5))
    r.prop((0 if wall == 'A' else u) + 0.1, f, name=f'shelf_{wall}_{u}', occlude=False)


def pew(r, x, y, w=3.0, name=None):
    def f():
        r.box(x, y, w, 0.55, 10, '#4A3220')
        r.box(x, y + 0.45, w, 0.12, 22, '#3B2A1C')
    r.prop(x + y + w / 2 + 0.6, f, name=name or f'pew_{x}_{y}')


def banner(r, wall, u, z=40, w=0.9, hgt=46, col='#6E1E24', sign='#C9A961'):
    fct = 0.82 if wall == 'A' else 1.0
    r.wpoly(wall, [(u - 0.1, z + hgt), (u + w + 0.1, z + hgt), (u + w + 0.1, z + hgt + 3), (u - 0.1, z + hgt + 3)], sh('#5A4028', fct))
    r.wpoly(wall, [(u, z + 8), (u + w / 2, z), (u + w, z + 8), (u + w, z + hgt), (u, z + hgt)], sh(col, fct))
    r.wpoly(wall, [(u + w * 0.35, z + hgt * 0.35), (u + w * 0.65, z + hgt * 0.35), (u + w * 0.65, z + hgt * 0.7), (u + w * 0.35, z + hgt * 0.7)], sh(sign, fct))
    r.d.line((r.wpt(wall, u + w / 2, z + hgt * 0.3), r.wpt(wall, u + w / 2, z + hgt * 0.75)), fill=sh(sign, fct * 0.7))


def boards(r, wall, u, w, z0, hgt):
    """Planks nailed across a window."""
    fct = 0.82 if wall == 'A' else 1.0
    for k, zz in enumerate(range(int(z0) + 6, int(z0 + hgt), 14)):
        tilt = 4 if k % 2 else -4
        r.wpoly(wall, [(u - 0.25, zz), (u + w + 0.25, zz + tilt), (u + w + 0.25, zz + tilt + 6), (u - 0.25, zz + 6)], sh('#6B4A2E', fct))
        r.d.point(r.wpt(wall, u - 0.1, zz + 3), fill=hx('#9A958C')); r.d.point(r.wpt(wall, u + w + 0.1, zz + tilt + 3), fill=hx('#9A958C'))


def edge_out(r, id, to, label, at=0.5):
    """Exit along the front-left edge (toward the viewer), centred at gx = nx*at."""
    c = r.nx * at
    r.exit(id, to, c - 1.1, r.ny - 0.6, c + 1.1, r.ny, (c, r.ny - 1.4), label)


def door_out(r, wall, u, w, id, to, label):
    if wall == 'A': r.exit(id, to, u, 0.35, u + w, 1.0, (u + w / 2, 1.6), label)
    else: r.exit(id, to, 0.35, u, 1.0, u + w, (1.6, u + w / 2), label)


def threshold(r, at=0.5, col='#3A2C20'):
    """Doormat on the front edge where the street door is."""
    c = r.nx * at
    rug(r, c - 0.9, r.ny - 1.2, c + 0.9, r.ny - 0.05, col, '#5A4A36')


# ---------------------------------------------------------------- rooms
def town_hall():
    meta = dict(id='ashford_town_hall', name='Ashford Town Hall', subtitle='Ashford · Night')
    r = Room(14, 11, wall_h=128, seed=21, oy=150)
    r.floor('stone', '#6A665F', '#3A3632')
    r.walls('#6E6A64', lower='#4A3220', lower_h=34, kind='stone', trim='#2A1C14', accent='#3A3632')
    r.window('B', 1.6, w=1.4, z0=40, hgt=56); r.window('B', 5.6, w=1.4, z0=40, hgt=56)
    banner(r, 'A', 1.2); banner(r, 'A', 3.2, col='#2E3A5A')
    r.portrait('A', 5.2, 54, w=1.8, hgt=44, face='#C0A088', bg='#1E2230')
    # the town map pinned on the wall
    def town_map():
        r.wpoly('A', [(7.9, 44), (10.3, 44), (10.3, 88), (7.9, 88)], sh('#C8B890', 0.82))
        for (a, b, c_) in [(8.1, 60, 10.1), (8.1, 74, 9.4)]: r.d.line((r.wpt('A', a, b), r.wpt('A', c_, b + 3)), fill=hx('#7A5A36'))
        r.d.line((r.wpt('A', 9.0, 46), r.wpt('A', 9.3, 86)), fill=hx('#3A5A8A'))
        for (uu, zz, c_) in [(8.5, 80, '#6E2A2A'), (9.6, 52, '#2E4A3A'), (9.9, 66, '#6E2A2A'), (8.4, 54, '#2E4A3A')]:
            p = r.wpt('A', uu, zz); r.d.rectangle((p[0] - 1, p[1] - 1, p[0] + 1, p[1] + 1), fill=hx(c_))
    r.prop(0.05, town_map, name='town_map', occlude=False)
    r.fireplace('A', 11.0, w=2.0)
    rug(r, 3.6, 3.6, 10.6, 8.4, '#3A2230', '#8E6F34')
    table(r, 4.6, 5.0, 5.0, 1.6, h=22, top='#4A3220')
    for gx in (5.0, 6.4, 7.8):
        chair(r, gx, 4.3, '+y'); chair(r, gx + 0.4, 6.8, '-y')
    def high_chair():
        r.box(9.9, 5.5, 0.7, 0.7, 12, '#6E2A34', left='#4A3220', right='#4A3220'); r.box(10.48, 5.5, 0.14, 0.7, 34, '#4A3220', z=12)
    r.prop(9.9 + 5.5 + 0.7, high_chair, name='reeve_chair')
    def ledger():
        px, py = r.P(6.0, 5.7, 22); r.d.polygon([(px - 7, py - 1), (px, py - 4), (px + 7, py - 1), (px, py + 2)], fill=hx('#D8D0B8'))
        r.d.line((px, py - 4, px, py + 2), fill=hx('#8C8272')); r.candle(px + 16, py + 2, 7); r.candle(px + 40, py + 14, 6)
        bx, by = r.P(8.4, 5.4, 22); r.d.rectangle((bx - 3, by - 6, bx + 1, by), fill=hx('#C9A961')); r.d.point((bx - 1, by - 7), fill=hx('#F0D080'))
        r.foot(4.6, 5.0, 5.0, 1.6)
    r.prop(4.6 + 5.0 + 3.5, ledger, name='table_items')
    def chest():
        r.box(12.0, 7.6, 1.2, 0.8, 14, '#4A3220'); r.box(12.0, 7.6, 1.2, 0.8, 4, '#3A2C20', z=14)
        p = r.P(12.6, 8.4, 9); r.d.rectangle((p[0] - 1, p[1] - 2, p[0] + 1, p[1] + 1), fill=hx('#C9A961'))
    r.prop(12.0 + 7.6 + 0.8, chest, name='tithe_chest')
    person(r, 10.8, 6.3, 'reeve', coat='#2E3A5A', hair='#8C8780', beard='#8C8780', hold=None)
    person(r, 3.2, 8.6, 'clerk', coat='#4A3A2A', hair='#5A3A22', hat='cap', hold='ledger')
    chandelier(r, 7.0, 5.8, 116, rad=22, arms=10, strength=0.45)
    threshold(r)
    r.draw_props(); r.light(r.P(7, 6), 150, 0.2, 'warm'); r.finish(ambient=0.22)
    r.hot_wall('town_map', 'A', 7.9, 44, 2.4, 44, 'A map of Ashford in the reeve\'s hand. Red pins at the graveyard, the Black Mere and the creek. Green pins where the missing were last seen. The green pins are moving outwards.', at=(9.1, 1.4))
    r.hot_wall('portrait', 'A', 5.2, 54, 1.8, 44, 'Ashford\'s first reeve, Gilbert Voss, who drained the marsh. Some say he drowned what he couldn\'t drain.', at=(6.1, 1.4))
    r.hot_box('ledger', 5.6, 5.3, 1.0, 0.8, 6, 'The town ledger, open at the list of the missing. Eleven names. The ink on the last one is still wet.', z=22, at=(6.0, 4.0))
    r.hot_box('tithe_chest', 12.0, 7.6, 1.2, 0.8, 18, 'The tithe chest. Empty: the reeve paid the gravediggers double, and still they quit.', at=(12.2, 9.2))
    edge_out(r, 'to_town', TOWN, 'Out to Ashford')
    return r, meta


def cobb_house():
    meta = dict(id='ashford_cobb_house', name='The Cobb House', subtitle='Ashford · Night')
    r = Room(10, 9, wall_h=104, seed=22, oy=170)
    r.floor('planks', '#5A4030', '#3A281C')
    r.walls('#6A5A44', lower='#4A3828', lower_h=30, kind='panel', trim='#2A1C14')
    r.window('B', 3.2, w=1.3, z0=34, hgt=44)
    r.fireplace('A', 3.4, w=2.2)
    def pot():
        px, py = r.P(4.5, 0.9, 0); px, py = int(px), int(py)
        r.d.line((px - 9, py - 30, px + 9, py - 30), fill=hx('#2A231D')); r.d.line((px, py - 30, px, py - 20), fill=hx('#2A231D'))
        r.d.ellipse((px - 8, py - 22, px + 8, py - 8), fill=hx('#1E1C1A')); r.d.ellipse((px - 7, py - 22, px + 7, py - 18), fill=hx('#6E5A36'))
    r.prop(0.6, pot, name='pot', occlude=False)
    table(r, 4.2, 4.2, 2.2, 1.3, h=20, top='#5A4030')
    def bowls():
        for (gx, gy) in ((4.8, 4.6), (5.8, 4.9), (5.0, 5.2)):
            px, py = r.P(gx, gy, 20); r.d.ellipse((px - 3, py - 2, px + 3, py + 1), fill=hx('#8C7A5A')); r.d.point((px, py - 1), fill=hx('#4A3828'))
        px, py = r.P(6.0, 4.5, 20); r.candle(px, py, 5)
        r.foot(4.2, 4.2, 2.2, 1.3)
    r.prop(4.2 + 4.2 + 2.5, bowls, name='table_items')
    chair(r, 4.5, 5.8, '-y'); chair(r, 5.6, 3.4, '+y')
    bed(r, 7.6, 0.6, 1.4, 2.4, '#5A2028', name='bed_parents'); bed(r, 0.6, 6.0, 1.1, 1.9, '#3A4A5E', name='bed_children')
    def cradle():
        x, y = 2.0, 3.4
        r.box(x, y, 0.9, 0.6, 8, '#6B4A2E'); r.box(x + 0.05, y + 0.05, 0.8, 0.5, 2, '#D8D0B8', z=8)
        a, b = r.P(x, y + 0.6, 0), r.P(x + 0.9, y + 0.6, 0)
        r.d.arc((a[0] - 2, a[1] - 4, b[0] + 2, b[1] + 6), 0, 180, fill=hx('#4A3220'))
    r.prop(2.0 + 3.4 + 0.6, cradle, name='cradle')
    crate(r, 8.6, 4.0, s=0.8, h=12, name='flour_crate')
    person(r, 2.6, 1.8, 'goodwife', coat='#5A3A4A', apron='#C8B890', skirt=True, hair='#6E4A2A', hat='coif')
    person(r, 3.4, 5.4, 'pip', coat='#4A5A3A', hair='#8E6F34', scale=0.75)
    threshold(r)
    r.draw_props(); r.light(r.P(5, 4.8, 20), 70, 0.3, 'warm'); r.finish(ambient=0.21)
    r.hot_box('cradle', 2.0, 3.4, 0.9, 0.6, 10, 'An empty cradle, still rocking. No one is near it.', at=(2.4, 4.6))
    r.hot_box('bed_parents', 7.6, 0.6, 1.4, 2.4, 22, 'Jory Cobb\'s side of the bed is soaked through, and smells of the mere.', at=(7.2, 3.6))
    r.hot_wall('window', 'B', 3.2, 34, 1.3, 44, 'Wet handprints on the outside of the glass. They are low down, about the height of a kneeling man.', at=(1.4, 3.8))
    r.hot_box('pot', 4.0, 0.4, 1.0, 0.6, 30, 'Eel stew. Nobody has eaten it.', at=(4.5, 1.9))
    edge_out(r, 'to_town', TOWN, 'Out to Ashford')
    return r, meta


def hollin_house():
    meta = dict(id='ashford_hollin_house', name='The Hollin House', subtitle='Ashford · Night')
    r = Room(10, 9, wall_h=104, seed=23, oy=170)
    r.floor('planks', '#4E3A2C', '#33241A')
    r.walls('#4E4A40', lower='#3A3028', lower_h=30, kind='paper', trim='#2A1C14', accent='#5A5448')
    r.window('B', 2.4, w=1.3, z0=34, hgt=44, shaft=False); boards(r, 'B', 2.4, 1.3, 34, 44)
    r.window('A', 5.4, w=1.3, z0=34, hgt=44, shaft=False); boards(r, 'A', 5.4, 1.3, 34, 44)
    def scratches():
        for k in range(5):
            u0 = 7.6 + k * 0.12
            r.d.line((r.wpt('A', u0, 96), r.wpt('A', u0 + 0.2, 62)), fill=hx('#2A2620'))
    r.prop(0.05, scratches, name='scratches', occlude=False)
    r.door('A', 8.0, w=1.3, hgt=64, col='#3B2A1C')
    def trunks():
        r.box(1.0, 1.0, 1.4, 0.8, 14, '#5A3A22'); r.box(1.0, 1.0, 1.4, 0.8, 3, '#3A2C20', z=14)
        r.box(1.2, 1.1, 1.0, 0.6, 10, '#6E4A2A', z=17)
        r.box(2.8, 1.0, 1.0, 0.7, 12, '#4A3A2A')
    r.prop(1.0 + 1.0 + 1.8, trunks, name='trunks')
    def bundles():
        for (gx, gy, c) in ((4.2, 1.2, '#8C7A5A'), (4.9, 1.0, '#6E6A5A'), (4.5, 1.7, '#7A6A4A')):
            px, py = r.P(gx, gy, 0); r.d.ellipse((px - 7, py - 10, px + 7, py + 1), fill=hx(c)); r.d.ellipse((px - 2, py - 12, px + 2, py - 8), fill=sh(c, 0.7))
        r.foot(4.0, 0.8, 1.2, 1.2)
    r.prop(4.0 + 0.8 + 1.2, bundles, name='bundles')
    table(r, 5.4, 4.8, 1.8, 1.2, h=20, top='#4E3A2C')
    def overturned():
        x, y = 4.2, 6.2
        r.box(x, y, 0.5, 0.12, 12, '#5A3E26'); r.box(x, y + 0.12, 0.5, 0.5, 3, '#6E2A34')
    r.prop(4.2 + 6.2 + 0.6, overturned, name='fallen_chair')
    bed(r, 0.6, 5.2, 1.3, 2.2, '#4A4A3A', name='bed')
    barrel(r, 8.6, 6.8, name='water_barrel')
    person(r, 6.6, 3.4, 'hollin', coat='#3A4A3A', hair='#4A3A2A', beard='#4A3A2A', hold='lantern')
    threshold(r)
    r.draw_props(); r.finish(ambient=0.21, moon=0.0)
    r.hot_wall('boarded_window', 'B', 2.4, 34, 1.3, 44, 'Nailed shut from the inside. Between the planks you can see the glass is cracked in a star, from the outside.', at=(1.4, 3.0))
    r.hot_wall('scratches', 'A', 7.6, 62, 0.8, 34, 'Scratches in the plaster above the door, higher than a man could reach. They go through to the lath.', at=(8.6, 1.6))
    r.hot_box('trunks', 1.0, 1.0, 2.8, 0.8, 24, 'Everything the Hollins own, packed for the road. A child\'s doll is tied to the top so it won\'t be forgotten.', at=(2.4, 2.6))
    r.hot_box('fallen_chair', 4.2, 6.2, 0.5, 0.6, 12, 'Knocked over and left. Nobody here has sat down in days.', at=(4.4, 7.4))
    edge_out(r, 'to_town', TOWN, 'Out to Ashford')
    return r, meta


def merchant():
    meta = dict(id='ashford_merchant', name="Tamsin's Goods", subtitle='Ashford · Night')
    r = Room(11, 9, wall_h=110, seed=24, oy=166)
    r.floor('planks', '#5E4632', '#3E2C1E')
    r.walls('#5A4A3A', lower='#3E3024', lower_h=30, kind='panel', trim='#2A1C14')
    jar_shelf(r, 'A', 0.6, 4.6, h=96); jar_shelf(r, 'B', 0.8, 3.4, h=96)
    r.window('A', 6.2, w=1.4, z0=36, hgt=46)
    def garlic():
        for k in range(7):
            p = r.P(6.0 + k * 0.32, 0.4, 104); q = r.P(6.0 + k * 0.32, 0.4, 84 + (k % 3) * 4)
            r.d.line((p, q), fill=hx('#6E5A36')); r.d.ellipse((q[0] - 2, q[1] - 1, q[0] + 2, q[1] + 3), fill=hx('#D8D0B8'))
    r.prop(0.02, garlic, name='garlic', occlude=False)
    def counter():
        r.box(3.0, 3.2, 5.2, 1.0, 24, '#6B4A2E', left='#5A3E26', right='#4A3220')
        r.box(7.2, 1.6, 1.0, 1.6, 24, '#6B4A2E', left='#5A3E26', right='#4A3220')
        r.box(3.0, 3.2, 5.2, 1.0, 3, '#7A5A36', z=24)
        # scales
        px, py = r.P(4.4, 3.6, 27); r.d.line((px, py, px, py - 14), fill=hx('#8E6F34')); r.d.line((px - 8, py - 13, px + 8, py - 13), fill=hx('#8E6F34'))
        for dx in (-8, 8): r.d.line((px + dx, py - 13, px + dx, py - 7), fill=hx('#6E5A36')); r.d.arc((px + dx - 4, py - 9, px + dx + 4, py - 5), 0, 180, fill=hx('#C9A961'))
        bx, by = r.P(6.4, 3.5, 27); r.candle(bx, by, 6)
        for k in range(3):
            jx, jy = r.P(5.2 + k * 0.3, 3.5, 27); r.d.rectangle((jx - 1, jy - 6, jx + 1, jy), fill=hx(['#4A6A4A', '#A8A090', '#6E2A2A'][k]))
    r.prop(3.0 + 3.2 + 5.2, counter, name='counter')
    barrel(r, 8.8, 5.6, name='barrel_salt'); barrel(r, 9.6, 6.6, name='barrel_nails', col='#5A4028')
    def sacks():
        for (gx, gy, c) in ((1.2, 5.6, '#A8956E'), (1.8, 6.2, '#9A8660'), (1.0, 6.6, '#B09E78')):
            px, py = r.P(gx, gy, 0); r.d.ellipse((px - 8, py - 13, px + 8, py + 1), fill=hx(c)); r.d.pieslice((px - 8, py - 13, px + 8, py + 1), 300, 60, fill=sh(c, 0.75))
            r.d.line((px - 3, py - 13, px + 3, py - 13), fill=sh(c, 0.5))
        r.foot(0.6, 5.2, 1.8, 1.8)
    r.prop(0.6 + 5.2 + 1.8, sacks, name='sacks')
    crate(r, 8.6, 0.8, s=0.9, h=14, name='crate_a'); crate(r, 8.7, 0.9, s=0.7, h=10, z=14, name='crate_b')
    person(r, 5.6, 2.4, 'tamsin', coat='#3A5A4A', apron='#C8B890', skirt=True, hair='#8E3A22')
    threshold(r)
    r.draw_props(); r.light(r.P(6, 3.4, 30), 120, 0.4, 'warm'); r.finish(ambient=0.25)
    r.hot_box('scales', 4.0, 3.3, 0.8, 0.6, 16, 'Brass scales. One pan holds a little heap of grave-dirt someone tried to sell her.', z=24, at=(4.4, 5.0))
    r.hot_wall('jars', 'A', 0.6, 8, 4.6, 88, 'Pickles, lamp oil, tallow, and a whole shelf of jars labelled "HOLY WATER" in Tamsin\'s hand. All empty.', at=(2.8, 1.4))
    r.hot_wall('garlic', 'A', 6.0, 80, 2.2, 24, 'Garlic, strung up in plaits. She says it is for soup.', at=(7.0, 1.4))
    r.hot_box('barrel_nails', 9.6, 6.6, 0.8, 0.8, 20, 'Iron nails by the hundred. Folk have been buying them to drive into their thresholds.', at=(9.2, 8.0))
    edge_out(r, 'to_town', TOWN, 'Out to Ashford')
    return r, meta


def inn():
    meta = dict(id='ashford_inn', name='The Lantern Inn', subtitle='Ashford · Night')
    r = Room(14, 12, wall_h=120, seed=25, oy=136)
    r.floor('planks', '#5E4430', '#3A281A')
    r.walls('#6E5A40', lower='#4A3424', lower_h=34, kind='panel', trim='#2A1C14')
    r.window('B', 6.6, w=1.4, z0=40, hgt=48); r.window('B', 9.6, w=1.4, z0=40, hgt=48)
    r.fireplace('A', 6.0, w=2.4)
    r.portrait('A', 9.4, 60, w=1.4, hgt=30, face='#8C7A5A', bg='#2A3A2A')
    # stairs up along wall A
    def stairs():
        for i in range(7):
            r.box(11.2, 0.2 + i * 0.5, 2.6, 0.5, 70 - i * 10, '#5A4030', left='#4A3424', right='#3A281A')
        a = r.P(11.2, 3.7, 30); b = r.P(11.2, 0.2, 98); r.d.line((a, b), fill=hx('#3B2A1C'))
    r.prop(11.2 + 0.2 + 2.6 + 3.5, stairs, name='stairs')
    # bar along wall B
    def bar():
        r.box(2.4, 0.8, 0.9, 4.6, 26, '#6B4A2E', left='#5A3E26', right='#4A3220'); r.box(2.4, 0.8, 0.9, 4.6, 3, '#7A5A36', z=26)
        for k in range(4):
            px, py = r.P(2.85, 1.4 + k * 1.1, 29); r.d.rectangle((px - 2, py - 6, px + 1, py), fill=hx('#7A5A36')); r.d.line((px - 2, py - 6, px + 1, py - 6), fill=hx('#E8D8B0'))
        px, py = r.P(2.85, 3.8, 29); r.candle(px, py, 6)
    r.prop(2.4 + 0.8 + 4.6, bar, name='bar')
    for (gx, gy) in ((0.6, 0.8), (0.6, 1.8), (0.6, 2.8)):
        barrel(r, gx, gy, name=f'cask_{gy}')
    jar_shelf(r, 'B', 3.8, 1.4, h=80, jars=('#7A5A36', '#5A6A3A', '#8E6F34', '#3A4A2A'))
    for (tx, ty, nm) in ((5.6, 4.8, 'a'), (8.6, 7.6, 'b'), (4.8, 8.6, 'c')):
        table(r, tx, ty, 1.4, 1.4, h=20, top='#5A4030')
        def mugs(tx=tx, ty=ty):
            px, py = r.P(tx + 0.7, ty + 0.5, 20); r.candle(px, py, 5)
            mx, my = r.P(tx + 0.4, ty + 0.9, 20); r.d.rectangle((mx - 2, my - 5, mx + 1, my), fill=hx('#7A5A36'))
            r.foot(tx, ty, 1.4, 1.4)
        r.prop(tx + ty + 1.5, mugs, name=f'table_items_{nm}')
    chair(r, 5.0, 5.2, '+x'); chair(r, 7.2, 5.2, '-x'); chair(r, 8.0, 8.0, '+x'); chair(r, 9.2, 9.2, '-y'); chair(r, 6.4, 9.0, '-x')
    person(r, 1.6, 3.0, 'bram', coat='#5A3A2A', apron='#D8D0B8', hair='#3A2A1C', beard='#3A2A1C')
    person(r, 4.4, 8.9, 'fen', coat='#4A4A3A', hair='#6E5A36', hat='cap', hold='mug')
    person(r, 6.6, 8.4, 'ysolde', coat='#4A2A3A', skirt=True, hair='#C8A060')
    person(r, 12.6, 9.6, 'stranger', coat='#2A2630', hat='hood', hair='#2A2630')
    chandelier(r, 7.0, 6.6, 106, rad=20, arms=8, strength=0.4)
    threshold(r)
    r.draw_props(); r.light(r.P(7, 7), 160, 0.2, 'warm'); r.finish(ambient=0.24)
    r.hot_box('stairs', 11.2, 0.2, 2.6, 3.5, 60, 'Up to the guest rooms. Bram keeps one aired for the Order. Resting here mends the whole company.', at=(12.4, 4.6))
    r.hot_box('hearth', 6.0, 0.2, 2.4, 0.6, 50, 'A good fire, the only one in Ashford that burns all night. The lantern over the door is lit from it.', at=(7.2, 1.8))
    r.hot_box('bar', 2.4, 0.8, 0.9, 4.6, 30, 'Ale, cider, and a jug of something green Bram won\'t name. Nobody has paid for a drink in a week.', at=(3.9, 3.2))
    edge_out(r, 'to_town', TOWN, 'Out to Ashford')
    return r, meta


def hut():
    meta = dict(id='ashford_hut', name="Old Mag's Hut", subtitle='Ashford · Night')
    r = Room(8, 8, wall_h=96, seed=26, oy=196)
    r.floor('stone', '#4A3A2A', '#33281C')
    a = np.array(r.im).astype(float); noise = np.random.default_rng(26).random(a.shape[:2])
    a[r._fm] *= (0.88 + 0.2 * noise[r._fm])[..., None]; r.im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)); r.d = ImageDraw.Draw(r.im)
    r.walls('#5A4A34', lower='#3E3226', lower_h=24, kind='panel', trim='#2A1C14')
    r.window('B', 2.6, w=1.0, z0=36, hgt=30, glass='#2A4A2A')
    jar_shelf(r, 'A', 0.6, 2.6, h=70, jars=('#4A6A4A', '#6E8A4A', '#8E6F34', '#C8C4B8'))
    def skulls():
        for k in range(3):
            p = r.wpt('A', 0.9 + k * 0.8, 74); x, y = r.P(0.9 + k * 0.8, 0.4, 74)
            r.d.ellipse((x - 3, y - 7, x + 3, y), fill=hx('#C8C4B8')); r.d.point((x - 1, y - 4), fill=hx('#1A1410')); r.d.point((x + 1, y - 4), fill=hx('#1A1410'))
    r.prop(0.2, skulls, name='skulls', occlude=False)
    def herbs():
        for k in range(9):
            gx = 1.4 + k * 0.6; top = r.P(gx, 2.0, 96); bot = r.P(gx, 2.0, 70 + (k % 3) * 6)
            r.d.line((top, bot), fill=hx('#3A2A1C'))
            c = ['#4A6A3A', '#6E7A3A', '#5A4A3A'][k % 3]
            r.d.polygon([(bot[0] - 3, bot[1] - 8), (bot[0] + 3, bot[1] - 8), (bot[0] + 1, bot[1] + 3), (bot[0] - 1, bot[1] + 3)], fill=hx(c))
    r.prop(999, herbs, name='herbs', fg=True)
    def cauldron():
        x, y = 3.6, 3.4; px, py = r.P(x, y, 0); px, py = int(px), int(py)
        for dx in (-6, 0, 6): r.d.line((px + dx, py + 1, px + dx // 2, py - 6), fill=hx('#2A231D'))
        r.d.ellipse((px - 4, py - 6, px + 4, py), fill=hx('#E09A6A'))
        r.d.ellipse((px - 11, py - 22, px + 11, py - 4), fill=hx('#1E1C1A')); r.d.ellipse((px - 10, py - 22, px + 10, py - 16), fill=hx('#2A1E16'))
        r.d.ellipse((px - 8, py - 21, px + 8, py - 17), fill=hx('#5AA84A'))
        for k in range(8): r.emissive.append(('glow', px - 6 + k * 2, py - 19 + (k % 2), '#8ADA6A'))
        r.light((px, py - 20), 110, 0.55, 'green')
        r.foot(x - 0.6, y - 0.6, 1.2, 1.2)
    r.prop(3.6 + 3.4 + 0.6, cauldron, name='cauldron')
    def straw_bed():
        r.box(5.6, 0.6, 1.6, 2.2, 6, '#9A8650'); r.box(5.7, 0.8, 1.2, 1.4, 3, '#5A4A3A', z=6)
    r.prop(5.6 + 0.6 + 1.9, straw_bed, name='straw_bed')
    def stool_table():
        r.box(1.0, 5.2, 1.2, 0.9, 16, '#4A3828'); px, py = r.P(1.4, 5.5, 16); r.candle(px, py, 4)
        mx, my = r.P(1.8, 5.8, 16); r.d.ellipse((mx - 3, my - 2, mx + 3, my + 1), fill=hx('#8C8780'))
    r.prop(1.0 + 5.2 + 1.0, stool_table, name='work_table')
    person(r, 5.0, 4.6, 'mag', coat='#3A3A2A', hair='#C8C4B8', skirt=True, hunch=4, hold='cane', hat='hood')
    threshold(r, col='#3A3020')
    r.draw_props(); r.finish(ambient=0.17, moon=0.08)
    r.hot_box('cauldron', 3.0, 2.8, 1.2, 1.2, 24, 'It smells of mint and something underneath the mint. Old Mag says it is for the dead, not the living.', at=(3.6, 4.8))
    r.hot_wall('skulls', 'A', 0.6, 66, 2.6, 14, 'Three skulls on the shelf, each with a coin in its teeth. "To pay the ferry," says Mag. "They stay put that way."', at=(1.6, 1.6))
    r.hot_box('herbs', 1.2, 1.8, 5.4, 0.4, 20, 'Wolfsbane, rue, yarrow, and a bundle of hair tied with red thread.', z=70, at=(2.2, 2.4))
    edge_out(r, 'to_town', TOWN, 'Out to Ashford')
    return r, meta


def chapel():
    meta = dict(id='ashford_chapel', name='Ashford Chapel', subtitle='Ashford · Night')
    r = Room(10, 14, wall_h=140, seed=27, oy=150)
    r.floor('stone', '#5E5A55', '#3A3632')
    r.walls('#7A766F', lower='#4A4641', lower_h=30, kind='stone', trim='#3A3632', accent='#4A4641')
    for u in (2.0, 5.2, 8.4):
        r.window('B', u, w=1.2, z0=40, hgt=62, glass='#6E1E24')
    r.door('B', 11.2, w=1.5, hgt=64, col='#4A3220')
    # dais and altar at the back (gy = 0 side)
    def dais():
        r.box(1.4, 0.2, 7.2, 2.6, 6, '#6E6A64', left='#5E5A55', right='#4A4641')
    r.prop(0.1, dais, name='dais', occlude=False)
    r.blocks = [(1.4, 0.0, 7.2, 2.8)]
    def altar():
        r.box(3.6, 0.8, 2.8, 1.0, 22, '#8C8780', z=6); r.box(3.55, 0.75, 2.9, 1.1, 3, '#D8D0B8', z=28)
        r.box(4.7, 1.0, 0.6, 0.6, 2, '#8E6F34', z=31)
        for gx in (3.9, 6.1):
            px, py = r.P(gx, 1.2, 31); r.candle(px, py, 8)
    r.prop(3.6 + 0.8 + 1.0, altar, name='altar')
    def cross():
        a = r.wpt('A', 5.0, 60); b = r.wpt('A', 5.0, 120); r.d.line((a, b), fill=hx('#C9A961'), width=3)
        c = r.wpt('A', 4.4, 104); d_ = r.wpt('A', 5.6, 104); r.d.line((c, d_), fill=hx('#C9A961'), width=3)
        r.wpoly('A', [(4.0, 40), (6.0, 40), (6.0, 56), (4.0, 56)], sh('#6E1E24', 0.82))
    r.prop(0.01, cross, name='cross', occlude=False)
    candelabra(r, 2.0, 1.6, h=36); candelabra(r, 8.0, 1.6, h=36)
    for gy in (4.0, 5.6, 7.2, 8.8):
        pew(r, 1.0, gy, 3.2, name=f'pew_w_{gy}'); pew(r, 5.8, gy, 3.2, name=f'pew_e_{gy}')
    def font():
        x, y = 7.6, 11.0
        r.box(x, y, 0.8, 0.8, 18, '#8C8780'); r.box(x - 0.15, y - 0.15, 1.1, 1.1, 4, '#9A958C', z=18)
        px, py = r.P(x + 0.4, y + 0.4, 22); r.d.ellipse((px - 6, py - 2, px + 6, py + 2), fill=hx('#3A4A6A'))
    r.prop(7.6 + 11.0 + 0.8, font, name='font')
    person(r, 2.2, 10.6, 'hobb', coat='#3A3630', hair='#8C8780', hold='spade', hat='cap')
    rug(r, 4.3, 3.0, 5.7, 13.6, '#5A1A22', '#8E6F34')
    r.draw_props()
    for u in (2.0, 5.2, 8.4): r.light(r.P(1.4, u + 0.6, 4), 90, 0.3, 'red')
    r.light(r.P(5.0, 1.6, 30), 130, 0.45, 'warm')
    r.finish(ambient=0.2, moon=0.0)
    r.hot_box('altar', 3.6, 0.8, 2.8, 1.0, 30, 'The altar. Father Malachai blessed it again before he left. Kneeling here, the company\'s wounds close.', z=6, at=(5.0, 3.3))
    r.hot_box('font', 7.6, 11.0, 0.8, 0.8, 22, 'The font has been filled to the brim. Hobb fills it every evening. By morning it is always half empty.', at=(7.0, 12.4))
    r.hot_wall('windows', 'B', 5.2, 40, 1.2, 70, 'Red glass: Saint Edra holding back the flood with her hands. The lead is old and the water in the picture looks almost real.', at=(0.6, 5.0))
    edge_out(r, 'to_square', 'chapel_square', 'Out to the chapel square')
    door_out(r, 'B', 11.2, 1.5, 'to_town', TOWN, 'Side door to Ashford')
    return r, meta


ROOMS = dict(town_hall=town_hall, cobb_house=cobb_house, hollin_house=hollin_house, merchant=merchant, inn=inn, hut=hut, chapel=chapel)


def build(name, outdir, preview=None):
    r, meta = ROOMS[name]()
    scene = r.export(outdir, meta)
    scene['lights'] = L.lights_for(r)
    json.dump(scene, open(f'{outdir}/scene.json', 'w'), indent=2, ensure_ascii=True)
    # sanity: spawns and interact points on the walk mask
    walk = np.array(Image.open(f'{outdir}/walkmask.png').convert('L')) > 0
    bad = [(k, e['id']) for k, lst in (('exit', scene['exits']),) for e in lst if not walk[e['spawnPoint'][1], e['spawnPoint'][0]]]
    bad += [('hot', h['id']) for h in scene['hotspots'] if not walk[h['interactPoint'][1], h['interactPoint'][0]]]
    print(name, 'props', len(scene['props']), 'bad', bad)
    if preview: r.im.save(preview)
    return scene


if __name__ == '__main__':
    which, out = sys.argv[1], sys.argv[2]
    prev = sys.argv[sys.argv.index('--preview') + 1] if '--preview' in sys.argv else None
    if which == 'all':
        for n in ROOMS:
            build(n, os.path.join(out, f'ashford_{n}'), prev and prev.replace('.png', f'_{n}.png'))
    else:
        build(which, out, prev)
