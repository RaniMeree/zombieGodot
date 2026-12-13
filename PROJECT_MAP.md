# Dead City Godot project map

Updated 13 December 2026. Keep this file current with every project change.

## Scope and launch

Owner-approved laptop graphics and gameplay pass for the Godot version. The browser project is separate. Preserve survivor files, save formats, online protocol and shared player state.

Run from the Godot project directory with `engine\Godot_v4.7.1-stable_win64.exe --path .`. Godot 4.7.1 runs Forward+ on desktop. The old Compatibility description and early FPS figures in README are historical. The main scene is scenes/main.tscn. scripts/main.gd sets up the clock, menu, lighting and gameplay. scripts/world_tiles.gd uses OLD_CITY=true to stream exported terrain, buildings and colliders. Rebuilding scenes/city.scn will not update this active city.

## Current systems

- The Graphics selector appears on the sign-in and returning-survivor screens. It saves user://video.cfg separately from accounts and survivors. Intel UHD starts on Performance without a saved choice. Other adapters start on Balanced. Explicit command line overrides are --performance, --balanced, --high and --scale=0.75.
- Performance renders 3D at 60%, Balanced at 75% and Quality at 100%. The HUD remains native. Camera limits are 105/175/500 m. Shadow ranges are 30/45/90 m. Performance disables screen-space reflections, ambient occlusion and glow, and omits directional shadows in storms and blizzards. Only Quality enables indirect screen-space lighting. The 60 Hz physics rate is unchanged.
- main.gd grades the sky, fog, ambient light and sun through the day. If export_out/lights_B.json is empty, data/avenue_lights.json supplies 120 existing lamp locations. Shadowless light fades from 32 to 46 m. Rebuild that list with `node tools/export/avenue_lights.mjs` from here if the sibling browser street layout or exported pole locations change.
- world_tiles.gd and shaders/street.gdshader share wetness and detail controls. The 3 by 3 streaming region retains up to three prior tiles, with 12 m hysteresis. Texture size caps are 512, 1024 and 4096. near_trees.gd, grass.gd and shaders/grass_wind.gdshader vary vegetation detail and bend grass with storm wind. house_dress.gd varies porch wear and clusters existing props.
- Rebuild laptop geometry with `engine\Godot_v4.7.1-stable_win64_console.exe --headless --path . --script res://tools/bake_laptop.gd` after baking the exported source city. Requires Node and the meshoptimizer package in tools/assets. The tool and tools/assets/laptop_mesh.mjs reduce dense meshes, partition large batches into 32 m cells and create distance detail levels. 41 generated scenes (about 248 MiB) are local under ignored export_out/laptop. Regenerate on a fresh checkout. Quality and missing or stale laptop scenes use the original geometry. Collision records are separate.
- opening_view.gd uses the door and window cell indexes to restrict updates. homes.gd indexes footprints for shelter. player.gd uses grounded travel after sliding and before unsticking. character.gd bakes AimWalk, caches infected models and shares muted tint materials. Mixed skin and clothing atlases still limit uniform recoloring.
- zombies.gd consumes step events offline. Sneaking, walking and sprinting multiply ordinary hearing by 0.45, 1 and 1.35. Exposed storm footsteps get another 0.75 multiplier. Connected walkers keep their previous sensing range. Crawlers check low obstructions. Hidden rigs can pause looping motion. survival.gd adds 25% water consumption while sprinting offline. sound.gd blends storm wind down to a quarter of its gain indoors.

## Offline verification

Run the following command from this directory. Keep both isolation flags. The game skips accounts, uses user://survivor_test.json and user://video_test.cfg and disables the network relay.

```powershell
.\engine\Godot_v4.7.1-stable_win64_console.exe --path . --script res://tools/laptop_route.gd -- --skipmenu --offline --wx=storm --time=16
```

Append --checks for functional QA or --probe for a paused rendering breakdown. For night use --wx=clear --time=22 in place of the storm/time arguments. Append --lighting for post-run captures in shots. The route runs three 10-second sweeps with streaming, weather, player and zombies, starting at (-120, 0) in horizontal coordinates. It positions the player programmatically, so collision and movement are checked separately. Vsync is off in these benchmarks. Avoid keyboard or mouse movement during the run. The old --bench camera path bypasses world streaming in OLD_CITY and drew just one object here.

## Results and limitations

Intel Core i5-1235U / Intel UHD, about 16 GB RAM. Godot 4.7.1 Vulkan Forward+, 1920 × 1009 viewport. Each number is one pass average in FPS.

| Run | Pass 1 | Pass 2 | Pass 3 | Evidence |
| --- | ---: | ---: | ---: | --- |
| Initial storm, previous 75% default | 9.95 | 5.33 | 4.13 | bench/laptop_before.log |
| Final storm, Performance 60% | 36.54 | 38.28 | 35.19 | bench/laptop_storm_final.log |
| Clear night, Performance 60% | 29.94 | 35.25 | 33.21 | bench/laptop_night.log |

Performance includes a resolution tradeoff. This comparison combines the new settings and code changes. Storm p99 frame times were 44–58 ms and 10–16% of frames exceeded 33 ms. Night p99 reached 60 ms. The averages do not guarantee a 30 FPS minimum. The initial benchmark and the first exploratory Performance run required termination after reporting. The final runs exited successfully. Godot still warns about 18–24 leaked ObjectDB instances on shutdown. Check long sessions, dense crowds, forests, other towns and live multiplayer separately. The offline checks do not certify them.

bench/laptop_qa_final.log records 25 passing rendered checks with the real integrated adapter, including movement, wall obstruction, storm shelter, hearing and memory, configuration isolation, and opening eviction and re-entry. Independent QA reviewed the source and evidence. The later night lighting adjustment was tested on the night route and the final storm route. Earlier intermediate logs include a failed animation call corrected in character.gd and errors with Godot's headless dummy renderer. Use rendered checks for validation.

