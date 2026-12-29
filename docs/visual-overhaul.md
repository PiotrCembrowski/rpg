# The Ashen Vow · Visual systems

The Godot 4.8 project uses the Compatibility renderer on desktop and WebGL 2. Open `godot/project.godot` and press F5. New Game opens on the chapel conversation. The walkable square, Ashford street and the campaign map use different render paths, so check all three when changing the look.

## Player controls

- **Graphics** is available in title Options and the sidebar's Display section. High enables higher resolution painted scenes, two drifting mist layers, light shafts, highlight bloom, lantern halos, weather and extra surface detail. Low uses the logical stage resolution, the basic color grade and vignette. Low keeps depth testing, silhouettes, water, gameplay cues and text.
- **Ambient motion** is independent of quality. Reduced slows the new atmospheric effects and removes weather particles. Off stops the atmospheric clock. Combat actions and movement still play. Screen shake has its own switch.
- **Auto** fills the design canvas. A fixed scale limits the size using whole multiples of the logical stage. Brightness applies to the scene beneath the HUD.
- Quality lives in the video section of the settings file. Missing or unknown values use High. No campaign save migration is needed.

## How the image is assembled

The original game combines projected depth maps, flat rooms with walk masks and layered battle stages. The approach here keeps those projection and input contracts. The chapel conversation established the palette of cold stone, amber highlights, oxidized bronze and muted burgundy. Spectral enemies and underground rooms use turquoise.

1. `scenes/ui/pixel_stage.gd` keeps a fixed logical coordinate system for clicks, combat, camera tracking and room triggers. It can render painted scenes at up to 1280×720 and the title at up to 1920×1080. The UI uses a separate 1920×1080 design canvas.
2. In the Inspector, open `scenes/fx/nocturne.tres` to tune fog density, vignette strength, bloom, shafts and the seamless noise texture. Each stage duplicates its material. `PixelStage.illuminate` sets location-specific overrides. `shaders/nocturne.gdshader` samples the stage once for grading and adds four highlight taps on High. The two mist layers follow the camera at different rates. `scenes/fx/weather.gd` draws deterministic rain, ripples, ash, leaves, sparks and dust without consuming gameplay randomness.
3. `scenes/fx/scenery.gd` passes the existing depth field to `shaders/patina.gdshader` in Ashford and baked interiors. It reconstructs the projected surface to place masonry and vegetation detail, darkens creases and adds light around warm sources. The world map keeps its existing terrain, water and occlusion systems.
4. In painted rooms, `shaders/prop_mask.gdshader` draws through each original prop's alpha at its existing sort depth. Keep prop boundaries, exits and hotspots in mind when repainting. The chapel square has a custom vertical scale to align the stairs and grave. Manor rooms without a dedicated painting use the procedural room layout, projected wall and floor textures, doorways and a depth-sorted book at the original description hotspot.
5. The actor shader reads new clothing and walking frames inside the existing actor bounds. Depth crops, tint, flashes, wading and hidden silhouettes still use simulation coordinates. Battles retain the original timing, targeting, hit stop and formation rules. The two vampires are drawn farther apart in the last encounter so the caster is visible. The interface and attack effects follow the rendered feet.
6. Campaign pins and services remain linked to the campaign data. Bellhaven loses its fire colors once cleared. The shared UI uses Cinzel headings, Source Sans 3 text and bronze frames. The original theme resource paths remain in place for existing scene references.

This is a layered 2.5D treatment. Wet reflections are painted or use the existing water shader. Fog and shafts are canvas effects. There is no 3D volumetric fog, real-time screen-space reflection pass or PBR mesh conversion. Some supporting rooms share architectural textures. Some small utility icons retain the original art. Combat uses posed sprites with animated transforms, particles and hit reactions.

## Art sources and maintenance

The new original illustrations and transparent sheets were generated with OpenAI image generation for this project. The references guided lighting and composition. The source PNGs and Godot import settings are in `assets/paint`. Keep their filenames stable. `scenes/fx/paint.gd` defines the atlas order, face crops and role aliases. Coordinates are in source pixels.

| Asset | Layout |
| --- | --- |
| cast, citizens | Four columns by four rows. Check portrait crops after replacing a figure. |
| walk | Four frames per row facing south, north, east and west. Diagonals share the side views. |
| atlas | Two columns by three rows in campaign order. Check pin placement against the new scenery. |
| outdoor, manor | Two by two battle backdrops. |
| stone, walls | Two by two material sets. Preserve mipmaps for projected sampling. |
| icons | Four by two inventory and weapon icons. |
| title, chapel, square, undercroft and manor rooms | Full painted scenes. The prologue and the explorable manor chapel have separate images. |

The font licenses are in `assets/fonts/OFL_cinzel.txt` and `assets/fonts/OFL_sourcesans3.txt`. Distribute the OFL notices with release builds.

## Validation and profiling

Run these commands from the Godot directory with Godot 4.8 stable. The profiling driver needs a graphical display. It uses a separate save directory and exits when finished.

```sh
godot --headless --import
sh run_tests.sh
godot --headless -- --verify-export
godot --audio-driver Dummy --windowed --resolution 1280x720 -- --drive=res://tests/tools/profile_visuals.gd
```

The driver waits 15 frames after switching each preset and times the next 60 completed frames. These are short stationary samples of a debug run under Xvfb with Mesa llvmpipe software rendering on Linux. Draw counts are averages. The results describe this cloud host. The 60 FPS target on a mid-range GPU still needs a hardware run.

| Scene | High FPS | Low FPS | High draws | Low draws |
| --- | ---: | ---: | ---: | ---: |
| Chapel square | 25.7 | 56.1 | 74 | 56.5 |
| Ashford street | 32.7 | 58.7 | 76 | 61 |
| World map | 29.3 | 37.6 | 128.9 | 101.2 |
| Undercroft | 25.5 | 53.0 | 65 | 46.3 |
| Graveyard battle | 24.9 | 49.0 | 127 | 113 |

The GUT suite includes atlas bounds, graphics persistence, live preset changes, capture mode, isolated materials and input round trips. Visual checks covered 960×540, 1280×720 and 1920×1080. A separate automated campaign run took the bridge and lakeside routes through Bellhaven to the final battle. For release QA, verify the Linux pack, launch the Web export over HTTP, and exercise the Windows build on a Windows machine.
