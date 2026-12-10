# Interior kit (Python) — how the Morlaine House rooms were made

`iso.py` (room shell, lighting, export) + `kit.py` (furniture) + `rooms2.py` (the six rooms) generate a complete scene folder per room.

Requirements: Python 3.10+, `pip install pillow numpy`.

```
python3 rooms2.py foyer    out/scenes/foyer
python3 rooms2.py library  out/scenes/library
python3 ashford.py all     ../../assets/scenes      # Ashford's seven buildings (ashford_<room>/)
```

`ashford.py` also draws the townsfolk (`person()`: flat colours, 1 px outline, light from the
left, like the hero sprites; props named `npc_<who>`) and writes the `lights` data itself.

Each run writes `bg.png`, `prop_*.png` (cut-outs for depth sorting), `walkmask.png`, `lightmap.png` and `scene.json`.

## Adding a room

1. Copy one of the `elif which==...` blocks in `rooms2.py`.
2. `Room(nx, ny, wall_h, seed, oy)`: keep `oy + (nx+ny)*8 ≤ 350` so it fits 640×360.
3. `floor(...)`, `walls(...)`, then wall features: `window`, `door(to='G3')`, `portrait`, `fireplace`, `drapes`.
4. Furniture from `kit.py` (`table`, `chair`, `shelf`, `pillar`, `armour`, `candelabra`, `chandelier`, `figure`, `coffin`, `rug`) or your own `r.prop(depth, fn, name=...)` using `r.box(...)`.
5. `r.draw_props()` → `r.finish(ambient=…, moon=…)`.
6. `r.hot_box` / `r.hot_wall` for examine text, `r.exit` / `door_exit` / `edge_left` / `edge_right` for exits (targets are node ids from `manor/manor.json`).
7. `r.export(outdir, meta)`.

Rules: lights quantize to 7 dithered steps; one "wrong" story detail per room; boxes at z=0 automatically block walking; flat things (rugs, wall art) use `occlude=False`; hanging things (chandeliers) use `fg=True`.
