# Decision log

Newest at the bottom. Each entry: date, decision, reason.

## 2026-11-12 — Initial interview

| Topic | Decision | Reason |
|---|---|---|
| Engine | Godot 4, latest stable (exact version pinned below once installed) | Native Linux, text-based scenes/scripts, headless test runs, built-in multiplayer |
| Language | GDScript for gameplay; native `godot_voxel` add-on for terrain | Fast iteration; heavy work stays native |
| Terrain | Smooth voxel terrain with LOD, fully destructible | Natural-looking dug tunnels; long view distance for flying |
| Visual style | Flat-shaded low-poly, simple palettes | Cheap to render, cheap to generate in code |
| World | Infinite, seed-based, chunk-streamed; only edited chunks saved | Suits fast flying travel |
| Multiplayer | Server-authoritative; singleplayer = local server; host-from-menu and headless dedicated from one build | One code path |
| Transport | ENet, join by IP (no Steam yet) | Simplest; revisit later |
| PvP | Always on | Owner's choice |
| Art | Models and animation generated in code; replaceable later | Reproducible, no art pipeline needed |
| Dragon types at launch | Fire, Water, Ice, Earth | |
| Death | Continue as a living offspring (bloodline); otherwise new egg in same world | Makes raising young matter |
| Growth pace | ~20 min in-game day, adult after ~8 days (2–3 h real time); tunable | |
| Courtship | NPC dragons and other players | |
| Dig control | Held key, default `E`, rebindable, aimed at camera target | Assumption — not yet confirmed by owner |
| Tracking | Docs in repo + git, one commit per completed task | |

## Pinned versions

Installed by `tools/setup.sh` (Godot and voxel add-on are git-ignored; GUT is committed).

- Godot: 4.7.2-stable, official build, at `.tools/godot/godot` (override with `GODOT=` env var)
- godot_voxel: Voxel Tools 1.7 GDExtension (release tag `v1.7x`), at `addons/zylann.voxel` — stock engine + extension chosen over the custom engine build so official export templates keep working
- GUT: 9.7.1, at `addons/gut`
- Renderer: Forward+ (Vulkan) for now; revisit Mobile renderer in the performance pass

## Phase 0 spike results (2026-11-12)

Measured on GTX 1080 Ti, 16 threads. Scripts: `spikes/terrain.gd`, `spikes/netdig.gd` (+ `spikes/run_netdig.sh`).
Setup: `VoxelLodTerrain`, Transvoxel mesher, 7 LODs, view distance 2048 m, mesh block size 32, untextured material.

- (a) LOD terrain: **pass.** 0.6 ms/frame standing still (max 1.2 ms), 0.6 ms average / 4 ms worst while flying at 40 m/s. First collision under the viewer after ~0.4 s. ~670 mesh blocks loaded. Bare terrain only — no flora, water, shadows tuning or entities yet.
- (b) Runtime dig: **pass.** `VoxelTool.do_sphere` in remove mode; collision followed within 17 ms (≈1–2 physics frames); 5 m sphere gave a 5 m deep hole.
- (c) Headless server: **pass.** Terrain generates, collides and can be dug with `--headless` (collision update 32 ms).
- (d) Dig-op replication: **pass.** Server and client generated identical voxel values from the seed, and matched exactly after applying the same op. One op is ~32 bytes.

**Decision gate: keep `VoxelLodTerrain` + deterministic generation + replicated edit ops.** No fallback needed.

Findings to carry forward:

- Edits only succeed in loaded areas ("Area not editable" otherwise). The server must keep a `VoxelViewer` (with `requires_collisions`) at every player, and should also keep one wherever AI needs to dig or collide. Wait for `is_area_editable` before applying queued ops, e.g. for late joiners.
- `VoxelGeneratorNoise` is plain 3D noise (floating blobs). Phase 1 needs a real generator: `VoxelGeneratorGraph` (native, fast, preferred) or `VoxelGeneratorScript` (GDScript, slow).
- The default material shows LOD seams and no flat shading; Phase 1 needs a terrain shader (flat normals from derivatives, biome colour, Transvoxel transition support).
- Edit persistence candidates in the add-on: `VoxelStreamSQLite`, `VoxelStreamRegionFiles` (evaluate in Phase 4 against storing an op log).
- The scenario harness accepts `spikes/<name>` as a scenario name.

## Performance budgets

Target 60 fps (16.6 ms) on the reference machine with the full game running. Terrain alone must stay under 3 ms average and 8 ms worst frame during the Phase 1 fly-through scenario at 2048 m view distance. Revisit when flora and entities exist.

## Phase 1 — World generation (2026-11-12)

Design: `docs/design/world.md`.

| Topic | Decision | Reason |
|---|---|---|
| Generator | `VoxelGeneratorGraph` built in code by `TerrainGraphBuilder`; the same formulas in GDScript in `TerrainShape`; a unit test keeps them equal | Graph is fast enough for voxels; the GDScript copy answers height/biome/water questions anywhere without loaded voxels |
| Noise | `ZN_FastNoiseLite` (from the voxel add-on) for both copies | The graph's fast-noise nodes need it, and it gives identical values from GDScript |
| Water | Everything open below y = 0 is water; one plane that follows the camera; no voxel water | Cheap and simple. Lakes are basins pressed below sea level. No raised lakes, rivers or flooding of dug holes yet |
| Biomes | Data files; first match in priority order on temperature, moisture, height and volcanic value | Predictable and editable without code |
| Terrain colour | Coarse world-map textures (32 m per texel, 8 km square) read through global shader uniforms | No extra voxel channels (memory and generation time); biomes are large and smooth |
| Flora | Positions computed from the seed per 64 m cell (`FloraScatter`), never saved or networked; drawn as MultiMeshes | Deterministic like the terrain; server can compute the same plants in Phase 6 |
| Collision | Only the two finest detail levels get collision (`collision_lod_count = 2`) | Building far collision caused frame hitches and nothing needs it |
| Key bindings | Default actions are added in code (`InputDefaults`), not in `project.godot` | Easier to maintain; rebinding in Phase 12 overrides them |
| Day length | `WorldClock`, 20 min per day; `time` command only moves forward | Day-based systems (growth) must never run backwards |

### Phase 1 fly-through result

`tools/screenshot.sh flythrough` — 60 s at 40 m/s, 1280×720, GTX 1080 Ti, everything on (terrain 2048 m, water, flora, sky, shadows):

- average **1.3 ms**, 99th percentile **4.9 ms**, worst **13.3 ms**, no frame over 16.6 ms.
- 53 of 47 000 frames (0.1%) were over 8 ms. Without flora it is about the same, so these come from terrain mesh/collision updates, not plants.
- Full-detail ground under the viewer was ready 11 ms after stopping.

The Phase 0 budget said "worst frame under 8 ms" for terrain alone; that is **not met** (13 ms). Accepted for now because 60 fps holds; revisit in the Phase 13 performance pass.

Budgets the `flythrough` scenario now enforces: average under 8 ms, 99th percentile under 16.6 ms.

Settings that mattered: `voxel/threads/main/time_budget_ms = 3` (was 8), 2 flora cells shown per frame, collision on 2 detail levels only.

Findings to carry forward:

- Far terrain first appears coarse; the full-detail mesh comes later and its collision a few frames after that. Use `World.loaded_ground_height()` (NAN until ready) and wait for a steady value before placing anything on the ground.
- Collision exists only within about 130 m of a viewer. Anything that must collide further away (AI) needs its own `VoxelViewer`.
- All noise is 0 at the world origin, so (0, 0) is always coast. Use `TerrainShape.find_land()` for spawn points.
- Changing `TerrainShape`, biome ranges or flora densities changes existing worlds. From Phase 4 (saves) on, such changes need a generator version in the save.
- Do not wait for a process with `pgrep -f <text>` from a tool script: it matches its own shell.

## Phase 2 — Dragon controller (2026-11-12)

Design: `docs/design/dragon.md`.

| Topic | Decision | Reason |
|---|---|---|
| Movement code | Plain class `DragonMotion.step(input, on_floor, submersion, delta)`; the `Dragon` node only moves the body | Same code for server, client prediction, bots and unit tests |
| Input | `DragonInput` data object written by `PlayerController` (keys + camera), scenarios or later the network | One way in for every kind of controller |
| Flight model | "Arcade": speed and climb go toward targets per held key (flap, glide, dive, brake) plus a swoop bonus; not real aerodynamics | Predictable, easy to tune and to test; cheap for many NPC dragons |
| Steering | Camera-relative: the body turns toward the held direction; in the air `move_back` brakes instead | Head-only look when standing still falls out of this; braking needs a key in flight |
| Model | One skinned mesh (about 400 triangles, 31 bones), every vertex on one bone, all bones rest unrotated | One draw call per dragon; animation is plain axis rotations |
| Animation | `DragonAnimator` computes bone rotations in code each frame; no IK | No animation assets; feet may slide a little |
| Folded wings | Rotated down the flank and scaled to 60% | Rigid membrane triangles cannot pleat; scaling hides it cheaply |
| Collision | One upright capsule; layers 1 = terrain, 2 = creatures | Cheap; ground-height rays must not hit creatures |
| Loading guard | A dragon does not move until terrain around it has been loaded for 10 physics ticks | Prevents falling through ground at spawn and after teleports |
| Smooth motion | Engine physics interpolation on, but only the dragon uses it (world, cameras and the model's pose are excluded) | Physics runs at 60 Hz; screens may be faster |
| Dragon types | `DragonDef` resource in `content/dragons/`; only `fire` exists until Phase 7 | Data-driven from the start |
| Free camera | Kept as a debug tool (F3, `freecam`); Phase 1 scenarios use it through `Scenario.camera()` | Still needed for looking at the world and for performance runs |

Result of `tools/screenshot.sh flythrough` with the dragon in the scene: average 1.3 ms, 99th percentile 5.0 ms, worst 15.8 ms (no real change from Phase 1).

Findings to carry forward:

- `World.loaded_ground_height()` casts a ray on the terrain layer only. Anything new that is solid must stay off layer 1.
- `Dragon.is_grounded()` (not `is_on_floor()`) tells whether a dragon really stands on loaded ground; `is_on_floor()` is stale right after a teleport.
- Vertex colours need `vertex_color_is_srgb = true` on the material, or they look washed out.
- 20 s of flight at 24 m/s never had to wait for terrain (`Dragon.waiting_ticks` stayed 0). Dive speed (38 m/s) over long distances is untested.
- `DragonMotion` takes water depth from `TerrainShape` (the formula), so water in dug holes and flooded caves is not swum in. Revisit with digging (Phase 4).
- For Phase 3: `DragonMotion` state to sync is `mode`, `velocity`, `yaw` (plus position); `flap_allowed` comes from the server (stamina).
- For Phase 5: charge stamina while `DragonMotion.flapping` is true; set `flap_allowed = false` when empty.
- For Phase 8: size is not scaled yet. `DragonDef` holds adult numbers; growth needs a scale applied to rig, capsule, camera distance and speeds.

## Phase 3 — Networking core (2026-11-13)

Design: `docs/design/networking.md`.

| Topic | Decision | Reason |
|---|---|---|
| Modes | One `Session` node; mode from the command line (`--host`, `--connect`, `--server`, none = singleplayer) via `NetConfig` | One code path; the menu (Phase 12) will fill `NetConfig` instead |
| Singleplayer | Runs as a server on Godot's `OfflineMultiplayerPeer` (peer 1) | Same rules as a hosted game; no sockets opened |
| Movement authority | Each client runs `DragonMotion` for its own dragon and reports the result every tick; the server checks it (`MoveCheck`: speed limit with margin, not buried in ground) and sends a correction if it fails. No input replay | Zero input lag and much simpler than server simulation with rewind; terrain is identical on both sides so honest clients are not corrected. Fits CLAUDE.md rule 1 ("client-predicted, server sanity-checks it") |
| Corrections | Numbered; reports with an older number are ignored | Reports already on their way when the correction left must not be checked against the new position |
| Remote dragons | Puppets interpolated from timed states: clients 100 ms behind (20 snapshots/s), server 50 ms behind (60 reports/s) | Smooth with jitter; small cost in delay |
| State packing | `DragonState` 30 bytes (positions 32-bit, velocity and angles 16-bit) | ~6 KB/s per client for 10 dragons |
| Range | Spawn within 1500 m, despawn past 1700 m, checked every snapshot | Covers what can be seen at flying height; hysteresis stops flicker |
| Server terrain | A `VoxelViewer` (300 m, collisions, no meshes) on every remote player's dragon | Move checks need voxels there; AI and digging will too |
| Time | `Session.tick` counts physics ticks; `RemoteClock` maps the other side's ticks with a smoothed offset; world clock re-sent every 10 s | Puppet stamps need a shared timeline |
| Default port | 24555 (UDP, ENet); the multiplayer test uses 24556 | |
| Client `tp` | Asks the server, no permission check | Debug console is not reachable by players yet; cheat permissions with options (Phase 12) |

Multiplayer test result (`tools/run_mp_test.sh`, all three processes on one machine): BotB's view of BotA mid-flight was ~2 m from the server's position; after landing, under 1 m on all machines; world clocks within 0.03 s; zero rejected honest moves over ~5500 reports; both cheats (400 m jump, 4 m into the ground) rejected and put back.

Findings to carry forward:

- Other machines see a remote player ~150 ms + network delay late (server delay plus client delay). Combat (Phase 7) hit checks may need to look back in time.
- Puppets have no collision response and dragons do not collide with each other (layer 2 is not in the dragon's mask).
- `MoveCheck` does not check flapping yet: Phase 5 must reject climbing while out of stamina (allow ~1 s for the message to arrive).
- Things the server changes on a remote player's dragon (teleport, later knockback) go through `Session._correct`; anything else written to the server's copy is overwritten by the next report.
- Code that needs "the player's dragon" must use `Main.dragon` / `Session.local_dragon` (null on a dedicated server and on a client before `welcome`).
- Spawned world-content (flora, fauna, NPC dragons) should reuse `Interest` and the snapshot loop rather than adding a second path.
- Only tested on one machine (no real latency or packet loss).

## Phase 4 — Digging and terrain persistence (2026-11-13)

Design: `docs/design/digging.md`.

| Topic | Decision | Reason |
|---|---|---|
| Terrain truth | Seed + ordered **edit log** of ops (14 bytes each), owned by the server; one log for network, late join, save and reload | Smallest data; one code path; saves do not depend on the add-on's block format |
| Block streams | Not used for saves (`VoxelStreamSQLite`/`RegionFiles` rejected). Terrain gets a `VoxelStreamMemory` only so applied edits survive unloading (replaced in Phase 10 by full load mode, see there) | Without a stream an edited block comes back undug after unloading (`spikes/dig_persist.gd`) |
| Applying ops | Only where loaded; pending ops indexed by 64 m cell, applied near viewers within 1.5 ms per tick | Edits fail in unloaded areas; replay must not stall a frame (one op ~0.2 ms) |
| Op kind | Only "remove sphere" at full strength (order-independent, idempotent) | Ops loading in different order give the same result. Ops that add material (nests) will need ordering |
| Dig control | `dig` action (default `E`), aimed from the camera through the screen centre, bite = first surface within `dig_reach` of the chest | Still to be confirmed by the owner |
| Dig power | Bites per second = `dig_rate × dig_power`; `dig_power` is a world setting (save) | Ratio, per CLAUDE.md rule 5; difficulty and growth multiply into it later |
| Server check | Reach (+2 m slack), rate (one bite of credit), ground near target, above y = −300; client sends only the target point | Server computes the op itself |
| Replication | Live ops broadcast to all clients regardless of range; whole log after `welcome` in 1000-op chunks; all on ordered channel 0 | Small and rare; ordering makes catch-up trivial |
| Saves | `user://saves/<name>/`: world.json, players.json, entities.json, edits.bin (zstd); format number per file, `SaveMigrations` steps; written via .tmp + rename | Versioned and crash-safe |
| Generator version | `TerrainShape.GENERATOR_VERSION` stored; a save with another version is refused | Edits would land on different ground |
| Save name | `--save=<name>`, default `seed<seed>`; scenarios do not save unless asked; `--nosave` | Seeds do not overwrite each other; tests start fresh |
| When saved | Quit (window close, `quit`), autosave every minute, `save` command; dedicated server reads commands on stdin (`ServerConsole`) | Ctrl+C/SIGTERM kill Godot without running any code |
| Players in saves | By name; back at the saved place if the dragon type matches | No accounts yet |
| Flora | Plants whose base is in a dug sphere are not drawn (filtered on the main thread when a cell is shown, and when an op lands) | Flora stays deterministic; no flora data in saves |
| Dug walls | Terrain shader turns rock-coloured from 5 m below the (coarse) surface height instead of 14 m | Tunnels showed grass colour inside |

Results: `dig` scenario — 9 s of digging took 10 bites and put the dragon 7.5 m down; `mp` test — voxels at early (late-join) and live edits are identical on server and both bots; `save_reload` — edits survive unloading, and a second process loading the save gets every edit, the dragon's place, time and settings.

Findings to carry forward:

- New ops that *add* material must keep log order where they overlap earlier ops (see design note "Op order").
- `World.is_collision_ready()` is false while edits are pending near a point; anything that places itself on the ground should use it.
- The server applies pending edits only near players (its viewers). An NPC or AI that digs or walks far from players needs a viewer.
- Far, coarse terrain is generated without edits until an area has been loaded at full detail in this process.
- Water still comes from the formula: dug holes below sea level stay dry, and the water plane can show inside tunnels below y = 0.
- `Session._exit_tree` saves using `Dragon.position` (dragons sit under Main at the origin); keep dragons there or save before the tree exits.
- A new `class_name` script needs `REIMPORT=1` once; until then scenarios fail with "does not compile" (the runner now reports it instead of hanging).
- Godot ignores SIGINT when started as a background job from a non-interactive shell; use the stdin `quit` or the `quit` command in tests.
- Saves grow by 14 bytes per bite (≈ 25 KB per hour of steady digging per player, before compression). Revisit (compaction) past ~100 000 ops.

## Phase 5 — Survival vitals (2026-11-13)

Design: `docs/design/vitals.md`.

| Topic | Decision | Reason |
|---|---|---|
| Stats | `Vitals` (plain class) with five `Stat`s: health, food, water, stamina, energy; food and water stored as "how full" | All bars read the same way; one rules class to unit-test |
| Numbers | Per dragon type in `DragonDef` "Vitals" group; ratios from `WorldSettings` | Data-driven (rule 3), tunable by ratios (rule 5) |
| Drain times | Food 30 min, water 20 min at rest; busy activities ×1.2–2 | Assumption — owner to judge in play-test |
| Activity | Worked out on the server from mode, wing-beat flag and speed (`VitalsActivity`), never from a client's "I am running" | Cheat-resistant; same code for local and remote players |
| Exhaustion | Stamina 0 → cannot flap or run until back to 25 %; gliding recovers slowly (8/s), resting fast (20/s) | Hysteresis stops flicker; climb-and-glide is the way to travel |
| Server flap check | After 1 s of exhaustion, reports with a wing beat or a smoothed climb above what a swoop explains (+2 m/s) are rejected | 1 s covers the message delay; single-tick bumps over the ground must not count |
| Vitals to client | Server → owner only, 10 per second, 7 bytes, unreliable ordered (channel 3) | HUD and flap/sprint permission; nobody else needs them yet |
| Eating/drinking | Held `eat` action (default `F`); the server checks food within 2.5 m of the mouth, else water under the mouth (all water drinkable) | One key, server decides |
| Placeholder food | `FoodDef` (`content/foods/`), `FoodItems` under World, replicated to all without range limit, saved in `entities.json`, made by the `food` command | Real food comes with Phase 6; Phase 6 should move items to `Interest` |
| Debug console | On-screen overlay (`` ` ``), runs `DebugConsole` commands; the dragon ignores keys while it is open | Play-testers need `food`, `setvital` etc. in a normal run |
| Server terrain | **The server no longer puts voxel viewers on remote players; its terrain checks use `World.terrain_sdf` (formula + `EditLog.carve`)** | `VoxelLodTerrain` loads full detail round one viewer only (`spikes/two_viewers.gd`); see design note "Server terrain" |
| Physics interpolation | Only where there is a screen | Without one the interpolated transform only moved on teleports |
| Death | Health 0 → dead: input ignored, `DragonMotion.limp` (drops instead of gliding), lies on its side; back at the world spawn point with full vitals after 5 s (`respawn` at once) | Stub until eggs (Phase 8) and offspring (Phase 10) |
| Dead flag | `DragonState` bit 8; the server overwrites the flag in client reports with its own vitals | Others must see the body; the server decides who is dead |
| Fall damage | `FallTracker` per player: fastest fall over the last 6 ticks when the mode goes air → ground; over 14 m/s costs 4 health per m/s; water landings free | `move_and_slide` zeroes the speed on the impact tick; same code for local and remote players |
| World settings | `Session.settings` (WorldSettings) is the only copy, `Session.dig_power` removed; saved in `world.json` (format 2); sent to clients with `world_settings` (after `welcome` and on every change) | One place for every ratio (rule 5); clients need dig rate and the creative tag |
| Saved vitals | Per player in `players.json` (format 2, migration gives full vitals); saved dead = fresh start at the spawn point | Quitting must not refill a starving dragon |
| Creative mode | A setting, not special code: `effective()` zeroes hunger, thirst, stamina cost and damage taken; turning it on fills vitals; `kill` refused because damage is zero | Rule 5 |

Findings to carry forward:

- **`VoxelLodTerrain` has full detail round one viewer only.** Never add a second viewer to a terrain that a player looks through. Server-side simulation away from the host's camera (Phase 6 fauna, Phase 9 NPC dragons) must use `World.terrain_sdf` / `TerrainShape.height_at`, or a separate multi-viewer `VoxelTerrain` for the server. (Broken once on 2026-12-29 by a collision-only viewer on the body for the free camera; reverted. The free camera's far-off body is held still by `PlayerBody.is_terrain_ready` instead.)
- `World.terrain_sdf` matches the voxels within ~0.03 (multiplayer test); read voxels at `pos.floor()` when comparing.
- A dragon frozen by `is_terrain_ready()` keeps its last motion state; anything reported from it must be safe while frozen (wing beats are now cleared).
- Damage, healing and stamina must go through `Vitals` (`damage`, `spend_stamina`) so the world ratios and creative mode apply.
- Fighting does not exist yet: attacks (Phase 6/7) should call `Vitals.spend_stamina` with a cost from their data.
- Eating a whole meat chunk takes under 2 s; bites, carcasses and real food sizes come in Phase 6.
- All damage (fights in Phases 6–7) must go through `Vitals.damage` so `damage_taken`, creative mode and death handling apply; damage players deal should multiply by `settings.damage_dealt`.
- `Session.respawn_player` is the one place a dragon comes back; Phase 8 (egg) and Phase 10 (continue as offspring) replace its body, not its callers.
- A dead remote dragon is not checked to stay put by the server (nothing to gain yet); add a check if dead bodies ever matter (corpses, looting).
- After a teleport `is_on_floor()` still reports the floor the dragon left until the next `move_and_slide`, so a dragon teleported into the air spends a tick or so in ground mode before it falls. Harmless now; scenarios must wait for the fall to start.
- New settings ratios (e.g. growth in Phase 8) go in `WorldSettings.RATIOS` and the presets; old saves get the default from `from_dict` (missing keys keep their value), no migration needed.

## Phase 6 — Content framework, flora and fauna (2026-11-13)

Design: `docs/design/fauna.md`.

| Topic | Decision | Reason |
|---|---|---|
| Content discovery | `ContentRegistry` autoload: `content/<kind>/*.tres` by folder (biomes, flora, foods, fauna, dragons); file name = id; class and cross-references checked; `content` command; unit test fails on any problem | Rule 3; one place to find and check content; loads lazily so plain classes and tests can use it |
| Fauna density | In the fauna file (`FaunaDef.habitats`, animals per km²), not in `BiomeDef` like flora | Adding an animal is one file |
| Edible plants | `FloraDef.food/servings/regrow_seconds`; plants named by a deterministic key; `PlantHarvest` regrowth, server only, not saved | Plants stay deterministic; nothing to network or save |
| Item replication | `EntitySync` (Session/Entities): items sent by range (400/450 m) and only when their `version` changes; `item_spawn`/`item_remove` RPCs removed; protocol 6 | Phase 5 finding |
| Fauna simulation | Plain classes (`Creature`, `CreatureBrain`, `CreatureMotion`, `FaunaSim`) on the terrain **formula** (`WorldCreatureTerrain`: `height_at` + edit-log holes), no physics, no collisions | The server has no voxels away from the host (Phase 5 finding); cheap |
| Throttling | Brains 4/s (staggered); movement 20/s within 150 m of a player, 5/s further; cells emptied beyond 450 m | Cost only near players |
| Spawning | 128 m cells within 300 m of a player get whole groups (deterministic quota), not within 60 m of a player; kills regrow 1 per 5 min; cap 400; creatures not saved | Simple, bounded, no save data |
| Fauna replication | `FaunaService` (Session/Fauna): Interest 300/350 m; roster reliable, 26-byte states unreliable at 10/s; clients interpolate 120 ms behind | Same pattern as dragons, smaller |
| Bite / grab | Mouse 1 press → server bite at `Dragon.mouth()` (2 m slack for remote); held key grips living animals (grip damage/s) and carries corpses and food (≤ `carry_capacity` kg); load halves flapping at full capacity | Server-authoritative (rule 1); one key for the whole "grab" family |
| Cling | `DragonMode.CLING`, decided by the player's own dragon when Mouse 1 is pressed with nothing to bite and a climbable trunk within 3 m of the chest | Own movement is client-predicted; trees are deterministic |
| Claw | Mouse 2: all animals within 3.5 m of the chest in ±60° in front; 0.6 s cooldown; no PvP yet | PvP belongs to Phase 9 |
| Scenarios and fauna | Spawning off in scenarios unless `wants_fauna()` | Animals and corpses would disturb unrelated tests |
| Corpses | A `FoodItem` with `fauna` set, drawn as the animal on its side, shrinking with the cube root of what is left; rots at `rot_at` (world clock, checked 1/s on the server) lying or carried; no new save format (format 2 already holds the fields) | One kind of edible thing for eating, carrying, syncing and saving |

Findings to carry forward:

- Fauna costs ~35 µs per animal step (mostly `TerrainShape.height_at` noise); ~0.7 ms per tick with 20 animals. With hundreds of animals, cache heights per cell or lower the far rate (performance pass).
- Animals and dropped items follow the formula ground: they do not enter caves and ignore trees and rocks. NPC dragons (Phase 9) can reuse `CreatureTerrain` for ground checks.
- `FaunaService.damage()` is the one way to hurt an animal (corpse, spawner losses); dragon attacks pass `-net_id` as the killer.
- Corpses are `FoodItem`s with `fauna` set; anything that eats, carries or saves food handles corpses too.
- `Dragon.has_bite_target` / `find_trunk` decide clinging on the client; if the server sees a target the client did not, the server grabs it while the client clings (both end on release).
- New input actions are mouse buttons (`bite` = left, `claw` = right); the click that captures the mouse is not a bite.
- Scenario runner: `Scenario.wants_fauna()`; `FaunaService.paused` freezes animals for deterministic tests.

## Phase 7 — Dragon types and abilities (2026-11-13)

Design: `docs/design/abilities.md`.

| Topic | Decision | Reason |
|---|---|---|
| Species | Fire, Water, Ice, Earth as `DragonDef` files; fire keeps every default, the others only list what differs | One code path; a new species is one file |
| Roles | Fire all-rounder/fast flier, Water swimmer (and slow thirst), Ice glider/endurance, Earth fighter/digger (slow flier) | Each type plays differently, not just colour (numbers are first guesses for play-test) |
| Model variation | `DragonDef` "Look" fields (horn length/rise, ridge height, tail tip shape, head fins) read only by `DragonMeshBuilder`; proportions already varied | Distinct silhouettes at low cost (~400 triangles each) |
| Home biomes | `DragonDef.home_biomes`, validated by `ContentRegistry`; only listed in Phase 7 | Phases 8–10 (egg spot, wild dragons, nests) consume it |
| Choosing a species | Still `--dragon=<id>` on the command line until the start menu (Phase 12); the save does not record the species yet | Already networked (`hello`); no menu yet |
| Ability key | `ability` action, default `Q` (hold), not `F` | `F` is eat since Phase 5; both act in front of the mouth, so sharing a key would guess. Owner to confirm |
| Ability bar | The existing `energy` stat; self-regen drops from 2/s to 0.2/s once abilities exist; food is the real refill | Recharge must come from eating the right things (roadmap) without ever locking a player out |
| Ability content | `AbilityDef` (`content/abilities/`, registry kind `abilities`) named by `DragonDef.ability`; `kind` breath or projectile; all effect fields declared now, used in task 3 | A new ability is one file (rule 3) |
| Breath | Held key → `Dragon.breathing` (decided by the owner from its copy of the bar, sent as `DragonState.FLAG_BREATH`, the last free flag bit; the server clears it in reports when its bar is empty); the server spends `energy_per_second × ability_cost` | Same pattern as digging/eating flags; no new message |
| Breath stop | A breath needs ≥ 0.5 in the bar (`AbilityRules.BREATH_MIN`); holding the key with too little stops it until the key is let go | The 0.2/s trickle back would otherwise keep a held breath sputtering |
| Projectiles | Asked for on the press (`request_shoot`), shot by the server from `AbilityRules.mouth` along the clamped look direction plus the dragon's velocity; clients get one reliable `projectile_fired` (launch position and velocity) and replay the same flight on `World.terrain_sdf`; not replicated by `EntitySync` | Deterministic arc: one message per shot instead of a stream of states |
| Ability ratio | New world ratio `ability_cost` (creative zeroes it) | Rule 5 |
| Breath look | One shared `MultiMesh` of flat hexagon billboards for every breath, landing dust and fizzle (CPU-simulated, ~70 puffs/s per breathing dragon, 600 max), not one per dragon | One draw call; nothing on a server |
| Breath hits | Server, 10 passes a second (`AbilityService.HIT_EVERY`): animals, other dragons, corpses and edible plants inside `AbilityRules.in_cone` from the server's copy of the mouth and look; no line-of-sight test (the breath reaches through walls) | Cheap; ±18° cones are wide enough that the client/server lag of a remote dragon (~150 ms) barely matters |
| Status effects | One plain class `StatusEffects` (burn dps + time, slow factor + time, push velocity fading over `effect_seconds`, where the hit came from) used by animals and dragons; repeated hits refresh, never stack | Same rules everywhere; unit-tested |
| Effects on dragons | Burning is the server's (`NetPlayer.effects`, damage through `Vitals.damage`); slow and push go to the machine that moves the dragon (reliable `ability_hit` RPC, ~10/s while in the cone) and act on `DragonMotion.speed_factor` (running, swimming, flapping and climb; gliding unaffected) and a knock velocity added in `Dragon._physics_process` | The design said "push sent back as a correction", but a correction teleports; the owner applying the hit keeps its prediction smooth, and the server's move check tolerates 12 m/s extra |
| Animals hit | Run from where the hit came from for `max(effect_seconds, 2 s)` (`Creature.scared`), predators too; fish dive. Pushes do not carry land animals into deep water | Burnt animals flee (design); simplest rule for every behaviour |
| Effect tint | `CreatureState` grows a byte (27 bytes) with burning/slowed flags; `CreatureView` swaps to a tinted copy of the shared material; corpses send `FoodItem.shown` (cooked / frozen) in their record | One material per tint, no shader |
| Corpses | Cook = portions × 1.5, once (`FoodItem.cooked`); freeze = rot clock paused: `rot_at` pushed back by however much `frozen_until` grows (`AbilityDef.corpse_seconds`, 600). Both saved as optional keys in `entities.json` (absent = raw/unfrozen), so no save migration | Old saves load unchanged |
| Plants | Fire strips edible plants bare (`PlantHarvest.strip`); water makes eaten ones full at once (`regrow`); found with `FloraFinder.within` | Plants are deterministic; only their harvest state changes |
| Rock spit | Server tests every shot each tick against animals and dragons (not its shooter, `AbilityRules.shot_hits`); on a hit or the ground: damage to all within `splash_radius`; on the ground also a crater (normal `DigOp`, r 1.2, rule 2); clients get `projectile_hit` to stop their replay | Shots no longer pass through bodies; craters are ordinary edits (saved, networked) |
| Dig boost | Holding Q while digging (an ability with `dig_boost` > 1) multiplies dig rate and bite radius (×1.6 earth) and costs `energy_per_second` spread over the bites; the press then does not shoot. `request_dig` carries a `boosted` flag; the server re-checks the bar | Digging is the earth dragon's job; one key, no new action |
| Recharge food | `DragonDef.energy_foods` (food id → energy per portion), not a field on `FoodDef`; one food can recharge one species and only feed the others. Eating speed counts energy as a third "amount" (`FeedRules.portions_per_tick`); a dragon keeps eating its own food while the bar has room even when full | Species own their diet (rule 3); without the "wants" rule a fed dragon could never recharge |
| Animal meats | Lizard, fish, goat and boar get their own meat foods (same food value as `meat`); deer, rabbit and wolf keep plain `meat` | Each species' prey is told apart without changing how much food a corpse gives |
| Dead dragons | A player's dragon leaves a corpse when it respawns (at the body's place and facing, so the body just stays): a `FoodItem` with `dragon_type` (and `yaw`) set, food `dragon_meat` (40 food, 6 water per portion), meat `DragonDef.corpse_meat` (360, 9 portions), 900 kg (nobody can carry it), rots in 900 s. `dragon_type` and `yaw` are optional keys in `entities.json` and extra record fields (absent = not a dragon), no save migration. Drawn as a `DragonModel` posed dead once (`DragonAnimator.pose_dead_now`, processing off), tinted with the corpse looks. Reach counts the body's width (`FoodItem.reach_extra`) | Same path as animal corpses (cook, freeze, rot, wolves); the design's "dragon parts" are the whole body until Phase 9 wild dragons |
| Same-type energy | `DragonDef.same_type_energy` (60 per portion) via `DragonDef.energy_for_item`; eating a whole dead dragon of one's own species gives 540, five bars; other species get food only | A rare, big refill: dead dragons are scarce (only players until Phase 9) |
| Scenario species | A scenario may declare `const DRAGON_TYPE := &"<id>"`; `Main` reads it (via `Scenario.dragon_type_of`) before the session starts, unless `--dragon=` is given | The species is fixed when the session starts, before the scenario node exists |

## Phase 8 — Life cycle (2026-11-13)

Design note: `docs/design/life_cycle.md`.

| Topic | Decision | Reason |
|---|---|---|
| Age | `Dragon.age_days`: in-game days since the egg was laid, advanced by the server for each player in the game (`delta × time_scale × growth_speed / day_length`), saved per player | A player who is away does not grow up; the existing `growth_speed` ratio finally has a use (rule 5) |
| Stages | `GrowthStageDef` files in `content/growth/` (registry kind `growth`): `from_day` plus ratios (size, head, health, capacity, hunger, stamina, speed, strength, dig, ability, sink, can_fly, mother_feeds). Hatchling 0.1, juvenile 2, adolescent 5, adult 9 days (first guesses) | Data, not code (rule 3); every effect a ratio (rule 5) |
| Applying a stage | `GrowthRules.grown_def` makes a copy of the species def with the ratios applied (same id) and `grown_ability` one of the ability (null = cannot use it); `Dragon.def` is the grown copy, `Dragon.species` the original. Model and collision are rebuilt only when the stage changes | Everything that already reads `dragon.def` (movement, vitals, combat, digging, feeding, move check, mesh) follows with no changes; discrete stages keep rebuilds rare |
| Vitals on growing | `Vitals.resize` keeps each bar's share | Growing never empties or fills a bar |
| Stage on the network | Server-decided; `welcome` and `spawn_dragon` carry the stage id, a reliable `dragon_stage` RPC tells every peer on a change; protocol 7 | Rare event; no per-snapshot cost |
| Old saves | Players format 3 adds `age_days`; the migration gives old players 20 days (adults) | Rule 7; existing worlds keep their adult dragons |
| Camera | Height and distance × the dragon's size (at least 0.2) | A hatchling is 3 m long; the adult framing showed a dot |
| Egg | The egg is a growth stage (`egg.tres`, `is_egg`, day 0 → hatchling at 0.1 = 2 min): the same `Dragon` node and network path, drawn as an `EggModel` instead of the `DragonModel` (collision a capsule round the egg). `Dragon` ignores the egg's keys like a dead dragon's (look kept), and move/flap/dive keys set `wobbling`; the server also refuses an egg's bites, claws, digs and eating. Hunger 0 = no drain. Animals ignore eggs until Phase 9 | No second kind of player entity; every rule already reading `dragon.def` and the stage keeps working |
| Wobble on the wire | `DragonState` grows a second flags byte (31 bytes), bit 1 = wobble; protocol 8 | The first flags byte is full |
| Owner's age | `welcome` carries the age, a reliable `player_age` RPC goes to the owner whenever the server sets it, and the owner's copy runs on between (same formula) | The HUD's hatching countdown and `age` on a client need it; the server stays the authority (stages come from it) |
| Shells | `EggShells` (two shell halves) left by every machine where it sees an egg hatch (`Dragon.set_stage` from an egg stage), gone after 90 s; not networked or saved | Pure visual; a hatch is already announced by `dragon_stage` |
| Dead eggs | A dead egg leaves no body (no dragon corpse) | A hatchling-sized dragon corpse from an egg would look wrong; eggshell remains can come with predators (Phase 9) |
| Nest sites | `NestSites` (plain, `World.nests`): per species, the first spot on a square spiral from the world centre (48 m apart, out to 3 km) in a home biome, ≥ 2 m above sea, not in a cave-mouth zone, ≤ 2.5 m bump over an 8 m square, with water ≥ 0.5 m deep within 120 m (6 rings × 16 points); the first spot without water if none has it; none if no home biome in range (then the spawn point). Computed by every machine (2–3 ms a species on seed 1, ~40 ms for a full miss), cached, never sent or saved | Rule 2; cheap enough to run at world creation on every client |
| Nest look | `NestModel`: a straw bed and a ring of sticks and stones (radius ~3.4 m), each piece on the formula ground; one per species on every client (`World/Nests/Nest_<id>`). Digs do not change it | Visual only; matches the flat-shaded flora style |
| Start stage | `--start=<stage>` (`NetConfig.start_stage`, default `egg`; server side). New players (and saved players of another species or who left dead) and every new life after a death start at that stage; `is_egg` or `not can_fly` stages start in the species' nest (siblings' eggs round it, 1.8 m out), others at the world spawn point. Scenarios default to `adult` (`const START_STAGE` overrides, `Scenario.start_stage_of`) | Existing scenarios and the multiplayer test keep their adult at the spawn point; the stage test is data, not a list of ids |
| Death | `respawn_player` = next life: the body is left (not for an egg), the age goes to the start stage's `from_day` (`set_player_age`, so peers see the stage change), full vitals, carried things dropped, moved to the nest or spawn point | Phase 10 replaces this with "continue as offspring, else a new egg" |

| Mother's body | An ordinary `Dragon` node with `owner_peer` 0, not simulated and without a state buffer (`Session.add_npc_dragon`); the server writes its place every tick and the normal snapshots, `spawn_dragon` and `despawn_dragon` show it to clients | No second code path or network message for NPC dragons; Phase 9's wild dragons reuse it |
| NPC movement | `NpcPilot` (`src/ai/`, plain): kinematic walking, swimming and flying over `CreatureTerrain` (terrain formula + edit log), using the species' speeds and turn rates but not `DragonMotion` or physics | A dedicated server has no voxel collision (Phase 5 finding), so `move_and_slide` cannot be used for server-run dragons |
| Mother's rules | `MotherBrain` (plain state machine) reads `MotherSenses` and gives the pilot its order; `MotherService` (`Session.mothers`, server) fills the senses and applies claw strikes and food | Rule 4: unit-tested without a scene tree |
| Who gets a mother | One per species' nest while any player's dragon of that species is in a `mother_feeds` stage, wherever it is; dead players count | Simple and never leaves a hatchling alone for the 5 s between lives |
| Feeding schedule | Every 3 in-game hours, counted only while a young one eats; the first trip is due when the first egg hatches; no trip while her last food still lies at the nest; a trip is 250 m out, 8 s away, back | Prompt first meal; no pile of meat at high time scales or while the player is away from the nest |
| Mother's food | `DragonDef.mother_food` (the species' prey meat; default `meat`) and `GrowthStageDef.mother_portions` per young one per trip (hatchling 0.5, juvenile 1); one item, rots after 600 world seconds | Data (rule 3); the species' own meat also fills the ability bar once the young one has an ability |
| Guarding | Animals within 25 m of the nest are run at and clawed (predators first); she gives up when it leaves the 25 m; animals fear her as any grown dragon | Wolves hunt hatchlings; the nest should be the safe place |
| Mother not saved, not hurt | Mothers are worked out from who is in the game (they fly in again after a load); nothing can damage one yet | No save format change; dragon-against-NPC combat belongs to Phase 9 |
| Scenarios and mothers | Off in scenarios unless `wants_mother()` returns true | Older scenarios count items and dragons |
| Eating speed and full bars | `FeedRules.portions_per_tick_for`: the pace is set by the largest amount the food gives *that the dragon has room for* (food, water, ability energy). The Phase 7 rule (always count the energy) stays for a bar with room | A hatchling cannot use its ability bar, so it is always full; its mother's meat (its species' energy food) took 8 s to eat for nothing. No special case for stages (rule 5) |
| Life balance | First guesses kept (stage days, hunger ratios, 3-hour feed interval, shares 0.5 and 1, food keeps 600 s): the mother's share covers a busy young one three to four times over between trips; water is the young one's own job. `test_life_balance` checks these relations for every species and fed stage | Nobody has played it yet; a content test keeps new species and retuned stages inside the same relations until play-testing says otherwise |
| Mothers in the multiplayer test | `mp.gd` switches mothers on; none comes until the server makes a bot young (the bots start as adults) | The test needs to see an NPC dragon and a stage change on a real client |

## Phase 9 — NPC dragons (2026-11-14)

| Decision | Choice | Why |
|---|---|---|
| Task order | Damage between dragons first (task 1), then wild dragons, hunting, aggression, nest dangers, parts, tuning | Every later task needs dragons that can be hurt and die; it can be tested on a still NPC and on the mother before any new AI exists |
| A dragon as a target | A ball at the middle of the torso (`CombatRules.dragon_centre`, radius half the torso length, from the grown def) for bites, claws, breath, shots and splashes. Abilities used the chest front before | One body for every kind of hit; a hatchling is a small, low target without special cases |
| Biting a dragon | The teeth are at the lowered mouth raised toward the target, up to half the neck's length over the back (`CombatRules.bite_point`); animals are still bitten from the lowered mouth | The first scenario run failed on a slope: a dragon standing 3 m higher was out of reach of a mouth at ground level |
| No holding dragons | A bitten dragon is hurt, never held or carried | Carrying another player needs movement rules of its own; not needed for the phase's play-test |
| Who can hurt whom | `CombatRules.can_hurt` and `dealt_ratio`, applied in one place (`CombatService.hurt_dragon` / `apply_damage`): players deal `damage_dealt`, × `pvp` against players; players take `damage_taken`; NPC dragons deal and take plain damage; a player cannot hurt an NPC that counts its species as family (its mother) | Rule 5; creative mode and difficulty are about players, so an NPC dragon must still be killable in creative mode |
| PvP switch | World ratio `pvp` (default 1), saved and sent with the other settings; at 0 players' bites, claws and abilities do nothing to other players (no burn, slow or push) | A ratio, not a flag (rule 5); old saves read 1, so no migration |
| NPC record | `NpcDragon` (`Session.npcs`, made by `add_npc_dragon`): the `Dragon`, its pilot, `StatusEffects`, last attacker, family species, `on_death` callback. Health is the dragon's `Vitals` health bar; it regenerates at the species' rate after 10 s without being hurt; food, water and stamina do not run | Brains of later tasks read one record; no second health system |
| NPC death | The Session leaves a dead dragon (the Phase 7 corpse, sized by stage; nothing for an egg) at the ground below, calls `on_death`, and removes the node in the same tick | No dead-NPC state to carry around; the corpse item already looks like the dragon lying dead |
| Slow and push on NPCs | `NpcPilot.speed_factor` and `knock`, set from the record's effects every tick | Frost and water must work on wild dragons as on players |
| Mother killed | Her body is left and no new mother comes to that nest for one in-game day (`MotherService.ORPHAN_DAYS`; forgotten by `mother on` and on a restart) | A mother that is replaced half a second later makes killing her meaningless; a day leaves a hatchling in real trouble without ending its life |
| Territories | Cells of 768 m; a hash of seed and cell decides occupied (2 in 5), stage (adult 50 %, adolescent 30 %, juvenile 20 %) and the lair (first good spot of 8 tried within 190 m of the middle); species = one at home in the lair's biome; empty within 300 m of a nest. Worked out on the server only, cached per cell, never saved or sent (`Territories`) | Rule 2; the same dragons live in the same places in every run of a seed, and clients need nothing but the dragons themselves |
| Cell hash | `hash([seed, x, z, salt])` seeds the cell's rolls, not the xor of multiples used for flora and fauna cells | With the xor seed the stage shares came out odd (adolescents 19 %, juveniles 30 % of 110 territories; 32 % and 26 % of 105 with the hash); a proper hash costs nothing |
| Wild dragons in the game | Brought in standing at the lair when a player is within 600 m of it, removed when none is within 900 m (measured from the lair, not the dragon), at most 6 from territories at once; brought back fresh (full health) | The fauna pattern; a dragon is big enough to be seen appearing at 600 m in open land, accepted until play-tested |
| Killed wild dragons | The cell stays empty for 2 in-game days, remembered for the run only | A territory won in a fight should stay won for a while; saving it needs a save format change that can wait for Phase 10's nests |
| Wild brain, first states | Rest at the lair, a round of the territory (circle 200 m out, 40 m up) after every 4 to 8 in-game hours of rest, land; later tasks add states to the same brain | The player should see wild dragons in the air from far off; the round also brings the dragon past whatever is in its territory once it reacts to things |
| Wild dragons and scenarios | Off in scenarios unless `wants_wild()` returns true; on in every normal game and on a dedicated server | As fauna and mothers: older scenarios count dragons |
| Still NPC dragons | `npc <species> [stage] [distance]` makes an NPC dragon that only stands (kind `still`, moved by the Session through a pilot so pushes work) | A target for play-testing damage numbers per stage, kept after wild dragons exist |
| Wild hunger and thirst | Two clocks in `WildBrain` (0..1 in 36 and 24 in-game hours, the pace of a player's bars standing still), not the dragon's `Vitals`; it seeks food and water from 0.5 on and never starves; eating and drinking take them down by the players' amounts (food eaten ÷ food bar, `drink_rate` ÷ water bar) | The design note asks for a plain clock; NPC vitals would need drain, starvation and regeneration rules for dragons nobody watches most of the time. Using the players' amounts keeps a deer worth the same to both |
| NPC strikes | `CombatService.npc_claw` and `npc_bite`: the players' geometry and damage (`_claw_strike` is shared with the players' claw), cooldowns on the `NpcDragon` record, no stamina, no holding or carrying. A strike hits everything in reach, dragons too. The mother's direct damage to one animal is gone | One attack code for every NPC dragon; later tasks aim the same strikes at dragons |
| Family both ways | `can_hurt` is false between an NPC dragon and a player's dragon of the species it counts as family, whoever strikes | The mother's claw now hits all in its arc and her hatchlings stand at her feet |
| When an NPC strikes | The service works out `prey_in_claw` and `prey_in_bite` with the real rules every tick; the brain strikes when one is true and ready (claw first), on the ground or in the air | Reach guessed from a distance in the brain missed on slopes and when not facing; the service has the real positions anyway |
| Hunting on foot | Fly near, land toward the animal, run it down: a dragon runs as fast as a deer (11 m/s), so it catches it when the deer tires (12 s) or in the landing swoop; a hunt ends after 90 s | As the design note; a low swoop needs a new pilot mode and can wait for task 4's attacks from the air |
| What it eats | Animals it kills (no fish, none in water deeper than 0.8 m) and any corpse lying in its territory, dead dragons and players' kills included; not lumps of food (a mother's delivery is safe) | "Corpses it finds"; a wild dragon stealing your deer is play |
| Reaching food on a slope | It eats from the side it came from; without reach after 3 s it tries a quarter turn round, and gives up after 30 s | The first scenario run failed with the body 2.7 m up a hillside from the dragon: the lowered mouth is 0.5 m over its feet |
| Size for aggression | `body_length` of the grown defs, other ÷ self (`AggressionRules.size_ratio`); much smaller ≤ 0.7, much bigger ≥ 1.3 | The stages are 0.3, 0.5, 0.75 and 1: an adult attacks juveniles, warns adolescents and adults; an adolescent already flees an adult. Species that differ in length would count too, without code |
| Who decides the stance | The rule is one plain function (`AggressionRules.stance`); the service uses it to pick which dragon matters most (flee before attack before warn, then nearest), the brain uses it again on that one and adds time (the warning, the chase, the flight) | The brain stays testable without a session; the service has the positions of all dragons |
| Sight | A wild dragon notices dragons within 120 m of itself and keeps the one it is busy with to 200 m | Without it a resting adult would attack whatever enters its 384 m territory from the far side; with it a faster dragon can get away, which the phase's play-test needs |
| Chase | It keeps after the one it attacks outside its territory until either is 1.5 radii from the lair; then it goes home and that dragon is no matter while it stays out there (even one that struck it) | The design note's limit; no chase across the map, no fight it cannot leave |
| Nest peace | A dragon within 60 m of its own species' nest is not picked unless it struck first | A territory's radius (384 m) is larger than the 300 m kept free round nests, and a patrol passes at 200 m: without this a new hatchling could be killed in the nest before the mother can fight (task 5). To be looked at again in task 5 |
| NPC strike rhythm | Fighting a dragon, claw and bite in turn with 0.9 s between strikes (`WildBrain.STRIKE_PAUSE`); shots 2.5 s apart (`WildDragonService.SHOT_PAUSE`). Hunting animals is unchanged | With the players' cooldowns (bite 0.4 s, claw 0.6 s, rock 0.8 s) and no stamina an NPC dealt ~90 damage a second in reach; the first screenshot run killed the standing player while the picture was taken. First guesses for task 7's tuning |
| NPC abilities | The breath is the `breathing` flag on its `Dragon` (the server spends the bar and runs the players' hit pass); a shot is `AbilityService.npc_shoot`; the head (look direction) is turned to the target, a rock is aimed along the low arc (`AbilityRules.lob_pitch`). The bar refills at `energy_regen` only | One ability code for players and NPCs; clients need nothing new (flag and look direction are in the dragon state). A full bar is ~8 s of breath or 6 rocks per fight, then minutes to refill |
| NPC kills | Counted in `CombatService.hurt_dragon` when the target dies of a hit by an NPC dragon | A juvenile killed by rocks alone was not counted by the claw and bite code |
| `wild calm` | `WildDragonService.aggressive` switches noticing other dragons off (console `wild calm` / `wild fierce`); the scenarios `wild_dragon` and `wild_hunt` use it | Their player stands beside the lair to watch something else |
| Drinking place | Worked out when the dragon is brought in, one of 16 directions a tick (`Territories.water_along`, up to 600 m), kept on the `WildDragon`; 2 m into the shallows so the mouth is over water whichever way it stands | A ring search for water costs tens of milliseconds in one tick; a ray a tick costs under one |
| Eggs as prey | The fauna simulation gets eggs in its dragon list with an `egg` mark: predators take one as a small dragon (a wolf goes for any dragon shorter than 1.2 m; an egg and a hatchling are 0.72 m), every other animal skips it | "The smallest dragon" needs no new rule for predators, and a deer should not run from an egg |
| Egg health | Stage ratio 0.3 (was 0.1): 30 to 39 health, four wolf bites, 4.6 s seen | With 10 health the first bite killed it, before a mother standing 5 m off could move; now a guarded egg lives and an unguarded one still dies |
| Predators close in | Chasing, a predator runs no faster than 2 × its distance to the target (not below its walking speed) | A wolf at 13 m/s decides 4 times a second: it ran past a still egg again and again and bit it only by chance |
| Killed egg | Every machine leaves the broken shell itself when it sees an egg dragon dead (`Dragon._process`), and hides the egg until it lives again | No new message (protocol stays 8), the same way hatched shells are left; the dead flag is already in the dragon state |
| Whom the mother fights | `AggressionRules.guards_against`: any living dragon she may hurt (so not players of her species), not an egg, not another mother, within 40 m of the nest (3D) while she has young, kept to 80 m once she fights it; one that hurt her in the last 30 s within 200 m of herself, young or not | The design note's rule. 40 m is `AggressionRules.NEAR`, wider than the 25 m for animals because breath and rocks reach 15 to 30 m. 3D distance lets a dragon fly over |
| The mother does not flee or warn | She attacks at once whatever the size and fights to the death | She has young to lose; a warning would let a raider reach the eggs. Her death orphans the nest (task 1), which is the price of raiding a nest |
| Nest peace, after task 5 | Kept, but narrower: wild dragons leave alone only the young a mother feeds (egg, hatchling, juvenile) and the mother herself within 60 m of their own species' nest, unless they struck first. A grown dragon gets no shelter there | Removing it would let a wild adult whose territory holds a nest (lairs are 300 m and more away, territories reach 384 m) kill hatchlings with the first rock, mother or not, and fight her to the death again and again. The loophole it had (an adult safe at its nest) is closed |
| Shared NPC fight code | `NpcFight.look` / `act` (what an NPC knows of its foe, its ability use), `FoeView`, `StrikeTurn` (claw and teeth in turn, 0.9 s apart); the constants moved from `WildDragonService` and `WildBrain` | The mother needs exactly what the wild dragons had |
| Dragon part items | The food item system carries them: a loose part is a `FoodItem` with `part` and `part_of` set and no food definition; a dead dragon's item has `parts` (id → how many left). `FoodItem` keeps its name | Carrying, dropping, range sync and saving already exist for items; a second item system would double them. A rename to `Item` touches forty files for no gain yet; Phase 10 (nest materials) can do it if more things that are not food appear |
| Which part a bite tears off | The kind whose place on the lying body is nearest the teeth over the ground (head: horns, feet: claws, middle: scales), else the next nearest | The player chooses by where it stands, without a menu or a new key. Distance over the ground because mouth and body are seldom at one height (the first scenario run got a claw at the flank on a slope) |
| Parts before the body | A body that holds parts is never picked up; a loose part in reach is picked up before anything is torn off | One key for both: without the first a small body could not be stripped, without the second a dropped part beside a body could not be picked up again |
| Parts last | Loose parts do not rot; parts still on a body go with it when it rots or is eaten up | They are to be nest materials and gifts (Phase 10), so they must keep; a body is there for 15 minutes, long enough to strip |
| Old saved bodies | Entities format 3; bodies from format 2 get `parts: {}` (nothing left to take) | A plain migration cannot ask the content how many parts a species has, and such bodies rot within 15 minutes anyway |
| Claws on every dragon | The model has a claw spike on each foot; a dead one loses them as they are torn off | The body must show what was taken, and there were no claws to take away |
| Protocol 9 | The item record gained `parts`, `part`, `part_of` | A version-8 client would not see loose parts |
| Chase pace | A wild dragon chases a dragon through the air at 0.9 of its flight speed (`WildBrain.CHASE_PACE`, `NpcPilot.pace`); everything else it flies at full speed | The phase's play-test is "get chased as a juvenile" and the first runs ended with the juvenile dead every time: adults fly 14 to 16 m/s, a juvenile glides 13.5. 0.8 left the adult 82 m behind (no chase to speak of), 0.9 brings a fire adult to 50 m by the territory's edge |
| No shots at the air or point-blank | An NPC does not shoot its projectile at a dragon in the air or at one its claw or teeth reach | A rock is a juvenile's whole health and killed it 30 m up from 23 m away; point-blank it made an earth adult kill an adult player in 2 s. A lobbed shot at a flying target was luck anyway |
| NPC strike pause 1.2 s | `StrikeTurn.PAUSE` 0.9 → 1.2 (wild dragons and the mother) | An adult that strikes first must win against a wild adult with health to spare (the play-test: "win a fight as an adult"); held by `test_npc_balance` |
| An adolescent stands up to an adult | `AggressionRules.BIGGER` 1.3 → 1.4: to an adolescent an adult (ratio 1.33) is about its size, so it warns and attacks instead of fleeing; a juvenile flees from adolescents (1.5) and adults (2) | The design note's `fight` scenario is an adult against a wild adolescent, and an adult needs an opponent it can beat that does not run. Three in ten territories hold an adolescent |
| A fight won | In the `fight` scenario a wild dragon killed or driven off (fleeing, 60 m away) counts as beaten | It flees below 30 % health by design; an earth adult (130 health) gets away, the others die of the last strikes |

## Phase 10 — Nests, courtship, offspring

Design note: `docs/design/nesting.md`.

| Decision | Choice | Why |
|---|---|---|
| Two kinds of nest | The species' nest (Phase 8, from the seed, where new players start) stays; nests players build are separate server records (`BuiltNest`, `NestService`, `Session.nesting`) | New players need a start without anyone having built; a built nest is state (saved, sent), a species' nest is not |
| What a species wants | `NestDef` files in `content/nests/`, id = the species' id; ranges for biome, temperature, enclosure, depth, water (materials in task 2). A species without a file cannot build | Rule 3; a new species gets its nesting wishes with one file |
| Scoring | Each requirement scores 1 inside its range, falling in a straight line to 0 over a margin outside (temperature 0.3, enclosure 0.3, depth 3 m, water half the distance again; biome 1 or 0). Quality = the lowest score; a nest needs 0.5 (`NestRules`) | The weakest point deciding is easy to explain on a HUD ("too open") and cannot be bought off by a good value elsewhere; the margin makes "nearly right" a worse nest instead of a refusal |
| Enclosure | Share of 26 rays (level, 35° and 65° up, two near the zenith) from 1.5 m above the floor that end in ground within 14 m, on `World.terrain_sdf` (formula plus dug holes) | Same answer on the server and every client without loaded voxels (a dedicated server has none); 0.8 ms a survey. A 3 m pit scores 0.31, a 10 m one 0.92 |
| First wishes | Fire: hot open land (volcanic, desert; temperature ≥ 0.15). Water: a shore (coast, swamp; water within 30 m, at most 2 m down). Ice: snow, ≤ −0.2, at least 45 % enclosed. Earth: forest or plains, 60 % enclosed and 3 m down | Each species needs a different kind of place, and earth (the digger) must dig its home. `test_nest_rules` holds that none can build in another's kind of place |
| The nest key | One action `nest` (N): a tap shows the report of the spot (worked out on the player's machine), holding 1.5 s asks the server, which surveys again and builds or refuses | One key, no menu; the report tells the player what to change before anything is built. The hold keeps a slip of the finger from giving up a nest |
| One nest a player | Building a new nest gives up the old one. Nests keep 25 m apart (other players' built nests and the species' nests) | A home, not a chain of camps; the later tasks hang mate, eggs and bloodline on "the player's nest" |
| Who builds | Stages with `GrowthStageDef.can_nest` (adult), alive, on the ground, mouth empty | Data, not a list of stage ids |
| Nest sync | The whole list to every client on joining and after each change (`NestService.nest_list`, reliable), no interest ranges | A handful of small records that change rarely; every client can then also show whose nests exist anywhere |
| Nest save | New file `nests.json`, kind `nests`, format 1 (`{"next_id", "nests": [...]}`); a save without the file has no built nests | Keeps `entities.json` for things lying in the world; old saves load unchanged without a migration step (a missing file is not a format) |
| Protocol 10 | `NestService` RPCs (`request_nest`, `nest_answer`, `nest_list`) | A version-9 client has no node at that path |
| **Terrain: full load mode instead of a memory stream** | `VoxelLodTerrain.full_load_mode_enabled = true`, no stream (was `VoxelStreamMemory`, Phase 4) | Found with the first nest test: with the memory stream, after digging somewhere, going about 340 m away and coming back, full detail round the dug block was never built again (LOD 1 stayed; `is_area_meshed(…, 0)` false for 40 s and more), so the dragon stood frozen "waiting for terrain" at its own burrow, with the real renderer too; a second trip cured it. In full load mode edited blocks simply stay in memory: holes survive trips of 340 m, 700 m and 3 km and the ground loads every time (scenario `dig_return`). Memory still grows only with edited blocks |
| No sexes | Any two grown dragons of one species can pair (tasks 3 to 7) | Nothing else in the game would use a sex; it would only halve the wild dragons one can court |
| Time menu (owner request) | Singleplayer only: play, pause, x2, x4, x8 at the top right. Fast forward multiplies in-game time (`WorldClock.speed`, `rate()` = time scale × speed: day, growth, rotting, NPC hours), not physics or vitals drain; pause is `SceneTree.paused`; the speed is not saved | Speeding up the whole simulation (`Engine.time_scale`) would run 8× the physics ticks and make the dragon uncontrollable; in a shared game one player must not change time for the others (the saved `time_scale` stays the shared setting) |
| No reference cycles in callbacks | A callback stored on an object (e.g. `NpcDragon.on_death`) is bound to a key (species id, net id) and looks the owner up when it fires, never to the owner itself | RefCounted objects are freed by counting; an owner holding the NPC while the NPC's callback holds the owner is never freed (found as "ObjectDB instances were leaked at exit": every mother and wild dragon stayed in memory, also when removed during play) |
| Nest materials as a "thing" kind on `FoodItem` | `FoodItem` keeps its name and gets `thing` (a `ThingDef` id) beside food and parts; nest materials name parts and things by id (ids must not clash) | A rename would touch every system that handles items for no behaviour change; the three kinds share carrying, dropping, saving and syncing |
| Gathering with the claw | A claw strike at a plant with `FloraDef.gives`, hitting no animal or dragon, knocks off one thing (dry grass, a stick) | A bite at a tree with nothing to bite already means "cling"; the claw has no other use against plants |
| Comfort | Share of the wanted pieces a nest holds; the nest's quality for later tasks is place × (0.5 + 0.5 × comfort). Taken in when dropped inside the ring; any dragon may give; only up to the wanted count | A bare nest is still a nest (half its worth); bringing things is the only way to the full worth. Taking things in on the drop (not by scanning) costs nothing per tick |
| Protocol 11 | The item record carries `thing` | A version-10 client cannot draw things |
| Courtship interest | `CourtshipRules`: displays fade per meeting (0.15 × 0.8ⁿ), gifts by worth, both × the nest factor (0.5 without a nest, 0.5 + worth with one); capped at 0.5 without a nest; falls 0.05 an in-game hour; struck = 0. Only a wild dragon that warns the suitor (or watches it already) takes notice | A furnished nest is what wins a mate; displays alone can win it only with a good nest, gifts make up for a poor one. Hooking into the warning means courtship needs no new way of noticing players |
| The display on the network | A flag in the second flags byte of `DragonState`; the server charges stamina when it sees the flag go on, as it does for the host's own dragon | No new RPC; displays are seen by everyone the same way as bites and claws |
| Protocol 12 | `DragonState` carries the display flag | A version-11 client would not show displays |
| Guardians of a nest | `GuardianService` (senses, brain, pilot, food, foes) is shared by `MotherService` (the species' nest) and `MateService` (a built nest); both run `MotherBrain` (a mate with `resident`: it never leaves) and the `Guardian` record (was `Mother`). The brain keeps its name | One code path for what a mother and a mate do at a nest; renaming the brain and its senses would touch many tests for no behaviour change |
| The mate's life | A follower settles within 20 m of its player's nest: the wild dragon is removed (not killed) and a guardian takes its place; its record lives in `BuiltNest.mate` (species, health, seed, wild cell, day). It is in the game while a player is within 600 m of the nest (out at 900 m, as wild dragons); its wild territory stays empty while the record exists. It and its player cannot hurt each other (`NpcDragon.mate_of`). It moves with its player's new nest; killed, the record is cleared and the player may court again. One mate per player: wild dragons take no notice of displays meanwhile | The nest is the mate's home and its save; keeping it in the nest's record gives saving and networking for free. No NPC runs where no player is |
| Nests format 2, protocol 13 | `nests.json` nests carry `mate` (migration: `{}`); the nest record sent to clients carries it as a ninth field | Saves from task 3 load with no mates; a version-12 client would read no mate |
| Eggs and young of a built nest | Each is a record in `BuiltNest.young` (age, health, hunger, warmth, seed) and, while a player is within 600 m of the nest, an NPC dragon (`NpcDragon.KIND_YOUNG`) of its age's stage, run by `BroodService` and a `YoungBrain`. Out of the game nothing happens to them (as the mate). They and their player (and the mate) cannot hurt each other (`NpcDragon.mate_of`). Laying: hold the nest key at your own nest with a mate; clutches of up to 2 within a day, the next 3 days after a clutch began; an egg costs 25 % of the layer's food bar. Warmth: a parent (the player or the mate) within 4 m warms an egg to full in half an in-game hour; alone it cools over `DragonDef.egg_keep_hours` × the nest's worth (0.25..1.5); at 0 it dies; a fire breath warms a fire egg instead of hurting it. The mate sits on the eggs (`MotherBrain.brood`) while there are eggs and its player is not within 4 m. Young eat only `DragonDef.young_foods` lying within 8 m of the nest or 6 m of themselves; hunger 12 in-game hours / the stage's `hunger`; at hunger 1 they die in 6 hours. Juveniles (`GrowthStageDef.follows_parent`) follow their player within 60 m; adolescents (`leaves_nest`) leave for good and count as raised. A nest with eggs or young cannot be given up | One record per young keeps saving and networking in the nest file (no new file), and an NPC only where a player can see it. The numbers keep an egg (hatching 2.4 in-game hours after laying, about 2 real minutes) at risk only when left alone for most of an hour: the mate makes it safe, its absence (killed, out fetching) is what puts eggs at risk |
| Nests format 3, protocol 14 | `nests.json` nests carry `young`, `next_young`, `clutch_day`, `clutch_laid`, `raised` (migration: none, 1, -1000, 0, 0); the nest record sent to clients carries `young`, `clutch_day`, `clutch_laid`, `raised` as fields 10–13 | Saves from task 4 load with empty nests; the client's nest report shows the eggs and young and when the next clutch is due |
| Bloodline | On a death (at the end of the countdown, or on joining with a dead saved dragon) the player lives on as the oldest egg or young of its own built nest of its species: the record and its NPC go, the player takes its age, place, health and hunger, generation + 1. With none, a new life at the start stage, the built nest is given up (the mate leaves with it) and the generation is 1 again. A young player in its own nest is fed by the mate, not the species' mother, and is not a parent to its siblings | The generation counts an unbroken line, so ending it means something; giving the nest up keeps a fresh egg from owning a far nest and a mate it cannot use. The heir's record is the whole state that is needed, so it works the same whether the young was in the game or not |
| Players format 4 | `players.json` players carry `generation` (migration: 1). No protocol change | Older players were the first of their lines; clients learn of the line from the HUD lines |
| Pairs of players | Two adults of one species pair by displaying to each other (within 8 s) within 10 m, one of them within 25 m of its own nest: `BuiltNest.partner` names the second player and the nest is both of theirs (lay, warm, feed, live on as its young; the other's own empty nest is given up). A pair has no NPC mate. A player of a pair that dies with no young leaves it and the other keeps the nest; the pair is not broken by one of them living on as their young | The nest is the unit of a family; one more name on it gives both players everything a single owner had through the same code paths (`nest_of`). Players decide for themselves about pairing with their own young; the game does not split them |
| The mate and a young player that grows up | When a player lives on as its young in a nest with a mate, the mate is its parent (`mate["parent_of"]`); when the player is grown the parent leaves (not a death) and the player courts a mate of its own | Answers the open question of task 6: a player should not lay with its parent, and each generation wins its own mate |
| Egg warmth balance | A nest's worth counts 0.5..1.5 (was 0.25..1.5) in how long an egg keeps warm alone; a parent warms an egg to full in 0.25 in-game hours (was 0.5) | `test_family_balance`: before, a fire egg in a poor nest went cold in 12 real seconds and a parent warmed it more slowly than it cooled |
| Nests format 4, protocol 15 | `nests.json` nests carry `partner` (migration ""); the nest record carries it as field 14 | Saves from task 6 load with one owner per nest; a version-14 client would not know a nest is shared |

## Phase 11 — Levelling (2026-11-15)

| Topic | Decision | Why |
|---|---|---|
| XP numbers | One `LevellingDef` (`content/levelling/default.tres`, kind `levelling`): 0.25 XP per food point taken into the bar, 0.25 per kg of an animal killed (at least 1), 80 × stage size for a dragon killed, 20 per whole day of age, 25 for a hatch and 150 for a young raised (to each parent in the game). Level L needs 60 × (L − 1)^1.5 XP, at most level 30, 1 point a level | Data, not code (rule 3). A quiet day is ~40 XP, a hunting day 80+: a dragon is adult (day 9) at about level 5. First guesses until task 4's balance test and the play-test |
| XP ratio | World ratio `xp_gain` (default 1, not in the presets, untouched by creative mode); a save without it reads 1 | Rule 5; 0 turns levelling off. Creative is about drain and damage, not progress |
| Whose XP | Players' dragons only, on `Dragon.experience` (`Experience`: `xp`, `upgrades`); the server's copy is the real one, the owner's client gets `player_xp` (reliable) when it changes and every 5 s | NPCs have no use for levels; the dragon is what dies and is replaced, so the record lives with its bars |
| A new life | A new line (egg, also the `egg` command) starts with 0 XP; living on as its young keeps 25 % (`heir_share`) of the parent's XP; upgrades are never inherited | Dying should cost something; an unbroken line still carries a little forward |
| Days | Only natural ageing (`Session._grow`) gives day XP; `grow` and `age` set the age without it | Commands are for reaching a state, not for earning |
| Players format 5, protocol 16 | `players.json` players carry `xp` and `upgrades` (migration: 0 and `{}`); new RPC `player_xp` | Rule 7; both keys at once so task 2 needs no other format |
| Upgrades | `UpgradeDef` content (`content/upgrades/`, kind `upgrades`): per-rank ratio changes on six groups (health: max and regen; stamina: max and both regens; dig: dig rate; strength: bite and claw damage, not carrying or grip; ability: damage, damage per second, effect strength; hunger: food and water drain). Ranks of one group add up (two of +10 % = +20 %), each group at least 0.1. Applied after the stage (`UpgradeRules.apply` on `GrowthRules.grown_def`) in `Dragon.regrow`; speeds and sizes are never changed. First set: six upgrades, 5 ranks, 1 point each, from level 1 | Rule 5 (ratios on the same numbers growth scales); additive ranks keep the "now → next" of task 3 simple; leaving speeds alone keeps the server's move check and the body as they are |
| Buying | Server only (`Session.buy_upgrade`; a client sends `request_upgrade(id)` and is answered with a HUD line); refused when dead, at the last rank, under `min_level`, without the points, or (an ability upgrade) for a species without an ability. Bars keep their share when the numbers change. Points left = points earned − points spent (never below 0; lowering XP with `xp set` keeps the ranks). `upgrade reset` (console, server) gives them all back | Rule 1. No refunds in play: a choice should matter; reset is for testing |
| Ranks to the owner, protocol 17 | New RPCs `request_upgrade` (client → server) and `player_upgrades(ranks)` (server → owner, reliable, at once on a change and with the next vitals send after joining); the owner's client applies them to its own dragon's numbers. Other players' puppets do not know them | The owner moves its dragon itself, so its stamina and drain must match the server's; nothing others see changes |
| Loading a player with upgrades | The ranks are applied before the saved bar values are read | Saved health above the stage's plain maximum would otherwise be cut off |
| Upgrade screen | Key U (action `upgrades`); centred panel of Godot Controls built in code; the game runs on, the mouse is free while it is open. Rows are written only with reasons about that upgrade; being short of points shows on the points line and in the button's tooltip | Multiplayer cannot pause; six identical "costs 1 point, you have 0" lines pushed the panel off a 720p screen |
| Balance (task 4) | `xp_per_kg` 0.25 → 0.5 (a deer 40 XP); the rest kept. `test_levelling_balance` sums a typical life (drain × 1.3 for a mix of rest, walking and flight; mother's food until the adolescent, then deer for all of it): a hunter reaches level 5 by the adult day (ice 4: it drains less), a quiet dragon level 3; a hunting adult earns ~90–100 XP a day, level 10 is 11–14 in-game days after the adult day (~4 h of play), level 30 ~90–100 days. Fight power (health × best hit): a juvenile with every rank of every upgrade stays under 75 % of a plain adult; an adolescent with a typical life's points (on hide and claws) under a plain adult | With 0.25 hunting was a quarter of a day's XP and level 10 took 17–20 days; killing should be the way to grow fast. Points cannot buy a stage: growing up stays the big change |

## Phase 12 — Menus, saves, options (2026-11-15)

| Topic | Decision | Why |
|---|---|---|
| When the menu shows | The start menu shows only when none of the game arguments (`host`, `server`, `connect`, `scenario`, `seed`, `save`, `nosave`, `dragon`, `start`, `name`) is on the command line; a scenario asks for it with `const MENU := true`. Plain `tools/run.sh` now opens the menu | Scenarios, the dedicated server, the multiplayer test and the play-test lines (`--start=adult`) keep working unchanged |
| Menus in code | Godot `Control` trees built in code with a shared `MenuKit` (colours, panel, buttons, form rows); no `.tscn` or theme files | Like the HUD and the upgrade screen: diffable, testable by scenarios through the real controls (rule 8 spirit) |
| World format 3 | `world.json` carries `player` (the local player of the game that saved it) and `start_stage` (migration: "", "egg"). Loading takes the dragon type from that player's record and the start stage from the world unless `--dragon` / `--start` were typed (`NetConfig.given`) | The menu loads a save as its player with its dragon; before, a water dragon's world loaded without `--dragon=water` began a fresh fire egg |
| New world settings | A new game's difficulty preset and mode go in `NetConfig.world_settings` and are written into the new save; a loaded save keeps its own | The world's ratios belong to the world (Phase 5) |
| Seeds from text | An empty seed is random, a number is used as it is, other text becomes a number by its hash (positive, 31 bits) | Players can share a world by a word |
| Save folder names | The typed world name without characters a file name may not hold, at most 40 letters, made unique without regard to case ("World 2") | Folder names are the save's name in the list; some file systems ignore case |
| Deleting a save | Asks first ("cannot be undone"); removes only the files of a plain folder under `user://saves` (a name with a path or a folder with sub-folders is refused) | Nothing outside the saves can be deleted by a bad name |
| Leaving a game | `Main.leave_game(reason)` reloads the main scene with a static "show the menu" flag and message; the session saves on leaving the tree | Godot frees everything of the game; no teardown code can miss a node |
| Joining | The Join page asks only address, name and dragon type (the host's world decides the rest); the port defaults to 24555 and may be typed after a colon. The menu stays on a Connecting page until the welcome; no welcome within 10 s (`Session.connect_timeout`) is "Could not reach" | ENet alone can take up to 30 s to give up on an address with nobody there |
| Server console quit | The thread reading the dedicated server's standard input stops after it reads `quit` | A thread still waiting for the next line kept the process alive after `quit` until standard input closed (in a terminal: until the next Enter) |
| Esc in a game | Opens the pause menu (it used to only free the mouse); the console and the upgrade screen keep Esc while open. In singleplayer the menu pauses through `TimeControl` and restores the state it found; in a shared game it runs on and the dragon stands still | One pause state, shown by the time menu; a shared game cannot stop for one player |
| Leaving or quitting from the pause menu | A server saves first without asking; a client just leaves | Nothing is lost, so there is nothing to confirm |
| Autosave notice | A quiet "Saved" at the bottom right for 2.5 s after every save; the interval is `Session.autosave_every` (1 minute, an option in task 4) | Says the game is safe without interrupting |
| Options file | `user://options.cfg` (`ConfigFile`, sections `meta` (`version` 1), `audio`, `video`, `game`; task 5 adds the keys). A missing or unreadable file, or a bad value, gives that value's default; read and applied once per run in `Main._ready` before the menu (not again on going back to it) | Per machine, not per save. One bad line must not lose the rest; re-applying on every menu would undo a window the player resized |
| Options in tests | Runs with `--scenario` do not read `options.cfg` (they use the defaults); the `options` scenario writes its own file elsewhere (`GameOptions.path`) and puts the defaults back | The owner's options (autosave off, view distance) must not change a test |
| Defaults = the look before options | Volume 100 %, windowed 1280 × 720, vsync on, view distance 100 % (terrain 2048 m), quality medium (shadows, no MSAA, finest terrain detail to 64 m), autosave every minute | Nothing changes for a player who never opens Options, and no scenario's numbers move |
| View distance | Scales the terrain view distance (also of every terrain viewer) and the plants' keep and draw distances (0.5–1.5); it does not change which dragons and animals the server sends (`Interest`) or the camera's far plane | The server decides what a client is told about (rule 1), the same for every player; terrain and plants are the cost of drawing |
| Quality levels | Low: no sun shadows, finest terrain detail to 48 m. Medium: shadows, 64 m. High: shadows, MSAA 2×, 96 m | The three things that cost the most frame time that can change live; a headless run (dedicated server) keeps its world as it was |
| Audio buses | Master, Music and Effects are made in code when missing (Music and Effects send to Master); 0 % mutes the bus, otherwise `linear_to_db` | No bus layout file to keep in step; Phase 13 plays sounds on them |
| Options and the game | *Apply* writes the file and applies at once: audio, window and anti-aliasing (`GameOptions.apply_engine`), then in a game the world's picture (`World.use_options`) and the autosave (`Session.autosave_every`). *Back* (or Esc) drops what was not applied. The player name is only the default in New game and Join | Instant feedback; a running game keeps its players' names |
| Key bindings | One binding per action (a key or a mouse button), an override on top of `InputDefaults` kept in `options.cfg` section `keys` by name. Rebinding to a key another action has swaps them; `flap` and `ascend` are a group that moves together. Esc is reserved. A file that puts two actions on one key falls back to the default keys | No action is ever left without a key or doubled by accident; names keep the file readable and editable |
| Where key codes may appear | `input_defaults.gd` and `key_bindings.gd` only (`test_no_game_code_reads_keys_directly`); the Options screen asks `KeyBindings.from_event` | Game code reads actions; only the binding rules know about keys |

## Phase 13 — Polish and release build (2026-11-15)

Design: `docs/design/polish.md`.

| Topic | Decision | Why |
|---|---|---|
| Sounds made in code | No audio files: each sound is a `SoundDef` recipe (`content/sounds/`: layers of sine, triangle, saw, square or low-passed noise, pitch and filter sweeps, attack and decay, vibrato) turned into samples by `SoundSynth` (22 050 Hz, 16-bit mono, peak-normalised) and kept by `SoundBank`. Several baked takes per sound plus a small pitch jitter per play | Rule 8 (no external art) applies to sound too; recipes are text, diffable and data-driven (rule 3); takes keep repeated sounds from sounding mechanical |
| When sounds are baked | All at the start of a game on a machine with a screen (`SoundBank.warm()`, ~0.4–0.5 s for the 13 sounds of task 1); never on a dedicated server | Baking on first use would stall the first wing beat; a server plays nothing |
| Body sounds from the state | A dragon's wing beats, footfalls, landing, splash, digging, eating, bite, claw, death, display call and an egg's knock are derived on each machine from the state it already has (`DragonState` flags, mode and speeds) by `DragonSoundCues`, timed to the drawn wing-beat and stride phases | Every player hears every dragon (own, other players', NPCs) with no new network traffic; one code path |
| Hurt grunt | Only the player's own dragon grunts when its health drops (by 0.5 or more at once, at most every 0.4 s) | Only the owner's machine holds a dragon's vitals; other dragons' hits get a server cue in task 2 |
| Size and sound | Pitch is divided by √(stage size) (a hatchling at 0.25 is an octave higher), the distance it carries times √size (0.5–2) | Small dragons sound small without separate recipes |
| Repeating cues | Digging, eating and an egg's knock repeat at fixed intervals (0.35, 0.45, 0.5 s) and never faster, also when the state flickers | A dig target that comes and goes every tick must not machine-gun the crunch |
| Server sound cues | `Session.cue(id, at, loudness, size, except)`: plays on the host when its player is within the sound's reach (`max_distance` × √size, 0.5–2, +10 % for the camera), and sends one unreliable RPC to each client whose dragon is within it; `except` leaves out a peer (a dragon's owner hears its own grunt from its health). `cue_for(peer, id)` is a flat sound for one player (reliable: level up, the egg getting cold). A dedicated server only sends | Only the server knows a blow landed or an animal cried; one tiny message per event and none to far clients |
| What is not cued | Breaths (from the `breathing` flag every machine has) and shots (every machine already flies them: `projectile_fired`, landing) play locally, with no new traffic | No duplicate messages for things already known |
| Cue rate limits | Per target: a hit sound at most every 0.25 s, an animal's cry every 0.8 s, a dragon's grunt every 0.4 s (`SoundCueRules.allow`); a wild dragon growls every second jaw snap while it warns | A breath hits every few ticks; cries must not stack |
| Menu clicks | The `UiSounds` autoload connects every `BaseButton` that enters the tree to a click; nothing on `--server` | No screen needs code for it; new screens click by themselves |
| Ambience on the listener's machine | One `Ambience` node (child of Main, only with a screen and a player) works out water, cave and wildlife from the camera's position, wind from the player's body (owner 2027-01-01: camera movement is never wind; only the free camera uses its own), the seed's terrain formula (`TerrainShape`, `World.terrain_sdf`) and the clock, 4 times a second; nothing is networked or saved | Every peer already has the formula and the clock; ambience is per ear, so a server has nothing to do |
| Ambience levels | Wind 0.15 standing, +0.35 by 150 m up, +0.6 by 40 m/s (pitch 0.8–1.4 with speed); water by how much of rings 0/12/30/60 m round the ear is water ≥0.5 m deep, fading to nothing 100 m away (height counts); a cave when 1.5 m or more below the formula's surface and the enclosure (`NestSurvey.enclosure_at`) is 0.35–0.75 and up: it shuts out wind, water and wildlife and brings the hum and drips. Levels glide (0.6 s) | Cheap: about 30 formula samples per measure, the enclosure rays only underground |
| Wildlife calls | Per biome (`day_calls`/`night_calls`, weighted ids, and calls a minute), random arrivals, scaled by daylight (night calls by 1 − daylight), silent from 30 to 120 m above the ground; placed 12–45 m round the ear (birds 2–8 m up, night calls on the ground) on a pool of 4 3D players. `ambience busy <x>` is a ratio on the rates | Data-driven (rule 3); a ratio, not a special case (rule 5) |
| Ambience sounds baked in the background | The ambience's sounds (its loops, the drip, every biome's calls: `Ambience.sound_ids()`) are left out of `SoundBank.warm()` and baked on worker threads when the ambience starts (~0.5 s, about 30 frames); a loop starts and a call may play once its bake is done | They cost ~0.8 s of the bake (the loops are 4–6 s long); game-start baking stays at ~1 s for the rest (measured 1.0 s in `test_sound_synth`, task 1–2 sounds) |
| Loops | `SoundDef.loop`: steady layers with tremolo, rendered with an extra stretch that is cross-faded (linearly) over the start; an `AudioStreamWAV` with forward looping | Seamless repeats from the same synthesiser; linear so repeating tones do not swell |
| Music on the listener's machine | One `Music` node (child of Main, only with a screen and a player) composes and plays the score from what this machine has: its dragon's vitals, the cues it heard (a growl) and the clock; nothing networked or saved | Music is per listener; a server has nothing to do |
| Music moods | Day: D major pentatonic, a beat every 0.9 s, pluck melody; night: A minor pentatonic, 1.6 s, sparser, bell; danger: E "in" scale (0 1 5 7 8), 0.45 s, a low root pulse every 2 beats, louder. Danger when health is under 30 %, within 12 s of losing 1+ health at once, or within 12 s of a growl heard; it breaks a quiet stretch after 1 s, and its piece ends 8 s after the danger passes, then 25 s of quiet | Pentatonic scales cannot clash; danger needs no server state beyond what the client already has |
| Music form | Pieces of 70–140 s, quiet stretches of 45–150 s (8 s before the first); 8-beat phrases whose last note goes home to the root, most opening on a pad chord (root, fifth, sometimes the third degree) an octave under the melody; the melody walks ±1 (sometimes ±2 or stays) within 7–8 scale degrees; seeded per piece from the world seed and the piece number | Calm and sparse, not wall-to-wall; a random walk with a home keeps it tuneful |
| Music instruments | Four `SoundDef`s on the Music bus written at C (`music_drone` a 4 s loop at 65.25 Hz so it repeats on whole cycles, `music_pad`, `music_pluck`, `music_bell`), played at other notes by `pitch_scale` (0.25–4); baked on worker threads when the music starts, not at game start | One take per instrument (~14 s of samples) instead of one per note; a resampled note being shorter at higher pitch is fine for plucks and bells |

### Phase 13 task 5 — performance pass (2026-11-15)

Measured on the reference machine (GTX 1080 Ti, 16 threads), uncapped (vsync off). Tools: `PerfStats` (time per part of the game, ms per second of play; console `perf`), scenario `perf_full` (a juvenile at the nest with the mother, ~33 animals, sound, ambience and music, then a flight past a wild dragon's lair), `flythrough` (now also lists its slow frames with the heaviest game part in each), `tools/run_perf_server.sh` (a dedicated server and 4 bots of the four species spread ~2 km apart, flying circles; `tests/multiplayer/perf.gd`), `spikes/perf_bench.gd` (single calls).

| Measure | Result | Budget |
|---|---|---|
| Full scene at the nest (real renderer) | avg 1.37 ms, p99 2.50 ms, worst 4.8 ms | avg < 8, p99 < 16.6 |
| Full scene in flight past a wild lair | avg 1.45 ms, p99 2.98 ms, worst 11.6 ms | avg < 8, p99 < 16.6 |
| `flythrough` (40 m/s, terrain + flora streaming) | avg 1.4 ms, p99 5.3 ms, worst 13–16 ms; 0 frames over 16.6 ms, ~50–60 of ~43 000 over 8 ms | avg < 8, p99 < 16.6 |
| Dedicated server, 4 players 2 km apart (117 animals, 4 mothers, 4 wild dragons) | 1.45 ms per tick average, worst 7.3 ms, 60 ticks/s held | well under 16.6 ms per tick |
| Game logic in the full scene (headless) | ~0.4–0.5 ms per tick | `perf_full` checks < 60 ms/s server, < 120 ms/s all logic |

| Topic | Decision | Why |
|---|---|---|
| Animals' step rate | Animals near a player step 10 times a second (was 20; `FaunaSim.NEAR_STEP` 0.1, `FaunaService.SIM_EVERY` 6), far ones 5 | Animals were the biggest server cost and grow with every player. Clients already got their states 10 times a second and draw them interpolated 0.12 s behind; brains think 4 times a second anyway. Server cost of animals −30–45 % |
| One terrain sample per animal step | A land animal's own height is taken as the ground under it (it was put there last step); only the ground ahead is sampled | Halves the formula samples per step |
| Animal states packed once | Each animal's state is packed once per send and shared by every client that sees it | Was packed again per client |
| Sound bake at game start | `SoundBank.warm()` bakes the sounds side by side on worker threads and waits for them | Measured 0.79 s (was ~1.0 s): the few long sounds dominate, so the gain is small; kept because it costs nothing |
| The old 8 ms worst-frame terrain goal | Not met and accepted: the slow frames in fast flight are engine-side (terrain meshes arriving: the game's own parts take < 0.5 ms in each of them). Halving the voxel main-thread budget (`threads/main/time_budget_ms` 3 → 1.5) made it worse (worst 32 ms, 4 frames over 16.6 ms), so it stays 3 | 60 fps holds with large margin; nothing in the game's code to fix |
| Renderer | Stays Forward+ (Vulkan) | Frames are 1.4 ms on average with everything on; nothing to gain from the Mobile renderer worth its look |

Findings to carry forward:

- Per unit, single-threaded and undisturbed: an animal ~2–4 µs per tick now, a wild dragon or a mother 25–45 µs per tick (their pilots sample the terrain formula 3–4 times a tick), a player's vitals ~13 µs, a terrain formula sample (`TerrainShape.height_at`) 1.6–1.8 µs (not the 35 µs per animal step guessed in Phase 6). Estimated 16 spread players: ~4–5 ms per tick.
- Per frame on a machine with a screen: a dragon's pose ~40 µs (skeleton bones), an animal's view ~5 µs, the ambience ~18 µs, the music ~8 µs. Tens of dragons are fine; hundreds would want pose updates skipped for far dragons.
- Worst-tick numbers on a machine running several game processes are dominated by the OS scheduling (spikes show in every part at once, even ones that average 8 µs); `run_perf_server.sh` runs the bots at `nice 15` for a clean server reading.
- Draw calls in the full scene: ~350 at the nest, ~420 in flight; ~0.7–1.0 M primitives.

### Phase 13 task 6 — balance pass (2026-11-15)

- One table of a life's numbers (`BalanceTable`, console `balance`, `docs/design/polish.md` "Balance table") instead of numbers spread over five balance tests; `test_levelling_balance` now uses its life model.
- The mother (and a mate) fetch by hunger, not by the clock alone: after a new young one's first meal, a trip waits until some young one has room for half its share (`MotherBrain.HUNGRY_ROOM` 0.5). Before, she brought a hatchling ~3× and a juvenile ~4.5× what it used. Chosen over a longer clock because a young one that runs about all the time eats faster and is fed sooner, and one that sleeps is not buried in food. The first meal of each new mouth stays at once (the hatch ritual of the `life` and `mother` scenarios).
- New XP source `xp_stage` (30 per stage reached, hatching too) so the first level comes ~21 real minutes after hatching instead of ~40. Kept out of the `grow` console command (only growing by age gives it).


### Play-test fixes (2026-11-15)

- Rocking an egg hurries the hatch: each rock (2.2 a second while a move key is held, the egg model's swing) takes `rock_seconds` (1 s) of hatching time off, on the server and in the owner's HUD copy. Holding the keys hatches an egg ~3.2× faster (~37 s instead of 2 min).
- Hatchlings fly; young wings tire fast through a new stage ratio `flight_cost` on the flapping stamina costs (hatchling ×3, juvenile ×2), not through `stamina` (that would also make running tiring). Who starts a life in the nest is now its own stage flag `starts_in_nest` (egg, hatchling) instead of "cannot fly".
- A young dragon's model: the rig and mesh builder had adult-sized fixed offsets (0.45 m toes, the jaw 0.14 m under the head) that did not shrink with the stage; they are now × `DragonDef.model_scale` (the stage's size, 1 for adults, so adults look the same).
- Flying forward (W held), the mouse's pitch steers up and down (`DragonMotion.nose_of`): the camera's resting angle is level, a 0.12 rad dead zone, full at 0.7 rad. Looking down blends into a dive; looking up climbs at up to half the speed in m/s (capped at a swoop's climb so the server's move check holds), and a glide pays for it with speed until it stalls. Without W, looking about stays free.
- Gliding is an energy model (`DragonMotion._glide`), replacing the target-speed glide and the automatic swoop: the dragon flies a path whose angle is the plain glide's (glide_speed forward for glide_sink down), a dive's (the descend key, or the player's nose down) or up to 0.5 rad up (nose up). Gravity along the path speeds it up or slows it; drag (fitted so the plain glide settles at glide_speed and the dive at dive_speed) always takes speed, so a dive and a climb end lower than they started. Below stall speed (0.6 of the glide's) the path is forced down, as far as 1.2 rad when it has no speed. Gliding costs no stamina; flapping and braking keep the old rules. Only the player's input steers by pitch (`DragonInput.pitch_steer`); NPCs fly with their own pilot. The server's exhausted-climb check allows a glider's climb only from speed above 0.8 × glide speed.
- Flight, second play-test round: looking all the way down (1.0 rad below the camera's rest) points the glide straight down; glide drag is fitted only to the plain glide and grows as speed^1.3 (a pull-up out of a fast dive loses speed more slowly than before; the C dive settles a bit faster than dive_speed); the path bends faster the faster the dragon goes (×0.5–2). Every glider is capped at `stoop_speed` (75 m/s along its path; move check counts it). Holding `tuck_wings` (middle mouse) while gliding cuts drag to 0.3× and holds the path at least 35% of the way to straight down (a stoop); it is a network flag (FLAG2_TUCK) so others see the swept-back wings. The player's A/D in the air bank (up to 1.1 rad, 2.2 rad/s) instead of turning; the bank turns the dragon at gravity × tan(bank) / speed and the camera turns with it, so W + mouse keeps flying toward the camera. Hovering (flapping slower than half the glide speed) and bots keep A/D turning. The body's pitch follows the flight path (down to straight down) and its roll is the bank its turn rate needs, so other players see both without sending them.
- Impact damage replaces landing damage: impact speed = speed down + half the forward speed above a glide's; none up to `fall_damage_speed` (14), all health at `fall_lethal_speed` (40), linear between (`fall_damage_per_speed` is gone). A plain glide or a braked landing is safe; flying into the ground in a dive costs about half the health; a stoop into the ground kills.
- The player flapping forward (W + flap) flies along its look (the camera's resting angle is level, 0.12 rad dead zone) at `flap_cruise_speed` (24 m/s, new; sprint scales it like flap_sprint_speed / flap_speed), climbing no faster than `flap_climb`. `flap_speed` is left as it was because NPC pilots (wild chases, the mother) use it and the chase balance depends on it. Every wing-beat climb is capped at `flap_climb`; glide pull-ups (speed turned into height) are not. Hovering (flap, no W) and bots still climb straight up.
- New upgrade group `climb` (`flap_climb`) and upgrade Strong Wings (+15 % a rank, 5 ranks).
- On the ground the body pitches along the slope under it: two rays down, under the front and the hind legs (visual only, every dragon; capped at 0.7 rad).
- Caves (play-test): no cave hum or drips. In a cave every effect echoes (a reverb on the Effects bus, wet up to 0.45 by how far in; bypassed outside caves, so it costs nothing there; the music does not echo). A source out in the open (less than 1.5 m under the surface over it) more than 8 m from the ear is heard at 1 − in_cave: it fades going in and is silent deep in. Worked out on the listener's machine like the rest of the ambience; nothing networked.

### Phase 13 task 7 — release builds (2026-11-16)

| Topic | Decision | Why |
|---|---|---|
| Game version | `application/config/version` in project.godot (0.13.0, by phase); `PROTOCOL_VERSION` stays the network check | One place for build names and the README; network compatibility is a separate number |
| Export presets | Committed (`export_presets.cfg` no longer git-ignored); no secrets in it | `tools/export.sh` must work on a fresh clone |
| Templates | `tools/setup.sh --templates` fetches the official 4.7.2 templates once and keeps the Linux and Windows release ones in Godot's usual template folder; not part of plain setup | 1.3 GB, needed only to build releases |
| What ships | Everything but GUT, unit/integration tests, spikes, docs, tools; scenarios and multiplayer scripts ship | The build tests itself (smoke test); they are small text |
| Windows server | `DragonLife.console.exe` (console wrapper, also in release) started by `server.bat`, arguments passed through | A GUI exe has no console for the log and the `quit` command |
| Server log | `flush_stdout_on_print` on | Release builds buffered stdout: a server's log stayed empty until it quit |
| Smoke test | Exported Linux game: scenario `release`; build's `server.sh` + exported bot (`tests/multiplayer/smoke`), saved on `quit`; in `check.sh` as `export` | Proves the pack, content discovery (.remap), the voxel library, the start script and networking in the real build |
- Scenarios and bots fly with the bots' controls: switching the player controller off (`Scenario.dragon()`) now also clears `DragonInput.player_flight`, which it had set a tick before. Since the flight play-test (5f0eea2) scripted dragons had flown with the player's controls (W level at cruise speed, A/D banking), which broke `dragon_flight`, `corpse` and `chased`. `dragon_flight` now pulls out of its dive with the player's controls (W + looking up): under the play-test glide model a bot's glide never climbs by itself.
- Accepted (owner, 2026-11-16): a fleeing juvenile is caught by a wild fire adult (its breath reaches it ~550 m out) since young wings tire twice as fast; it still gets away from an earth adult. `chased` expects both.

### Phase 14 — home marker and hunt sense (2026-11-16)

| Topic | Decision | Why |
|---|---|---|
| Home | The built nest (own or shared); while too young to nest, the species' nest; an adult without a nest has none | A young player's home is where its mother is |
| Home marker look | A hollow diamond at 50 % opacity on the nest (1.5 m up) with the distance; an arrow on the screen's edge when off screen (low when behind); hidden within 30 m, fading in to 60 m; an option (on by default) | Play-testers asked for something subtle |
| Hunt sense numbers | 6 s, 70 m, 20 s rest; no stamina; not scaled by stage; every species alike (`DragonDef`) | A first guess; data so species can differ later |
| Hunt sense authority | The client lights things on its own at once (it knows its numbers); the server keeps the same window, refuses a press in the rest and marks animals for XP | The glow is drawing only; XP must be the server's |
| Glow | A see-through silhouette (`material_overlay`, no depth test, 55–100 % mix) plus a HUD chevron over each lit thing; animals amber, dragons red; family (mate, young, own mother) not lit | An additive rim could not be seen in daylight; far prey is a few pixels |
| Keen senses | New upgrade group `senses` (hunt time and reach, +20 % a rank, 5 ranks) | One upgrade raises both, as asked |
| Hunting XP | A kill of an animal the killer's sense marked (in reach at any moment of the sense; mark kept 120 s after) pays `hunt_xp_factor` × 2 the kill XP | Rewards using the sense without changing other XP |

### Player wiki (2026-11-16)

| Topic | Decision | Why |
|---|---|---|
| Where | Markdown pages in `docs/wiki/` (owner's choice), linked from `README.md` there; one page per area of play | Lives with the code, reviewed in the same commits; no remote yet for a GitHub wiki |
| Numbers | Tables between `<!-- table:<name> -->` markers are generated from `content/` by `tools/wiki/wiki_tables.gd` (`tools/wiki.sh`); prose is hand-written | The content files are the single source of the numbers; hand-copied numbers drift |
| Kept current | Unit test `test_wiki` fails while a table is out of date or a table is unused/unknown | A content change cannot silently leave the wiki wrong |
| Not generated | Console commands (registered at run time with a session) and rule-code numbers (drains, impact speeds, aggression ratios) are written by hand | Reading them needs a running game or would couple the generator to rule internals |


## Zoom climb (2026-11-16)

| Topic | Decision | Why |
|---|---|---|
| Speed loss after a dive | Glide drag climbing at ≥ 2× glide speed is × `zoom_drag` (0.3, a `DragonDef` field; eased in from 1× glide speed) | Owner: pulling up out of a dive lost speed far too fast (drag ∝ speed^1.3 took ~17 m/s² at stoop speed on top of gravity). Stoop to climb now wins back ~84 m instead of ~55 m |
| Upgrade | *Sleek Wings* (`content/upgrades/sleek_wings.tres`), new upgrade group `zoom` scaling `zoom_drag`, −12 % a rank (rank 5: ~97 m) | Owner suggested it could be an upgrade; a ratio on a def number (rule 5), content-only besides the new group |


## Blood spatter (2026-11-16)

| Topic | Decision | Why |
|---|---|---|
| Look | A burst of small red pixel quads (billboard, unshaded) scattering from the hurt body under gravity, size from health lost and body size | Owner request: show blood when taking and dealing damage, as pixels scattering from the entity; flat look fits the low-poly art |
| Network | The server sends each burst as an unreliable RPC to clients within 120 m, gated to one per body every 0.15 s | Hits are server-side; a lost burst costs nothing; the gate keeps breath (damage every few ticks) cheap |
| What bleeds | Combat hits on dragons and animals only; starving, thirst and hard landings do not | Blood reads as "something hit you"; a dragon bleeding while it starves would read wrong |


## Wing streaks and flight drift (2026-11-16)

| Topic | Decision | Why |
|---|---|---|
| Drift | Flight path swings toward the heading over `air_drift` (0.45 s, `DragonDef`; owner play-test 2026-11-16: `drift 3` on the first 0.15 s felt best) instead of at once; stored in `velocity` | Owner request: the dragon should drift a little in turns. Using the velocity's own direction needs no new networked state; client prediction and the server's move check are unchanged (speed is kept) |
| Not an upgrade | Drift and streaks are base behaviour for every dragon | Owner: "I do not want it as an upgrade" |
| Tuning | `air_drift` per species, `DragonMotion.drift_scale` and `StreakRules` static vars, all changeable live with the console (`drift`, `streaks`) | Owner wants to adjust both; console values reset on restart, the owner names the numbers to keep |
| Streaks | Client-only ribbon per wing tip (ImmediateMesh, ≤ 64 points, rebuilt only while trailing) from fast flight (≥ 1.8× glide speed) or tight turns (≥ 1.0 g) | Visual only, cheap, so on every visible dragon |

## Castles, humans and horses — plan (2026-11-16)

Owner request; Phases 15–22; umbrella note `docs/design/castles.md`. Owner choices: walls break into ruins; raiders go for eggs and young (and the mate and player); slow regrowth; "play as a human" scheduled (Phase 22).

| Topic | Decision | Why |
|---|---|---|
| Castle building | Code-built flat-shaded mesh segments with box collision and health; rubble swap when broken; not voxels | Voxel terrain can only remove, has one material, and logs every edit forever; smooth walls look like blobs |
| Castle sites | One chance per 2.5 km hashed cell, flat spots only, a plinth under the castle; terrain generator unchanged (`GENERATOR_VERSION` 1); flora skips footprints | Same pattern as `Territories` and `NestSites`; no save break, nothing sent |
| Units | Humans and horses are fauna-sim creatures (new behaviours, biped body plan), not `NpcDragon`s | A creature costs 2–4 µs a tick, an NPC dragon 25–45 µs; replication already exists |
| Content | `CastleDef` (`content/castles/`), `HumanDef` (`content/humans/`), horses as `FaunaDef` | Rule 3: new styles and soldier kinds without core code |
| Garrisons | Counts per role per castle; units live only within ~600 m of a player (folded back beyond ~900 m); ≤ 60 live humans | Keeps the server cost bounded; killed humans stay dead through the counts |
| Mounted | Rider and horse are two creatures linked by `mount_id` | Each side keeps its own health and death; the horse turns wild when the rider dies |
| Knights | Tough by `HumanDef` ratios (`armour`, `breath_resist`, shield block arc) | Rule 5: no special-case code |
| Raids | Nest within ~1.5 km of a live castle; every 2–4 days (seeded); size = base + level × factor × difficulty, capped by the garrison; off-screen rule when nobody is near the nest; stop when the castle is cleared | Owner request; the off-screen rule makes raids matter in multiplayer when the owner is away |
| Regrowth | ~1 human per day per surviving group of 4, knights last; cleared castle stays a ruin | Owner choice: slow |
| Saves | New `castles.json` kind: only differences from the seed (garrison, segment damage, cleared, regrowth and raid clocks); missing file = untouched | Rule 7; same as `nests.json` |
| Play as a human | Phase 22 part A first refactors the player to hold a body (`Dragon` or `HumanBody`) with no gameplay change | The player is a `Dragon` in ~28 files; refactor alone keeps every dragon scenario green |

## Phase 15 — Castle sites (2026-11-16)

| Topic | Decision | Why |
|---|---|---|
| Site search | A jittered 80 m grid over ±1000 m round each 2.5 km cell's middle (in 75 % of cells); the flattest spot that passes wins | The hills are steep: even the flattest twentieth of dry ground rises ~10 m over 56 m, so 12–24 random tries found 2 castles in 81 cells; the grid finds 37 (2.7 ms a new cell, cached) |
| Plinth height | Up to 8 m of ground rise under the 56 m footprint; the plinth's top is 0.3 m over the highest ground and fills down to the lowest | Flat spots of 4 m rise hardly exist; a raised stone base reads as a castle mound. Terrain generator unchanged |
| Checks order | Centre (cave mouth, biome) → nests → ground grid (stops past the best rise so far) → lairs last | The first look at a territory cell costs ms; most spots fail on the first sample |
| Who holds them | `World.castle_sites()` and `World.territories()` (lazy, every machine); `WildDragonService` uses the world's territories | One cached copy; clients need sites for meshes (task 3) |
| Castle styles drive sites | The biomes castles are built in and the footprint checked come from the `CastleDef`s (weighted biomes, biggest footprint ≤ 56 m); a site picks its style by weight | Rule 3: a new style or biome needs no code |
| Castle frame | `CastleLayout` works in the castle's own frame with axis-aligned boxes; `CastleSite.transform()` (turn of −yaw about up) places it | Box collision and tests stay simple; one place holds the yaw convention |
| Castle collision | One `StaticBody3D` per castle on the terrain layer (`Dragon.LAYER_TERRAIN`): the plinth and every layout box, plus a convex hull for the keep's roof; battlements and slits are mesh only | Dragons land on walls and roofs with the ground rays they already use; ~30 shapes per castle |
| Castle range | `CastleLayer` (every machine): solid within 500 m of any terrain viewer that needs collisions, drawn within 1800 m × view distance of the camera (at most the terrain's), freed 200 m past; checked 4 times a second | The server only needs shapes where bodies move; clients see castles from far in flight |
| No plants on castles | `FloraScatter.scatter` takes the castles that reach into the cell (worked out on the main thread with `CastleSites.touching`, handed to the worker) and skips plants within 2 m of a footprint; the flora layer, `FloraFinder`s and `World.flora_in_cell_at` all pass them | Plants are known by their index in the cell (`PlantHarvest`): every machine must skip the same ones. `CastleSites`' cache is not thread-safe, so workers never work out cells. A plant harvested near a castle site in a save made before this keeps its index, now another plant (rare, harmless) |

## Phase 16 — Humans on foot (2026-11-16)

| Topic | Decision | Why |
|---|---|---|
| HumanDef | `HumanDef extends FaunaDef`, own content kind `humans`; `FaunaDef.find(id)` resolves animals and humans | Humans run in the fauna stack untouched (sim, sync, views); a separate kind keeps them out of the wild spawner and the animal lists |
| Melee weapon | The fauna hunting fields (`bite_damage`, `attack_range`, `attack_interval`) are the weapon | The fauna attack path and its tests already carry them; no second set of numbers |
| Pose | `BipedPose` (plain class) computes legs, arms, torso; `CreatureView` applies it | Swings are unit-tested (rule 4); the view stays thin |
| Size | Humans ~1.75 m, reaching an adult dragon's belly | Dragons should feel big; footmen are a crowd, not a match one-on-one |
| Castle ground | `CastleGround` (plain class) gives the standing height on a castle: the plinth's top, the top of any wall, tower or keep box starting at the plinth (so it is a cliff), the gate's lintel walked under; `WorldCreatureTerrain` uses it for every creature | One rule keeps humans in and animals out (wolves no longer walk through walls) with no path-finding |
| Gate ramp | A stone ramp from the gate down to the castle's lowest ground (slope ≤ 0.8, 2–12 m), drawn and solid (convex hull) | The plinth can stand 8 m over the ground; without a ramp humans could not leave or come back |
| Human steps | Humans step up 0.4 m at any pace and never step down more than 2.5 m | The plinth's lip on the high side; they do not jump off walls |
| Armour | `FaunaSim.damage(…, breath)` applies `HumanDef.damage_taken`; abilities and burns pass `breath` | One place for every hit on a human |
| Human brain | `HumanBrain` (plain class) for behaviour `human`: `PATROL` and `ALERT` added at the end of `Creature.State`; the shout is a flag the sim spreads to humans of the same castle (or group) within `alarm_radius`; routes go by the gate when one end is inside the castle and the other is not | Fauna stack reused; no navmesh for one opening |
| Morale | Flee when health fraction < 1 − morale, or the dead share of its group > morale; calms after 4 s beyond `calm_distance` | Ratios on the def (rule 5) |
| Garrison | `CastleGarrison` counts per role (live humans included); `GarrisonService` (plain, over the FaunaSim) spawns a castle's humans within 600 m of a player and folds them back beyond 900 m, 60 live at most, nearest castles first; roles with no `HumanDef` (knights) stay counts | Units cost nothing far away; deaths lower the count at once, folding changes nothing |
| Posts | `HumanDef.post` (`yard` or `wall`) says where a garrison puts a role; wall humans keep to their wall piece | Data-driven (rule 3); archers' bows come in Phase 17 |
| Castle saves | `castles.json` (format 1) holds `{id: {"garrison": {role: count}}}` for castles that differ from the seed; a record waits in `GarrisonService` until its castle is first looked at, and an untouched record is saved again as it was | Castles are worked out lazily; never lose a record for a castle nobody went near this session |
| Castle sync | `CastleGarrison.version`; `EntitySync` sends `[id, counts, version]` once a second to players within 1500 m when the version changed; clients keep `EntitySync.castles` | Humans themselves already sync as creatures; later phases add damage and the cleared flag to the same record |
| Castle morale | The share of a castle's garrison that is dead counts as the group's loss (`FaunaSim.castle_losses`) | A garrison is one group, also across folding and respawning |
| Human kill XP | `LevelRules.creature_kill_xp`: the animal mass rule × `xp_human_factor` (1.25, levelling content) for a `HumanDef`; the hunt sense doubles it like any kill | Humans fight back in armour; one ratio in content (rule 5) keeps a footman (53 XP) under a whole level |

## Phase 17 — Archers and catapults (2026-11-16)

| Topic | Decision | Why |
|---|---|---|
| Missiles | Arrows and catapult stones are `AbilityDef`s with `shooter` `human`/`siege` and a `shape` (`rock`, `arrow`); the rock spit's flight, replay and splash serve them | One missile stack; a new missile is a file (rule 3) |
| Shot owner | `Projectile.owner_id` (a dragon, 0 if none) and `creature_id` (the shooter creature); `AbilityService.fire_from(ab, origin, velocity, creature_id)` | The dragon paths keep working as they were; humans and catapults need no `Dragon` |
| What they hit | A shot no dragon fired hurts only dragons (all live ones, the wolf path `hurt_dragon(d, dmg, null)`), never animals or humans | No friendly fire; the touch test loops over a few dragons, not every creature |
| No craters | Only a dragon's shot knocks a crater (`AbilityRules.makes_crater`) | Each crater is a saved terrain edit for ever; castles shooting all day would fill the save |
| Shot messages | A shot no dragon fired is sent only to peers within 600 m (`SHOT_SEND_RANGE`) | Archers shoot often; far peers have nothing to draw |
| Exact lob | `AbilityRules.lob_pitch` is the exact ballistic low angle (45° over the line when out of reach) | The old flat-ground formula missed by metres from a wall top or onto a hill; NPC dragons aim better too |
| Touch hits | A shot that stops on a body hurts within at least its touch reach (`splash_reach`) | An arrow (no splash) touching a dragon's side hit nothing |
| Archer aim | `ArcherAim`: the exact low arc onto where the target will be (lead, two fixed-point passes) turned by a normal aim error σ = `aim_spread` + `aim_spread_per_m` × distance (`HumanDef`), drawn from the archer's own `rng`; range 90 % of the flat reach, capped by `HumanDef.missile_range` | Near shots hit, far ones miss, and a dragon that turns after the shot is missed by the lead itself: dodging needs no special code |
| Archers' states | A human with a `missile` shoots (new state `SHOOT`, appended) within range, knifes within reach, waits on its wall out of range (and when it hears an alarm), closes in from the yard; the first arrow leaves after the draw (`BOW_RELEASE` × cooldown), then every cooldown ± 15 % | Archers stay on the walls; the pose and the shot line up without sending anything new |
| No line-of-sight test | Archers shoot whenever the dragon is in range; a hill in between takes the arrow | Cheap; wall archers mostly see over. Revisit if field archers waste many shots |
| Bow mesh | The bow is its own mesh on the right hand, turned against the arm each frame so it stays upright | Baked into the arm it lay flat along the arm when held out |
| Catapults | `SiegeDef extends FaunaDef` (`content/siege`, behaviour `siege`, body `catapult`): a creature that never moves; `SiegeBrain` turns it to a dragon 35–130 m off while a crewman is within 5 m, winds up (9 s from rest) and FaunaSim throws when it faces the dragon (0.2 rad); `ArcherAim` with `lead_share` 0.5 and a wider spread | Spawning, sync, drawing, damage and saving come free with creatures (rule 3: a new engine is a file) |
| Catapult garrison | `CastleDef.catapults` counts as the garrison role `catapult` (spawned first, on `catapult_spots`, facing out of the castle); `GarrisonService.assign_crews` posts `crew` footmen (`Creature.post_of`) behind each | Saved and synced with the rest of the counts; crews come from the footmen, so killing footmen silences catapults |
| Crews | A crewman keeps to his spot behind the engine, facing the dragon, and fights only one within 14 m of it; the engine gone, he is a footman again | Killing the crew is a real way to stop a catapult without its 400 health |
| Breaking | Bites and claws do half (`armour` 0.5), abilities full; no blood, no meat; it is removed with a crash (no wreck lies yet); `kill_xp` 60 instead of the mass rule | A 2.5 t creature would give absurd XP; a wreck needs a non-food item type (left for later) |
| Not prey | Siege engines are skipped by wild dragons' and guardians' prey searches and by the hunt sense | They are not animals |
| Speed spread | Aim error grows with the target's speed across the shooter's line of sight: σ += `aim_spread_per_speed` × crossing speed (archer 0.002, catapult 0.006 rad per m/s) | With lead alone a steady sprinting circle was hit nearly as often as a slow one (12 % vs 17 %); now a sprint circle round a big castle loses ~5–10 health in 45 s, a slow one 40–100. A dragon flying straight at an archer or hovering is not helped |
| Siege balance (Phase 17) | Arrow 55 → 45 m/s (longer flight, more to dodge; `ArcherAim.LEAD_PASSES` 2 → 4 so the lead still converges); catapult `lead_share` 0.5 → 0.8 (a slow circler is sometimes hit, a fast one rarely) | Measured by scenario `siege` (slow 8 m/s vs sprint 24 m/s, 90 m out, 25 m up) |
| Test autopilot | `Dragon.autopilot` (`CircleFlight`): while set, the flight rules are skipped and the dragon flies a circle at a set speed and height; console `circle` | Scenarios and play-testers can repeat the same pass round a castle; steering a real flight path from a script would test the flight rules, not the castle |
| Herd alarm (Phase 18) | `FaunaDef.herd`: a member that sees a danger itself records it (`Creature.spooked_by`); the group pass carries it to the others (`CreatureSenses.herd_alarm`), who flee from that point; it ends when no member sees the danger itself | Horses on open plains should bolt as one; sharing the seer's point (not "a member is fleeing") stops members keeping each other running forever; no new loop (rides on `_group_centres`) |
| Kill XP cap (Phase 18) | `LevellingDef.xp_max_kill` 50: an animal's kill XP is its mass × `xp_per_kg`, at most 50 (horse 350 kg → 50, deer 40) | A real-sized horse would give 175 XP, more than level 2; a cap keeps the mass rule for every other animal and keeps "no single kill is a level" |
| Stables (Phase 18) | `CastleDef.stable` is the garrison role `horse`; tame horses are the wild `horse` creature with `castle` set, run by `TameBrain` (graze at the stalls, bolt to the farthest courtyard spot they can run to straight, never out); horses spawn last and do not count toward morale (`lost`) or a cleared castle | One creature type for wild and tame (task 3 frees a rider's horse by clearing `castle`); a dead horse should not make soldiers flee |
| Stable layout (Phase 18) | `CastleLayout._find_stable` uses its own seeded random numbers; the shed is a look only (no collision, not a segment) | Existing castles keep their spots and catapults; a shed with no health or collision is cheap and cannot trap anyone |
| Mounted pairs (Phase 18) | A rider and its horse stay two creatures linked both ways by `Creature.mount_id` (`MountRules`); the rider's `HumanBrain` decides, its wishes go to the horse (a walk stays a walk, anything faster is a gallop that slows closing in on a dragon), the horse moves with its own brain asleep and the rider is put in the saddle after it | Damage, death, corpses, XP, sync and drawing work for each as they already do; one brain decision per pair |
| Breaking the link (Phase 18) | The rider dies, is snatched off (held) or removed → the horse goes wild (`castle` cleared, a group of its own, home where it is) and bolts on; the horse dies or goes → the rider drops to the ground and fights on foot | One creature type for wild and tame; no special "riderless" state |
| Saddle reach (Phase 18) | A rider strikes `MountRules.REACH` 1.2 m farther and `STRIKE_DOWN` 2 m lower than on foot; charging riders bend their line by 0 / ±0.4 rad (by id) so they come at a dragon from different sides | From 1.7 m up a footman could not reach a dragon's middle; without the fan three riders ended on one spot |
| Riding on the wire (Phase 18) | `CreatureState` gains a `riding` byte (27 → 28 bytes); `PROTOCOL_VERSION` 20 | The client must draw a rider seated; the pair is not saved (garrisons and console make riders), so no save migration |
| Cavalry (Phase 18) | Mounted garrison roles are their own `HumanDef`s (`rider`, `horse_archer`, `mounted`); at spawn each takes a stable horse while the `horse` count has one not yet live, else it comes on foot. A rider's runaway horse leaves the castle for good (count down) and becomes a wild animal of its spawner cell | Roles stay plain counts (save and sync unchanged); a horse that ran off cannot come back to the stable on the next visit |
| Mounted leash (Phase 18) | A mounted human chases a dragon up to 400 m from home (`MOUNTED_LEASH`; on foot 120) and canters home (half a gallop) | Cavalry is what chases a dragon across the plain; the rest of the garrison stays by the walls |
| Riding in the courtyard (Phase 18) | Inside its castle a ridden horse trots at most 4 m/s; mounted men route round the keep by a clear courtyard spot and turn along stone when blocked | A galloping horse cannot turn in a 40 m courtyard; a man steps round corners, a horse does not |
| Knight content (Phase 19) | `knight.tres`: 200 health, `armour` 0.55, `breath_resist` 0.5, morale 0.9, mounted with a `lance` (12 per 1.4 s, reach 3.2 m until the charge); new looks `plate` (bool), helmet `great`, weapon `lance` (needs `mounted`) | Tough by ratios only (rule 5): an adult's bite does 11 (a footman takes 20), fire 4.5 per s (footman 20) |
| Stable size (Phase 19) | The big `castle` style's `stable` 6 → 8: 6 mounted men (2 riders, 2 horse archers, 2 knights) and 2 spare horses in the stalls | With 6 the stable would stand empty once all were mounted |
| Garrison roles checked (Phase 19) | The registry now requires every `CastleDef.garrison` role to be a `HumanDef` | Knights were the last role without content |
| Lance charge (Phase 19) | `KnightCharge`: a mounted human with a `lance` and `charge_damage` > 0 rides off to `charge_run_up` (35 m), wheels (≤ 1.2 rad/s), gallops at the dragon (following it at ≤ 0.8 rad/s) and strikes once a pass in reach at ≥ `charge_min_speed` (9 m/s) for `charge_damage` (40) × speed / gallop; rides on 20 m and wheels again. The strike is checked in `FaunaSim.step` (10/s near a player), the phases in the brain (4/s). Inside a castle's walls (it or the dragon) it thrusts as a rider | A pass at 15 m/s is 1.5 m a step but 3.75 m a think; a courtyard is too small to gallop in (horses trot 4 m/s there) |
| Shield (Phase 19) | `HumanDef.shield_block`/`shield_arc` (knight 0.5 over 60°): a hit whose source (`FaunaSim.damage(..., from)`: the dragon for bites and claws, the mouth for breath, the impact point for shots) lies within the arc of its facing is × (1 − block), after armour; burns and grip damage have no source and are not blocked | Rule 5: a ratio; the side and back are the way to fight a knight |
| Sword on foot (Phase 19) | `HumanDef.foot_weapon`/`foot_damage`/`foot_range`/`foot_interval` (knight: sword 14 per 1.3 s, reach 1.4 m) are used whenever it has no horse; a lance needs a foot weapon (`problems()`). The view keeps two right-arm meshes (lance, sword) and shows one by the riding flag | No new sync: the riding flag is already sent |
| Fort knight (Phase 19) | The `fort` gets 1 knight; its `stable` 4 → 5 (3 mounted men, 2 spare) | Every castle should have its best soldier; a fort stays the weaker style (1 knight vs 2) |
| Regrow rank (Phase 19) | `HumanDef.regrow_rank` (footman, archer 0; rider, horse archer 1; knight 2); `CastleGarrison.roles()` orders humans by it, so knights spawn last and regrow last (Phase 20) | Data, not a role check (rule 3/5); when the 60-human cap runs short, a far castle loses a knight before a footman |
| Knight XP (Phase 19) | `HumanDef.xp_factor` (default 1, knight 1.6) on top of `xp_human_factor`: a knight 100 XP, about two footmen | A knight's mass (115 kg) would make it worth no more than a footman; 1.6 rather than 2 keeps a knight from being worth more than an adult dragon (80) by far |
| Charge balance (Phase 19) | `charge_damage` 40 → 30 | Measured in scenario `knight`: with 40 an adult (100 health) died to three undodged passes in ~15 s; with 30 an adult that dodges half the charges and bites the horse wins at ~70 % health, while a juvenile (45) still dies to two |
| Segment damage (Phase 20) | `CastleWalls` (server, per castle: segment index → damage, `version`); a segment breaks at its full health and stays broken. The broken set is runtime state on `CastleSite.broken` on every machine, read by `CastleGround`, `CastleView`/`CastleLayer` and the shot test | One place every shape reader already has (the site); no lookups through services from plain rule classes |
| Stone ratios (Phase 20) | `AbilityDef.stone_ratio` (fire 1, frost 0.6, water 0.3, rock spit and catapult stone 2, arrow 0) and `CastleDef.claw_ratio` (0.5); bites do nothing; × `damage_dealt` for players | Rule 5: data, not special cases. Measured (scenario `castle_break`, fort wall 300): ~25 claw strikes, 4 rock spits, fire 20/s |
| Shots and walls (Phase 20) | The server's flight stops a shot inside a standing segment or the plinth; a garrison creature's shot (`Projectile.castle`) passes its own castle. No crater from a shot that hits stone | Catapults and archers shoot from inside and over their walls; a stone landing on its own wall each throw would knock the castle down |
| Falling off a wall (Phase 20) | When a segment breaks, live creatures over it more than 0.5 m above the new ground drop onto the rubble and take 10 % of full health per metre past 2.5 m (through armour); the breaker is the killer | A ratio of health (rule 5); 2.5 m is the drop humans may step down anyway |
| Wall sync and saves (Phase 20) | Clients get each castle's segment damage (`{index: damage}`) in the castle state record with the garrison (`EntitySync.castle_record`: `[id, garrison or null, version, walls, walls version]`, `PROTOCOL_VERSION` 21) and work out the broken set themselves; `castles.json` format 2 adds `"walls"` to the castle's record (migration: format-1 castles get `{}`), applied at load (not held back like garrison records), with no fall and no sound | Damage, not only broken flags, so `castle walls` reads right on a client; a few floats per hit castle once a second at most. Walls must be rubble before anyone stands near them, so they are applied at load |
| Cleared castle (Phase 20) | `CastleGarrison.cleared`: set once when no human is left (catapults and horses do not count; `GarrisonService.died` → `take_cleared`); saved as `"cleared": true` in the castle's `castles.json` record (no format change: a missing key is false), and a cleared record keeps every human count at 0 whatever it says. The stable's horses go wild (live ones) or are struck off. `CastleDef.clear_xp` (fort 200, castle 400) × `xp_gain` to every live player within 600 m, plus a HUD line. Not sent to clients: they see the counts at 0 | A flag rather than "counts at 0" so a role added to a style later cannot bring a ruin back, and regrowth (task 4) can skip it plainly. Everyone near shares the reward (co-op); a crewless catapult holds nothing |
| Regrowth (Phase 20) | A held castle (not cleared, at least one human) short of people gains `CastleGarrison.groups()` = ⌈humans left / 4⌉ humans per in-game day (`WorldClock` days, so time scale and fast forward count), counted again after each one; a group is 4 humans of any role. Order: `roles()` (footmen first, knights last), skipping catapults; a regrown mounted man brings a horse while the stable is short; the spare horses last. Progress toward the next one is `CastleGarrison.regrow` (0..1), saved as `"regrow"` in the castle's record (no format change); castles saved but not looked at yet are made and regrown too. Regrown humans near a player spawn at their posts on the next update | Per role groups would never bring a role back once it is all dead (knights would never return); a total count is plain and slow enough (a fort with 2 left takes ~6 days to fill). Engines and stone are not people |

## Phase 21 — Raids on the nest (2026-11-19)

| Decision | Choice | Why |
|---|---|---|
| Who raids (task 1) | `RaidRules`: a built nest (any) is raided by the nearest held castle (not cleared, a human left; raids on) within the style's `raid_range` (1500 m flat). Only one castle raids a nest; clearing it hands the nest to the next in range | One timer per nest keeps the pace at one raid every few days, never two at once |
| When (task 1) | Gap `raid_days_min`..`raid_days_max` (2–4) in-game days, hashed from the world seed, castle id, nest id and raid count; counted from when the castle first finds the nest, then from the last raid. Not scaled by difficulty | Seeded so a world plays out the same; difficulty sizes raids, not their pace (one knob for one thing) |
| How many (task 1) | round((`raid_base` 3 + `raid_per_level` 0.25 × level) × `raids` ratio), at least 1; capped by humans left minus ⌊left × `raid_keep` 0.25⌋ (at least 1). Level: the highest of the nest's players | Level 1: 3, level 10: 6, level 30: 11; a full fort sends at most 9. A home guard keeps a castle from marching out empty |
| Raid ratio (task 1) | New world ratio `raids` (easy 0.5, normal 1, hard 1.5, in the presets; 0 = no raids). World save format 4: `_world_3_to_4` gives a world matching the easy or hard preset of the time that preset's value, any other 1 | Rule 5. In the presets so "easy" means smaller raids; the migration keeps old easy and hard worlds reading as their preset |
| Raid timer (task 2) | `RaidService` (`Session.raids`, server) keeps one timer per raided nest {castle, next, count}, once a second; a new raider starts a fresh timer (count 0); the next raid counts from when the last one came, not when it was due. Saved in `castles.json` format 3 under the raiding castle (`"raids": {nest id: {next, count}}`, `_castles_2_to_3`); a nest gone or raided by another castle drops its timer on the first pass after a load | A long pause (server off, fast forward) brings one raid, not a burst. Under the castle so clearing a castle and its raids live in one record |
| Raid warning (task 2) | `CastleDef.raid_warning` 1 in-game hour (50 s): each online player of the nest hears `war_horn` (a 3D cue 150 m away in the castle's direction, reach 400 m) and gets a HUD line with the compass way (north is −Z); `BuiltNest.raid_warned` (in the nest record sent to clients, not saved; `PROTOCOL_VERSION` 22) turns the home marker red with a crossed sign and "Raid!" until the raid is over. After a load inside the warning hour the horn sounds again | A distant sound in the right direction tells where the raiders come from without a map; the flag rides on the nest list clients already get |
| Raid march (task 3) | On a raid with a player within 600 m of the nest, `GarrisonService.send_raid` makes the party: roles by `RaidRules.party_roles` (footmen, archers, riders, knights; never catapults, horses or catapult crews), free live men first, the rest spawned at the yard side of the gate (riders on stable horses while there are some). Tagged `Creature.raid` (party), `raid_nest`, `raid_to`; home = the nest. They stay counted in the garrison; folding the castle leaves them out; within the 60 cap | Reuses the garrison spawn, counts and death path: a dead raider lowers its castle's count with no new code; the nest as home makes the usual leash and gather rules point at the nest |
| Raid targets (task 3) | `FaunaSim._sense_raid`: from dragons tagged `"raid": {nest id: rank}` (`RaidService.ranks`: eggs and young 0, the mate 1, the nest's players 2) within `RaidRules.AREA` 60 m of the nest, the lowest rank, then the nearest; else only a dragon within 8 m (self-defence). Eggs in a nest are in the list as `raid_only` (only raiders see them). The fight itself is `HumanBrain._fight` (archers shoot, knights charge) | One small sense change; everything else is the soldiers' existing fighting |
| Raid end (task 3) | `RaidRules.turn_home`: half the party dead, or as many eggs and young struck down as it numbered, or at the nest with no target left, or `CastleDef.raid_time` 6 in-game hours after the first got there (twice that from the start if it never does). Going home they march back into the courtyard and become garrison again; with no player within 900 m of the nest or of any raider, all fold back at once. The raid sign stays until the party is over | Counting the stay from arrival keeps a far castle's 1.5 km march (~4.5 min on foot) from eating the raid time |
| Off-screen raids (task 4) | With no player within 600 m of the nest at raid time nothing spawns: `RaidService.settle_away` takes the party the castle would send from its men not in the game (`GarrisonService.unspawned`) and `RaidRules.settle` weighs strength = health × damage per second (a human: `max_health / (1 − armour)`, `bite_damage / attack_interval`; the mate: its health now, (bite + claw) / 2 per `StrikeTurn.PAUSE`) with the mate × `HOME_EDGE` 2 (4 from task 5; a tie is the mate's). The winner loses 1 − √(1 − weaker / stronger) (the square law): as each raider's chance to fall, or as the mate's health share. A beaten party loses each raider with 0.5 (at least one); a beaten mate loses half its health but keeps at least 10 % of full (never killed off-screen). A won raid takes the youngest egg or young (the one laid last of a tie), also out of the game if it is in. Fallen raiders are struck off (`GarrisonService.strike_off`; the last one clears the castle). Seeded by the world seed, castle, nest and raid count | Lanchester's square law in one line, fed by the numbers the live fight uses, so off-screen and on-screen raids roughly agree. A full mate beats a level-1 party (3 footmen) but drops to ~24 %, and then loses the next: the player must come home between raids. Killing the mate off-screen would end a family with no chance to act |
| Raid news (task 4) | The nest's players in the game are told at once; otherwise the line is kept in `BuiltNest.raid_news` (nests.json, an optional key: older saves simply have none, no migration) and told when one of its players is in the game | A raid that happened while you were offline must not go unnoticed |
| Raid balance (task 5) | `RaidRules.HOME_EDGE` 2 → 4: a full fire mate (strength 1792 alone) holds off 3–4 footmen (levels 1–5) and loses to 5 or more (level 6 on); against 3 it keeps ~73 %. A mate out of the game heals at its species' `health_regen` for the clock time since its health was kept (`MateService.keep_health` writes `"health_at"` beside `"health"`; `health_now` reads it; a record without the time, from older saves, has not healed: no migration). The table in `docs/wiki/raids.md` is generated from the rules | With edge 2 and no healing, every away raid from level 2 on took an egg or young and a hurt mate never recovered: a nest could not raise young while its player was away. Now the mate protects a young dragon's family; a grown dragon must clear the castle |
| Raids off and on (task 5) | Console `raid off` sets the world ratio `raids` to 0 (remembering the old value), `raid on [ratio]` sets it back (or to `ratio`). With raids off a party that is out turns for home ("raids are off") and every timer is dropped; switched back on, the castle starts a fresh timer (2–4 days) | One knob (the setting) for both the console and the start menu; turning raids off should stop a raid in progress, not only the next one |
| Moving a raid sooner (task 5) | `RaidService.set_next` keeps a horn that already sounded when the raid comes sooner | `raid warn` then `raid now` played the horn twice |


## Phase 22 — Play as a human (2026-11-19)

Design note `docs/design/human_player.md`.

| Topic | Decision | Why |
|---|---|---|
| Body seam (part A) | `PlayerBody` (`src/net/player_body.gd`, `extends CharacterBody3D`) holds what every networked body has (`world`, `vitals`, `net_id`, `owner_peer`, `player_name`, `simulated`, `net_buffer`) and virtual calls (`body_kind`, `capture_state`, `apply_state`, `apply_correction`, `teleport`, `heading`, `fastest_speed`, `buried_point`, `move_refusal`, `target_record`, `hit_centre`, `body_size`). `Dragon extends PlayerBody` | One inheritance step keeps every `Dragon` caller as it was; GDScript has no interfaces, and a base class gives typed calls the session can make on any body |
| Who holds it (part A) | `NetPlayer.body`; `NetPlayer.dragon` is a read-only `body as Dragon`. `Session.bodies` (every networked body) beside `Session.dragons` (the dragon subset); `Session.local_body`, `local_dragon` reads it as a dragon; signal `local_body_ready` | The ~40 places that look for dragons (NPCs, targets, abilities) stay right as they are; dragon-only systems skip a player whose `dragon` is null |
| State record (part A) | `DragonState` stays the one state for every body; the spawn message is picked by `body_kind()` | Its fields (position, velocity, yaw, look, mode, flags) fit a human; renaming would touch every net file for nothing |
| No change (part A) | No protocol, save or gameplay change | The refactor alone is checked by the dragon scenarios and the mp test passing unchanged |
| Vital numbers (part B) | `BodyDef` (`src/vitals/body_def.gd`) holds id, name and the "Vitals" group; `DragonDef` and `HumanPlayerDef` extend it; `Vitals` takes a `BodyDef`. New `swim_stamina` (dragons 0) and virtual `safe_forward_speed()` (a dragon's glide, a human's run) | `Vitals` runs both bodies with one rule set (rule 4); content files keep their property names, so no file changes |
| Human player content (part B) | New content kind `players` (`content/players/human.tres`, `HumanPlayerDef`): size, speeds, jump, swim, vitals; its look is a `HumanDef` id (`footman`) | Rule 3; the soldier meshes and poses are reused, not rebuilt |
| Drawing (part B) | `HumanBody` draws a `CreatureView` of its look with `attached = true` (fed a `CreatureState` each frame; it keeps no position of its own) | One biped mesh and pose path for garrison humans and the player |
| Movement (part B) | `HumanMotion` (plain): walk 1.6, run 5.5 m/s, jump 5 m/s (~0.6 m, 6 stamina), swim at the surface 1.4/2.4 m/s; modes are `DragonMode`'s; the body turns to its way of moving | The state record and move check work unchanged; humans are slow next to a dragon (owner's design: dragons feel big) |
| A jump's stamina (part B) | The server charges it when the body's mode goes GROUND → AIR rising, seen on the local body or the reported puppet | Works the same for local and remote players without a new flag in the state |
| Friends (part B) | `target_record()` carries `"human": true`; castle humans skip it in `FaunaSim._sense`; animals see a 0.5 m body (predators may hunt it); an animal's bite on a non-dragon body goes through `CombatService.hurt_body` | Owner design: a human player is on the castles' side; no special brain code |
| Saves (part B) | Players format 6: `"body"` (last played) and an optional `"human"` sub-record {position, yaw, vitals} beside the dragon's fields | Switching body keeps the other's life; the Load page starts the body played last |
| Start and respawn (part B) | Outside the gate of the nearest held castle within 3 km (of the spawn, or of where it died), else the world spawn | A human belongs to a castle; cleared castles are ruins |
| `tp` (part B) | For a human `tp` lands on the ground (in water on the bottom; it floats up) | 30 m up kills a human |
| Weapons as data (part C) | New content kind `weapons` (`WeaponDef`: sword, spear, bow, crossbow); `HumanPlayerDef.weapons` lists what is carried; crossbow bolts are a new ability `bolt` | Rule 3: a new weapon is a file |
| Who decides a blow (part C) | `WeaponHand` (plain) per body; the body queues press / release / block / switch intents from its input edges; `WeaponService` applies them on the server's hand (the real one: hits, stamina) and, on a client, also on its own hand for the picture, sent by reliable RPC | Server-authoritative (rule 1) with an instant swing on the owner's screen; one rule class for both |
| Keys (part C) | Attack = the bite key (Mouse 1; hold to draw a bow), block = the claw key (Mouse 2, hold), new action `switch_weapon` (X) | The same mouse buttons fight for either body; one new rebindable action |
| Friends (part C) | A human player's blows and shots skip creatures of a castle (`Creature.castle`), every `HumanDef` and `SiegeDef`; dragons through `CombatService.hurt_by` with the player rules (`pvp` for player dragons) | Owner design: a human player is on the castles' side; Part E balances humans vs dragons |
| Network (part C) | `DragonState` of a human: `biting` = attack pose, `grip` = blocking, `breathing` = bow drawn, second flags byte bits 3–4 = weapon index; `PROTOCOL_VERSION` 24 | No new bytes: the record stays 31 bytes |
| Weapon not saved (part C) | Every life starts with the first weapon | Saving it would need the welcome message to set the client's predicted hand too |
| Views (part C) | `HumanBody` builds one `CreatureView` per carried weapon (its look with `weapon`, `shield`, `missile`, `attack_interval` set; id `<look>+<weapon>` for the mesh cache) and shows the held one | Reuses the garrison biped meshes and poses; four small views per human player are cheap |
| The ridden horse (part D) | While ridden a horse is no fauna creature: `RideService` removes it and the `HumanBody` carries it (`horse`, `horse_scale`, `horse_health`); getting off (or the rider dying) puts a new creature back where the body is (`Creature.tame`, its own group, its health) | One moving body, client-predicted like the rider; a horse synced as a fauna creature would trail its rider by the fauna delay (~2 m at a gallop) |
| Which horses (part D) | `FaunaDef.rideable` (horse) and tame: a castle's stable horse (taking it releases it from the stable for good, `GarrisonService.take`) or one a player left (`Creature.tame`). Tame animals take no fright at human players (`FaunaSim._sense`) | Owner: "tame horses"; a stable you could not walk up to would be useless |
| Use key (part D) | Getting on and off is the `dig` action (`E`) for a human; no new action | A human does not dig; one key less to learn and rebind |
| Riding numbers (part D) | Move keys trot at 0.45 of the horse's gallop (6.75 m/s), sprint gallops (15 m/s); accel 6 m/s²; the horse turns at its `turn_rate` and goes the way it faces; no jump; the rider spends no stamina (rests); deep water (over half the horse's height) is refused | A horse's walk (1.6 m/s) is a person's: riding at it is pointless. Horse stamina is left for later |
| Hits on a rider (part D) | `CombatService.hurt_body`: after a block, 70 % to the horse, 30 % to the rider; the horse at 0 dies (a corpse, XP to its killer) and the rider is thrown (`Vitals.fall_damage` at 0.75 × the riding speed: ~25 % health at a gallop) | The horse is the big target; losing it should hurt but not kill |
| Mounted weapons (part D) | `WeaponDef.use_on` (`both`/`foot`/`horse`): crossbow foot only, the new lance horse only; switching skips unusable ones. Blows from the saddle start at the rider's chest and reach `MountRules.REACH` farther. The lance is couched while the attack key is held and the server tests it every tick: one strike at ≥ 9 m/s of 30 × speed / gallop (the knights' numbers), then it comes up | Clicking at the moment of a 15 m/s pass would be guesswork; a couched lance is how the knights fight |
| Network (part D) | `DragonState` second flags byte: weapon in bits 3–5 (8 weapons), ridden kind in bits 6–7 (`RideRules.kind_index`); `clawing` = a couched lance; the owner learns its mount and the horse's health by `RideService.mounted`; `PROTOCOL_VERSION` 25 | Still 31 bytes; puppets draw the horse from the state |
| Saves (part D) | The human record gains an optional `"horse": {fauna, scale, health}`; no format bump | Absent means on foot, so old saves load as they are |
| Puppets' weapons (part D fix) | A client's puppet human now shows the states it receives (`shows_states` set in `spawn_human`) | Part C never set the flag: another client's human showed an idle hand |
| Dragons hurt humans (part E) | A dragon's bite (the nearest of animal, dragon or human to the teeth), claw, breath (cone) and shot (touch, splash) hit a human player as a ball (`HumanBody.hit_radius`: 0.45 m, mounted the horse's); `CombatService.human_targets`: an NPC or wild dragon always, a player's dragon only with `pvp` > 0. `hurt_body(target, amount, from, attacker)` applies the attacker's ratios, the block, the horse's share. Fire sets a human burning (`NetPlayer.effects`); slow and push are not applied to a human | One code path for every blow; a human body has no `StatusEffects` movement yet |
| Not targeted yet (part E) | Wild and NPC dragons' brains still pick only dragons and animals as foes: they hurt a human that stands in their blows but do not hunt one | Their fight AI (`NpcFight`, `FoeView`) is typed to dragons; humans vs dragons is about friends playing dragons |
| Human vs human (part E) | Human players' blows and shots never hit each other; castle shots never hit them | Humans are one side for now |
| XP for a human (part E) | `Experience` moved to `PlayerBody`. A human earns animal kills, dragon kills (`dragon_kill_xp`) and whole in-game days alive (`HumanBody.days`); no upgrades (the upgrade screen shows the level only). Its XP is kept through death (the day count restarts); saved in the human record (`xp`, `days`, optional). A dragon killing a human player gets a footman's kill XP (`LevelRules.human_player_kill_xp`). `PROTOCOL_VERSION` 26 (`player_xp` now reaches a human) | A soldier respawns as the same person; levels for humans give room for upgrades later |
| Balance (part E) | `BalanceTable.humans` (console `balance humans`) and targets in `test_balance_table`: a juvenile takes 4–8 full arrows and ≥ 5 strikes to kill a human; an adult ≥ 12 arrows (≥ 15 s) and kills a human in ≤ 3 strikes, ≤ 10 s of breath; a bolt ≥ 2 arrows. Bow arrow 10 → 8 | Owner: a human with a bow against a juvenile and an adult; a lone archer must not out-trade an adult |
| MP test (part E) | A third bot, BotH (`--body=human`), started by `run_mp_test.sh` when the server writes `out/mp_server/want_human`, so the dragon sections run as before | A late joiner tests the human spawn message too |
| Bite target by aim (after Phase 22, owner request) | A player's bite takes, of everything in reach of the teeth (animals, dragons, humans, items), the one nearest the aim dot: `CombatRules.aim_ray` rebuilds the screen-centre ray on the server from the look yaw and pitch and the camera's orbit point (`DragonCamera.DRAGON_HEIGHT` × size; the camera sits on that line), `aim_gap` is the angle off it less the body's size. Replaces "human, then dragon, then animal by nearness to the teeth; items only with no living target; loose parts before bodies". NPC bites unchanged | Owner: bite toward what the aim dot is on. No new network data: look yaw and pitch are already sent |

## Farms, roads and the human economy — plan (2026-11-19)

Owner request; Phases 23–28; umbrella note `docs/design/farms.md`. Owner choices: farms regrow a castle's garrison; every elemental attack damages every building; a dragon eats farm animals and ripe crops and raids the farm store; the economy (coin, trade, building, barracks) is a backlog outline for now.

| Topic | Decision | Why |
|---|---|---|
| Farm sites | 1–3 per castle (by style), 150–350 m from its middle, seeded from the castle id; castle-style checks (biome, height, bump test, clear of nests and lairs); worked out with the castle cell, never sent or saved | Inside the garrison's 600 m bubble, so the castle can come and fight; same pattern as `CastleSites` |
| Farm buildings | Code-built wooden segments with box collision and health, as castle segments; fields draped on the terrain in ~8 m plots | Reuses `CastleSegment`, `CastleWalls`, `CastleStrike`; no terrain edits |
| Building damage | New `AbilityDef.wood_ratio` beside `stone_ratio` (fire 2, frost 0.6, water 0.4, rock 1.5); every elemental ability must have both > 0 (checked) | Owner choice: every element hurts every building; rule 5 |
| Roads | Ribbon meshes over `TerrainShape` heights, not terrain edits; castle ↔ farms and castle ↔ 2 nearest castles within 4 km; A* on 8 m cells (slope cost, no deep water); cached, never saved or sent | Terrain generator and saves unchanged (`GENERATOR_VERSION` 1); deterministic on every machine |
| Farm animals | `FaunaDef`s (cow, pig, sheep, chicken; tame goat) in pens as counts per farm, `TameBrain`; produce as data (`produce`, `produce_every`, `produce_by`) | A creature costs 2–4 µs; the stable pattern already works |
| Crops | `CropDef` content; plot state per farm (stage, `stage_at`, watered) on the server; `FieldRules` advances off-screen from elapsed time and farmer count | A farm visited after days looks as worked as one watched; cheap |
| Farmers | `HumanDef` `farmer` + `FarmerBrain` job choice (harvest, water, animals, plough, sow) | Rule 4: job choice is a plain, tested rule |
| Goods and store | New content kind `goods` (`GoodDef`, optional food); `FarmStore` counts with a capacity; a dragon eats edible goods from a broken barn | The seed of the economy; trade comes later without changing the store |
| Castle regrowth | A castle with no soldiers but a farm with farmers is empty, not cleared; farms send a soldier a day; castle and all its farms empty = ruin for good. Replaces Phase 20's "every human dead = ruin" | Owner choice |
| Saves | New `farms.json` kind (differences only); `castles.json` migration empties the farms of castles already cleared | Rule 7; old worlds stay as they were |

## Phase 23 — Farm sites and buildings (2026-11-19)

| Decision | Choice | Why |
|---|---|---|
| Farm count (task 1) | `CastleDef.farms_min`/`farms_max` (castle 2–3, fort 1–2), drawn from the castle's cell hash | The castle style decides how farmed its land is; known before any `FarmDef` exists |
| Farm spots (task 1) | 7 rings × 28 spokes 150–350 m out; flattest first, ≥ 120 m apart, ≥ 120 m nearer its own castle than any other; no deep water on the straight way to the castle | Inside the garrison's 600 m bubble; the castle can run to it; neighbours' farms never mix |
| Farm yard (task 1) | 32 m square earth terrace behind a dry-stone wall, its top 0.2 m over the highest ground, up to 6 m tall on the low side | Seed 1's hills are steep: 4 m gave 4 farms round 21 castles, 6 m gives 28 (18 castles with one), 8 m looks like a fort |
| Farm styles (task 2) | New content kind `farms` (`FarmDef`): yard, buildings, pens (kind → heads, m² a head), plots, crop weights, farmers, health per building kind; animal and crop ids unchecked until Phases 25–26 | Rule 3; styles can be written before cows and crops exist |
| Farm yard layout (task 2) | Packed on a 1 m grid, each piece pulled to a yard corner or edge, 2 m paths between, a clear lane from the gate; buildings and fences are `CastleSegment`s | Corners leave the middle open (points part-way in left slivers); reusing segments gives Phase 27 health, hits and rubble for free |
| Field plots (task 2) | A grid of plots round the yard on the terrain (no terrace), 3 rings at most, gentle (≤ the style's slope), off the lane to the castle, nearer their own farm than any other; laid on first ask, never saved | Fields follow the land; each plot's index keys its crop state in Phase 26 |
| Farm meshes and layer (task 3) | One mesh per farm (terrace, ramp, post-and-rail fences, gabled roofs, well, plots draped on the terrain); `FarmLayer` like `CastleLayer` but solid within 400 m and drawn within 1200 m | Farms are small and many (~1.3 per castle); a nearer range keeps the draw cost down |
| Fence collision (task 3) | A fence collides as its whole box, though drawn as posts and rails | Pen animals (Phase 25) must not slip between rails; simple boxes keep collision cheap |
| No plants on farms (task 3) | `FloraScatter` skips yards (+2 m), gate ramps and plots, worked out on the main thread (`farms_for`) and passed by every flora user | Plants are known by index; every machine must skip the same ones |

## Phase 24 — Roads (2026-11-20)

| Decision | Choice | Why |
|---|---|---|
| Castle-to-castle roads (task 1) | Castles ≤ 4 km apart are joined when no third castle is nearer to both (relative neighbourhood graph), not "the two nearest" planned | Symmetric (a road is the same from either end) and needs only castles within 4 km of one end; every castle reaches its nearest; no road runs past a castle in between |
| Road ends (task 1) | 3 m past the foot of each gate ramp, straight out of the gate, on the ground; roads keyed "<a>|<b>" in string order | Both machines and both ends agree; the routing (task 2) starts off the ramps |
| Road routing (task 2) | Two passes: A* on 32 m cells (water and slope only) finds whether there is a way and a corridor (±2 cells); A* on 8 m cells inside it checks each step's midpoint too (banks and shores between cell centres), closes yards (4 m margin, none within 12 m of the road's own ends) and costs fields ×4; weighted A* (guess × 2.5); shortcuts taken when ≤ 1.05 × the cost they replace; two Chaikin passes; points every 6 m | One 8 m pass cost ~460 ms a road (worst 2.4 s), mostly roads that cross the sea searching their whole box; the coarse pass rejects those in ~50 ms. Seed 1 (5 × 5 cells): ~30 ms a road on average, farm roads 1–5 ms, long castle roads up to ~150 ms (over the 20 ms budget; one-off, cached, on a worker); roads 1.09 × the straight line |
| No bridges (task 2) | A castle road across water deeper than 0.5 m has no way (no road); seed 1: 9 of 35 roads near the centre, all across sea up to 70 m deep | Planned; bridges are a backlog idea |
| Plants on roads (task 3) | A plant on a road keeps its place in the cell's list with scale 0 (gone; readers skip it), instead of being dropped as on castles and farms | Plant indexes (PlantHarvest keys) must agree on every machine, but roads are routed on workers at different times on each; with the plant kept as a gap the indexes never depend on which roads are routed yet. The flora layer holds a cell until the roads that may cross it are routed; FloraFinder does not cache such a cell |
| Ribbons (task 3) | Resampled every 2 m, 8 cm over `TerrainShape` heights at each edge (as farm plots), a 0.5 m verge each side sinking 12 cm into the ground; castle roads 3.4 m gravel, farm tracks 2.6 m earth; pieces of 96 m drawn within 800 m × the view distance option, built nearest first one a frame (~0.7 ms each); no collision | Draped on the shape, a ribbon follows cross-slope; the sunk verge hides a floating edge; one piece a frame keeps fills off the frame budget |
| Roads over dug ground (task 3) | A 2 m step whose ground (middle or an edge) is inside a dug sphere grown by 0.3 m is left out; a dig rebuilds the pieces it reaches | The edit log is on every machine, so the hole shows the same everywhere; the terrain itself is not changed by roads |
| Following a road (task 4) | `RoadFollow` on the Creature (server only, not sent or saved): the road's drawn line from where it sets off; it aims 4 m along the line past the nearest point (searching from its last segment −1 to +8, so a hairpin is not cut), walks straight onto the line first when over 6 m off it (out by its castle's gate via `HumanBrain.route`), and at the end makes that its home. `HumanDef.road_speed` 1.2 × walk or run while within the half width + 0.5 m; a rider walks × 1.2 or canters (as a raid). A dragon in sight is fought first, then the trip goes on; on a road the leash is round where it is, not its home | Phase 27 (farm alarm, sallies, farmers to the castle) needs people on roads; a plain rule on a polyline unit-tests headless and costs one nearest-segment search a think. Nobody is sent yet but by the console (`road walk`) |
| Human player on roads (task 4) | No road speed for a human player yet | Movement is client-predicted; both sides would need the road check in `HumanMotion` and the server's sanity check. Backlog |

## Phase 25 — Farm animals (2026-11-21)

- **Game-scale livestock masses.** Cow 90 kg, pig 70, sheep 45, chicken 2 at scale 1 (an adult carries 120 kg, earth 180): any adult can carry off any farm cow (scale 0.9–1.1: up to 120 kg; 110 kg left a third of the cows too heavy), as the play-test asks; a horse (350 kg) stays too heavy. Real masses would put every farm animal but chickens and sheep out of reach.
- **Farm animals have no habitats.** They exist only in farm pens; the registry reports a fauna with no habitats that no farm keeps, and a pen of something that is not a grazer or prey. The tame goat is the wild `goat` in a pen.
- **Bird body** for chickens: two hips (the quadruped leg swing alternates them) and two wing meshes the view flaps while it runs; no flight.
- **Meat foods came with the content** (task 1, not task 3): the registry needs `meat_food` to exist. Kill XP is the mass rule as for every animal (no livestock factor).
- **`PenBrain`, not `TameBrain`, for pens** (task 2): a pen has no walls inside, so runs are straight; a pen is one herd for alarms whatever the kind's `herd` flag (`FaunaSim._sense`). Chickens (prey) keep re-picking one of the 4 farthest spots: they scatter instead of piling into a corner.
- **Farm ground is a height grid** (task 2): each yard is rasterised once (0.25 m cells; fences grown 0.2 m each side so a running animal's 0.6 m step cannot pass one) and rebuilt when `FarmSite.broken_version` moves. A per-segment box test per sample would cost ~20 µs for every pen animal each step.
- **Strays leave the farm for good** (task 2): out of its pen by 1 m and not held, a pen animal is struck off and becomes a wild animal of its spawner cell (removed if that cell is not active), as a stable horse whose rider died. No walking back in through the gate: farmers (Phase 26) do not round animals up yet.
- **`Scenario.wants_farms()`** (off by default) switches pen animals on, as `wants_fauna` does garrisons, so scenarios near farms are not disturbed.
- **Produce is worked out, not ticked** (task 3): a pen's `[stock, at]` plus heads × hours / `produce_hours`, capped at heads × `produce_max`; a pen with no record is full. Nothing runs for farms nobody is near, and a farm visited after days is as full as it would be. Goods ids (`milk`, `eggs`, `wool`) are plain names until `GoodDef` (Phase 27). Eggs are not drawn or edible yet (Phase 26 farmers gather them; Phase 27 makes them goods).
- **`farms.json`** (task 4): a new save kind (format 1), only farms that differ from the seed (`{"pens", "produce"}`); a save without it has every farm untouched. Records not yet looked at are kept as they are and saved again.
- **Farm state record** (task 4, `PROTOCOL_VERSION` 27): `EntitySync.farm_record` ([id, {"pens", "produce"}, version]) for farms within castle range (1.5 km), checked once a second, sent when `FarmHerds.version` moved; a client's `farm animals` / `farm produce` read it (`FarmCommands.told`). Nothing draws from it yet (eggs, Phase 26/27).
- **A raid's "struck down" counts only the killing bite** (task 4): two raiders biting the same egg in one sim step both saw it dead and counted it twice, failing the mp test's raid check once. Fixed in `FaunaService` (the dragon was alive before the bite).

## Phase 26 — Crops and farmers (2026-11-21)

- **Harvest, a dragon's meal and spoiling leave stubble** (refines umbrella decision 6, which said "ploughed"): every cycle has all four farmer jobs (plough, sow, water, harvest), and stubble keeps its crop's look until ploughed.
- **A watered stage times its growth from the watering:** the plot's `at` moves to the watering hour, so "not watered: it waits" needs no second clock.
- **Off-screen work is event by event** (`FieldRules.advance`): each job is done `JOB_HOURS` × max(1, plots / (farmers × 4)) after it fell due, moved to the next 6:00 if that is at night (farmers work 6:00–20:00). Working it out in one go or in many small steps gives the same plot (tested), so the server can advance a farm whenever it likes. Gaps over 30 days are worked out over their last 30 days only.
- **Untouched farms are not saved:** a farm's fields are a function of the seed, the clock and its farmer count until a farmer, a dragon or a command changes a plot (`FarmWork.touched`); clients can work out far farms the same way before their record comes.
- **Crop, food and (Phase 27) good share ids** (`wheat` is a crop, a food and a good): content kinds have their own id spaces.
- **One farm record, two services** (task 2): `FarmAnimalService` (pens, produce) and `FarmWorkService` (plots, farmers, barn) each own their keys of a farm's `farms.json` record and of its state record (`EntitySync.farm_record`, version = the sum of both; `PROTOCOL_VERSION` 28). `farms.json` format 2 only adds optional keys.
- **Clients draw far fields from the seed** (task 2): before a farm's record comes (or beyond the 1.5 km sync range), a client works the fields out from the seed and its clock, which matches the server for an untouched farm.
- **Farmers hide in the house** (task 3): near the yard a farmer runs indoors from a dragon and the farm keeps its farmers in for 0.6 in-game hours (`FarmWork.hide_until`), rather than running loose round a fenced yard where it gets pinned in corners; farther out it runs away. Phase 28's alarm builds on this.
- **Off-screen work starts when the farmers go in** (task 3): `FieldRules.advance` takes `not_before` (`FarmWork.live_at`), so jobs left undone by live farmers are not back-dated; without it a day's left-over jobs happened in one update at nightfall.
- **`Creature.State.WORK`** (task 3) is a new synced state (one byte, appended), drawn by `BipedPose.work`.
- **Fields before farmers** (task 4): `FarmWorkService.update` works a farm's fields out before it spawns farmers, so the time they were away is never skipped.
- **A field is food under the mouth** (task 4): eating checks for a plot under the mouth (≤ 2.5 m over its ground) after loose food and before wild plants; ripe gives the crop's portions, growing half.

## Phase 27 — Farm store and broken farms (2026-11-22)

Design: `docs/design/farms.md`, "Phase 27".

- **Goods are a content kind** (`content/goods`, `GoodDef`): a good names the food a dragon gets and the portions a unit gives (a crop's good: plot portions / yield, so the harvest feeds as much as the field did). Crops' `yield_good` and animals' `produce` must be goods (registry).
- **The store counts float units, capped, waste over the cap:** a dragon eats a unit a bite at a time, so units are floats; a full store turns goods away (the harvest is lost, the plot still goes to stubble), so off-screen farms cannot grow a store without end before Phase 28 moves goods out.
- **The barn tally became the store** (`farms.json` format 3: `barn` → `store`; `PROTOCOL_VERSION` 29).
- **Wood ratios** (`AbilityDef.wood_ratio`): fire 2, frost 0.8, water 1, rock spit and catapult stone 1.5, arrows and bolts 0. Frost and water raised from the umbrella's 0.6 / 0.4 so the play-test's "freeze or wash a barn" takes under a minute or two, not three.
- **Every elemental attack hurts every building, checked:** the registry refuses a dragon's or siege engine's damaging ability with a 0 `stone_ratio` or `wood_ratio`.
- **Farm damage reuses `CastleWalls`** per farm (`FarmBuildingService`, `Session.farm_buildings`); a broken segment is a charred heap that is drawn but not solid (a dragon walks into a burnt barn; a castle's rubble is solid to stand on).
- **The farm record carries `walls`** (version = herds + work + walls); no second protocol bump in the same phase.
- **Who gets at a store:** anywhere in a broken barn; through the door of a standing one only for a dragon whose back is under 2 m (hatchlings and juveniles). An adult must break the barn. Only dragons raid; a human player's trade comes with the economy.
- **A broken house hides nobody:** farmers run off over the fields instead.

## Phase 28 — Defending farms, travel and regrowth (2026-11-22)

Design: `docs/design/farms.md`, "Phase 28".

- **A sally is a raid party with a negative id** (task 1): `GarrisonService.send_raid` sends both; positive ids are raids on nests (they take on only their targets), negative ids are sallies (they fight any dragon they see round the farm). No second party system.
- **The farm alarm comes from fleeing** (task 1): a farmer or pen animal of a farm in `FLEE` with a dragon within 80 m raises it (a `farm_alarm` event, at most once per 5 s a farm). A hatchling the farmers poke at raises none.
- **A sally's calm clock starts at the farm** (task 1): a dragon gone before the sally gets there still brings it all the way (then 20 s calm), so the player sees the castle answer; a sally that never gets there turns after 5 minutes.
- **Farmers who run to the castle are folded there** as hiding ones are (`INDOORS`, the farm's `hide_until`), and come out at the house door later; no refugees are kept at the castle.
- **Loads are whole units, the most-held goods first, by weight** (task 2): up to 60 kg at 10:00 and 15:00 when the store holds 10 units; the castle store is a `FarmStore` (the same class) so the economy can trade from both later.
- **The first look at a farm sets its last load to now** (task 2): an untouched farm is worked out from the seed on every look, so loads before the first look are never worked out (no double shipping after a restart, and the castle store does not jump on a first visit). Off-screen loads go at most 10 days back.
- **A load on the road is delivered when folded, lost when killed** (task 2): a dragon that wants the goods kills the carter on the road; the load is not dropped as food (the castle store is not edible yet).
- **No save-format bumps for task 2:** `"carried"` (farms.json) and `"store"` (castles.json) are optional keys read when present.
- **Empty is not cleared** (task 3): `CastleGarrison.is_cleared()` is the saved flag only; a castle with no human left but a farmer on any farm is `is_empty()` (no raids, no sallies, keeps its horses, gets recruits). Without farms (tests, or none found) the last soldier still clears it at once. `castle clear` (console) kills the farms' farmers too, so it still makes a ruin.
- **Recruits are not garrison members until they arrive** (task 3): walking ones live in `GarrisonService.recruits` (party id `RECRUIT`, marching home by `HumanBrain._raid` at a walk, not fighting), counted on arrival or when folded; killed, nothing is gained. Riders and knights wait until the castle has a group of 4 (counting recruits on the way).
- **Farm regrowth keys are `"farmer_regrow"` and `"pen_regrow"`** (task 3, not `"regrow"` as planned): FarmWork and FarmHerds share one farms.json record per farm. Optional keys, no farms.json bump; castles.json goes to format 4 (cleared castles get `"farms_emptied"`, their farms' farmers struck off once on load).
- **Balance kept as planned** (task 4): sally 4 (fort) / 6 (castle), the size of a raid on a level-4 / level-12 dragon's nest; one recruit a day per farm with ≥ 2 farmers. An empty fort with two farms is full again in ~3.5 days (one farm ~5; `test_an_empty_fort_refills_in_days`), close to the ~3 planned; no new numbers.
- **A recruit of a castle that lost its men is broken** (task 4, found by `castle_refill`): it runs from a dragon in sight (its castle's losses count as its group's), then walks on; a dragon sitting by the farm road keeps recruits from getting through. Kept: guarding the road is a way to starve a castle.
- **A farmer running for the road takes it within 3 m of the ramp's foot** (task 4, `FarmerBrain.ROAD_FOOT`; found by `farm_defence`): a sally standing guard on the foot blocked the last waypoint for good.

## Phase 29 — Coin, prices and castle food (2026-11-22)

Design: `docs/design/economy.md` (umbrella for Phases 29–32), "Phase 29".

| Topic | Decision | Why |
|---|---|---|
| Coin | A purse (`FarmStore.coin`, whole coins) on every farm and castle store, not a good | A coin good would fill barns, weigh down loads and be eaten by dragons |
| Coin flow | Conserved: castles pay farms for loads, farms pay their castle rent; coin enters only from start purses (and from Phase 30 the player) | Prices stay meaningful over many days; no inflation to tune |
| Prices | Worked out, never stored: base × `sqrt((want + 1) / (held + 1))` clamped 0.5..2, a 20 % spread between buying and selling | Every machine gets the same price from the store record; cheap |
| Castle food | One need in food value; soldiers eat once an in-game hour from the castle store; `fed` eases over a day; a hungry castle regrows and levies at down to 0.25 × speed (a ratio) | Makes the farms matter for war (outline item 3); rule 5 |
| Phase order | 29 coin, prices and castle food; 30 trade; 31 building; 32 barracks | A trade screen needs prices; castle food needs no new screen |
| Castle food want | A castle's food want (prices) is its **full** garrison's need × 3 days, not the survivors' | An emptied castle still stocks up for the recruits to come; prices do not crash when soldiers die |
| Rent (task 3) | **Changed from the plan:** farm 10, dairy 9, grain 12 coin a day (planned 25 / 25 / 30), paid at 18:00 | Measured (`test_rent`): a farm's fields off-screen earn ~10 / 9 / 12 a day at a fed fort and ~27 at a hungry one; the planned rent would have drained every farm. Now a fed castle's farms break even and a hungry castle's grow rich (the plan's aim) |
| Paid loads (task 3) | The castle buys each load at its sell price, priced before the load goes in, while its purse lasts; the rest goes in unpaid (a levy in kind); units a full store turns away are not paid | The lord takes what he cannot pay for; no coin is made |
| Castle start stock | 3 days of the full garrison's need in its farms' crops; the store is saved only once its goods changed (`FarmStore.touched`) | A castle is not hungry on first look; an eaten-empty store stays empty after a restart |
| Rations (task 4) | **Changed from the plan:** footmen, archers and riders eat 6 food a day, knights and horse archers 7 (planned 10 / 12); a fort eats 73 a day, a stone castle 136 | Measured (`test_economy_balance`): a farm's fields off-screen bring ~75–85 food a day, so at 10 / 12 a fort with one farm sat at fed ~0.5 (the plan wanted ≥ 0.9). Now one farm feeds a fort, a stone castle needs two of its 2–3, and a fort without farms starves on day 4 |
| Glutted castles (task 4) | Kept: a castle with more farms than it needs fills its store, pays the glut price (0.5 ×), and its farms spend their purses on rent (a fort with two farms, a castle with three: farms near 0 coin after 20 days) | Coin stays conserved and every purse in 0..5 × its start; carts that stay home when the castle is full, or rent from sales, are Phase 30 choices once players trade with farms |
| Castle record (task 4) | The castle record (`EntitySync`) carries an economy part: store goods, purse, fed and food want, with its own version (`FarmStore.version` + `CastleFood.version`); the farm record always carries its purse | Clients work out the server's prices (decision 3 of the economy note) for Phase 30's trade screen; sent at most once a second, and the store changes once an in-game hour from eating |

## Phase 30 — Ancient trees (2026-11-23)

Design: `docs/design/ancient_trees.md`. Owner put this phase in before trade; the economy phases moved to 31–33 (older entries above still say 30–32).

Spike (`spikes/ancient_tree.gd`, `tools/run_scenario.sh spikes/ancient_tree [--trees=10] [--cells=128] [--mode=1]`): a test tree (trunk 11→6.5 m, crotch at 138 m, 5 branches 48 m long, leaf masses), 10 copies 450 m apart.

- **`VoxelModifierMesh` works with our `VoxelLodTerrain`** (full-load mode, Transvoxel, 7 LODs): the tree is in the voxels at every LOD, collides (a ray lands on the crotch at 138–140 m), and a `DigOp` inside the trunk opens air.
- **Voxels against the analytic skeleton SDF:** mean error 0.75 m (worst 3 m) at 128 cells, accurate partitioned bake; 1.1 m at 96 cells, 1.7 m at 64.
- **Bake time:** 9.1 s at 128 cells (accurate partitioned), 8.7 s (approx interp), 3.8 s at 96, 1.2 s at 64. Flood-fill bake (0.6 s) gives wrong signs where parts overlap (mean error 2–3 m, trunk hollow): not usable.
- **Frame cost:** none measurable: headless median 6.9 ms with or without 10 trees; rendered median 16.7 ms (vsync) with 4 trees in view.
- Looks: the shader already paints it (cliff colour on the trunk, ground colour on branch tops); bark and leaf colours come in task 3.

| Topic | Decision | Why |
|---|---|---|
| Tree as terrain | `VoxelModifierMesh` (add) per tree, from a `VoxelMeshSDF` baked from the skeleton mesh; analytic skeleton SDF mirrored in `terrain_sdf` | Owner's idea; LOD, collision, arrows, nest survey and digging come free; the spike passed |
| Bake | Accurate partitioned, 128 cells, once per def on a worker thread, cached in `user://cache/ancient_trees/` | ~1 m match needs it; 9 s × 7 defs is too long to do at every start |
| Crown height | Crown floor ≥ 135 m, checked against the arrows' highest reach + 5 m by a unit test | Owner: truly out of range (NPC arrow ≈ 105 m, player bow ≈ 129 m straight up) |
| Rarity | ~1 km grid, biome chance ~0.25 | Uncommon: usually one within 1–2 km of a biome, rarely two in a view |
| Crossbow (task 2, owner confirmed 2026-11-23) | The human player's crossbow (bolt 70 m/s, 4 s flight, ≈ 205 m straight up) may reach a crown; every other missile (archers ≈ 105 m, bow ≈ 125 m, catapult ≈ 77 m) may not | A crown over 210 m would make the trees absurd; a slow, foot-only, reloading weapon plus climbing is a fair human answer to a tree nest. `test_ancient_tree_reach` lists it in `EXEMPT` |
| Sites (task 2) | 1024 m cells, one roll a cell against the biome's chance (0.2–0.3), first of 3 × 3 spots that passes; 650 m from castles, 250 m from nest sites, 150 m from lairs; not kept clear of players' saved nests | Seed-only, so every machine agrees; measured one tree per ~8 km² on seed 1 |
| Terrain union (task 2) | `World.terrain_sdf` is `min(TerrainShape.sdf_at, AncientTreeSites.sdf)`; `TerrainShape` itself and the voxel graph stay tree-free | The graph parity test stays as it is; the voxels get the trees from modifiers in task 3 |
| Modifiers in and out (task 3) | A tree is in the voxels while a terrain viewer is within its view distance + the biggest reach, out 600 m past that; on every machine, headless servers too | Servers need the trees solid round players (collision); few trees are ever in at once (rare); clients see them as far as the terrain goes |
| Digs wait for trees (task 3) | `TerrainEdits.gate`: an op within a tree's reach + 40 m waits until the tree is in the voxels | An edited voxel block keeps its data in full-load mode; a modifier added after the dig would not show in that block |
| Tree paint (task 3) | Three extra 256² world-map textures (leaf + mask, bark + leafiness, all-leaf and ground heights); leaf on up-facing faces, out past the crown floor and over the top-leaf height, bark elsewhere | No voxel material channel (same reason as the terrain colour, Phase 1); flat colours from far as the owner asked |
| Bake mode (task 3) | `bake_async` on the voxel add-on's threads; the cache in `user://cache/ancient_trees/` | A kind bakes in 2–9 s once per machine and numbers; the game goes on meanwhile (digs near it wait) |
| Tree nests (task 4) | In a crown, every kind's shelter and depth needs count as met (one "Shelter" line, 100 %); land, warmth and water still count | Owner: every dragon type may nest there; the tree is the shelter |
| Raised floors for NPCs (task 4) | `CreatureTerrain.sample_near(x, z, y)`, traced on the tree's SDF; NPC dragons stand and land with it; walking off a floor over 3 m drop is flight, not a snap | NPC dragons have no physics; the mate, eggs and young must stay in a tree nest |
| Climbing (task 5a) | A human crawls over the tree's wood (`ClimbRules`, `DragonMode.CLING`), held to it by the SDF's gradient; round the trunk's top it **hauls up** straight through the branches to the crown floor, collision off, the server allowing it inside the wood there only | Crawling over the branch tangle stuck in concave corners; one simple, slow way up is what play needs |
| Climb speed (task 5a) | 0.7 m/s on every kind (measured 0.6 m/s): ~4 minutes to the crown; the server refuses a climber rising over the fastest kind's speed + 0.6 m/s | Owner: humans climb, but slowly |
| Raiders climb (task 5b) | Melee raiders whose goal is in a crown climb straight up the trunk at the tree's climb speed and come out on the crown floor; archers stay below; any number at once; off-screen a tree nest's mate counts `TREE_EDGE` = 2 × more | Owner: humans can climb, slowly; the long climb is the defence, and a mate holds a tree nest against twice the party it would on the ground |
| `dragon_above` (task 5b) | Measured from the higher of the ground and the human | A raider up the tree with the dragon must not take it for a high flyer |
| Rarity (task 6) | Site rules eased (ground ≥ 1 m over the sea, bump ≤ 14 m); chances per biome tuned so every biome has about one tree per 4–7 km² (snow 0.1 … volcanic and coast 0.7) | The first numbers gave snow and swamp one per 2.5 km² and the coast and volcanic highlands almost none |
| Climb speed (task 6) | Kept at 0.7 m/s (about 4 minutes to a crown, measured) | Slow enough that a tree nest is a real refuge, short enough to be playable; the owner's play-test decides |

| Bake and hidden surfaces (task 6) | Tree parts end at least half the crown floor's thickness inside the outer surface (the trunk's top in the floor's middle; shape VERSION 2) | The accurate bake signs a cell by its nearest triangle, so a hidden part's surface just under the floor turned floor cells "outside" and sank the voxel floor by up to 3.4 m at some placements (full check, after the new sites); now ~1.3 m everywhere, within `in_crown`'s 2 m |

## First-person view (owner request 2026-11-24)

| Decision | Choice | Why |
|---|---|---|
| Entering | One wheel step in past the closest orbit; wheel out leaves | Owner: "zooming in all the way" |
| Same controls | The look yaw/pitch sent to the dragon mean the same as in third person; only the view and its yaw limit change | Owner: everything else works the same (flight steering, aim, bite, dig, server aim ray untouched) |
| Yaw limit | The head's reach (`LOOK_YAW_MAX` 1.9 rad); looking further than `LOOK_GIVE_UP` (backing up) shows straight ahead; the look is held still while S is held | Owner: look round as far as the head turns; holding the look while backing stops the body chasing it round |
| Pitch | The third-person limits, not the head's 0.8 rad | The look pitch steers a forward flight up to a straight-down dive (`NOSE_FULL_DOWN` 1.0) |
| Grown trees (Phase 30b, spike) | Ancient trees are grown as skeletons (pipe-model radii, golden-angle forks, smooth-union segments) and written straight into a `VoxelMeshSDF` grid (`_set_data`), no mesh bake; the server samples the same grid; leafless | The owner wants natural trees and accepts no leaves; the mesh bake of overlapping parts made gaps and sank floors; a written grid matches the voxels to 0.16 m and costs no frame time (fill 0.7–1.3 s per kind, once) |
| Grid layout (Phase 30b, spike) | Sample i sits at `min_pos + i * (max_pos - min_pos) / res`; y fastest, then x, then z | Measured with a slab in the terrain; the add-on's own bake writes cell centres, which put baked trees half a cell low |
| Tree shape for the server (Phase 30b task 2) | The server works the smooth union of the grown parts out per call (parts bucketed by 8 m boxes, ~3 µs) instead of sampling the grid; the grid is filled from the same function at its points | No grid needs to exist for server checks (headless tests, startup); the voxels and the server agree exactly at grid points and within trilinear error between them |
| Crown floor measured (Phase 30b task 2) | The crown floor is traced from the shape, 2 m off the axis between two limbs; `crown_height` sets the crotch's top and the trunk stops a fork's radius under the fork | A capsule's ball end of a 10–16 m fork radius would bulge through the crotch; measuring keeps the nest floor, reach test and spots true to the voxels |
| Tree paint (Phase 30b task 3) | Bark on the whole tree, moss in the kind's `leaf_color` only on near-flat upper faces; thinnest wood 2.5 m | Leafless trees: the leaf zones by height and distance had nothing left to paint; full-strength moss on every upward face turned whole limbs green; 2 m tips broke into floating bits far off |

## Owner requests 2026-11-24 (big cats, hunger, level 100, toughness size)

| Decision | Choice | Why |
|---|---|---|
| Big cats as allies | Leopards, snow leopards, black panthers never hunt or flee dragons and go for any creature or human player that hurt a dragon in the last 30 s within 60 m; dragon-on-dragon fights are not their business | Owner: "attack anyone that attacks a dragon"; a cat that joins dragon fights would side with both |
| Cats can be hunted | A dragon may still kill and eat one | Owner asked only that they defend dragons; kept it a survival game |
| Animals fill less | Every animal's `meat` × 0.35 (deer 60 → 21, horse 140 → 49, rabbit 8 → 3); human bodies, farm goods and dragon corpses unchanged | Owner: "fill you much less so that you must hunt more"; content numbers, no new code |
| XP from more hunting | Kept `xp_per_kg`: a hunting adult now earns ~207 XP a day (was ~95), level 10 ~3 days after the adult day | More kills a day is the point of the change, and level 100 needs far more XP |
| Level 100 | `max_level` 100 on the same curve (59 102 XP, ~280 in-game days for a hunting adult) | Early levels stay as tuned; owner confirmed 2026-11-24: keep the curve |
| Upgrade tiers | `max_rank` is one tier of 5 pips; 20 tiers (100 ranks); each tier's ranks give 0.6 × the tier before's | Owner: all points into one skill, pips change colour per tier; diminishing returns keep 99 points of lean body or tough hide from breaking the game |
| Tough hide size | New `size` upgrade group (lengths, reaches, model, like a stage's size); Tough hide +3 % a rank (×1.15 at five ranks, ~×1.37 with every point); speeds and kill XP unchanged | Owner: "leveling Toughness should also increase the dragon's size"; a bigger body is a bigger target too, so it is not free |
| Ranks to every peer | `dragon_ranks` RPC (protocol 30) rather than a size number | One message serves any future upgrade others must see |
| Tiers never top out | A rank of tier t counts 1 / (1 + 0.25 t) first-tier ranks (unbounded, slower each tier); lowering groups divide after the first tier instead of hitting the 0.1 floor | Owner play-test: with 0.6 × per tier a perk stopped growing while points still went in |

## Owner request 2026-11-25: dropped things fall

| Decision | Choice | Why |
|---|---|---|
| Simple arc, not rigid bodies | A ballistic arc traced once at release (`FallRules`), not `RigidBody3D` | Server-authoritative (rule 1); no voxel collision cost; one network update per fall |
| Gravity | 22 m/s² (the dragons' `gravity`) | Matches how the game's flight feels; 9.8 looked floaty next to the dragons |
| Keeps the carrier's speed | Yes, sideways capped at 30 m/s | A dive's speed would fling things across a valley |
| Fall damage to dropped creatures | `CastleStrike.fall_damage` (as off a wall), credited to the dragon | Owner accepted it as a new tactic; same rule as castle walls |
| Catching | Falling items can be bitten again; falling creatures cannot (out of play while falling) | Items were free; creatures would need the held-state rules opened up |
| Protocol | 31 (item record carries the fall) | Older clients would draw no fall |

## Owner request 2026-11-26: the dragon runs like a cat

| Decision | Choice | Why |
|---|---|---|
| Which gaits | Both: a cat's lateral walk and a rotary gallop, blended between walking and running speed (was a trot at every speed) | Owner chose walk and run |
| How strong | Mild, like a house cat: back bend ±0.06 rad, rock ±0.05 rad, feet down 38 % of a galloping stride | Owner chose house cat over cheetah; the dragon should look heavy |
| No new bones | The back bends with the existing `chest` bone; the body mesh is lofted between hips and chest, so it bends smoothly | No rig or mesh change; the fore legs and neck undo the chest's bend |
| One source for the gait | `DragonGait` (plain rules) gives the offsets, stance share and stride rate to the animator and the footstep sounds | Footsteps (now four a stride) land when the drawn feet do |
| Head nod | The head nods in step with the fore feet landing: ±0.07 rad walking (twice a stride), ±0.16 rad galloping (once), passed down the neck with a small lag; the body's rock and the back's bend stay cancelled so the nod is the only head motion | Owner: "give the dragon's head more weight", more when running; the camera in first-person view rides on the head and so nods a little too |
| Walk by foot targets | Walking legs reach planted foot targets with two-bone IK (feet stay put, roll onto the toes, curl in the swing); the gallop keeps its swing from the hip; the two blend by the run amount | Play-test: the walk looked stiff. The stance covered ~3 m of ground while the swinging leg covered ~1.1 m, so the feet slid, and a rigid swinging leg lifted its foot 13 cm at each end. The owner liked the gallop, so it stays |
| Quicker walking steps | Walking stride ~2 leg lengths (1.7 strides/s at 5 m/s, was 1.0), stance share 0.58 | A planted foot can only stay put over about one leg length of ground |

## Owner requests 2026-11-26: big cats, hunt sense, home marker

| Decision | Choice | Why |
|---|---|---|
| Cat limbs | Cats get their own jointed legs (hip inside the torso, a knee) and a two-part tail rooted in the rump; other animals unchanged | The legs and tail were not joined to the body; a knee lets a cat fold its paw in the swing |
| Cat motion | `CatPose` reuses `DragonGait`'s cat walk and gallop timings; poses only (11 transforms a cat a frame), from the speed already sent; climbing seen from the view's rise rate | "Like real cats without a high performance cost": no new network data, no bones or skinning |
| Hunt sense marks | The HUD chevrons over lit things are removed; the glow alone shows them | Owner request |
| Home marker | Only a green translucent circle, shown at every distance (no hiding near the nest), on the nest or the screen's edge; no diamond, arrow, distance or raid sign; the option stays | Owner: "only a green translucent circle at all times, visible"; the raid's horn and HUD line still warn |
| Hunt sense as a charge | H while on stops it; the sense drains while on and refills at hunt_seconds / hunt_cooldown (full in 20 s) from what was left; may start at a quarter, lasts what is charged; protocol 32 (stop RPC) | Owner: "stop the ability by pressing H again and the remaining amount then starts recharging slowly"; a quarter minimum stops 0.1 s flickers |
| Which cats climb | All three big cats (`climbs_trees`); 2.5–3 m/s | Real leopards, snow leopards and panthers all climb; fast enough that an ancient tree takes under a minute (the tree's own 0.7 m/s is the humans') |
| Why a cat climbs | Rests up a tree now and then (30 % of idle choices with a tree near), and follows a foe up an ancient tree | Owner: "able to climb trees, even the ancient trees"; resting is what leopards do in trees |
| Perch up a plain tree | 0.25 m into the crown by the trunk, standing | Plain trees have no branch shapes; among the leaves it reads as on a branch, a perch under the crown floated in the air |
| Climbing stays server-side | No new network data; the view infers a climb from the rise rate | Rule 1; performance |
| All quadrupeds' legs | The cats' fix in the shared quadruped mesh: hips inside the torso, leg tops into it, tails rooted in the rump; still one stiff leg per hip (no knee) for the others | Owner saw the deer's gap; every kind but the sheep had it. Knees only where the animation uses them (cats) |

## Owner request 2026-11-27: wildfire

| Decision | Choice | Why |
|---|---|---|
| What catches | Ground where a fire breath hits (cone middle, else its lower edge) and flammable plants in the cone; trees pass it on to plants within `2 + 2 × scale` m | "Fire spawns where the ability hits" and spreads tree to tree; a level breath at a tree should still scorch the ground |
| Flammability as data | `FloraDef.flammability` and `burn_seconds`; rocks 0 | Rule 3: new plants choose how they burn without code |
| Limit | A blaze (one dragon's live fires) lights at most 40 plants; 300 fires at once; console `fire max/limit/spread/burn` | Owner: limited, but settable for testing. Per-blaze, so one dragon cannot burn the whole map, but two can each start one |
| Damage | 12/s while touching, then burning 4/s for 3 s; to animals, humans, dragons (at the feet), human players, corpses (cooked), farm timber | "Damage anything touching it ... destroy things and people"; breath does 20/s, so standing in fire is worse than a graze, less than a breath |
| Fire dragons | `DragonDef.fire_resist` 0.8 against wildfire only | A fire dragon must be able to walk out of its own forest fire; breath PvP stays as it was |
| Credit | The blaze's starter: its kills, PvP rules (off: a player's fire spares other players); the starter itself is hurt as by the world | Same rules as the breath; no griefing round PvP off |
| Burnt plants | Gone 30 min (charred trunk for trees), then grow back; not saved, like eaten plants | No save change (rule 7); a forest that never returns would empty the world |
| Water | Water jet in its cone, watering shots where they land, put fires out | Gives the water dragon a counter; cheap (fires are few) |
| Performance | Neighbours found once per fire; spatial hash for contact; one MultiMesh per kind of visual with shader-driven flicker; sends only on change within 800 m | Owner: "the most efficient way to manage the behaviour and visuals" |
| Protocol | 33 (`fire_sync` RPC) | New RPC |
| Fire light at night | Pool of 8 shadowless OmniLights on the clusters nearest the camera (fires within 10 m share one), energy by darkness, off by day; client only | Owner: fire lights the dark; a light per fire would cost hundreds of lights |

## Owner request 2026-11-27: black lines on the terrain

| Decision | Choice | Why |
|---|---|---|
| Transition strips | The terrain shader's `get_transvoxel_position` is the add-on's own (Voxel Tools 1.7): a transition-strip vertex whose side has no lower-detail neighbour is moved to the origin, so the strip is degenerate | Since 1.7 the strips are in the block's mesh; ours kept the pre-1.7 function, so unused strips poked through the ground along 32 m block borders (seen through them: the hill's inside, dark dashes). Found with a cull-off test view: 50–140 see-through pixels a view before, 0 after |
| `edge_clamp_margin` | 0 (add-on default 0.02) | The margin snaps vertices near voxel corners; on gentle slopes this leaves one-pixel folded faces that take the cliff colour and face away from the sun: rows of dark dots. Dots counted on four views: 210 at 0.02, 67 at 0 (the rest plant edges), 320 at 0.1. Not shadows, normals or rounding (tested each) |
| Cost | None measured | `flythrough` with renderer: 1.49 → 1.50 ms average, p99 5.95 → 6.11 ms (noise); same triangle count, unused strips now rasterize nothing |

## Owner request 2026-11-27: the wiki in the game

| Decision | Choice | Why |
|---|---|---|
| Source | The game reads `docs/wiki/*.md` at run time and draws it itself (`WikiMarkdown` to BBCode) | One wiki: the in-game pages are the repository's pages, generated tables included; no copy or build step to forget |
| Release build | `include_filter = docs/wiki/*.md`; the other docs are excluded by name instead of `docs/*` | Godot exports only resources unless included; a `docs/*` exclude would also drop the wiki (about 120 kB) |
| Where | *Wiki* in the pause menu, a screen of its own over the game (contents and search left, page right) | Owner request; the pause menu already stops the game in singleplayer |
| Links | Wiki pages and headings open in the screen; anything else (web, other docs) does nothing | Players have no repository files; the wiki has no web links today |

## Phase 31 (2026-11-28): dragon kin

Owner request 2026-11-28 (design `docs/design/kin.md`).

| Topic | Decision | Reason |
|---|---|---|
| Phase number | Dragon kin is Phase 31; trade, building, barracks move to 32–34 | Owner wanted it next, as with ancient trees |
| Cross-breeding | Any two grown dragons court and pair; only the stage check stays (`CourtshipRules.can_court`) | Owner request |
| Hybrids | A dragon has one body species plus one or two elements; hybrids are `content/hybrids/` entries, not species | Keeps start menu, seeded nests, territories, mothers unchanged; new pairs are data |
| Hybrid set | fire+water Steam, fire+earth Magma, fire+ice Lightning, water+ice Hail, water+earth Mud, ice+earth Crystal | Owner chose the elemental set |
| Heirs | A dying player may become any young, hybrid or not | Owner choice |
| Orders | Family orders (follow, stay, home, attack) are saved | Owner choice |
| World effects (part b) | Every ability effect but fire is a ground patch (`content/patches/`, `PatchDef`); fire keeps `FireService` | One data-driven system for six-plus effects; fire already spreads by its own rules |
| Patch copies | Every machine keeps a `PatchField`; a client's is rebuilt from the server's records (within 800 m, on change, protocol 35) | The machine that moves a dragon reads the slow and stands it on ice itself, so prediction matches the server |
| Walkable ice | A pool of 64 flat cylinder colliders (terrain layer) under the ice nearest the bodies a machine moves; a body over ice is not in water | Real collisions keep walking, landing and take-off unchanged; the pool bounds the cost |
| Patch limits | 400 patches; laying past it drops the oldest; a kind laid within half its radius of its own kind feeds it (lasts longer) | A held breath paints a trail without piling up patches |
| Patch slow | Players' dragons are slowed by their own machine, animals and NPC dragons by the server (0.4 s at each 4 Hz pass); human players not yet | Same as ability slows; human slows are not built yet |
| Patches not saved | Patches last seconds to minutes and are not saved | As fires |
| Knocked plants | A rock spit's knocked plants share the wildfire's gone-plant map (`FireField.burnt`, a `knocked` flag): 30 min, not saved; only plants that burn fall | One hidden-plant set for every finder and the flora layer; rocks and crystals are not plants |
| Watering plots | A watering breath does the farmer's water job on the plot its cone lands on, only when the plot waits for water | Same rule as a farmer, no new plot state |
| Fallen logs | Drawn only (no collider), downhill of four ways, along the ground | Cheap; colliders would need syncing to every machine's physics |
| Hybrid effects (task b3) | Steam: a cloud (20 s) that douses, blocks fire, melts frost/ice and hides a dragon from animals beyond 4 m; magma: a lava pool (25 s, 10/s, burns, lights plants within 5 m, melts ice/frost/wet), steam on water; lightning: not a patch, `AbilityDef.strikes` lights the ground and the nearest tree (bush if none) within 10 m; hail: frost/ice as frost breath; mud: a slowing pool (×0.45, 45 s) that blocks fire; crystal: shards (×0.7, 3/s, 60 s), ice on water | Each a content file on the patch system; lightning is a one-off fire, which FireService already handles |
| Steam hides | Only from animals (FaunaSim's senses: a "hidden" flag on the dragon record, seen within 4 m); NPC dragons, raiders' nest targets and players still see through | Cheap (one patch query per dragon per fauna step, only while patches lie); ambushing prey is the use |
| Lava lights plants once | A lava pool lights the plants round it when laid, not every pass | One query per shot; fire spreads from there by its own rules |
| Targeting (task c1) | R is the action `target` (a saved `display` binding is read as it); a press picks the living thing nearest the aim dot within 80 m and 0.1 rad (its size taken off), a tap at nothing clears, dropped past 150 m, dead or gone; this machine only | Same aim ray as a bite, so what R picks is what a bite would aim at; nothing to sync until an emote is sent |
| R and the display (task c1) | Until the mating call (task c2), R aimed at a dragon also starts the courtship display; R at anything else does not (replaced in c2) | Courtship keeps working between tasks without displaying at every deer |
| Light line | A camera-facing ribbon from the nose to the target, drawn through terrain (no depth test), pale gold to animals and humans, pale blue to dragons | A target behind a hill stays found; the colour says what kind it is |
| The mating call (task c2) | Courtship comes only from the mating call (the radial menu, an `emote_request` to the server); it courts the one dragon called, within 40 m; the display flag only animates. Players pair when each calls the other (not any display near) | "Courts only the target" (owner); a wild dragon next to the one called stays out of it |
| Call order | The client starts its own display first and sends the call once the display runs (else "only standing on the ground, rested"); the server checks relation, reach and a cooldown of a display and its rest | The display rules (ground, rest) stay in one place, the dragon; the server cannot be spammed |
| Family on the client | The server sends each player the net ids of its family dragons when they change (`family_ids`, checked twice a second; protocol 37) and checks the relation again on each emote | The client needs it to pick the menu; mates and young are server NPCs a client otherwise knows nothing about |
| Emote menus | Unknown dragon: the mating call; family: follow, stay, go home, attack, and the four for all; released in the centre sends nothing; no menu on animals or humans | Decision 8; four orders per decision 9 |
| Emote icon | A word over the sender's head (Label3D, 3 s, no depth test) for every player within 150 m | Cheap, readable, no art; the default font has no heart glyph |
| Orders before c3 | In c2 an order to a mate or young is checked, shown and counted but has no effect; to the partner player it is a HUD line | Orders' behaviour (OrderRules, brains, saves) is task c3 |
| Orders (task c3) | `home` is the old behaviour; `follow` and `attack` go with the player that gave the order (`order_by`, saved), `stay` keeps the spot where it stood; with that player out of the game a follower acts as at home; eggs and a leaving young take no orders; a wild follower is told it follows until it settles | Decision 9; one rule set (`OrderRules`) for mate and young |
| The owner's target | For attack orders "the owner's target" is what the owner struck in the last 30 s (any creature or dragon), not its R target | The R target is the family dragon the order is given to; what the player fights is what it wants help with |
| Hostiles | What hurt the owner or its family in the last 30 s, raiders (not recruits or a party going home), NPC humans attacking a dragon, wild dragons attacking the family; within 60 m of the owner, the one fought kept to 90 m; dragons only among players' bodies | Decision 9; a mate's fight code is against dragons and its claw against creatures, so human players are left out for now |
| Hurt log | Every blow that lands is logged, also one that does no harm (creative mode, a fire dragon's resistance) | It is the intent that makes a hostile |
| Followers in the game | A following mate or young is spawned and kept by its player (spawn and despawn by `OrderRules.anchor`: stay spot, player, or nest) and put down 10 m behind the player when left 250 m behind | Decision 9 ("stays spawned near its owner"); NPC pilots cannot keep up with a player flying far |
| Mate flies home | A mate on the ground more than 70 m from its post flies home | A mate sent home from afar would otherwise walk for minutes |
| Saves (task c3) | Nests format 6: mate and young get `order` (home), with `stay_at` and `order_by` when set | Rule 7 |
| Fauna spawn streams (end of Phase 31) | Each fauna kind rolls its quota and places its groups on its own random stream per cell (salted by its id); before, one stream ran over all kinds in order | Adding the big cats (2026-11-24) reshuffled every animal in the world and left seed 1's start nearly empty (`fauna_spawn` failed); new content should not move existing animals. The world's animals moved once more |

## Owner request 2026-11-30: public repo and branches

| Decision | Choice | Why |
|---|---|---|
| Repository | Public on GitHub, `RubenSchoeman/dragonlife`; FlexoZA invited as collaborator | More people work on the project |
| Branches | `main` (stable), `staging` (features tested together), `feature/<name>` / `fix/<name>` from `staging`; every change reaches `staging` and then `main` by pull request, never by direct commit | Owner: "All features should be merged into staging first. If staging is working we can merge into main" |
| staging → main | After a play-test on `staging` (a full check only when one is due, see below); merge commit, not squash | `main` stays playable; the branches keep one history |
| Version numbers on parallel branches | Save format and network protocol numbers: the branch merged second takes the next number (with its migration) | Two branches can bump the same version |
| Full check | Not routine for anyone: not per task, per pull request, end of phase or staging → main. The quick check is the default; a full check is asked for when a change is risky (core code, protocol, saves, world generation, many features on staging, a release). Claude suggests it with a reason and runs it on the owner's yes | Owner: "A full check should be asked for when you think it is required"; with more people a mandatory hour-long check per change would block everyone |

## Side branch `feature/grass` (2026-12-26): grass

Design note `docs/design/grass.md` (frame cost measured there).

| Decision | Choice | Why |
|---|---|---|
| Where the grass is decided | On every client from the seed: a 2 m grid of ground height, density and colour round the camera (`GrassMap`), worked out in 64 m blocks on worker threads into wrap-around textures; nothing networked or saved, nothing on a headless server | Owner: visual only, deterministic, nothing networked; a terrain sample costs ~4.5 µs, so a block is ~5 ms of a worker |
| Placing blades | On the GPU: the vertex shader reads the textures; the CPU only lists 16 m tiles per detail level in 128 m sectors (one MultiMesh per sector and level, ~40 draws) | Per-blade CPU placement in GDScript cannot reach hundreds of thousands of blades |
| How far and how many | Every blade within 24 m, then (24 / d)² of them, drawn 1/√ of that wider (up to 8×); 24 blades per m² at full density; 400 m range (× the view distance option, at most 416 m) | The screen stays about as full at every distance and the blade count grows only with log(distance): ~220 000 blades, +0.4 ms on a GTX 1080 Ti |
| Look | One opaque triangle a blade turned to the camera, three hard colour bands, a world-space pixel tint; no texture, no alpha test, no shadow casting | Owner: low-res, pixelated, cheap; opaque triangles keep early depth testing |
| Biome data | `BiomeDef.grass_density`, `grass_height`, `grass_color`, `grass_tip_color`; only the forest has grass for now | Data-driven content (architecture rule 3) |
| Biome edges | The grass's density and colours are blended from the WorldMap's 32 m grid, the same grid the terrain's ground colour comes from | With exact 2 m biome edges grass grew on ground the terrain painted as sand |
| Wind | `WindField`: a deterministic wind for the seed (direction wandering round a prevailing one, strength 0.15–0.65) plus gusts running along it in the shader; local time | There was no wind or weather system (only the wind sound); a look needs no shared clock |
| Push from dragons | `GrassRules.push`: each client makes up to 16 pushers from the dragons it draws (velocity from their drawn positions): fast low passes part the grass round the body, standing flattens it a little, wing beats near the ground push it outward in pulsing rings; eased over 0.4 s | Owner: bend from dragons passing close and fast and from flaps, fed from what each machine already has |
| Dug ground, castles, farms, roads, ancient trees | No grass there (the same tests as the flora; digs masked on the main thread) | As plants |
| Off switch | Console `grass off`, start option `--nograss` | Measuring, and weak graphics cards (a menu option may follow) |
| Long grass in patches | On the plains (1.3 m, straw tips, ~14 m patches over 45 %, short sparse grass between), not a new savanna biome; patches cut from a seeded noise per biome (`grass_patch_size`, `grass_patch_cover`, `grass_between_density`, `grass_between_height`) | Owner follow-up asked for a savanna; none exists and adding one changes world generation (saves refused); the owner chose the plains (option a). +0.28 ms on the plains |

## Owner request 2026-12-26: tree distance option

| Decision | Choice | Why |
|---|---|---|
| A setting of its own | Video option *Tree distance* in metres (320, 480, 640, 960, 1280, 1600, 2048, 2560, 3072; default 640), for the far flora tier (trees, cacti). The view distance ratio now scales only the near plants (and terrain, castles, farms, roads) | Owner: a setting specifically for how far trees are seen |
| Never past the terrain | Trees are kept to `min(tree distance, terrain distance)` (`GameOptions.tree_range`) | Trees past the land's edge would float over nothing |
| Old options files | Options `version` 2; a version 1 file gets 640 m × its view distance ratio (nearest choice) | Trees stay as far as they were before the option |
| How far it can go | Choices end at 3072 m, the terrain's furthest (view distance 150 %). Measured over inland forest (scenario `tree_distance`, real renderer, vsync off, 1280 × 720, GTX 1080 Ti, seed 1): 640 m: 2.4k trees, 445 MultiMeshes, 1.25 ms frame; 1280 m: 7.4k, 1.5k, 1.37 ms; 2048 m: 14.8k, 2.7k, 1.53 ms; 3072 m: 29.9k, 5.7k, 2.45 ms, 6.8 s to load from 640 m | Cheap enough to offer; the default stays 640 m so nothing changes unless a player asks. Not measured: flying fast at 3072 m (cells load at 2 a frame), memory, weaker GPUs. A far LOD (impostors or merged far cells) would be the next step if more is wanted |

## Side branch `feature/dragon-scales` (2026-12-26): scales and closed legs

Owner request. Design note `docs/design/dragon.md`, "Scales and closed legs" (frame cost measured there).

| Decision | Choice | Why |
|---|---|---|
| See-through legs | One closed five-sided tube per leg (thigh, knee, shin, ankle, foot), rings shared, knee and ankle rings weighted half to each bone, both ends capped (the top cap points up and in, so the thigh goes into the flank); every other prism capped, every spike given a base | The three open prisms per leg had mismatched rings and an offset foot: 124 open edges per dragon. Shared corners with the same bones and weights stay closed in every pose |
| Closedness as a test | `DragonMeshBuilder.open_edges`: edges of only one triangle, corners matched by rest position, bones and weights; zero on the whole far-level skin of every species, stage and hybrid | A pose-independent check, no screenshots needed to keep it closed |
| Scale look | Pointed triangular reptile scales: one flat triangle each, the point toward the tail standing off 0.15 of the body radius and 35 % darker, reaching between the points of the row behind; 6 and 5 across in staggered rows over the back, flanks, neck and tail, two staggered rows round each shin; none on the head, belly or wings | Fits the flat-shaded low-poly style (rule 8). Owner play-test 2026-12-26: two-triangle shingles were not liked, "more triangular". (A long two-triangle kite tried first read as spines: these points are short, about as long as wide) |
| Scale colours | From the dragon's own colours: body colour, rows lighter and darker in turn, the middle of the back 22 % toward the wing colour | Works for every species and tint with no new content fields; a hybrid's wing tint shows on its back |
| Smaller and more scales | Owner play-test 2026-12-26: "smaller and more". Two sets built: about 365 small scales drawn near, the about 200 bigger ones at middle distance, none far; three index arrays over one vertex buffer (fire adult 863 / 698 / 498 triangles drawn); small scales give way at about 20 m for an adult at 1280 px (key 0.04 × body radius), the bigger ones at 35–45 m (0.096 ×) | Up close the scales are dense; a few metres out the small ones cost triangles for detail no one sees, so the bigger set (looking alike from afar) takes over before the skin alone. One draw call and one skinning pass either way |
| Cost | Pointed scales: about 200 triangles on top of about 500 (fire adult 698 near, 498 far); the same surface and draw call; a second index array without the scales is the far level (Godot mesh LOD), key = 0.096 × the body radius (an adult's go at 35–45 m at 1280 px, about 60 m at 1920; a hatchling's within 20 m) | Performance first: measured no change beyond noise (24 animated adults: 2.75 / 2.75 ms without and with; `perf_full` within the run-to-run spread). A second mesh or MeshInstance would add draw calls or swaps |
| Folded wings | As a big bird folds them (owner play-tests 2026-12-26: first a hand-picked fold, then "still weird"): `WingFold` aims each joint at a point on the body (elbow at the flank over the hips, wrist at the flank before the shoulder, tip over the lower back by the spine) keeping the bones' lengths, size 0.92; the membrane's trailing corners are bones of their own (`wing_<side>_trail_e/_w/_f`) that the animator draws in to a narrow pleat under the bones; the wrist claw points along the forearm | Aimed points fit every species' proportions; a flat membrane cannot fold, so only moving its trailing corners makes it slim (turned into the body, the first try, it still stood up as a panel). Six bones more a dragon, three positions a wing a frame |
| Folded wing layers | The bones stack like a staircase in cross-section: arm lowest against the body, forearm a step up and out, hand on top and outermost (its tip over the hips' outer edge, no longer crossing in over the back); slimmer wing bones (0.18 / 0.13 / 0.09 / 0.03 body radii); each pleat leans out over the layer below. `WingFold.clearance` measures bone gaps, bone-to-pleat gaps and crossings; checked on every species and stage, walking, galloping and mid-fold | Owner play-test 2026-12-26: the folded sections clipped into each other (measured: the hand through the arm, 3–9 crossings). Tips meeting over the back would need the hand to cross the arm; the owner asked for the hand on the outside |
| Fold and unfold | 0.9 s for the whole change, through a half-open pose (arm out and up, forearm forward and out, hand still folded); each joint's turn split at the half pose by angle so it turns evenly; overlapping eased spans (shoulder 0–65 %, elbow 18–83 %, wrist and membrane 35–100 %; folding the reverse) | Owner: shoulder lifts and spreads, elbow opens, wrist opens and the fingers fan; overlapping, not strictly in turn. A straight slerp swung the folded forearm down past the legs; through the half pose at 0.7 s a bone turned 0.31 rad a frame, now at most 0.15 |
| Off switch | Console `scales on\|off` (this machine, until restart); no menu option | For measuring; the cost is too small to need a setting |
| The splinter dragon's high-detail model | Not used: ideas only (staggered rows, two-bone skinning along the spine) | About 12 300 triangles a dragon is far over budget for every dragon on screen |

## Side branch `feature/clouds` (2026-12-27): clouds

Owner request. Design note `docs/design/clouds.md`.

| Decision | Choice | Why |
|---|---|---|
| Look | Opaque flat-shaded clusters of lumpy low-poly balls (icosahedron split once, 80 faces a ball), flat base, white tops to a grey-blue base, soft wrap lighting | Fits the low-poly world; opaque needs no sorting or transparent pass |
| Kinds as content | `CloudDef` in `content/clouds/` (cumulus, cumulonimbus, stratocumulus, altocumulus, cirrus): weight, cover needed, heights, sizes, shape, colours, shadow | Rule 3; a new kind is a file |
| Where | From the seed: 1600 m sky cells, at most one cloud each, kind by weight against a clear weight, cover from a slow noise (9 km features); the field drifts 15 m per in-game second along the prevailing wind (owner play-test 2026-12-27; 4 m/s looked still) (`WindField.prevailing`) | Deterministic and tied to the shared clock: every peer sees the same sky with nothing networked or saved (rule 2 spirit) |
| How far | Known within 8.8 km, a mesh once a blob is within 6.2 km, worked out again every 400 m; one mesh built a frame, all under one node moved by the drift | One transform a frame; about 40 clouds, 80 k faces in view |
| No pop-in | Owner play-test 2026-12-27: clouds popped in at the edge. Now they fade wholly into the sky colour behind them (the ProceduralSkyMaterial gradient copied in `cloud.gdshader`) from 3.8 to 5.8 km, before the far plane (6 km) and before any can be built | Fading into the horizon colour alone would leave pale ghosts against the bluer sky higher up |
| Flying into one | Clouds dither away within 35 to 160 m of the camera; inside one the world fog thickens to a white-out (`SkyRig.in_cloud`) | No inside faces seen, no transparent pass |
| Cloud fog | Clouds use their own fog (36 % of the world's density, towards the sky colour behind them) | The world's fog washed high clouds into the sky colour |
| Shadows | Not the shadow map (350 m reach, too short): `CloudShadowMap` paints the shadow-casting clouds from above into a 256² RG8 map of 8 km (opacity, height) on a worker thread when the camera moved 1.5 km or clouds changed; `cloud_shadow.gdshaderinc` projects each ground point up along the sun (twice, to the height read there) and darkens the albedo, most on faces turned to the sun | Shadows seen across the land from the air, two texture taps a pixel, no extra pass |
| Shadowed things | Terrain, grass, water and plants (flora moved from StandardMaterial3D to `flora_one_sided`/`flora_two_sided.gdshader`, same look). Not dragons, castles, farms | They cover nearly all of the ground seen; the rest are small next to a cloud shadow |
| Switches | Shadows follow the *Shadows* video option and fade with a low sun and at night; console `clouds on\|off`, start option `--noclouds`; no menu option | Measured cost 0.13 ms a frame (scenario `clouds`, real renderer, 1280 × 720, GTX 1080 Ti: 0.99 ms on, 0.86 ms off) |
| More cumulus | Owner request 2026-12-27: cumulus humilis, congestus, fractus as kinds; heaps get one to three domes (`crowns`) and lean downwind (`lean`) | More variety with no new code paths |
| Weather | `WeatherDef` content (clear, fair, cloudy, overcast, rain) and a plain `WeatherState`: 8-hour spells from the seed and the clock, one-hour blends; console override synced with the time sync and saved (world format 5) | Same on every peer with nothing sent but the override (rule 1: the server owns it) |
| Weather changes in sight | Clouds that come or go with the weather grow or shrink over 25 s where they can be seen | No pop when the weather turns |
| Overcast | A two-layer lumpy grid deck at 700 m round the camera, shaped in the shader by drift-space noise, holes as overcast falls; sun 0.25, soft shadows, grey sky, under it only | A closed grey sky for two draw calls; flying above it is sunny |
| Rain | 6000 camera-facing streak quads wrapped in a 50 m box in world space, masked by the world map height, none above the deck or underground; terrain wet darkening; a rain loop in the ambience | 0.02 ms a frame; no particles system, no sorting problems |
| Cumulus variety | Owner play-test 2026-12-27. Heap forms (`CloudDef.forms`: dome, twin, ridge, lopsided, flat, cluster; replaces `crowns`) plus per-cloud outline, dome sharpness, blob size, squash, lumpiness and base shade; scenario `cloud_gallery` | Every cumulus was one dome of similar blobs; same cost, no new content files needed |
| Clearer cloud shadows | Owner play-test 2026-12-27 ("I still do not see cloud shadows"): shadow map 512² (16 m texels), blob shadows full to 70 % of the radius, cumulus and congestus opacity 0.9, darkening up to 0.7 of the sunlit albedo | Same two texture taps a pixel, no frame cost; repainting takes about 60 ms on a worker thread |
| Measuring clouds | Console `clouds spawn [n] [kind] [radius]`, `clouds clear`, `clouds bench [s]` (on vs off, posted to the console through `DebugConsole.post`); scenario `cloud_bench`: 400 extra cumulus cost 1.0 ms a frame on a GTX 1080 Ti | Owner request: see what more clouds would cost before choosing how many |

## Side branch `feature/storms` (2026-12-27): storms

Owner request; built on `feature/clouds`. Design note `docs/design/storms.md`.

| Decision | Choice | Why |
|---|---|---|
| Server owns the storm | One storm at a time, a few numbers (`StormState`: kind, origin, heading, speed, start, life, size, seed); the server decides, sends it with every time sync and at once on change (protocol 38), saves it (world format 6); every peer works out clouds, rain, wind from it and the shared clock | Rule 1 (it changes flight and kills), and one small dictionary on the wire instead of cloud data (rule 2 spirit) |
| Where a storm starts | Its middle 10 km from a player on a random bearing, heading toward that player's spot ± up to 35°; front edge comes into view at the clouds' far fade as a wall | The owner's "random direction away from a player … so players can try to avoid them": it mostly crosses near them, with about 5 minutes to get out of the way. Ask the owner whether storms should rather travel any random way |
| How often | On average one every two in-game days (`StormDef.per_day` 0.5 × world ratio `storms`; 0 = only from the console), only with players on, at least one day apart; checked once an in-game hour | "Now and then": an event, not the usual weather. Ask the owner |
| Size and speed | 7 km along × 12 km across, 1.5 km soft rim, 16 m/s; a life of 2 × 10 km / 16 m/s (about 21 minutes) | Big enough to fill the view, slow enough to fly round (a dragon flaps at well over 16 m/s) |
| Clouds | From the storm's seed in storm space, 1.1 km cells: a dark low shelf in every cell (thick ceiling), dark cumulonimbus towers mostly at the front third (the wall), scud under the front; content kinds `storm_shelf`, `storm_tower`, `storm_scud` with weight 0 (the normal sky never picks them); one extra root node moved and turned with the storm | Thick layers with one transform a frame; the existing cloud meshes, fade and shadows |
| Turbulence | `StormWind`: strength × (push 11 m/s along the travel + 9 m/s noise gusts + 6 m/s up/down bumps), noise from the storm seed over ~250 m and ~1.5 s, a pure function of state, point and clock; added to a flying dragon's velocity like a knock-back (players and NPC dragons), not on the ground or in water; ratio `storm_wind` | Same on client and server so prediction holds (rule 1); rules in a plain class (rule 4); tunable (rule 5) |
| Move check | `MoveCheck.wind_slack` = `StormWind.max_speed` (push + gust + updraft) while the player is in a storm, and the updraft on top of an exhausted dragon's allowed climb | A buffeted client must not be pulled back |
| Darkness | The storm blends the weather to its look by its strength at the camera (sun ×0.12, grey 0.92, fog ×2.4, rain 1), less above 1.5 km; the sky colour and ambient light fall to half deep inside; the in-cloud white-out turns grey under a grey sky | The first try was too bright: the ambient light lit the ground as on a grey day |
| Storm clouds coming and going | Fade into the sky colour behind them (instance uniform `presence` in `cloud.gdshader`, the last third dithered away), shadows and in-cloud fog with them, over the storm's grow and fade (120 s at the end) | Owner play-test 2026-12-27: shrinking them looked comical, the clouds seemed to run off every way |
| Rain in a storm | Slanted a steady 6 m/s the way the storm travels, not by the gusts | The rain shader moves drops by wind × time; a changing wind scattered them |
| Lightning | Server: 24 strikes a minute where the storm is over half strength, 35 % aimed at something standing in it (0–12 m off), the rest at random; anything on the ground within 5 m + its radius dies (dragons not flying, eggs, human players, NPC humans, animals); a flier is passed through; 15 % light the ground or a tree (FireService.strike) | Owner: "in the air passes through dragons, on the ground it kills". Hitting humans and animals as well is our default: ask the owner |
| Bolt and thunder | Strikes sent (point, bolt seed) to clients within 14 km; a jagged branching ribbon from 450 m flickering 0.35 s (unshaded white; no real light: its shader compile hitched the frame 86 ms), a sky and ambient flash; thunder after distance / 343 s, a crack within 1.2 km else a rolling rumble, quieter with distance (recipes `thunder_crack`, `thunder_rumble`) | Sound made in code (rule 8); the delay tells how far the storm is |

## Owner play-test 2026-12-27: abilities land at the crosshair (`fix/aim-and-target`)

Design note `docs/design/abilities.md`, "Aiming" (causes measured there).

| Decision | Choice | Why |
|---|---|---|
| Where a player's breath and shots go | From the mouth toward the spot the crosshair shows: the crosshair's ray (camera orbit point, or the eye in first person) followed to the terrain or the first body (`AbilityService.crosshair_spot`); nothing met, 150 m along it (`AimRules`) | The crosshair's ray and a ray from the mouth only meet at one distance; the camera's 17° rest pitch was missing from the shot too. Rocks landed up to 130 m off; now within 0.2 m |
| Heavy shots | The low arc onto the spot (out of reach: the farthest throw toward it), aimed off by the dragon's own velocity; straight along the ray at the sky | A player aims where the rock should land, not above it |
| Head reach for players | 1.9 rad to the side (as the drawn head), 1.4 rad up or down; NPCs keep 1.3 / 0.9 | Aiming beside a standing dragon or down from the air hit the old limit. NPC fights were tuned with the old ones |
| First person on the server | `DragonInput.first_person` in a third `DragonState` flags byte (31 → 32 bytes); the server's eye is a rule (`AimRules.eye`), and the headless camera uses the same | The server must build the same ray as the screen; the drawn eye exists only with a screen. Bites and R targeting in first person are right now too |
| Stale aim on a client's press | `request_shoot` carries the look of the press | The server's copy of the look trails the client's by the network delay |

## Owner play-test 2026-12-27: forgiving R targeting (`fix/aim-and-target`)

Design note `docs/design/kin.md`, "Forgiving targeting".

| Decision | Choice | Why |
|---|---|---|
| What a press picks | The best body in a 17° cone round the dot (size taken off) within 80 m, scored by angle and distance (`TargetRules.rank`); a dragon's score × 0.6 | The dot had to be within 6° of a body's edge, and a rabbit nearer the dot beat a dragon. R's orders are for dragons |
| Tap on the target | Goes on to the next best near the dot (and round again); alone, it clears it. A press on it keeps it, so a hold still opens its menu | Cycling without a second key; to be confirmed by the owner |
| Line of sight | None | Tried: a small rise the look grazed hid a deer in plain aim; the ring shows a hidden pick before the press |
| R target's look | Drawn like the nest's marker: a small translucent filled circle locked on the target (on the screen's edge toward it when off screen) and a thin ring of the same size on what a tap of R would pick; no line from the head (`TargetLine` removed) | Owner play-test 2026-12-27, after corner brackets and the Phase 31 light line |

## Side branch `feature/climbing` (2026-12-27): dragons climb any surface

Design note `docs/design/climbing.md`.

| Decision | Choice | Why |
|---|---|---|
| How a climb starts | Automatic: forward held into a surface steeper than the walkable 55° within 0.8 m, facing it; 0.6 s after letting go it will not grab again | Owner's pick (2026-12-27) over a climb key or the old bite-hold |
| Which surfaces | Anything on the terrain collision layer (voxels, ancient trees, castle and farm buildings, ice) by rays from the body's centre, plus plain forest trunks as cylinders from `FloraFinder` | "Any surface, trees included"; forest trunks have no collision |
| Mode | The old `DragonMode.CLING`, now meaning climbing; the bite-hold cling is gone, a bite near a trunk grabs it as a climb | No network or save change; the move check already smooths CLING climbs |
| Letting go | Flap pushes off into the air, descend drops, lost surface → air, a lip pressed up → mantle hop | One key to leave and fly on, as a jump off a wall |
| Cost | New activities appended to `VitalsActivity`: CLIMB 7/s, CLIMB_SPRINT 12/s, HANG 1.5/s; exhausted → slips off; server refuses an exhausted climb over 0.5 m/s | Owner: "climbing slowly uses stamina"; appended so old indices hold |
| Look | Body pitched to the surface around the hips (`climb_pitch`, at most 2.0 rad), walk gait crawl, wings folded | Belly on the wall; overhangs past 2 rad would turn the body against its heading |

## Side branch `feature/attack-anims` (2026-12-27): attack animations and impact

Design note `docs/design/attack_anims.md`.

| Decision | Choice | Why |
|---|---|---|
| Strike timing | Each strike runs its own clock (bite 0.42 s, claw 0.5 s) from the moment the animator sees the networked flag go on; wind-up 0.07 / 0.1 s, contact 0.12 / 0.17 s (`AttackPose`) | The flag is a bool on for 0.3 s; the hit is decided at the press, so the wind-up must be short or the blow lands before the strike shows |
| Lunges | Move the drawn body (`DragonAnimator.body_shift` on the model's pivot), not the dragon | Movement is client-predicted and checked by the server; a look must not change it |
| Hit-stop | The attacker's and target dragon's animators run at 5% for 0.05–0.11 s; never `Engine.time_scale` | Singleplayer runs the server in-process and multiplayer shares the world: slowing time would slow the game |
| Impact event | One unreliable RPC per melee blow that took health (`Session.impact` → `ImpactFx`), to peers in blood range; shown at the strike's contact time | Breath, burning and falls are steady damage, not blows; holding to contact puts the flinch on the snap |
| Claw sides | Flip on every swipe, decided by each peer's animator, not networked | A look; a stray mismatch between peers does not matter |
| Who flinches | Dragons (animator) and animals (their view); a held animal does not; human players only get the camera shake | A human's pose is drawn by the human body; held prey is drawn in the jaws |
| StringName keys sorted by name | Farm stores, crop picks (`FieldRules`) and castle start stock sort their keys with `str(a) < str(b)`, not `Array.sort()` | Found on this branch: `sort()` put StringNames in memory order, so adding unrelated script names changed which crops farms picked (`test_economy_balance` went from 0.63 to 0.73 fed); now 0.61 whatever is loaded |

## Side branch `feature/rpg-hud` (2026-12-27): RPG HUD

Design note `docs/design/rpg_hud.md`.

| Decision | Choice | Why |
|---|---|---|
| Layout | One block at the bottom centre: status row, health, stamina, action bar with food and water gauges at its ends, XP with a level badge; scaled by screen height (1080 = 1, 0.75–1.5) | Owner's picks; the eye stays near the middle |
| Ability | The middle slot of the action bar, a circle: energy as a draining ring in the ability's colour, the element icon drawn in code, the key from the InputMap | Owner request |
| Element icon | `AbilityDef.icon`, one of a fixed set of code-drawn shapes (registry-checked) | Data-driven: new abilities pick an icon, no core change |
| Fifth slot | The courtship display (R held at a dragon) stands for "roar/display" | The game has no roar; the display is the dragon's call |
| Cooldown sweeps | Predicted on the owner's machine from the press and the def's cooldowns (`ActionCooldowns`), nothing networked | The vitals copy comes 10×/s, too slowly for a 0.4 s sweep |
| Frozen | A slow from a `chills` ability or patch (frost, hail); moves as slowed | Owner's list needs it; no new movement rule |
| Wet | New on players' bodies (server): swimming, a dousing patch, rain ≥ 0.3, a watering ability; lasts 30 s; puts out burning, halves new burns; lava dries | A status that shows must mean something; fire against water is the obvious meaning |
| Status networking | One owner-only RPC `status_seen` (burn and wet seconds, 2 bytes) with the vitals copy while either is on | Only burning and wet live only on the server |
| Hunt sense | Becomes a status chip | The old hunt line had no place in the new layout |

## Side branch feature/wildfire-char (owner request 2026-12-27): grass fire, rain, charred ground, sun and moon, medieval HUD

| Decision | Choice | Why |
|---|---|---|
| Grass as fuel | The server works out grass from the biome alone (`GrassRules.point_density`: density, patches, water's edge, dug ground), not the client's grass map | Grass is drawn on clients only (no server texture); the biome formula is deterministic and cheap, close enough to where blades stand |
| How grass fire moves | Burning ground in grass lights one spot 2.6 m away a second (random way, wind-weighted, × grass × (1 − rain)); patches burn 9 s; burnt grass cannot burn again | A front that runs and dies out by itself, with no grid to keep; reuses the fire list, damage and drawing as they are |
| Grass limit | 300 grass patches a blaze (`fire grass`), besides 150 plants (was 40); the 300 fires at once still apply | Keeps one dragon from burning a whole plain; at 40 plants the grass fire outran the plant limit and left bushes and trees standing in char (owner play-test) |
| Plants in burning grass | Catch for sure once the ground is hot (`GROUND_ENGULF`) | Owner play-test: reeds and bushes survived the fire by chance; nothing should stand unburnt on charred ground |
| Rain | Every fire may go out once a second (0.6 × rain); spreading × (1 − rain); doused by rain = not burnt | "Rain should put out fires"; uses `WetRules.rain_at`, so storms, cover and the cloud deck count as they do for wet bodies |
| Charred ground | Scars (x, z, radius, game time) in `FireField`; black for half of 3 in-game days then fading; grass gone a quarter, back by 95 % | "Black where it burned ... a few days in game to become normal again" |
| Regrowth time | Burnt plants and scars in game time (WorldClock seconds): 3 days; knocked plants 1.5 days (was 30 real minutes, the same at normal speed) | The owner asked for in-game days; the time menu and `time` now speed it up |
| Drawing the char | Float texture (cover, cover × burn time) round the camera; shaders fade by age | Painted once per scar, never repainted as it fades; one texture lookup in the terrain and grass shaders |
| Saved | Burnt plants, knocked plants and scars in world.json `fire`, world format 7 (migration adds an empty one); burning fires are not saved | Owner: yes, save them (2026-12-27); three game days outlast a play session, so without saving a reload would undo the fire |
| Protocol | 39 (`scar_sync` RPC) | New RPC |
| Sun and moon | `sky.gdshader` replaces `ProceduralSkyMaterial`: 10-sided sun 0.065 rad, 12-sided moon 0.055 rad with craters and phases (8-day cycle, swings ±1.1 rad off opposite the sun), stars | "Bigger and more visible"; flat polygons match the low-poly look; no TIME so the sky is not redrawn every frame |
| HUD style | `HudStyle`: oak, iron, brass, parchment plaques, serif system font; layout unchanged | Medieval look without art files (rule 8) and without moving anything the tests and players know |
| Target hint | A scroll under the aim dot: "[R] Target <name>" / "Next: <name>" from the targeting preview | Shows what to press for the entity looked at, using the same candidate the ring marks |

## Side branch `feature/climb-anims` (owner request 2026-12-28): a more realistic climbing pose

| Decision | Choice | Why |
|---|---|---|
| Where the feet go | On the surface's plane: the same two-bone IK, aimed `reach − hug` from the pivot instead of a leg's length | Before, the feet aimed at the standing ground, 0.5 m inside the wall (measured by forward kinematics in the new unit test) |
| Belly | Only the drawn body comes in (0.2 m gap), not the capsule | The capsule's radius keeps it off walls everywhere else (climb rules, server check); moving the look only changes nothing in the rules or network |
| Legs | Turned out 0.8 rad, like a lizard's | With the feet on a plane this near, straight legs would have to fold flat; sprawled, the elbows and knees stick out and the belly comes down |
| Gait | Diagonal pairs (fl+hr, fr+hl), from the motion over the surface (not the speed), stepping that way, including down and across | Lizards and geckos crawl walls in a diagonal sequence; the walk's lateral sequence stepped forward whichever way the dragon moved |
| Spine wave | Chest 0.14 rad side to side once a stride, hips the other way | The lizard look; cheap (two bone turns) |
| Tail | Hangs under gravity worked out in body space, never into the surface | It drooped into the wall |
| Network | None: `climb_move` comes from the velocity a puppet already has | No protocol change |

## Side branch `feature/big-caves` (owner request 2026-12-28): big caves and cave visuals

| Decision | Choice | Why |
|---|---|---|
| Old saves | Refused: `GENERATOR_VERSION` 1 → 2, no migration | Owner's pick; edits made on the old ground would land in the wrong places |
| Kinds | Cheese caverns (noise period 170 m, y squashed 2.4, threshold 0.33) with 2D pillars (period 30 m); spaghetti tunnels (period 120 m, radius wandering 0.10–0.20 by a 2D noise); noodles (period 45 m, 1 octave, radius 0.07, from 8 m down) | Minecraft's three kinds. Measured on seed 1 (spike `spikes/cave_stats.gd`): caverns about 18 × 60 m, 29 m tall (p50), tunnels 13 m wide, 17 m tall, noodles 3 m; about 18 % of the underground is air |
| Surface | Only tunnels and noodles open, in cave-mouth zones; caverns pushed 12–30 m down | No sinkholes over the land; mouths stay where they were |
| Depth | Caves fade out 160–220 m below the surface (was 120–180) | Room for the caverns under the tunnels; masked rock still resolves without noise sampling |
| Cost | Voxel generation 2.0 ms per 16³ block (was 1.7 ms, +18 %) on the generator's worker threads; GDScript `sdf_at` 2.6 µs | 8 octave evaluations a voxel instead of 6; acceptable off the main thread |
| Finding caves | `CaveFinder` (plain), `TerrainShape.cave_parts` (each kind on its own) | One formula; the console, tests and scenarios share it |
| Cave darkness | Terrain shader's own light function: no sun and 4 % ambient (AO) on faces 8–20 m under the map's surface height; other lights in full | Dark however it is lit outside, also seen through a mouth; the glow and fires still light it |
| In a cave | `CaveRules.level`: the old near-surface measure, or deeper than 8–22 m with none of 5 sky rays getting out | A cavern's walls are past the enclosure's 14 m reach; the old measure called a cavern outside (no echo, bright fog) |
| Cave fog and light | Fog density 0.03, near black; ambient 30 %, sun 15 %, blended by `CaveSense.level` | Far cave walls fogged to the bright horizon colour; a dragon inside stayed sunlit |
| Glow | `DragonGlow`: an OmniLight over the back, no shadows, species colour, 1.6 energy, 16 m reach × size, only while the camera is in a cave and within 40 m | Players need to see in the dark; cheap and off outside |
| Cave decor placement | Columns (8 × 8 a 32 m cell) scanned down the GDScript SDF for floors and ceilings; one piece a spot, rarest kind first; worker threads, only while the camera is underground, within 96 m | Deterministic from the seed with nothing sent; 14 ms a cell off the main thread; no cost above ground |
| Cave decor light | Own shader lit as cave walls (no sun, 4 % sky); 8 pooled lights at the nearest crystals | With standard lighting stalactites showed lit against a black ceiling |
| Walls and collision | No wall decor, no collision | Kept simple; revisit after play-testing |

## Side branch `feature/tail-sweep` (owner request 2026-12-28): tail sweep and levelling

Design note `docs/design/tail_sweep.md`. Task 2 (the strike):

- **Measured from the hips** (`TailRules.hips`: half a body behind the middle, at the body's height); `CombatRules.tail_hits` is `TailRules.hits` (arc `tail_arc` either side of straight backward, reach `tail_reach`, anything within 0.5 m flat counts). `tail_reach` grows with the stage (`GrowthRules.LENGTHS`), `tail_damage` with strength (`STRENGTH`).
- **A press still cooling is not shown as a swing.** Unlike bite and claw, the tail's swing (`tail_anim`) starts only when the predicted cooldown (`ActionCooldowns.press`) accepts the press: a 0.6 s sweep that hits nothing would mislead. The request still goes to the server, which decides ("too fast").
- **Puppets** see it through `DragonState.FLAG3_TAIL` (third flags byte; still 32 bytes). The new `CombatService.request_tail` RPC changes the RPC table; the protocol goes to 40 once, in task 4 with the level op.
- **Action bar:** bite, claw, tail, ability circle, dig, display. The circle is no longer the middle item (three slots left of it, two right); the bar as a whole stays centred. `HudLayout` width comes from the slot count.
- **Sound:** the claw's swipe cue, a little quieter (no new sound yet).

Task 3 (knockback):

- **Size is the radius blows are aimed at** (`CombatRules.radius` for animals, `dragon_radius` for dragons): knock = `tail_knock` × clamp(attacker / target, 0.25, 1.5), for 0.35 s, fading.
- **One push at a time:** `StatusEffects.push` replaces a push already on the body (as the water jet always did).
- **Animals** keep to the ground when knocked (`CreatureMotion._knock` moves them flat); the "little lift" only shows on dragons. A killed animal is not pushed.

Task 4 (levelling):

- **Per-voxel writes** for a level op (`TerrainEdits._level`): spike `spikes/level_write.gd` showed `set_voxel_f` on the LOD terrain gives exact floors in voxels and collision and survives unloading; `VoxelTool.paste` of a buffer took ~40 ms against ~4 ms. Only voxels that change are written (a second sweep on flat ground writes almost nothing).
- **Ordered edits only once a level exists:** `EditLog.earlier_pending` returns -1 while the log has no level ops, so worlds of digs only pay nothing; with levels, an op waits for (or pulls in) every earlier pending op whose box overlaps it.
- **`covers` takes the whole band** (cut and fill): plants on the floor and ones the fill buries are both cleared.
- **No castle / farm / tree check:** the design note asked for digging's checks, but digging has none (only the world floor); levelling matches digging. Revisit with the owner if pads are cut under castle walls.
- **Protocol 40, edits format 2** (a format-1 file reads as is; an older game refuses a format-2 file instead of dropping level ops).

Task 5 (nest flatness):

- **Ring, not grid:** flatness is measured at the spot and 8 points 2.5 m round it (inside the fully flat part of a grown dragon's 3.6 m levelled disc), not on a 6 m square grid: the grid's corners lay outside the disc, so one sweep could never pass the rule. A young dragon's smaller disc needs a few sweeps.
- **Walls left out, drops counted:** a ring point inside rock (a cave wall) is skipped, so narrow caves are not "uneven"; a point over a drop deeper than `FLOOR_DROP` (4 m) counts as that drop.
- **`flatness_max` 1.5 m for every species** (the `NestDef` default; no species file overrides it yet), margin 1 m: a spot up to 2 m uneven can still be built on (score ≥ 0.5). 100 or more asks nothing.

Task 6 (upgrades, mp test):

- **Two new upgrade groups, `tail` and `sweep`** (one stat line each, as `group_of` wants): `heavy_tail` +12 % damage and knock, `long_sweep` +8 % reach (so the levelled disc too). Bite and claw's `strength` does not touch the tail.
- **A ready body rides out short terrain gaps** (`PlayerBody.GAP_TICKS` = 8): found by the mp test, a dragon on ground being re-meshed after an edit under it froze for ~11 ticks (1 not-ready tick, then `READY_TICKS` 10), which swallowed a sweep's knock and stalled the sweeper after every level. The old collision stays while a block re-meshes, so moving on is safe; a teleport still resets readiness, and a longer gap (real loading) still freezes.

## Side branch `feature/wing-gust` (owner request 2026-12-28): wing gust and knocked down

Design note `docs/design/wing_gust.md`. Task 1 (design):

- **No damage:** the gust is crowd control. It pushes and knocks down; only a thrown rider is hurt (its fall, `RideRules.throw_damage`).
- **Knocked down only under 0.75 of the attacker's size; dragons never:** an adult floors men, wolves, deer and cows, not most horses (task 3: 0.6 left deer standing; animal radii are length × 0.4, too coarse to tell a deer from a small horse); dragons are pushed only (a downed player dragon would need its own motion state and pose for little gain).
- **Riders thrown:** a gust that reaches a rider unhorses it (the horse bolts as a wild animal), then knocks it down. Human players riding are thrown the same way, without the horse dying.
- **Human players' push on the owner's machine** (they are client-predicted), sent by a `gust_hit` RPC like the tail's `tail_hit`; the server keeps the knocked-down time (weapons refused) and allows the push in the move check. The tail sweep uses it too, so human players are now pushed by it.
- **Two upgrade groups, `gust` (`storm_wings`: knock and down time) and `tempest` (reach)**, one stat line each as `UpgradeRules.group_of` wants (the ROADMAP had one `gust` group for both).
- **Protocol 41**, no save change (pushes and knocked-down times are not saved).
- **The server keeps a human player's knocked-down time in its `NetPlayer.effects`** (already stepped every tick for burning), not a new tick counter; `WeaponService.apply` refuses everything but letting go while it runs. The push widens the move check through `wind_slack` (task 4).
- **A thrown player rider from a standing horse is not hurt** (`RideRules.throw_damage` at the riding speed, as when the horse dies); NPC riders always lose 10 % (20 % at a gallop).

## Owner request 2026-12-28 (`fix/climb-legs`): sideways crawl and the test level

| Decision | Choice | Why |
|---|---|---|
| Legs crawling across | Turn a leg out by `atan(foot's place across / leg's height over the surface)`, the foot's travel across capped at half its sprawled reach (`ClimbPose.ACROSS`), steps capped in an ellipse and strides quickened to match (`ClimbPose.stride`) | The turn added the foot's travel (≈0.6 m) over the height (≈0.44 m) as radians: up to ±1.4 rad on a 0.8 rad sprawl, so with A or D every leg swung under the body and out the other side (measured −2.4 to +0.8 rad; now 0.48 to 1.0 on its own side) |
| A place to test | A flat test level (`--testlevel`, `TEST_LEVEL` in scenarios; docs/design/test_level.md) with a wall, pillar, roof, steps and ramps, no trees | Owner: trees often hid the dragon in screenshots of movement and abilities; test there first, then in the real world |
| How the test level is chosen | A reserved seed (−1) that `World` turns into `TestLevelShape` and a one-biome set | Peers already make terrain from the seed, so multiplayer works with no protocol change; real seeds are 1 and up |
| What it leaves out | Its one biome (the plains look) has no flora or ancient tree, and nothing else uses it, so castles, farms, roads, nests and wild dragons never appear | No special cases in those systems |

## Owner request 2026-12-28 (`feature/gecko-climb`): gecko climbing, rest and sleep

Design note: `docs/design/gecko_climb.md`.

| Decision | Choice | Why |
|---|---|---|
| Camera roll | Fully, upside down on a ceiling, 3rd and 1st person; no level-horizon option unless asked | Owner's answer |
| Steering on a surface | The look steers: W crawls where the camera looks along the surface, the body turns that way; A/D strafe | Owner's answer; one rule for walls, curves and ceilings |
| Body orientation | A full surface frame (normal + heading on it) instead of pitch and roll on the flat yaw; the normal averaged from a ray under each foot | A single centre ray's normal and a flat foot plane cannot follow curves or lie under a roof |
| Network | Climb normal (octahedral, 2 bytes) and heading twist (half float) in `DragonState` (32 → 36 bytes); resting and sleeping flags; protocol bump | A puppet's forward ray no longer finds the surface once the dragon can face along it |
| Head range | Yaw 2.1, pitch up 1.3, down 1.0 rad, in the chest's frame, everywhere | Owner: "follow camera aim" everywhere, far |
| Rest | Still on a surface for 1 s: no stamina cost, stamina recovers | Owner's answer |
| Sleep key | Z (`tail`) sleeps only while resting on a surface; elsewhere it stays the tail sweep | Owner chose Z; it is already the tail key |
| Sleep gains | Food and water × 0.5, stamina and health recovery × 2 | Owner's answer |
| Waking | Z or any damage (also losing the surface, death); move keys do nothing asleep | Owner's answer; a hit never lands on a dragon stuck at × 8 |
| Time × 8 | While every player is a sleeping dragon (also multiplayer); only the clock speeds up | Owner's answer; vitals stay per real second, so sleep costs little food per game hour |

## Fix branch `fix/staging-scenarios` (2026-12-29): scenarios failing on staging

| Decision | Choice | Why |
|---|---|---|
| Aiming at a tree | The crosshair's ray and a dragon's shots stop at forest trunks (climbable trees, within 80 m) | Most likely since the crosshair fix (not bisected), a rock aimed at a trunk went to the ground behind it and the tree was never knocked down (`world_effects`) |
| Other shots | Archers', catapults' and human players' shots still pass through trunks | Unchanged balance; they aim at dragons, and the trunk test costs a cell scan per tick |

## Owner request 2026-12-29 (`feature/cave-test-level`): cave test level

| Decision | Choice | Why |
|---|---|---|
| A place to test caves | Cave test levels (`--cavelevel[=<n>]`, `CAVE_LEVEL := <n>` in scenarios; docs/design/cave_level.md): rock under a flat surface with one cave system of rooms and tunnels | Owner: test the growth stages in caves, different systems from a seed |
| How a cave level is chosen | Reserved seeds −1000 − n, turned into `CaveLevelShape` by `World` | As the flat test level: peers already make terrain from the seed, so multiplayer needs no protocol change |
| Shape | A laid-out graph of rooms and tunnels (stretched spheres and capsules, flat floors, wandering walls), not noise caves | Every level has every tunnel width (crawl, narrow, wide, grand) sized to the stages, and every room is walkable for an adult; noise cannot promise that |

## Owner request 2026-12-29 (`feature/night-vision-fp-clip`): head out of walls, night vision

| Decision | Choice | Why |
|---|---|---|
| First-person view in walls | The eye is swept as a 0.15 m sphere from inside the collision capsule to the head and stops at the terrain (`HeadClearance`) | The head does not collide, so posing alone cannot promise the view stays out of rock; the sweep can |
| The head itself | The local dragon's neck pulls in (bone offsets shrink to 35 %) while the snout would be in the terrain, and stretches out once clear | Owner: keep the head from clipping; cheap (sphere casts for one dragon), no neck physics |
| Night vision | Key G, free toggle for every hatched dragon; a view on this machine only (neutral ambient light, also on cave rock through the `night_vision` shader global; fog thinned to a 60 m reach; a little less colour), not networked; owner play-test: not green, must see further | It changes only what this player sees; no new protocol or save state |
| Its upgrade | Night eyes (group `night`): +20 % a rank to how long a charge lasts | Owner play-test: the first level is bright enough; buy time, like the hunt sense |
| Night vision use | A charge: 30 s, refills fully in 60 s, starts with a quarter back; kept on the client | Owner: like the hunt sense, it must regenerate; a view only, so no server state |
| HUD | An action bar slot (eye icon, its key, charge sweep, seconds) | Owner: shown like the others with its key |
| Dragon cave glow | Removed; the eyes glow instead (emission on an eye mesh, by darkness) | Owner: the glow is not needed now; eyes that glow without lighting the area |

## Owner play-test 2026-12-29 (`feature/target-highlight`): targeting look

| Decision | Choice | Why |
|---|---|---|
| What R would pick | Glows softly with the hunt sense's see-through overlay, no ring or name scroll | Owner: like the hunting vision, not a box with a name |
| The target held | Glows brighter; an edge circle only while off screen; "Name, m" over the action bar (over the R hint) | Owner: stays highlighted after R; no box in the middle of the screen |
| The R hint | "[R] Target ..." over the HUD's backplate | Owner: a press-R message at the bottom |
| Targeting range | Keen senses scales it (`target_range` in the `senses` group; keep range in proportion) | Owner: hunting level upgrades should increase targeting range |

## Owner rule 2026-12-29: test levels first in scenarios

| Decision | Choice | Why |
|---|---|---|
| Where scenarios run | On the flat test level or a cave level whenever possible, optional world services off; the full world only when the scenario needs it (reason in its doc comment) | Owner: scenarios take too much time; a test level loads far faster |
| Old scenarios | Moved to a test level when next touched (only 4 of 148 use one today) | Spreads the work; a dedicated pass can be done on request |

## Owner play-test 2026-12-29 (`fix/movement-smoothness`): uphill spin

| Decision | Choice | Why |
|---|---|---|
| Bumps on a steep slope | A face with a floor over it no higher than 0.75 × leg length out of the slope is a step: hop up it on the feet (walking) or ignore it (flying), never grab it | Grabbing each bump turned the dragon to face into it and stood it up the face for a moment: the owner's "spins round 180 every few steps" |
| Step height | Measured against the slope under the feet, not from the feet | Up a 40° hill the ground 2 m ahead is already 1.7 m higher; that is the hill, not a step |
| Testing it | A rocky 40° hill (`hill_40`, four rocks) on the test level; `uphill_heading` | Owner: small test areas, a steep hill for the spin test |
| The spin that was left (owner's movelog, CavesTest) | A contact from the move counts as a roof only when it touches above the capsule's centre (`DragonClimb.is_roof`) | Sprinting up a 42° slope the physics reported, for one tick, the slope itself turned over (normal y −0.76, at the feet) as a ceiling. The roof grab took it: one tick of `CLING` facing into it (heading 2.71 → −0.39), then back on the ground facing backwards at 4 m/s, turning round again. Five times in 25 s |

## Owner play-test 2026-12-29 (`fix/movement-smoothness`): stutter

Measured on the reference machine (GTX 1080 Ti), real renderer. `flythrough` (60 s at 40 m/s, vsync off) had slid back since the Phase 13 pass (then 0 frames over 16.6 ms, avg 1.4 ms): avg 3.8–5.5 ms, **57–170 frames over 16.6 ms**, worst 26–84 ms; `perf_full`'s flight 44–104 frames a minute over 12 ms (new hitch list in its notes), our own parts < 3 ms in each. With terrain collision off: 5–6 frames over 16.6 ms. With collision on the finest detail level only: 13–24, worst 24–34 ms. On the test level with vsync on (`motion_smoothness`) the drawn dragon moves evenly (run 11.0 ± 0.1 m/s a frame; the interpolated body is smooth) and nothing repeats; once a run, a long first frame (50–66 ms) with no pipeline compile counted.

| Decision | Choice | Why |
|---|---|---|
| Terrain collision | Finest detail level only (`collision_lod_count` 2 → 1: within `lod_distance` of a viewer, 64 m at medium) | Building collision for the second level was the worst stutter in flight. No body ever stood on it: bodies only move where the finest level is meshed (`World.is_collision_ready`) |
| Far aiming | The crosshair's ray, meeting no collision, marches the terrain's SDF to `AimRules.FAR` (`AimRules.terrain_hit`, 2 m steps, then halved down) | Shots and breath at a hillside 64–150 m off still aim at it; projectiles already hit the SDF, not collision |
| Server (`run_perf_server.sh`, 4 bots 2 km apart) | 2.49 ms per tick average, 60 ticks/s held, with 185 animals and 8 NPC dragons (the Phase 13 pass: 1.45 ms with 117 animals); its worst tick was not clean (another test ran alongside) | Fine; no server change |
| Left as is | The remaining slow frames (meshes arriving) and the one-off long first frame | Engine-side; the voxel main-thread budget was already tuned (3 ms) |

## Owner play-test 2026-12-29 (`fix/movement-smoothness`): air turn jitter

| Decision | Choice | Why |
|---|---|---|
| A player's heading in flight | Eases toward the look at 8/s (`DragonMotion.AIR_TURN_EASE`), within the air turn rate; on the ground, swimming and for bots unchanged | A slow mouse moves the look by whole counts, unevenly per tick; the heading followed each tick exactly, so the turn rate (which sets the bank and the tail's swing) jumped. Measured (`air_turn_smooth`, 1.5 counts a frame): bank change per frame 0.0128 → 0.0026 rad, heading rate jitter 0.128 → 0.016 rad/s, same mean turn. The cost: the heading trails a turning look by its rate / 8 (0.06 rad at 0.5 rad/s) |

## Testing overhaul 2026-12-29 (`feature/test-overhaul`): faster checks

Measured first: the full check took 5547 s (92 min). Starting a game process costs only ~2.5 s; scenarios spent their time waiting in real time, one after another, and ~139 of 151 loaded the full world.

| Decision | Choice | Why |
|---|---|---|
| Parts side by side | `tools/check.sh -j N` (default half the cores, at most 8); slowest parts first; each game its own `user://` (`out/run/<part>/data`, ancient tree cache linked in); logs in `out/run/<part>.log` | 16 mixed scenarios + unit tests: 391 s at `-j 1`, 122 s at `-j 4`, 85 s at `-j 8`, all green. Separate `user://` keeps options and saves from clashing; the tree cache is written aside and renamed so no game reads half a file |
| One process per scenario | Kept | Startup is ~7 % of a scenario; fresh processes keep scenarios isolated and repeatable. Speed comes from parallel runs and fast game time instead |
| Fast game time | Opt-in `const FAST := true`: `tools/run_scenario.sh` adds `--fixed-fps 60` (no real-time sync). `FAST=1`/`FAST=0` force it | Test-level scenarios run 3–8× faster (gecko_climb 34 → 4.4 s, uphill_heading 22 → 3.9 s), 18 of 18 runs green |
| Not for the full world | FAST only on test and cave levels | On the full world the dragon outruns terrain streaming (voxel threads load in real time): `stamina` failed to take off 3 runs in 4. The test levels are loaded at once |
| Timing in scenarios | `Scenario.game_seconds()`/`game_msec()` (physics ticks), not `Time.get_ticks_msec()`, for what happens in the game; wall clock only for loading and frame cost | Under FAST the clock and game time differ. The runner's timeout and the `wait_for_*` helpers stay wall-clock |
| Which scenarios moved | Those that need only flat ground and what they spawn by command (45); the rest need castles, farms, nests, mothers, wild territories, water, plants or trees | Classified one by one; moving more needs test-level content first (nest spot, pool, plants, a tree: added on `feature/test-level-features`, 25 more moved) |
| Tags | `const TAGS`: `smoke` (fixed core check, fast), `visual` (screenshots matter), `world` (needs the full world) | A core check that does not depend on what the last task touched; one place to see which scenarios still load the world |
| Screenshots | Only in `visual` scenarios | They cost nothing headless but filled `out/` and gave Claude pictures where numbers say more |
| Failures beside others | Rerun once alone; passing then = FLAKY | Real-time full-world scenarios can lose time under load; a flaky one should not read as broken, nor be hidden |

## Test-level content 2026-12-29 (`feature/test-level-features`)

What kept ~27 scenarios on the full world: a nest spot, water, plants, a tree. See docs/design/test_level.md.

| Decision | Choice | Why |
|---|---|---|
| Nest spot | A desert zone (x 180–300, z −60…60): the shape's climate there is warm and dry, and the test level's biome set has a bare copy of the real desert, picked by the real `BiomeSet.classify` | The nest rules (home biome, warmth, water) pass for real; nothing in `NestRules` knows about the test level, so no bypass can reach real play. Only fire (the default dragon) has a home there; other species would need their own zone |
| Water | A round pool south (centre (0, 130)) cut into the ground height; the water is the sea plane | Water depth everywhere is `SEA_LEVEL − height`, so a dip below 0 is all it takes: swimming, drinking, fish depth and ice all work as on the sea. A height (2D) dip, not an SDF hole, so `height_at`/`water_depth_at` see it |
| Placed plants | `TerrainShape.placed_flora(cell)` (empty in a real world); `FloraScatter.scatter` puts them first in their cell | One hook, so drawing, finding, eating, burning, climbing and harvest keys all work with no other change. Real worlds place none, so their plant indexes (saved harvest and fire keys) are unchanged |
| No GENERATOR_VERSION bump | Left at 2 | Only the test level's shape changed; it plays unsaved unless `--save` is given, and bumping would refuse every real-world save |
| Ancient trees (`feature/test-level-more`) | `TerrainShape.placed_ancient_trees()` (empty in a real world); when any are placed, `AncientTreeSites` uses only them (one per 1024 m cell, foot as a rolled tree's, no other checks). The test level places one of each of the 7 kinds in a row from the great oak at (0, −2600) east | One hook, so `AncientTreeLayer`, `tptree`, `terrain_sdf`, climbing and nests all work unchanged. All past the 2048 m view distance from the spawn (plus reach), so no other scenario bakes or loads a tree |
| Zones of a biome that matches anything | A zone's biome copy matches only its zone's moisture (± 0.05) and sorts before the bare biome | The plains and forest match the bare level's climate too; a plains zone (round the great oak, for an earth nest in its crown) would otherwise tie with the bare biome or a forest one take the whole level |
| Castles (`feature/test-level-more`) | `TerrainShape.placed_castles()` (empty in a real world): `CastleSites` returns the placed castle of a cell, through the real `try_spot` (a failing spot is an error); `TerrainShape.rolls_sites()` false on the test level stops rolled castles and wild dragons' territories | The plains patches made the seed roll a fort and a wild earth lair onto the test level; the lair then kept the placed castle out (400 m clearance). Farms and roads are left to their usual rules from the placed castle. Design: `docs/design/test_level_castle.md` |
| Wild territory (`feature/test-level-more`) | `TerrainShape.placed_territories()` (empty in a real world): where `rolls_sites()` is false, `Territories` gives the placed territory of a cell (species, stage, brain seed as placed; lair on the ground, no other checks). The test level places one earth adult at (−1500, 0) | `WildDragonService`, the `wild` command and despawn/respawn work unchanged; the seed's rolls stay covered by `test_territories`. Far enough west that the spawn, castles and tree row never bring it in |
| More pools | `POOL_CENTRES`: the first pool, one 200 m south of the great oak (0, −2400), and an oasis just north of the desert (240, 100), all the same profile; `ground_at` and the voxel graph take the lowest | A nest needs water within 300 m (`NestRules`), and the species' nest site (`NestSites`) wants it within 120 m: with the oasis the fire nest is no longer the dry fallback, so the hatchling can walk to water (`new_game`) |

## Unit test speed 2026-12-29 (`fix/unit-test-speed`)

`tools/test.sh` had grown from 4.5 s (2026-11-15) to 30.7 s: ~2.5 s of it is Godot compiling the project per process, the rest test code spread over many scripts (top 30 ≈ 20 s, the other 144 ≈ 3 s). GUT itself waits for nothing.

| Decision | Choice | Why |
|---|---|---|
| Sharding | `tools/test.sh` with no arguments splits the scripts over `TEST_SHARDS` Godot processes (default 4; `1` = one process as before), balanced by each script's wall time in the last run (`out/unit_test_times.tsv`), each with its own `XDG_DATA_HOME`; one merged `Passing Tests` / `Failing Tests` summary, exit 1 and that shard's output when one fails. Any GUT argument (`-gselect=` …) runs one process unchanged | 30.7 → ~9 s wall on the 16-core machine (6 shards ~8 s). The default stays 4 because check.sh runs unit tests beside up to 8 scenarios |
| Slow rule code | Fixed in the rule class, never by checking less: `FarmPaths.clear` grows the layout's boxes once and checks only those near the walk (test_farmer 5.7 → 1.0 s); `SoundSynth` hoists its wave switch and skips `pow` without a sweep (bit-identical samples), `SoundBank.warm` runs one pool job a take and encodes off the main thread, the content-sound test renders on the pool (3.3 → 1.6 s); wiki tables built once per `apply` run | Also speeds the game (farm paths, the sound warm-up at start) |
| Rule for new unit tests | A unit test script should take well under 0.5 s: no sims of in-game days at 60 steps a second, no full-content loops that redo the same work, and no waiting on real time or frames. A slower check belongs in a scenario | The suite grew 7× in six weeks from a few heavy scripts |

## Testing overhaul 2026-12-29 (`feature/test-bridge`): live-game bridge

| Decision | Choice | Why |
|---|---|---|
| How Claude drives a running game | Our own bridge: the `TestBridge` autoload (`--bridge[=port]`, TCP on 127.0.0.1, one JSON line per request), `tools/game.sh`, and a stdlib Python MCP server (`tools/mcp/dragonlife_mcp.py`, `.mcp.json`). docs/design/test_bridge.md | The third-party Godot MCP servers do not fit: godot-mcp-pro, Beckett and GDAI need the editor open; Coding-Solo/godot-mcp only runs the project and reads its log; godot-mcp-runtime needs a display and knows none of our ~112 console commands or state. Ours is ~900 lines, no new dependency, reuses `DebugConsole`, and works headless |
| What Claude looks at | JSON (`state`, `cmd`, `eval`) first; `shot` (640×360 PNG, windowed only) when the picture itself is the question | A screenshot costs ≈ 1,500 tokens and is imprecise; JSON is exact and ≈ 100–800 tokens |
| Threads | The socket is polled in `_process`; every op runs on the main thread | No locking around game state; same as the console (ServerConsole reads stdin on a thread but runs commands deferred for the same reason) |
| `eval` | Godot `Expression` over `main`, `session`, `world`, `dragon`, `body`, `tree`; debug builds only | Reaches any field without a new console command; kept out of release builds |
| Scenarios | Unchanged; `run_scenario` is offered as an MCP tool beside the live game | Scenarios are the regression suite; the bridge is for exploring |
- **Humans walk round their castle's walls** (2026-12-29, `feature/test-level-more`): outside its castle, a human whose straight way to its goal crosses the footprint goes by the corners `HumanBrain.ROUND_MARGIN` (6 m) out, the shorter way round (`HumanBrain.round_walls`). Before, a raider or sallier just out of the gate with its goal behind the castle turned back in through the gate and never left.

## MCP tools to their full extent (2026-12-30, `feature/mcp-tools`, owner request)

The owner asked whether the MCP server was used to its full extent. It was not: one live probe was on record, Claude ran tests through Bash, the dragon could not be driven live (writing `dragon.input` through `eval` is overwritten by the PlayerController every tick), and a step ran in real time.

| Decision | Choice | Why |
|---|---|---|
| Driving the player live | Bridge op `input`: `Input.action_press`/`action_release` of InputMap actions, held for `n` ticks or until released; `look` sets the camera's yaw/pitch | Goes through the same PlayerController as a person's keys (dragon or human, rebinding irrelevant); no second input path to keep in step. A bridge game counts the mouse as captured so `bite`/`claw` work headless |
| Fast time live | `--fast` = `--fixed-fps 60` + `--lockstep`: paused between requests once ready, unpaused only for `step`/held `input`; frame rate capped at 60 while paused | Fast alone races through game days between calls (seen: the dragon starved in two minutes); lockstep makes a live probe repeatable. Test and cave levels only, as FAST scenarios |
| Waiting for something | `step` takes `until` (an Expression checked after each tick) and `state` (the state in the same answer) | One call instead of a loop of step/state calls |
| Tests through MCP | `run_unit_tests`, `run_check` (quick/core; full only with `full=true`), `run_scenario` `brief`, `wiki_check`; each returns a short summary (counts, failing lines, FLAKY/HUNG/FAILED) | Whole GUT and check logs cost many tokens; the protocol's quick check is now one call. The full check stays the owner's call |
| Claude's default | CLAUDE.md: tests through the MCP tools, behaviour questions by a fast live probe before reading code to guess | The tools exist to be used; the catapult flake (2026-12-30) was found by reading code where a probe would have shown it |

## MCP gaps closed (2026-12-30, `feature/mcp-gaps`, owner's pick)

| Decision | Choice | Why |
|---|---|---|
| Live multiplayer probing | `game.sh start --server` / `--connect` with the bridge in each process; MCP `game_start_mp` (server on bridge port 24610, clients 24611..); real time only; `state` lists `players` | One bridge per process reuses every op unchanged. Lockstep across processes would pause one peer's network while another runs |
| Probe to scenario | Requests journalled by the client (`game_bridge.py`), turned into a `ProbeScenario` by `probe_scenario.py` (`game_save_scenario`); met `until`s and true/false evals become checks | Recording in the client covers `game.sh` and MCP alike and leaves the game untouched; the replay uses the bridge's own semantics (InputMap keys read by the PlayerController, the same Expression inputs) so a probe and its scenario behave the same (probe_replay: 15.28 m vs 15.33 m walked) |
| Perf and export | `run_perf`, `run_export` MCP tools; the Bash guard refuses `run_perf_server.sh` and `export.sh` | Same rule as the tests: short summaries instead of logs |
| Full-world flakes (2026-12-30) | Loading waits default to 90 s wall clock (`Scenario.LOAD_WAIT_SECONDS`, was 30); `save_reload` digs 6 game seconds and on to 8 edits (was 6 s wall clock); scenarios with headless CPU-time limits (`perf_full`, `fauna_spawn`) declare `const ALONE := true` and `check.sh` runs them alone after the side-by-side parts | In the full check of 2026-12-30 flythrough, ambience and save_reload ran out of wall-clock time under -j 8 (60–89 s against 31–52 s alone), and CPU budgets measured beside 7 other games mean nothing. A long wait costs nothing when loading is quick; running alone costs about 90 s, which the reruns after a flaky failure already cost |
| Wind sound (2026-12-30) | Three baked loops (breeze, rush, howl) set by the air speed past the ear (the local body's velocity against breeze + storm wind, times exposure: 0.6 on the ground, gone half way into a cave) and the storm wind's own speed for the howl; levels and pitches glide; silent loops paused | Owner: the single always-on hiss was annoying. Air speed is what a flier hears and makes a storm loud even standing still; three loops at 4 measurements a second cost ~nothing, where a real-time filter per frame would cost a bus effect and still sound like one noise |
| Rain sound (2026-12-30) | A soft drop patter (`rain`, new synth wave `drops`) in any rain, a downpour loop (`rain_heavy`) only by storm strength; both quieter than before, duller in a cave and gone from 25 m below the surface | Owner: the rain was too loud and annoying. Ordinary rain weather is rain 1.0, so it always played the one loud loop; real rain is mostly the ticks of drops, and only a storm should pour. Baked once, so no cost in play |

## Nests in every kind's ancient tree (2026-12-30, `feature/tree-crown-nests`, owner request)

- The crown floor is a flat disc (`AncientTreeShape.Kind.DISC`, top at the crown height, 3 m rounded rim) instead of an ellipsoid's dome: the giant fir's leader left only a sloping ring (12 flat spots, 2.6 m uneven where you come out). Fir `floor_radius` 22 m. Grids keyed by `VERSION` 4.
- In the crown of an ancient tree growing in one of the species' nest biomes, land, warmth and water count as met (`NestRules.in_own_tree`); flatness and spacing still count. Chosen over measuring water and warmth from the tree's foot, which still failed for most swamp, coast and volcanic trees (no water within a water dragon's 45 m or a fire dragon's 400 m; volcanic highlands too cold). Another land's tree keeps the Phase 30 rule (shelter only). Numbers in docs/design/ancient_trees.md, "Nests in every kind's tree".

## Redwood forests, vines and more trees (2026-12-30, `feature/more-trees`, owner request)

- Redwood forest is a biome of its own (findable, own ground colour, own mix), not a variant inside the forest, cut out of the forest's cool damp part only. `GENERATOR_VERSION` stays 2 although biomes and flora changed: nothing saved moves (`docs/design/trees.md`; guarded by `test_redwoods_grow_only_where_forest_was`). Players of one multiplayer game need the same build, or they see different trees.
- The elder redwood is the elder oak's shape in red bark: a new shape could bury nests already saved in a crown.
- Redwoods are ordinary flora at a big scale (4.5–7.5), so climbing, shots and fire work unchanged.
- Vines are part of the tree's mesh: no sway, no climbing. Cheap (under 240 triangles a tree).
- Old kinds thinned, so tree counts stay about the same. More kinds mean more draw calls: +0.3 ms a frame at the default 640 m, +3.6 ms at 3072 m; accepted for now.
- All trees burn and char (owner rule 2026-12-30): one charred mesh per mesh kind, drawn as one MultiMesh per kind of tree burnt; the breath test meets a tree at the height the breath passes its trunk, at most 4.5 m wide, instead of at its middle.

## Thicker storm base (2026-12-30, `feature/storm-base`, owner request)

- Only the shelf clouds grew (186 → 940 m on average, five times); the columns keep their number, places, sizes and colours (owner: "Leave them as they are"), so they stand some 1–2 km out of the base instead of 2–2.7 km.
- The base grew upward, not down: its underside stays 330–420 m up, so there is as much room to fly under a storm as before. Flying up through it is longer in blind cloud.
- Dark from afar by less haze on the base only (`CloudDef.haze`), not by darker colours alone: the haze turned even black clouds sky blue.

## Mating call from far off (2026-12-30, `fix/mating-call-range`, owner request)

- The call reaches 200 m (was 40) and R targets dragons from as far: past the 120 m at which a wild dragon notices the player, so it can be called before it warns. Raising the call's reach alone would have changed little: R picked nothing past 80 m, and only a dragon already warning the player heard a call.
- The called dragon comes to the player rather than waiting to be approached; gifts must be dropped within 5 m of its mouth.
- A call calms an attack that came from overstaying a warning, never one the player started by striking.

## Forest fog (2026-12-30, `feature/forest-fog`, owner request)

- Drawn by one screen-filling shader of our own, not Godot's volumetric fog or a stack of see-through sheets: it can follow the land and the woods, have a low-poly top and open gaps, costs about 1 ms at 1080p at worst, and nothing when there is no fog.
- Worked out from the seed, clock and weather on every machine: no network or save change.
- "Lots of trees" is trees per hectare in the biome's own numbers, not a list of biomes.
- It hides whoever stands in it: noticed from 20 m at its thickest, through the way steam already hid a dragon from animals, now also for wild dragons. Castle and farm humans use the same senses, so it hides from them too. A gust's gap gives you away. Night vision does not see through it.

## Far trees joined (2026-12-30, `fix/far-tree-groups`, owner: "My frame rate is dropping while I'm playing")

- Far tree cells are joined into blocks of 4 × 4 per kind, instead of lowering the tree distance or thinning the trees: the forests look the same and the 3072 m setting costs about what it did before the new kinds came in, or less. Near blocks stay by cell for culling.
- `FloraLayer` keeps each cell's plants itself (`_buffers`), relative to the block's corner, so joining is only appending. A block changes over within one frame.

## Grass list on a worker thread (2026-12-31, `fix/grass-list`, owner: "lets fix the grass first")

- The tile list (6-8 ms every 6 m) is worked out on a worker from a copy of the blocks' tile data and drawn a few frames later, rather than spread over frames: simpler, and the list is always whole. In fast flight the camera is a metre or two further on by then; the detail levels' slack covers it.

## Tree list on a worker thread (2026-12-31, `fix/tree-list`, owner: "Continue with the performance work")

- `FloraLayer.list_cells` (which cells to scatter, which to drop) runs on a worker from a copy of the keys, as the grass list does, rather than keeping the queue up to date by strips as the camera moves: the whole list each time, so no cell can be forgotten. What it drops and queues is checked again against the camera when used.
- `RoadNet.prepare` works out one castle, farm, plot set or ancient tree a call; `FloraLayer` starts cells for at most 1 ms a frame and goes on next frame. Not moved to a worker: the sites' caches are shared with the rest of the game. One piece still takes 4 to 9 ms. With nothing shown yet (a new game) there is no limit, so the first trees come as soon as before.

## Leafy trees (2026-12-31, `feature/leafy-trees`, owner: "it looks amazing so we have to implement it")

- Leaves are opaque single triangles made in code, not textured cards: they match the grass and the flat low-poly look (rule 8), need no see-through drawing, and grow on any kind of tree from its bare shape.
- The old flat crown is left out of trees within 250 m (owner, 2027-01-01) and dark leaves inside the crown close the gaps; further off it stays as the inside, where it cannot be made out and is cheaper than the leaves it would take.
- Levels of detail instead of pictures of trees far off: a tree past 700 m is about 110 triangles, and the graphics card has room. The number of draw calls, what limits the game, stays the same.
- An option of its own, *Leafy trees*, beside *Tree distance*: the owner asked to set how far trees stay leafy. Default 500 m; "All trees" is the highest.
- Options file version not raised: a file without the value gets the default.
- The Options screen scrolls when the window is too low: at 1280 × 720 the new row pushed Back and Apply off the screen.

## Scent compass (2027-01-01, `feature/smell-compass`, owner request)

- Both the compass line and the markers are parabolas open at the bottom; the owner's words fit either. `scent arch 0` makes the line straight.
- Moods are worked out on the server, which alone knows a wild dragon's mind, and sent twice a second when they changed (`PROTOCOL_VERSION` 44); directions and distances are the client's own, so the compass turns smoothly.
- A dragon that has not noticed the player smells of how it would take it in its territory: red warns before the fight, not during it. Attack comes before courtship.
- Range 300 m in the first version.

## Scent range 1000 m (2027-01-01, `feature/smell-range`, owner: "I am thinking of making it a constant and remove it from the upgrades. Lets make it 1000m for now")

- No upgrade: `ScentRules.RANGE` is the same for every dragon.
- Wild dragons past 600 m are not in the game, so their lairs are smelled instead, from the seed. Bringing the dragons in at 1000 m would mean about 2.8 times as many of them, each thinking and moving every tick, and a higher `MAX_LIVE` (6); the lairs cost next to nothing. At most one new territory cell is worked out per look.
- A marker's height goes with the cube of nearness (was the square), so the last 300 m still show clearly on the longer range.
- `PROTOCOL_VERSION` 45 (lairs in the message).

## Call wheel on T (2027-01-01, `feature/call-wheel-key`, owner: "I want R to target and T to toggle the dragon call selection wheel")

- R acts on the press, however long it is held; the 0.25 s tap-or-hold rule is gone. T was free before.
- T toggles, so letting go of a key can no longer send the call: the bite button sends it, and T closes the wheel without sending.
- T does not target by itself: with no dragon targeted it says so. R and T keep one job each.
- A saved rebinding that already used T is kept, and the wheel takes the key that became free. Without this the whole saved set would be dropped for sharing a key.
