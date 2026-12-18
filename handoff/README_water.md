# THE ASHEN VOW — living water + the Drowned (Godot 4.8 handoff)

Two independent Claude Code tasks. Copy `godot/` over your project (it only adds files),
then give Claude Code one prompt at a time:

1. CLAUDE_CODE_PROMPT_living_water_and_nature.md — moving water, grass and tree wind, pixel particles
2. CLAUDE_CODE_PROMPT_drowned_encounters.md      — more fights near water, the Drowned and the Drowned Fisherman

Order: 1 then 2 is best (2 reuses the particle node from 1), but each works alone.

godot/assets/world2/fx_chunks/   effect maps aligned with bg_chunks (see prompt 1, section 0)
godot/assets/world2/near_water*.png  distance-to-water grids on the walk grid
godot/assets/battle/             drowned sprites + portraits
godot/data/design/*_drowned.json, encounters_water.json   data to merge
reference/water/                 debug images and previews
tools/                           export_fx2.py (regenerates fx maps), battle sprite engine with the new sprites
