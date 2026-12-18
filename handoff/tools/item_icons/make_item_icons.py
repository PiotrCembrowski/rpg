"""Item icons for THE ASHEN VOW consumables (godot/assets/items/<id>.png).

Hand-placed 16x16 pixel art: each icon is a grid of palette letters ('.' = clear), drawn
1:1 and then given an optional soft glow ring around its silhouette. The game draws them
at whole-number scales with nearest filtering; nothing is resampled here.

    python3 handoff/tools/item_icons/make_item_icons.py [--preview out.png]
"""
import argparse
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "..", "..", "godot", "assets", "items"))

# Shared colours: outline, cork, glass neck.
BASE = {
    "k": "#1c1418",
    "C": "#b98a55", "c": "#7a5030",
    "G": "#7d8d98", "g": "#c8d8e0",
    "o": "#c9a24a", "O": "#f0d890",
}

ICONS = {
    # Red glass bottle, glowing red draught.
    "health_potion": dict(
        colors={"R": "#8c1622", "r": "#d0283a", "h": "#ff8a7a", "y": "#ffd6c8"},
        glow=[("#ff4a3a", 0.30)],
        rows=[
            "................",
            "......kkkk......",
            "......kCck......",
            "......kkkk......",
            "......kGgk......",
            "......kGgk......",
            ".....kkrrkk.....",
            "....kRrrrrRk....",
            "...kRrhrrrrRk...",
            "...kRhyrrrrRk...",
            "...kRhrrrrrRk...",
            "...kRrrrrrrRk...",
            "...kRRrrrrRRk...",
            "....kRRRRRRk....",
            ".....kkkkkk.....",
            "................",
        ]),
    # Larger, gilded flask: gold stopper, collar, band and foot.
    "greater_health_potion": dict(
        colors={"R": "#7a1020", "r": "#d42a3c", "h": "#ff9080", "y": "#ffe0d0"},
        glow=[("#ff4a3a", 0.38)],
        rows=[
            "......oOOo......",
            "......kOok......",
            "......kkkk......",
            "......kGgk......",
            ".....kooook.....",
            "....kkRrrRkk....",
            "...kRRrrrrRRk...",
            "..kRrhrrrrrrRk..",
            "..kRhyrrrrrrRk..",
            "..kOoOoOoOoOok..",
            "..kRhrrrrrrrRk..",
            "..kRrrrrrrrrRk..",
            "..kRRrrrrrrRRk..",
            "...kRRRRRRRRk...",
            "....kooOOook....",
            "................",
        ]),
    # Small vial of luminous blue-white water with a gold cross.
    "holy_water": dict(
        colors={"B": "#4a78c0", "b": "#a8d0ff", "w": "#f2faff", "x": "#e0b850"},
        glow=[("#cfe8ff", 0.40)],
        rows=[
            "................",
            ".....kkkkk......",
            ".....kCcck......",
            ".....kkkkk......",
            ".....kGwgk......",
            "....kkGwgkk.....",
            "....kwbbbbk.....",
            "....kwbxbbk.....",
            "....kbxxxbk.....",
            "....kbbxbbk.....",
            "....kbbxbbk.....",
            "....kBbbbBk.....",
            "....kBBBBBk.....",
            ".....kkkkk......",
            "................",
            "................",
        ]),
    # Ornate vial: gold finial, collar and foot; golden-white water; a strong two-ring glow.
    "greater_holy_water": dict(
        colors={"B": "#c8a860", "b": "#f6ebc0", "w": "#ffffff", "x": "#a07820"},
        glow=[("#fff2b0", 0.50), ("#ffe890", 0.16)],
        rows=[
            "......oOo.......",
            ".....kOoOk......",
            ".....kkkkk......",
            ".....kGwgk......",
            "....kooOook.....",
            "....kwwbbbk.....",
            "....kwbxbbk.....",
            "....kbxxxbk.....",
            "....kbbxbbk.....",
            "....kbbxbbk.....",
            "....kBbbbBk.....",
            "....kBBBBBk.....",
            "...koOoOoOok....",
            "...kkkkkkkkk....",
            "................",
            "................",
        ]),
    # Square green bottle with a parchment label.
    "antidote": dict(
        colors={"E": "#2a5e28", "e": "#4fa34a", "h": "#a8e08a", "l": "#d8c8a0", "n": "#3a6a30"},
        glow=[],
        rows=[
            "................",
            "......kkkk......",
            "......kCck......",
            "......kkkk......",
            "......kGgk......",
            "....kkkeekkk....",
            "....kEeeeeEk....",
            "....kEheeeEk....",
            "....kEllllEk....",
            "....kElnnlEk....",
            "....kEllllEk....",
            "....kEheeeEk....",
            "....kEEeeEEk....",
            "....kkkkkkkk....",
            "................",
            "................",
        ]),
    # Pale violet draught in a silver-stoppered teardrop bottle.
    "purification_elixir": dict(
        colors={"V": "#7a6a9e", "v": "#bcaee0", "w": "#f4f0ff", "s": "#9aa0b0", "S": "#e4e6f0"},
        glow=[("#d8ccff", 0.30)],
        rows=[
            "................",
            ".......SS.......",
            "......kSsk......",
            "......kkkk......",
            "......kGgk......",
            "......kvvk......",
            ".....kVvvvk.....",
            "....kVvwvvVk....",
            "...kVvwvvvvVk...",
            "...kVvwvvvvVk...",
            "...kVvvvvvvVk...",
            "...kVVvvvvVVk...",
            "....kVVVVVVk....",
            "....ksSsSsSk....",
            ".....kkkkkk.....",
            "................",
        ]),
    # Amber jar of white crystals under a tied cloth.
    "smelling_salts": dict(
        colors={"A": "#8a4a14", "a": "#c87a2a", "h": "#f0b070", "w": "#eeeae0", "W": "#ffffff",
                "t": "#b8a890", "T": "#e0d4bc"},
        glow=[],
        rows=[
            "................",
            "................",
            "....tTtTtTt.....",
            ".....kcccck.....",
            "....kAaaaaAk....",
            "...kAawwwwaAk...",
            "...kAwwWwwwAk...",
            "...kAawwWwaAk...",
            "...kAaaaaaaAk...",
            "...kAhaaaaaAk...",
            "...kAhaaaaaAk...",
            "...kAAaaaaAAk...",
            "....kAAAAAAk....",
            ".....kkkkkk.....",
            "................",
            "................",
        ]),
    # A gold reliquary with a cross lid and a window of grey ash.
    "ashes_of_a_holy_martyr": dict(
        colors={"a": "#8a8680", "d": "#5a5650"},
        glow=[("#f0d890", 0.25)],
        rows=[
            ".......o........",
            "......ooo.......",
            ".......o........",
            ".....kOOOk......",
            "....kooOook.....",
            "...kooooooook...",
            "...kOaaaaaaok...",
            "...kOadadaaok...",
            "...kOaaaaaaok...",
            "...kooooooook...",
            "....kOoooook....",
            ".....kooook.....",
            "....kOooooOk....",
            "....kkkkkkkk....",
            "................",
            "................",
        ]),
}


def rgba(hex_colour, alpha=1.0):
    h = hex_colour.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), round(alpha * 255))


def build(name, spec):
    rows = spec["rows"]
    if len(rows) != 16 or any(len(r) != 16 for r in rows):
        sys.exit("%s: every icon is 16 rows of 16 pixels" % name)
    pal = dict(BASE)
    pal.update(spec["colors"])
    img = Image.new("RGBA", (16, 16), (0, 0, 0, 0))
    px = img.load()
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch == ".":
                continue
            if ch not in pal:
                sys.exit("%s: unknown colour %r at %d,%d" % (name, ch, x, y))
            px[x, y] = rgba(pal[ch])
    # Glow: each ring colours the clear pixels touching the shape so far (8-neighbours).
    for colour, alpha in spec["glow"]:
        ring = []
        for y in range(16):
            for x in range(16):
                if px[x, y][3] != 0:
                    continue
                if any(0 <= x + dx < 16 and 0 <= y + dy < 16 and px[x + dx, y + dy][3] != 0
                       for dx in (-1, 0, 1) for dy in (-1, 0, 1)):
                    ring.append((x, y))
        for x, y in ring:
            px[x, y] = rgba(colour, alpha)
    return img


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--preview", help="also write a contact sheet at 8x here")
    args = ap.parse_args()
    os.makedirs(OUT, exist_ok=True)
    imgs = []
    for name, spec in ICONS.items():
        img = build(name, spec)
        img.save(os.path.join(OUT, name + ".png"))
        imgs.append(img)
        print("wrote", os.path.join(OUT, name + ".png"))
    if args.preview:
        k = 8
        sheet = Image.new("RGBA", (len(imgs) * 18 * k, 18 * k), (40, 34, 44, 255))
        for i, img in enumerate(imgs):
            big = img.resize((16 * k, 16 * k), Image.NEAREST)
            sheet.alpha_composite(big, (i * 18 * k + k, k))
        sheet.save(args.preview)


if __name__ == "__main__":
    main()
