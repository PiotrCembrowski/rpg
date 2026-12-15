# Task: the opening of THE ASHEN VOW — cutscene system + the prologue at Ashford Chapel

## The story this sets up

Ashford is a small town of about 200 people. Its lord is **Aldric**, the knight and main character.

For three nights the dead have been rising from Ashford's graves and attacking its people. Some victims were found drained of blood; others were taken.

**Father Malachai**, Ashford's priest, rings the chapel bell at night and gathers Aldric, **Elira** and **Garron** in front of the chapel. He tells them what he knows:
- a man calling himself "the Count" lives in the old Morlaine house near the town
- its windows are lit only at night
- every one of the dead was seen walking towards his gate
- the Count would not cross the churchyard wall, and turned away from the crucifix

The man *seems* to be a vampire. Malachai tells Aldric he must act, or every soul in Ashford will be killed. Aldric swears to protect the town (the **Ashen Vow**), the others join him, and the player takes control.

## What to build

1. A reusable, data-driven **cutscene system**.
2. The **chapel square scene** (exterior, night) using the existing isometric scene loader.
3. The **prologue cutscene** from `cutscenes/prologue_chapel.json`.
4. **New Game flow:** Title screen → New Game → prologue → player control in the chapel square → the east road leads to Morlaine House (node `E1` from the Morlaine handoff).

This builds on the systems from the earlier handoffs: 640×360 logical resolution with integer scaling, `scene.json` scenes, depth-sorted props, walk mask, hotspots, exits and lightmap tinting (Undercroft), and `manor.json` with `GameState` (Morlaine House). If any of these are missing, build the minimum needed first and say so.

## Handoff contents

```
scenes/chapel_square/          bg.png, prop_*.png, walkmask.png, lightmap.png, scene.json
scenes/chapel_square/stage_marks.json   named positions (feet points) used by the cutscene
cutscenes/prologue_chapel.json  cast, marks, the full script, post-cutscene talk lines
sprites/aldric.png, elira.png, malachai.png, garron.png   40×64 hero sprites (feet on row 60)
reference/chapel_square_1920x1080.png   the scene alone at 3×
reference/prologue_cast_1920x1080.png   the scene with the cast on their opening marks
```

Copy the files into the repo's asset folders following its conventions. Don't edit or resample the pixel art.

## 0. Before writing code

Inspect the repo: scene system, input, UI layer, fonts (Pixelify Sans, Jacquard 24), audio (if any), `GameState` / save system, title screen. Write a short plan, reuse what exists, and follow the repo's conventions. Use TypeScript if the project does.

## 1. Cutscene system (`CutscenePlayer`)

Runs a list of commands in order over a loaded scene. Commands block until finished unless noted. Implement exactly these (the script uses all of them):

| cmd | fields | behaviour |
|---|---|---|
| `black` | – | screen fully black, no fade |
| `place` | actor, at (mark name), face | put an actor on a stage mark instantly (feet = mark) |
| `move` | actor, to (mark), speed (px/s), wait | walk in a straight line, or along the walk mask if blocked. `wait:false` doesn't block |
| `fade_in` / `fade_out` | seconds | fade from or to black |
| `caption` | text, seconds | small location caption, top-left in the location-card style, fades in and out; can run over the black screen |
| `say` | who, text | dialogue box (section 2); blocks until the player advances |
| `choice` | who, options[] {text, set, then[]} | the player picks one line; apply `set` to GameState flags, then run `then` commands |
| `spotlight` | hotspot, seconds | darken everything except a soft circle around the hotspot polygon's centre (dithered edge, 2 steps) |
| `sfx` | id, repeat, gap, loop | play if the asset exists, otherwise do nothing (log once). Never blocks except `repeat` with `gap` |
| `music` | id, fade | crossfade music; missing asset = no-op |
| `title_card` | text, seconds | full black, the title centred in Jacquard 24 (largest whole-pixel size that fits), ivory `#ECE4D3`, 1 px drop shadow `#3E1E1A`; fade in 0.8 s, hold, fade out 0.8 s |
| `set_flag` | flag, value | set in GameState |
| `quest` | id, title, objective, marker | add to the quest log, show a small "New quest" toast for 3 s, and put an objective marker on the exit with that id |
| `control` | actor | end the cutscene and give the player control of that actor |

Rules:
- Actors use the 40×64 sprites with the scene's depth sorting and lightmap tint, exactly like the playable hero. Only front-facing frames exist; keep a `face` field for when directional sprites arrive.
- Input during cutscenes: click, Enter, Space or gamepad A advances. If the line is still typing, it completes the line first. Holding the button fast-forwards (typing ×4, fades ×2).
- **Esc** opens "Skip scene? Yes / No". Skipping applies every `set_flag`, the choice default (first option's `set`) and the `quest`, then jumps to `control`.
- The script is data. No dialogue text in code. Validate the JSON on load and fail loudly in development.

## 2. Dialogue box (match the canvas mockup "Opening cutscene")

- Bottom of the screen: x 16–624, y 264–348 logical. Background `rgba(10,9,8,0.9)`, 1 px border `#4A4128` with a 1 px `#0A0908` outer line.
- **Portrait** on the left: a crop of the speaker's sprite (`cast[who].portrait` = [x, y, w, h] in sprite pixels), drawn at 2× in a 2 px gold `#8E6F34` frame. No portrait if `portrait` is null (e.g. townsfolk).
- **Speaker name** in Pixelify Sans bold, `#D8BC78`. Text in Pixelify Sans, `#DDD5C4`, word-wrapped, up to 3 lines (all script lines fit).
- Typewriter at 40 characters/s; a short pause after `.`, `?` and `!`. A small blinking gold ▼ in the bottom-right corner when the line is complete.
- **Choices:** options listed inside the box, selected one in gold with a 1 px gold `>` cursor; ↑/↓, mouse hover, Enter/click to pick.

## 3. After the cutscene (`afterControl` in the JSON)

- The player controls **Aldric** in `chapel_square`. Elira, Garron and Malachai stay on their marks as NPCs, sorted by depth, blocking movement with a small footprint around each.
- Clicking or pressing E on an NPC walks Aldric next to them and shows their one-line `talk` text in the dialogue box. Townsfolk figures (props) use the `townsfolk` line.
- Hotspots: the chapel door, the open grave and the cart, with the texts in `scene.json`.
- Exits:
  - `road_to_manor` → `E1`, marked with the quest objective
  - `to_chapel` and `to_town` → locked, showing their lock text
- When Aldric takes `road_to_manor`, the three companions leave with him: fade out and don't place them again. From then on **only Aldric walks**. They appear only in cutscenes (per `partyRule`).
- Flags written: `prologue_done`, `aldric_resolve` (`bold` | `doubt` | `duty`; store it, later dialogue will use it). Quest `q_ashen_vow` is active. Save after `control`.

## 4. New Game flow

- New Game starts `prologue_chapel` (replacing any earlier New Game target).
- If `prologue_done` is already set (loading a save), go straight to the saved location.
- Add a debug option to replay the prologue.

## 5. Acceptance checklist

- [ ] New Game → black screen, three bell tolls (or silence if no audio), caption, fade-in on the chapel square with the four characters on their marks, matching `reference/prologue_cast_1920x1080.png`.
- [ ] All 21 lines and the 3-way choice play in order with portraits and names; each choice sets `aldric_resolve` and plays its own reply.
- [ ] The spotlight highlights the open grave; Aldric walks to `malachai_walk` before swearing the vow.
- [ ] The title card "The Ashen Vow" appears, then the quest toast, then player control.
- [ ] Skipping (Esc → Yes) gives the same end state as watching.
- [ ] After the cutscene: talk to each companion, examine the three hotspots, locked exits refuse, the east road leads to `E1`, and the companions are gone afterwards.
- [ ] Integer scaling, crisp pixels, text never overflows the box at any line.
- [ ] Unit tests: script validation, command sequencing (blocking vs non-blocking), the skip path's final state, choice flag setting, dialogue line wrapping (≤ 3 lines for every line in the script).
- [ ] No new lint or type errors; existing tests pass.

When done, summarise the new modules, how to write a new cutscene (JSON + stage marks), and anything skipped or assumed.
