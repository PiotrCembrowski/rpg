# Task: Morlaine House — the vampire's estate, the house graph and the first six interior scenes

Build on the **isometric exploration scene system** from the Undercroft handoff (640×360 logical, integer scaling, `scene.json`, click-to-move on a walk mask, depth-sorted props, examine hotspots, one walking hero). If that system isn't in the repo yet, implement it first: the Undercroft prompt describes it, and everything here uses the same rules.

This adds:
1. **The whole of Morlaine House as data**: 55 locations (13 on the estate grounds, 20 rooms on the ground floor, 12 upstairs, 10 in the basement) plus 4 corridors, with doors, stairs, secret passages, locks and key items.
2. **Six finished interior scenes**: Grand Foyer (G1), Grand Ballroom (G5), Library (G7), Dining Hall (G11), Private Chapel (G18), Master Bedchamber (U2).
3. **Placeholder scenes** for every location without art yet, so the whole house can be walked and tested now.
4. **An in-game map** (estate + three floor plans) with visited rooms highlighted.

## Handoff contents

```
manor/manor.json              the house graph: nodes, edges, links (stairs/secrets), key items, rules
scenes/<room>/                foyer, ballroom, library, dining, chapel, bedroom
    bg.png                    640×360 background, fully lit, all furniture included
    prop_*.png                cut-outs of furniture the hero can walk behind (x, y, baseY in scene.json)
    walkmask.png              white = walkable feet position
    lightmap.png              baked light level for tinting the hero
    scene.json                props, hotspots + examine texts, exits with target node ids, iso grid info
maps/estate.png, ground.png, upper.png, basement.png   640×360 map art for the map screen
sprites/aldric.png            40×64 hero (feet on row 60)
reference/<room>_1920x1080.png   what each scene looks like at 3×
tools/interior-kit/           the Python generator that made the six rooms (for adding more later; see its README)
```

Copy the assets into the repo's asset folders following its conventions. **Never edit, filter or resample the pixel art.**

## 0. Before writing code

1. Inspect the repo: engine, scene system, the Undercroft `ExplorationScene` (if present), save system, title screen, hero data.
2. Write a short plan listing new modules and how they hook into existing ones. Reuse; don't duplicate.
3. Follow the repo's conventions; TypeScript if the project uses it; no new engine or heavy dependencies.

## 1. Scene format additions (extend the existing loader, stay backward-compatible with the Undercroft)

The new `scene.json` files add:
- `props[].foreground: true`: always drawn above actors (chandeliers). For other props, keep the rule: the prop is drawn over the hero when `baseY > hero.feetY`.
- `exits[]`: `{ id, to, polygon, spawnPoint, label, locked }`.
  - `to` is a node id from `manor.json`.
  - Walking into the polygon (or clicking it) triggers a fade to black (0.3 s) and loads `to`.
  - The hero appears at the destination's exit whose `to` points back to the room he came from. Fall back to the first exit's `spawnPoint`.
  - `locked` is a string: show it as the examine text and don't transition until the lock is cleared (section 3).
- `iso`: grid metadata (`originX/originY`, `tilesX/Y`, `wallHeight`, formula `screen = (originX + (gx-gy)*16, originY + (gx+gy)*8 - z)`). Not needed at runtime; useful for debug overlays.

The hero is the 40×64 Aldric sprite, tinted by `lightmap.png` exactly as in the Undercroft.

## 2. The house graph (`manor/manor.json`)

- `nodes[]`: `{ id, name, floor (estate|ground|upper|basement), kind (room|corridor|outdoor), description, mapRect, mapCenter, scene? }`.
- `edges[]`: undirected connections (`door` or `path`), optionally `locked`.
- `links[]`: special connections between floors or areas: grand stair A, back stairs B1/B2, secret C, crypt stair D, trapdoor E, tunnel F, front door, side doors, and a one-way drop from U1 to G5. Each has a `kind` and an optional `locked` text.
- `keyItems[]`: item, where it's found, what it opens.
- `rules[]`: house rules (front door only after dusk, midnight events, rest points).

Build a `LocationGraph` service from it: neighbours of a node, path-finding between nodes (for debug teleport), lock state, visited state.

**Placeholder scenes.** For any node without a `scene`, generate a simple scene at runtime so the whole house is navigable today:
- a dark room built from flat iso floor tiles, in the floor colour of that room's type (marble, wood, stone; any reasonable mapping)
- the node's name centred as a location card
- one exit per connected edge or link, laid out evenly around the floor edges and labelled with the target's name
- the node's `description` as the only hotspot

Keep this generator small and clearly separate; it will be replaced room by room with real art.

## 3. Locks, keys and flags

- A `GameState` holds: `flags` (e.g. `chapel_reconsecrated`, `organ_solved`), `inventory` (key items), `visited` node ids, `timeOfDay` (`day|dusk|night|midnight`), and the current node.
- Map each `locked` text in exits, edges and links to a **condition id** in one config file (e.g. `"Reconsecrate the chapel"` → flag `chapel_reconsecrated`; `"Opens only after dusk"` → time ≥ dusk). Don't invent puzzle logic: add debug commands to set flags and items, and leave a TODO per puzzle.
- Key items appear as pickups via a hotspot in their room when that room has art. Otherwise list them in the placeholder scene's examine text with a "Take" option.
- Persist `GameState` with the existing save system, or `localStorage` key `ashenVow.save.v1` if there is none.

## 4. Map screen (M key / Map button)

- Four tabs: Estate, Ground, Upper, Basement. Each shows its 640×360 map image at the game's integer scale.
- Visited rooms: draw the room's `mapRect` normally. Unvisited rooms: a 70% dark overlay (`#0B0A0D`).
- Current room: a pulsing 1 px gold `#C9A961` outline around its `mapRect`, plus a small gold marker at `mapCenter`.
- Hovering a visited room shows its name in the examine-box style. Links A–F appear as small letters once discovered.
- The estate map uses node ids E1–E13. Positions for its markers aren't in `manor.json` yet: add `mapCenter` values to the config by reading them off `maps/estate.png`, or leave TODO placeholders.

## 5. Scene-specific behaviour (light touch; real puzzles come later)

- **Ballroom (G5):** the 10 dancers are baked into the background, with cut-outs. At `timeOfDay == midnight`, play a slow 2-frame bob by shifting each dancer cut-out ±1 px every 0.5 s.
- **Library (G7):** exit `secret_stair` → B7 stays locked until `organ_solved`. Pulse the green light faintly (lightmap tint ±10%) to hint at it.
- **Chapel (G18):** exit `crypt_stair` → B9 stays locked until `chapel_reconsecrated`. Add a debug "Reconsecrate" action that sets the flag. When it's set, swap the chapel's red ambient tint for a warm one (multiply pass over the background) and mark the chapel as a rest point.
- **Foyer (G1):** both stair exits → `U_landing` (placeholder for now).
- **Candles and fireplaces:** subtle flicker as in the Undercroft (flame pixels cycle `#F0D080 / #E09A6A / #D9694F`, glow ±2 px).

## 6. Acceptance checklist

- [ ] New Game → estate gate area (placeholder E1) → walking the graph reaches every one of the 59 nodes (debug teleport plus normal exits).
- [ ] The six scenes render exactly like `reference/<room>_1920x1080.png` at 1080p (hero and UI aside).
- [ ] Depth sorting: the hero is hidden behind pillars, armour, the bed, pews, the table and chairs when standing behind them; chandeliers are always on top.
- [ ] The hero can't walk through furniture, pillars, stairs or walls; clicking a blocked spot walks to the nearest walkable point.
- [ ] Every hotspot in the six scenes shows its exact text; every exit leads to the right node and spawns the hero at the matching door.
- [ ] Locked exits show their lock text and open once the flag or item is set via debug.
- [ ] The map screen shows visited and unvisited rooms correctly on all four tabs and survives save/load.
- [ ] Unit tests: graph loading and adjacency, lock evaluation, exit → spawn matching, prop depth rule (`baseY` vs feet), walkmask hit test, visited-state persistence.
- [ ] No new lint or type errors; existing tests pass.

When done, summarise the new modules, how to add a finished room (drop a scene folder in and set `scene` on the node in `manor.json`), and anything skipped or assumed.
