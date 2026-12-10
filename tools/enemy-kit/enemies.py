"""Enemy sprites for The Light and Dark: the Drowned, the Skeleton and the Wraith.

Each sprite is 40×64 like the heroes (feet on row 60, bottom-centre anchor),
flat colours with a 1 px #0e0c0b outline and light from the left.

A sprite is drawn as:
  1. a symmetric base: 64 rows of 20 characters (the left half), mirrored;
  2. patches (x, y, text) for everything that isn't symmetric ('.' = leave);
  3. automatic shading: the right third of each horizontal run of a shaded
     material switches to its shadow colour;
  4. automatic outline: transparent pixels touching the sprite turn #0e0c0b.

    python3 enemies.py ../../assets/sprites/enemies          # PNGs
    python3 enemies.py ../../assets/sprites/enemies --preview out.png
"""
import sys
from pathlib import Path

from PIL import Image

W, H = 40, 64
OUTLINE = (14, 12, 11, 255)


def hx(c, a=255):
    return (int(c[1:3], 16), int(c[3:5], 16), int(c[5:7], 16), a)


class Sprite:
    def __init__(self, name, half, palette, shade, patches=(), alpha=None):
        assert len(half) == H, f'{name}: {len(half)} rows'
        self.name = name
        self.grid = []
        for y, row in enumerate(half):
            assert len(row) == W // 2, f'{name} row {y}: {len(row)} chars: {row!r}'
            self.grid.append(list(row + row[::-1]))
        for x, y, text in patches:
            for i, ch in enumerate(text):
                if ch != '.' and 0 <= x + i < W:
                    self.grid[y][x + i] = ' ' if ch == '_' else ch
        self.palette = palette
        self.shade = shade
        self.alpha = alpha or {}

    def shaded(self):
        g = [row[:] for row in self.grid]
        for y in range(H):
            x = 0
            while x < W:
                ch = self.grid[y][x]
                if ch not in self.shade:
                    x += 1
                    continue
                x1 = x
                while x1 < W and self.grid[y][x1] == ch:
                    x1 += 1
                n = x1 - x
                k = n // 3 if n >= 3 else 0
                for i in range(x1 - k, x1):
                    g[y][i] = self.shade[ch]
                x = x1
        return g

    def image(self):
        g = self.shaded()
        im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
        filled = [[ch not in '. ' for ch in row] for row in g]
        for y in range(H):
            for x in range(W):
                ch = g[y][x]
                if ch in '. ':
                    continue
                if ch == 'A':
                    im.putpixel((x, y), OUTLINE)
                else:
                    im.putpixel((x, y), hx(self.palette[ch], self.alpha.get(ch, 255)))
        for y in range(H):
            for x in range(W):
                if filled[y][x] or g[y][x] == ' ':
                    continue
                if any(0 <= x + dx < W and 0 <= y + dy < H and filled[y + dy][x + dx] and g[y + dy][x + dx] not in self.alpha
                       for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                    im.putpixel((x, y), OUTLINE)
        return im


# ---- The Drowned ------------------------------------------------------------
# Bloated, blue-grey, weed in its hair, lake water still running off it.
DROWNED = Sprite(
    'drowned',
    [
        '....................',  # 0
        '....................',
        '....................',
        '....................',
        '....................',
        '....................',  # 5
        '................HHHH',
        '..............HHHHHH',
        '.............HHHHHHH',
        '............HHHHHSSS',
        '............HHHSSSSS',  # 10
        '............HHSSSSSS',
        '............HHSSEESS',
        '............HHSSEPSS',
        '............HHSSSSSS',
        '............HHSSSSSS',  # 15
        '............HHSSSSMM',
        '............HWSSSSMT',
        '............HWSSSSMM',
        '............HWHSSSSS',
        '.............WH..SSS',  # 20
        '.............WW..SSS',
        '...........CCCCCCSSS',
        '.........CCCCCCCCSSS',
        '........CCCCCCCCCCSS',
        '........CCCCCCCCCCCC',  # 25
        '........CCCCCCCCCCCC',
        '........CCCCCCCCCCCC',
        '........CCCCCCCCCCCC',
        '........CCCCCCCCCCCC',
        '.......CCCCCCCCCCCCC',  # 30
        '.......CCCCCCCCCCCCC',
        '.......CCCCCCCCCCCCC',
        '.......CCCCCCCCCCCCC',
        '.......CCCCCCCCCCCCC',
        '.......CCCCCCCCCCCCC',  # 35
        '.......CCCCCCCCCCCCC',
        '.......CCSCCCSCCCSCC',
        '........SSSSSSSSSSSS',
        '........RRRRRRRRRRRR',
        '.........LLLLLLLLLLL',  # 40
        '.........LLLLLLLLLLL',
        '..........LLLLLLLLLL',
        '...........LLLLLLL..',
        '...........LLLLLLL..',
        '...........LLLLLLL..',  # 45
        '...........LLLLLLL..',
        '...........LLLLLLL..',
        '...........LLLLLLL..',
        '...........LLLLLLL..',
        '...........LLLLLLL..',  # 50
        '...........LLLLLLL..',
        '...........LLLLLLL..',
        '...........LLLLLLL..',
        '...........LSLLSLL..',
        '............SSSSS...',  # 55
        '............SSSSS...',
        '............SSSSS...',
        '...........SSSSSS...',
        '..........SSSSSSS...',
        '..........SSSSSSS...',  # 60
        '....................',
        '....................',
        '....................',
    ],
    {
        'S': '#8fa898', 's': '#62796e', 'H': '#1f2a22', 'W': '#4f6b2e', 'w': '#7a9440',
        'E': '#0a0d0e', 'P': '#d6e6b8', 'M': '#2a1418', 'T': '#b8b09a',
        'C': '#4d5566', 'c': '#323848', 'R': '#8a7a5e', 'r': '#5e5240',
        'L': '#3b3a36', 'l': '#262522', 'N': '#c8c0a8', 'D': '#8fb4c4', 'K': '#0a0d0e',
    },
    {'S': 's', 'C': 'c', 'L': 'l', 'R': 'r'},
    patches=[
        # Left arm (its right) reaching out, limp clawed hand.
        (5, 24, 'CCC'),
        (4, 25, 'CCCC'),
        (4, 26, 'CCCC'),
        (4, 27, 'SCS.'),
        (3, 28, 'SSSS'),
        (3, 29, 'SSSS'),
        (2, 30, 'SSSS'),
        (2, 31, 'SSSS'),
        (1, 32, 'SSSSS'),
        (1, 33, 'SSSSS'),
        (1, 34, 'N.N.N'),
        (1, 36, '..D..'),
        (3, 39, 'D'),
        # Gap so the arm gets its own outline against the body.
        (7, 27, '_'), (7, 28, '_'), (7, 29, '_'),
        (6, 30, '_'), (6, 31, '_'), (7, 32, '_'), (7, 33, '_'), (7, 34, '_'),
        # Right arm (its left) hanging long, dripping.
        (32, 24, 'CC'),
        (32, 25, 'CCC'),
        (33, 26, 'CCC'),
        (33, 27, 'CSC'),
        (34, 28, 'SS'), (34, 29, 'SS'), (34, 30, 'SS'), (34, 31, 'SS'), (34, 32, 'SS'),
        (34, 33, 'SS'), (34, 34, 'SS'), (34, 35, 'SS'), (34, 36, 'SS'), (34, 37, 'SS'),
        (34, 38, 'SS'), (34, 39, 'SS'), (34, 40, 'SS'), (33, 41, 'SSS'), (33, 42, 'SSSS'),
        (33, 43, 'SSSS'), (33, 44, 'SSSS'), (33, 45, 'N.N.'),
        (34, 48, 'D'), (35, 52, 'D'), (34, 56, 'D'),
        (32, 30, '__'), (32, 31, '__'), (32, 32, '__'), (32, 33, '__'), (32, 34, '__'),
        (32, 35, '__'), (32, 36, '__'), (32, 37, '__'), (32, 38, '__'), (32, 39, '__'),
        (32, 40, '_'), (32, 41, '_'),
        # Weed over the head and draped on the left shoulder; wet hair ends.
        (16, 6, 'wW'), (21, 7, 'W'), (13, 8, 'W'),
        (11, 22, 'WWw'), (10, 23, 'WwW'), (9, 24, 'Ww'), (9, 25, 'W'), (10, 26, 'W'), (10, 27, 'w'),
        (26, 19, 'W'), (26, 20, 'H'), (27, 20, 'D'), (13, 22, 'D'),
        # Ribs showing through a tear, a bloated belly button, a dark wound.
        (22, 28, 'S.S'), (22, 29, 'SsS'), (22, 30, 'S.S'),
        (15, 33, 'K'),
        # Uneven legs: the left drags, one trouser leg torn shorter.
        (11, 51, 'LSLLSLL'),
        (11, 52, 'SSSSSSS'),
        (11, 53, '.SSSSS.'),
        (11, 54, '.SSSSS.'),
        (25, 58, 'SSSSSS'), (25, 59, 'SSSSSSS'), (25, 60, 'SSSSSSS'),
        (10, 60, 'SNSNS'),
    ],
)

# ---- The Skeleton ------------------------------------------------------------
# Bones, a rotted tabard, a notched rusty sword and a split shield; red eyes.
SKELETON = Sprite(
    'skeleton',
    [
        '....................',  # 0
        '....................',
        '....................',
        '....................',
        '................BBBB',
        '..............BBBBBB',  # 5
        '.............BBBBBBB',
        '.............BBBBBBB',
        '.............BBBBBBB',
        '.............BBKKKBB',
        '.............BBKKRBB',  # 10
        '.............BBKKKBB',
        '..............BBBBBK',
        '..............BBBBBB',
        '...............BTKTK',
        '...............BBBBB',  # 15
        '.................BBB',
        '..................BB',
        '...........BBBBB..BB',
        '..........BBBBBBBBBB',
        '..........BB..BB..BB',  # 20
        '..........BB.BBBB.BB',
        '..........BB.....KBB',
        '..........BB.BBBBKBB',
        '..........BB.....KBB',
        '..........BB.BBBBKBB',  # 25
        '..........BB.....KBB',
        '..........BB..BBBKBB',
        '..........BB.....KBB',
        '..........BB.....KBB',
        '.........BB......KBB',  # 30
        '.........BB.......BB',
        '.........BB.......BB',
        '.........BB.......BB',
        '.........BB.....GGGG',
        '.........BB....GGGGG',  # 35
        '........BBBB...GGGGG',
        '........BBBB..BGGGGG',
        '..............BGGGGG',
        '..............BBGGGG',
        '..............BB.GGG',  # 40
        '..............BB.GGG',
        '..............BB.GGG',
        '..............BB.GG.',
        '..............BB....',
        '..............BBB...',  # 45
        '..............BBB...',
        '..............BB....',
        '..............BB....',
        '..............BB....',
        '..............BB....',  # 50
        '..............BB....',
        '..............BB....',
        '..............BB....',
        '..............BB....',
        '..............BB....',  # 55
        '..............BB....',
        '..............BB....',
        '.............BBB....',
        '............BBBB....',
        '...........BBBBB....',  # 60
        '....................',
        '....................',
        '....................',
    ],
    {
        'B': '#d8d4c4', 'b': '#a29c88', 'K': '#1c1916', 'R': '#c43a2a', 'T': '#e8e4d6',
        'G': '#5a2a22', 'g': '#3e1c18', 'S': '#9a958c', 's': '#6a665f', 'U': '#7a4a2e', 'u': '#54321f',
        'H': '#4a3220', 'h': '#33231a', 'M': '#8e6f34',
    },
    {'B': 'b', 'G': 'g', 'H': 'h'},
    patches=[
        # Its eyes: a red ember in the left socket too.
        (16, 10, 'R'),
        # Sword in its right hand (viewer's left): hilt at the hand, blade up.
        (8, 36, 'BBBB'), (8, 37, 'BBBB'),
        (7, 38, 'MMMMMM'),
        (9, 39, 'SS'), (9, 40, 'SS'), (9, 41, 'SU'), (9, 42, 'SS'), (9, 43, 'SS'), (9, 44, 'US'),
        (9, 45, 'SS'), (9, 46, 'S.'), (9, 47, 'SS'), (9, 48, 'SU'), (9, 49, 'SS'), (9, 50, 'SS'),
        (9, 51, 'SS'), (9, 52, 'SS'), (10, 53, 'S'),
        # Split round shield on the other arm.
        (28, 26, 'HHHH'), (27, 27, 'HHHHHH'), (26, 28, 'HHHMHHHH'), (26, 29, 'HHMMMHHH'),
        (26, 30, 'HHHMHH.H'), (26, 31, 'HHHHH.HH'), (27, 32, 'HHHH.H'), (28, 33, 'HHH.'),
        # Loose ribs end in the tabard; spine shows through the hole.
        (18, 40, 'K'), (21, 40, 'K'),
        # Tattered hem.
        (16, 43, 'G.G'), (22, 43, 'G.G'), (17, 44, 'G'),
        # Bony feet splayed.
        (10, 60, 'BB'),
    ],
)

# ---- The Wraith (evil ghost) --------------------------------------------------
# A hooded, wailing shape of grave-light; it has no legs, only a fraying tail.
WRAITH = Sprite(
    'wraith',
    [
        '....................',  # 0
        '....................',
        '................GGGG',
        '..............GGGGGG',
        '.............GGGGGGG',
        '............GGGGGGGG',  # 5
        '............GGGDDDDD',
        '...........GGGDDDDDD',
        '...........GGDDDDDDD',
        '...........GGDDKKDDD',
        '...........GGDKKKDDD',  # 10
        '...........GGDDKKDDD',
        '...........GGDDDDDDD',
        '...........GGGDDDKKK',
        '...........GGGDDDKKK',
        '...........GGGDDDDKK',  # 15
        '..........GGGGDDDDDD',
        '.........GGGGGGDDDDD',
        '........GGGGGGGGGGGG',
        '.......GGGGGGGGGGGGG',
        '......GGGGGGGGGGGGGG',  # 20
        '......GGGGGGGGGGGGGG',
        '.....GGGGGGGGGGGGGGG',
        '.....GGGGGGGGGGGGGGG',
        '....GGGGGGGGGGGGGGGG',
        '....GGGGGGGGGGGGGGGG',  # 25
        '...GGGGGGGGGGGGGGGGG',
        '...GGGGGGGGGGGGGGGGG',
        '...GGGG.GGGGGGGGGGGG',
        '..GGGG..GGGGGGGGGGGG',
        '..GGG...GGGGGGGGGGGG',  # 30
        '..GGG...GGGGGGGGGGGG',
        '.GGG....GGGGGGGGGGGG',
        '.GGG.....GGGGGGGGGGG',
        '.GG......GGGGGGGGGGG',
        '..G......GGGGGGGGGGG',  # 35
        '..........GGGGGGGGGG',
        '..........GGGGGGGGGG',
        '..........GGGGGGGGGG',
        '...........GGGGGGGGG',
        '...........GGGGGGGGG',  # 40
        '............GGGGGGGG',
        '............GGGGGGGG',
        '.............GGGGGGG',
        '.............GGGGGGG',
        '..............GGGGGG',  # 45
        '..............GGGGGG',
        '...............GGGGG',
        '...............GGGGG',
        '................GGGG',
        '................GGGG',  # 50
        '.................GGG',
        '.................GGG',
        '..................GG',
        '..................GG',
        '...................G',  # 55
        '....................',
        '....................',
        '....................',
        '....................',
        '....................',  # 60
        '....................',
        '....................',
        '....................',
    ],
    {
        'G': '#a9c4b8', 'g': '#6f8c84', 'D': '#16201e', 'K': '#050707', 'E': '#e6f86a',
        'F': '#b8ccc4', 'C': '#c43a2a', 'I': '#e8f4ee',
    },
    {'G': 'g'},
    patches=[
        # Slanted burning eyes in the dark of the hood; a fanged, gaping maw.
        (14, 9, 'E'), (15, 10, 'EE'), (25, 9, 'E'), (23, 10, 'EE'),
        (15, 9, 'D'), (24, 9, 'D'),
        (18, 12, 'KKKK'), (17, 13, 'KIKKIK'), (16, 14, 'KKKKKKKK'), (16, 15, 'KKKKKKKK'),
        (17, 16, 'KKKKKK'), (18, 17, 'KIIK'),
        # Long clawed hands at the ends of the sleeves.
        (1, 36, 'II'), (1, 37, 'I.I'), (1, 38, 'I.I'), (1, 39, 'I..'),
        (37, 36, 'II'), (36, 37, 'I.I'), (36, 38, 'I.I'), (38, 39, 'I'),
        # The hood's peak and ragged sleeve edges.
        (19, 1, 'GG'), (2, 30, '.'), (37, 30, '.'),
        # A seam of grave-light down the front.
        (19, 22, 'II'), (19, 26, 'II'), (19, 30, 'II'),
        # The tail curls to one side and frays (dithered, see alpha).
        (23, 49, '.'), (22, 51, 'FF'), (23, 52, 'F.F'), (24, 53, 'F.F'), (25, 54, '.F'),
        (18, 56, 'F.F.'), (19, 57, '.F'), (17, 57, 'F'),
    ],
    # F is the frayed tail: half transparent and left without an outline.
    alpha={'F': 150},
)

SPRITES = [DROWNED, SKELETON, WRAITH]


def main():
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    images = {s.name: s.image() for s in SPRITES}
    for name, im in images.items():
        im.save(out / f'{name}.png')
    if '--preview' in sys.argv:
        path = sys.argv[sys.argv.index('--preview') + 1]
        scale = 8
        sheet = Image.new('RGBA', (W * scale * len(images) + 20 * (len(images) - 1), H * scale), (34, 30, 38, 255))
        for i, im in enumerate(images.values()):
            sheet.alpha_composite(im.resize((W * scale, H * scale), Image.NEAREST), (i * (W * scale + 20), 0))
        sheet.save(path)


if __name__ == '__main__':
    main()
