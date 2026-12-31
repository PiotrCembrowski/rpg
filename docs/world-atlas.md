# The Ashen Vow — world atlas

## Opening the map

After the chapel battle, take one of Ashford's three gates or press **M** in town or on a campaign chapter. A gate puts Aldric on that gate's road. Opening with M resumes his last expedition. Esc returns to the place that opened the map. Press E at Stonebridge Crossing, Splitwood or the Watcher’s Keep for available battles and services. Esc leaves the list and resumes exploration. The existing campaign victory requirements still govern access to the house.

| Input | Action |
| --- | --- |
| WASD or arrows | Walk, interrupting a route |
| Shift | Run while steering or following a route |
| Left click | Walk to ground, a landmark, a label or a quest icon |
| Right click | Stop the current order |
| E or Enter | Enter or inspect the nearby site. In open country, start walking toward the main objective |
| Mouse wheel | Zoom about the cursor |
| Middle drag | Pan |
| Space | Recenter and follow Aldric |
| M while travelling | Switch between the full view and a closer following view |
| Q / G | Toggle the legend / dotted route |
| Tab / P | Journal / pause and save |
| F | Fast travel while walking toward a selected, discovered rest point |
| 2 | Open the sidebar map with custom markers and fast travel |
| Esc | Close a dialog or leave the atlas |

The road distance uses 32 ground units per metre. Travelling advances the in-game clock. The same ambush rules, terrain, equipment and supplies apply on both sides of the map transition. Rest points restore the party until morning. Traders at the dock, camp and Greenholt sell provisions at campaign prices.

## Editing the world

- Open `godot/scenes/world2/world_scene.tscn`. The root Inspector has road, grassland, forest, mountain and marsh speeds. Defaults are 120%, 100%, 75%, 65% and 50%. Bridges use road speed. The maximum zoom setting controls the closest view.
- `data/world2.json` retains the 1024 × 1024 walk grid, entrances, region polygons, encounters and story objective lookup. The existing floor and step checks apply to every planned leg. High western paved roads become mountain terrain when the grid is loaded. Route smoothing compares travel costs and checks the same body radius as movement.
- `assets/paint/kingdom.png` is the original terrain painting for this map. `landmarks.png` is a transparent 3 × 4 sheet of settlements, structures and foreground pieces. `walk.png` and `stride.png` supply the cardinal and mirrored diagonal poses. The miniature shows the Sunsteel sword upgrade. The project has no separate armor customization system.
- `scenes/world2/chart.gd` registers the painting to the old 3840 × 2160 projection. Each anchor maps a survey point to its painted counterpart in a 1120 × 630 layout. The shader interpolates this displacement while keeping the simulation in its original coordinates. Change the site rectangles and trees there, then adjust the independent label anchors in `world2_map_screen.gd`.
- `world2_fx.gd` controls local movement and illumination. High graphics animates the masked water, vegetation and clouds. Low graphics uses fewer layers and a smaller render target. Ambient motion controls the clock used for visual effects. The route and character stay interactive.
- `world2_hud.gd` owns the screen-space controls. Crimson Text and UnifrakturMaguntia are distributed under their SIL Open Font Licenses in `assets/fonts`.
- World saves continue to use `location.world.pos` and `facing`. Optional fields store the eight-way heading, zoom target, guide visibility and return destination. Closing the atlas remembers the journey in `flags.atlas_position`. Existing saves with just a spawn or position still load. The existing pre-campaign migration still returns legacy story saves to Ashford’s east gate.

## Verification

Run the following from the Godot directory with Godot 4.8 stable. The profile drivers use isolated save directories.

```sh
godot --headless --import
sh run_tests.sh
godot --headless -- --drive=res://tests/tools/profile_routes.gd
godot --windowed --resolution 1280x720 -- --drive=res://tests/tools/profile_visuals.gd
```

The atlas tests walk from the east gate to each of the 15 entrances, check manual interruption and blocked water, and verify camera, quest, save and trader behavior. The optional profile checks every leg of all 210 directed location pairs. On the cloud Linux machine, a headless debug sweep measured 23–30 ms median route generation with maxima of 342–442 ms across two runs. Long routes can cause a brief pause. The overview and following view measured about 10–11 FPS at 1280 × 720 on Mesa llvmpipe software rendering. Test on a hardware GPU to assess the 60 FPS target.

At close zoom the miniature and architecture retain their own resolution. The 1672 × 941 terrain painting gets softer as it is magnified. Painted contours and the edges of the original walk grid can differ slightly, especially at narrow banks. Collision and the dotted path follow the walk grid.
