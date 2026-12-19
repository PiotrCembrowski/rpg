"""The Thief at exploration scale (~56 px, 3/4 front, like the other Ashford NPCs)."""
import numpy as np
from PIL import Image
import chars  # registers town materials
import engine as E
from engine import Fig, ramp
E.MATS.update({
    'soot': (ramp('#070606', '#100E0D', '#1A1715', '#26221E', '#342E28', '#453D35'), 'cloth', .14),
    'silver': (ramp('#16171A', '#2C2E33', '#4A4D54', '#6E727A', '#9A9EA6', '#C8CCD2'), 'metal', .08),
})

def thief(lantern_open=False):
    f = Fig(seed=113, ox=16)
    # sack over the far shoulder, candlestick poking out
    f.ell((34, 74, 44, 90), 'linen', tone=-.18, bulge=3)
    f.line([(38, 75), (36, 66)], 'silver', w=1, tone=.15)
    f.poly([(34, 65), (39, 65), (38, 67), (35, 67)], 'silver', bulge=1, tone=.2)
    f.line([(36, 62), (36, 64)], 'linen', w=1, flat=5)
    # cloak behind, short and ragged
    f.poly([(41, 79), (55, 79), (58, 104), (55, 108), (52, 104), (48, 110), (44, 104), (40, 108), (38, 104)], 'soot', tone=-.12, bulge=4)
    # legs: slight crouch, far knee bent
    f.limb((45, 100), (43, 110), 2.6, 2.3, 'soot', tone=-.02)
    f.limb((43, 110), (44.5, 119), 2.3, 2.1, 'soot', tone=-.06)
    f.limb((51, 100), (54, 110), 2.6, 2.3, 'soot', tone=-.12)
    f.limb((54, 110), (53, 119), 2.3, 2.1, 'soot', tone=-.16)
    f.poly([(40.5, 118), (47, 118), (47.5, 124), (40, 124)], 'leather', bulge=1.5, tone=-.1)
    f.poly([(50, 119), (56, 119), (56.5, 124), (49.5, 124)], 'leather', bulge=1.5, tone=-.2)
    # jerkin, leaning a little forward
    f.poly([(42, 80), (54, 79), (56, 92), (55, 102), (41, 102), (40, 92)], 'leather', bulge=5, tone=.08)
    f.line([(48, 82), (48, 101)], 'leather', flat=1, edge=False)
    for y in (85, 89, 93): f.pix([(49, y)], 'leather', flat=4, edge=False)
    # belt with purses, keys and the shuttered lantern
    f.poly([(40.5, 95), (55.5, 95), (55.5, 97), (40.5, 97)], 'leather', flat=1, bulge=1)
    f.pix([(48, 96)], 'gold', flat=4, edge=False)
    f.ell((51, 96, 55, 101), 'leather', bulge=1.5, tone=.05); f.pix([(53, 97)], 'gold', flat=5, edge=False)
    f.ell((43, 97, 46, 100), 'silver', flat=3, edge=False); f.pix([(45, 101), (46, 102)], 'silver', flat=4, edge=False)
    f.poly([(38, 97), (42, 97), (42.5, 103), (37.5, 103)], 'rust', bulge=1)
    glow = '#FFC870' if lantern_open else '#E8A050'
    f.line([(38.5, 100), (41.5, 100)], 'rust', emit=glow, edge=False)
    if lantern_open:
        f.pix([(39, 99), (40, 99), (41, 99), (39, 101), (40, 101), (41, 101)], 'rust', emit='#F2B65A', edge=False)
    f.glow(40, 100, 14 if lantern_open else 7, '#E8A050', .9 if lantern_open else .5)
    # far arm: hand low near the purse
    f.limb((41.5, 81), (39.5, 89), 2, 1.8, 'soot', tone=-.05); f.limb((39.5, 89), (40.5, 96), 1.8, 1.6, 'soot', tone=-.05)
    f.ell((39, 95, 42, 98.5), 'skin', bulge=1, tone=-.05)
    # near arm: knife held forward and low
    f.limb((54.5, 81), (58, 89), 2.1, 1.9, 'soot'); f.limb((58, 89), (60, 96), 1.9, 1.7, 'leather', tone=.08)
    f.ell((58.5, 94.5, 61.5, 98), 'skin', bulge=1)
    f.poly([(60.5, 95), (61.5, 95), (64.5, 103), (63.5, 104)], 'steel', bulge=1, tone=.2)
    f.pix([(60, 96), (61, 94)], 'gold', flat=3, edge=False)
    # hood up, scarf over nose and mouth, eyes catching the light
    f.poly([(46.5, 76), (49.5, 76), (49.5, 80), (46.5, 80)], 'skin', tone=-.3)
    f.ell((43.5, 67, 52.5, 77.5), 'skin', bulge=2.5, tone=-.12)
    f.poly([(43, 72.5), (53, 72), (53, 78), (48, 80), (43.5, 78)], 'oxblood', bulge=2, tone=.05)
    f.line([(44, 75), (52, 74.5)], 'oxblood', flat=1, edge=False)
    f.pix([(45, 71), (49, 71)], 'skin', emit='#D9D2BC', edge=False)
    f.pix([(46, 71), (50, 71)], 'skin', emit='#3A2E26', edge=False)
    f.poly([(41.5, 69), (44, 63.5), (49, 62), (53, 64), (55, 69), (55.5, 78), (53, 81), (53, 70), (44, 70), (43.5, 80), (41, 78)], 'soot', bulge=3, tone=.1)
    f.poly([(42, 79), (54, 79), (57, 83), (39, 83)], 'soot', bulge=2, tone=.04)
    im, lights = f.render(rim=False, ambient=.34, diff=.66)
    a = np.array(im); ys, xs = np.where(a[..., 3] > 0)
    return im.crop((xs.min() - 1, ys.min() - 1, xs.max() + 2, 125))

if __name__ == '__main__':
    a = thief(); b = thief(True)
    a.save('out/npc_thief.png'); b.save('out/npc_thief_lantern.png')
    import glob
    others = [Image.open(f'/home/claude/gout/ashen-vow-godot-handoff/godot/assets/sprites/npc/{n}.png') for n in ('npc_watchman', 'player_aldric_idle', 'npc_hooded')]
    ims = [a, b] + others
    Wd = sum(i.width + 8 for i in ims); Hd = max(i.height for i in ims) + 4
    sh = Image.new('RGBA', (Wd, Hd), (40, 46, 40, 255)); x = 4
    for i in ims: sh.alpha_composite(i, (x, Hd - i.height - 2)); x += i.width + 8
    sh.resize((Wd * 6, Hd * 6), Image.NEAREST).save('/tmp/thief_town_x6.png'); print(a.size, b.size)
