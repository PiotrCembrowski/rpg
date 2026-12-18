# Task: the in-game sidebar menu — Profile, Map, Settings (Godot 4.8)

You are working in the existing **Godot 4.8 / GDScript** project of THE ASHEN VOW. It was built from the earlier prompts (`CLAUDE_CODE_PROMPT_godot.md`, `_world_explore.md`, `_leveling.md`, `_living_water_and_nature.md`, `_drowned_encounters.md`). It has:

- the PixelStage, with the UI at 1920×1080 using `canvas_items` stretch
- `GameState`, the party and the save system
- the Faith, Corruption and levelling systems
- Ashford and its interiors, and the explorable world map with its overview screen
- quests in `quests.json`
- the "Ambient motion" setting from the living-water prompt (if it was done)

**The goal:** a sidebar menu on the left edge of the screen during exploration, with three icons:

- **Profile:** the character sheet for each hero
- **Map:** a map of the current location, with a tab for the world map
- **Settings:** sound, display, gameplay and controls

Build it to match the designs in `reference/sidebar/` (from the "Sidebar menu" page of the design canvas). The background in those screenshots is a stand-in; in the game it is whatever scene is running.

Read the existing UI, input, save and settings code first, and extend it. Don't build a second settings store, a second quest system or a second stat formula: **read every number from the systems that already compute it.** Implement it; don't just describe it.

---

## 0. What is in this handoff

```
godot/assets/ui/sidebar/icons/icon_profile.png, icon_map.png, icon_settings.png, icon_emblem.png   24x24 pixel icons
godot/assets/ui/sidebar/frames/*.png + nine_patch_margins.json    9-slice frames (gold panel, buttons in each state, tooltip, card, keycap, focused row)
godot/assets/ui/sidebar/glyphs/*.png      cursor triangle, level-up chevron, arrows (tiny pixel glyphs; scale 3x)
godot/assets/ui/sidebar/maps/ashford_local.png   1120x657, Ashford town art scaled to the map window
godot/data/design/sidebar.json            hero text, the Ashford local map (places, exits, quest exits), settings defaults, keys
reference/sidebar/sidebar_closed.png, sidebar_profile.png, sidebar_map.png, sidebar_settings.png, sidebar_icons.png
tools/icons.py, build.py                  how the icons and the design were made (regenerate icons from icons.py)
```

**Import settings.** For everything under `assets/ui/sidebar/`: Lossless, no mipmaps, **Nearest** filter. Set it per texture or on the Controls with `texture_filter = NEAREST`. Icons and glyphs are drawn at **3×** (icon 72×72, glyph pixel = 3 px), always at a whole-number scale.

**Fonts.** These are already in `assets/fonts/`:

- **Pixelify Sans** for all UI text
- **Jacquard 24** for the big titles ("Profile", "Ashford", "Settings", "The Ashen Vow")
- Inter, only for longer descriptions: skill text and help text. If Inter isn't in the project, use Pixelify Sans at the same size. Don't download fonts at runtime.

**Colours:**

| Use | Colour |
|---|---|
| ink | `#ECE4D3` |
| secondary text | `#C8BFAE` |
| muted | `#A89F8E` |
| labels | `#8A8272` |
| gold | `#C9A961` |
| gold light | `#E8D49A` |
| gold dark | `#8E6F34` |
| outline | `#0E0C0B` |
| panel | `#0D0C11` |
| card | `#15131A` |
| divider | `#2E2A36` |
| HP | `#C8463A` |
| Faith pips | `#E8D9AE` |
| Corruption pips | `#7A4E8E` |
| quest red | `#B5473A` |

Build these into one `Theme` (`res://ui/theme/sidebar_theme.tres`). Use the 9-slice PNGs from `frames/` as `StyleBoxTexture`, with the margins in `nine_patch_margins.json`. Single-border boxes may use `StyleBoxFlat` with `anti_aliasing = false` and no corner radius. The gold **glow** on the selected item is a `StyleBoxFlat` shadow behind it: colour `rgba(201,169,97,0.45)`, size 10.

---

## 1. Scenes and where they live

```
ui/sidebar/Sidebar.tscn          CanvasLayer (layer above the world and the HUD, below dialogue boxes, transitions and the pause/confirm dialogs)
  Rail (closed state)            the floating column of three icons
  Open (open state)              full-height sidebar + content panel
    SideNav                      emblem + title, three nav buttons, party list, location box, key hints
    PanelHost                    ProfilePanel | MapPanel | SettingsPanel (one visible)
ui/sidebar/ProfilePanel.tscn
ui/sidebar/MapPanel.tscn
ui/sidebar/SettingsPanel.tscn
ui/sidebar/parts/  NavButton, RailButton, KeyCap, PipBar, ValueBar, StatTile, SkillCard, SegmentedControl, CycleControl, BlockSlider, SettingRow, MapPin
```

`Sidebar` is a child of the exploration UI, so it exists **only during exploration**: the Ashford town and interiors, Morlaine House and the world map. It doesn't exist during the title screen, battles, cutscenes, the prologue or scene transitions.

It is also hidden and locked while a dialogue box or choice is open, or while an encounter "ambush beat" plays.

---

## 2. Closed state: the rail (`sidebar_closed.png`)

**Position and frame:** left 24, vertically centred (top 352 at 1080 p), width 116. Use the `rail_gold` frame, 10 px padding, 12 px gap. From top to bottom:

1. The emblem (24×24 at **40 px**, the one place it isn't 3×; draw it at 48 if 40 blurs in your setup) with "X MENU" under it (13 px, muted).
2. Three **RailButtons**, 88×88, with the icon at 72 px:
   - Profile (key 1), Map (key 2), Settings (key 3).
   - The key number sits small in the bottom-right corner, 14 px muted.
   - **Idle:** `button_rail_idle`, with the icon modulated to about 75% brightness and less saturation (`modulate = Color(0.72, 0.70, 0.68)`).
   - **Hover / focus:** `button_hover`, icon at full colour.

**Tooltip** on hover or controller focus: the `tooltip` frame to the right of the button, with a 12 px pointer triangle. It shows the name (26 px), a short line (16 px muted, e.g. "Ashford · local and world") and the key cap.

**Badges** (top-right corner of the button, 26×26, 3 px dark border):

- **Profile:** a gold square with the level-up chevron. Show it while any hero has levelled up since the Profile panel last showed that hero. Clear it per hero when that hero's page is shown.
- **Map:** a red square with "!". Show it when the current quest step or its marker has changed since the Map panel was last opened.

Store the "seen" state in the save file.

**Notice:** when a hero levels up during exploration, or as the battle results end, show "<Name> reached level N" beside the Profile button for 3 s:

- the `rail_gold` look at 3 px, with the chevron glyph in gold
- queue several notices one after another

**Mouse:** clicking a rail icon opens the sidebar on that panel. The rail never takes keyboard focus during play (movement keys must keep working). It is only a mouse target and a visual.

---

## 3. Open state (`sidebar_profile.png`, `sidebar_map.png`, `sidebar_settings.png`)

**Opening and pausing:** `menu_toggle` (X or Esc, controller Start), a rail click, or 1 / 2 / 3 / M:

- The world pauses: `get_tree().paused = true`, with the Sidebar's `process_mode = PROCESS_MODE_ALWAYS`. Walking, NPCs, encounter rolls, the in-game clock, ambient particles and the water shader time all stop.
- A dim layer `rgba(7,6,9,0.74)` covers the scene.

**Animation:** the SideNav slides in from x −24 and the panel fades in over 0.12 s. With Ambient motion set to Off, it appears at once.

**Closing:** `menu_toggle` again, or Cancel from the nav. The world resumes, and focus goes back to gameplay.

### 3.1 SideNav (320 px wide, full height)

**Frame:** background `#0D0C11`, a 6 px gold right edge and a 6 px dark line outside it. Padding 32/24/28. From top to bottom:

1. **Brand:** emblem at 56 px, "The Ashen Vow" (Jacquard 24, 32 px) and "CHAPTER I · NIGHT" (14 px, muted, letter-spaced).
   - Chapter and time of day come from `GameState`: chapter number, and day/dusk/night from the clock.
   - If there is no chapter yet, show only the time of day.
2. "MENU", then three **NavButtons**, 272×92, 12 px apart:
   - Each has the icon at 72 px, the name (24 px) and a sub-line (15 px muted), with the key cap on the right.
   - Sub-lines: Profile "Aldric & party"; Map shows the current map name; Settings "Sound · keys".
   - **Selected** (the open panel): `button_selected` plus the glow. The gold cursor triangle sits 22 px to the left, outside the button.
   - **Idle:** `button_idle` with a dimmed icon. Badges as on the rail.
3. "PARTY": one row per party member in the current order:
   - portrait 48×48 (the battle portraits in `assets/battle/portraits/`, with a 3 px `#8E6F34` border)
   - name (18 px)
   - HP "cur/max" (14 px muted)
   - an HP bar 10 px high: HP colour on `#1A1820`, 2 px dark border
   - Values come from the party state.
4. At the bottom:
   - a LOCATION box: "LOCATION", the map name (22 px) and the sub-location (15 px muted, from `subLocations` in `sidebar.json` for the nearest door or gate; else empty)
   - key hints: "Z Open · X Close"

### 3.2 The content panel

Position (344, 24), size 1552×1032, with the `panel_gold` frame and padding 28/32. Every panel has the same header:

- the title in Jacquard 24 at 64 px
- a letter-spaced 16 px muted line under it
- controls on the right
- a 2 px divider 20 px below

---

## 4. Profile panel

**Hero tabs** (top right): Q and E (controller LB/RB) switch heroes, in party order. Each tab is 150×64: portrait 44 px and the name. The selected tab is `button_selected`, and the level-up chevron shows on tabs with an unseen level-up.

**Body:** three columns, 440 | flexible | 440, with 40 px gaps.

### Left: the hero card

- A dark card, 440×520, holding the hero's **battle sprite at 3×** (384×384, from the battle sprite data), standing on a dark ellipse. "LEVEL n" sits in the corner.
- Below it:
  - the title (34 px)
  - the role (17 px, gold, letter-spaced)
  - the tagline with the Faith anchor (Inter 17, line height 1.5)
- Title, role, tagline and anchor come from `sidebar.json → heroes`.

### Middle: vitals and stats

- **VITALS:** each row has a label (120 px) | a bar or pips | a value (84 px, right-aligned).
  - **LEVEL:** a gold bar for the EXP progress inside the current level. Under it: "x / y EXP to level n+1", from the levelling system's curve. At the level cap, show "Highest level".
  - **HP:** a red bar, "cur/max".
  - **The hero's resource:** Resolve, Focus, Devotion or Guard. Use pips with the max and colour from `balance.json → resources`. Outside battle, show the value the battle starts with.
  - **FAITH:** 10 pips in `#E8D9AE`, with the current Faith including permanent changes from arcs.
  - **CORRUPTION:** 10 pips in `#7A4E8E`. Use the corruption scale the Faith system defines; if its max isn't 10, scale the pips and show the true number.
- **STATS:** a 2×2 grid of StatTiles — label, value at 40 px, and a small note:
  - ATTACK: note "Strength n"
  - DEFENSE: note "Defense n"
  - SPEED: note "Slowest hero" or "Fastest hero", or the rating
  - FAITH: note "Resists magic"

  **Call the same functions the battle uses** to get attack and defense, including level bonuses. Don't recompute them in the UI.
- The hero's `badge` line (a gold tag) and the **Weak point** box (dashed border) from `sidebar.json`.

### Right: skills

- "SKILLS": a SkillCard for each battle command of the hero from `skills.json`, in menu order. Each card has:
  - the name (22 px)
  - a tag on the right: the cost ("2 RESOLVE") on gold for skills with a cost, otherwise the damage type or "SELF"
  - the `desc` (Inter 15)

  For skills without a `desc`, write a one-line description from what the data does, and add it to `skills.json` so battle and profile share it.
- "PASSIVE": SkillCards from `heroes[*].passives`, with a dark-red tag.
- If the column grows past the panel, it scrolls (ScrollContainer, scrollbar styled thin and gold, controller right-stick or PgUp/PgDn).

**Footer** (bottom right): "Q E Change hero · X Back".

---

## 5. Map panel

**Header:**

- title: the map name (Jacquard 64)
- sub-line: the map's subtitle plus the time of day
- on the right, tabs **Local | World** with LB/RB key caps: Q/E or LB/RB switch tabs

**Local tab** (`sidebar_map.png`):

- **The map window** is 1132×669 with a 6 px `#3A3530` frame, holding the map image at 1:1. For Ashford: `ashford_local.png`, 1120×657, with Nearest filtering.
- **Places:** numbered gold pins (28 px, 3 px dark border, number 15 px bold) at `places[*].px`, in map-image pixels.
- **Exits:** labelled tags at the image edge from `exits` (`px`, `side`), with the arrow glyph on the side that points out of the map.
- **You:** a "YOU" flag with a pointer, and a 14 px red square with an ink border at the player's position:
  - Take the player's world position in the scene.
  - Project it with **the scene's own projection** (`scene.json → projection`: `sx = x − y + ox`, `sy = (x + y)/2 − z + oy`).
  - Multiply by `scale` (0.261072).
  - Inside an interior, use the position of the interior's door in the parent map (`interiorsUseParentMap`, door spawn), and add "(inside)" to the sub-location.
- **The quest marker:** a red "!" square with a label, for the current step of the tracked main quest from `quests.json`.
  - If the marker's target is inside this map, put it there.
  - If the target is elsewhere in the world, put it on the exit that leads there: first `questExits[target]`, otherwise the exit whose `worldSpawn` is nearest the target in world2 coordinates. Use the exit's label (for example "Road to Morlaine House").
  - The label sits on the side away from the edge.
- **Right column, 336 wide:**
  - "PLACES": the numbered list. Highlight the item for the place the player is nearest.
  - "LEGEND": You · Aldric, Main quest, Exit to world map.
- **Under the map:** the objective strip, with a red "!" box, "MAIN QUEST · <QUEST TITLE>" (gold, 14 px, letter-spaced) and the step's `objective` text (22 px). Show side quests with markers on this map as smaller rows under it; the strip scrolls if there are many.
- **Cursor and custom marker:**
  - Arrows or the left stick move a gold cursor over the map, snapping to pins when within 24 px. The pin's name shows in a tooltip.
  - Z places one personal marker (a gold diamond) on that spot; Z on the same spot again removes it. There is one marker per map, saved in the save file.
  - The marker also appears in the world scene as a small floating gold diamond over that spot, so the player can walk to it.
- **Maps without a local map** (for example Morlaine House until its plan is added to `localMaps`): open on the World tab, with the Local tab greyed out and the tooltip "No local map yet".
  - Keep the data format general: adding an entry to `localMaps` must be all that is needed for a new map.
  - Morlaine House's floor plans exist in the designs and can be added later the same way.

**World tab:**

- Reuse the existing **world overview screen** from the world-map work (`world2.json → overview`, `overview_1920x1080.png`, its banners and player marker). Draw it inside the same map window: scale the overview to fit 1120 wide, keeping the aspect ratio and whole-pixel steps where possible, and pan with the cursor.
- **M**, which used to open the overview, now opens the sidebar on Map → World. If the old overview screen has other features, keep them and host them here instead of deleting them.
- Mark the player, the quest location (`world2.json → objective`) and discovered locations only.

---

## 6. Settings panel (`sidebar_settings.png`)

**Store:** one settings store, `user://settings.cfg` (ConfigFile).

- If the project already has a settings autoload (for Ambient motion or anything else), extend it instead.
- Defaults come from `sidebar.json → settingsDefaults`.
- Changes apply **immediately** and are saved as they change ("Changes are saved as you make them" in the header).

**Layout:** two columns with a 56 px gap. Sections have a gold title (24 px, letter-spaced) and SettingRows: 54 px high, a 2 px `#221F28` bottom line, the label on the left (20 px) and the control on the right.

### Audio

- **Master, Music, Sound effects, Ambience:** a **BlockSlider** of 10 blocks (28×20, 4 px gaps; filled blocks gold, empty `#221F28`) plus the value.
  - Left/right steps by 10; hold to repeat; click a block to set it.
  - Each maps to an AudioServer bus. Create the `Music`, `SFX` and `Ambience` buses if they are missing, and route existing players to the right bus.
  - Volume in dB is `linear_to_db(v/100)`; 0 mutes the bus.

### Display

- **Window mode:** CycleControl (◂ value ▸): Fullscreen / Windowed / Borderless.
- **Pixel scale:** "Whole pixels · auto" or a fixed 1×–N×, where N is the largest that fits. This drives the PixelStage's integer scale.
- **Ambient motion:** SegmentedControl Full / Reduced / Off. It is **the same setting** the living-water prompt added: one key, not two.
- **Screen shake:** On / Off. Every camera shake (battle hits and others) checks it.
- **Brightness:** a BlockSlider 0–100, default 50. Apply it as a full-screen brightness on the **game view only** (a ColorRect with a tiny shader in the PixelStage, from −25% to +25%), never on the UI.

### Gameplay

- **Text speed:** Slow / Normal / Fast. This sets the dialogue typewriter speed, with a multiplier in one place. Instant display on a confirm press keeps working.
- **Battle animations:** Full / Fast. Fast plays battle timelines at 1.6× and skips the camera push-ins.
- **Danger warnings:** On / Off. This turns off the lurk signs and the ambush beat from the drowned-encounters prompt; the fights still happen.
- **Language:** English only for now. Build the control and wrap every UI string in `tr()`, so adding a translation is data only.

### Controls

- Read-only rows that show the **current** bindings from the InputMap as key caps: Move, Confirm · Talk, Cancel · Menu, Run, Profile · Map · Settings.
- If the project already supports rebinding, add a "Rebind" action per row; if it doesn't, don't build rebinding now.

### Footer

- **Left:** the help box. It shows the focused row's name (gold, 14 px) and a one-line explanation (Inter 16).
  - Write one line per setting in a `help` dictionary in the panel script.
  - For Ambient motion, use the line from the design: "Moving water, wind in the grass and trees, fireflies and falling leaves. Reduced halves the movement; Off shows the art still."
- **Right:**
  - **Restore defaults:** opens a confirmation dialog, then resets everything except controls.
  - **Quit to title:** red border. Opens a confirmation dialog: "Return to the title screen? Progress since your last save will be lost." Then the normal path to the title.
  - **Back:** primary gold button. Returns focus to the nav.

**Focus:** the focused row gets the `row_focus` frame and the gold cursor to its left. Up/down moves between rows across both columns in reading order; left/right changes the value.

---

## 7. Input and focus

Add these InputMap actions, unless equivalents exist; if they do, use those:

| Action | Keys |
|---|---|
| `menu_toggle` | X, Escape, joypad Start |
| `menu_profile` | 1 |
| `menu_map` | 2, M |
| `menu_settings` | 3 |
| `tab_prev` / `tab_next` | Q / E, joypad LB / RB |

Keep `ui_accept` (Z, Enter, A) and `ui_cancel` (X, Esc, B).

**Check first** whether X is already Cancel in dialogue or other UI. Opening the sidebar must only happen when no other UI has focus. If X conflicts anywhere, report it and keep Esc and Start as openers.

**Focus model:**

- **Nav:** up/down moves between the nav items; Confirm or right moves into the panel; Cancel closes the sidebar.
- **Panel:** Cancel goes back to the nav, onto the item for that panel.
- 1 / 2 / 3 jump straight to a panel, open or closed.
- Focus always shows (cursor and frame); it never disappears.
- When the sidebar opens again, focus returns to the last panel used.

**Mouse** works everywhere: hover highlights, click selects, and the scroll wheel scrolls lists. Controls are real `Button`s and focusable Controls, so keyboard, controller and mouse all reach the same actions.

---

## 8. Save data

Add a `ui` section to the save data, with defaults on load:

- `seen_levels` (per hero, the level last shown)
- `seen_quest_step`
- `map_markers` (map id → position)
- `sidebar_last_panel`

Older saves load with these defaults. Bump the save version only if the save system needs it; if it does, add the migration in the same style as v1→v2.

Settings live in `settings.cfg`, not in the save.

---

## 9. Tests and acceptance

**Unit tests:**

- Profile values equal the battle system's values for each hero at levels 1, 3 and 10. Call both and compare.
- Badges:
  - The level-up badge appears after a level-up and clears when that hero's page is shown.
  - The quest badge appears after a step change and clears when Map opens.
- Quest exit choice: the Morlaine step puts the marker on `gate_east`.
- The player-marker projection: at the Ashford spawn `chapel_door` the marker is within 4 px of (246, 424) on the local map.
- Settings: they persist across restart. Bus volumes change. Ambient motion uses the single shared key.
- Pausing: while the sidebar is open, the clock, encounter steps and NPC movement don't advance.
- Sidebar availability: it can't open in battle, cutscenes, dialogue or transitions.

**Screenshots at 1920×1080**, compared side by side with `reference/sidebar/*`:

- the closed rail with the Map tooltip and a level-up notice
- Profile for Aldric and for Malachai
- Map Local in Ashford with the quest marker on the east road
- Map World
- Settings with Ambient motion focused

Check them for whole-pixel scaling (no blurry icons), frames, spacing and text that fits.

Finish with a short summary: files added, anything you adapted because the real code differed from this prompt (input conflicts, settings store, stat functions), and anything left as a TODO.
