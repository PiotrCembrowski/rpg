"""Exploration-scale characters (~56 px tall, 3/4 front view facing the camera) using the battle shading engine."""
import numpy as np
from PIL import Image
import engine as E
from engine import Fig, ramp
E.MATS.update({
    'wool_br': (ramp('#120D0A', '#22180F', '#36271A', '#4C3826', '#634B33', '#7C6044'), 'cloth', .1),
    'wool_gr': (ramp('#0B0F0B', '#151D16', '#223024', '#304232', '#405642', '#566E56'), 'cloth', .1),
    'wool_bl': (ramp('#0A0C12', '#141A26', '#20293A', '#2E3A50', '#3E4E68', '#536682'), 'cloth', .1),
    'wool_red': (ramp('#120707', '#240C0C', '#3A1514', '#521F1C', '#6A2A26', '#843A32'), 'cloth', .1),
    'apron': (ramp('#1E1C18', '#36322A', '#504A3E', '#6C6454', '#8A806C', '#A89C86'), 'cloth', .08),
    'dress': (ramp('#0E0A12', '#1C1426', '#2C2038', '#3E2C4C', '#523A62', '#6A4C7A'), 'cloth', .1),
    'hair_bl': (ramp('#1E1608', '#3A2C12', '#5A461E', '#7C642E', '#A08A44', '#C4AE62'), 'cloth', .1),
    'hair_red': (ramp('#1A0806', '#34120A', '#521E10', '#702C16', '#8E3C1E', '#AE5028'), 'cloth', .1),
    'hair_br': (ramp('#0C0806', '#1A120C', '#2A1E14', '#3C2A1C', '#4E3826', '#644830'), 'cloth', .1),
    'hair_wh': (ramp('#2A2826', '#4A4744', '#6A6662', '#8C8782', '#ACA7A0', '#C8C4BC'), 'cloth', .08),
})
SK = {'fair': 'skin', 'old': 'oldskin'}


def npc(coat='wool_br', legs='leather', boots='leather', skin='skin', hair='hair_br', hair_style='short', beard=None,
        robe=False, apron=False, hood=None, cape=None, belt='leather', hold=None, seed=3, female=False, armor=False, bald=False):
    f = Fig(seed=seed, ox=16)
    cx = 48
    # cape behind
    if cape:
        f.poly([(40, 79), (56, 79), (60, 110), (57, 116), (39, 116), (36, 110)], cape, tone=-.15, bulge=4)
    # legs / boots
    if not robe:
        f.limb((45, 100), (44.5, 119), 2.6, 2.2, legs, tone=-.05)
        f.limb((51, 100), (52, 119), 2.6, 2.2, legs, tone=-.15)
        f.poly([(41, 118), (47, 118), (47.5, 124), (40.5, 124)], boots, bulge=1.5)
        f.poly([(49.5, 119), (55, 119), (55.5, 124), (49, 124)], boots, bulge=1.5, tone=-.1)
    else:
        f.poly([(41, 118), (46, 118), (46.5, 124), (40, 124)], boots, bulge=1.5)
    # torso
    if robe:
        f.poly([(42, 79), (54, 79), (57, 96), (60, 122), (36, 122), (39, 96)], coat, bulge=5)
        f.line([(48, 96), (47, 121)], coat, flat=1, edge=False); f.line([(53, 98), (55, 121)], coat, flat=1, edge=False)
    elif female:
        f.poly([(42, 79), (54, 79), (55, 92), (53, 96), (58, 120), (38, 120), (43, 96), (41, 92)], coat, bulge=5)
        f.line([(46, 100), (44, 119)], coat, flat=1, edge=False); f.line([(51, 100), (53, 119)], coat, flat=1, edge=False)
    else:
        f.poly([(42, 79), (54, 79), (56, 92), (55, 103), (41, 103), (40, 92)], coat, bulge=5)
        f.line([(48, 82), (48, 103)], coat, flat=1, edge=False)
    if armor:
        f.poly([(42, 80), (54, 80), (55, 94), (41, 94)], 'mail', bulge=4)
        f.poly([(43, 82), (53, 82), (53, 100), (48, 103), (43, 100)], cape or 'oxblood', bulge=3)
        f.line([(48, 85), (48, 96)], 'gold', flat=3, edge=False); f.line([(45, 89), (51, 89)], 'gold', flat=3, edge=False)
    if apron:
        f.poly([(43, 88), (53, 88), (54, 112), (42, 112)], 'apron', bulge=2)
    if belt and not robe:
        f.poly([(40.5, 94), (55.5, 94), (55.5, 96), (40.5, 96)], belt, flat=1, bulge=1)
        f.pix([(48, 95)], 'gold', flat=4, edge=False)
    elif belt:
        f.line([(40, 94), (56, 94)], belt, flat=2)
    # arms
    ha = {'lantern': ((56, 79), (59, 88), (60, 97)), 'book': ((56, 79), (57, 87), (52, 90)), 'mug': ((56, 79), (58, 87), (56, 90)),
          'staff': ((56, 79), (59, 87), (59, 93)), None: ((56, 79), (57.5, 89), (57, 99)), 'pray': ((56, 79), (55, 88), (49, 89))}[hold]
    f.limb((41.5, 80), (39.5, 89), 2, 1.8, coat, tone=-.05); f.limb((39.5, 89), (39.5, 98), 1.8, 1.6, coat, tone=-.05)
    f.ell((38, 97, 41, 101), skin, bulge=1, tone=.1)
    f.limb((54.5, 80), ha[1], 2, 1.8, coat); f.limb(ha[1], ha[2], 1.8, 1.6, coat)
    f.ell((ha[2][0] - 1.5, ha[2][1] - 1.5, ha[2][0] + 1.5, ha[2][1] + 2), skin, bulge=1)
    if hold == 'lantern':
        f.line([(60, 99), (60, 102)], 'bsteel'); f.poly([(57.5, 102), (62.5, 102), (63, 110), (57, 110)], 'bsteel', bulge=1)
        f.pix([(59, 104), (60, 104), (61, 104), (59, 106), (60, 106), (61, 106), (60, 105), (59, 105), (61, 105)], 'gold', emit='#FFC870', edge=False)
        f.glow(60, 105, 14, '#FFB050', .9)
    if hold == 'book':
        f.poly([(46, 88), (54, 87), (55, 93), (47, 94)], 'oxblood', bulge=1); f.line([(47, 93), (55, 92)], 'linen', flat=4, edge=False)
    if hold == 'mug':
        f.poly([(54, 86), (58, 86), (58, 92), (54, 92)], 'bsteel', bulge=1)
    if hold == 'staff':
        f.line([(59, 66), (59, 124)], 'wood', w=1, flat=3)
    # neck, head
    f.poly([(46.5, 76), (49.5, 76), (49.5, 80), (46.5, 80)], skin, tone=-.12)
    f.ell((43.5, 67, 52.5, 77.5), skin, bulge=2.5, tone=.1)
    # face (looking toward the camera, slightly left)
    f.pix([(45, 72), (49, 72)], 'hair', flat=0, edge=False)
    f.pix([(45, 71), (49, 71)], skin, flat=1, edge=False)
    f.pix([(47, 73), (47, 74)], skin, flat=1, edge=False)
    f.line([(46, 75.5), (48, 75.5)], skin, flat=1, edge=False)
    if beard:
        f.poly([(43.5, 73), (52.5, 73), (51.5, 78), (48, 80), (44.5, 78)], beard, bulge=2)
        f.line([(46, 75.5), (49, 75.5)], beard, flat=0, edge=False)
    if hood:
        f.poly([(42, 68), (45, 64), (51, 64), (54, 68), (55, 78), (52, 80), (52, 71), (44, 71), (44, 80), (41, 78)], hood, bulge=3)
        f.poly([(43, 79), (53, 79), (56, 82), (40, 82)], hood, bulge=2)
    elif not bald:
        if hair_style == 'short':
            f.poly([(43, 71), (43.5, 67), (46, 65.5), (51, 65.5), (53, 67.5), (53, 72), (51.5, 69), (45, 69)], hair, bulge=2)
        elif hair_style == 'long':
            f.poly([(42.5, 72), (43.5, 66.5), (46, 65), (51, 65), (53.5, 67), (54, 84), (51.5, 80), (52, 70), (45, 69), (44.5, 80), (42, 84)], hair, bulge=2.5)
        elif hair_style == 'bun':
            f.poly([(43, 71), (43.5, 67), (46, 65.5), (51, 65.5), (53, 67.5), (53, 72), (51.5, 69), (45, 69)], hair, bulge=2)
            f.ell((49, 62, 54, 67), hair, bulge=1.5)
    else:
        f.line([(43.5, 71), (43.5, 74)], hair, w=1); f.line([(52.5, 71), (52.5, 74)], hair, w=1)
    im, lights = f.render(rim=False, ambient=.34, diff=.66)
    a = np.array(im); ys, xs = np.where(a[..., 3] > 0)
    im = im.crop((xs.min() - 1, ys.min() - 1, xs.max() + 2, 125))
    return im


PRESETS = {
    'aldric': dict(coat='bsteel', legs='bsteel', boots='bsteel', armor=True, cape='oxblood', hair='hair_br', beard=None, seed=11),
    'barkeep': dict(coat='wool_br', apron=True, bald=True, hair='hair_br', beard='hair_br', hold='mug', seed=4),
    'patron': dict(coat='wool_gr', hair='hair_bl', hold='mug', seed=5),
    'maid': dict(coat='dress', female=True, hair='hair_bl', hair_style='long', apron=True, seed=6),
    'hooded': dict(coat='rags', robe=True, hood='hair', seed=7),
    'priest': dict(coat='cassock', robe=True, skin='oldskin', hair='hair_wh', bald=True, hold='book', belt='stole', seed=8),
    'elder': dict(coat='wool_bl', skin='oldskin', hair='hair_wh', beard='hair_wh', hold='book', robe=True, seed=9),
    'scholar': dict(coat='moss', female=True, hair='hair_red', hair_style='long', hold='book', seed=10),
    'oldwoman': dict(coat='dress', female=True, skin='oldskin', hair='hair_wh', hair_style='bun', hold='staff', seed=12),
    'watchman': dict(coat='wool_red', legs='leather', hair='hair_br', beard='hair_br', hold='lantern', seed=13),
    'herbalist': dict(coat='wool_gr', robe=True, hood='moss', skin='oldskin', seed=14, hold='pray'),
    'boy': dict(coat='wool_bl', hair='hair_bl', seed=15),
}


def make(name, **kw):
    d = dict(PRESETS[name]); d.update(kw); return npc(**d)


if __name__ == '__main__':
    ims = [make(n) for n in PRESETS]
    W = sum(i.width + 6 for i in ims); H = max(i.height for i in ims)
    sheet = Image.new('RGBA', (W, H), (30, 26, 24, 255)); x = 0
    for i in ims: sheet.alpha_composite(i, (x, H - i.height)); x += i.width + 6
    sheet.resize((W * 5, H * 5), Image.NEAREST).save('npcs_x5.png'); print(W, H)
