import math
from engine import Fig, W, H

def u(a, b):
    dx, dy = b[0] - a[0], b[1] - a[1]; n = math.hypot(dx, dy) or 1; return dx / n, dy / n

def blade(f, base, tip, w0, mat='steel', notches=(), tone=0., fuller=True):
    ux, uy = u(base, tip); qx, qy = -uy, ux
    pts = [(base[0] + qx * w0, base[1] + qy * w0), (tip[0] + qx * .6, tip[1] + qy * .6), tip,
           (tip[0] - qx * .6, tip[1] - qy * .6), (base[0] - qx * w0, base[1] - qy * w0)]
    f.poly(pts, mat, bulge=1.2, tone=tone)
    if fuller:
        f.line([base, (base[0] + (tip[0] - base[0]) * .7, base[1] + (tip[1] - base[1]) * .7)], mat, flat=1, edge=False)
    for t in notches:   # chips in the edge
        x = base[0] + (tip[0] - base[0]) * t + qx * w0; y = base[1] + (tip[1] - base[1]) * t + qy * w0
        f.pix([(round(x), round(y))], mat, flat=0, edge=False)


# =====================================================================  HEROES (face left)
def aldric(strike=False):
    f = Fig(seed=11)
    # cape, torn hem
    if not strike:
        f.poly([(50, 42), (62, 42), (74, 60), (84, 86), (86, 104), (82, 100), (79, 108), (75, 101), (71, 110), (67, 100), (62, 104), (58, 84), (54, 60)], 'oxblood', tone=-.12, bulge=5)
    else:
        f.poly([(50, 42), (62, 42), (82, 50), (100, 60), (106, 74), (100, 72), (102, 82), (95, 76), (92, 86), (86, 76), (78, 80), (66, 62)], 'oxblood', tone=-.12, bulge=5)
    # back leg
    if not strike:
        f.limb((58, 70), (68, 95), 5, 4, 'bsteel', tone=-.15)
        f.limb((68, 95), (76, 118), 4, 3, 'bsteel', tone=-.15)
        f.poly([(70, 116), (80, 116), (86, 124), (68, 124)], 'bsteel', tone=-.2)
    else:
        f.limb((58, 70), (74, 94), 5, 4, 'bsteel', tone=-.15)
        f.limb((74, 94), (88, 116), 4, 3, 'bsteel', tone=-.15)
        f.poly([(82, 115), (92, 115), (98, 124), (80, 124)], 'bsteel', tone=-.2)
    # back arm (mostly hidden)
    if not strike:
        f.limb((60, 46), (50, 56), 4, 3, 'bsteel', tone=-.2)
        f.limb((50, 56), (38, 47), 3, 3, 'bsteel', tone=-.2)
    else:
        f.limb((60, 46), (44, 58), 4, 3, 'bsteel', tone=-.2)
        f.limb((44, 58), (28, 62), 3, 3, 'bsteel', tone=-.2)
    f.ell((54, 38, 68, 50), 'bsteel', tone=-.1, bulge=4)
    # mail skirt, cuirass, tabard
    f.poly([(40, 60), (60, 60), (64, 78), (38, 78)], 'mail', bulge=3)
    f.poly([(40, 44), (60, 42), (63, 58), (60, 66), (42, 66), (38, 56)], 'bsteel', bulge=5)
    f.poly([(43, 47), (57, 46), (59, 78), (57, 86), (55, 80), (52, 88), (49, 80), (46, 86), (44, 78)], 'oxblood', bulge=4)
    f.line([(50, 52), (50, 70)], 'gold', flat=2, edge=False); f.line([(45, 57), (55, 57)], 'gold', flat=2, edge=False)
    f.pix([(50, 61), (50, 62), (46, 57)], 'oxblood', flat=1, edge=False)          # worn-off gilt
    f.line([(53, 66), (56, 76)], 'blood', flat=2, edge=False); f.pix([(55, 72), (52, 74), (56, 79)], 'blood', flat=1, edge=False)
    f.poly([(39, 63), (61, 62), (61, 66), (39, 67)], 'leather', bulge=1.5)
    f.pix([(48, 64), (49, 64), (48, 65), (49, 65)], 'gold', flat=3, edge=False)
    # front leg
    if not strike:
        f.limb((46, 70), (38, 94), 5.5, 4, 'steel')
        f.limb((38, 94), (34, 117), 4, 3, 'steel')
        f.ell((32, 88, 43, 99), 'steel', bulge=3)
        f.poly([(22, 117), (38, 116), (40, 124), (18, 124)], 'steel', bulge=2)
    else:
        f.limb((46, 70), (28, 88), 5.5, 4, 'steel')
        f.limb((28, 88), (24, 116), 4, 3, 'steel')
        f.ell((22, 82, 33, 93), 'steel', bulge=3)
        f.poly([(10, 117), (28, 116), (30, 124), (6, 124)], 'steel', bulge=2)
    # sword (behind front arm in guard pose)
    if not strike:
        g = (30, 40); tip = (-12, 14)
        blade(f, g, tip, 2.2, 'steel', notches=(.35, .62))
        ux, uy = u(g, tip); qx, qy = -uy, ux
        f.line([(g[0] + qx * 7, g[1] + qy * 7), (g[0] - qx * 7, g[1] - qy * 7)], 'bsteel', w=2)
        f.line([(g[0] - ux * 1, g[1] - uy * 1), (g[0] - ux * 10, g[1] - uy * 10)], 'leather', w=2)
        f.ell((g[0] - ux * 12 - 2, g[1] - uy * 12 - 2, g[0] - ux * 12 + 2, g[1] - uy * 12 + 2), 'bsteel')
    # front arm, pauldron, gauntlets
    if not strike:
        f.limb((44, 46), (38, 54), 4, 3.5, 'steel')
        f.limb((38, 54), (34, 45), 3.5, 3, 'steel')
        f.poly([(30, 40), (38, 40), (39, 48), (31, 49)], 'bsteel', bulge=2)
    else:
        f.limb((44, 46), (34, 58), 4, 3.5, 'steel')
        f.limb((34, 58), (22, 62), 3.5, 3, 'steel')
    f.ell((36, 38, 50, 50), 'steel', bulge=5)
    f.line([(37, 46), (49, 47)], 'steel', flat=1, edge=False); f.line([(38, 49), (48, 50)], 'steel', flat=1, edge=False)
    # gorget + bevor, closed sallet: no face, only a slit
    f.poly([(44, 37), (57, 36), (59, 44), (43, 44)], 'mail', bulge=2)
    f.poly([(39, 30), (52, 29), (55, 38), (50, 44), (42, 42), (39, 36)], 'steel', bulge=3)
    f.line([(40, 35), (51, 34)], 'steel', flat=1, edge=False); f.line([(41, 39), (50, 39)], 'steel', flat=1, edge=False)
    f.poly([(40, 31), (40, 24), (44, 19), (51, 17), (57, 18), (61, 22), (63, 28), (64, 34), (60, 34), (56, 31), (40, 32)], 'bsteel', bulge=4)
    f.line([(40, 27), (50, 27)], 'bsteel', flat=0, edge=False)                    # eye slit
    f.pix([(42, 27)], 'bsteel', emit='#C8C0A8', edge=False)                        # a glint behind it
    f.pix([(48, 19), (53, 18), (58, 22), (45, 24)], 'bsteel', flat=0, edge=False)  # dents
    f.line([(47, 17), (60, 21)], 'steel', flat=3, edge=False)
    # strike: arms and sword driven down
    if strike:
        g = (18, 62); tip = (-14, 104)
        blade(f, g, tip, 2.4, 'steel', notches=(.4,))
        ux, uy = u(g, tip); qx, qy = -uy, ux
        f.line([(g[0] + qx * 7, g[1] + qy * 7), (g[0] - qx * 7, g[1] - qy * 7)], 'bsteel', w=2)
        f.line([(g[0] - ux * 1, g[1] - uy * 1), (g[0] - ux * 9, g[1] - uy * 9)], 'leather', w=2)
        f.poly([(16, 56), (24, 56), (25, 65), (17, 66)], 'bsteel', bulge=2)
    return f.render()


def elira():
    f = Fig(seed=23)
    # cloak behind, ragged
    f.poly([(48, 40), (58, 40), (68, 64), (74, 96), (70, 94), (68, 104), (64, 96), (60, 102), (57, 92), (54, 64)], 'moss', tone=-.15, bulge=5)
    # quiver
    f.poly([(56, 38), (62, 36), (72, 64), (66, 67)], 'leather', tone=-.1, bulge=2)
    for x, y in ((56, 34), (58, 32), (60, 33), (62, 31)):
        f.line([(x + 1, y + 4), (x, y)], 'wood', flat=3, edge=False); f.pix([(x, y - 1), (x - 1, y)], 'linen', flat=4)
    # back leg
    f.limb((54, 72), (62, 96), 4, 3, 'leather', tone=-.2)
    f.limb((62, 96), (68, 118), 3, 2.5, 'leather', tone=-.25)
    f.poly([(64, 112), (72, 112), (76, 124), (63, 124)], 'leather', tone=-.3, bulge=2)
    # draw arm elbow (behind head)
    f.limb((56, 44), (64, 34), 3, 2.5, 'leather', tone=-.1)
    # torso: jerkin + belt
    f.poly([(44, 44), (56, 43), (58, 58), (56, 74), (44, 74), (42, 58)], 'leather', bulge=4)
    f.line([(50, 46), (49, 70)], 'leather', flat=1, edge=False)
    for y in range(48, 68, 4): f.pix([(48, y), (51, y + 1)], 'gold', flat=1, edge=False)
    f.poly([(42, 66), (57, 65), (57, 69), (42, 70)], 'leather', flat=1, bulge=1)
    f.poly([(43, 70), (56, 70), (58, 82), (54, 86), (50, 80), (46, 86), (42, 80)], 'moss', bulge=3)
    # front leg
    f.limb((47, 72), (40, 96), 4, 3, 'leather', tone=-.1)
    f.limb((40, 96), (34, 118), 3, 2.5, 'leather', tone=-.1)
    f.poly([(28, 113), (38, 112), (40, 124), (24, 124)], 'leather', tone=-.15, bulge=2)
    f.line([(30, 112), (39, 112)], 'leather', flat=0, edge=False)
    # bow: longbow at full draw, bulging away from her
    pts = []
    for i in range(0, 77):
        t = i / 76; y = 6 + i; x = 12 - 7 * math.sin(math.pi * t) + 3 * (abs(t - .5) * 2) ** 3
        pts.append((x, y))
    f.line(pts, 'wood', w=2, bulge=1)
    f.line([(pts[0][0], pts[0][1]), (46, 40), (pts[-1][0], pts[-1][1])], 'linen', w=1, flat=3)
    # arrow
    f.line([(46, 40), (-2, 42)], 'wood', w=1, flat=3)
    f.poly([(-8, 42), (-2, 40), (-1, 42), (-2, 44)], 'steel', bulge=1)
    f.pix([(45, 39), (47, 39), (45, 41), (47, 41)], 'linen', flat=2)
    # mantle / hood (back half)
    f.poly([(42, 38), (58, 37), (60, 46), (40, 48)], 'moss', bulge=3)
    # front (bow) arm extended
    f.limb((46, 44), (30, 43), 3, 2.5, 'leather')
    f.limb((30, 43), (16, 42), 2.5, 2, 'leather')
    f.poly([(22, 40), (30, 40), (30, 45), (22, 45)], 'leather', flat=1, bulge=1)      # bracer
    f.ell((10, 39, 17, 46), 'skin', bulge=2)
    # draw hand at the cheek
    f.limb((64, 34), (48, 39), 2.5, 2, 'leather')
    f.ell((44, 36, 50, 42), 'skin', bulge=2, tone=-.05)
    # head: hood up, face a pale sliver in shadow
    f.poly([(40, 26), (46, 20), (54, 20), (60, 26), (60, 38), (54, 42), (42, 40)], 'moss', bulge=4)
    f.poly([(39, 28), (47, 27), (48, 38), (44, 40), (40, 37), (38, 33)], 'skin', tone=-.2, bulge=2)
    f.poly([(39, 27), (48, 25), (49, 30), (41, 31)], 'moss', tone=-.25, bulge=1.5)       # hood brim shadow
    f.pix([(40, 32), (41, 32)], 'skin', flat=0, edge=False); f.pix([(40, 32)], 'linen', flat=4, edge=False)
    f.line([(40, 36), (43, 37)], 'skin', flat=1, edge=False)
    f.line([(48, 30), (52, 44)], 'hair', w=2, tone=-.1)                                  # dark braid escaping
    f.pix([(45, 34), (46, 35)], 'blood', flat=2, edge=False)                              # cut on the cheek
    return f.render()


def malachai():
    f = Fig(seed=37)
    # cassock, long and ragged at the hem
    f.poly([(42, 42), (56, 41), (62, 70), (70, 104), (72, 122), (68, 118), (64, 124), (58, 118), (52, 124), (46, 118), (40, 124), (34, 118), (28, 122), (32, 100), (38, 70)], 'cassock', bulge=6)
    for x0, x1 in ((46, 40), (52, 52), (58, 64)):
        f.line([(x0, 72), (x1, 118)], 'cassock', flat=0, edge=False)
    f.poly([(24, 118), (34, 117), (36, 124), (22, 124)], 'leather', tone=-.2, bulge=1.5)
    # back arm with breviary and rosary
    f.limb((56, 46), (58, 60), 3.5, 3, 'cassock', tone=-.1)
    f.limb((58, 60), (50, 62), 3, 2.5, 'cassock', tone=-.1)
    f.poly([(44, 56), (52, 55), (53, 66), (45, 67)], 'oxblood', bulge=2)
    f.line([(48, 58), (48, 64)], 'gold', flat=2, edge=False); f.line([(46, 60), (50, 60)], 'gold', flat=2, edge=False)
    f.ell((50, 60, 55, 65), 'oldskin', bulge=2)
    for i, (x, y) in enumerate([(51, 66), (51, 69), (52, 72), (53, 75), (52, 78)]):
        f.pix([(x, y)], 'bone', flat=4)
    f.line([(52, 78), (52, 82)], 'gold', flat=3); f.line([(51, 80), (53, 80)], 'gold', flat=3)
    # stole + cincture
    f.poly([(44, 42), (47, 42), (44, 82), (41, 82)], 'stole', bulge=1.5)
    f.poly([(51, 42), (54, 42), (55, 82), (52, 82)], 'stole', bulge=1.5, tone=-.1)
    f.line([(41, 82), (44, 82)], 'gold', flat=3); f.line([(52, 82), (55, 82)], 'gold', flat=3)
    f.poly([(40, 66), (58, 65), (58, 68), (40, 69)], 'cassock', flat=1, bulge=1)
    # front arm thrust forward, crucifix raised
    f.limb((46, 46), (34, 44), 3.5, 3, 'cassock')
    f.limb((34, 44), (20, 38), 3, 2.5, 'cassock')
    f.ell((15, 34, 22, 41), 'oldskin', bulge=2)
    f.line([(18, 12), (18, 38)], 'gold', w=2, bulge=1)
    f.line([(12, 19), (24, 19)], 'gold', w=2, bulge=1)
    f.pix([(17, 21), (18, 22), (19, 21), (18, 24)], 'bsteel', flat=2, edge=False)          # tiny corpus
    f.pix([(18, 14), (18, 19), (13, 19), (23, 19)], 'gold', emit='#FFE6A8', edge=False)
    f.glow(18, 20, 22, '#E8B860', .9)
    # collar + head: gaunt, bald, grey fringe, sunken eyes
    f.poly([(43, 36), (55, 35), (57, 43), (42, 43)], 'cassock', bulge=2)
    f.pix([(45, 38), (46, 38), (45, 39), (46, 39)], 'linen', flat=4)
    f.poly([(42, 22), (47, 18), (54, 19), (57, 25), (56, 34), (52, 38), (45, 38), (41, 33), (40, 27)], 'oldskin', bulge=4, tone=.14)
    f.poly([(51, 22), (57, 25), (57, 33), (53, 31)], 'grey', bulge=2)                     # grey fringe
    f.line([(42, 22), (47, 19)], 'grey', flat=3, edge=False)
    f.pix([(41, 27), (42, 27), (43, 27)], 'oldskin', flat=0, edge=False)                    # brow shadow
    f.pix([(42, 28)], 'oldskin', flat=0, edge=False); f.pix([(42, 28)], 'linen', flat=3, edge=False)
    f.line([(44, 31), (46, 35)], 'oldskin', flat=1, edge=False)                              # hollow cheek
    f.line([(41, 34), (44, 35)], 'oldskin', flat=0, edge=False)                              # mouth, mid-prayer
    f.pix([(40, 30)], 'oldskin', flat=3)                                                    # nose
    return f.render()


def garron():
    f = Fig(seed=41)
    # back leg
    f.limb((58, 76), (68, 98), 5, 4, 'gambe', tone=-.2)
    f.limb((68, 98), (74, 118), 4, 3, 'leather', tone=-.25)
    f.poly([(68, 114), (78, 114), (82, 124), (66, 124)], 'leather', tone=-.3, bulge=2)
    # spear (levelled, under the shield rim)
    f.line([(86, 60), (4, 48)], 'wood', w=2, bulge=1)
    f.poly([(-12, 46), (-2, 44), (4, 47), (-2, 50)], 'steel', bulge=1.2)
    f.line([(4, 45), (4, 50)], 'bsteel', w=1)
    f.pix([(-6, 46)], 'blood', flat=2, edge=False); f.pix([(-3, 48), (0, 47)], 'blood', flat=1, edge=False)
    # back arm gripping shaft
    f.limb((60, 48), (66, 60), 4.5, 4, 'mail', tone=-.15)
    f.ell((62, 55, 70, 63), 'skin', tone=-.15, bulge=2)
    # torso: big, mail over gambeson
    f.poly([(40, 44), (60, 42), (66, 58), (64, 78), (40, 78), (36, 60)], 'mail', bulge=6)
    f.poly([(38, 72), (64, 72), (68, 88), (36, 88)], 'gambe', bulge=3)
    for x in (42, 48, 54, 60): f.line([(x, 73), (x - 1, 87)], 'gambe', flat=1, edge=False)
    f.poly([(38, 70), (65, 69), (65, 73), (38, 74)], 'leather', bulge=1.5)
    # front leg, crouched
    f.limb((46, 80), (36, 98), 5.5, 4.5, 'gambe', tone=-.05)
    f.limb((36, 98), (32, 117), 4, 3.5, 'leather')
    f.poly([(22, 113), (36, 112), (38, 124), (18, 124)], 'leather', tone=-.1, bulge=2)
    # head: kettle helm, beard, face shadowed by the brim
    f.poly([(42, 34), (58, 33), (60, 46), (40, 46)], 'mail', bulge=3)
    f.poly([(40, 26), (54, 24), (56, 38), (50, 44), (42, 42), (38, 34)], 'skin', tone=-.22, bulge=3)
    f.poly([(38, 34), (46, 36), (52, 44), (46, 48), (40, 45), (36, 38)], 'rustcl', tone=-.1, bulge=2)   # rust-red beard
    f.pix([(40, 30), (41, 30)], 'skin', flat=0, edge=False); f.pix([(40, 30)], 'linen', flat=3, edge=False)
    f.line([(39, 28), (43, 28)], 'skin', flat=0, edge=False)
    f.poly([(42, 24), (42, 18), (46, 14), (54, 14), (58, 18), (59, 24)], 'bsteel', bulge=4)
    f.poly([(35, 26), (42, 23), (59, 23), (65, 25), (63, 28), (37, 29)], 'bsteel', bulge=1.5, tone=.06)
    f.line([(50, 14), (50, 23)], 'bsteel', flat=3, edge=False)
    f.pix([(44, 21), (56, 21), (38, 27), (61, 26)], 'rust', flat=3, edge=False)
    f.pix([(47, 16), (53, 19)], 'rust', flat=1, edge=False)
    # front arm + shield (battered, painted device mostly flaked off)
    f.limb((44, 48), (34, 62), 5, 4, 'mail')
    f.ell((6, 40, 42, 84), 'wood', bulge=6, tone=.05)
    f.poly([(10, 58), (38, 56), (39, 64), (10, 66)], 'rustcl', bulge=1, tone=.05)
    f.poly([(21, 44), (27, 44), (28, 80), (22, 80)], 'rustcl', bulge=1, tone=.05)
    for x, y in ((14, 50), (30, 70), (17, 72), (34, 50), (12, 62)):
        f.pix([(x, y), (x + 1, y), (x, y + 1)], 'wood', flat=1, edge=False)                 # flaked paint / gouges
    f.line([(12, 48), (20, 56)], 'wood', flat=0, edge=False); f.line([(30, 74), (36, 66)], 'wood', flat=0, edge=False)
    f.ell((19, 56, 29, 66), 'rust', bulge=3)
    import numpy as np
    from PIL import Image, ImageDraw
    m = Image.new('L', (W, H), 0); ImageDraw.Draw(m).ellipse((6 + 16, 40, 42 + 16, 84), outline=255, width=2)
    f.add(np.array(m) > 127, 'rust', bulge=1)
    return f.render()


# =====================================================================  UNDEAD (face right)
def skeleton(seed=5):
    f = Fig(seed=seed)
    bone = 'bone'
    # torn shroud strip hanging off the back
    f.poly([(50, 38), (56, 38), (50, 60), (46, 76), (42, 70), (40, 82), (38, 66), (44, 50)], 'rags', tone=-.15, bulge=2)
    # far leg (back, to the left)
    f.limb((45, 70), (38, 92), 1.7, 1.4, bone, tone=-.22, bulge=1.5)
    f.ell((35, 89, 41, 95), bone, tone=-.22, bulge=1.5)
    f.limb((38, 92), (29, 116), 1.4, 1.1, bone, tone=-.25, bulge=1.5)
    f.line([(26, 119), (29, 116), (37, 122)], bone, w=2, tone=-.3)
    # far arm reaching for the heroes, claw spread
    f.limb((57, 42), (67, 48), 1.5, 1.3, bone, tone=-.18, bulge=1.5)
    f.ell((65, 45, 70, 50), bone, tone=-.18, bulge=1.5)
    f.limb((67, 48), (77, 41), 1.3, 1.1, bone, tone=-.18, bulge=1.5)
    for dx, dy in ((6, -6), (8, -3), (8, 0), (6, 3)):
        f.line([(77, 41), (77 + dx * .55, 41 + dy * .55 - 1), (77 + dx, 41 + dy)], bone, tone=-.12)
    # thorax: dark hollow behind the ribs
    f.poly([(48, 62), (50, 52), (55, 43), (60, 42), (66, 48), (67, 56), (63, 62), (55, 65)], bone, flat=0, bulge=1)
    # spine
    sp = [(47, 68), (47, 61), (49, 53), (53, 46), (58, 40)]
    f.line(sp, bone, w=2, bulge=1, tone=-.05)
    for x, y in sp[1:]: f.pix([(x - 1, y), (x - 1, y + 2)], bone, flat=1, edge=False)
    # ribs, curving down and forward
    for i in range(6):
        t = i / 5
        sx = 57 - t * 9; sy = 42 + t * 18
        ln = 11 - abs(i - 2) * 1.2 - (2.5 if i == 5 else 0)
        f.line([(sx, sy), (sx + ln * .5, sy + 1), (sx + ln * .85, sy + 3), (sx + ln, sy + 5.5)], bone, w=1, tone=.08)
    f.line([(65, 45), (65, 51), (62, 56)], bone, w=1, tone=.05)                 # sternum
    f.line([(56, 41), (63, 43)], bone, w=1, tone=.1)                            # clavicle
    # scrap of rusted mail on the shoulder
    f.poly([(51, 37), (59, 37), (61, 42), (57, 48), (55, 45), (53, 49), (50, 44)], 'rmail', bulge=2)
    # pelvis with dark holes
    f.poly([(40, 64), (51, 62), (55, 67), (52, 74), (43, 74), (39, 69)], bone, bulge=2)
    f.ell((44, 66, 48, 70), bone, flat=0, edge=False); f.pix([(50, 69), (51, 70)], bone, flat=0, edge=False)
    # rotten tabard rag in front of the hips
    f.poly([(45, 71), (55, 70), (57, 86), (54, 81), (52, 94), (49, 83), (46, 90)], 'rustcl', tone=-.05, bulge=2)
    # near leg (front, to the right)
    f.limb((49, 71), (61, 90), 1.9, 1.5, bone, bulge=1.5)
    f.ell((58, 87, 65, 94), bone, bulge=1.5)
    f.limb((61, 90), (64, 116), 1.5, 1.2, bone, bulge=1.5)
    f.line([(61, 119), (64, 116), (73, 122)], bone, w=2)
    f.pix([(62, 101), (63, 106)], bone, flat=0, edge=False)
    # near arm trailing a rusted, notched sword low behind
    f.limb((58, 43), (53, 55), 1.7, 1.4, bone, bulge=1.5)
    f.ell((50, 53, 56, 59), bone, bulge=1.5)
    f.limb((53, 56), (46, 64), 1.4, 1.2, bone, bulge=1.5)
    blade(f, (44, 66), (8, 101), 3.0, 'rust', notches=(.22, .38, .55, .74), fuller=False, tone=.12)
    f.line([(40, 62), (48, 70)], 'rust', w=2)
    f.line([(46, 64), (49, 61)], 'leather', w=2)
    f.ell((44, 61, 50, 67), bone, bulge=1.5)
    # skull: smaller, jaw slack, empty sockets with dying embers
    f.line([(58, 40), (60, 33)], bone, w=2, bulge=1)
    f.poly([(55, 23), (58, 18), (64, 17), (68, 19), (70, 24), (70, 29), (66, 31), (58, 31), (55, 27)], bone, bulge=3.5, tone=.06)
    f.poly([(59, 32), (67, 33), (71, 36), (69, 39), (61, 37)], bone, bulge=1.5, tone=-.08)
    f.poly([(64, 31), (71, 30), (71, 35), (65, 34)], bone, flat=0, edge=False)
    for x in (65, 67, 69): f.pix([(x, 31)], 'teeth', flat=5, edge=False); f.pix([(x + 1, 34)], 'teeth', flat=4, edge=False)
    f.ell((64, 21, 68, 25), bone, flat=0, edge=False)
    f.pix([(59, 22), (60, 22), (59, 23)], bone, flat=0, edge=False)
    f.pix([(70, 27)], bone, flat=0, edge=False)
    f.line([(58, 19), (61, 22), (60, 25)], bone, flat=1, edge=False)
    f.pix([(66, 23)], bone, emit='#FF8040', edge=False); f.pix([(65, 23)], bone, emit='#A0240F', edge=False)
    f.glow(66, 23, 6, '#FF5020', .6)
    return f.render()


def wraith():
    f = Fig(seed=61, oy=-4)
    # long tattered shroud body, floating
    f.poly([(36, 30), (54, 26), (64, 46), (66, 80), (62, 104), (58, 98), (56, 118), (51, 104), (47, 124), (44, 104), (38, 120), (36, 100), (30, 112), (30, 90), (28, 60)], 'shroud', bulge=7, alpha=.95)
    for x0, x1 in ((40, 38), (47, 48), (55, 58)):
        f.line([(x0, 40), (x1, 108)], 'shroud', flat=0, edge=False, alpha=.95)
    # far arm, reaching low
    f.limb((52, 44), (66, 62), 3, 2, 'shroud', tone=-.1)
    f.limb((66, 62), (80, 66), 2, 1.4, 'shroud', tone=-.1)
    for dx, dy in ((10, -3), (12, 0), (11, 4), (8, 7)):
        f.line([(80, 66), (80 + dx * .5, 66 + dy * .5 - 1), (80 + dx, 66 + dy)], 'ghost', tone=-.15)
    f.glow(84, 66, 12, '#7FB8E0', .45)
    # hood, long and forward, void inside
    f.poly([(36, 14), (46, 4), (58, 4), (68, 12), (74, 24), (72, 36), (62, 40), (48, 40), (38, 30)], 'shroud', bulge=5)
    f.poly([(56, 14), (66, 14), (72, 24), (70, 34), (60, 36), (54, 26)], 'shroud', flat=0, edge=False)
    # the face: a pale drawn skull far back in the hood
    f.poly([(58, 18), (65, 17), (69, 23), (68, 31), (63, 34), (59, 30), (57, 24)], 'ghost', bulge=3, tone=-.18)
    f.pix([(61, 21), (62, 21), (66, 21), (67, 21), (61, 22), (66, 22)], 'ghost', flat=0, edge=False)
    f.pix([(62, 22), (67, 22)], 'ghost', emit='#E6F4FF', edge=False)
    f.pix([(61, 23), (66, 23)], 'ghost', emit='#6FA8D8', edge=False)
    f.line([(61, 28), (67, 28)], 'ghost', flat=0, edge=False); f.pix([(62, 29), (64, 29), (66, 29)], 'ghost', flat=4, edge=False)
    f.line([(60, 31), (64, 37)], 'ghost', flat=1, edge=False)
    f.glow(64, 22, 14, '#9FD0F4', .8)
    # near arm: long sleeve, skeletal hand with long fingers reaching at the heroes
    f.limb((50, 42), (64, 40), 4, 3, 'shroud')
    f.limb((64, 40), (80, 34), 3, 2.5, 'shroud')
    f.poly([(76, 30), (84, 31), (82, 40), (74, 40)], 'shroud', tone=.05, bulge=2)
    f.ell((80, 31, 87, 38), 'ghost', bulge=2, tone=-.1)
    for dx, dy, ln in ((1, -1.2, 13), (1, -.5, 16), (1, .1, 17), (1, .7, 14), (.4, 1, 9)):
        n = math.hypot(dx, dy); ex, ey = 84 + dx / n * ln, 35 + dy / n * ln
        mx, my = 84 + dx / n * ln * .55, 35 + dy / n * ln * .55 - 1
        f.line([(84, 35), (mx, my), (ex, ey + 1.5)], 'ghost', tone=-.05)
    f.glow(92, 34, 16, '#7FB8E0', .55)
    im, lights = f.render()
    import numpy as np
    from engine import BAY
    a = np.array(im).astype(float)
    yy = np.arange(H)[:, None]
    fade = np.clip((yy - 84) / 36, 0, 1)
    keep = BAY >= fade * 1.05
    a[..., 3] = np.where(keep, a[..., 3], 0)
    a[..., 3] = np.where(yy > 60, a[..., 3] * .9, a[..., 3])
    from PIL import Image
    return Image.fromarray(a.astype(np.uint8)), lights


def ghoul():
    f = Fig(seed=73, ox=12)
    # far leg
    f.limb((42, 80), (32, 98), 4, 3, 'rot', tone=-.28)
    f.limb((32, 98), (26, 118), 2.6, 2, 'rot', tone=-.28)
    f.poly([(20, 117), (30, 116), (36, 124), (18, 124)], 'rot', tone=-.32, bulge=2)
    # far arm hanging almost to the ground, long claws
    f.limb((58, 40), (62, 68), 2.8, 2.2, 'rot', tone=-.28)
    f.ell((59, 65, 65, 71), 'rot', tone=-.28, bulge=1.5)
    f.limb((62, 68), (68, 94), 2.2, 1.8, 'rot', tone=-.28)
    for dx in (-3, -1, 1, 3):
        f.line([(68, 94), (68 + dx * .5, 100), (68 + dx * 1.2 + 1, 106)], 'bruise', tone=-.05)
    # hunched torso: high bony back, sunken chest, bloated belly
    f.poly([(40, 82), (37, 66), (40, 50), (47, 38), (55, 32), (64, 33), (70, 39), (68, 47), (64, 55), (62, 66), (58, 76), (48, 84)], 'rot', bulge=6)
    f.poly([(50, 58), (61, 56), (63, 67), (57, 77), (48, 78), (46, 66)], 'bloat', bulge=5, tex=1.4)
    for y in (40, 44, 48): f.line([(58, y), (64, y + 2), (68, y + 6)], 'rot', flat=1, edge=False)       # ribs under skin
    for x, y in ((40, 46), (44, 39), (49, 34), (55, 31)): f.pix([(x, y)], 'rot', flat=5, edge=False); f.pix([(x + 1, y + 1)], 'rot', flat=1, edge=False)
    f.line([(42, 44), (50, 40), (54, 48)], 'rot', flat=1, edge=False)                                  # shoulder blade
    f.line([(48, 62), (54, 70), (52, 78)], 'bruise', flat=1, edge=False); f.line([(58, 60), (60, 72)], 'bruise', flat=1, edge=False)
    f.ell((54, 64, 58, 67), 'bruise', flat=2, edge=False); f.ell((44, 70, 49, 73), 'bruise', flat=1, edge=False)
    # soaked rags clinging to the hips
    f.poly([(44, 36), (52, 33), (46, 52), (42, 70), (44, 84), (40, 80), (38, 92), (36, 82), (33, 88), (34, 70), (37, 52)], 'rags', bulge=3)
    f.poly([(40, 76), (58, 76), (57, 84), (54, 82), (52, 92), (49, 84), (45, 90), (41, 84)], 'rags', bulge=2, tone=-.08)
    # near leg, bent
    f.limb((48, 82), (58, 100), 4.5, 3.2, 'rot', tone=-.08)
    f.ell((54, 96, 62, 104), 'rot', tone=-.05, bulge=2)
    f.limb((58, 100), (55, 118), 3, 2.2, 'rot', tone=-.08)
    f.poly([(50, 116), (60, 115), (68, 124), (48, 124)], 'rot', tone=-.12, bulge=2)
    # head thrust forward and low under the shoulders, jaw unhinged
    f.limb((64, 36), (72, 42), 4, 3, 'rot', tone=-.05)
    f.poly([(68, 36), (74, 32), (81, 33), (85, 38), (85, 45), (80, 48), (72, 48), (68, 43)], 'rot', bulge=3.5, tone=.06)
    f.poly([(72, 47), (82, 47), (86, 56), (83, 61), (76, 59), (72, 53)], 'rot', bulge=2, tone=-.05)
    f.poly([(76, 45), (86, 44), (86, 55), (80, 56), (75, 49)], 'blood', flat=0, edge=False)
    for x in (77, 79, 81, 83, 85): f.line([(x, 45), (x, 46 + (x % 2))], 'teeth', flat=4, edge=False)
    for x in (79, 82, 84): f.line([(x, 56), (x, 54 - (x % 2))], 'teeth', flat=3, edge=False)
    f.pix([(80, 37), (81, 37), (82, 38), (79, 38)], 'rot', flat=0, edge=False)
    f.pix([(81, 38)], 'teeth', emit='#E2E2C8', edge=False); f.pix([(80, 38)], 'teeth', emit='#8C8C76', edge=False)
    # wet hair hanging over the skull
    for x in range(66, 82, 2):
        ln = 10 + (x * 7) % 8
        f.line([(x, 33), (x + 1 + (x % 3), 33 + ln * .5), (x + (x % 4), 33 + ln)], 'hair', tone=-.05)
    # near arm reaching for the heroes, hooked claws
    f.limb((66, 40), (76, 56), 3, 2.4, 'rot')
    f.ell((73, 53, 79, 59), 'rot', bulge=1.5)
    f.limb((76, 56), (90, 60), 2.4, 2, 'rot')
    f.ell((88, 57, 95, 64), 'rot', bulge=2)
    for dx, dy in ((7, -5), (8, -2), (8, 1), (6, 4)):
        f.line([(93, 60), (93 + dx * .6, 60 + dy * .6 - 1), (93 + dx, 60 + dy + 1)], 'bruise', tone=.2)
    # water drips
    for (x, y) in ((64, 76), (88, 66), (40, 90), (78, 62), (54, 100), (70, 92)):
        f.pix([(x, y), (x, y + 2)], 'ghost', flat=4, edge=False)
    return f.render()


def drowned():
    """A villager pulled out of the river after a week: bloated, grey-blue, wrapped in weed."""
    f = Fig(seed=91, ox=10)
    # far leg, dragging
    f.limb((46, 80), (40, 100), 4.2, 3.4, 'drown', tone=-.3)
    f.limb((40, 100), (36, 119), 3, 2.4, 'drown', tone=-.3)
    f.poly([(30, 118), (40, 117), (44, 124), (28, 124)], 'drown', tone=-.34, bulge=2)
    # far arm hanging forward, swollen hand
    f.limb((60, 44), (68, 66), 3.6, 3, 'drown', tone=-.26)
    f.limb((68, 66), (76, 82), 3, 2.6, 'drown', tone=-.26)
    f.ell((73, 79, 81, 88), 'drown', tone=-.24, bulge=2)
    # bloated torso, belly pushed out, torn shirt clinging
    f.poly([(42, 84), (38, 68), (40, 52), (46, 40), (55, 34), (65, 35), (70, 42), (71, 54), (70, 68), (64, 80), (52, 86)], 'drown', bulge=7)
    f.poly([(50, 56), (66, 54), (70, 66), (64, 78), (52, 80), (47, 68)], 'bloat', bulge=6, tex=1.5)
    f.poly([(42, 40), (56, 34), (52, 52), (46, 70), (48, 82), (42, 86), (38, 70), (39, 52)], 'linen', bulge=3, tone=-.25)
    f.poly([(60, 36), (68, 38), (66, 50), (62, 44)], 'linen', bulge=2, tone=-.3)
    for (x, y) in ((44, 60), (46, 74), (40, 80)): f.line([(x, y), (x + 2, y + 6)], 'rags', flat=1, edge=False)
    f.ell((56, 62, 60, 66), 'bruise', flat=2, edge=False); f.ell((62, 70, 66, 73), 'bruise', flat=1, edge=False)
    # trousers to the knee, soaked dark
    f.poly([(42, 80), (64, 80), (66, 94), (58, 98), (52, 90), (46, 98), (40, 94)], 'rags', bulge=3)
    # near leg
    f.limb((56, 88), (60, 104), 4.6, 3.6, 'drown', tone=-.08)
    f.limb((60, 104), (58, 119), 3.4, 2.6, 'drown', tone=-.1)
    f.poly([(52, 117), (62, 116), (70, 124), (50, 124)], 'drown', tone=-.14, bulge=2)
    # head lolling forward and to the side, mouth open, milky eyes
    f.limb((64, 38), (70, 34), 4.5, 4, 'drown', tone=-.05)
    f.poly([(64, 24), (72, 20), (80, 22), (84, 29), (83, 38), (77, 42), (69, 41), (64, 34)], 'drown', bulge=4, tone=.08)
    f.poly([(74, 35), (81, 35), (80, 41), (75, 41)], 'blood', flat=0, edge=False)
    f.pix([(76, 28), (77, 28), (81, 29)], 'ghost', emit='#9FC4C8', edge=False); f.pix([(76, 29), (81, 30)], 'drown', flat=0, edge=False)
    for x in (66, 68, 70, 72, 74, 76):                      # wet hair plastered down the face
        ln = 12 + (x * 5) % 9
        f.line([(x, 21), (x - 1 + (x % 3), 21 + ln * .5), (x - 2 + (x % 4), 21 + ln)], 'hair', tone=-.05)
    # near arm reaching out
    f.limb((66, 42), (78, 54), 3.6, 3, 'drown')
    f.limb((78, 54), (92, 56), 3, 2.6, 'drown')
    f.ell((90, 52, 98, 60), 'drown', bulge=2, tone=.04)
    for dx, dy in ((6, -4), (7, -1), (7, 2), (5, 5)):
        f.line([(96, 56), (96 + dx * .6, 56 + dy * .6), (96 + dx, 56 + dy)], 'drown', tone=.1)
    # river weed over the shoulders and trailing from the arms
    for (pts) in ([(48, 36), (52, 46), (50, 58), (53, 70)], [(56, 34), (60, 44), (58, 52)], [(80, 56), (82, 66), (80, 74), (82, 82)], [(70, 66), (72, 76), (70, 86)], [(44, 82), (42, 92), (45, 102)]):
        f.line(pts, 'weed', w=2, tone=.05)
    for (x, y) in ((50, 40), (59, 40), (81, 62), (71, 72)): f.pix([(x, y), (x + 1, y + 1)], 'weed', flat=5, edge=False)
    # water running off
    for (x, y) in ((82, 70), (96, 64), (60, 86), (46, 104), (74, 92), (88, 66), (66, 108), (40, 110)):
        f.pix([(x, y), (x, y + 2), (x, y + 3)], 'ghost', flat=4, edge=False)
    return f.render()


def drowned_fisherman():
    """A tall drowned fisherman in a rotten oilskin, gaff hook in hand, his net still dragging behind him."""
    f = Fig(seed=97, ox=6)
    # the net, hanging from the far hand and dragging along the ground behind him
    import random as _r
    rr = _r.Random(5)
    hand = (52, 74)
    ends = [(16 + k * 5, 123 - (k % 2)) for k in range(7)]            # where the strands touch the ground
    strands = []
    for (ex, ey) in ends:
        pts = []
        for t in (0, .25, .5, .75, 1):
            sag = math.sin(t * math.pi) * 6
            pts.append((hand[0] + (ex - hand[0]) * t - sag * .6 + rr.uniform(-1, 1), hand[1] + (ey - hand[1]) * t + sag * .3))
        strands.append(pts); f.line(pts, 'net', tone=-.18)
    for t in (.3, .48, .64, .8, .93):                                 # cross strands, sagging between neighbours
        for a_, b_ in zip(strands[:-1], strands[1:]):
            i = int(t * 4); fa = t * 4 - i; i2 = min(4, i + 1)
            pa = (a_[i][0] + (a_[i2][0] - a_[i][0]) * fa, a_[i][1] + (a_[i2][1] - a_[i][1]) * fa)
            pb = (b_[i][0] + (b_[i2][0] - b_[i][0]) * fa, b_[i][1] + (b_[i2][1] - b_[i][1]) * fa)
            f.line([pa, ((pa[0] + pb[0]) / 2, (pa[1] + pb[1]) / 2 + 1.5), pb], 'net', tone=-.24)
    f.line([(14, 122), (22, 119), (34, 121), (46, 120)], 'weed', w=2, tone=-.05)
    for (x, y) in ((24, 112), (36, 116), (30, 104), (44, 108)): f.ell((x - 2, y - 2, x + 2, y + 2), 'oldskin', tone=-.1, bulge=1)   # cork floats
    # far leg
    f.limb((52, 82), (48, 102), 4, 3.2, 'oilskin', tone=-.3)
    f.limb((48, 102), (46, 120), 3, 2.6, 'drown', tone=-.32)
    f.poly([(40, 118), (50, 117), (54, 124), (38, 124)], 'leather', tone=-.3, bulge=2)
    # far arm holding the net
    f.limb((60, 40), (56, 60), 3.4, 2.8, 'oilskin', tone=-.28)
    f.limb((56, 60), (52, 72), 2.8, 2.4, 'drown', tone=-.28)
    f.ell((48, 69, 56, 77), 'drown', tone=-.28, bulge=2)
    # long oilskin coat, split and rotten at the hem
    f.poly([(48, 88), (46, 66), (48, 46), (54, 34), (64, 30), (74, 32), (78, 42), (78, 60), (80, 80), (76, 96), (70, 92), (66, 100), (60, 92), (54, 98)], 'oilskin', bulge=5)
    f.poly([(62, 34), (70, 34), (68, 60), (64, 84), (60, 60)], 'drown', bulge=3, tone=-.05)    # open coat: bare swollen chest
    for (x, y) in ((64, 44), (65, 52), (64, 60)): f.line([(x, y), (x + 4, y + 2)], 'drown', flat=1, edge=False)
    f.line([(60, 36), (58, 70), (56, 92)], 'oilskin', flat=1, edge=False); f.line([(72, 36), (74, 70), (72, 94)], 'oilskin', flat=1, edge=False)
    # near leg, high boot
    f.limb((66, 88), (70, 104), 4.4, 3.6, 'oilskin', tone=-.05)
    f.limb((70, 104), (70, 120), 3.6, 3.2, 'leather', tone=-.08)
    f.poly([(62, 117), (74, 116), (82, 124), (60, 124)], 'leather', tone=-.12, bulge=2)
    # sou'wester hat over a bloated face, jaw slack
    f.limb((68, 30), (72, 26), 4, 3.6, 'drown', tone=-.05)
    f.poly([(66, 18), (74, 14), (82, 16), (86, 23), (85, 31), (79, 35), (71, 34), (66, 28)], 'drown', bulge=4, tone=.06)
    f.poly([(78, 29), (84, 29), (83, 36), (78, 35)], 'blood', flat=0, edge=False)
    f.pix([(79, 22), (83, 23)], 'ghost', emit='#9FC4C8', edge=False)
    f.poly([(60, 16), (70, 8), (82, 7), (90, 12), (94, 18), (86, 17), (76, 15), (66, 18)], 'oilskin', bulge=3, tone=.1)
    f.poly([(66, 14), (72, 6), (82, 5), (86, 11), (76, 13)], 'oilskin', bulge=3, tone=.14)
    for x in (68, 70, 72): f.line([(x, 17), (x - 1, 26 + (x % 3) * 2)], 'hair', tone=-.05)
    # near arm raising the gaff hook
    f.limb((72, 36), (84, 44), 3.6, 3, 'oilskin')
    f.limb((84, 44), (92, 34), 3, 2.6, 'drown')
    f.ell((89, 30, 96, 37), 'drown', bulge=2, tone=.04)
    f.line([(86, 50), (92, 34), (100, 12)], 'wood', w=2, tone=.05)                              # gaff pole
    f.line([(100, 12), (103, 6), (108, 6), (110, 10), (107, 14)], 'rust', w=2, tone=.15)        # the hook
    f.pix([(107, 14)], 'rust', flat=5, edge=False)
    # weed and drips
    for pts in ([(56, 36), (58, 48), (55, 58)], [(76, 40), (79, 52), (77, 62)], [(54, 90), (52, 100)], [(74, 92), (76, 102)]):
        f.line(pts, 'weed', w=2, tone=.05)
    for (x, y) in ((92, 40), (80, 70), (60, 100), (86, 98), (52, 78), (96, 46), (70, 112)):
        f.pix([(x, y), (x, y + 2), (x, y + 3)], 'ghost', flat=4, edge=False)
    return f.render()


def thief():
    """A night-cutpurse of Ashford: looting the houses the dead have emptied. Low stalking crouch,
    hood and scarf, two knives, a shuttered lantern at the hip, a sack with the chapel's silver candlestick."""
    f = Fig(seed=113, ox=8)
    # cloak behind, ragged hem trailing back
    f.poly([(50, 42), (40, 48), (30, 62), (22, 82), (18, 100), (24, 98), (26, 106), (32, 100), (36, 108), (40, 98), (46, 94), (48, 72)], 'soot', tone=-.08, bulge=4)
    # loot sack on the back with the candlestick poking out
    f.poly([(33, 50), (36, 49), (32, 36), (30, 36)], 'silver', bulge=1, tone=.12)
    f.ell((28, 40, 34, 44), 'silver', bulge=1, tone=.15)
    f.poly([(26, 33), (35, 33), (33, 37), (28, 37)], 'silver', bulge=1.2, tone=.18)
    f.poly([(29, 26), (32, 26), (32, 33), (29, 33)], 'linen', bulge=1, tone=.25)
    f.pix([(30, 25)], 'linen', emit='#2A2420', edge=False)
    f.ell((24, 46, 46, 72), 'linen', tone=-.2, bulge=5)
    f.line([(30, 50), (38, 47), (44, 50)], 'net', w=2, tone=-.05)
    # far leg (back), long stride
    f.limb((46, 80), (36, 98), 4, 3.2, 'leather', tone=-.2)
    f.limb((36, 98), (32, 117), 3.2, 2.6, 'soot', tone=-.14)
    f.poly([(27, 116), (38, 115), (42, 124), (25, 124)], 'soot', tone=-.3, bulge=2)
    # far arm: reverse-grip knife held low
    f.limb((58, 46), (62, 62), 3.2, 2.6, 'soot', tone=-.25)
    f.limb((62, 62), (70, 66), 2.6, 2.2, 'soot', tone=-.25)
    f.ell((68, 63, 74, 69), 'skin', tone=-.3, bulge=1.5)
    blade(f, (70, 68), (67, 81), 1.3, 'bsteel', tone=-.05, fuller=False)
    f.line([(68, 64), (73, 63)], 'leather', w=2, tone=-.1)
    # torso leaning forward: leather jerkin
    f.poly([(44, 84), (41, 70), (44, 56), (50, 45), (60, 42), (68, 47), (67, 60), (62, 74), (58, 86)], 'leather', bulge=6, tone=.1)
    f.line([(52, 46), (50, 60), (52, 78)], 'leather', flat=1, edge=False)
    for y in (52, 58, 64, 70): f.pix([(53, y), (54, y)], 'leather', flat=4, edge=False)
    # belt, purses, buckle
    f.line([(42, 77), (60, 74)], 'leather', w=3, tone=-.15)
    f.pix([(52, 75), (53, 75)], 'gold', flat=4, edge=False)
    f.ell((54, 76, 61, 85), 'leather', tone=-.05, bulge=2.5)
    f.pix([(57, 76), (58, 76)], 'gold', flat=5, edge=False)
    # ring of keys and picks
    f.ell((47, 79, 51, 83), 'silver', flat=3, edge=False)
    for dx, ln in ((-1, 5), (1, 6), (2, 4)): f.line([(49 + dx, 83), (49 + dx * 1.5, 83 + ln)], 'silver', tone=.05)
    # shuttered lantern at the hip, a slit of warm light
    f.line([(44, 77), (42, 82)], 'rust', w=1)
    f.poly([(38, 82), (45, 82), (46, 93), (37, 93)], 'rust', bulge=1.5, tone=.05)
    f.line([(39, 87), (44, 87)], 'rust', emit='#F2B65A', w=1, edge=False)
    f.pix([(40, 88), (43, 88)], 'rust', emit='#B8742E', edge=False)
    f.glow(41, 88, 9, '#E8A050', .55)
    # near leg, bent forward into the lunge
    f.limb((52, 82), (66, 96), 4.8, 3.8, 'leather', tone=.02)
    f.ell((62, 92, 70, 100), 'leather', tone=-.1, bulge=2)
    f.limb((66, 96), (62, 117), 3.6, 2.8, 'soot', tone=.06)
    f.line([(63, 102), (66, 104)], 'leather', w=1, flat=1, edge=False)
    f.line([(62, 108), (65, 110)], 'leather', w=1, flat=1, edge=False)
    f.poly([(56, 115), (66, 114), (75, 121), (75, 124), (55, 124)], 'soot', tone=-.14, bulge=2)
    # cloak over the shoulders
    f.poly([(46, 44), (56, 38), (66, 40), (70, 48), (62, 52), (54, 50), (46, 56), (42, 52)], 'soot', bulge=3, tone=.08)
    # hood, pulled low and forward
    f.poly([(58, 34), (62, 24), (70, 19), (79, 20), (85, 27), (86, 37), (82, 46), (72, 49), (63, 46)], 'soot', bulge=4, tone=.14)
    f.poly([(58, 34), (52, 30), (48, 36), (54, 40)], 'soot', bulge=2, tone=-.1)
    # face in shadow, scarf over nose and mouth
    f.poly([(72, 29), (81, 28), (84, 34), (82, 39), (73, 39)], 'skin', tone=-.34, bulge=1.5)
    f.poly([(71, 37), (84, 35), (86, 41), (81, 47), (72, 46)], 'oxblood', bulge=2, tone=.02)
    f.line([(74, 41), (83, 39)], 'oxblood', flat=1, edge=False)
    f.pix([(79, 32), (82, 32)], 'skin', emit='#D9D2BC', edge=False)
    f.pix([(78, 32), (81, 32)], 'skin', emit='#4A3A30', edge=False)
    f.line([(76, 30), (79, 30)], 'hair', flat=1, edge=False)
    # near arm thrusting the long knife toward the heroes
    f.limb((64, 48), (74, 60), 4.2, 3.4, 'soot', tone=.12)
    f.ell((70, 55, 79, 64), 'soot', bulge=1.5, tone=.1)
    f.limb((74, 60), (87, 57), 3.4, 2.6, 'leather', tone=.12)
    f.ell((85, 53, 92, 60), 'skin', tone=-.1, bulge=1.5)
    f.line([(89, 52), (89, 61)], 'leather', w=2, tone=-.05)
    blade(f, (91, 56), (113, 48), 2.3, 'steel', notches=(.35, .6), tone=.12)
    f.line([(89, 52), (92, 61)], 'gold', w=2, tone=-.05)
    return f.render()


# =====================================================================  HUMANS (face right)
def bandit():
    """Road bandit: a big brute in rusty mail and a fur mantle, charging with a bearded axe."""
    f = Fig(seed=131, ox=10)
    # back leg
    f.limb((46, 80), (38, 100), 5.2, 4.2, 'leather', tone=-.22)
    f.limb((38, 100), (30, 118), 4.2, 3.4, 'leather', tone=-.26)
    f.poly([(22, 114), (35, 114), (38, 124), (19, 124)], 'leather', tone=-.32, bulge=2)
    # back arm: grips the haft low
    f.limb((46, 48), (46, 62), 4.6, 4, 'skin', tone=-.2)
    f.limb((46, 62), (56, 68), 4, 3.4, 'skin', tone=-.2)
    f.poly([(43, 58), (50, 58), (52, 66), (44, 66)], 'leather', bulge=1.5, tone=-.2)
    # torso: rusty mail, belly forward
    f.poly([(40, 44), (62, 41), (71, 56), (70, 74), (64, 84), (42, 84), (37, 64)], 'rmail', bulge=7)
    f.poly([(41, 74), (68, 72), (66, 86), (43, 86)], 'leather', bulge=2, tone=-.05)
    f.poly([(40, 72), (69, 70), (69, 75), (40, 77)], 'oxblood', bulge=1.5, tone=.05)
    f.poly([(46, 76), (52, 76), (50, 92), (45, 90)], 'oxblood', bulge=1, tone=-.05)
    # front leg, lunging
    f.limb((56, 82), (70, 98), 5.6, 4.6, 'leather', tone=-.05)
    f.ell((65, 93, 75, 103), 'leather', tone=-.02, bulge=2)
    f.limb((70, 98), (72, 118), 4.4, 3.6, 'fur', tone=-.05)
    f.poly([(64, 114), (77, 114), (86, 121), (86, 124), (63, 124)], 'leather', tone=-.12, bulge=2)
    # fur mantle on the shoulders
    f.poly([(36, 46), (46, 38), (60, 36), (70, 42), (72, 50), (62, 50), (50, 52), (40, 58)], 'fur', bulge=4, tone=.05)
    for x, y in ((42, 50), (50, 46), (58, 44), (66, 47)): f.pix([(x, y), (x + 1, y + 2)], 'fur', flat=1, edge=False)
    # the axe: haft from low hand up across the body, bearded head high and forward
    f.line([(48, 76), (90, 24)], 'wood', w=3, bulge=1)
    f.poly([(84, 18), (92, 22), (104, 20), (108, 30), (104, 42), (96, 36), (90, 32)], 'steel', bulge=2, tone=.05)
    f.line([(104, 21), (108, 31), (104, 41)], 'steel', flat=5, edge=False)
    f.pix([(97, 28), (99, 33)], 'rust', flat=2, edge=False)
    f.pix([(105, 34), (106, 36)], 'blood', flat=2, edge=False)
    f.line([(88, 24), (92, 30)], 'leather', w=2)
    # front arm: bare, bracer, hand high on the haft
    f.limb((62, 47), (74, 56), 5, 4.2, 'skin', tone=-.05)
    f.limb((74, 56), (80, 41), 4.2, 3.6, 'skin', tone=.02)
    f.poly([(75, 47), (82, 48), (80, 55), (74, 53)], 'leather', bulge=1.5)
    f.line([(66, 50), (70, 54)], 'oxblood', w=2, tone=.1)
    f.ell((77, 37, 85, 45), 'skin', bulge=2)
    f.ell((52, 64, 60, 71), 'skin', tone=-.12, bulge=2)
    # head: nasal helm, thick beard, mouth open in a roar
    f.poly([(58, 36), (68, 36), (69, 46), (57, 46)], 'skin', tone=-.25, bulge=2)
    f.poly([(56, 30), (59, 22), (66, 19), (73, 22), (75, 30), (72, 38), (62, 40)], 'skin', tone=-.06, bulge=3)
    f.poly([(57, 32), (67, 31), (76, 34), (74, 43), (66, 48), (58, 44), (55, 36)], 'fur', bulge=2.5, tone=-.12)
    f.poly([(68, 34), (73, 34), (72, 39), (69, 39)], 'blood', flat=0, edge=False)
    f.pix([(69, 34), (71, 34)], 'teeth', flat=3, edge=False)
    f.line([(66, 25), (73, 27)], 'hair', w=1, flat=0, edge=False)
    f.pix([(71, 28)], 'linen', flat=3, edge=False); f.pix([(70, 28)], 'skin', flat=0, edge=False)
    f.pix([(74, 29), (75, 30)], 'skin', flat=2, edge=False)
    f.poly([(57, 24), (60, 14), (66, 11), (73, 13), (76, 20), (75, 25), (57, 26)], 'bsteel', bulge=3)
    f.poly([(71, 22), (74, 22), (74, 31), (72, 31)], 'bsteel', bulge=1, tone=.1)
    f.line([(58, 25), (75, 24)], 'rust', flat=2, edge=False)
    f.pix([(63, 15), (68, 13)], 'steel', flat=4, edge=False)
    return f.render()


def bandit_crossbow():
    """Bandit crossbowman: hooded, padded coat, aiming over the heads of his friends."""
    f = Fig(seed=137, ox=10)
    # cloak tail
    f.poly([(42, 44), (34, 60), (30, 84), (34, 98), (40, 92), (44, 100), (48, 86), (48, 60)], 'rustcl', tone=-.22, bulge=3)
    # back leg
    f.limb((46, 82), (40, 100), 4.4, 3.6, 'leather', tone=-.2)
    f.limb((40, 100), (36, 118), 3.6, 3, 'leather', tone=-.24)
    f.poly([(29, 114), (40, 114), (43, 124), (26, 124)], 'leather', tone=-.3, bulge=2)
    # quiver of bolts on the hip
    f.poly([(36, 66), (44, 64), (46, 86), (38, 88)], 'leather', bulge=2, tone=-.1)
    for x in (38, 40, 42): f.line([(x, 66), (x - 1, 60)], 'wood', w=1); f.pix([(x - 1, 59)], 'linen', flat=3, edge=False)
    # front leg
    f.limb((54, 82), (62, 100), 4.6, 3.8, 'leather', tone=-.06)
    f.limb((62, 100), (62, 118), 3.8, 3.2, 'leather', tone=-.1)
    f.poly([(56, 114), (66, 114), (74, 121), (74, 124), (55, 124)], 'leather', tone=-.16, bulge=2)
    # torso: quilted gambeson
    f.poly([(42, 46), (60, 44), (64, 58), (62, 84), (42, 86), (39, 64)], 'gambe', bulge=6)
    for y in (54, 62, 70, 78): f.line([(42, y), (62, y - 1)], 'gambe', flat=1, edge=False)
    f.poly([(41, 76), (63, 75), (63, 79), (41, 80)], 'leather', bulge=1.5)
    f.pix([(51, 77)], 'gold', flat=3, edge=False)
    # back arm: hand at the trigger
    f.limb((46, 48), (48, 60), 4, 3.4, 'gambe', tone=-.12)
    f.limb((48, 60), (60, 52), 3.4, 2.8, 'gambe', tone=-.08)
    f.ell((58, 48, 64, 55), 'skin', tone=-.1, bulge=1.5)
    # crossbow: stock along the cheek, steel prod at the front
    f.poly([(52, 46), (94, 43), (95, 47), (56, 52)], 'wood', bulge=1.5, tone=.05)
    f.line([(92, 32), (95, 38), (96, 45), (95, 52), (92, 58)], 'steel', w=2, bulge=1)
    f.line([(92, 33), (80, 45), (92, 57)], 'linen', w=1, flat=3, edge=False)
    f.line([(80, 44), (97, 43)], 'bsteel', w=1, flat=4, edge=False)
    f.poly([(96, 42), (100, 43), (96, 45)], 'steel', flat=5, edge=False)
    f.pix([(62, 50), (63, 51)], 'bsteel', flat=3, edge=False)
    # front arm under the stock
    f.limb((58, 48), (70, 58), 4, 3.4, 'gambe', tone=.02)
    f.limb((70, 58), (82, 48), 3.4, 2.8, 'gambe', tone=.04)
    f.ell((80, 45, 86, 52), 'skin', bulge=1.5)
    # head down to the stock, hood, one eye squinting
    f.poly([(56, 30), (66, 26), (73, 30), (74, 40), (70, 46), (60, 46), (55, 40)], 'skin', tone=-.15, bulge=3)
    f.line([(64, 33), (69, 33)], 'hair', w=1, flat=0, edge=False)
    f.pix([(69, 35)], 'linen', flat=3, edge=False); f.pix([(68, 35)], 'skin', flat=0, edge=False)
    f.line([(62, 41), (69, 40)], 'hair', flat=1, edge=False)
    f.line([(60, 38), (63, 43)], 'blood', flat=2, edge=False)
    f.poly([(50, 36), (52, 24), (60, 18), (70, 18), (76, 24), (77, 32), (73, 31), (68, 26), (60, 26), (56, 34), (56, 46), (50, 46)], 'rustcl', bulge=3, tone=.1)
    f.poly([(46, 44), (58, 42), (62, 48), (44, 50)], 'rustcl', bulge=2, tone=.05)
    return f.render()


def hooligan():
    """Town hooligan: a bald tough, shouting, a nail-studded cudgel swung back over his head."""
    f = Fig(seed=141, ox=12)
    # back leg
    f.limb((46, 82), (38, 100), 4.4, 3.6, 'woolbl', tone=-.2)
    f.limb((38, 100), (32, 118), 3.6, 3, 'woolbl', tone=-.24)
    f.poly([(25, 114), (36, 114), (39, 124), (22, 124)], 'leather', tone=-.3, bulge=2)
    # back arm raised with the cudgel
    f.limb((46, 48), (39, 35), 4.4, 3.8, 'linen', tone=-.1)
    f.limb((39, 35), (43, 21), 3.8, 3.2, 'skin', tone=-.08)
    f.poly([(41, 23), (47, 18), (24, 1), (18, 6), (19, 11)], 'wood', bulge=2.5, tone=-.22)
    f.ell((16, 0, 28, 12), 'wood', bulge=3, tone=-.2)
    for x, y in ((18, 3), (23, 1), (26, 6), (17, 9), (21, 11), (27, 2)): f.pix([(x, y)], 'steel', flat=5, edge=False)
    f.pix([(20, 6), (24, 9)], 'blood', flat=2, edge=False)
    f.ell((40, 17, 48, 25), 'skin', bulge=2)
    # torso: dirty linen shirt, leather vest, leaning in
    f.poly([(42, 46), (62, 44), (68, 58), (64, 84), (44, 86), (39, 64)], 'linen', bulge=6, tone=-.08)
    f.poly([(42, 48), (50, 46), (52, 84), (44, 86), (40, 66)], 'leather', bulge=3)
    f.poly([(58, 46), (64, 46), (66, 70), (60, 84)], 'leather', bulge=2, tone=-.05)
    f.poly([(42, 78), (65, 77), (65, 81), (42, 82)], 'leather', bulge=1.5, tone=-.15)
    f.pix([(52, 60), (53, 66)], 'linen', flat=4, edge=False)
    # front leg
    f.limb((56, 84), (68, 100), 4.6, 3.8, 'woolbl', tone=-.06)
    f.limb((68, 100), (68, 118), 3.8, 3.2, 'woolbl', tone=-.1)
    f.poly([(61, 114), (72, 114), (80, 121), (80, 124), (60, 124)], 'leather', tone=-.16, bulge=2)
    # front arm: rolled sleeve, fist thrust at the heroes
    f.limb((62, 48), (72, 58), 4.4, 3.8, 'linen', tone=.02)
    f.limb((72, 58), (84, 52), 3.8, 3.2, 'skin', tone=.04)
    f.ell((82, 47, 91, 56), 'skin', bulge=2.2, tone=.06)
    f.line([(84, 49), (84, 54)], 'skin', flat=1, edge=False); f.line([(87, 49), (87, 54)], 'skin', flat=1, edge=False)
    # thick neck, hunched shoulders
    f.poly([(56, 44), (60, 36), (72, 36), (74, 46)], 'skin', tone=-.18, bulge=2)
    # head: bald, stubble, broken nose, mouth wide open
    f.poly([(60, 27), (62, 20), (68, 17), (75, 19), (78, 26), (77, 36), (72, 41), (64, 40), (60, 34)], 'skin', bulge=3, tone=.02)
    f.poly([(62, 35), (70, 37), (76, 34), (75, 39), (70, 42), (63, 40)], 'skin', tone=-.24, bulge=1)
    f.poly([(71, 33), (77, 32), (76, 38), (71, 37)], 'blood', flat=0, edge=False)
    f.pix([(72, 33), (74, 33)], 'teeth', flat=3, edge=False)
    f.line([(68, 24), (76, 26)], 'hair', w=1, flat=0, edge=False)
    f.pix([(73, 27)], 'linen', flat=2, edge=False); f.pix([(74, 27)], 'skin', flat=0, edge=False)
    f.pix([(77, 28), (78, 29)], 'skin', flat=2, edge=False)
    f.pix([(62, 29), (62, 30)], 'skin', flat=1, edge=False)
    f.line([(64, 21), (67, 26)], 'blood', flat=2, edge=False)
    return f.render()


def brawler():
    """Tavern brawler: a big drunk with a belly, a broken bottle, and nothing left to lose."""
    f = Fig(seed=149, ox=12)
    # back leg
    f.limb((46, 84), (40, 102), 5, 4, 'mustard', tone=-.22)
    f.limb((40, 102), (36, 118), 4, 3.4, 'mustard', tone=-.26)
    f.poly([(28, 114), (40, 114), (43, 124), (25, 124)], 'leather', tone=-.3, bulge=2)
    # back arm: hanging tankard, sloshing
    f.limb((44, 50), (38, 64), 4.6, 4, 'linen', tone=-.12)
    f.limb((38, 64), (36, 76), 4, 3.4, 'skin', tone=-.1)
    f.poly([(30, 74), (40, 74), (40, 86), (30, 86)], 'bsteel', bulge=1.5)
    f.line([(40, 77), (43, 80), (40, 83)], 'bsteel', w=1)
    f.pix([(31, 73), (33, 72), (29, 75)], 'linen', flat=4, edge=False)
    # torso: big belly under an open shirt, braces
    f.poly([(40, 46), (62, 44), (66, 54), (68, 72), (64, 86), (44, 88), (38, 70)], 'linen', bulge=7, tone=-.06)
    f.ell((48, 58, 72, 88), 'skin', bulge=6, tone=-.06)
    f.ell((47, 56, 70, 86), 'linen', bulge=5, tone=-.08)
    f.poly([(55, 52), (62, 52), (66, 72), (60, 84), (56, 70)], 'skin', bulge=3, tone=-.02)
    f.line([(46, 48), (48, 86)], 'oxblood', w=2, bulge=1); f.line([(60, 46), (66, 84)], 'oxblood', w=2, bulge=1)
    f.poly([(43, 84), (66, 82), (65, 89), (44, 90)], 'mustard', bulge=2, tone=-.05)
    # front leg, knee bent, unsteady
    f.limb((58, 86), (68, 102), 5, 4.2, 'mustard', tone=-.06)
    f.limb((68, 102), (66, 118), 4.2, 3.4, 'mustard', tone=-.1)
    f.poly([(59, 114), (70, 114), (78, 121), (78, 124), (58, 124)], 'leather', tone=-.16, bulge=2)
    # front arm: broken bottle jabbed forward
    f.limb((62, 50), (74, 60), 4.6, 4, 'linen', tone=.02)
    f.limb((74, 60), (84, 56), 4, 3.4, 'skin', tone=.04)
    f.ell((82, 52, 90, 60), 'skin', bulge=2)
    f.poly([(88, 53), (92, 52), (102, 48), (106, 44), (104, 50), (108, 52), (102, 56), (92, 58), (88, 58)], 'glass', bulge=1.5, tone=.12)
    f.pix([(96, 52), (99, 51)], 'glass', flat=5, edge=False)
    f.pix([(105, 46), (106, 51)], 'glass', emit='#9ACAA8', edge=False)
    f.poly([(52, 50), (58, 40), (72, 40), (74, 50)], 'skin', tone=-.2, bulge=2)
    f.poly([(42, 50), (52, 44), (60, 48), (48, 54)], 'linen', bulge=2, tone=-.04)
    # head: red-faced, bleary, mouth twisted, a cut over the eye
    f.poly([(58, 32), (60, 24), (66, 21), (73, 23), (76, 31), (75, 41), (70, 46), (62, 45), (58, 39)], 'skin', bulge=3, tone=.06)
    f.poly([(72, 32), (77, 32), (77, 36), (73, 36)], 'woolred', flat=2, edge=False)
    f.line([(67, 29), (72, 29)], 'hair', w=1, flat=0, edge=False)
    f.pix([(70, 30)], 'linen', flat=1, edge=False); f.pix([(71, 30)], 'skin', flat=0, edge=False)
    f.line([(68, 41), (74, 39)], 'blood', flat=1, edge=False)
    f.line([(66, 24), (69, 27)], 'blood', flat=2, edge=False)
    f.poly([(58, 31), (59, 23), (65, 19), (73, 20), (76, 25), (71, 24), (63, 25), (60, 33)], 'rustcl', bulge=2.5, tone=.05)
    f.poly([(60, 38), (66, 42), (73, 43), (69, 47), (62, 46), (58, 41)], 'rustcl', bulge=2, tone=-.05)
    return f.render()


ALL = {'aldric': aldric, 'elira': elira, 'malachai': malachai, 'garron': garron,
       'skeleton': skeleton, 'wraith': wraith, 'ghoul': ghoul, 'drowned': drowned, 'drowned_fisherman': drowned_fisherman, 'thief': thief, 'bandit': bandit, 'bandit_crossbow': bandit_crossbow, 'hooligan': hooligan, 'brawler': brawler}
EXTRA = {'aldric_strike': lambda: aldric(strike=True)}
