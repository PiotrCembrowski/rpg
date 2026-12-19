"""Hooligan and tavern brawler at exploration scale (~56 px, 3/4 front, like the Ashford NPCs)."""
import numpy as np
from PIL import Image
import chars
import engine as E
from engine import Fig, ramp
E.MATS.update({
    'mustard': (ramp('#120F06', '#241E0C', '#3A3114', '#52451E', '#6A5A2A', '#847138'), 'cloth', .12),
    'glass': (ramp('#06100A', '#0C2014', '#14341F', '#1E4A2C', '#2C6640', '#4A8A5C'), 'metal', .06),
})

def finish(f):
    im, lights = f.render(rim=False, ambient=.34, diff=.66)
    a = np.array(im); ys, xs = np.where(a[..., 3] > 0)
    return im.crop((xs.min() - 1, ys.min() - 1, xs.max() + 2, 125))

def hooligan():
    f = Fig(seed=141, ox=16)
    # legs apart, weight forward
    f.limb((45, 100), (43, 119), 2.8, 2.4, 'wool_bl', tone=-.05)
    f.limb((51, 100), (54, 119), 2.8, 2.4, 'wool_bl', tone=-.15)
    f.poly([(39.5, 118), (46.5, 118), (47, 124), (39, 124)], 'leather', bulge=1.5)
    f.poly([(50.5, 119), (57, 119), (57.5, 124), (50, 124)], 'leather', bulge=1.5, tone=-.1)
    # torso: broad, shirt + open vest
    f.poly([(40, 79), (56, 79), (57, 92), (56, 103), (40, 103), (39, 92)], 'linen', bulge=5, tone=-.06)
    f.poly([(40, 80), (45, 80), (46, 102), (40, 103), (39, 92)], 'leather', bulge=2)
    f.poly([(51, 80), (56, 80), (57, 92), (56, 103), (50, 102)], 'leather', bulge=2, tone=-.05)
    f.poly([(39.5, 95), (56.5, 95), (56.5, 97), (39.5, 97)], 'leather', flat=1, bulge=1)
    # far arm: fist
    f.limb((40.5, 80), (38, 89), 2.2, 2, 'linen', tone=-.05); f.limb((38, 89), (38, 97), 2, 1.8, 'skin', tone=-.05)
    f.ell((36, 96, 40.5, 100.5), 'skin', bulge=1.2)
    # near arm: nailed cudgel over the shoulder
    f.limb((55.5, 80), (59, 88), 2.2, 2, 'linen'); f.limb((59, 88), (58, 82), 2, 1.8, 'skin')
    f.ell((56.5, 79, 60.5, 83.5), 'skin', bulge=1)
    f.poly([(57, 81), (60, 80), (66, 64), (62, 63)], 'wood', bulge=1.5, tone=-.15)
    f.ell((60, 60, 68, 68), 'wood', bulge=1.5, tone=-.12)
    for x, y in ((61, 62), (65, 61), (67, 65), (62, 66)): f.pix([(x, y)], 'steel', flat=5, edge=False)
    # neck + head: bald, stubble, scowl
    f.poly([(45.5, 75), (50.5, 75), (51.5, 80), (44.5, 80)], 'skin', tone=-.15)
    f.ell((43.5, 66.5, 52.5, 77.5), 'skin', bulge=2.5, tone=.08)
    f.poly([(44, 73), (52, 73), (51.5, 77.5), (48, 78.5), (44.5, 77.5)], 'skin', tone=-.22, bulge=1)
    f.line([(44.5, 70.5), (47, 71.5)], 'hair', flat=0, edge=False); f.line([(49, 71.5), (51.5, 70.5)], 'hair', flat=0, edge=False)
    f.pix([(45.5, 72), (50, 72)], 'linen', flat=2, edge=False)
    f.line([(46, 75.5), (50, 75.5)], 'blood', flat=0, edge=False)
    f.pix([(51, 68), (51, 69)], 'blood', flat=2, edge=False)
    return finish(f)

def brawler():
    f = Fig(seed=149, ox=16)
    f.limb((44.5, 101), (43, 119), 3, 2.5, 'mustard', tone=-.05)
    f.limb((51.5, 101), (54, 119), 3, 2.5, 'mustard', tone=-.15)
    f.poly([(39, 118), (46.5, 118), (47, 124), (38.5, 124)], 'leather', bulge=1.5)
    f.poly([(50.5, 119), (57.5, 119), (58, 124), (50, 124)], 'leather', bulge=1.5, tone=-.1)
    # big belly in an open shirt, braces
    f.poly([(40, 79), (56, 79), (59, 92), (58, 103), (38, 103), (37, 92)], 'linen', bulge=6, tone=-.06)
    f.ell((40, 86, 57, 104), 'linen', bulge=5, tone=-.02)
    f.poly([(46, 80), (50, 80), (52, 92), (48, 98), (45, 92)], 'skin', bulge=2, tone=-.02)
    f.line([(42.5, 80), (42, 102)], 'oxblood', w=1, flat=2); f.line([(53.5, 80), (54, 102)], 'oxblood', w=1, flat=2)
    f.poly([(38.5, 100), (57.5, 100), (57.5, 103), (38.5, 103)], 'mustard', bulge=1, tone=-.1)
    # far arm: tankard
    f.limb((40, 80), (37, 89), 2.3, 2.1, 'linen', tone=-.05); f.limb((37, 89), (36, 96), 2.1, 1.9, 'skin', tone=-.05)
    f.poly([(32.5, 95), (38, 95), (38, 101), (32.5, 101)], 'bsteel', bulge=1)
    f.pix([(33, 94), (35, 94)], 'linen', flat=4, edge=False)
    # near arm: broken bottle held low and ready
    f.limb((56, 80), (60, 88), 2.3, 2.1, 'linen'); f.limb((60, 88), (61, 96), 2.1, 1.9, 'skin')
    f.ell((59, 95, 63, 99.5), 'skin', bulge=1)
    f.poly([(60, 99), (63, 99), (64, 106), (62.5, 104.5), (61.5, 107), (60, 104)], 'glass', bulge=1, tone=.15)
    # head: red face, ginger hair and stubble
    f.poly([(45.5, 75), (50.5, 75), (51.5, 80), (44.5, 80)], 'skin', tone=-.15)
    f.ell((43.5, 66.5, 52.5, 77.5), 'skin', bulge=2.5, tone=.1)
    f.pix([(47, 73), (48, 73), (47, 74)], 'woolred' if 'woolred' in E.MATS else 'oxblood', flat=3, edge=False)
    f.pix([(45, 71.5), (49.5, 71.5)], 'hair', flat=0, edge=False)
    f.line([(46, 76), (49.5, 75.5)], 'blood', flat=0, edge=False)
    f.poly([(43, 71), (43.5, 66.5), (46, 65), (51, 65), (53, 67.5), (53, 71.5), (51.5, 68.5), (45, 68.5)], 'hair_red', bulge=2)
    f.poly([(44, 74), (52, 74), (51, 78), (48, 79), (45, 78)], 'hair_red', bulge=1.5, tone=-.1)
    return finish(f)

if __name__ == '__main__':
    a = hooligan(); b = brawler()
    a.save('out/npc_hooligan.png'); b.save('out/npc_brawler.png')
    others = [Image.open(f'/home/claude/gout/ashen-vow-godot-handoff/godot/assets/sprites/npc/{n}.png') for n in ('npc_watchman', 'npc_patron')] + [Image.open('out/npc_thief.png')]
    ims = [a, b] + others
    Wd = sum(i.width + 8 for i in ims); Hd = max(i.height for i in ims) + 4
    sh = Image.new('RGBA', (Wd, Hd), (40, 46, 40, 255)); x = 4
    for i in ims: sh.alpha_composite(i, (x, Hd - i.height - 2)); x += i.width + 8
    sh.resize((Wd * 6, Hd * 6), Image.NEAREST).save('/tmp/hool_town_x6.png'); print(a.size, b.size)
