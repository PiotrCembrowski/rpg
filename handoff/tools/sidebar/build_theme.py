"""Writes godot/ui/theme/sidebar_theme.tres from the sidebar frames and nine_patch_margins.json.

Run from the repository root:  python3 handoff/tools/sidebar/build_theme.py
Theme types (variations): Sb* boxes and buttons; colours under type "Sidebar".
"""
import json, os

ROOT = os.path.join(os.path.dirname(__file__), "..", "..", "..", "godot")
FR = "res://assets/ui/sidebar/frames/"
margins = json.load(open(os.path.join(ROOT, "assets/ui/sidebar/frames/nine_patch_margins.json")))

COLORS = {
    "ink": "ECE4D3", "secondary": "C8BFAE", "muted": "A89F8E", "label": "8A8272",
    "gold": "C9A961", "gold_light": "E8D49A", "gold_dark": "8E6F34", "outline": "0E0C0B",
    "panel": "0D0C11", "card": "15131A", "divider": "2E2A36", "hp": "C8463A",
    "faith": "E8D9AE", "corruption": "7A4E8E", "quest": "B5473A", "bar_bg": "1A1820",
    "row_line": "221F28", "map_frame": "3A3530", "dim": "070609",
}

def col(h, a=1.0):
    r, g, b = (int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return "Color(%.4f, %.4f, %.4f, %.4f)" % (r, g, b, a)

ext, subs, props = [], [], []
tex_ids = {}

def tex(name):
    if name not in tex_ids:
        tex_ids[name] = "t_" + name
        ext.append('[ext_resource type="Texture2D" path="%s%s.png" id="t_%s"]' % (FR, name, name))
    return 'ExtResource("t_%s")' % name

def box(name, content=None):
    m = margins[name]
    sid = "sb_" + name + ("" if content is None else "_%d_%d" % content)
    if any(s.startswith('[sub_resource type="StyleBoxTexture" id="%s"]' % sid) for s in subs):
        return 'SubResource("%s")' % sid
    cx, cy = content if content else (m["left"] + 6, m["top"] + 4)
    lines = ['[sub_resource type="StyleBoxTexture" id="%s"]' % sid,
             "content_margin_left = %.1f" % cx, "content_margin_top = %.1f" % cy,
             "content_margin_right = %.1f" % cx, "content_margin_bottom = %.1f" % cy,
             "texture = " + tex(name)]
    for k in ("left", "top", "right", "bottom"):
        lines.append("texture_margin_%s = %.1f" % (k, m[k]))
    subs.append("\n".join(lines) + "\n")
    return 'SubResource("%s")' % sid

def flat(sid, **kw):
    lines = ['[sub_resource type="StyleBoxFlat" id="%s"]' % sid]
    for k, v in kw.items():
        lines.append("%s = %s" % (k, v))
    lines.append("anti_aliasing = false")
    subs.append("\n".join(lines) + "\n")
    return 'SubResource("%s")' % sid

empty = flat("sb_empty", bg_color=col("000000", 0.0), draw_center="false")
glow = flat("sb_glow", bg_color=col("C9A961", 0.0), shadow_color="Color(0.7882, 0.6627, 0.3804, 0.45)", shadow_size="10")

def panel_type(t, style, base="PanelContainer"):
    props.append('%s/base_type = &"%s"' % (t, base))
    props.append("%s/styles/panel = %s" % (t, style))

panel_type("SbPanel", box("panel_gold", (32, 28)))
panel_type("SbRail", box("rail_gold", (10, 10)))
panel_type("SbCard", box("card", (18, 16)))
panel_type("SbTooltip", box("tooltip", (20, 14)))
panel_type("SbRowFocus", box("row_focus", (12, 0)))
panel_type("SbKeyCap", box("keycap", (6, 2)))
panel_type("SbSelected", box("button_selected", (12, 8)))
panel_type("SbGlow", glow)

def button_type(t, normal, hover, pressed, focus=None, disabled=None, pad=(12, 8)):
    props.append('%s/base_type = &"Button"' % t)
    props.append("%s/styles/normal = %s" % (t, box(normal, pad)))
    props.append("%s/styles/hover = %s" % (t, box(hover, pad)))
    props.append("%s/styles/pressed = %s" % (t, box(pressed, pad)))
    props.append("%s/styles/hover_pressed = %s" % (t, box(pressed, pad)))
    props.append("%s/styles/focus = %s" % (t, empty if focus is None else box(focus, pad)))
    props.append("%s/styles/disabled = %s" % (t, box(disabled or normal, pad)))
    props.append("%s/colors/font_color = %s" % (t, col("C8BFAE")))
    props.append("%s/colors/font_hover_color = %s" % (t, col("ECE4D3")))
    props.append("%s/colors/font_pressed_color = %s" % (t, col("ECE4D3")))
    props.append("%s/colors/font_focus_color = %s" % (t, col("ECE4D3")))
    props.append("%s/colors/font_hover_pressed_color = %s" % (t, col("ECE4D3")))
    props.append("%s/colors/font_disabled_color = %s" % (t, col("5E584E")))

button_type("SbNavButton", "button_idle", "button_hover", "button_selected")
button_type("SbRailButton", "button_rail_idle", "button_hover", "button_hover", pad=(8, 8))
button_type("SbButton", "button_idle", "button_hover", "button_selected", pad=(16, 6))
button_type("SbSelectedButton", "button_selected", "button_selected", "button_selected", pad=(16, 6))
button_type("SbDangerButton", "button_danger", "button_danger", "button_danger", pad=(24, 10))
button_type("SbPrimaryButton", "button_primary", "button_primary", "button_primary", pad=(30, 10))
props.append("SbPrimaryButton/colors/font_color = %s" % col("15110A"))
props.append("SbPrimaryButton/colors/font_hover_color = %s" % col("15110A"))
props.append("SbPrimaryButton/colors/font_focus_color = %s" % col("15110A"))
props.append("SbPrimaryButton/colors/font_pressed_color = %s" % col("15110A"))
props.append("SbDangerButton/colors/font_color = %s" % col("E8B4A8"))

ext.append('[ext_resource type="FontVariation" path="res://ui/theme/pixelify_regular.tres" id="f_reg"]')
ext.append('[ext_resource type="FontVariation" path="res://ui/theme/jacquard.tres" id="f_title"]')
props.append('SbTitle/base_type = &"Label"')
props.append('SbTitle/fonts/font = ExtResource("f_title")')
props.append("SbTitle/font_sizes/font_size = 64")
props.append("SbTitle/colors/font_color = %s" % col("ECE4D3"))
props.append("Label/colors/font_color = %s" % col("ECE4D3"))
for k, v in COLORS.items():
    props.append("Sidebar/colors/%s = %s" % (k, col(v)))
props.append("Sidebar/colors/glow = Color(0.7882, 0.6627, 0.3804, 0.45)")
props.append("Sidebar/colors/dim = Color(0.0275, 0.0235, 0.0353, 0.74)")
props.append("Sidebar/constants/glow_size = 10")

out = ['[gd_resource type="Theme" load_steps=%d format=3]\n' % (len(ext) + len(subs) + 1)]
out += [e + "\n" for e in ext]
out.append("")
out += subs
out.append("[resource]")
out.append('default_font = ExtResource("f_reg")')
out.append("default_font_size = 20")
out += props
open(os.path.join(ROOT, "ui/theme/sidebar_theme.tres"), "w").write("\n".join(out) + "\n")
print("wrote sidebar_theme.tres:", len(subs), "styles")
