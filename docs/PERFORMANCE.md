# Performance

The one place for performance work: the target, how to measure, what was measured, the ranked list of things to fix and what is next. A fresh session starts here. Update it as you work, not only at the end.

## Target

Owner (2026-12-30): "I want my current specs to be the recommended in order to play the game at max visual details."

So: **at the highest video options, 1920x1080, on the computer below, a steady 60 frames a second** (every frame under 16.7 ms).

| Part | This computer |
|---|---|
| Graphics card | NVIDIA GTX 1080 Ti, 11 GB (driver 580.196.07) |
| Processor | AMD Ryzen 7 5700, 8 cores / 16 threads, up to 4.65 GHz |
| Memory | 32 GB |
| Disk | NVMe |
| Display | 1920x1080 at 60 Hz (two of them; the game on one) |
| System | Ubuntu 24.04, KDE on X11 |
| Highest options | quality high (sun shadows, 2x anti-aliasing), view distance 150 % (3072 m), tree distance 3072 m, leafy trees "All trees"; what the owner plays at, fullscreen with vsync |

Clock speed of one core matters most: see "What limits the game".

## How to measure

`tools/perf_heavy.sh <label> [options]` opens a 1920x1080 window for about a minute per situation. Nobody may play or run tests meanwhile (it refuses to start beside another game). It never touches the player's saves or options: it plays the seed of the owner's world unsaved, with a user folder of its own (`out/perf/userdata`).

- Situations and options: the head of `tests/perf/heavy.gd` (`--only=flight,storm`, `--off=shadows,trees`, `--vsync`, `--shots`).
- Results: `out/perf/<label>/heavy.json` (`notes`, one entry a situation), `log.txt`, `usage.csv` (processor threads and graphics card each second).
- Every situation waits until trees, grass and terrain have loaded (owner: trees must finish spawning before a measured flight starts).
- Vsync is off, so a frame shows what it costs. **Over 16.7 ms a second** is the number the owner feels: each such frame is a missed picture.
- `tests/perf/frame_probe.gd` splits each frame: `process` (game scripts and the voxel engine), `deferred`, `draw` (the renderer, with any wait for the graphics card), `physics`, `other`.
- Compare only runs made the same day with the same script: the same code gave 3.1 slow frames a second in flight on one night and 5.2 the next morning (2026-12-31), so an old run is no "before".
- One run a measurement is enough to rank; repeat only to compare a fix before and after. The computer rests between runs: `tools/perf_usage.py` waits until it has cooled and stops a run over 88 C (processor), 82 C (graphics card) or under 5 GB free memory.
- `PERF_SCENARIO=leaves tools/perf_heavy.sh <label>`: what the leafy trees cost, part by part.
- `PERF_SCENARIO=stress tools/perf_heavy.sh <label>`: how many things the game can take, in stages. `tools/perf_heavy_mp.sh <label> host|client`: multiplayer. `tools/perf_table.py <label...> [--parts]` prints runs side by side.

## Progress

Steps agreed with the owner: 1 measure, 2 rank, 3 fix one thing at a time (own branch, measured before and after on the same route, the owner tries it before it merges), 4 a repeatable test with a frame time limit.

**Now: postponed by the owner (2026-12-31)**: "lets rather note these possible fixes for a later stage"; the looks of the trees come first. The grass list (item 2) and the tree bookkeeping (item 3) are fixed. When this work is taken up again: item 1, terrain collision, then item 4, the HUD, both researched and written out under "Postponed" below. Most of a slow frame in flight is now the voxel engine (`native`, 8 to 9 ms of it). The prompt for it is in `docs/next_prompt.txt`.

- [x] Heavy situations, first pass (2026-12-30)
- [x] What the slow frames in flight are made of: one thing off at a time
- [x] Castle and wildfire closer up
- [x] Stress test in stages (owner request)
- [x] Multiplayer: hosting and joining with 3 players near
- [x] As played, with vsync
- [ ] Not measured yet: players spread out (`tools/perf_heavy_mp.sh <label> host --spread=1500`), caves and digging, a raid on a nest, breath fights, the first minutes of a new world, long play (memory), 2560x1440

## Ranked list

State: open, in work, postponed, done (with the numbers after). Gains are measured by switching the thing off, so a fix gains at most that. "Look" is whether the picture changes.

| # | What | Measured cost | Work | Look | State |
|---|---|---|---|---|---|
| 1 | **Terrain collision** is built on the main thread as land loads, out to 96 m at high quality | With it off, slow frames in flight fall from 9.6 to 3.1 a second (fast flight 15.3 to 7.3) | Medium | No | **postponed** (owner, 2026-12-31); method found, see "Postponed" |
| 2 | **Grass list** made again in one go every 6 m the camera moves (`GrassLayer._redo_tiles`) | 6 to 8 ms each time (14 at worst), 7 times a second in flight. Off: 9.6 to 3.6 slow frames a second | Small | No | **done** (`fix/grass-list`, 2026-12-31): worked out on a worker thread, 1.5 ms at worst on the main thread. Flight 9.6 to 3.1 slow frames a second, average 9.3 to 7.9 ms; fast flight 15.3 to 9.2, 10.9 to 9.7 ms. Played by the owner 2026-12-31: "The grass fills in smooth and it does still bend when flying over it." |
| 3 | **Tree bookkeeping** when the camera enters a new 64 m cell (`FloraLayer._refresh_wanted`: about 9,400 cells looked at and sorted) and the start of new cells | 8 to 12 ms every 64 m; starting cells up to 24 ms now and then | Small | No | **done** (`fix/tree-list`, 2026-12-31): the list on a worker thread, the lookups in new land one piece at a time. Its own cost in fast flight 55 to 29 ms a second, worst 15.2 to 6.9 ms (list alone 14.3 to 1.4). **The count of slow frames did not change** (table below) |
| 4 | **The HUD** is drawn anew every frame (`Hud._draw_hud`) | About 1 ms of every frame standing still, 2.3 ms in flight. Off: 9.6 to 2.9 slow frames a second (fast flight 15.3 to 8.3) | Small to medium | No | **postponed** (owner, 2026-12-31), see "Postponed" |
| 5 | **Rare long stalls** after the scripts have run (`deferred`), worst as a storm begins | 38 to 112 ms, once or twice a run; cause not found | Unknown: find the cause first | No | open |
| 6 | **All animals and humans think on the same tick**, ten times a second (`FaunaSim.step`) | 9 ms at 200, 20 ms at 400, all in one frame; about 5 ms at an awake castle | Small: spread them over the ticks | No | open |
| 7 | **Dragon poses** worked out in full for every dragon, every frame (`DragonModel`) | 0.1 ms a dragon, half of all the cost of a crowd of them | Medium: far or unseen dragons less often | Slightly, far off | open |
| 8 | **Wildfire step** in one go | 12 to 15 ms each time with 200 to 300 fires; once 24 ms in `entities` | Small to medium | No | open |
| 9 | **Drawing animals and humans** (`CreatureView`) | 1.3 ms for 100, 3.5 ms for 400 | Medium: far ones less often | Slightly, far off | open |
| 10 | **Tree draw calls**, still half of all | About 1 ms of every frame at 3072 m | Medium to large | Depends | open |
| 11 | **A performance test with a frame time limit** (step 4), from `tests/perf/heavy.gd` | Keeps the gains | Small, after 1 to 4 | No | open |

Not worth touching: clouds and anti-aliasing (no gain measured), and anything else on the graphics card, which has more than half its time free. The processor time won by the list is what could pay for more to look at.

## Postponed: terrain collision and the HUD

Researched 2026-12-31; nothing is built. The owner chose to do these at a later stage. Both gains were measured before the grass and tree fixes, so expect less now.

### Terrain collision (item 1)

**Cause.** For each 32 m block of full-detail ground, out to 96 m, the voxel add-on builds a triangle collision shape on the main thread. Its 3 ms budget (`voxel/threads/main/time_budget_ms`) is only looked at between blocks, so one big block goes over it.

Headless trials outside flight, on 120 pieces of real surface (Godot 4.7.2, voxel add-on 1.7, seed 1), main-thread time a block or piece:

| Way | Average | Worst | Verdict |
|---|---|---|---|
| As now: 32 m blocks, about 4,700 triangles | 2.2 ms | 6.4 ms | |
| **Our own 8 m pieces near the player** | 0.05 ms | 0.1 ms | **the pick** |
| Our own 16 m pieces | 0.34 ms | 0.94 ms | the same way, fewer pieces |
| `physics/3d/run_on_separate_thread` | 0.02 ms | 0.04 ms | second choice |
| Jolt instead of Godot's physics | 2.7 ms | 6.8 ms | no gain |
| 16 m mesh blocks (`mesh_block_size`) | 0.41 ms | 0.96 ms | more blocks and more draw calls; not tried in flight |

- **The pick, our own pieces:** `terrain.generate_collisions` off. A worker thread copies the voxels (`VoxelTool.copy`) and meshes them (`VoxelMesherTransvoxel.build_mesh`, `get_faces`), 3 to 7 ms a piece; the main thread only makes the shape. About 4,700 rays found the same ground height as the engine's collision. The copy must be on the worker too: for a 16 m piece it took 5 to 9 ms.
  - Risk: landing, running or digging before a piece is ready. Pieces must be made ahead of a fast flight, and made again after a dig.
  - To change with it: `World.is_collision_ready` and `loaded_ground_height` (they ask `is_area_meshed`), `World.ground_below`, the rays of the camera, the aim and the climbing, human bodies.
  - Not checked: dug holes and ancient trees on their own, how many pieces a second a fast flight needs, a real flight.
- **Second choice, physics on its own thread:** one setting, but the physics step waits for whatever is still queued, so many blocks at once could still stall (not measured). `direct_space_state` is refused outside the physics step, so the camera's and the aim's rays would have to move there.
- **Left out:** a shorter `lod_distance` (changes the look); height map shapes (no caves or overhangs).
- Trial scripts: `spikes/collision_shape_time.gd`, `spikes/own_collision.gd`.

### The HUD (item 4)

`Hud._do_process` asks for a redraw every frame, also when nothing on it changed. From the runs of 2026-12-30 with and without it, in flight: `deferred` 1.8 to 0.1 ms and `draw` 3.0 to 2.4 ms a frame.

Idea, not tried: redraw only when a shown value changes, and keep the parts that move all the time (cooldown sweeps, the target ring, the way home) apart from the still ones.

## Leafy trees

2026-12-31, `feature/leafy-trees`, highest options with *Leafy trees* at "All trees" (32,600 trees). One planned session (`PERF_SCENARIO=leaves tools/perf_heavy.sh <label>`, `tests/perf/leaves.gd`) that takes the trees' parts away one by one, so it says by itself where the time goes; run once to find out and once to confirm. Milliseconds of the graphics card a frame:

| Standing over woods | First build | With the level for far trees |
|---|---|---|
| Everything | 5.5 | **4.3** |
| Without any trees | 2.9 | 2.9 |
| So the trees cost | 2.6 | **1.4** |
| of it: past 250 m | 2.2 | 0.9 (0.8 of it past 700 m) |
| to 250 m | 0.7 | 0.4 |
| their shadows | 0.3 | 0.2 |

- What the data said: nine tenths of the triangles were on trees past 250 m, a few pixels each. So trees past 700 m got a level of their own (SPARSE), so what is past 250 m went from 9 to 4 million triangles in reach. Shadows and near trees were not worth touching.
- **In flight** (graphics card 4.1 to 3.6 ms) slow frames are what they were: 5.1 and 6.8 a second at 40 m/s in the two runs, against 3.8 and 5.3 without leaves the same day; at 75 m/s 14.1 and 14.4, against 14.4 on `staging` that morning. Two runs differ by as much. What is left in a slow frame is the voxel engine (item 1).
- The trees' own work on the main thread in flight is 20 ms a second (31 at 75 m/s), about as before.
- Frame time standing over woods: 5.7 to 4.9 ms.

## Measured: the heavy situations (2026-12-30, `staging` at e988940)

One run each, milliseconds a frame, vsync off.

| Situation | Average | 99 % under | Worst | Over 16.7 ms a second | Graphics card |
|---|---|---|---|---|---|
| Standing over woods | 5.0 | 7.7 | 15 | 0 | 3.3 |
| Flight, 40 m/s | 9.5 | 24.0 | 48 | **10** | 3.1 |
| Fast flight, 75 m/s | 12.1 | 31.6 | 57 | **18** | 2.8 |
| Flight in rain | 11.2 | 27.7 | 44 | **17** | 3.4 |
| Flight in a storm | 11.8 | 28.6 | 134 | **15** | 3.5 |
| Walking pace in redwoods | 6.8 | 17.7 | 35 | 2 | 3.1 |
| Redwoods, foggy night | 6.5 | 12.7 | 17 | 0.1 | 3.7 |
| Circling an awake castle (32 humans, 114 creatures) | 10.5 | 21.9 | 31 | **5** | 3.6 |
| 60 animals and 6 dragons in view | 10.3 | 15.0 | 18 | 0.1 | 3.7 |
| Wildfire, 211 fires | 6.8 | 12.0 | 32 | 1 | 3.3 |
| Hosting, 3 players near, on the ground | 8.5 | 12.7 | 16 | 0 | 3.6 |
| Hosting, flight | 14.0 | 31.6 | 51 | **22** | 3.4 |
| Joined to a server, on the ground | 7.6 | 11.0 | 18 | 0.1 | 3.6 |
| Joined to a server, flight | 13.4 | 31.6 | 52 | **17** | 3.4 |

The server and the other players ran on this same computer, so real multiplayer should be a little better than these.

**As played, with vsync:** flight at 40 m/s averages 59.9 fps, fast flight 58.8, a storm 58.5. Vsync hides many of the short slow frames; what is left to feel is about 2 a second over 25 ms in fast flight and in a storm.

## What limits the game

One processor core (the main thread) is always full; the graphics card needs 3 to 5 ms of the 16.7 and is never the limit. **Moving over land is the problem, not looking at it.** The earlier belief that the slow frames in flight are the engine's and "nothing in the game's code to fix" (docs/DECISIONS.md, Phase 13) no longer holds: about half of a slow frame is now our own scripts (grass and tree lists), the other half mostly terrain collision.

Flight with one thing switched off (40 and 75 m/s, 25 s each, one run; runs differ by about 10 % of themselves):

| Off | Average ms (40 / 75) | Over 16.7 ms a second (40 / 75) |
|---|---|---|
| nothing | 9.3 / 10.9 | 9.6 / 15.3 |
| terrain collision | 7.3 / 8.7 | 3.1 / 7.3 |
| grass | 7.8 / 9.2 | 3.6 / 9.4 |
| trees | 6.1 / 6.9 | 3.3 / 7.9 |
| HUD | 5.5 / 6.4 | 2.9 / 8.3 |
| shadows | 8.2 / 10.6 | 7.0 / 15.7 |
| clouds | 9.4 / 12.7 | 9.8 / 19.1 |
| anti-aliasing | 8.9 / 12.1 | 8.9 / 18.1 |

A slow frame is several of these landing on the same frame, so taking any one away brings many of them under the limit.

### After the tree fix (2026-12-31, both runs that morning)

| | Average ms (40 / 75) | 99 % under | Worst | Over 16.7 ms a second |
|---|---|---|---|---|
| before (`staging` at 843bc26) | 8.7 / 11.1 | 19.2 / 27.0 | 33 / 35 | 5.2 / 14.2 |
| after | 8.3 / 11.1 | 19.6 / 23.8 | 30 / 28 | 5.8 / 14.4 |

The longest frames in fast flight are shorter; the rest is within what two runs differ by. In a slow frame our scripts fell from 3.5 to 2.4 ms (fast flight), but the voxel engine alone takes 8 to 9.

## What the game can take

`tests/perf/stress.gd`: standing still on grassland, one kind at a time in steps, then together; the rest between steps kept the computer under 83 C. "Holds 60" is 99 % of frames under 16.7 ms.

| Kind | Holds 60 up to | Next step tried | What runs out |
|---|---|---|---|
| Dragons in view (standing) | **40** (average 13.2 ms) | 80: 45 fps | posing them |
| Animals | **100** (6.3 ms) | 200: just over at 17.1; 400: 67 fps with 32 ms jerks | all thinking on one tick |
| Humans, fighting | **100** (7.9 ms) | 200: 81 fps with 19 ms jerks | the same, and drawing them |
| Clouds, extra | **800** (7.5 ms), the most tried | | |
| Trees | **4 times** as many drawn over each other (7.2 ms; 3 times the draw calls), the most tried | | |
| Fires | **300**, the game's own limit (4.4 ms, with a 15 to 24 ms jerk about once a second) | | the fire step |

All together, per step 5 dragons, 25 animals, 12 humans, 50 clouds and 15 fires (fires spread, some go out):

| Step | Dragons | Animals and humans alive | Fires | Average | 99 % under |
|---|---|---|---|---|---|
| 1 | 5 | 33 | 70 | 7.0 | 11.0 |
| 2 | 10 | 57 | 78 | 8.8 | 14.9 |
| 3 | 15 | 91 | 72 | 11.0 | 18.4 |
| 4 | 20 | 126 | 95 | 13.5 | 23.8 |
| 6 | 30 | 196 | 136 | 18.5 | 33.8 |
| 8 | 40 | 267 | 132 | 24.6 | 45.1 |

So a mixed battle holds a steady 60 up to step 2 and averages 60 or more up to step 4. Flying at the same time costs extra (the ranked list, 1 to 3). Dragons that fly and fight were not tried; they cost more than standing ones.
