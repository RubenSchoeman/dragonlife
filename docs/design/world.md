# World generation (Phase 1)

Goal: an infinite, seeded world with mountains, valleys, caves, sea and lakes, eight biomes, flora, and a day/night cycle, inside the terrain performance budget (3 ms average, 8 ms worst frame at 2048 m view distance).

## Overview

```
seed ──► TerrainShape (plain class: noises + formulas)
           ├─► TerrainGraphBuilder ─► VoxelGeneratorGraph ─► VoxelLodTerrain (voxels, mesh, collision)
           ├─► BiomeSet.classify()  (biome at any x,z — gameplay, flora, colour)
           ├─► FloraScatter         (deterministic instances per 64 m cell)
           └─► WorldMap             (colour + height texture around the viewer, for shaders)
```

`TerrainShape` is the single description of the world's shape. It is written twice: once as GDScript formulas (`height_at`, `climate_at`, `sdf_at`) and once as a voxel graph built by `TerrainGraphBuilder`. A unit test (`test_terrain_graph.gd`) compares the two at sample points, so they cannot drift apart silently. Both use the same `ZN_FastNoiseLite` objects.

Why two copies: the graph is native and fast enough to fill voxels; the GDScript copy answers single-point questions (ground height, biome, water depth, flora placement) on server and client without touching voxel data, so it also works for areas that are not loaded.

**Rule: when the height or cave formula changes, change `TerrainShape` and `TerrainGraphBuilder` together and run the parity test.** Changing either changes every existing world — once saves exist (Phase 4) the formula needs a generator version number in the save.

## Terrain shape

All fields are 2D noise over (x, z), values about −1..1:

| Field | Period (m) | Use |
|---|---|---|
| continent | 3000 | sea vs land, inland lift |
| mountain mask | 2500 | where mountains rise |
| ridge (ridged fractal) | 1600 | mountain and volcano shape |
| hills | 300 | small relief everywhere |
| temperature | 4000 | climate |
| moisture | 3000 | climate |
| volcanic | 3500 | volcanic highlands |
| lake | 500 | inland basins |

Height = base level (sea floor −90 m → land +10..20 m) + hills × roughness + mountains (up to ~340 m) + volcanic highlands, then lake basins are pressed down to −7 m. Climate shapes the land: hot-dry land is smoother (desert), wet lowland is flattened to just above sea level (swamp).

Caves are 3D noise: cheese caverns with pillars, wide spaghetti tunnels and thin noodle passages, under land only, down to about 200 m below the surface (generator version 2; see `docs/design/caves.md`). Tunnels and noodles only break through the surface inside cave-mouth zones (taken from the hills field, roughly 15% of the land); caverns never reach it.

## Water

Sea level is y = 0. Any open terrain below 0 is water: the sea, and inland lakes where the lake field presses a basin below sea level. All water is at the same level — no raised lakes or rivers yet.

- Rendering: one large plane that follows the camera. It is hidden where the surface is clearly above sea level so it does not show inside caves.
- Gameplay: `TerrainShape.water_depth_at(x, z)`; no voxel water.
- Known limit: digging below sea level next to water does not flood. Revisit if it matters in play.

## Biomes

Biomes are `BiomeDef` resources in `content/biomes/*.tres`, loaded by `BiomeSet` (to be taken over by `ContentRegistry` in Phase 6). Each has ranges for effective temperature, moisture, height and volcanic value, a priority, ground and cliff colours, and flora densities. `BiomeSet.classify()` returns the first biome, in priority order, whose ranges all match; the last one (plains) is the fallback.

Effective temperature falls with altitude, so high ground turns to snow.

Order: volcanic → snow → coast (also sea and lake beds) → desert → swamp → redwood → forest → plains. Redwood is cut out of the forest alone, so old saves still load (`trees.md`).

Adding a biome that reuses existing terrain shape is a new `.tres` only. A biome that needs a new land shape also needs a formula change (see rule above).

## Terrain colour

`WorldMap` keeps a 256×256 texture at 32 m per texel (8 km square) centred near the viewer, rebuilt on a worker thread when the viewer moves 1 km. It holds the biome ground colour, cliff colour and the surface height. Shaders read it through global shader uniforms.

The terrain shader:
- flat shading from screen-space derivatives;
- ground colour on flat faces, cliff colour on steep faces and anywhere well below the surface (cave walls);
- Transvoxel transition handling for LOD seams.

Chosen over per-voxel material channels because it costs no extra voxel memory or generation time, and biomes are large and smooth enough for 32 m texels.

## Flora

`FloraDef` resources in `content/flora/*.tres` (mesh kind, colours, size range, draw distance). `FloraScatter` is a plain class: for a 64 m cell and a flora type it produces the same instances on every machine from the seed. It skips water, steep slopes and cave mouths, and uses the biome's density for that flora.

`FloraLayer` (client only) keeps cells around the viewer, generates them on worker threads and draws them as one `MultiMesh` per cell and type (trees further than 384 m: per block of 4 × 4 cells and type, `trees.md`, "Cost"). Trees are drawn far (the tree distance option, default 640 m, up to 3072 m; `set_tree_distance`), small plants and rocks near (≈192 m × the view distance ratio; `set_range_scale`). Trees have leaves out to the leaf distance option (`FloraLeaves`, `set_leaf_distance`; `trees.md`, "Leaves"). Console `trees [stats | range <m> | leaves <m>]`; scenario `tree_distance` measures the cost. Meshes are built in code (`FloraMeshes`). The kinds of tree: `trees.md`.

The server will use `FloraScatter` directly when flora gets gameplay (Phase 6: holding onto trees, edible plants). Flora on dug-away ground is not handled yet (Phase 4).

## Ancient trees

Huge rare trees built into the terrain itself (voxel modifiers baked from a mesh, painted by the terrain shader), not flora. See `docs/design/ancient_trees.md`. `World.terrain_sdf` includes them; plants and roads keep clear of their feet.

## Day and night

`WorldClock` (plain class): total seconds, day length 20 min (from the decision log), time scale. `SkyRig` (node) turns the sun, and blends sky, fog, ambient and sun colours by sun height. The clock will be owned by the server and synced in Phase 3.

### Sky

Owner request 2026-12-27: a better looking, bigger and more visible sun and moon. The sky is `sky.gdshader` (it replaced `ProceduralSkyMaterial`; the horizon-to-top gradient is the same formula, curve 0.15, which `cloud.gdshader` copies):
- **Sun:** a flat 10-sided disc, 0.065 rad round (about 14 times the real sun), very bright (the tonemapper whitens it), warm orange when low, with a wide soft glow. Hidden below the horizon.
- **Moon:** a flat 12-sided disc, 0.055 rad round, pale blue-white with four flat darker craters and a faint glow, lit from the sun's side so it shows phases: it sits opposite the sun but swings up to 1.1 rad ahead of and behind it over an 8-day cycle (`SkyRig.moon_dir_at`). The dark side hides the stars behind it. Brighter at night, faint by day. The light at night still comes from opposite the sun.
- **Stars:** one in a few hundred direction cells, fixed, at night only, fading near the horizon.
- Overcast, a storm or being inside a cloud hide all three (`weather_grey`, `storm_dark`, `in_cloud`, `in_deck`). No `TIME` in the shader, so the sky costs nothing extra while still.
- Scenario `sky` (screenshots `sky_sun`, `sky_moon`, `sky_sun_overcast` with `tools/screenshot.sh sky`).

## Time menu (singleplayer)

Owner request after a play-test. Top right of the screen (`TimeMenu`, a node that keeps running while the game is paused): the day and hour, and in singleplayer five buttons: play (x1), pause, x2, x4, x8; the current one is orange. Keys (InputMap): `time_pause` P (pause / play again at the same speed), `time_faster` `]`, `time_slower` `[`. Console: `speed [pause|play|faster|slower|1|2|4|8]`.

- `TimeControl` (plain class) holds paused and speed; `Session.apply_time_control()` puts it into effect.
- **Fast forward speeds up in-game time, not the simulation.** `WorldClock.speed` multiplies `time_scale`; `WorldClock.rate()` (= time scale × speed) is what everything on in-game time reads: the day and night, growth (age), rotting, the mother's and wild dragons' hours. Movement, physics, fights and the drain of vitals stay real-time, so the dragon is still controllable at x8 and the physics ticks are not multiplied.
- **Pause stops the whole game** (`SceneTree.paused`): physics, AI, vitals, the clock, autosave. The HUD, console and time menu keep running (`PROCESS_MODE_ALWAYS`); pausing lets the mouse go so the buttons can be clicked.
- Not in a shared game (host, client, dedicated): one player would change time for everyone; there the menu shows only the clock. The world's own `time_scale` (saved, `timescale` command) is the shared, difficulty-style setting.
- The speed is not saved: a game always starts at x1, not paused.

## Debug commands

`tp <x> <z>`, `time <hour>`, `timescale <x>`, `speed <x>`, `where` (position, height, biome), `findbiome <id>`.

## Loading order facts (learned the hard way)

- Far terrain first gets coarse collision; full-detail mesh comes later, and its collision a few frames after the mesh. `World.loaded_ground_height()` returns NAN until the full-detail mesh exists, and scenarios use `wait_for_ground()`, which also waits for a steady reading. Phase 2/3 spawn code must do the same before dropping a dragon onto the ground.
- All noise fields are 0 at the world origin, so (0, 0) is always on a coastline. Spawn points come from `TerrainShape.find_land()`.

## Scenarios

| Scenario | Checks |
|---|---|
| `worldgen` | terrain collides where `TerrainShape` says, a cave is really hollow, water areas exist |
| `biomes` | all biomes are found near the origin; screenshot of each |
| `flora` | flora appears around the viewer; none in water |
| `daynight` | clock drives sun; screenshots at noon, dusk and night |
| `time_menu` | five buttons top right; x8 runs the clock and growth 8× as fast; pause stops the clock, growth and the dragon; keys and `speed` do the same; time scale × speed; screenshots menu, paused |
| `flythrough` | 60 s flight at 40 m/s; frame time against the budget (real renderer only) |

`tools/check.sh` runs the unit tests and every scenario headless.
