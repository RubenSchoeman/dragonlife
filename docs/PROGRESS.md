# Progress

## Resume prompt

Paste this after `/clear` to continue:

```
Continue DragonLife. Read docs/PROGRESS.md first, section "Branch feature/mcp-tools". That branch is finished and pushed (live input, fast lockstep games, test tools in the MCP server); the owner opens its pull request into staging, and Claude Code must reconnect the dragonlife MCP server (/mcp) to see the new tools. Use the MCP tools for tests and live probes. Ask the owner what comes next: Phase 32 (trade), the engine-side slow frames as meshes arrive, or nest_build off the full world. Tell me when to clear the context again.
```

## Branch `feature/mcp-tools` (2026-12-30, from `staging`, owner request: use the MCP server to its full extent)

Owner asked whether the MCP server was used fully. It was not: one live probe on record since 2026-12-29, Claude ran every test through Bash, the dragon could not be driven live (`eval` on `dragon.input` is overwritten each tick, measured), and steps ran in real time (120 ticks 2.0 s). Decisions: docs/DECISIONS.md, "MCP tools to their full extent".

- [x] Bridge: op `input` (press/release InputMap actions as the player's keys, `look` turns the camera, `n` holds them that many ticks; a bridge game counts the mouse as captured, so bite/claw work headless); `step` takes `until` (an Expression) and `state`; `--lockstep` (paused between requests once ready) and `tools/game.sh --fast` (lockstep + `--fixed-fps 60`). Probed: W 120 ticks walks 9.5 m in 0.12 s of wall clock; idle 2 s leaves the tick unchanged; flap + `until` "airborne" stops after 3 ticks; bites counted. Unit tests in `test_bridge_request` (+3).
- [x] MCP server: `game_input`, `game_step` `until`/`state`, `game_start` `fast`/`lockstep` (fast refused on the full world), `run_unit_tests` (counts + failing lines only, colour codes stripped), `run_check` (summary lines; full check only with `full=true`), `run_scenario` `brief`, `wiki_check`. Tested over JSON-RPC (a test made to fail, a quick check, a fast game session).
- [x] Docs: CLAUDE.md (tests through the MCP tools, fast live probes before reading code to guess), test_bridge.md, testing.md, DECISIONS.md.
- Quick check `test_level_climb dragon_walk` and `--tag smoke` green (1600 unit tests). **The new tools reach Claude Code only after the server reconnects (`/mcp`) or a restart.** Pushed; the owner opens the pull request into `staging`.

## Branch `fix/scenario-flakes` (2026-12-30, from `feature/test-level-more`: the three open flakes)

Made from `feature/test-level-more` (not `staging`): the scenarios it fixes are on the test level only there. **Merged into `staging` 2026-12-30** with it (PRs #27 then #28; that brings in `feature/test-bridge`, `feature/test-overhaul`, `feature/test-level-features`, `fix/test-overhaul-bugs` and `fix/unit-test-speed` too). `staging` after the merges is the same tree as this branch; `--tag smoke` passed on it (38 s). Not merged, on purpose: `fix/staging-check-notes` (old PROGRESS notes, already in), `main` (only merge commits from staging), `feature/splinter-dragon` (not used, see DECISIONS). The merged branches are not deleted (owner's call).

- [x] `siege`: the fast checks use the mean of two fast laps (`FAST_LAPS`, owner's pick of: loosen, two laps, leave). Per-lap notes `fast_0`, `fast_1`; `fast` is the mean (hit rates over both laps' shots). 3/3 green; one run: fast laps 27.3 and 15.6 arrow loss (mean 21.5) vs 57.3 slow.
- [x] `catapult` "throws no more": cause found. After `siege nocrew` the castle posts its free footmen to the crewless catapult (`GarrisonService.assign_crews`, by design in docs/design/siege.md); the big castle has 10 footmen, 4 crew, so 6 free. All 6 were posted in every run; it passed only when none ran in within 15 s. The scenario now kills anyone posted to it during the wait (note `recrewed`, 6 each run). 4/4 green. Game unchanged.
- [x] `raid` "Castle 0_0 will raid the nest ({ })": not reproduced (the raid rules are deterministic; the nest spot is 200 m from the castle). Hardened: `_put` waits in wall-clock time for the ground's collision after the 2.7 km jump (as human_ride), and a failure now notes `nest_found` (nest, spot and dragon positions, distance vs `raid_range`, humans left, raids ratio, `raid info`). Green twice beside 11 other castle scenarios at `-j 8` (27 s).
- Only scenario files changed, so no smoke or full check was asked for.

## Branch `feature/test-level-more` (2026-12-29, from `feature/test-overhaul`: more scenarios off the full world)

The 68 full-world scenarios by what the test level lacks (seconds from the full check at `-j 8`): castle + farm + road ~27 (~1600 s), wild dragons 6 (~640 s), ancient tree 6 (~300 s), mother / new life 4 (~330 s); the rest truly need the world (worldgen, biomes, flora, water, weather, clouds, sky, grass, caves, flythrough, perf, save_reload, fauna_spawn) or are already short. Owner picked wild dragons first.

- [x] Wild dragons: `chased`, `wild_aggression`, `fight`, `wild_hunt`, `nest_danger` on the test level (TEST_LEVEL + FAST, `world` tag dropped, `game_msec()` timing), each 3/3 green. No new level content: `WildDragonService.spawn_at` puts the lair anywhere. The lairs of chased, wild_aggression and fight sit on open ground at (120, 200) (`LAIR_FROM_OPEN_GROUND`): at the spawn the pillar (30, 0) stood on the chase line and under the player 30 m east. wild_hunt drinks at the pool; nest_danger's fire egg is in the desert nest.

| Scenario | Before (s) | After (s) |
|---|---|---|
| chased | 140.2 | 11.4 |
| nest_danger | 101.0 | 9.1 |
| wild_hunt | 87.4 | 10.8 |
| wild_aggression | 79.5 | 8.9 |
| fight | 62.8 | 5.5 |
| **Total** | **471** | **46** |

All five side by side: 14 s at `-j 8`. `chased` and `wild_aggression` were FLAKY in the full check. `world` tags 68 → 63. `--tag smoke` green (40 s, 1590 unit tests).
- [x] Ancient trees: `ancient_tree`, `human_climb`, `cat_climb`, `tree_kinds`, `tree_nest` on the test level, each 3/3 green. New level content (DECISIONS "Test-level content", design note test_level.md): one ancient tree of each kind placed in a row from a great oak at (0, −2600) (`TerrainShape.placed_ancient_trees`, `AncientTreeSites` uses only placed trees when there are any), all past the view distance from the spawn so nothing else bakes them; a plains zone round the great oak and a second pool 200 m south of it, so an earth dragon's nest in the crown passes the real rules. A zone's biome copy now matches only its own moisture. Unit tests in `test_test_level` (trees, plains patch, both pools in the graph parity test).

| Scenario | Before (s) | After (s) |
|---|---|---|
| human_climb | 110.0 | 10.0 |
| cat_climb | 93.8 | 10.9 |
| tree_kinds | 44.3 | 7.4 |
| tree_nest | 38.8 | 6.1 |
| ancient_tree | 20.2 | 4.9 |
| **Total** | **307** | **39** |

All 94 scenarios off the full world + 1592 unit tests green twice after the change, 113 s each at `-j 8`. `world` tags 63 → 58. `tree_raid` stays with the castle group (it needs a castle near the tree).
- [x] Mother / new life: `life`, `mother`, `new_game`, `dragon_combat` on the test level, each 3/3 green. New level content: an oasis pool just north of the desert (240, 100), so the fire nest site has water within 120 m (`NestSites`) and the hatchling walks to it; the fire nest moved from its dry fallback to beside the oasis. Scenario fixes: life's own time-scale constant `FAST` renamed `TIME_SCALE` (it clashed); new_game asks for the earth nest (the plains patch) instead of the ice one (no ice home on the test level); dragon_combat moves the NPC 10 m off through its pilot before the water jet (on flat ground the crosshair stopped on the back of an adult 4.5 m off and the jet pointed down past it; the scenario's geometry, not a game bug). Unit test: the fire nest site is in the desert with the oasis near.

| Scenario | Before (s) | After (s) |
|---|---|---|
| life | 117.7 | 9.4 |
| mother | 115.5 | 8.7 |
| new_game | 58.1 | 6.5 |
| dragon_combat | 35.8 | 5.6 |
| **Total** | **327** | **30** |

All 98 scenarios off the full world + 1592 unit tests green twice after the oasis, 117 s each at `-j 8`. `world` tags 58 → 54.

Branch total after the first three groups: 14 scenarios moved, 1105 s → 115 s by their own times; 54 of 152 scenarios still on the full world.
- [x] Castle + farm + road group (~27 scenarios): design note `docs/design/test_level_castle.md` written (survey, decisions, 6-step plan, open questions). Fixed on the way: the plains patch round the great oak let the seed roll a real fort `0_-2` (2753 m north, with a grain farm) onto the test level, within human-spawn and raid range; `TerrainShape.rolls_sites()` is false on the test level now (unit test); all off-world scenarios + 1593 unit tests green after it. `wild_aggression` was FLAKY once under load: its warning stopwatch started after the landing wait, while the wild dragon's warning had already begun (7.8 s measured); it now times from the warning's start (9.999 s). Step 1 done: `TerrainShape.placed_castles()`; the test level has the big castle `0_0` at (2000, 1500) (3 farms: farm, farm, grain) and a fort `0_-1` at (2300, −1200) (2 dairies), each in a plains patch, a castle road between them (2820 m routed). `rolls_castles` became `rolls_sites`: it also stops wild dragons' territories, which the plains patches had let the seed roll (a wild earth lair at (1795, −1312) kept the castle out). Live probe: `castles`, `farms`, `roads`, `tpcastle`, `road info` as expected; at the fort the garrison killed an idle adult in 10 s. Unit tests in `test_test_level` (only the placed castles, styles, farms, roads, no lairs). All 98 off-world scenarios + 1594 unit tests green (human_climb and wing_gust_human now start at the castle gate). Next: step 2.
- [x] Castle group step 2: `castle`, `castle_break`, `castle_clear`, `garrison`, `human_fight`, `stable`, `cavalry`, `siege`, `catapult` on the test level (TEST_LEVEL + FAST), each 3/3 green. Only `castle` needed a change: `CastleLayer`/`FarmLayer` pin a view for `PIN` s of the wall clock after a teleport (a client's round trip, rightly real time), which fast game time outruns, so it now waits in real time for the view to be freed.

| Scenario | Before (s) | After (s) |
|---|---|---|
| siege | 146.2 | 19.9 |
| cavalry | 101.2 | 15.2 |
| castle_clear | 78.6 | 9.6 |
| catapult | 65.8 | 13.9 |
| castle_break | 62.7 | 9.7 |
| garrison | 53.1 | 8.4 |
| stable | 49.4 | 9.6 |
| castle | 22.0 | 7.5 |
| human_fight | 14.9 | 5.4 |
| **Total** | **594** | **99** |

All 107 off-world scenarios + 1594 unit tests green twice (137–152 s at `-j 8`); `world` tags 54 → 45. FLAKY once in the first pass, green alone:
  - `ability_fire` "counted once": most likely the grass its breath set alight was still burning under the next corpse and cooked it first (the fire field's cooking is not counted in `corpses_cooked`). It now runs `fire clear` before the cooking part; green since.
  - `siege` "Arrows take far less of a fast one (38 vs 61)": chance. The fast lap's arrow loss alone over 4 runs was 15.8–27.4 against 57–61 slow (ratio 0.27–0.48; limit 0.6); one lap of random archers and stones, counted as health drops ≤ 15 per 0.1 s (a glancing stone counts as arrows). The body was never held (`held_ticks` 0, now noted per lap). **Owner:** loosen the limit, fly two fast laps (slower), or leave it.
- [x] Castle group step 3: `farm`, `crops`, `farm_store`, `farm_defence`, `farm_animals`, `castle_refill`, `castle_food` on the test level (TEST_LEVEL + FAST), each 3/3 green. Scenario fixes (the game was right each time):
  - farm: waits in real time for `FarmLayer`'s wall-clock pin, as castle does.
  - castle_food: takes the nearest castle and its nearest farm (the nearest farm was the fort's, the nearest castle the big one, and `castle regrow` acts on the nearest castle).
  - crops: waits for a farmer on a plot job; a TEND job (milk, wool at a dairy) has a pen as its `job_index`, not a plot.
  - farm_defence: the dragon flies off before the sally reaches the farm, as its comment always said; at the fort's dairy the fields lie between the fort and the farm's ramp, so the sally fought the dragon there and never got to the ramp.

| Scenario | Before (s) | After (s) |
|---|---|---|
| castle_refill | 218.8 | 20.5 |
| crops | 122.4 | 13.3 |
| farm_defence | 104.9 | 13.7 |
| farm_animals | 81.7 | 9.5 |
| farm_store | 52.8 | 7.7 |
| farm | 27.4 | 10.3 |
| castle_food | 20.6 | 5.0 |
| **Total** | **629** | **80** |

All 114 off-world scenarios + 1594 unit tests green twice (147–167 s at `-j 8`); `world` tags 45 → 38. FLAKY once in the second pass, green alone, cause not found (open):
  - `catapult` "Without its crew it throws no more (3 → 4)" and "It stands idle (shoot)": after `siege nocrew` the catapult threw once more; 5 other runs green. Not a spawn time budget (the garrison's cap counts humans). Next look: whether a garrison footman takes over a crewless catapult, or a stone wound up before the kill counts late.
  - `farm_defence` "A farmer runs from the dragon (0 of 0 out)": no farmer was out when the dragon landed on the fields; the earlier "Farmers are out" check passed.
- [x] Castle group step 4: `raid_warning`, `raid_march`, `raid`, `raid_offline`, `tree_raid` on the test level (TEST_LEVEL + FAST), each 3/3 green. **Game fix:** a human just outside its castle whose goal lay behind the castle turned back in through the gate (outside: straight at the goal, through the walls; inside again: out by the gate), so the raiders dithered in the west gate of the test-level castle (yaw 0) and never reached a nest 200 m east; on the full world the castle's yaw happened to face its gate toward the nest. `HumanBrain.route` now walks round the walls by the corners (`round_walls`, `ROUND_MARGIN` 6 m) when the straight way outside crosses the footprint; unit tests in `test_human_brain`. Scenario fixes: the nest goes `200`/`300` m from the castle on the side farthest from its farms (`Scenario.spot_clear_of_farms`; at +x it lay by farm 0_0/1's fences, where a raider snagged); tree_raid takes a tree within the castle's `raid_range` (1500 m: the elder oak at 1720 m from the fort was first and outside it; the giant fir is in) and its own constant `FAST` became `CLIMB_FAST`.

| Scenario | Before (s) | After (s) |
|---|---|---|
| raid_march | 172.5 | 12.5 |
| raid | 103.9 | 11.3 |
| raid_warning | 63.7 | 7.0 |
| tree_raid | 50.0 | 8.3 |
| raid_offline | 23.7 | 5.2 |
| **Total** | **414** | **44** |

All 119 off-world scenarios + 1596 unit tests green twice (164 s, 152 s at `-j 8`); `world` tags 38 → 33. FLAKY once in the first pass, green alone 3/3: `siege` "A fast circle is survivable, even with a stone (63 health)": one stone hit (~35) on top of ~24 of arrows comes near the limit (60 of 100; 58.6 in a green run with a stone). The same chance as the arrow check above; part of the owner's siege question.
- [x] Castle group step 5: `human_walk`, `human_ride`, `human_weapons`, `human_vs_dragon`, `road` on the test level (TEST_LEVEL + FAST), each 3/3 green. Scenario fixes: road takes the nearest castle (not seed 1's fort `-1_0`); human_walk swims from the water spot itself (8 m deep already; the test level's `find_land` finds the oasis's far shore, so "seaward" pointed out of the pool); human_ride, human_weapons and human_vs_dragon wait for the ground after a `tp` in wall-clock time (human_ride FAILED once under load: "Out on open ground", 30 s of fast game time ran out before the ground's collision 300 m off had loaded); human_vs_dragon times its bow kill with `game_msec()`.

| Scenario | Before (s) | After (s) |
|---|---|---|
| road | 74.8 | 8.1 |
| human_ride | 70.5 | 7.8 |
| human_walk | 59.6 | 7.3 |
| human_vs_dragon | 53.7 | 7.3 |
| human_weapons | 36.7 | 4.7 |
| **Total** | **295** | **35** |

All 124 off-world scenarios + 1596 unit tests green twice (158 s, 163 s at `-j 8`; human_ride's flake in the second pass is the one fixed above); `world` tags 33 → 28.
- [x] Castle group step 6: `world_effects` on the test level (TEST_LEVEL + FAST, still `visual`), 3/3 green headless and green with the renderer (the knocked oak drawn lying). Owner chose "one placed oak": the test level already had one, the oak at (−70, −80) by the spawn, so no new content; `_find_tree` takes the nearest climbable placed plant on the test level (a forest biome elsewhere). 29.0 s → 5.1 s. All 125 off-world scenarios + 1596 unit tests green twice (158 s, 157 s at `-j 8`), no flakes; `world` tags 28 → 27.

**Castle + farm + road group done** (27 scenarios, 1961 s → 263 s by their own times). Branch total: 41 scenarios moved, 3066 s → 378 s; 27 of 152 scenarios still on the full world.
- [x] Survey of the 27 left on the full world (2026-12-30). They truly need it: worldgen, biomes, flora, water, caves, grass, weather, clouds, cloud_gallery, cloud_bench, storm, sky, ambience (forest, sea, cave sounds), flythrough, perf_full, save_reload (a second process on the real world), fauna_spawn, tree_distance (forest), smoke (the real boot), dragon_types and dragon_model (already 4–6 s). **Owner picked:** the easy four (wiki, nest_build, dragon_look, daynight), then `wild_dragon` and `wildfire` (both need new level content).
- [x] `wiki`, `dragon_look`, `daynight` on the test level (TEST_LEVEL + FAST, `visual` kept), 3/3 headless and green with the renderer. daynight: on the test level there is no forest to look over, so the camera stays where it is (with the renderer it had failed and then hung with the camera at infinity). wiki 26.3 → 4.1 s, dragon_look 18.4 → 7.0 s, daynight 13.5 → 4.0 s.
  - Branch total now: 44 scenarios moved, 3124 s → 393 s by their own times; 24 of 152 scenarios still on the full world (128 on a test level).
  - `nest_build` stays on the full world: an earth dragon nests only in forest or plains, which on the test level is the patch by the tree pool 2.2 km out; `nest spot` goes there and loading it made the run 55 s (24 s on the world). Moving it would need forest/plains ground within view of the spawn.
  - All 128 off-world scenarios + 1596 unit tests green twice (pass 2: 159 s at `-j 8`). **Open: exit hang.** In pass 1 `world_effects` PASSED and then never quit: Godot printed "Waiting for all tasks to be completed is taking a long time" (`threaded_task_runner.cpp`, the voxel add-on's worker threads) and sat there 50 min until killed by hand; `tools/check.sh` has no hard time limit per game, so the whole pass waited (3262 s). The daynight renderer run that failed also hung after writing its result. Fix to look at: a wall-clock kill in `tools/run_scenario.sh`/`check.sh` (e.g. `timeout` a little past the scenario's own), and why the voxel tasks do not finish at quit.
- [x] Exit hang guarded: `tools/run_scenario.sh` and `tools/screenshot.sh` run each game under a hard wall-clock limit, its `timeout_seconds()` + 90 s (`tools/common.sh` `scenario_limit`/`run_limited`; `SCENARIO_LIMIT=<s>` overrides). A game killed after writing a passing result still passes with a `[scenario] HUNG` line; `tools/check.sh` lists those under "HUNG AT QUIT" and gives the unit tests and the mp test 600 s each. Tried by hand: a pass that hangs → exit 0 + HUNG, no result → exit 1, no leftover process. Cause of the voxel workers not finishing still unknown (once in ~260 runs; the terrain is a plain `VoxelGeneratorGraph`, no script on the voxel threads); if HUNG lines come back often, look again.
- [x] `wild_dragon` on the test level (TEST_LEVEL + FAST, `world` tag dropped), 3/3 green, 166 s → 9.5 s. New level content: `TerrainShape.placed_territories()`; on the test level `Territories` gives only the placed one, an earth adult with its lair at (−1500, 0) (`TestLevelShape.TERRITORIES`; DECISIONS "Wild territory"). The scenario's `_until` and round time now use game time. Unit test in `test_test_level` (the placed territory is the only one within 4.6 km, worked out again the same). All 129 off-world scenarios + unit tests green twice (162 s each at `-j 8`); `world` tags 24 → 23.
- [x] `wildfire` on the test level (TEST_LEVEL + FAST, `visual` kept, `world` dropped), 3/3 headless and green with the renderer (charred trunks and ground drawn; the burning-forest shot is mostly the big pine's crown up close). 48 s → ~5 s (9 s beside others). New level content: a grove 1 km south (`TestLevelShape.PLANTS`, test_level.md "grove"): a first try with 15 pines 4 m apart failed "Fire spreads": the breath's cone (18° plus 2.8 m for a scale-2 trunk) lit 6 at once, the blaze limit, so nothing was left to spread to. Now a big pine with four small ones out of the cone; the fire spread to all 5. Unit test in `test_test_level` (one cell, past the draw distance, neighbours within reach).
  - `farm_defence` "A farmer runs from the dragon (0 of 0 out)" (the open flake) was a scenario race: all farmers fled inside during the landing wait after the teleport, so `before` was 0. It now counts before the teleport; 6/6 alone (it had failed 2 of 6 alone that pass).
  - Off-world passes after the grove: first pass `farm_defence` (above), `siege`, and `raid` "Castle 0_0 will raid the nest ({ })" once beside others (39 s, under load; 3/3 alone, open). After the farm_defence fix: all 130 off-world scenarios + unit tests green twice (162 s), `siege` flaky once (arrow checks, the owner's question). `world` tags 23 → 22.
**Branch done (2026-12-30); merged into `staging` by PR #27.** 46 scenarios moved off the full world, 3338 s → ~408 s by their own times; 22 of 152 still on the full world (they need it, see the survey). All 130 off-world scenarios + unit tests green twice after the last change, `--tag smoke` green. Real-world code paths are unchanged by the new hooks (`placed_territories`/`placed_castles` are empty there), so no full check is asked for; the 22 world scenarios last ran in the full check of `feature/test-overhaul`.
- Open: `nest_build` would need forest/plains ground near the spawn. (The siege, catapult and raid flakes: see `fix/scenario-flakes`.)
- Seen in passing: `FaunaService` (`src/life/fauna_service.gd:406`, `:489`) reads the wall clock (`Time.get_ticks_msec`) for gameplay, as the hunt sense did; under FAST that runs slower than game time. Not looked into.

## Full check baseline after the testing overhaul (2026-12-29, branch `feature/test-overhaul`)

Owner said yes. `tools/check.sh` (`-j 8`, 16 cores): **1517 s (25 min 17 s) wall, was 5547 s (92 min)**, 3.7× faster. Parts' own times add up to 5525 s (152 scenarios 5009 s: 68 full-world 4164 s, 84 test-level 845 s; unit tests 12 s; mp_test 466 s; export 38 s). Slowest: mp_test 466, castle_refill 219, biomes 194 (failing, waits to timeout), raid_march 173, wild_dragon 166, flora 157 (failing), siege 146, chased 140, crops 122, life 118. Export smoke (scenario, bot, server) green.

- **FLAKY** (failed beside others, green alone, all full world): `chased`, `perf_full`, `wild_aggression`.
- **FAILED** (also alone): `biomes`, `flora`, `water`, `flythrough`. All four fly the free camera off and wait for full-detail ground under it (`loaded_ground_height` NaN). Cause: `d109f6b` (far free camera, `fix/test-overhaul-bugs`) adds a second `VoxelViewer` (BodyFocus) on the body, and `VoxelLodTerrain` gives full detail round one viewer only (DECISIONS: "Never add a second viewer to a terrain that a player looks through"). With that viewer off, `water` passes. In play: with the free camera on, the ground under the camera may stay coarse. **Fixed (same day):** the second viewer is gone (`d109f6b`'s `src/` part reverted). The body was already held still while its ground has no collision (`PlayerBody.is_terrain_ready`): with the camera 400 m off it sinks 0.17 m in the short grace (`GAP_TICKS`), is held 145 ticks and stands where it stood once the camera is back. `freecam_far` now checks that hold instead of asking for solid ground under the body. `tools/check.sh biomes flora water flythrough freecam_far` green (43 s); `--tag smoke` green (39 s, 1590 unit tests). Not checked on the full world: a body held by the free camera there (the hold is the same code).
- **Unit test timing under load:** `test_sound_synth.test_warm_bakes_all_quickly` (bake < 3000 ms) failed once at 3157 ms with 5 games beside it; green alone and in the smoke run. A limit for a quiet machine; open.

MCP server connected and tried: `game_start` (test level), `game_state`, `game_step`, `game_cmd help`/`grow adult`, `game_stop` all answer. The game runs in real time between calls, so `tick` moves more than `step n`.

## Branch `feature/test-level-features` (2026-12-29, testing overhaul follow-up; made from `feature/test-overhaul`)

The test level gets what kept 25 scenarios on the full world (docs/design/test_level.md has the map; DECISIONS "Test-level content"):
- [x] A buildable nest spot: a desert zone far east (x 180–300), warm and dry, classified by the real rule as a bare copy of the desert. A fire dragon's nest passes `NestRules` there (water: the pool). No rules bypass.
- [x] A water pool south (centre (0, 130)): a 10 m deep bed, a steep side, shallows, a 28° shore; deeper than 6 m inside ≈ 23 m. `find_water` finds it.
- [x] Placed plants in a garden north-east (three each of berry bush, fire pepper, frost berry, crystal outcrop, dry bush) and three reeds in the pool's shallows (`TerrainShape.placed_flora`, put first by `FloraScatter`; none in a real world).
- [x] One climbable oak north-west (−70, −80).
- [x] `Scenario.open_ground()` (100, 0) and `Scenario.placed_plant(id)`; `AbilityScenario.find_plant` gives the placed plant on the test level. Unit test `tests/unit/test_test_level.gd` (graph/shape parity with the pool, depths, zone, plants).

The 50 scenarios already on the test level + smoke + unit tests stayed green after the shape change. Moved (TEST_LEVEL + FAST, `world` tag dropped, `game_msec()` timing), each 3/3 green; seconds from `check.sh -j 8` runs, before = last full-world time in `out/check_times.csv`, after = median of 3:

| Scenario | Before (s) | After (s) |
|---|---|---|
| family | 173.7 | 23.2 |
| orders | 171.8 | 17.9 |
| brood | 148.8 | 14.3 |
| mate | 89.8 | 14.5 |
| courtship_wild | 83.8 | 13.0 |
| orders_young | 68.2 | 14.1 |
| home_marker | 28.5 | 4.2 |
| bloodline | 27.2 | 18.5 |
| heir_hybrid | 25.2 | 17.4 |
| hybrid | 35.6 | 6.2 |
| lineage | 10.6 | 5.3 |
| nest_materials | 34.3 | 6.1 |
| vitals | 49.1 | 6.3 |
| dragon_swim | 54.8 | 6.4 |
| fauna | 44.6 | 6.9 |
| wet_frozen | 19.4 | 5.2 |
| patches | 18.9 | 6.3 |
| hybrid_effects | 15.0 | 5.3 |
| ability_fire | 58.4 | 7.5 |
| ability_ice | 59.9 | 6.9 |
| ability_earth | 28.2 | 7.4 |
| ability_water | 35.5 | 5.7 |
| berries | 34.8 | 5.0 |
| hunt | 48.3 | 5.4 |
| dragon_climb | 28.5 | 6.5 |
| **Total** | **1393** | **236** |

All 25 side by side: ~20 s (13 water/plant/tree) + ~28 s (12 nest) at `-j 8`. `world` tags 94 → 69. Last check: all 75 test-level scenarios + `--tag smoke` + unit tests green in 103 s at `-j 8`.

Scenario fixes the move needed (the game was right each time):
- `tp` drops from 30 m and a dragon glides past the 50 m pool: dragon_swim and wet_frozen teleport a few metres over the water.
- ability_fire: the breath sets the test level's grass alight; a deer standing in that ground fire runs from it, which can mean back past the dragon. The check is now "runs off from where the fire caught it".
- hunt: the dropped corpse is checked after it lands (`wait_for_falls`), not 3 frames after letting go.
- hybrid: the magma shot waits 1 s for the aim to settle, as its mud shot already did.

Open: other species' nests (ice, water, earth) on the test level need a zone of their home biome (a cold patch, a coast); knight still blocked by the knight AI (below).

## Branch `feature/test-overhaul` (2026-12-29, owner request: testing takes most of the dev time)

**Merged here (2026-12-29):** `feature/test-level-features` (pool, desert nest patch, plants, an oak; 25 more scenarios moved, 1393 → 236 s) and `fix/test-overhaul-bugs` (the five bugs fixed; knight and hunt_sense FAST on the test level; knight's bot flies over the charge, balance unchanged by the owner's choice). After both: all 84 scenarios off the full world plus 1590 unit tests green in 184 s at `-j 8`, worldgen and save_reload green. 68 of 152 scenarios still need the full world (tag `world`). Owner to play-test: on the ground a knight's charge cannot be dodged. Next: a new session connects the MCP server and runs the full check (owner said yes), then a pull request into `staging`.

Research (owner questions): an MCP server, the Godot MCP plugins, one game per test or one for all, pictures or data. Measured: full check 5547 s (92 min). A game process starts in ~2.5 s, so startup is not the cost. Scenarios wait in real time, one after another, and ~139 of 151 load the full world. The repo is 19 MB; the 1 GB folder is local, gitignored `build/`, `out/` (≈600 PNGs) and `.godot/`. Screenshots cost nothing headless. Third-party Godot MCP servers need the open editor or only read logs, so we build our own thin bridge. Claude reads JSON state, not pictures (≈1,500 tokens an image and imprecise). Decisions: `docs/DECISIONS.md`, "Testing overhaul 2026-12-29".

Plan (one commit each):
- [x] 1. `tools/check.sh -j N` (default 8): parts side by side, slowest first, own `user://` each, logs `out/run/<part>.log`. 16 scenarios + unit: 391 → 85 s.
- [x] 2. Fast game time: `const FAST := true` → `--fixed-fps 60`; `Scenario.game_seconds()`/`game_msec()`; wall-clock runner timeout. Six test-level scenarios FAST (gecko_climb 34 → 4.4 s). Not for the full world (terrain streaming falls behind).
- [x] 3. Unit tests back to seconds: branch `fix/unit-test-speed`, merged here (31 → ~9 s; 4 shards, see its section below).
- [x] 4. Test bridge + MCP server (`--bridge`, `tools/game.sh`, `tools/mcp/dragonlife_mcp.py`, `.mcp.json`; design `docs/design/test_bridge.md`): branch `feature/test-bridge`, merged here. Demo green: `tools/game.sh start --testlevel`, `state`, `step 60`, `cmd help`, `stop`.
- [x] 5. 45 scenarios moved to the test level with FAST (each 3/3 green; all 45 + unit tests 47 s at `-j 8`, by their last times ~1300 s). `hunt_sense` (now FAST) and `knight` followed on `fix/test-overhaul-bugs`. Every scenario has `const TAGS`: 24 `smoke` (`tools/check.sh --tag smoke`: 38 s), 45 `visual`, 94 `world`. The unit tests' shards count in `-j`.
- [x] 6. 145 screenshot calls removed from the 79 scenarios not tagged `visual` (`tools/screenshot.sh --tag visual` runs the visual set); `tools/clean.sh`; `check.sh` reruns a failed scenario alone and reports FLAKY if it passes then.
- [x] 7. Docs: `docs/design/testing.md` (new), CLAUDE.md (protocol step 4, commands), CONTRIBUTING.md, `docs/design/test_level.md` (open ground, placement notes).

Found while moving scenarios (fixed on branch `fix/test-overhaul-bugs`, from this branch, one commit each; see its section below), still open:
- Knight charge cannot be dodged on the ground (play-test, see `fix/test-overhaul-bugs`).
- Flaky under 8 parallel games, green alone: `crops`, `wild_aggression`, `dragon_climb` (real-time, full world).
- Test-level content that would free ~27 more scenarios: a buildable nest spot (12), a water pool (6), placed plants (6), one climbable tree (3). Done on `feature/test-level-features` (25 moved).

Quick check `tools/check.sh dig stamina cave_view cave_level air_turn_smooth gecko_climb test_level_climb uphill_heading xp hunt`: green in 54 s at `-j 8` (1561 unit tests). After merging steps 3 and 4 (REIMPORT=1): green in 67 s, 1578 unit tests (9.2 s alone). The 4 unit-test shards run beside 8 scenarios, so 12 games share 16 cores; counting the shards in `-j` is open.

## Branch `fix/test-overhaul-bugs` (2026-12-29, from `feature/test-overhaul`: the bugs found moving scenarios)

- [x] `human_vs_dragon` rock spit: not a game bug. The rock struck a forest trunk between the earth adult and the human (stopped 3 ticks out, knocked 2 plants). The scenario now turns the dragon and puts the human 7–9 m in front until no trunk or bump is on the line. Green.
- [x] Knight wheels for ever: `KnightCharge.inside_turn` (dragon inside the turn circle, radius speed / `WHEEL_RATE`, 12.5 m at a gallop) → back to RUN_UP, ride out to `charge_run_up`, charge again. Unit tests in `test_knight` (the old code: no strike in 30 s). `knight` on the world still green.
- [x] `knight` on the test level (TEST_LEVEL + FAST, open ground at (150, 150), teleport home before the juvenile; 15 s, 3/3). With the knight fixed, on flat ground it charges every ~8 s and **a charge cannot be dodged on the ground**: the lance takes anything within `LANCE_ARC` 46° and an adult gets only ~2 m aside (tried stepping aside from 9–26 m out, sprinting; every charge hit, the adult lost). The owner chose a new bot tactic and kept the balance: the adult flies up over the lance while the horse gallops and drops on the knight when it waits below (wins in 98 s, 14 flights, 2 charges taken, down to 37 %); the juvenile stands its ground and loses. Wiki humans and design note updated. **Owner play-test:** does a charge you cannot sidestep on the ground feel right?
- [x] Hunt sense clock: `HuntService.local_now()` counts physics ticks, not the wall clock. `hunt_sense` is FAST (~20 → ~4 s), 3/3. Unit test in `test_hunt_rules`.
- [x] Bite tie-break: `CombatRules.aim_better` (nearer the aim dot wins; on a tie the smaller target), so a loose part lying against a body is picked up. `dragon_parts` no longer moves the part aside (3/3; fails without the fix). Wiki: food-and-hunting.
- [x] Far free camera: `Main.body_focus`, a collision-only terrain viewer (160 m, nothing drawn) that stays on the player's body; `World.add_viewer` takes a distance and a visuals flag. New scenario `freecam_far` (test level, FAST; fails before the fix). **Reverted 2026-12-29:** the second viewer took full detail from the free camera (biomes, flora, water, flythrough failed); the existing body hold does the job, see "Full check baseline".

Quick checks green: `tools/check.sh human_vs_dragon hunt_sense dragon_parts bite_aim freecam_far` (49 s, 1582 unit tests), `tools/check.sh knight riders cavalry` (101 s). Push and open a pull request into `feature/test-overhaul` (or into `staging` once that is merged).

## Branch `fix/unit-test-speed` (2026-12-29, testing overhaul: unit tests)

`tools/test.sh` 30.7 s → ~9 s wall, 1561 tests passing as before. With no arguments it now runs 4 shards side by side (`TEST_SHARDS`, balanced by `out/unit_test_times.tsv`, one merged summary). Rule classes sped up: FarmPaths, SoundSynth/SoundBank, wiki tables. See DECISIONS "Unit test speed". Still slowest (each 1–1.7 s): test_sound_synth, test_road_route, test_wild_brain, test_road_meshes. Each Godot process spends ~2.5 s compiling the project before tests start. Push the branch and open a PR into `staging`.

## Branch `fix/movement-smoothness` (2026-12-29; play-tested by the owner, CavesTest and the cave level; merged into `staging` by PR #25)

**Owner play-test 2026-12-29: the spin was still there.** Logged with the new `movelog` (`tools/run.sh -- --save=CavesTest --movelog`, CSV in `user://movelog.csv`): sprinting up a 42° slope, for one physics tick the physics reported the slope itself turned over (at the feet) as a ceiling; the roof grab took it, the dragon faced into it (180°) for a tick and then turned back round on the ground. Fixed: a roof contact must touch above the capsule's centre (`DragonClimb.is_roof`). Unit test from the logged normals; quick check `gecko_climb test_level_climb dragon_climb cave_view caves uphill_heading` green. Play-tested again (CavesTest, 90 s, 604 frames sprinting, 100 m climbed): no roof grabs and no heading jump over 2 rad (before: five 180° flips in 25 s). Left: 4 grabs of slopes just steeper than 55° (normal y 0.556–0.567) while flapping up or walking into them, turning the dragon 0.3–0.95 rad to face the slope and climbing it for 0.7–5 s. That is the climbing rule as designed; ask the owner whether it felt wrong.

Three commits, one per open issue below: low ledges on a slope are steps (uphill spin), terrain collision on the finest detail level only (stutter), a player's flight heading eases toward the look (air turn jitter). New on the test level: a rocky 40° hill `hill_40` (far west, z 36). New scenarios: `uphill_heading` (test level), `motion_smoothness` (test level, vsync on, renderer for frame data), `air_turn_smooth` (test level, renderer only). `perf_full` now lists its hitch frames; `flythrough` takes `--nocollision`. Quick checks green: `uphill_heading test_level_climb dragon_climb gecko_climb cat_climb dragon_flight stamina`; `motion_smoothness aim_crosshair ability bite_aim dragon_walk human_weapons wildfire`; `air_turn_smooth dragon_flight wing_streaks uphill_heading first_person` (with unit tests each time). The full check has not run; it is worth one before `staging` goes into `main`, since terrain collision changed for every scenario (owner's call).

Play-test checklist (owner, real world):
- [ ] Run and fly up steep rough hillsides: no more turning round every few steps; small rocks are hopped up, real cliffs still grabbed and climbed.
- [ ] Fly fast over the land: less stutter than before (it was worst in flight).
- [ ] Breathe or shoot at a hillside 70–150 m away: the shot still goes where the crosshair shows.
- [ ] Turn slowly with the mouse in flight: the bank and body turn smoothly; fast turns still feel responsive.

## Open issues from the owner's play-test (2026-12-29)

Owner: "when running or trying to fly uphill the dragon sometimes spin around 180 for a moment once every few steps. We also have to check the performance. There is a lot of stuttering in the game at the moment. We also have to make the dragon movement animation in the air with a mouse more smooth. The animation jitters when turning slow with a mouse."
- [x] **180° spin uphill:** fixed on `fix/movement-smoothness`. Cause: on rough hillsides each steep bump (a smoothed rock face steeper than 55°) counted as a climbing wall; the running or flying dragon grabbed it, its yaw snapped to face into it and the climb pose stood it up the face, then it let go: a spin every few steps. Now a face with a floor just over it, at most 0.75 × leg length out of the slope under the feet, is a step: it hops up (walking) or flies on (flying), keeping its heading (`DragonClimb.step_height`/`is_step`/`step_speed`, `Dragon._ledge_over`). Test: rocky 40° hill `hill_40` on the test level, scenario `uphill_heading` (failed before the fix: 110–118 ticks clinging, stuck).
- [x] **Stuttering:** profiled (perf_full with a new hitch list, flythrough, motion_smoothness on the test level with vsync on, run_perf_server). The worst: building terrain collision for the second detail level, 57–170 frames over 16.6 ms in a 60 s flythrough (a regression since the Phase 13 pass). Collision is now on the finest level only (bodies never stood on the other), and the crosshair finds far terrain by its SDF (`AimRules.terrain_hit`): 13–24 frames over 16.6 ms. Numbers in docs/DECISIONS.md. Not fixed: the remaining engine-side slow frames as meshes arrive.
- [x] **Air turn jitter with the mouse:** fixed. A slow mouse moves the look by 0–3 counts a tick; the flight heading snapped to it each tick, so the turn rate driving the bank and tail jumped. A player's flight heading now eases toward the look (`AIR_TURN_EASE` 8/s). `air_turn_smooth` (test level, real renderer): bank step per frame 0.0128 → 0.0026 rad, heading-rate jitter 8× smaller.
Worked on branch `fix/movement-smoothness` (pushed; pull request into `staging` to open). The owner should play-test all three in the real world.
- [x] **Test levels first (owner rule 2026-12-29):** new and touched scenarios run on a test level when they can (CLAUDE.md). The pass moving the rest was done on branches `feature/test-overhaul` and `feature/test-level-more` (128 of 152 on a test level by 2026-12-30; what is left is under "Branch `feature/test-level-more`").

## Side branch `feature/target-highlight` (2026-12-29, owner play-test)

Owner: "When hovering over a creature i just want to show the same type of view as the hunting vision ... that one creature will become highlighted. Where pressing R while highlighted it stays highlighted and all the other targeting rules apply. We can show press R to target message somewhere at the bottom of the screen." Made from `staging` after PR #22 (`feature/night-vision-fp-clip`, merged 2026-12-29: the night-vision entry below is merged). Design `docs/design/kin.md`, "Forgiving targeting"; decision added.
- `TargetMarker`: the hover (Targeting preview) glows with the hunt sense's see-through overlay at 0.45, the target held at 0.85; pale blue dragons, pale gold others; reapplied each frame, hunt glow restored on unhover. Ring and on-screen circle removed; edge circle kept for a target off screen. `HuntService.make_glow_material` (public), `Targeting.view_of`.
- HUD: the R hint is a line over the backplate ("[R] Target Deer" / "[R] Next: Wolf"); the scroll under the dot is gone; "Deer, 23 m" moved from under the dot to over the R hint at the bottom (owner: no box in the middle).
- Unit `test_target_marker`; scenario `target` checks the glow on the target and the hover (renderer). Shots `target_preview`, `target_deer` looked right.
- Quick check `tools/check.sh target hunt_sense hud rpg_hud`: all green (unit 1551).
- **Keen senses widens targeting** (owner asked while play-testing): it did not before (fixed 80 m pick, 150 m keep). Now `DragonDef.target_range` (80) is in the `senses` group, +20 %/rank; keep range scales with it (`TargetRules.keep_range`). Unit tests in `test_target_rules`, `test_upgrade_rules`; quick check `target hunt_sense` green, unit 1553.
- **Play-test (owner):** hover animals, humans and dragons: does the glow read, is the hover too strong or weak against the target's? Is the R line over the bar in a good place? Does a hunt-sense glow come back after the hover leaves? With Keen senses bought, can you target further (80 m, +20 % a rank)?

## Side branch `feature/night-vision-fp-clip` (2026-12-29, owner request)

Owner: "the player sees through the walls of the caves when playing first person as dragon ... keep the dragons head from clipping through things. I also want to give the dragons night vision. It must be an ability that can be upgraded." Design `docs/design/night_vision.md`; decisions added. Made from `staging` (`bdab627`).
- **Walls:** the cause was the first-person eye on the drawn head, which does not collide; with the long neck and wide head turn the snout went into rock. Now `DragonCamera` sweeps a 0.15 m sphere from the middle of the collision capsule to the eye and puts the camera where it stops (`HeadClearance.clear_eye`), level and rolled. The local dragon's neck also pulls in while its snout would be in the terrain (animator `head_pull`: neck2, neck3 and head offsets shrink to 35 %), and stretches out once the full neck is clear.
- **Night vision:** G (`night_vision` action) toggles it, free, every hatched dragon, this machine only (not networked). In the dark (night or cave) it lifts the ambient light (grey-green), lowers saturation, thins the fog to the reach and puts a light round the head. `NightVisionRules` (plain), `NightVision` node (made in `Main` for a dragon), `SkyRig.night_vision`. Upgrade **Night eyes** (`night_eyes.tres`, new group `night` on `night_sight`, `night_range`; +20 %/rank). Console `nightvision [on|off|show|dark <0..1>]`.
- Tests: unit `test_head_clearance`, `test_night_vision_rules`, neck pull in `test_dragon_animator`, Night eyes in `test_upgrade_rules`. Scenario `cave_view` (cave level 1: nose into a narrow tunnel wall, look up and round; before the fix the eye was in rock 1089 of 1090 frames, up to 1.6 m; now 0, with a model the neck pulls in fully; night vision on/off/day; Night eyes ×3 reach 60 → 96 m). Shots `wall_off`, `wall_on` looked right.
- Wiki: controls, movement (first person), console, world (caves), levelling table.
- Quick check after play-test 1 `tools/check.sh cave_view caves cave_level first_person`: green (unit 1548). Earlier quick check `tools/check.sh cave_view first_person gecko_climb cave_level dragon_walk caves`: all six scenarios green; unit tests 1548 green after moving `test_key_bindings`' free key from G to J (G is now night vision) and refreshing the wiki tables.
- **Owner play-test 1 (2026-12-29):** "more neutral ... it just changes the colour of the dragon glow but it does not make the dragon see any further". Fixed: the terrain and cave decor shaders cut underground ambient to 4 %, so the lift never reached the rock; now a `night_vision` shader global lifts that cut. Fog at the old 30 m reach was thicker than the cave fog; base reach is now 60 m with fog half faded at the reach (0.7 / reach). Neutral grey ambient, saturation 0.8, the tinted head light removed. Shot `wall_on` shows the tunnel far into the distance in its own colours.
- **Owner play-test 2 (2026-12-29):** "the first level brightness is bright enough ... instead of brightness it upgrade the time it lasts like hunting vision and it needs to regenerate. We need to show it in the UI ... remove the glow from the dragon ... make their eyes glow in the dark without lighting up the area". Done: night vision is a client-side charge (`night_seconds` 30, `night_cooldown` 60, start at a quarter; turns off when empty); Night eyes now lengthens `night_seconds` only (3 ranks 30 → 48 s); HUD action-bar slot `night` (eye icon, key G, charge sweep, seconds); `DragonGlow` and `CaveRules.glow` removed; eyes are their own mesh (`DragonMeshBuilder.build_eyes`) with an emissive material in `glow_color`, set by `DragonEyes` from the darkness. Base ambient raised 0.9 → 1.4 to make up for the lost glow. Shots `cave_view_wall_on` (slot lit, 30 s) and `caves_glow` (eyes glowing, nothing lit) looked right.
- **Play-test (owner):** `tools/run.sh -- --cavelevel`, zoom into first person, walk nose into walls, look round and up in tunnels: no view through rock, does the neck pulling back look OK? Press G in a cave and at night: is 30 s with a 60 s refill right, and is the slot clear? Buy Night eyes (U): it should last longer. Look at another dragon in the dark: do the eyes glow enough? Not covered: tree trunks and other dragons do not stop the eye; NPC dragons' heads can still poke into walls.

## Side branch `feature/cave-test-level` (2026-12-29, owner request)

Owner: "Create a test level that is only a cave system ... large enough that I can properly test the dragon stages in the caves. It can generate with a seed so we can generate different cave systems." Design `docs/design/cave_level.md`; decision added.
- `tools/run.sh -- --cavelevel[=<n>]` (n from 1, default 1; not saved unless `--save`), `const CAVE_LEVEL := <n>` in scenarios. Level n = world seed −1000 − n, so clients joining a host get the same caves (no protocol change).
- `CaveLevelLayout` (plain): from n, a hub cavern (spawn, floor 32 m), 8 caverns/chambers joined as a tree by `narrow`/`wide`/`grand` tunnels (an adult walks everywhere), a `crawl` shortcut and a `narrow` loop, a pit under a cavern with a drop shaft (about 3 levels in 4), 3 dens off `crawl` tunnels, and a shaft from the hub up through the flat surface at 80 m. Tunnel heights: crawl 1.6 m (hatchling, juvenile), narrow 3.2 m (all walk), wide 7.2 m, grand 14.4 m (adult flies).
- `CaveLevelShape` (SDF, `place_of`, `cave_parts` for `cave find|go`, spawn in the hub) and `TerrainGraphBuilder._build_cave_level`; new `TerrainShape.spawn_height` used by `Session._spawn_point`. Cave decor appears by itself.
- Unit `test_cave_level` (10 tests: seeds, command line, same n same caves, every width on 20 levels, adult reachability, slopes, tunnel heights, spawn, shaft, graph parity exact). Scenario `cave_level` (spawn on the hub floor, counts as a cave, adult walks a narrow tunnel 13.7 m, hatchling walks a crawl tunnel 8.2 m; shots `hub`, `grand`, `crawl`). Wiki `options-and-saves.md`, CLAUDE.md command table.
- Quick check `tools/check.sh cave_level caves test_level_climb growth`: all green (unit tests and the four scenarios, 83 s).
- Not play-tested by the owner. Ideas if wanted: water pools, a start-menu entry, more rooms on bigger levels.

## Fix branch `fix/staging-scenarios` (2026-12-29)

Made from `staging` (`84aaf53`), carrying the night notes commit below. The four scenarios that failed in the full check now pass:
- `world_effects`: a game bug. Forest trees are not in the physics world, so the crosshair's ray passed a trunk to the ground 3 m behind it and the spat rock landed there; the tree was never knocked down. Now the crosshair stops at a climbable trunk within 80 m (`AimRules.trunk_hit`, `FloraFinder.trunk_hit`) and a dragon's shot flying into one lands on it (server, `AbilityService._meets_trunk`). Other shooters' shots still pass through. Unit tests in `test_aim_rules`; design `docs/design/abilities.md` "Aiming", decision added. Most likely broken since `fix/aim-and-target` (not bisected).
- `corpse`, `creative`, `first_person`: scenario fixes. Since climbing (`feature/climbing`), flying into a tree or hillside with W held grabs on. `corpse` set off at 4 m and perched on a tree (now rises 16 m first); `creative` flew inland 20 s into a hillside (now out to sea); `first_person`'s glide came down to 11 m and grabbed a tree just after turning onto the view (now flaps 7 s first; the turn itself was right, and a grab fails its own check).
- Quick check `tools/check.sh corpse creative world_effects first_person aim_crosshair ability_earth music mp`: unit tests and all eight scenarios green (`music` too). The mp test failed once at "A growl at BotA is heard there once" (the sound-cue timing check, flaky before, see Phase 31 c2) and passed when rerun alone. Wiki `dragon-species.md` (aiming at a trunk). Pushed; the owner opens the pull request into `staging`.

## Night notes 2026-12-29

- **Merged today:** `fix/climb-legs` (PR #18) and `feature/gecko-climb` (PR #19) are in `staging` (`84aaf53`). The owner play-tested gecko climbing: tail fixed, the top-out haul slowed after "too fast / snappy", the shaking over a roof's edge and the "axis must be normalized" errors fixed. The quick check before the PRs passed. The merged branches are not deleted yet (owner's call).
- **Full check on `staging` (owner yes, 92 min):** unit tests (1526), the mp test and the export all pass. Failing scenarios:
  - `corpse`: "It was carried far".
  - `creative`: "The dragon should still be flapping after 20 s".
  - `world_effects`: "The tree is knocked down", "counted", "Its trunk is gone for climbing".
  - `first_person`: "W should fly where the first-person view looks" (known; failing since before `3a5fca4`).
  - `music`: 3 timing checks; passed when run alone, so flaky.
- `corpse`, `creative` and `world_effects` fail alone too, and fail the same way on `50e3cb6` (staging before today's merges), so the climbing work did not cause them. When or why they broke is not looked into yet.
- **Next:** done on `fix/staging-scenarios` (above).

## Current phase

**Side branch `feature/gecko-climb` (2026-12-28, owner request; made from `fix/climb-legs`; play-tested by the owner, merged into `staging` 2026-12-29 by PR #19):** see "Gecko climbing" in `docs/ROADMAP.md`. Owner's words: "the dragon is not aligning with all the curvatures of the world and it looks bad. The dragon must be able to hang on the top of caves and act like geckos. I want the players view to follow the perspective of the dragon and it should work for 3rd person and 1st person view. I also want to give the dragon's head way more range. I want the dragon to also rest while not moving and clinging to the wall or ceiling." Owner's answers: camera rolls **fully** with the dragon (upside down on a ceiling); head follows the camera's aim **everywhere**, far (about 120° to the side, well up and down); resting = relaxed pose + stamina regained, and **Z while resting = sleep**, with time ×8 until Z is pressed again, food and water draining less while asleep. **Task 1 done:** design note `docs/design/gecko_climb.md`, with the owner's further answers: the look steers on a surface (W where the camera looks along it, body turns; A/D strafe); time ×8 while every player is asleep (multiplayer too); Z or any hurt wakes; asleep food/water × 0.5, stamina and health recovery × 2. **Task 2 done:** surface frame (normal + heading), the look steers over a surface (`DragonClimb.forward_on`), roofs grabbed and held upside down (capsule reach, pressed against a roof, flap pushes down off it), blended normals round corners, a ray per foot (feet on the real surface, spine bends over curves), `DragonState` 36 bytes with the climb normal + heading, protocol 42; unit `test_gecko_climb.gd`, scenario `gecko_climb` (test level: along the long wall, up the back wall onto the roof, hang and crawl, flap down). Quick check passed (unit 1507, gecko_climb, test_level_climb, dragon_climb, hunt, mp). **Task 3 done:** the view rolls with the climbing dragon (`CameraFrame`, upside down under a roof, 3rd and 1st person) and the look turns with it, so W alone goes round a wall-to-roof corner; `PlayerController` sends `DragonCamera.look_angles()`; unit `test_camera_frame.gd`, `gecko_climb` drives the player's camera (25 checks). Quick check passed. **Task 4 done:** the head turns toward the aim in the drawn body's frame (`DragonAnimator.look_in`), 120° each side, 1.3 rad up, 1.0 down, gives up past 2.8; first person while rolled is not yet held to the head's reach. **Known (not from this branch):** scenario `first_person` fails "W should fly where the first-person view looks" (the heading ends 0.89 rad off the view); it fails the same at `3a5fca4`, before any gecko code. **Task 5 done:** resting after 1 s still on a surface (no stamina cost), Z while resting sleeps and Z wakes (any hurt wakes; letting go or death too), asleep food/water × 0.5 and stamina/health recovery × 2, time ×8 while every player sleeps (`SleepTime`, `Session._sleep_tick`), HUD line, rest/sleep pose, state flags (protocol 43); unit `test_dragon_sleep.gd`, `gecko_climb` 37 checks. **Known:** `dragon_climb` failed once in the quick check (lost hold on the trunk and the shaft wall) and passed twice alone right after; watch it. **Task 6 done:** wiki (movement, controls, console, survival), climbing.md points to gecko_climb.md; the task 5 quick check covers the code (task 6 changed only docs). Not done: a play-through in a real cave (the scenario uses the test level's roof). **Play-test fix:** the tail folded up off a wall when heading sideways and down; now it lies along the surface and curls toward the ground (`ClimbPose.tail_hang_of`, `tail_side_of`). **Play-test fix 2 (the owner play-tests it; no quick check asked):** topping out over a ledge, the body tips forward onto it during the hop (`ClimbPose.mantle_tip`, `Dragon._tip_over_ledge`) so the front feet stay on the ledge instead of rearing on the hind legs; unit tests only. **Play-test fix 3:** crawling upside down off a roof's edge no longer shakes the body and the view (eased, rate-limited held normal; heading carried round; smoother blend; last tick's hits; contacts only as fallback), and a foot with nothing under it reaches round the edge; `gecko_climb` checks it (43 checks). **Play-test fix 4:** the top-out was "too fast / snappy" (owner's answer): the ballistic hop is now a haul (straight up at 0.8 × climb speed until the feet clear the ledge, then on onto it at 2 m/s), `MANTLE_TURN` 1.5; unit tests and `dragon_climb` pass (climb-out 4.1 s, was 3.5). **Log fix:** the play-test log had 58 "axis must be normalized" errors from `Vector3.slerp` of nearly equal normals (the edge easing); `DragonClimb.ease_toward` replaces it there, in the ledge tip and in the state's interpolation. **Branch complete:** push done; the owner opens its pull request into `staging` after `fix/climb-legs`. Play-test: climb the test level's back wall onto the roof (`tools/run.sh -- --testlevel`, walk south), crawl upside down, rest, Z to sleep (time x8), Z to wake; a real cave roof; first person on a wall.

**Fix branch `fix/climb-legs` (2026-12-28, owner request; merged into `staging` 2026-12-29 by PR #18, play-tested with the gecko climb):** (1) crawling across a wall with A/D swung every leg under the body and out the other side, front pair then hind pair, until the key was let go. Cause: `DragonAnimator._climb_leg` added the foot's travel over the leg's height (≈0.6 / 0.44 m) to the 0.8 rad sprawl as radians. Now `ClimbPose.turn_out` (atan of the foot's place over the height), `ACROSS` 0.5 (a planted foot travels across at most half its sprawled reach), `step_cap` (an ellipse: 0.4 leg lengths along, that across) and `stride` (strides quicken when steps are capped, so planted feet keep still; steps along are now consistent with `RATE` too). Measured on the wall: each leg 0.48 to 1.0 rad out on its own side (was −2.4 to +0.8). Unit tests in `test_climb_pose.gd` (the sideways one fails on the old animator). (2) A flat **test level** (design `docs/design/test_level.md`): seed −1 = `TestLevelShape` (flat ground at 12 m, a wall, pillar, roof, steps and 30°/50° ramps; no caves, water or trees; one bare plains biome, so no castles, farms, nests or wild dragons), the same SDF in `TerrainGraphBuilder._build_test_level`; `--testlevel` (not saved unless `--save`), `const TEST_LEVEL := true` in scenarios. Scenario `test_level_climb` (wall, D, A, W; leg angles checked on a display, screenshots `level`, `side_d_<n>`, `side_a_<n>`, `up_<n>`). Quick check `tools/check.sh dragon_climb test_level_climb`: passed (1495 unit tests). (3) Owner play-test of the test level: the HUD's cooldown pie logged "triangulation failed" at the end of a cooldown (a sliver under a pixel); `HudIcons.sweep_points` now skips arcs under `SWEEP_MIN_ARC` 1 px and a full pie is a circle (`test_hud_icons.gd`; 1497 unit tests pass).

**Side branch `feature/wing-gust` (2026-12-28, owner request; done and pushed, pull request into `staging` for the owner to open; not play-tested yet):** a wing gust on V: one big downstroke that blows back what is in a cone in front and knocks the small ones down (design `docs/design/wing_gust.md`; decisions "Side branch feature/wing-gust"). **Task 1 done:** design note. **Task 2 done:** action `gust` (V, rebindable), `DragonInput.gust`, `Dragon.gust_anim`/`gust_pressed` (cooldown-predicted), `DragonDef` `gust_reach` 9 (grows with the stage)/`gust_arc` 0.55/`gust_knock` 12/`gust_down` 2/`gust_stamina` 15/`gust_cooldown` 5, `GustRules` (cone from the chest pitched down 0.25 rad, 0.7 in the air; flat bearing within the arc, height within `VERTICAL` 0.7 of the axis, both widened by the body's size; push falls to half at the reach, × size ratio; knocked down under 0.6 of the attacker's size), `CombatService.gust`/`_gust_strike`/`request_gust` (no damage; pushes animals, NPC humans, NPC and players' dragons; not while climbing), `tail_hit` takes the push's seconds, `AttackPose.Kind.GUST` (0.9 s, contact 0.5 s; wings raised high then beaten down, body rears then drives forward; the folded wings open fast on the ground), `DragonState.FLAG3_GUST`, HUD gust slot (icon `wings`), `GustFx` dust burst at contact, wing-beat + swipe sound, console `gust`. Unit `test_gust_rules` (10), more in `test_attack_pose`, `test_dragon_state`, `test_hud_layout`; `test_key_bindings` moved off V. Scenario `wing_gust` (deer and wolf in front blown, deer behind not, no damage, stamina, cooldown, dust, console, a big NPC dragon pushed back; shots `gust_windup/contact/through`). Quick check `tools/check.sh wing_gust tail_sweep attack_anims` green (1487 unit tests). **Task 3 done:** knocked down. `StatusEffects.knock_down`/`is_down`/`down_left`, flag `DOWN` (4) in `flags()` (reaches clients in `CreatureState.effects`, no format change; `TINT` keeps it out of the tint). A down creature does not think, walk, strike, shoot or charge (`FaunaSim.step`, `CreatureMotion.step`: the push only) and is drawn lying (`CreatureView.knocked_down`: on its side, humans on their back), then gets up and carries on. `GustRules.DOWN_SHARE` raised to 0.75 (0.6 left a deer standing): an adult floors men, wolves, deer and cows, not most horses. Riders: `FaunaSim.throw_rider` (the rider or its horse in the gust: unlinked, the horse bolts, the rider beside it, hurt by `MountRules.thrown_damage` 10–20 %, pushed, knocked down). Console `down <id> [s]`. Unit tests in `test_status_effects`, `test_mount` (thrown, lies still, no strikes while down, strikes again after), `test_gust_rules`; `wing_gust` checks deer, cow, archer down, a riderless horse only pushed, a mounted knight thrown (hurt, on the ground, horse fleeing), they lie still and get up; shot `gust_down`. Quick check `tools/check.sh wing_gust riders cavalry archers knight fauna` green. **Task 4 done:** human players. `HumanMotion.push`/`knock_velocity`/`knock_down`/`is_down` (while down: no keys, no jump, lets go of a climb); `HumanBody` adds the push to its move (as `Dragon`), ignores weapon keys while down, `is_knocked_down`, `DragonState.FLAG3_DOWN` (`down`) for puppets, drawn lying (its CreatureView gets the `DOWN` effect). Server: `CombatService.knock_body` (host's own body directly, others by the `gust_hit` RPC; down time kept in `NetPlayer.effects`, so `WeaponService.apply` answers "knocked down"; `NetPlayer.push_slack`/`push_slack_until` widen the move check), the gust's human loop (riders first `RideService.unhorse`: horse back untamed and bolting, fall damage at the riding speed), the tail sweep now pushes human players (not down). HUD chip "Knocked down" (`StatusRow.DOWN`, icon `fallen`). Console `effect down [s]`. Protocol 41. Unit tests in `test_human_motion`, `test_dragon_state`; scenario `wing_gust_human` (an NPC dragon's gust run as a player's: pushed 3 m, down here and on the server, keys and weapons dead, drawn lying, gets up; thrown off a horse, the horse wild and bolting; a tail sweep shoves it 1.9 m; shot `human_down`). Quick check `tools/check.sh wing_gust_human wing_gust tail_sweep human_ride human_weapons mp` green (1491 unit tests). **Task 5 done:** upgrades `storm_wings` (group `gust`: `gust_knock`, `gust_down`, +12 % a rank) and `tempest` (group `tempest`: `gust_reach`, +8 %), `UpgradeRules.FIELDS`/`shown`, `UpgradeDef` fields; unit test. Wiki: controls (V row), humans ("Knocking them down", console `down`), playing-as-a-human (pushed, knocked down, thrown), wild-dragons (gust on dragons), console (`gust`, `effect down`), getting-started (the chip), levelling table refreshed. mp test `_gust_human`: BotA gusts the mounted BotH: thrown off, down on the server (weapons refused, FLAG3_DOWN seen), on BotH's machine down 1.7 s, pushed (15.6 m/s, 4.8 m) with its move key held doing nothing, no move rejected, up again; BotH sees the gust flag. Quick check `tools/check.sh wing_gust wing_gust_human upgrade` green (1492 unit tests), mp test green. **Next:** the owner opens a pull request `feature/wing-gust` → `staging` and play-tests (checklist below). That ends the owner's four side branches of 2026-12-28. A full check has not run since before the tail sweep (protocol 40 and 41, ordered edit log, edits format 2, terrain-ready change, knock-down in the fauna loop): worth one before `staging` goes into `main`, when the owner says so.

**Side branch `feature/tail-sweep` (2026-12-28, owner request; merged into `staging` by pull request, full check skipped by the owner, not play-tested yet):** a tail whip on Z that hits and knocks back what is behind and beside the dragon, and on the ground levels a disc round it by cut and fill (new `DigOp.Kind.LEVEL`; ordered edits; edits format 2, protocol 40); a Flatness line in the nest report; upgrades `heavy_tail` and `long_sweep`; an action-bar slot. **Task 1 done:** design note `docs/design/tail_sweep.md`. **Task 2 done:** the strike: action `tail` (Z, rebindable), `DragonInput.tail`, `Dragon.tail_anim`/`tail_pressed` (the swing starts only when the predicted cooldown accepts the press), `DragonDef` `tail_damage`/`tail_reach`/`tail_arc`/`tail_stamina`/`tail_cooldown`/`tail_knock` (earth 20 dmg, knock 10; water reach 5.2), `TailRules` (hips, arc behind and beside) + `CombatRules.tail_hits`, `CombatService.tail`/`_tail_strike`/`request_tail` (animals, dragons, humans; impacts of kind `AttackPose.Kind.TAIL`), `AttackPose` timing tables and tail poses, `DragonAnimator._tail_strike` (tail cocked to a side then whipped across, alternating; hips, chest, head turn), `DragonState.FLAG3_TAIL`, HUD tail slot with its cooldown sweep and a code-drawn icon, console `tail`, swipe sound. Unit `test_tail_rules`, more in `test_attack_pose`, `test_hud_layout`, `test_dragon_state`; scenario `tail_sweep` (deer behind hit, deer in front not, rabbit at the side killed, cooldown, stamina, impact, alternation; screenshots `tail_windup/contact/through`). Wiki controls table refreshed. Quick check: 1461 unit tests, `tail_sweep`, `claw`, `attack_anims` green. **Task 3 done:** knockback. `StatusEffects.push(dir, speed, seconds)` (the water jet uses it too), `TailRules.knock` (× attacker/target radius, 0.25–1.5) and `TailRules.away` (flat from the hips, a little lift for targets under half the attacker's size), 0.35 s. Animals (their effects; ground animals stay on the ground), NPC dragons (their effects → pilot), players' dragons (the host's own directly, others by `CombatService.tail_hit` RPC to the owner). Humans are not pushed yet (wing gust branch). Unit tests in `test_tail_rules`; `tail_sweep` checks the deer's knock (12 m/s) and an NPC dragon behind shoved back (1.3 m). Quick check `tools/check.sh tail_sweep ability_water attack_anims` green. **Task 4 done:** levelling. Spike `spikes/level_write.gd` (per-voxel writes work on the LOD terrain, voxels and collision exactly flat; ~3–5 ms a full op; paste of a buffer far slower). `DigOp.Kind.LEVEL` (`DigOp.level`, `apply_sdf`, `level_weight`, `covers`; band 3 m up, 1.5 m down, soft last metre), `EditLog.carve` applies ops in order, `earlier_pending` + `TerrainEdits._try_apply` keep overlapping ops in log order once a level exists, `is_dug` → `DigOp.covers`, `TerrainEdits._level` (only changed voxels), edits.bin format 2 (`SaveMigrations._edits_1_to_2`, no byte change; newer refused), protocol 40. A sweep on the ground levels a disc of 0.8 × `tail_reach` at the feet (`CombatService._level` → `Session.dig_at`; `NetPlayer.levels`; result ends "levelled"); not in the air. Dirt burst from the floor. Console `level [radius]`. Unit tests in `test_dig_op`, `test_edit_log`, `test_world_save`; `tail_sweep` levels a slope (spread 2.6 m → 0, voxels agree; screenshots `slope`, `levelled`). Quick check `tools/check.sh tail_sweep dig dig_return ability_water mp` green (1471 unit tests). **Task 5 done:** nest flatness. `NestSurvey.flatness` / `flatness_at` (spot + 8 points 2.5 m round it on `terrain_sdf`, walls left out, drops count as 4 m; a ring, not the planned 6 m grid, so one sweep can pass it), `NestSurvey.floor_or_nan`, `NestDef.flatness_max` (1.5 m default, 100+ asks nothing), a Flatness line in `NestRules.report` ("flat", "a little uneven", "too uneven … sweep it with your tail [Z]"; margin 1 m), so a spot more than 2 m uneven cannot be built on. Unit tests in `test_nest_survey`, `test_nest_rules`; `tail_sweep` sees the slope go from "too uneven (3.3 m)" to "flat (0.0 m)". Wiki `nests-and-family.md` has a Flat ground paragraph. Quick check: 1473 unit tests, `tail_sweep`, `nest_build`, `nest_materials`, `nest_danger`, `tree_nest` and the other nest-building scenarios green. **Task 6 done:** upgrades `heavy_tail` (group `tail`: `tail_damage`, `tail_knock`, +12 % a rank) and `long_sweep` (group `sweep`: `tail_reach`, +8 %), `UpgradeRules.FIELDS`/`shown`, `UpgradeDef` fields `tail`, `sweep`; unit test. Wiki: controls (Z row), digging ("Levelling with the tail"), wild dragons (fighting), console (`tail`, `level`), levelling table refreshed. mp test `_tail_sweep`: BotA sweeps BotB behind it: damage, `tail_hit` knock on BotB's machine (8 m/s, 1.3 m seen by the server), FLAG3_TAIL seen, the level op matches on both bots; a missing bot reply now names its command. **Bug found by it:** a body standing on ground being re-meshed after an edit (a level, a dig) froze ~11 ticks (`is_terrain_ready`), eating the knock and stalling the sweeper; a body that was ready now rides out up to `PlayerBody.GAP_TICKS` (8) not-ready ticks (teleports still reset it). mp test and quick check `tools/check.sh tail_sweep upgrade dig dig_return dragon_climb caves` green. **Owner 2026-12-28: full check skipped**; pull request into `staging` opened and merged. **Next in the owner's plan:** `feature/wing-gust` (design note `docs/design/wing_gust.md` first). The full check never ran on this branch (protocol 40, ordered edit log, edits format 2, the terrain-ready change): run one when the owner asks, e.g. before `staging` goes into `main`. Play-test checklist below.

**Side branch `feature/big-caves` (2026-12-28, owner request; merged into `staging` 2026-12-28 by PR #15, full check not run (owner's choice), not play-tested by the owner):** big Minecraft-like caves and cave visuals (design `docs/design/caves.md`; decisions "Side branch feature/big-caves"). **Task 2 done:** three kinds of cave in `TerrainShape.cave_parts` and the voxel graph together (parity test green): **cheese caverns** (about 18 × 60 m, 29 m tall at the median on seed 1) with rock **pillars**, **spaghetti tunnels** (about 13 m wide, 17 m tall; radius wanders along them), **noodle passages** (about 3 m); down to about 200 m; only tunnels and noodles open the surface, in cave-mouth zones; caverns kept 12–30 m down. **`GENERATOR_VERSION` 2: old saves are refused** (owner's pick). Voxel generation +18 % (2.0 vs 1.7 ms a 16³ block, worker threads). `CaveFinder` (plain) and console `cave [find | go [cavern|tunnel|noodle]]`. Unit tests: `test_terrain_shape` (each kind at its size; the surface guard), `test_terrain_graph` (deeper samples), `test_cave_finder`; `test_grass_map` now skips cave-mouth texels (a new tunnel opened at its test spot; grass is left out of mouths by design). Wiki: world (caves), console, options-and-saves (old saves). **Task 3 done:** the terrain shader colours underground faces apart (dusty brown floors, walls in wobbly 3.5 m strata with seams, darker cooler ceilings, darker and redder past about 60 m down) and keeps the sun and nearly all sky light off them (its own light function; `AO`), from 8–20 m under the map's surface height. **Task 4 done:** `CaveRules` (plain: the old near-surface measure, or deep with none of 5 sky rays reaching open air; the glow's energy) and `CaveSense` (world node, camera, 4 Hz, glided) drive a dark short cave fog and dimmed ambient and sun in `SkyRig`, the ambience (a cavern now echoes), and `DragonGlow` (an OmniLight over every dragon's back in `DragonDef.glow_color`; hybrids mix; only in caves, within 40 m). Console `cave find` also shows the camera's cave measure. Unit `test_cave_rules`; scenario `caves` (each kind found, hollow in the voxels, room above its floor, counts as a cave; shots `caves_cavern`, `_tunnel`, `_rock` under white light, `_noodle`, `_glow`, `_mouth`). Wiki world (dark caves, glow, rock). **Task 5 done:** cave decor: `CaveDecorDef` (content `content/cave_decor/`: stalactite, stalagmite, glow_crystal), `CaveDecor` (plain: column scans for floors and ceilings in a 32 m cell from the seed, 14 ms a cell on a worker), `CaveDecorLayer` (while the camera is underground, cells within 96 m, one MultiMesh per kind and cell, dug pieces hidden, 8 lights at the nearest crystals; own shader lit like cave walls), console `cave decor [on|off]`. Unit `test_cave_decor`; `caves` checks decor round the cavern (about 1200 pieces in 36 cells) and shoots `caves_decor`. **Task 6:** play-test checklist below; wiki done. Full check not run (owner's choice, 2026-12-28). Merged by PR #15.

**Side branch `feature/climb-anims` (2026-12-28, owner request; merged into `staging` 2026-12-28 by PR #14, not play-tested by the owner):** the climbing pose looks more realistic (design `docs/design/climbing.md`, "Look"; decisions "Side branch feature/climb-anims"). The feet now lie on the surface (before they aimed 0.5 m inside it), the drawn body comes in to 0.2 m off it, the legs sprawl out 0.8 rad, the crawl is diagonal pairs stepping the way the dragon moves over the surface (down and across too, still = no stride), the spine waves side to side, the walk's sway, bob and nod are off while climbing, the tail hangs along the wall or off a roof. `ClimbPose` (plain) + `test_climb_pose` (rules and forward kinematics of the posed rig); `dragon_climb` crawls down and across and takes `wall_down`, `wall_across`, `wall_hang`, `wall_side`, `tree_side`. No network change (puppets derive the motion from their velocity). Quick check `tools/check.sh dragon_climb dragon_gait dragon_look attack_anims hunt` green (1441 unit tests). Next in the owner's plan: `feature/big-caves`, `feature/tail-sweep`, `feature/wing-gust` (ROADMAP side branches).

**Fix branch `fix/dragon-heel-gaps` (2026-12-28, owner request, not merged):** the hind heels showed a hole from behind (the sky through the heel). The ankle ring of each leg tube was aimed along the knee-to-ball chord, which at the hind leg's sharp heel put shin and foot on the same side of it, so its back was open and culled. Joint rings now lie across the average of the incoming and outgoing bone (`DragonMeshBuilder._leg`); design `docs/design/dragon.md`, "Closed legs". Checked with close shots from behind and the side (standing and rest pose). Quick check `tools/check.sh dragon_look dragon_gait dragon_walk` green. Owner to look at the heels in play.

**Side branch `feature/wildfire-char` (2026-12-27, owner request, not a phase; merged into `staging` 2026-12-28 by PR #12; play-tested by the owner: burnt plants and trees confirmed fixed, the rest of the checklist still open):** (design `docs/design/abilities.md`, "Grass fire, rain and charred ground"; `docs/design/world.md`, "Sky"; `docs/design/rpg_hud.md`, "Medieval style"; decisions "Side branch feature/wildfire-char").
- **Grass fire:** burning ground creeps through grass (server grass from the biome, `GrassRules.point_density`): a spot 2.6 m away a second, with the wind, × grass × (1 − rain); patches burn 9 s; trees light the grass at their foot, grass lights trees, bushes and reeds (reeds now 0.8 flammable). 300 grass patches and 150 plants a blaze (`fire grass <n>`, `fire max <n>`); plants standing in burning grass always catch (owner play-test fix: at 40 plants a blaze the grass outran the limit and left bushes, reeds and trees unburnt in the char). Burnt plants are now taken out of the drawn plants at once, in place (`FloraLayer.set_burnt`/`_filter_cell`), instead of re-scattering the cell on a worker; only a cell where plants grew back is scattered again (owner play-test: a burnt berry bush and burnt trees stayed drawn in a live game; not reproduced in a scenario, so the fragile path was removed).
- **Rain** puts fires out (0.6 × rain a second; a rained-out plant is not burnt) and slows spreading.
- **Charred ground:** scars where ground burnt and round burnt-down plants; black, no grass; fades and the grass grows back over **3 in-game days**; burnt trees come back after 3 in-game days too (game time now; knocked plants 1.5 days). Drawn by `ScorchMap` (float texture round the camera) in the terrain and grass shaders; sent by `scar_sync` (protocol 39). **Saved** (owner yes): world.json `fire`, world format 7; burning fires are not saved.
- **Sun and moon:** `sky.gdshader`: a big 10-sided sun with a glow, a big 12-sided moon with craters and phases (8-day cycle), stars at night; hidden by overcast, storms and clouds.
- **Medieval HUD:** `HudStyle` (oak, iron, brass, rivets, parchment key plaques, serif font), layout unchanged. **Target hint:** a scroll under the aim dot, "[R] Target Deer" / "Next: Wolf" (`Hud.target_hint`, `Targeting.name_of`).
- Tests: `test_fire_field` (+15), scenarios `wildfire` (grass, char, rain, regrowth), `sky` (new), `target` (the hint). Quick check: see the commit.

**Fix branch `fix/wildfire-ground` (2026-12-27, not a phase; merged into `staging` 2026-12-27):** the `wildfire` scenario failed "The ground where the breath hit burns" on `staging`. Not a game bug: the dragon stands uphill of the tree and aims 3 m up the trunk, and since abilities land at the crosshair (`fix/aim-and-target`) the breath goes there; the slope falls away faster than even the cone's lower edge, so no ground is in it. The scenario now aims at the ground between the dragon and the tree for that check (lit within half a second). Quick check: unit tests, `wildfire ability_fire`, green.

**Side branch `feature/rpg-hud` (2026-12-27, owner request, not a phase; merged into `staging` 2026-12-27 by PR #10, not play-tested by the owner):** **an RPG HUD** (design `docs/design/rpg_hud.md`; decisions "Side branch feature/rpg-hud"). One block at the bottom centre, scaled by the screen height (`HudLayout`, 1080 px = 1, 0.75–1.5): status chips, health (with numbers) and stamina, the **action bar** (bite LMB, claw RMB, the **ability circle** Q in the middle, dig E, display "R hold"), food and water as upright gauges at its ends, the XP bar with a level badge. The ability circle: the energy vital as a ring draining in the ability's colour, the element icon drawn in code (`AbilityDef.icon`, one of `AbilityDef.ICONS`, registry-checked; `HudIcons`), the key from the InputMap (`HudKeys`), dimmed when the bar cannot pay (`Dragon.ability_usable`), a glow while breathing, a projectile's cooldown sweep. Cooldown sweeps are predicted on the owner's machine (`ActionCooldowns` on `Dragon.cooldowns`: a press starts one only when ready, def cooldowns; display from `Dragon.display_cooldown`). The **status row** (`StatusRow`, chips with a ring of time left out of the peak): burning, frozen, wet, slowed, carrying (load %), exhausted (ring = recovery), and the hunt sense (which replaces the old hunt line; dim while charging). New rules for it: **wet** (players' bodies, server, `WetRules`): swimming, a dousing patch, rain ≥ 0.3, a watering ability (water jet, steam, mud); 30 s after the last; puts burning out, halves new burns (`StatusEffects.soak`, `WET_BURN`); lava dries. **Frozen**: a slow from a `chills` ability or patch (frost breath, hail breath, frost; `StatusEffects.slow_cold`, `Dragon.patch_cold`). Networking: one owner-only reliable RPC `Session.status_seen` (`PlayerStatusPack`, burn and wet seconds, 2 bytes) with the vitals copy while either is on. Console `effect <burn|wet|frozen|slowed|clear> [s]`. Unit `test_wet_rules` (7), `test_hud_layout` (8); scenarios `wet_frozen`, `rpg_hud` (screenshots). Quick checks: unit tests, `wet_frozen patches ability_fire ability_ice ability_water wildfire mp`, then `rpg_hud hud target home_marker human_weapons hunt_sense dragon_combat ability_earth`; all green except `wildfire`'s "The ground where the breath hit burns", which also failed on `staging` (fixed by `fix/wildfire-ground`). Wiki: getting-started (HUD), survival (burning, wet and frozen), food-and-hunting (hunt sense), console.

**Side branch `feature/attack-anims` (2026-12-27, owner request, not a phase; merged into `staging` 2026-12-27 by PR #9, not play-tested by the owner):** **bites and claws have a wind-up, a lunge and a follow-through, and blows land with impact** (design `docs/design/attack_anims.md`; decisions "Side branch feature/attack-anims"). `AttackPose` (plain): each strike runs its own clock from the moment the animator sees the flag (bite 0.42 s, contact at 0.12 s; claw 0.5 s, contact at 0.17 s), blending rest → cocked → through → rest. Bite: head back and jaw wide, then the body lunges 0.35 m, the head drives down, the jaw shuts at contact. Claw: right and left paws in turn (`claw_side`), cocked high and out, swept down and across, the chest turning into it and the body rolling. Impact: `Session.impact` (server, one unreliable RPC `impact_seen` per melee blow that took health, to peers in blood range; breath, burning and falls send none) → `ImpactFx` (a child of the session, every machine) shows it at the strike's contact time: the attacker lunges further (`DragonAnimator.impact_lunge`), attacker and target dragon hold for 0.05–0.11 s (`hold`, the animators at 5%, never the world clock), the target flinches (`DragonAnimator.flinch`, `CreatureView.flinch`; held prey and human players do not), the camera shakes (`DragonCamera.add_trauma`; more when struck). All lunges move the drawn body only (`body_shift` on the model's pivot). `ImpactRules` (plain) holds the numbers. Unit `test_attack_pose` (12), `test_impact_rules` (5); scenario `attack_anims` (screenshots of wind-up, contact and follow-through with the renderer). Also fixed on the way: farm stores, crop picks and castle start stock sorted StringName keys in memory order (`Array.sort()`), so unrelated code changes moved `test_economy_balance` (now sorted by name; one farm of three: fed 0.61 after 10 days). Quick check: unit tests, `attack_anims dragon_combat claw bite_aim hunt mp`, then `castle_food crops farm farm_store` after the sort fix. Next: `feature/rpg-hud` (owner request, same day).

**Side branch `feature/climbing` (2026-12-27, owner request, not a phase; merged into `staging` 2026-12-27 by PR #8, not play-tested by the owner):** **a dragon climbs any steep surface, trees included** (design `docs/design/climbing.md`; decisions "Side branch feature/climbing"). Owner's pick: automatic. Walk or fly into anything steeper than the walkable 55° holding W and it grabs on. W/S climb up and down, A/D go across (round a trunk), Shift climbs faster, Space pushes off into the air, C drops. Pressing up at a ledge, it hops over onto the top; on a forest tree it perches where the wood ends. It costs stamina (climb 7/s, fast 12/s, hanging 1.5/s), and an exhausted dragon slips off (the server refuses an exhausted climb). Surfaces come from rays at the terrain layer (voxels, ancient trees, castles, farms, ice), the wall the body pressed against, and forest trunks as cylinders. `DragonClimb` (plain rules), `DragonMotion._step_climb`, `Dragon._climb_surface`, `climb_speed` in `DragonDef` (scaled by growth), `VitalsActivity` CLIMB/CLIMB_SPRINT/HANG (appended), `MoveCheck.climb_ok`, the animator's `climb_pitch` (belly on the surface, legs crawl). It replaces the bite-hold cling: a bite near a trunk now starts a climb. Only the player's own dragon climbs (`Dragon.climbs`); NPC dragons do not yet. Console `climb`, `climb pit [depth]`. Unit `test_dragon_climb` (15); scenario `dragon_climb` (shaft climbed out in 3.5 s, a 17 m pine, an air grab), `hunt` updated. Quick check: unit tests, `dragon_climb hunt dragon_walk dragon_flight dragon_combat claw mp`, all green. Planned next as their own branches (owner request, same day, entries in `docs/ROADMAP.md`): `feature/attack-anims`, then `feature/rpg-hud`.

**Side branch `feature/storms` (2026-12-27, owner request, not a phase; merged into `staging` 2026-12-27 with `feature/clouds` and `fix/aim-and-target`):** **thunderstorms** (design `docs/design/storms.md`; decisions "Side branch feature/storms"). One storm at a time, decided on the server (`StormService`: about one every two in-game days, ratio `storms`; console `storm start|here|stop|strike [here]|wind|list`), sent with the time sync (protocol 38) and saved (world format 6, `SaveMigrations._world_5_to_6`). `StormState` (plain): a 7 × 12 km footprint with a 1.5 km soft rim, starting 10 km from a player on a random bearing and heading toward them ±35° at 16 m/s, about 21 minutes. `StormClouds`: dark low shelves, towers mostly at the front, scud (`content/clouds/storm_*.tres`, weight 0), drawn by `CloudLayer` under one moving, turning root, in the shadow map and the in-cloud fog. `WeatherLayer`/`SkyRig`: rain, dark sky and ambient, grey white-out, rain slanted with the storm. `StormWind` (plain): push 11 + gusts 9 + bumps 6 m/s from noise of the storm seed and the clock, on every flying dragon (players, predicted, and NPCs; `Dragon.storm_gust`), the move check allows it (`MoveCheck.wind_slack`), camera shake; ratio `storm_wind`. Lightning (`StormRules`, server): 24 a minute, 35 % aimed at things standing in it; kills dragons on the ground, eggs, human players, NPC humans, animals within 5 m + radius; fliers are passed through; 15 % light a fire; sent to players within 14 km; `LightningBolt` + `LightningView`: a jagged white bolt, sky flash, thunder (`thunder_crack`, `thunder_rumble`) after distance / 343 m/s. `StormDef` content `content/storms/thunderstorm.tres`. Unit tests `test_storms` (19); scenario `storm` (35 checks with the renderer; screenshots `storm_wall`, `storm_inside`, `storm_bolt`, `storm_above`); the mp test checks both bots get the storm. Frame cost about 0.3 ms with the storm drawn. Owner play-test 2026-12-27: clouds shrinking as a storm stopped looked comical; they now fade into the sky over 120 s (screenshot `storm_fading`). **Open questions for the owner** (defaults chosen): should lightning also kill humans and animals (yes now)? how often (one per two days)? should a storm head near a player (now) or any random way? Wiki: `world.md` "Storms", `console.md`, `survival.md`.

**Side branch `feature/clouds` (2026-12-27, owner request, not a phase; play-tested by the owner; merged into `staging` 2026-12-27):** clouds that drift with the prevailing wind (15 m/s; owner play-test 2026-12-27 asked for faster than the first 4 m/s, and for no pop-in: far clouds now fade wholly into the sky colour from 3.8 to 5.8 km and are built only beyond that), from the seed and the shared clock (the same on every peer, nothing networked or saved). Five kinds as content (`content/clouds/`): **cumulus** (700–1500 m wide, up to 800 m tall, bases about 550 m), rare **cumulonimbus** towers over 2 km with an anvil, **stratocumulus** sheets, **altocumulus** puffs, **cirrus** streaks along the wind; cover varies by region. Flat-shaded low-poly blobs, white tops, grey-blue bases, their own thinner fog; they dither away near the camera and inside one the fog turns white. **Cloud shadows** from cumulus, cumulonimbus and (lighter) stratocumulus on terrain, grass, water and plants (a 256² shadow map painted on a worker thread, projected along the sun in the shaders; plants moved to a shader material with the same look); they follow the *Shadows* option and fade at dusk. Cost 0.13 ms a frame (0.99 vs 0.86 ms, real renderer). Console `clouds`, start option `--noclouds`; scenario `clouds` (screenshots `out/clouds_*.png`); unit tests `test_clouds`. Design note `docs/design/clouds.md`. Not shadowed yet: dragons, castles, farms. **Then (2026-12-27):** three more cumulus kinds (humilis, congestus, fractus) and domes and wind lean on heaps; **weather**: clear, fair, cloudy, overcast, rain (`content/weather/`), spells of 8 in-game hours from the seed, console `weather <kind> [hours] [now] | auto | list`, the override synced with the time sync (mp test checks it) and saved (world format 5); clouds grow and melt as it turns; overcast closes a lumpy grey deck at 700 m (sunny above it), greys the sky, dims and softens the sun; rain streaks round the camera (none above the deck or underground, 0.02 ms), a rain sound, wet ground. Scenario `weather`, unit tests `test_weather`. **Then:** cumulus no longer all alike: six heap forms and per-cloud outline, sharpness, blob size, squash, lumpiness and shade (`CloudDef.forms`), scenario `cloud_gallery`. Cloud shadows darker and sharper (512² map), owner play-test. Console `clouds spawn / clear / bench` and scenario `cloud_bench`: the normal sky costs 0.33 ms, 400 extra cumulus 1.0 ms a frame. Not yet: rain on wildfires, puddles, snow, thunder. Play-test checklist in `docs/ROADMAP.md` under "Side branches".

**Fix branch `fix/aim-and-target` (2026-12-27, owner play-test, not a phase; merged into `staging` 2026-12-27):** two aiming problems. *1. Abilities land at the crosshair.* Measured first (scenario `aim_crosshair`: the real camera put on a ground spot, a rock spat, the landing compared): rocks landed up to 130 m off near, 19 m to the side, 22 m from the air. Causes: the breath and shots ignored the camera's 17° rest pitch, flew parallel to the crosshair's ray from the mouth instead of to its spot, did not allow for the drop or the dragon's own speed, stopped at a narrow head reach, used the third-person ray in first person, and a client's press used the server's delayed copy of its look. Now `AimRules` + `AbilityService.crosshair_spot`: from the mouth to the spot the crosshair's ray meets (terrain, sea, or a body; 150 m along it at the sky), the low arc for rocks with the dragon's speed allowed for, head reach 1.9 / 1.4 rad for players, `DragonInput.first_person` networked (`DragonState` 32 bytes), the press's look sent with `request_shoot`. Rocks land within 0.2 m at 8–80 m, zoomed 6–40 m, in first person and from the air; the breath's axis within 0.2 m. *2. Forgiving R targeting.* `TargetRules.rank`: the best body in a 17° cone round the dot by angle and distance, dragons preferred (× 0.6); a tap on the target goes on to the next near the dot and back, alone it clears; `TargetMarker`, drawn like the nest's marker: a small filled circle locked on the target (on the screen's edge when off screen; replaces the light line from the head, owner play-test 2026-12-27) and a ring on what a tap would pick, before the press. Unit tests `test_aim_rules`, `test_target_rules`, `test_dragon_state`; scenarios `aim_crosshair` (new), `target` (extended). Design: `docs/design/abilities.md` "Aiming", `docs/design/kin.md` "Forgiving targeting"; decisions in `docs/DECISIONS.md`. Owner to play-test (checklist below) and confirm the matters of taste: the cone (17°), the dragon preference, a tap on a lone target clearing it, the marker's look.

**Side branch `feature/dragon-scales` (2026-12-26, owner request, not a phase; not merged; play-tested once by the owner, scales reworked after it):** **no more see-through gaps in the dragons' legs** (each leg one closed tube with shared, bone-blended rings at knee and ankle, both ends capped; every prism and spike closed too; `DragonMeshBuilder.open_edges` finds no open edge on any species, stage or hybrid, in any pose) and **scales on every dragon**: staggered rows of pointed triangular reptile scales (one flat triangle each, the point toward the tail lifted; owner play-test 2026-12-26 asked for "more triangular" than the first shingles) over the back, flanks, neck, tail and shins, coloured from the dragon's own colours (the back's middle leans to the wing colour, so hybrids show the other parent's tint). Smaller and more of them near (owner play-test: about 365 small scales up to about 20 m, the about 200 bigger ones to 35–45 m, none beyond, for an adult at 1280 px: three mesh LOD index arrays in the same surface); no extra draw calls; frame cost within noise (24 animated adults 2.75 ms with and without; `perf_full` nest 1.72 → 1.86 ms, flight 1.77 → 1.81 ms, within the run-to-run spread). **Folded wings as a big bird folds them** (owner play-tests: a flat Z along the flank, the arm back, the forearm forward to a wrist at the front of the ribcage, the hand back to a tip over the lower back; the membrane pleated by moving its trailing corners, now bones of their own; `WingFold`; after a further play-test the folded bones stack in layers, arm against the body, forearm outside, hand on top and outermost, slimmer, with nothing passing through anything: `WingFold.clearance`, checked on every species and stage, walking, galloping and mid-fold), and **a smooth fold and unfold** over 0.9 s through a half-open pose (the shoulder lifts and spreads, the elbow opens, then the wrist and membrane; overlapping; folding the reverse) for take-off, landing and the display. Frame cost: `perf_full` 1.79 / 1.79 ms after the first fold (branch start 1.72 / 1.77); after the bird fold 2.10 / 2.16 ms and after the layers 2.04 / 2.11 ms, both measured while the owner's game was running on the same machine, so a quiet re-measure is still to do. Console `scales [on|off]`. Unit tests in `test_wing_fold`, `test_dragon_animator`, `test_dragon_mesh_builder`, `test_dragon_types`, `test_part_rules`; scenario `dragon_look` (every species × stage + two hybrids; leg close-ups standing, walking, running, flying; scale close-ups of the back, flank and tail for fire and ice, adult and hatchling; folded wings checked on every species and stage (the Z, against the flank, nothing up, membrane pleated, clear of body and legs through a walk and a gallop), side, top and back shots; take-off, landing and display blends checked for time, joint order and per-frame turn, mid-unfold and mid-fold shots; line-up; crowd measurement). Design `docs/design/dragon.md`, "Scales and closed legs"; choices `docs/DECISIONS.md`, "Side branch `feature/dragon-scales`". Quick check `tools/check.sh dragon_look dragon_model hybrid wild_dragon` green. Before merging: the owner looks at the dragons in play (`tools/run.sh -- --seed=1 --nosave`; wild dragons, the mother, `hybrid fire water`; `scales off` to compare).

**Side branch `feature/grass` (2026-12-26, owner request, not a phase; not merged, not play-tested by the owner):** grass in the forest biome, and (owner follow-up, option a: the plains, as there is no savanna) **long grass in patches on the plains**: 1.3 m straw-tipped blades in ~14 m patches cut from a seeded noise, short sparse grass between (`BiomeDef.grass_patch_size`, `grass_patch_cover`, `grass_between_density`, `grass_between_height`; `GrassRules.patch`); +0.28 ms on the plains (screenshot `grass_plains`). Blades are placed on the GPU from a 2 m height/density map round the camera (`GrassMap`, worked out on worker threads from the seed; nothing networked), drawn as one low-res triangle each in 16 m tiles with six detail levels out to 400 m (`GrassLayer`, `grass.gdshader`); sway in a deterministic wind (`WindField`); bend away from dragons passing low and fast, standing on it, and from wing-beat downdrafts (`GrassRules.push`). `BiomeDef` grass fields (only `forest.tres` sets them); console `grass [on|off|stats|range <m>]`, start option `--nograss`. Unit tests `test_grass_rules`, `test_wind_field`, `test_grass_map`; scenario `grass` (screenshots `grass_near`, `grass_flap`, `grass_push`, `grass_far`). Quick check `tools/check.sh grass flora dragon_walk worldgen` green (1278 unit tests after the plains; no networking change, mp not run); `tools/screenshot.sh grass` green. Frame cost (GTX 1080 Ti): ~218 000 blades, +0.39 ms average in the `grass` scenario, `perf_full` flight 1.95 → 2.11 ms. Choices: `docs/DECISIONS.md`, "Side branch `feature/grass`". Before merging: the owner play-tests it (`tools/run.sh -- --seed=1 --nosave`, the start is on a forest edge; walk, run, fly low, hover with flaps; `grass` shows the numbers). Possible follow-ups: a menu option to turn grass off, grass in other biomes (swamp), burnt ground and frost touching the grass.

**Side branch `feature/tree-distance` (2026-12-26, owner request, not a phase; merged into `feature/grass` at the owner's request, not yet into `staging`; not play-tested by the owner):** a *Tree distance* video option (320–3072 m, default 640 m; never past the terrain; options file version 2 with a migration). The view distance ratio now scales only the near plants. Console `trees [stats | range <m>]`; scenario `tree_distance` (measures 640/1280/2048/3072 m; numbers in `docs/DECISIONS.md`, "tree distance option": 3072 m costs about 1.2 ms a frame more than 640 m on a GTX 1080 Ti). Play-test: Esc → Options → Tree distance; fly high and fast with 2048 m+ (view distance 150 %) and watch for stutter.

**Phase 31 — Dragon kin: done** (end-of-phase full check 2026-11-28: 1250 unit tests, 126 scenarios, mp, export, 85 min; two failures fixed and rerun green: `stable` kept a corpse threshold from before the 2026-11-24 meat cut, and `fauna_spawn` found almost no animals at seed 1's start since the big cats were added — the spawner now gives each kind its own random stream per cell, so new content no longer reshuffles the animals (decision; unit test); `fauna_spawn`, `archers`, `missile`, `perf_full`, `stable`, mp rerun green). **Task c3 done** (2026-11-28; plan in `docs/design/kin.md`, "Task c3 — plan"; decisions "Phase 31"): **family orders**. Your mate and hatched young obey the radial menu: *go home* (as before; a mate far away flies home), *follow me* (on foot and in the air, even far from the nest: it stays in the game by you and catches up when 250 m behind), *stay* (where it stood), *attack* (follows and fights hostiles within 60 m of you: what you struck in the last 30 s first, then what hurt you or your family, raiders, soldiers attacking dragons, wild dragons attacking your family). "All" orders reach every mate and hatched young within 150 m (and the partner player's HUD); eggs and wild followers are told why not. Orders are saved (nests format 6). `OrderRules`, `HostileRules`, `OrderService` (Session.orders, hurt log), `MotherBrain`/`YoungBrain` orders; console `order [<order> [mate|young|all|<id>]]`. No protocol change. Unit test `test_order_rules`, migration test; scenarios `orders`, `orders_young`. **Next: Phase 32 (trade)**. Play-test: hold R on your mate: *Follow me*, fly off and land far away (it follows), *Stay*, walk away, *Go home*; *Attack* and bite a deer or get bitten by a wild dragon (your mate joins in); lay eggs, `young age 2.5`, order the young; save, quit, reload: the orders hold.

**Phase 31 — Dragon kin, part a (breeding and hybrids): done** (owner request 2026-11-28; design `docs/design/kin.md`; decisions in `docs/DECISIONS.md`, "Phase 31"; trade is now Phase 32). Task a1: any two grown dragons court and pair, whatever their species. Tasks a2 + a3 (one commit): `DragonDef.element`, `LineageRules` (a young takes one element from each parent and one parent's body; it eats both parents' young foods; nests format 5); `HybridDef` + six hybrids (steam, magma, lightning, hail, mud, crystal) and their abilities; `Dragon.elements`/`set_kind`, hybrid tint (wings of the other parent); `dragon_kind` RPC (protocol 34); shots now carry their effect; console `hybrid`; wiki hybrids table. Task a4: a dying player lives on as its oldest young of any kind (body, elements, ability); players.json keeps `elements` and `chosen` (format 7); rejoining with the chosen type resumes the saved body; a line that ends starts again as the chosen type. Tests: `test_lineage_rules`, `test_hybrid_rules`, migrations; scenarios `lineage`, `hybrid`, `heir_hybrid`, `courtship_wild` (courts a water dragon). Quick checks green (unit tests, the nest/brood/bloodline/ability scenarios, mp). **Next: part b** (every ability changes the world: patch system, base effects, hybrid effects). Not run: the full `tools/check.sh` (due at the end of Phase 31).

**Phase 31 part b (every ability changes the world): done (tasks b1–b3)** (2026-11-28; plan in `docs/design/kin.md`, "Part b — plan"; decisions "Phase 31"). The patch system: `PatchDef` (`content/patches/`: `frost`, `ice`), `PatchField` (every machine; a client's copy from the server's records), `PatchService` (Session/Patches: a breath lays its patch where it meets land or water, a shot where it lands; 4 Hz slow/damage/burning on animals, NPC dragons, dragons' feet, human players; sync within 800 m, protocol 35), `PatchIce` (64 pooled colliders: dragons and humans stand and walk on ice, not in the water), `PatchView` (MultiMeshes; ice opaque over the sea). `AbilityDef.patch`/`water_patch` (no ability names one yet), `FireField.blocked` (no fire in frost), `StatusEffects.slow`, console `patch`. Unit test `test_patch_field`; scenario `patches` (screenshots `frost`, `ice`). Quick check: unit tests, `patches`, `wildfire`, `ability`, `ability_fire`, `ability_water`, `dragon_swim`, `dragon_walk`, `human_walk`, mp. **Task b2 done** (2026-11-28): the base abilities change the world. Water jet leaves **wet ground** (`content/patches/wet.tres`, 60 s, no fire catches, douses) and waters the farm plot it lands on when the plot waits for water (`AbilityService.water_plot`; bushes already regrew); frost breath leaves **frost** on land and **ice** on water; rock spit **knocks down** the plants that burn where it lands (`plant_effect = knock`, `FireField.knock`: the wildfire's gone-plant map with a `knocked` flag, 30 min, a burning one goes out; drawn as a bark-brown log lying downhill; protocol 36). Console `fire knock [m]`; wiki table generator lists the patches, plot watering and knocking. Unit tests in `test_fire_field`; scenario `world_effects`. Quick check: unit tests, `world_effects`, `patches`, `wildfire`, `ability`, `ability_water`, `ability_ice`, `ability_earth`, `ability_fire`, `crops`, `hybrid`, mp. **Task b3 done** (2026-11-28): the hybrids change the world. Steam breath leaves a **steam cloud** (20 s; douses and blocks fire, melts frost and ice; animals do not see a dragon in it beyond 4 m); magma spit a **lava pool** (25 s, 10/s and burning, lights plants within 5 m, melts ice/frost/wet; steam on water); a lightning bolt sets the ground and the nearest tree within 10 m alight (`AbilityDef.strikes`, `FireService.strike`); hail breath frost and ice; mud spit a **mud pool** (×0.45, 45 s, no fire); crystal shot **crystal shards** (×0.7, 3/s, 60 s; new look `shards`; ice on water). `PatchDef.hides`/`lights`/`glow`; no protocol change. Unit tests in `test_patch_field`, `test_fauna`; scenario `hybrid_effects`. Quick check: unit tests (1223), `hybrid_effects`, `hybrid`, `patches`, `world_effects`, `wildfire`, `ability_fire`, `ability_earth`, `hunt_sense`, `leopard` green (no protocol change, mp not run). **Part b done. Next: part c** (targeting, emotes, orders): write "Part c — plan" in `docs/design/kin.md`, then task c1. Play-test: as a water dragon (`ability water_jet`) spray the ground, then try `fire ground` on it (nothing catches); spray a sown plot at a farm (`field 0 sown wheat`), then `field grow 9`: a watered plot sprouts (an unwatered one would wait); `ability frost_breath` on land (slows you) and on the sea from the shore, then walk out on the ice; `ability rock_spit` at a tree: it falls (a log) and cannot be climbed. Hybrids: `hybrid fire water` and breathe on the ground (a white cloud; stand in it and deer nearby keep grazing), `hybrid earth fire` and spit by a tree (glowing lava, the tree catches), `hybrid fire ice` at a tree's foot (ground and tree burn), `hybrid earth water` (brown mud slows you), `hybrid earth ice` (crystal spikes). Do the looks read well? (colours in `content/patches/*.tres`)

**Phase 31 part c, task c1 done** (2026-11-28; plan in `docs/design/kin.md`, "Part c — plan"; decisions "Phase 31"). **R targets**: action `display` is now `target` (a saved R rebinding carries over); a press picks the living thing nearest the aim dot within 80 m (animals, NPC humans, NPC dragons, players' dragons, human players; `TargetRules`, same aim ray as a bite), a tap at nothing clears it, a hold keeps it (task c2's radial menu), dropped past 150 m or when it dies. `Targeting` (Session/Targeting, this machine only, nothing sent), `TargetLine` (thin ribbon from the nose to the target, seen through hills, gold to animals, blue to dragons), HUD "Deer, 20 m" under the dot, console `target [clear | nearest]`. (Until c2, R aimed at a dragon also displayed; c2 replaced it with the mating call.) Unit tests `test_target_rules`, key-binding rename; scenario `target`. Quick check: unit tests, `target`, `courtship_wild`, `mate`, `sounds`, `menu_flow`, `hunt_sense`, mp all green. **Next: task c2** (radial menu and emotes). Play-test: tap R at a deer, at a wild dragon, at the sky (clears); walk away 150 m; is the line visible enough? (`TargetLine` WIDTH/ALPHA).

**Phase 31 part c, task c2 done** (2026-11-28; plan in `docs/design/kin.md`, "Task c2 — plan"; decisions "Phase 31"). **Hold R on a dragon** opens a radial menu (`RadialMenu`; the mouse moves its cursor, the camera stays; release on a sector sends it, in the middle nothing). A strange dragon gets the **mating call**: your dragon displays and only the dragon called is courted (within 40 m, while it warns you; `CourtshipService.call_to`), players pair by calling each other; the display flag no longer courts. Your **family** (mate, a wild dragon following you, your young, your partner player) gets *follow me, stay, go home, attack* and the same for all; the server checks the relation again (`EmoteRules`, `EmoteService`; family ids sent to each player on change, protocol 37). Everyone within 150 m sees the emote as a word over the sender's head (`EmoteIcons`); an order to the partner player shows on its screen; **orders to mates and young do nothing yet (task c3)**. Console `court call` (was `court display`), `emote [menu | family | <emote>]`. Unit test `test_emote_rules`; scenario `emote`; `target`, `courtship_wild`, `mate` and the mp pairing step use the call. Quick check: unit tests (1238), `emote`, `target`, `courtship_wild`, `mate`, `menu_flow`, `sounds`, mp green (one mp run failed the old sound-cue reach check, timing; the rerun passed). **Next: task c3** (family orders; ends Phase 31 with the full check). Play-test: hold R on a wild dragon that warns you, pick *Mating call* (it watches you; a second wild dragon near takes no notice); hold R on your mate: the eight orders; is the menu easy to aim with the mouse (`EmoteRules.DEAD_ZONE`, `RadialMenu.RADIUS`)? Is the word over the head readable (`EmoteIcons`)?

## Climbing legs and test level play-test checklist (owner, fix/climb-legs)

- `tools/run.sh -- --testlevel`: flat ground, no trees; the wall ahead (north), the pillar east, the roof south, steps and ramps west. Anything in the way, or missing?
- Walk into the wall and hold A, then D: do the legs stay out to their own sides and step, with no legs swinging under the body?
- Crawl diagonally (W+D, S+A): does it look natural, and do the feet stay put on the wall while planted?
- Climb the pillar round its corners, and onto the roof from its back wall.
- Then the same in the real world on a cliff and a tree trunk.

## Wing gust play-test checklist (owner, feature/wing-gust)

- [ ] **V** beats the wings: they rise high, then one big downstroke with dust blown ahead; the gust slot on the action bar shows V and a 5 s cooldown; it costs stamina.
- [ ] Deer, wolves, sheep and cows in front are blown back and fall over, lie still for about two seconds, then get up (prey then run); things behind you are untouched.
- [ ] A big horse or another dragon is only pushed back (a smaller dragon further); nothing is hurt.
- [ ] Near a castle: archers and footmen in the gust fall over and stop shooting and striking while down; a knight or rider is thrown off its horse, falls, and the horse bolts.
- [ ] In the air the gust blows down and ahead (fly low over a herd and press V).
- [ ] As a human player (a friend's dragon, or `effect down 3`): you are blown back and lie on your back, a "Knocked down" icon counts down, your keys and weapons do nothing, then you get up. On a horse you are thrown off first and the horse runs.
- [ ] The tail sweep (Z) now shoves a human player back too.
- [ ] Upgrades **Storm wings** (harder push, longer knock-down) and **Tempest** (longer reach) in the U menu.
- [ ] Does it feel right? (strength 12 m/s, reach 9 m, down 2 s, cooldown 5 s; adults floor up to cow size, not most horses)

## Tail sweep play-test checklist (owner, feature/tail-sweep)

- [ ] **Z** whips the tail round behind: wind-up to one side, whip across, alternating sides; the head looks back; a swipe sound. The action bar's tail slot (between claw and the ability) shows Z and the cooldown sweep.
- [ ] Animals and dragons behind and beside you are hit and knocked back (small ones further); nothing in front is hit. Earth's club tail hits harder, water's long tail reaches further.
- [ ] Pressing Z again during the 1.2 s cooldown does not swing.
- [ ] On a slope, a sweep cuts the high side and fills the low side to a flat floor at your feet (dirt thrown up, grass and plants on it gone); in the air it does not level. No stutter of your dragon after a sweep.
- [ ] Tap **N** on a slope: "Flatness: too uneven … sweep it with your tail [Z]"; sweep, tap again: "flat".
- [ ] U menu: *Heavy tail* and *Long sweep* rows with now → next numbers.
- [ ] Multiplayer: another player sees your swing and is knocked back; the levelled patch shows for both.
- [ ] Digging still feels the same (the terrain-ready change).

## Big caves play-test checklist (owner, feature/big-caves)

Start a new world (old saves no longer load): `tools/run.sh -- --seed=1 --nosave`.

- `cave find`, then `cave go cavern`: is a cavern big enough to fly in, do the pillars look right? `cave go tunnel` and `cave go noodle`: can a grown dragon walk and climb the tunnels, is a passage only for the young?
- Walk in from a cave mouth: does the light fade naturally, the fog turn dark, the echo come in? And back out: does the outside come back without a jump?
- Is it dark enough inside, and is your dragon's glow enough to see by (`hybrid fire ice` for a mixed glow)? Another dragon's glow in multiplayer?
- Rock colours: dusty floors, banded walls, darker ceilings, redder deep down; do the bands read, too strong or too weak?
- Stalactites, stalagmites and the blue crystals: too many, too few, too big? Dig through a stalagmite's base: does it disappear?
- Fly over the land: no new holes outside cave-mouth areas; flora and grass not floating over cave mouths.

## Climbing animation play-test checklist (owner, feature/climb-anims)

- Climb a cliff or a dug shaft's wall: do the feet sit on the wall, and the belly close to it, without sinking in?
- Crawl up, down (S) and across (A/D): do the legs step the right way each time (diagonal pairs), and does the spine's side-to-side wave look natural or too much?
- Hang still: are the four feet planted and spread, the tail hanging down along the wall?
- Under an overhang or a cave roof: does the tail hang off it, and does the pose look acceptable?
- Climb a forest tree: do the legs grip round the trunk, is the neck along it, the head looking up?
- In multiplayer: does another player's dragon crawl the same way?

## Wildfire char, sky and medieval HUD play-test checklist (owner, feature/wildfire-char)

- [ ] Breathe fire into forest or plains grass: the flames creep through the grass as a line, faster with the wind, and stop at sand, rock, water and ground that already burnt; trees and reeds they reach catch.
- [ ] Where it burnt the ground is black and the grass is gone. Skip time (time menu x8, or `time`): after about a day and a half the black starts to fade, the grass comes back, and after 3 in-game days the land and the burnt trees are back.
- [ ] Start a fire, then `weather rain now`: the fires go out within a few seconds. A storm's lightning fires barely spread.
- [ ] One breath does not burn a whole plain (`fire` shows the counts; `fire grass 2000` lets it).
- [ ] The sun is big and bright with a glow, orange near sunset; the moon is big, shows craters and a phase that changes over the nights; stars on a clear night; an overcast sky hides them. (`tools/screenshot.sh sky`.)
- [ ] The HUD looks medieval: oak board, iron and brass frames, parchment key plaques, serif lettering; everything still readable at your screen size.
- [ ] Look toward an animal or a dragon: a scroll under the dot says "R Target Deer"; with a target held, looking at another says "Next: …"; nothing when looking at nothing.
- [ ] Burn some forest, save and quit, load again: the black ground and burnt trees are still there and keep recovering from where they were.
- [ ] Frame rate during a big grass fire and while looking at the sky stays smooth.

## RPG HUD play-test checklist (owner, feature/rpg-hud)

- [ ] The block at the bottom centre reads well at your window size; nothing overlaps the dragon too much.
- [ ] The ability circle: the ring drains while you breathe or shoot and fills back; the icon is your element; the key under it is yours (rebind Q in Options to see it change); it dims when the bar is too low.
- [ ] Bite, claw and a shot show a dark sweep until they can be used again; the bite slot lights while carrying; dig lights while digging; a mating call (R held) sweeps the display slot.
- [ ] Status chips: set burning (fire breath from a wild dragon, a wildfire), then jump in water: the flame goes, a drop with 30 s comes; frost breath or frost ground shows the snowflake, mud the snail; carrying shows the load; running out of stamina shows exhausted; H shows the eye.
- [ ] Food and water gauges blink when nearly empty; the level badge shows your level.
- [ ] Rain makes you wet (`weather rain now`).

## Attack animations play-test checklist (owner, feature/attack-anims)

- [ ] Bite at nothing, at a deer, at another dragon (`npc earth adult 4.5`): the head rears back with the jaws wide, then the body lunges and the jaws snap. Is the wind-up readable without feeling slow?
- [ ] Claw a few times: right paw, left paw, right… Does the swipe read as a swipe (up and out, down and across)?
- [ ] On a hit: a small extra lunge, a split-second freeze, the target jolts away, the camera shakes. Too much or too little shake? Freeze long enough to feel?
- [ ] Let an NPC dragon bite you (`npc earth adult 4.5`, stand next to it and hit it): the camera shakes harder than when you strike.
- [ ] Breathe fire on something: no shake or freeze.
- [ ] In multiplayer: the other player's strikes and the targets' flinches show.

## Climbing play-test checklist (owner, feature/climbing)

- Walk into a cliff or a cave wall holding W: does it grab on when you mean it to, and not when you don't (walking past rocks, flying low along a slope)?
- Climb up, down and sideways; climb round a forest tree trunk with A/D. Is 3.5 m/s (Shift 5.6) the right speed?
- At the top of a cliff (`climb pit` makes a 10 m shaft to try), keep W held: does the hop onto the top feel right?
- Climb a forest tree to the top and perch; Space to jump off and fly; C to drop.
- Fly into a cliff: does it catch on, and can you push off and fly on?
- Climb until stamina runs out: does slipping off feel fair? Is hanging still (1.5/s) cheap enough?
- Under an overhang or a cave roof: does it work, and does the pose look acceptable?
- In multiplayer: does another player's climbing dragon look right?

## Storms play-test checklist (owner, feature/storms)

`tools/run.sh -- --seed=1 --nosave`.

- [ ] `storm start`: within a few minutes a dark wall of cloud comes over the horizon; thunder rumbles from far off. `storm` tells where it is.
- [ ] Fly into it: dark, pouring rain, low dark cloud; the wind shoves and bounces you (`storm wind`). Too strong or too weak? (`setting storm_wind 0.5`, `StormDef.push/gust/updraft`)
- [ ] Stand on the ground in it and wait (or `storm strike here`): a bolt kills you; fly and `storm strike here`: it passes through.
- [ ] Count flash to thunder; does the crack/rumble sound right?
- [ ] Try to fly round or away from one: is there time? Is it big enough? (`StormDef.length/width/speed`)
- [ ] Save and quit inside a storm, load: it is still there, in the same place.
- [ ] Multiplayer: both players see the same storm and the same bolts.

## Aim and target play-test checklist (owner, 2026-12-27, branch `fix/aim-and-target`)

- [ ] Earth dragon: put the crosshair on the ground near (5–10 m), far (50+ m), to the side and from the air; the rocks land on it. Zoomed in, zoomed out, first person.
- [ ] Fire, ice, water: the breath goes to the crosshair, also on the sea (frost makes ice where you aim).
- [ ] R: look toward a dragon, not exactly on it: the ring shows it; a tap targets it. With two dragons near the dot, tapping R on the target goes to the other and back; alone, a tap clears it. Is 17° the right cone? Should dragons be preferred over animals? Should a tap on a lone target clear it or keep it?
- [ ] Hold R on a dragon still opens the emote menu (also on the one already targeted).

## Dragon kin part a play-test checklist (owner, 2026-11-28)

`tools/run.sh -- --seed=1 --nosave`, console `grow adult`.

- [ ] Court a wild dragon of another species (R by it, gifts): it accepts and settles at your nest.
- [ ] Lay eggs (`young lay` to hurry): the HUD on hatching names both parents' foods; `young` lists the young (body species).
- [ ] `young age 3.5`: a hybrid young looks like its body species with the other parent's wings, tinted; its breath or shot is the hybrid's.
- [ ] `hybrid fire water`, `hybrid earth fire`, … : try each hybrid's ability on animals (steam scalds, magma burns, lightning is a fast straight bolt, hail and crystal and mud slow). Do the looks read well? (tints in `content/hybrids/*.tres`)
- [ ] Die with a hybrid young in the nest (`kill`): you live on as it, with its ability. Save, quit, start again choosing your first species: you are still the hybrid.
- [ ] In multiplayer, another player sees your hybrid's colours.

**Owner request 2026-11-27: the wiki in the game: done** (`docs/PLAYTEST.md`, "Owner requests 2026-11-27"; design `docs/design/menus.md`, "Wiki"; decisions in `docs/DECISIONS.md`). *Wiki* in the pause menu opens the player wiki (`docs/wiki/*.md`, read at run time and packed into the release build): contents grouped as on the home page, links between pages and to headings, Back, Home, search with snippets; Esc returns to the pause menu. `WikiMarkdown` (Markdown → BBCode), `WikiPages` (contents, links, search), `WikiScreen`. Unit test `test_wiki_markdown` (also checks every wiki link lands on a page and heading), scenario `wiki`, the `release` smoke scenario checks the pages are in the build. Play-test: Esc → Wiki, read a few pages, follow links, search "fire breath".

**Owner request 2026-11-27: wildfire: done** (`docs/PLAYTEST.md`, "Owner requests 2026-11-27"; design `docs/design/abilities.md`, "Wildfire"; decisions in `docs/DECISIONS.md`). A fire breath sets the ground it hits (20 s) and flammable plants in its cone alight; burning plants pass fire to neighbours (`FloraDef.flammability`, `burn_seconds`); a blaze lights at most 40 plants, 300 fires at once; everything touching a fire takes 12/s and keeps burning 3 s (animals, humans, dragons at the feet, players, corpses cooked, farm timber); fire dragons shrug off 80 % (`DragonDef.fire_resist`); burnt plants are gone 30 min (charred trunks), not saved; a water jet puts fires out. `FireRules`/`FireSpot`/`FireField` (plain, `test_fire_field`), `FireService` (Session/Fires, 4 Hz, sync within 800 m on change; protocol 33), `FireView` (three MultiMeshes, shader-animated flames and smoke). Console `fire [ground|tree [m]] | max | limit | spread | burn | douse | clear`. Scenario `wildfire`; the mp test clears the fire its breath step leaves. Quick check: unit tests, `wildfire`, `ability_fire`, `ability_water`, `ability`, `flora`, `tree_nest`, `human_climb`, `claw`, `berries`, mp (all green). Follow-up fix: a human player leaving no longer raises a `carry_point` on Nil script error (`CombatService.drop` skips players without a dragon; `test_combat_drop`; quick check unit tests, `drop`, mp green, mp server log free of script errors). Follow-up: **fire lights its surroundings when it is dark** (`FireLightRules`, pooled shadowless OmniLights in `FireView`: fires within 10 m share one, at most 8 nearest the camera, energy by darkness; `test_fire_light_rules`, scenario `wildfire` checks no light by day and lights at night, screenshot `forest_fire_night`; quick check unit tests, `wildfire`, `ability_fire` green). Follow-up: **black dashed lines across the terrain fixed** (terrain shader now hides unused LOD transition strips like the add-on's own shader; `edge_clamp_margin` 0 removes one-pixel folded faces; no frame-time change, flythrough 1.49 → 1.50 ms; decisions "Owner request 2026-11-27: black lines on the terrain"; quick check unit tests, `dig`, `dig_return`, `dragon_walk`, `human_walk`, `human_climb`, `tree_nest`, `ancient_tree`, `worldgen`, `flythrough`, mp green). Not run: the full `tools/check.sh` (due at the end of Phase 31). Play-test checklist below.

**Owner requests 2026-11-26 (second batch): done** (`docs/PLAYTEST.md`, "Owner requests 2026-11-26"; decisions in `docs/DECISIONS.md`). (1) Big cats' legs and tail are joined to the body (`CreatureMeshBuilder._cat_limbs`: hips inside the torso, a knee, a two-part tail rooted in the rump) and (3) move like cats (`CatPose`: `DragonGait`'s walk and gallop, planted feet, folding knees, flexing back, swaying tail, nose up when climbing; 11 transforms a cat a frame, no network data); scenario `cat_moves`. (2) Cats climb trees (`CatClimb`, `FaunaDef.climbs_trees`/`climb_speed`): rest up a plain tree (in its leaves) or an ancient tree (crown floor, ~45 s up) now and then, climb after a foe up an ancient tree, come down head first; console `catclimb [ancient|down]`; scenario `cat_climb`. (4) H again stops the hunt sense; it is now a charge that refills slowly from what was left (full in 20 s, may start at a quarter; protocol 32). (5) No HUD chevrons over hunted things. (6) The home marker is only a green translucent circle, always shown. Follow-up: every other four-legged animal had the same leg gap (deer, horse, cow, goat, boar, pig, wolf, rabbit, lizard) and the horse's and pig's tails floated; fixed in the shared quadruped mesh (`test_animal_joints`, scenario `animal_lineup`). Quick checks: unit tests, `leopard`, `cat_moves`, `cat_climb`, `tree_raid`, `home_marker`, `raid_warning`, `hunt_sense`, mp (all green). Not run: the full `tools/check.sh` (due at the end of Phase 31). Play-test checklist below.

**Owner request 2026-11-26: done** (`docs/PLAYTEST.md`, "Owner requests 2026-11-26"; decisions in `docs/DECISIONS.md`). The dragon walks and runs like a cat: `DragonGait` (plain rules: a cat's lateral walk, a mild house-cat rotary gallop, stance share, stride rate by leg length, footfalls), `DragonAnimator` legs step with a planted sweep and a folded swing, and at a gallop the chest bends against the hips, the body rocks and rises once a stride, the head stays steady, the tail dips with the back; footstep sounds fall per foot (four a stride). Follow-up: the head nods with the stride (down as a fore foot lands; twice a stride walking, once and more galloping; passed down the neck with a lag). Second follow-up: a natural walk — walking feet stay planted (two-bone IK to foot targets, `DragonAnimator._walk_leg`), roll onto the toes and curl in the swing; walking stride ~2 leg lengths (1.7 strides/s at 5 m/s); the shoulders swing and the body sways a little; the gallop is unchanged. Scenario `dragon_gait` (side screenshots over one stride: `tools/screenshot.sh dragon_gait`). Quick check: unit tests, `dragon_walk`, `dragon_gait` (all green). Not run: the full `tools/check.sh` (due at the end of Phase 31). Play-test checklist below.

**Owner requests 2026-11-25: done** (`docs/PLAYTEST.md`, "Owner requests 2026-11-25"; decisions in `docs/DECISIONS.md`). (1) A tough human let out of the jaws no longer lies on its side while it runs about (the view kept the jaw's tilt; unit test). (2) Things let go of in the air fall: `FallRules` traces a plain arc (gravity 22, the carrier's velocity, sideways capped 30 m/s) once at release, `Falls` (server, in `CombatService`) moves items and creatures along it; an item's record carries the fall so a client draws it from one update (protocol 31); falling items can be caught; a creature is out of play while falling and is hurt landing on ground (`CastleStrike.fall_damage`, credited to the dragon), not in water. Scenario `drop`; `Scenario.wait_for_falls()`. Quick check: unit tests, 18 scenarios that carry or drop things, mp (all green). Not run: the full `tools/check.sh` (due at the end of Phase 31).

**Owner requests 2026-11-24 (between Phase 30b and 31): done**, each its own commit with a quick check (`docs/PLAYTEST.md`, "Owner requests 2026-11-24"; decisions in `docs/DECISIONS.md`). (1) Leopards, snow leopards, black panthers (`content/fauna/`, `dragon_ally`, `feature = &"cat"`): never hunt or flee dragons, go for any creature or human player that hurt a dragon in the last 30 s within 60 m (`FaunaSim.dragon_foes`); scenario `leopard`. (2) Every animal's meat × 0.35 (deer 21 food), so a dragon hunts more; a hunting adult now earns ~207 XP a day. (3) `max_level` 100 (same curve: 59 102 XP, ~280 in-game days for a hunting adult; owner chose to keep it); upgrade tiers: `max_rank` is one tier of five pips, 20 tiers, a rank of tier t counts 1 / (1 + 0.25 t) (no top: every rank adds, fixed after the owner's play-test), pips coloured per tier. (4) Tough hide grows the dragon (+3 % size a rank, new `size` group; `dragon_ranks` RPC, protocol 30). Not run: the full `tools/check.sh` (due at the end of Phase 31).

**Phase 30b — Grown ancient trees: done** (end-of-phase full check 2026-11-24: 1107 unit tests, 108 scenarios, mp, export, 77 min, all green) (owner request 2026-11-24: natural trees, leafless is fine, no frame-rate cost). Task 1 done (2026-11-24): spike `spikes/tree_grow_spike.gd` — trees grown as skeletons and written straight into the terrain's SDF grid (no mesh bake): fill 0.7–1.3 s per kind, voxels match to 0.16 m, frame time unchanged; found the add-on's grid layout (corners, `max_pos` one cell past), which also explains Phase 30's 1.3 m floor sink. Frame rate on the HUD (top left, option "Frame rate"). Task 2 done (2026-11-24): `TreeGrower` grows each kind from new def numbers (spreading oaks, a fir with a leader and whorls, a bottle baobab, a banyan with pillar roots); `AncientTreeShape` is the smooth union of the grown parts (bucketed, ~3 µs a call) and `fill_grid` writes the same values for the voxels; `AncientTreeGrids` fills on a worker thread and caches (zstd), no mesh bake, no leaves; floors at the set crown height; the trunk stops a fork's radius under the fork (no dome through the floor). Task 3 done (2026-11-24): bark with moss on flat upper faces (no leaf paint); thinnest wood 2.5 m (no breaking tips); scenario `tree_kinds` lands the dragon on every kind's crown floor and photographs it; circling a tree 1.9–2.6 ms median uncapped, `flythrough` unchanged, server layer 0.01 ms/s. Task 4 done (2026-11-24): nest, climb and raid pass on the new shapes (`tree_nest`, `human_climb`, `tree_raid`, `ancient_tree`, mp); `human_climb` now also climbs a whole trunk from the foot past both side-limb tiers to the crown floor; wiki (climbing ~3½ minutes) and design note known limits. **Next: Phase 31 (trade)**: write its plan in `docs/design/economy.md` (outline: a human player's goods and purse, a trade screen at a farm's store or a castle's market, NPC carters between castles), add its tasks to `docs/ROADMAP.md`, then task 1.


**Phase 30 — Ancient trees: done** (end-of-phase full check 2026-11-24: 1097 unit tests, 106 scenarios, mp, export, 76 min; three failures fixed and rerun green: wiki table, `ancient_tree`, `tree_nest`) (owner request 2026-11-23, put in before trade; the economy phases are now 31 trade, 32 building, 33 barracks). Plan: `docs/design/ancient_trees.md`. Task 1 done (2026-11-23): spike `spikes/ancient_tree.gd` — a tree as a `VoxelModifierMesh` from a baked `VoxelMeshSDF` shows at every LOD, collides, takes digs, matches the analytic SDF to 0.75 m, costs no frame time; an accurate bake takes 9 s (so: worker thread + cache). Results in `docs/DECISIONS.md`, "Phase 30". Task 2 done (2026-11-23): `AncientTreeDef` and seven kinds (`content/ancient_trees/`: elder oak, great oak, giant fir, banyan, bald cypress, ashen giant, baobab; `BiomeDef.ancient_tree`, `ancient_tree_chance`), `AncientTreeShape` (parts, `sdf`, `in_crown`), `AncientTreeSite`/`AncientTreeSites` (1024 m cells, ~1 tree per 8 km² on seed 1), `World.ancient_trees()`, `World.terrain_sdf` takes the union (the voxels do not have the trees until task 3); `test_ancient_tree_reach` (crowns 136–140 m over every missile but the player's crossbow, kept as the exception — decision); console `tree`, `tptree [crown|foot|above]`; `ADDING_CONTENT.md` section. Task 3 done (2026-11-23): the trees are in the voxels and drawn — `AncientTreeMesh` + `AncientTreeBakes` (bake_async, cached in `user://cache/ancient_trees/`; great oak 2 s), `AncientTreeLayer` (a `VoxelModifierMesh` per tree round every terrain viewer, every machine; digs near a tree wait for it via `TerrainEdits.gate`), bark/leaf paint (three world-map textures, terrain shader), no plants round the foot, roads go round; scenario `ancient_tree`; flythrough 6.9 ms avg, the layer 0.6 ms/s. Task 4 done (2026-11-23): nests in the crown — `NestSurvey.in_ancient_tree`, `NestRules` gives every kind a met "Shelter" line there (land, warmth, water still count); `CreatureTerrain.sample_near` (traced on the tree's SDF) keeps NPC dragons (mate, eggs, young) on the crown floor, walking off a branch is flight (`NpcPilot.DROP_TO_AIR`); `CombatService.ground_below` sees tree floors; scenario `tree_nest`; wiki. Task 5 part a done (2026-11-23): the human player climbs — `ClimbRules` + `HumanMotion` CLING (grab steep wood you walk into, crawl over it at the tree's 0.7 m/s, ~0.6 measured, stand on floors, jump to let go); round the trunk's top it hauls up straight through the branches to the crown floor (collision off; the server allows it inside the wood only there, `PlayerBody.may_be_inside`); server climb-rate cap; scenario `human_climb`; wiki. Task 5 part b done (2026-11-23): raiders climb — `FaunaSim._sense_tree` gives a melee raider whose goal is in a crown its foot spot by the trunk, `HumanBrain._to_tree` runs there, `CreatureMotion._climb` takes it up the trunk at the tree's pace onto the crown floor (archers stay below); creatures step with `sample_near`; `dragon_above` measured from the higher of the ground and the human; off-screen `RaidRules.TREE_EDGE` (× 2 for a tree nest's mate); scenario `tree_raid`; wiki. Task 6 done (2026-11-24): mp check (a remote human climbs a trunk: the server accepts it, the other peer sees it), rarity balanced (site rules eased; every biome about one tree per 4–7 km²), climb speed kept at 0.7 m/s, generated tree table in the wiki (`world.md`), `ADDING_CONTENT.md`; fix: the trunk's top ends inside the crown floor so the baked floor no longer sinks (shape VERSION 2, trees rebake once). **Next: Phase 31 (trade)**: write its plan in `docs/design/economy.md` (outline: a human player's goods and purse, a trade screen at a farm's store or a castle's market, NPC carters between castles), add its tasks to `docs/ROADMAP.md`, then task 1. Owner play-tests of Phases 13–30 are pending (checklists below).

Phase 29 — Coin, prices and castle food: done (end-of-phase full check passed 2026-11-22: 1062 unit tests, 102 scenarios, mp, export; 73 min). Plan: `docs/design/economy.md` (umbrella note for the human economy, Phases 29–32), "Phase 29". Task 1: purses, `GoodDef.base_price`, `PriceRules`, `StoreWants`; console `prices`, `coin`. Task 2: castle food (`HumanDef.eats`, `CastleFood`, start stock, eating once an in-game hour with the farms brought to the clock first); console `castle food`, `castle hunger`. Task 3: castles pay their farms (`GarrisonService.buy_load`, `Rent` at 18:00, `FarmDef.rent` 10 / 9 / 12); console `farm rent`. Task 4 (2026-11-22): the castle record syncs the store, purse, fed and food want (own version), the farm record always its purse; clients work out the server's prices; **rations lowered to 6 (knights, horse archers 7), from 10 / 12**, measured in `test_economy_balance` (one farm feeds a fort, a stone castle needs two); `castle store empty`; fix: `castle regrow` runs at the hunger ratio; scenario `castle_food`; mp checks. Phase 31 (trade) follows Phase 30.

Known issue (kept, decisions): a castle with more farms than it needs is glutted and its farms slowly spend their purses on rent (near 0 after 20 days). Phase 31 (trade) may let carts stay home when the castle is full, or tie rent to sales.

Phase 28 (defending farms, travel and regrowth) is done; its end-of-phase full check passed (2026-11-22, 1030 unit tests, 101 scenarios, mp, export). Owner play-tests of Phases 13–29 are pending (checklists below).

Extra (owner request 2026-11-24, between phases): **first-person view** — zoom in all the way, one more wheel step puts the camera on the dragon's head; it looks only as far as the head turns (`FirstPersonRules`); controls unchanged; wheel out leaves. Design: `docs/design/dragon.md`, "First-person view"; scenario `first_person`.

## Wildfire play-test checklist (owner, 2026-11-27)

- [ ] As a fire dragon, breathe at a pine in a forest: the ground where the flames land burns, the tree catches within a second or two, and after a few seconds neighbouring trees catch too.
- [ ] The fire stops growing after about 40 plants (`fire` shows the counts); `fire max 200` lets the next fire grow bigger, `fire spread 0` stops spreading.
- [ ] Walking an animal, a human or another dragon into fire hurts it and it keeps burning a moment after; your fire dragon takes little damage; farm buildings next to burning ground take damage.
- [ ] Burnt trees disappear and leave a charred trunk; they come back after about 30 minutes (or `fire clear`).
- [ ] A water dragon's jet puts fires out.
- [ ] At night (`time 23` or the time menu) a fire lights the ground, trees and dragons round it with a flickering orange glow; a big forest fire stays smooth. Tuning: `src/abilities/fire_light_rules.gd` (`ENERGY`, ranges, `MAX_LIGHTS`).
- [ ] A large forest fire does not drop the frame rate (frame rate on the HUD); a client in multiplayer sees the same fires.

## Big cats, hunt sense, home marker play-test checklist (owner, 2026-11-26)

`tools/run.sh -- --seed=1 --nosave`, console `grow adult`, `spawn leopard`.

- [ ] Look at a leopard, a deer, a horse and a pig close up: legs and tails joined to the body; it walks one foot at a time, gallops with the back flexing, the tail swaying (standing) or streaming out (running).
- [ ] `catclimb`: it walks to a tree and climbs into the leaves, rests, and comes down head first (`catclimb down` to hurry it). Does the perch look OK among the leaves?
- [ ] `tptree foot`, `spawn leopard`, `catclimb ancient`: it climbs the trunk (under a minute) onto the crown floor. Leave cats alone a while near trees: do they rest up trees now and then (not too often)?
- [ ] H starts the hunt sense; H again stops it and the bar charges back slowly; pressed again it lasts only what has charged. No marks over lit animals.
- [ ] The nest marker is a small green see-through circle at all distances, on the nest or at the screen's edge.
- [ ] Tuning: cat gait in `src/life/cat_pose.gd`, climbing in `src/life/cat_climb.gd`, the hunt charge in `src/progression/hunt_rules.gd` (`MIN_START`) and `hunt_cooldown`.

## Cat gaits play-test checklist (owner, 2026-11-26)

- Walk (W) and watch from the side: one foot at a time, hind foot then the fore foot on the same side; feet stay put on the ground (no skating), roll onto the toes and curl up in the swing; shoulders swing and the body sways a little. Try slow walking too (a little push on the stick, or a hatchling).
- Sprint: a gentle gallop, hind feet together then fore feet; the back bends a little.
- The head nods as each front foot lands, a small nod walking and a bigger one galloping; in first-person view the nod should not feel sickly.
- Speed up and slow down: the walk turns into the gallop smoothly, no leg jumps.
- A hatchling: shorter, quicker steps.
- Footsteps sound as each foot lands.
- Another player's or a wild dragon gallops the same way.
- Tuning, if it looks off: numbers in `src/dragon/dragon_gait.gd` and the top of `src/dragon/dragon_animator.gd`.

## Phase 30b play-test checklist (owner): grown ancient trees

`tools/run.sh -- --seed=1 --save=grown`, console `grow adult`, `tree`, `tptree` (and `findbiome <biome>` then `tptree` for each kind).

- [ ] Do the trees look natural (a solid trunk on buttress roots, limbs forking out, no gaps)? Bark with a little moss on the tops.
- [ ] Each kind looks like its kind: the oaks spread, the fir is a cone with a leader, the baobab a bottle, the banyan has hanging roots.
- [ ] Land in the crotch (`tptree`): a good nest spot; the frame rate (top left) stays steady flying round a tree.
- [ ] Any bits floating off the ends of thin branches far away?

## First-person view play-test checklist (owner)

`tools/run.sh -- --seed=1 --nosave`, console `grow adult`.

- [ ] Wheel in all the way, then once more: you look from the nose; no part of the head clips into the view (look round, down, while flying). Wheel out: back behind the dragon.
- [ ] Standing still, the mouse looks round only as far as the neck turns (a bit past sideways).
- [ ] Gliding without W, look round freely within that; the course does not change. W flies where you look; A/D bank turns carry the view.
- [ ] S on the ground: the dragon turns round and walks; no spinning.
- [ ] Does the head bob feel OK, or should the view be steadier?

## Phase 30 task 6 play-test checklist (owner): multiplayer and rarity

`tools/run.sh -- --host --seed=1` and `tools/run.sh -- --connect=127.0.0.1 --body=human` (or the start menu).

- [ ] Both windows show the same trees; the human climbs a trunk (`tptree foot`) and the host sees it climb.
- [ ] Flying about each biome: an ancient tree now and then (one per 4–7 km²), never in every view.

## Phase 30 task 5b play-test checklist (owner): raids on a tree nest

`tools/run.sh -- --seed=1 --save=treeraid`, console `grow adult`, `tptree`, build a nest in the crown (tap N to check it suits your type), lay eggs (a mate: `court accept`, `mate settle`), then `raid now`.

- [ ] The raiders march to the tree; archers wait below and cannot hit you up there.
- [ ] Footmen and knights climb the trunk slowly (`raid info`); you can meet them on the way up or on the crown floor.
- [ ] Away from the nest (`raid now` with you far off): does the mate hold the tree nest better than a ground nest?

## Phase 30 task 5a play-test checklist (owner): climbing as a human

`tools/run.sh -- --seed=1 --body=human --save=climb`, console `tptree foot`.

- [ ] Walk into the trunk: you hold on. W climbs (slowly), S down, A/D round, no key: you hang on; jump lets go.
- [ ] `tptree foot` again and climb all the way (about 4 minutes): under the crown you haul up through the branches and stand on the crown floor.
- [ ] Multiplayer (joined as a human): the same climb is not snapped back by the server.
- [ ] Does the pace feel right (slow, but not a chore)?

## Phase 30 task 4 play-test checklist (owner): nests in ancient trees

`tools/run.sh -- --seed=1 --save=treenest`, console `grow adult`, `tptree` (an earth or ice dragon shows the change best: `--type=earth` on a new world, or the start menu).

- [ ] Tap N on the crown floor: "Shelter: in an ancient tree's crown"; water and land still listed.
- [ ] Hold N: the nest is built on the crown floor and drawn there.
- [ ] Win a mate (`court accept`, `mate settle`), lay an egg: the egg and the mate stay up on the crown, also after flying away and back.

## Phase 30 task 3 play-test checklist (owner): ancient trees in the world

`tools/run.sh -- --seed=1 --save=trees`, console `grow adult`.

- [ ] `tree`: names the nearest tree; `tptree`: you stand on its crown floor. Fly round it: trunk in bark colour, branch tops and leaf masses green.
- [ ] Fly 1–2 km away: the tree stays on the skyline (plain colours, like the hills).
- [ ] `tptree foot`: land at the foot, no bushes or trees growing in the trunk; dig into the trunk (it opens).
- [ ] Each biome's kind (`findbiome snow`, then `tree`/`tptree` …): do they look like their kinds, and is the size right?
- [ ] First launch: a tree may take a few seconds to appear (bake); the next launch it is there at once.

## Phase 29 task 4 play-test checklist (owner): castle food, prices and coin together

`tools/run.sh -- --seed=1 --save=food`, console `grow adult`, `tpcastle -1_0 gate`. A second window for multiplayer: `tools/run.sh -- --host --seed=1` and `tools/run.sh -- --connect=127.0.0.1`.

- [ ] `castle food`: the fort eats 73 a day; its start store lasts ~3 days.
- [ ] `castle store empty`, then `prices`: every food at twice its base. Pass half a day (`time`): `castle food` shows it hungry and refilling slower.
- [ ] Leave the fort's farm working and pass a few days: the fort is fed again; burn the farm (or `farm break house`, kill the farmers) and in ~4 days it starves.
- [ ] Multiplayer: on the joined window near the fort, `prices -1_0` shows the same numbers and `fed` as on the host.

## Phase 29 task 3 play-test checklist (owner): castles pay their farms

`tools/run.sh -- --seed=1 --save=food`, console `grow adult`, `tpcastle -1_0 gate`, `farm` for the fort's farm.

- [ ] `farm info`: the purse, earned and rent today. `farm cart`: the farm's purse grows by the load's price (`prices -1_0`: the fort's sell column), the fort's falls (`castle store`).
- [ ] `farm rent`: 10 coin from the farm to the fort.
- [ ] `coin 0 -1_0`, then `farm cart`: the load goes in unpaid (`farm info` counts the units).
- [ ] Pass a few days (`time`): farm and fort purses add up to the same total; a hungry fort's farm gets richer.

## Phase 29 task 2 play-test checklist (owner): castle food

`tools/run.sh -- --seed=1 --save=food`, console `grow adult`, `tpcastle -1_0 gate`.

- [ ] `castle food`: the fort eats 73 a day (rations lowered in task 4) and its store lasts ~3 days; `castle store` shows wheat and vegetables.
- [ ] Burn its farm (or `castle hunger 0`) and kill a few soldiers: `castle food` shows the refill pace at × 0.25; refilling takes ~4 times longer.
- [ ] Leave the farms be and pass a few days (`time`): carts keep the fort fed (fed stays near 1).
- [ ] With the store eaten bare, `prices` at the fort: every food at twice its base.

## Phase 28 play-test checklist (owner): defending farms and refilling castles

`tools/run.sh -- --seed=1`, console `grow adult`, `garrison on`; the farm by fort `-1_0` is near the start (`farm` shows it).

- [ ] Land on the fields: farmers run, and soon 4 soldiers march down the road from the fort to fight.
- [ ] Fly off: after about 20 s of calm they march home up the road into the courtyard.
- [ ] Break the farm house (`farm break house`), then land by the road foot: a farmer runs up the road into the fort.
- [ ] At 10:00 and 15:00 a farmer carries a load up the road; `castle store` shows it arrive.
- [ ] Kill every soldier of a fort: a message says its farms will send new ones; `castle levy` shows when.
- [ ] Stay near (or `time` forward a day): a recruit walks up the farm road and joins; over ~3–5 days the fort fills again.
- [ ] Kill the soldiers and then the farmers: the fort is a ruin for good, with XP.
- [ ] Do sallies and refill times feel right?

## Phase 22 task 5 play-test checklist (owner): humans against dragons

Two machines (or two game windows): `tools/run.sh -- --host --seed=1` plays a dragon; `tools/run.sh -- --connect=127.0.0.1 --body=human` joins as a human (or pick "Play as: Human" on the Join page).

- [ ] The human shoots the dragon with the bow: the dragon's health falls (8 a full draw); 13 arrows kill an adult.
- [ ] The dragon bites, claws and breathes fire at the human: health falls (an adult: 3 blows kill); after the fire it burns on a few seconds.
- [ ] The human raises the shield (Mouse 2) facing the dragon: a bite takes far less.
- [ ] On a horse (`ride horse`, `E`), the dragon's blows mostly hurt the horse; its death throws the rider.
- [ ] The dragon kills the human: the dragon gets XP; the human comes back at a castle gate with its XP (the bar under the health bars).
- [ ] The human kills a deer: XP; `xp` in the console shows the level.
- [ ] On the host, console `setting pvp 0`: the dragon cannot hurt the human, nor the human the dragon.
- [ ] Does a lone archer against a juvenile feel fair, and against an adult hopeless enough? (`balance humans` for the numbers.)

## Phase 22 task 4 play-test checklist (owner): riding

`tools/run.sh -- --seed=1 --body=human --save=human`; you start at a castle gate; console `tpcastle nearest stable` (or walk to the stable shed in a courtyard corner).

- [ ] Walk up to a stable horse: it does not shy from you. `E` gets you on; the HUD shows the horse's health after the weapon line. `garrison` shows one horse fewer.
- [ ] W trots, Shift+W gallops; the horse turns at its own pace (does it feel right, or too slow to steer?); no jumping; stamina does not fall.
- [ ] Ride to the sea: the horse stops at the edge of deep water.
- [ ] X skips the crossbow while riding and the lance on foot. Swing the sword at a deer by the horse's feet (`spawn deer 1 3`).
- [ ] Lance: `npc fire adolescent 60`, hold Mouse 1 and gallop through it: one strike (the lance comes up); at a trot nothing.
- [ ] `E` again: you get off beside the horse; it stays there grazing; `E` gets you back on.
- [ ] `spawn wolf 2 10`: their bites mostly hurt the horse; `ride hurt 1000` at a gallop throws you (you lose about a quarter of your health; the horse lies dead).
- [ ] Quit while riding and Load: back in the saddle.

## Phase 22 task 3 play-test checklist (owner): a human's weapons

`tools/run.sh -- --seed=1 --body=human --save=human`; walk away from the castle; console `spawn deer 1 6`, `spawn wolf 1 10`, `npc fire adolescent 12`.

- [ ] Mouse 1 swings the sword; the deer dies in a few hits; stamina falls; swings come no faster than ~1 a second.
- [ ] Hold Mouse 2: the shield goes up, you walk only; a wolf biting from in front hurts much less.
- [ ] X: spear (a long thrust, reaches farther), bow (hold Mouse 1 to draw, the HUD shows the draw; let go to shoot; a quick tap shoots nothing), crossbow (one shot, "reloading 3 s").
- [ ] Arrows and bolts fly where the screen centre is; do they land near the aiming dot? (The pitch is aimed from the eyes at what the screen centre shows; arrows still drop over distance.)
- [ ] Hit the still dragon with each weapon; walk to the castle and swing at its people: nothing happens to them.

## Phase 22 task 2 play-test checklist (owner): playing a human

`tools/run.sh -- --seed=1 --body=human --save=human` (or the start menu: New game, Play as Human).

- [ ] You start outside a castle gate, facing away from it; the castle's people walk about and leave you alone.
- [ ] Walk, run (stamina falls; at empty you only walk), jump (about knee high), swim in the sea (head out, the dive key goes under); the camera feels right at this size.
- [ ] Hold the eat key in water: the water bar fills.
- [ ] `tp` somewhere: you land on the ground. Walk off a high cliff: you die, and are back at a castle gate in 5 s.
- [ ] Quit and Load: still a human, where you were. Start the same save as a dragon (`-- --save=human`, no `--body`): your dragon is as you left it.

## Phase 21 task 5 play-test checklist (owner): a whole raid

`tools/run.sh -- --seed=1 --save=raids`; console: `grow adult`, `tpcastle -1_0 gate`, fly ~200 m away, `nest build`, `young lay` twice, stay near the eggs.

- [ ] `raid warn`: the horn from the fort's way, the HUD line, the red "Raid!" marker; `raid now` a moment later: no second horn, the party comes out of the gate.
- [ ] Fight them as they come (fire, bites): can an adult at level 1 save at least one egg? Killed raiders are one fewer at the fort (`garrison`).
- [ ] `raid off` while a party is out: they turn for home; `raid info` says raids are off; `raid on`: a new raid timed 2–4 days off.
- [ ] Away with a mate (court one first, fly > 1 km off): `raid now`, then `timescale 60` for ~40 s (two in-game days), `timescale 1`, `raid now` again: the mate wins both and is back to full in between.
- [ ] Clear the fort (`castle clear` near it, or kill them all): `raid info` says no castle raids the nest.

## Phase 21 task 4 play-test checklist (owner): raids while you are away

`tools/run.sh -- --seed=1 --save=raids`; console: `grow adult`, `tpcastle -1_0 gate`, fly ~200 m away, `nest build`, `young lay` twice, then fly 1 km or more away.

- [ ] `raid now` with no mate: "Raiders from the fort came to your nest while you were away: an egg was lost." Back at the nest one egg is gone; `garrison` at the fort shows nobody missing.
- [ ] With a mate at the nest (court one first), away again, `raid now`: "your mate drove them off but was hurt (1 of 3 raiders fell)"; back home the mate is hurt; the fort is one short.
- [ ] Another `raid now` right after: the hurt mate loses, an egg goes, the mate lives.
- [ ] Is a full mate losing ~3/4 of its health to three footmen too harsh, or should it win easier?

## Phase 21 task 3 play-test checklist (owner): the raid party

`tools/run.sh -- --seed=1 --save=raids`; console: `grow adult`, `tpcastle -1_0 gate` (the fort near the spawn), fly ~200 m away on open ground, `nest build`, `young lay` twice, stay by the eggs.

- [ ] `raid now`: a party (3 at level 1; `raid info` shows it) comes out of the fort's gate and runs at your nest. Do they find the way (round slopes and water)?
- [ ] At the nest they break the eggs first ("Your egg was broken."), leaving you be while an egg is left; then they come for you.
- [ ] Fly 100 m off: "The raiders turn for home."; they walk back in through the gate and patrol the courtyard; the raid sign on the home marker goes when the last is in.
- [ ] Another `raid now` and fight them: kills give the usual XP; kill two of three: the last turns for home. `garrison` at the fort shows them missing.
- [ ] With a mate at the nest (court one, or a new world): they go for the mate before you.
- [ ] Higher level (`xp 5000` or so): bigger parties, riders on horses and, from the big castle, knights.
- [ ] Too strong, too weak, too slow to arrive (a nest 1.5 km off takes ~4–5 minutes on foot)?

## Phase 21 task 2 play-test checklist (owner): raid warning

`tools/run.sh -- --seed=1 --save=raids`; console: `grow adult`, `tpcastle -1_0 gate` (the fort near the spawn), fly ~300 m away, `nest spot`, `nest build`.

- [ ] `raid info`: the fort raids your nest; next raid in 2–4 days; the party's size.
- [ ] `raid warn`: a war horn from the fort's direction (turn the camera: it comes from that way), a line "A war horn sounds from the fort to the …", the home marker turns red with a crossed sign and "Raid!". Does the horn sound right (low, distant)?
- [ ] Save, quit and load: `raid info` shows the same next raid.
- [ ] `raid now`: the party marches (task 3); the sign goes when it is over; `raid info` shows the next one 2–4 days on.
- [ ] `castle clear` at the fort: `raid info` says no castle raids it (or the next castle in range does).

## Phase 20 task 4 play-test checklist (owner): regrowth

`tools/run.sh -- --seed=1 --save=regrow`; console: `grow adult`, `tpcastle -1_0 gate` (the fort near the spawn).

- [ ] Kill all but two (leave an archer on the wall): `garrison` shows "held, regrowing 1 a day". `castle regrow` (one day): one footman is back in the courtyard. Kill one more so one is left: still 1 a day.
- [ ] Without the console: fly away, play (or fast-forward with the time menu) a day and come back: one more is there. Save and load in between: the progress is kept.
- [ ] `castle regrow 30`: back to full, the knight last, the riders on horses.
- [ ] A cleared castle (`castle clear`): `castle regrow 5` says it is a ruin; nobody comes back.
- [ ] Is a day per 4 survivors the right pace (a fort with 2 left takes ~6 in-game days, 2 hours real)?

## Phase 20 task 3 play-test checklist (owner): clearing a castle

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `tpcastle -1_0 gate` (the fort near the spawn).

- [ ] Kill the garrison one by one (or `castle clear` for the rest): while one is alive nothing happens; the last one dead shows "Fort cleared: … a ruin for good. +200 XP" and the stable's horses run off.
- [ ] `garrison` shows `cleared`; fly 1 km away and back: nobody is there. Save and load (with a save name): still empty.
- [ ] Is 200 (fort) / 400 (stone castle) a fair reward next to the kills (~665 for a fort's 12)?

## Phase 20 task 2 play-test checklist (owner): broken walls saved and shared

- [ ] `tools/run.sh -- --seed=1 --save=walls`; `grow adult`, `tpcastle -1_0 yard`, `castle break 3` and claw another piece half down; save and quit (Esc), load: the rubble and the half-worn piece (`castle walls`) are still there.
- [ ] Multiplayer: host and join; the host breaks a wall: the joined player sees the rubble (and can walk through the gap); a player who joins later sees it too.

## Phase 20 task 1 play-test checklist (owner): breaking walls

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `tpcastle -1_0 yard` (the fort near the spawn), `garrison off` if the garrison gets in the way.

- [ ] Claw a wall piece from the courtyard: `castle walls` shows its health going down; it breaks into a heap of rubble in ~25 strikes and you can walk out through the gap.
- [ ] As an earth dragon (new world, or `ability rock_spit`): about 4 rocks break a fort wall piece; rocks no longer fly through walls.
- [ ] Fire breath on a wall wears it down (20 a second; ~15 s for a fort wall piece).
- [ ] With the garrison on: break a wall piece an archer stands on; it drops onto the rubble and is hurt (or dies, counted as your kill).
- [ ] Land on rubble: you stand on the heap, not in the air where the wall was.

## Phase 19 task 3 play-test checklist (owner): knights in the castles

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `castles`, then `tpcastle <id> gate` at the fort near the spawn (1 knight) or the big `castle` 0_-1 (2), and land 60 m out of the gate.

- [ ] The fort's knight rides out with its 2 riders; `garrison` shows `knight 1/1` and 5 horses.
- [ ] An adult beats a knight with real effort: step aside from the charges, bite the horse while it wheels, finish the knight on foot from the side. Each charge you fail to dodge costs ~30.
- [ ] A juvenile (`grow juvenile`) should flee: two charges kill it.
- [ ] Killing a knight gives 100 XP.

## Phase 19 task 2 play-test checklist (owner): knights' charge

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `findbiome plains`, then `rider knight 1 60` (or `tpcastle <id> gate` at the big `castle` 0_-1 and land 60 m outside).

- [ ] The knight rides at you at a gallop, lance couched level and shield up, strikes once as it passes, rides on, turns in a wide circle and comes again. Close up, it first rides off before turning to charge.
- [ ] A late step (or short hop) aside makes it miss.
- [ ] Biting it from the front does about half of a bite from the side or behind (`humans` shows its health).
- [ ] Hover over it out of lance reach: it waits below you instead of charging.
- [ ] Kill its horse: it gets up with a sword and fights on foot.
- [ ] Does the charge feel dangerous but fair (40 a pass, one every 5–6 s)? Balance is task 3.

## Phase 18 task 4 play-test checklist (owner): cavalry

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `castles`, then `tpcastle <id> gate` (the fort near the spawn has 2 riders; the big `castle` 0_-1 has 2 riders and 2 horse archers).

- [ ] In the courtyard the riders sit their horses (blue tunics, spears); the stable keeps the rest of the horses (fort 2, castle 2).
- [ ] Land 60 m out of the gate: the riders trot through the gate and gallop at you; horse archers ride out, stop and shoot.
- [ ] Run (or fly low) away across the plain: the riders follow up to ~400 m from the castle, footmen stay near it; farther, they give up and canter home.
- [ ] Kill a rider: the horse runs off wild; `garrison` shows the stable one horse fewer, and it stays so after flying 1 km away and back.
- [ ] Does riding through the gate look all right (they trot inside the walls)? Do they ever get stuck in the courtyard?
- [ ] Known: horses and riders pass through each other and through the stable shed.

## Phase 18 task 3 play-test checklist (owner): riders

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `findbiome plains`, then `rider footman 3 80` (or `rider archer 2 60`).

- [ ] The riders sit their horses: legs down the horse's sides, hands forward, leaning in at the gallop. Does it look right (height in the saddle, where on the back)?
- [ ] They spot you, shout and gallop at you (far faster than men on foot), slow as they close and strike down from the saddle; three come from different sides, not all on one spot.
- [ ] Kill a rider: its horse runs off and lives wild (it flees you like a wild horse). Kill a horse: the rider gets up and fights on foot.
- [ ] Mounted archers stop and shoot from the saddle; up close they use the knife.
- [ ] Multiplayer: a client sees the riders seated.
- [ ] Known: riders and horses pass through each other; castles do not send riders out yet (task 4).

## Phase 18 task 2 play-test checklist (owner): castle stables

`tools/run.sh -- --seed=1 --nosave`; console: `castles`, then `tpcastle <id> gate` (walk in) or `tpcastle <id> stable` (across the courtyard from it).

- [ ] A wooden shed with a hay rack stands in a courtyard corner (not by the gate, not by a catapult), and the castle's horses (stone castle 6, fort 3) graze about it. Does the shed look right next to the walls and the keep?
- [ ] Come in at the gate or land in the courtyard: the horses bolt together to the side of the courtyard away from you and wait there facing away. They never run out of the gate.
- [ ] Kill one (`garrison` shows `horse 2/3`): a big corpse; fly 1 km away and back: still one fewer. The soldiers do not lose heart over a dead horse.
- [ ] Known: the shed is not solid (you and the horses pass through its posts); in the fort the keep hides the far corner, so they run only ~18 m.

## Phase 18 task 1 play-test checklist (owner): wild horses

`tools/run.sh -- --seed=1 --nosave`; console: `findbiome plains`, then look about (or `spawn horse 6` in front of you).

- [ ] Herds of 4–9 horses graze on the plains. Do they look like horses (long legs, raised head on a long neck, black mane and tail)? Next to a deer (`spawn deer`) a horse is clearly bigger.
- [ ] Walk toward a herd: when the nearest one sees you (~60 m) the whole herd bolts together, whinnying when hurt. On foot you cannot catch them (15 m/s); from the air you can.
- [ ] Kill one: a big body (140 food) you cannot lift (350 kg); the XP line says 50 (100 if hunt-sense marked).
- [ ] Too skittish, too fast, too many? Numbers in `content/fauna/horse.tres` (`flee_distance`, `run_speed`, `habitats`).

## Phase 17 task 4 play-test checklist (owner): circling a castle

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `tpcastle 0_-1 gate` (the big castle, 6 archers, 2 catapults).

- [ ] Fly round it yourself, ~90 m out, slowly: arrows hit now and then, a stone now and then (35). Then at full sprint: most arrows fall behind or wide; you lose little. Weave and it is less still.
- [ ] Hover in front of the wall at 50 m: the archers hit you often (a hovering dragon is easy).
- [ ] `circle 8 90` / `circle 24 90` flies the circle for you (`circle off` to stop); watch your health. Too hard, too easy? Numbers: `aim_spread_per_speed` in `src/humans/human_def.gd` (archer) and `content/siege/catapult.tres`; arrow speed and damage in `content/abilities/arrow.tres`.
- [ ] Wiki: `docs/wiki/humans.md`, "Flying past a castle". Right?

## Phase 17 task 3 play-test checklist (owner): catapults

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `castles` (the big `castle` style `0_-1` is 1.8 km E), `tpcastle 0_-1 above`, then `siege`.

- [ ] Two catapults stand in the courtyard corners, facing out, each with two footmen behind it. Does the catapult look right (frame, wheels, arm, stop beam)? Do they stand clear of the corner towers?
- [ ] Land 50–120 m outside, in front of one: it turns to you (slowly), the arm is cranked back, then it snaps up and a stone with a deep thump comes over the wall. Stand still: some land on you (~35 health). Keep moving: they miss.
- [ ] Closer than 35 m: it cannot throw at you. Come within ~14 m: the crew fights you.
- [ ] Kill both crewmen (`siege nocrew` for a quick try): it stops. Bite or burn it (400 health; bites do half): it falls apart with a crash, 60 XP; `garrison` shows catapult 1/2, also after leaving and coming back.
- [ ] Known: stones fly through the castle's walls; no wreck lies after breaking it.

## Phase 17 task 2 play-test checklist (owner): archers shoot

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `human archer 3 50` (on open ground) or fly to a castle (`tpcastle above`).

- [ ] The archers stop, turn to you, draw (bow held out upright, string hand to the face) and shoot every 2–3 s. Does the draw look right?
- [ ] Stand still at 40–50 m: most arrows hit (about 4 health each). At 110 m or more: most miss.
- [ ] Fly past fast, or turn after an arrow leaves: it misses behind you. Fly straight and steady: they lead you and hit.
- [ ] At a castle the wall archers stay on the walls: they shoot when you are within ~140 m, and just watch when you are farther. Land next to one: it fights with a knife.
- [ ] Too hard, too easy? Numbers: `aim_spread`, `aim_spread_per_m`, `missile_range` in `content/humans/archer.tres` (the defaults are in `src/humans/human_def.gd`); the arrow's damage and cooldown in `content/abilities/arrow.tres`. Balance comes in task 4.
- [ ] Known: an archer behind a hill shoots into the hill.

## Phase 17 task 1 play-test checklist (owner): arrows and stones

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`.

- [ ] `missile arrow` (40 m in front, 8 m up): an arrow flies at you, pointing along its flight, with a bow's twang; it hits for about 4 health and thuds. `missile arrow 100`: a longer, higher arc; walk or fly sideways and it misses. Does the arrow look right (size, colours)?
- [ ] `missile catapult_stone 70`: a big stone with a deep thump comes down on you: about 35 health, a dust cloud, no crater in the ground.
- [ ] Earth dragon (`ability rock_spit`): rock spit still knocks craters; an NPC earth dragon's spit still finds you (its aim changed a little: exact now on hills).
- [ ] Multiplayer: a client near the server's dragon sees the arrow fly.

## Phase 16 task 5 play-test checklist (owner): killing humans

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `tpcastle gate`.

- [ ] Kill a footman: it falls on its back and leaves a body you can eat or carry (meat, 25 food). The XP line says "killed a footman" (53 XP; an archer 47). Too much, too little? The number is `xp_human_factor` (1.25) in `content/levelling/default.tres`.
- [ ] Hunt sense (H) lights the humans too; a marked kill pays double.
- [ ] Kill some, fly 1 km away, come back: the dead stay dead.
- [ ] Wiki: read `docs/wiki/humans.md`. Clear, right, anything missing?

## Phase 16 task 3 play-test checklist (owner): garrisons

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `castles`, fly to the nearest (the fort 1.5 km SW) or `tpcastle gate`.

- [ ] Within ~600 m the garrison is there: `garrison` says how many are about. The fort: 6 footmen walking the courtyard, 3 archers standing on the walls (they shift a step now and then). The big `castle` style: 10 and 6.
- [ ] Land near: the footmen shout and come out by the gate. Archers stay on their walls (their bows come in Phase 17).
- [ ] Kill some, fly 1 km away and come back: the dead stay dead (`garrison`: e.g. footman 4/6); the hurt come back whole. Kill most: the rest run when they see you.
- [ ] `garrison empty` / `garrison fill`: the castle empties or fills up again.
- [ ] Saved (task 4): kill a few, save and quit (`tools/run.sh -- --seed=1 --save=humans`), load: `garrison` shows the same count. Multiplayer: a client's `garrison` near the castle shows the server's count; a footman one player kills is gone for the other.
- [ ] Frame rate near a castle with its garrison about (`perf`: the `garrisons` and `fauna_step` lines stay small).

## Phase 16 task 2 play-test checklist (owner): humans fight

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `tpcastle gate`, then `human footman 4 25` (they spawn by the castle and belong to it). Or `tpcastle yard` and `human footman 4 12`.

- [ ] Stand still: one footman stops, faces you and shouts (a grunt), the others come running; they surround you and swing; your health drops (6 a swing less a little for scale, every 1.2 s each).
- [ ] Bite or claw them: mail takes a fifth of each hit. Kill three: the last one runs off (out of the gate if inside).
- [ ] Walk away 130 m from where they were spawned: they stop chasing and go back to walking about.
- [ ] Inside the walls they walk about the courtyard and never through a wall, tower or the keep; to reach you outside they go out by the gate and down the new **stone ramp**. Does the ramp look right? Do they float or sink anywhere?
- [ ] Hover or fly over 60 m above them: they gather and watch, not chase.
- [ ] As a hatchling (`grow hatchling`), they notice you only within ~30 m.
- [ ] Wolves and deer no longer walk through castle walls.

## Player wiki (2026-11-16)

Owner request: a player wiki, Markdown in the repo: `docs/wiki/` (start at `docs/wiki/README.md`). 16 pages; data tables generated from `content/` by `tools/wiki.sh` (test `test_wiki` keeps them current). For the owner: read it through and say what is wrong, unclear or missing.

## Play-test feedback

Owner play-tests are logged in `docs/PLAYTEST.md` (open items first). 2026-11-15: rocking an egg takes a second off each rock; hatchlings fly (flapping ×3 stamina), juveniles tire faster (×2); a young dragon's paws and jaw shrink with it; flight, landing and pause items — all done. Last open item (caves) done 2026-11-16: no hum or drips; every effect echoes in a cave, and the world outside fades out deep in.

## Castles, humans and horses: planned (2026-11-16)

Owner request: castles with foot soldiers, archers, catapults and knights; wild and tame horses; raids on a nest near a castle every few days (more humans at a higher level) until the castle is cleared; survivors repopulate; later, play as a human. Planned as Phases 15–22 in `docs/ROADMAP.md`; umbrella design note `docs/design/castles.md`; decisions in `docs/DECISIONS.md` ("Castles, humans and horses — plan"). Nothing built yet.

## Phase 27 play-test checklist (owner): farm store and broken farms

`tools/run.sh -- --seed=1`, `tpfarm nearest gate` (the fort's farm `-1_0/0`); `grow adult`; `store`, `farm walls`.

- [ ] `store` shows what the farmers brought in (harvests, milk, eggs, wool); it fills over a day or two (`field grow 24`).
- [ ] As a fire dragon, burn the barn down (about 10 s of breath): it falls into a low charred heap you can walk through; nearby fences may burn too.
- [ ] As a frost or water dragon, break another building or fence piece (slower); claws work too, bites do not.
- [ ] Stand in the burnt barn and eat (F): meat and eggs first, then milk, grain and vegetables; the wool stays; `store` goes down.
- [ ] As a hatchling or juvenile, eat at the barn door without breaking it; as an adult you cannot.
- [ ] Break a pen's fence: its animals bolt; break the house: the farmers run off over the fields instead of hiding.
- [ ] Save, quit, load (and in multiplayer, on the other player's screen): the heaps and the emptied store are the same.

## Phase 26 play-test checklist (owner): crops and farmers

Start with `tools/run.sh -- --seed=1` and `tpfarm nearest gate` (the fort's farm `-1_0/0`), or any farm (`farms`).
- [ ] The fields show their stages: bare furrows, dark seed rows, shoots, green crops, ripe golden wheat/barley, cabbages, carrot and turnip tops; stubble after harvest.
- [ ] By day 3–4 farmers (straw hats, pitchforks) come out of the house; watch one plough, sow, fetch water at the well and water, harvest and carry to the barn (`fields`, `farmers`, `barn` show what is going on; speed time with the fast-forward buttons).
- [ ] They milk the cows, shear the sheep and gather eggs (`farm produce` drops, `barn` fills).
- [ ] Fly in close as an adult: the farmers run into the house and stay in a while; as a hatchling they poke at you.
- [ ] At 20:00 they go in; at 6:00 they come out.
- [ ] Land on a ripe wheat field and eat (F): food goes up, the field turns to stubble.
- [ ] Leave for a day (or `field grow 24`) and come back: the fields moved on.
- [ ] The frame rate holds near a farm.

## Phase 25 play-test checklist (owner): farm animals

`tools/run.sh -- --seed=1`; console `tpfarm` (the fort's farm `-1_0/0`: 3 cows, 4 pigs, 10 chickens), `farm animals`; a dairy for sheep and goats (`farms`, then `tpfarm <id>`).

- [ ] The animals look right: cow (patches, udder, horns), pig (snout, curly tail), sheep (fleece, dark face), goat, chickens (comb, wings that flap when they run).
- [ ] They graze in their pens and never walk through a fence; land by a pen: they crowd to its far side; by the coop the chickens scatter.
- [ ] As an adult, swoop on the farm and carry off a cow (`grow adult`); eat it (beef).
- [ ] Fly 2 km away and back: the cow you took (and any you killed) is still missing; save, quit, load: still missing.
- [ ] `farm fence break <pen>`: that pen's animals run off and live as wild animals.
- [ ] The frame rate holds at a farm with its animals.

## Phase 24 play-test checklist (owner): roads

`tools/run.sh -- --seed=1`; console `roads`, `tproad` (the fort `-1_0`'s farm road), `tproad -1_1|-2_2` (a 2.6 km castle road).

- [ ] Follow a road from a castle's gate to its farm and on toward the next castle: it looks like a road (gravel between castles, earth to farms), lies on the ground, never climbs a cliff or runs into a lake.
- [ ] No trees or bushes on a road; dig a hole in one (it is gone there).
- [ ] `road walk footman` (and `road walk footman run`) near a road: the footman keeps to it, stops at the far end and stays round there; come close and it fights, then walks on.
- [ ] The frame rate holds flying along roads.

## Phase 23 play-test checklist (owner): farms

`tools/run.sh -- --seed=1`; console `farms`, then `tpfarm` (the nearest, `-1_0/0`, 1.7 km SW of the start).

- [ ] The farm sits well on its hill: the terrace wall meets the ground all round, the ramp runs down from the gate to the ground, nothing floats or sinks.
- [ ] Fly round it: house, barn, well, fences and pens look right from every side (no missing or inside-out faces); the fields follow the slope and look ploughed.
- [ ] Land in the yard, on the barn's roof (`tpfarm barn`) and on a field (`tpfarm field`): you stand on them; you cannot walk through fences or buildings.
- [ ] No trees or bushes on the yard, ramp or fields; the forest comes up to the fields.
- [ ] Look from the fort (`tpcastle -1_0 tower`): the farm is in reach, its gate faces the fort.
- [ ] Visit a dairy and a grain farm (`farms`, then `tpfarm <id>`): different pens and many more fields.
- [ ] The frame rate holds flying over farms.

## Farms, roads and the economy: planned (2026-11-19)

Owner request: farms near castles (close enough for the castle to fight for them), roads between castles and farms that people travel, farm animals (cows milked, chickens lay eggs, pigs, sheep, goats) and crops a dragon can eat, farmers ploughing, planting, watering and harvesting, and a store per farm as the seed of a human economy; the end goal is a human player building castles, farms and barracks to raise soldiers. Owner choices: farms regrow a castle's garrison (a castle is a ruin only when it and all its farms are empty); every elemental attack damages every building; a dragon eats animals and crops and raids the store; the economy (coin, trade, building, barracks) is an outline in the ROADMAP backlog for now. Planned as Phases 23–28 in `docs/ROADMAP.md`; umbrella note `docs/design/farms.md`; decisions in `docs/DECISIONS.md` ("Farms, roads and the human economy — plan"). Nothing built yet.

## Next task

1. Apply any new owner play-test feedback first, one task per item (`docs/PLAYTEST.md`).
2. Otherwise Phase 28 task 4 (console, scenarios `farm_defence` and `castle_refill`, mp, balance, wiki), then the full check.
3. Road follow-ups (backlog): road speed for the human player (client-predicted movement), bridges.
3. Phase 22 follow-ups still open (unscheduled): wild dragons that hunt human players, slow/push breath on a human, horse stamina, human upgrades, human-vs-human fights.

## Phase 15 play-test checklist (owner): castles

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `castles` (the nearest is a fort 1.5 km SW), `tpcastle above` (or fly there).

- [ ] Fly to a castle: it can be seen from far (about 1.8 km at view distance 1), sits well on the ground on its stone base, no trees grow through it. Does it look like a castle? Too plain, too grey, wrong size against your dragon?
- [ ] Land on a wall, a tower and the keep's roof; walk along a wall; walk in through the gate (`tpcastle gate`) and about the courtyard (`tpcastle yard`). You never fall through or get stuck.
- [ ] The frame rate holds near a castle and flying over several (`perf`: the `castles` line stays small).
- [ ] `castle info` and `tpcastle <id> wall|tower|gate|above` work for another castle from the list (the big `castle` style is `0_-1`, 1.8 km E).
- [ ] Multiplayer: another player sees the same castles and can land on them.
- [ ] Known, not yet handled: digging aimed at a wall digs the ground behind it. (Animals are kept out of castles since Phase 16 task 2.)

## Wing streaks and drift play-test checklist (owner, 2026-11-16)

Owner request: streaks off the wings flying fast or turning tight; a little drift in turns; adjustable; not an upgrade. `tools/run.sh -- --seed=1 --nosave`; console: `grow adult`. Climb high, glide, hold A or D; dive or stoop.

- [ ] A hard bank (A or D held) at glide speed: thin white streaks from both wing tips; a gentle glide shows none. In the bank the dragon slides a little wide of the turn (about 34°), and lines up again when you let go.
- [ ] A dive or stoop: streaks from about 32 m/s, full from about 54 m/s.
- [ ] Too much drift or too little? Console `drift 2` doubles it, `drift 0` turns it off, `drift` shows it. Owner play-test: `drift 3` felt best, now the default. The kept number is `air_drift` (0.45 s) in `src/dragon/dragon_def.gd`.
- [ ] Streaks too strong, too long, too early? Console `streaks 0.5` (strength), `streaks speed 1.8 3` (× glide speed), `streaks turn 1.0 1.5` (g), `streaks length 0.45` (s); `streaks` shows them. Tell me the numbers to keep (`src/dragon/streak_rules.gd`).
- [ ] Multiplayer: another player's streaks show.

## Blood spatter play-test checklist (owner, 2026-11-16)

Owner request: red pixels scatter from whatever takes damage. `tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `wild go` (or hunt a deer).

- [ ] Bite or claw an animal or a wild dragon: a spray of small red drops flies off it and falls. Hit harder (or a bigger body): more drops.
- [ ] Get hit by the wild dragon: you bleed too. Breath on a body: a steady trickle, not a fountain.
- [ ] Starving or a hard landing costs health without blood.
- [ ] Too big, too small, too many, too dark? Numbers: `PIXEL` (0.14 m) and `LIFETIME` in `src/combat/blood_spatter.gd`; piece count in `src/combat/blood_rules.gd`.
- [ ] Multiplayer: a client sees the blood of hits near it.

Also found 2026-11-16 (not changed yet, owner to choose): a wild earth adult kills a plain fire adult in ~5 s; a rock spit already in the air lands together with its first bite (30 + 45 in 0.02 s), which reads as a one-hit kill.

## Zoom climb play-test checklist (owner, 2026-11-16): passed

Owner play-tested 2026-11-16: "working great".

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`. Climb high with Space, then dive (look down with W, or stoop with middle mouse), then look up with W held.

- [x] Pulling up out of a fast dive keeps speed for a good while and wins back much of the height (unit test: a stoop from 75 m/s regains ~84 m, was ~55 m; ~45 m/s two seconds into the climb, was ~32).
- [ ] It still slows down and stalls if you hold the nose up; dive-and-climb never gains height overall.
- [ ] Upgrades (U) → Sleek Wings: each rank −12 % zoom drag (rank 5: ~97 m regained). Worth a point?
- [ ] Too much, too little? The number is `zoom_drag` (0.3) in `src/dragon/dragon_def.gd`; per rank `zoom` in `content/upgrades/sleek_wings.tres`.

## Phase 14 play-test checklist (owner): home marker and hunt sense

`tools/run.sh -- --seed=1 --nosave`; console: `grow adult`, `nest spot`, hold N to build.

- [ ] Fly 200 m or more from your nest: a small pale diamond sits on the nest with the distance under it. Turn away: it moves to the screen's edge as a small arrow pointing the way (at the bottom when the nest is behind you). Within 30 m it fades out. Subtle enough? Easy enough to follow?
- [ ] As a hatchling or juvenile with no nest of your own, the marker shows the species' nest (your mother's).
- [ ] Options → General → Home marker: Off hides it.
- [ ] Press H: for 6 s the animals within 70 m turn amber and can be seen through hills and trees, each with a small chevron over it; wild dragons turn red. Your mate, young and mother do not. "Hunting" and a bar under the XP bar; then "Hunt sense in 20 s". A press in that time says your senses need rest.
- [ ] Upgrades (U) → Keen senses: each rank +20 % time and reach (rank 5: 12 s, 140 m).
- [ ] Kill an animal that glowed (within 2 minutes after the sense): the XP line says "hunted a …" and gives twice the XP of a plain kill.
- [ ] Too bright, too dim, too long, too short, rest too long? Say which number.

## Phase 13 play-test checklist, part 7 (owner): release builds

Build with `tools/export.sh` (once before: `tools/setup.sh --templates`, 1.3 GB). The folders and archives are in `build/0.13.0/`.

- [ ] Linux: unpack `DragonLife-0.13.0-linux-x86_64.tar.gz` somewhere outside the project, run `./DragonLife.x86_64`: the start menu, a new game, sound and music, saving and loading.
- [ ] Windows: copy `DragonLife-0.13.0-windows-x86_64.zip` to a Windows PC, unpack, run `DragonLife.exe` (Windows may warn about an unknown publisher: "More info" → "Run anyway"). Same checks.
- [ ] Host on Windows (New game, Players: "Host: others may join"), join from Linux (Join a game, the PC's address; UDP 24555 open in Windows' firewall). See each other, fight, dig.
- [ ] Dedicated server from the release folder: `./server.sh --seed=5` (or `server.bat --seed=5` on Windows); join it; `players` lists you; `quit` + Enter saves and stops; start it again and the world is the same.
- [ ] The README in each folder: clear enough for someone who has never seen the game?

## Phase 13 play-test checklist, part 6 (owner): balance

`balance` in the console prints the numbers of one life (`balance mother`, `balance levels`, … and a species).

- [ ] A new life (`tools/run.sh -- --seed=1 --nosave`, from the egg): the mother's first meal comes soon after hatching; later she flies out only when you are getting hungry (about every 7 minutes as a hatchling), and you never run out of food in the nest while she is about.
- [ ] Level 2 comes some 20 minutes after hatching ("grew into a …" also gives XP at each stage).
- [ ] As a juvenile, a wild adult is clearly too strong (flee); as an adult, a wild adolescent is beaten.
- [ ] Anything that feels too slow, too fast, too much or too little: say which number (the table names them).

## Phase 13 play-test checklist, part 5 (owner): performance

Play normally (`tools/run.sh -- --seed=1 --start=juvenile`); `perf` in the console shows where the time went since `perf reset` (ms per second of 1000), plus fps and draw calls.

- [ ] The game feels smooth at the nest with the mother and animals about, and in fast flight (a hitch now and then while flying fast over new land is the terrain arriving).
- [ ] Animals near you move as smoothly as before (they now think and step 10 times a second instead of 20; they are drawn in between). Deer fleeing, wolves chasing: no stutter, no sliding through slopes?
- [ ] The game starts a little faster (sounds are baked side by side: ~0.8 s instead of ~1 s).

## Phase 13 play-test checklist, part 4 (owner): music

Start with the sound on (`tools/run.sh -- --seed=1 --start=adult`). `music` in the console says what the music is doing; `music play` begins a piece now, `music stop` ends it, `music mood day|night|danger|auto` forces a mood.

- [ ] The game starts quiet; after ~8 s a slow piece: a low drone, soft pad chords and a plucked tune. Pleasant, or does it grate? Too loud against the effects?
- [ ] A piece lasts 1–2 minutes, then quiet for 1–2½ minutes. Too often, too rare?
- [ ] `time 0`: night music, slower, a bell instead of the pluck, in a minor key.
- [ ] `hurt 20` (or get near a wild dragon, `wild`, until it growls): the danger music starts at once, faster with a low pulse; it ends ~8 s after the danger passes (12 s after the last hurt or growl). Low health (`setvital health 15`) keeps it going.
- [ ] Options → Sound: the Music slider changes the music (and nothing else); 0 mutes it.

## Phase 13 play-test checklist, part 3 (owner): ambience

Start with the sound on (`tools/run.sh -- --seed=1 --start=adult`). `ambience` in the console says what is heard where you are; `ambience <id>` plays a call 12 m away; `ambience busy 5` makes wildlife call five times as often.

- [ ] Stand in a forest by day: a soft wind, birds now and then from round about (warbles, chirps, a crow). Too often, too loud, too samey?
- [ ] `time 0`: crickets and an owl instead. Dawn and dusk mix both. Swamp at night: frogs. Desert by day: cicadas. Snow and volcanoes: nearly only wind.
- [ ] Fly fast and high: the wind rises and rushes higher; it settles when you land. Does it grate on long flights?
- [ ] Walk to the shore and swim: the surf grows as you near the sea or a lake, gone well inland or high above.
- [ ] Dig into a hillside or find a cave: wind, surf and birds fade; your steps, wings and bites echo (changed 2026-11-16: no hum or drips); deep in, nothing from outside is heard (a deer or another dragon out on the surface), but an animal or dragon in the cave with you is.
- [ ] Options → Sound: Effects changes the ambience too.

## Phase 13 play-test checklist, part 2 (owner): the world's sounds

Start with the sound on (`tools/run.sh -- --seed=1 --start=adult`). `sound` lists every sound; `sound <id>` plays one at the dragon.

- [ ] Bite or claw an animal: a thud and its cry (a deer bleats, a boar grunts, a wolf yelps, a rabbit squeaks); killed, a last, lower cry. Too often, too loud?
- [ ] Breathe (Q held, fire/ice/water dragons): a roar, a hiss, a gush, steady while held? Rock spit (earth): a thump when it leaves, a crash where it lands.
- [ ] Get near a wild dragon (`wild`): it growls while it warns. Hit by it, or hit another dragon: a thud, and (others') grunts.
- [ ] As a hatchling (`--start=hatchling`): the mother calls when she puts food in the nest.
- [ ] `young cold` at your nest with an egg: a falling three-note warning. `xp add` to a new level: a rising chime. Building a nest: a rustle and two notes.
- [ ] Menus: every button clicks (quietly). Options → Sound: Effects changes all of these.
- [ ] Host + join: the other player hears your fights and growls near them, not from far away.

## Phase 13 play-test checklist, part 1 (owner): the dragon's sounds

Start a game with the sound on (`tools/run.sh -- --seed=1 --start=adult`, or New game). `sound` in the console lists the sounds; `sound <id>` plays one at the dragon.

- [ ] Walk and run: footfalls in step with the feet, louder running? Too loud, too quiet, too samey?
- [ ] Take off and flap: one whoosh per down-stroke; gliding silent? Dive and land: a thud (and a grunt if it hurt)?
- [ ] Into water: a splash, then paddling strokes while swimming.
- [ ] Dig (E), eat or drink (F), bite, claw, display (R): crunch, chomp, snap, swipe, a call. Do any grate after a minute?
- [ ] `hurt 20`: a grunt; `kill`: a groan. As an egg (`--start=egg`), rocking knocks.
- [ ] A hatchling (`grow`/`age`) sounds higher than an adult; another player's dragon (host + join) is heard too.
- [ ] Options → Sound: the Effects slider changes all of these; Master mutes them.

## Phase 12 play-test checklist, part 5 (owner): keys and the whole way

Screenshot: `out/menu_flow_controls.png` (`tools/screenshot.sh menu_flow`; also `game`, `loaded`). The keys are kept in `options.cfg`, section `[keys]` (only the changed ones).

- [ ] The whole way: `tools/run.sh` → New game → play a little → Esc → Main menu → Load game → Play: the same dragon where you left it → Esc → Main menu → Load game → Delete → it is gone.
- [ ] Options → Controls: click Dig, press G: Dig shows G. Click Eat and press G: Eat gets G and Dig gets Eat's old F (the line under says so). Esc while it says "Press a key…" cancels (and does not close Options).
- [ ] Rebind *Take off / flap* to a mouse button or another key and Apply: does the dragon take off with it, and does the free camera (F3) rise with it?
- [ ] After Apply the keys work in the game at once and stay after quitting; Back without Apply keeps the old ones; *Reset to defaults* + Apply brings back W A S D etc.
- [ ] Do the upgrade screen's "U or Esc to close" and the level-up line show your key for Upgrades?
- [ ] Is anything missing from the list you would like to rebind? Are the names clear?

## Phase 12 play-test checklist, part 4 (owner): options

Screenshots: `out/options_{start,pause}.png` (`tools/screenshot.sh options`). The options are kept in `~/.local/share/godot/app_userdata/DragonLife/options.cfg`.

- [ ] Start menu → Options: change things, Back: nothing changed (open it again). Change them and Apply: they stay after quitting and starting again.
- [ ] Window: Fullscreen, Borderless and back to Windowed; a window size. Does the window do the right thing on your screen?
- [ ] Vsync off: does the game feel smoother or show tearing? (There is no frame-rate display yet.)
- [ ] View distance 50 % and 150 %, quality Low and High in a game (Esc → Options → Apply): does the land in the distance and the frame rate change as you would expect? Is High worth it on your machine?
- [ ] Your name: New game and Join start with it.
- [ ] Autosave Off: no "Saved" line any more; 5 minutes: one every 5 minutes. (There is no sound yet, so the volume sliders do nothing you can hear.)

## Phase 12 play-test checklist, part 3 (owner): the pause menu

Screenshots: `out/pause_menu_{open,hosted}.png` (`tools/screenshot.sh pause_menu`).

- [ ] In a game, Esc opens the menu; the game is paused (the time menu at the top right says Paused); Esc or Resume closes it and you steer again. Esc still closes the upgrade screen (U) and the console first.
- [ ] Save: the line under the buttons says "Saved just now"; reopened a few minutes later it says how long ago.
- [ ] Every minute a quiet "Saved" shows at the bottom right for a moment. Is it too much, or easy to miss?
- [ ] Main menu brings you to the start menu; Load the world: you are where you left. Quit game closes the game; loading it again you are where you left.
- [ ] Hosting (or joined to a friend): the menu says the game runs on, and your dragon stands still while it is open. A joined player has *Leave game* and a greyed *Save*.

## Phase 12 play-test checklist, part 2 (owner): host and join from the menu

Two machines on one network if you can (or two windows on one: `tools/run.sh` twice). Screenshots: `out/menu_join_{connecting,unreachable,host,server_gone}.png` (`tools/screenshot.sh menu_join`).

- [ ] New game with Players "Host: others may join" (port empty = 24555; allow UDP 24555 through a firewall). On the other machine: Join a game, the host's address, a name and a dragon; Join shows "Joining …" and then you are in the host's world.
- [ ] Load game with Host chosen above the list: the friend can join your saved world.
- [ ] Join an address where nothing runs: after about 10 s you are back at the menu with "Could not reach …"; Cancel on the Joining page goes back at once.
- [ ] While joined, the host quits (closes the window): the joined player is back at the menu with "The server closed the connection".
- [ ] A dedicated server (`tools/server.sh`), type `quit` + Enter: it saves and ends at once (it used to wait for another Enter); joined players come back to the menu.

## Phase 12 play-test checklist, part 1 (owner): the start menu

`tools/run.sh` (no arguments) now opens the start menu; anything on the command line (`-- --start=adult`, `--host`, `--save=…`) still starts at once. Screenshots: `out/start_menu_{main,new_game,load}.png` (`tools/screenshot.sh start_menu`).

- [ ] New game: give a world name, a seed (try a word: the same word gives the same world), your name, a dragon, Egg or Adult, Survival or Creative, a difficulty; Start. Are you that dragon in that world (`difficulty` in the console)?
- [ ] Quit (close the window), run `tools/run.sh` again, Load game: your world is listed (dragon, age, when saved); Play brings you back as the same dragon where you left.
- [ ] Delete a save: it asks first, then it is gone from the list (and from `~/.local/share/godot/app_userdata/DragonLife/saves`).
- [ ] Is the menu readable and in the right place at your window size?

## Phase 11 play-test checklist, part 4 (owner): a levelled line and balance

`tools/run.sh -- --start=adult` and play a while; or see `tools/run_scenario.sh bloodline` and the multiplayer test.

- [ ] Hunting now gives twice the XP it did (a deer 40, a rabbit about 1): a dragon that hunts should be about level 5 when grown (day 9), a quiet one level 3. Does a grown dragon reach level 10 at a fair pace (~4 hours of play)?
- [ ] `xp set 1700`, buy something with U, have a young (Phase 10 part 6), then `kill`: you live on as the young with a quarter of the XP (`xp` says 425) and no upgrades: spend the points again.
- [ ] With a friend (`--host` / `--connect`): the client's XP bar moves, a level line appears, and U buys on the client (health bar grows).

## Phase 11 play-test checklist, part 3 (owner): the upgrade screen

`tools/run.sh -- --start=adult`, console `xp set 1700` (level 10, 9 points). Screenshots: `out/upgrade_screen_{level1,open,spent}.png` (`tools/screenshot.sh upgrade_screen`).

- [ ] **U** opens the panel in the middle; the mouse is free, the game runs on; U or Esc closes it and the mouse is caught again.
- [ ] Each row: name, description, rank pips, cost, "now → next" (e.g. "Health 110 → 120"); Buy works and the pips, points and numbers change at once.
- [ ] With no points every Buy is greyed (hover: why). Readable? Too big or small on your screen?
- [ ] Reaching a level says "press U to spend it".

## Phase 11 play-test checklist, part 2 (owner): upgrades

`tools/run.sh -- --start=adult`, then in the console: `xp set 1700` (level 10, 9 points), `upgrade` (list), `upgrade <id>` to buy a rank (or use the screen, part 3), `upgrade reset` to take them all back, `dragon` to see the numbers.

- [ ] `upgrade tough_hide`: the health bar's maximum grows 10 % a rank and the bar keeps its share.
- [ ] `upgrade strong_claws` a few times, then bite a deer or `npc earth adult 4.5`: animals die in fewer bites.
- [ ] `upgrade digger` to rank 5: digging feels faster? (+15 % a rank.)
- [ ] `upgrade inner_fire`: the breath burns harder. `upgrade lean_body`: food and water last longer.
- [ ] `upgrade endurance`: longer flights before you run out of stamina.
- [ ] Buying without points, or past rank 5, says why. Quit and load: the ranks are kept. A new egg (`egg`) has none.
- [ ] Are the per-rank amounts worth a point each? Any upgrade you'd never buy?

## Phase 11 play-test checklist, part 1 (owner): experience

`tools/run.sh -- --start=adult` (or a new game from the egg to see day XP from the start). Console: `xp`, `xp add <n>`, `xp set <n>`, `setting xp_gain <ratio>`.

- [ ] A thin green bar with "Level 1" sits under the vitals bars (none while an egg).
- [ ] Eating fills it a little (0.25 XP per food point); a kill gives a step (a deer 40 XP, a rabbit about 1; 20 before task 4's tuning); `xp` shows the numbers.
- [ ] Each new in-game day of age gives 20 XP (a day is 20 real minutes; the time menu's x8 speeds it up).
- [ ] Reaching a level shows "Level n! You have 1 new upgrade point." at the top left (nothing to spend it on until task 2).
- [ ] Does the pace feel right: about level 5 when grown up (day 9)? Too fast or slow?
- [ ] Quit and load: the level is kept. Die with no young: back to level 1. Live on as your young: a quarter of the XP is kept.

## Phase 10 play-test checklist, part 7 (owner): pairs of players and a family

Two games on one machine: `tools/run.sh -- --host --start=adult --dragon=fire` and `tools/run.sh -- --connect=127.0.0.1 --start=adult --dragon=fire` (give each a name with `--name=…` if they would share one). The console works on the host only: `nest spot`, `nest build`, `nest pair <player>`, `nest leave`, `young …`, `bloodline`, `kill`, `teleport`/`tp` to bring the two together. Single player: `tools/run_scenario.sh family`.

- [ ] Host builds a nest; the client walks within 10 m of the host near it. Host displays (R): the client's HUD says "Host displays to you. Display back (R) to pair with it." The client displays within 8 s: both are told "You and … are a pair! The nest is yours together." The tap report at the nest says "You share it with …" for each.
- [ ] Either of you holds the nest key at the nest to lay; the egg stays warm while either of you is within 4 m, and goes cold when both are away. You cannot hurt each other (even with PvP on), nor the eggs.
- [ ] When an egg hatches both are told; the hatchling eats what either of you brings (fire: lizard meat). A juvenile follows whichever of you is nearer.
- [ ] One of you dies with a young one in the nest: it lives on as the oldest ("… still keeps the nest: it must feed you."). The other must feed it.
- [ ] One of you dies with no young: "Your nest stays with …"; the nest is the other's alone.
- [ ] Single player, with a mate: live on as your hatchling (`kill`), then `grow adult`: "You are grown: your parent leaves the nest. It is yours now; court a mate of your own." Is that the right end for the mate?
- [ ] Balance (`tools/test.sh -gselect=test_family_balance.gd` prints the table): an egg left alone in a full fire nest keeps warm about 75 real seconds, in a poor one 25; a parent warms it to full in about 12 real seconds. A hatchling wants about 2 pieces of meat a game day (20 real minutes), a juvenile 3. Raising a hatchling until it leaves takes about 100 real minutes. Do these feel right?
- [ ] The whole phase: build a valid nest, court, raise a hatchling, die and continue as it.

## Phase 10 play-test checklist, part 6 (owner): bloodline

Run `tools/run.sh -- --start=adult --dragon=fire` (with a save, to try quitting while dead). Console: `nest spot`, `nest build`, `nest give …`, `wild fire`, `court accept`, `mate settle`, `young lay`, `young age <days> [id]`, `bloodline` (your generation and who you would live on as), `kill`. Scenario: `tools/run_scenario.sh bloodline`.

- [ ] With a hatchling (or an egg) in your nest, `kill` (or die any way): after the countdown you are the oldest of them, where it was, with its age, health and hunger. The HUD: "You live on as your young hatchling: generation 2." and "Your mate still guards the nest and feeds you." The hatchling you were is gone; the other eggs and young stay.
- [ ] As a young one in your nest: the mate brings food for you too, and sits on the eggs (you do not warm them); the species' mother does not come. Juvenile brothers and sisters do not follow you.
- [ ] Die with no young: "You left no young. You start again as …", "Your line ended after N generations.", "Your nest is given up." The nest is gone and the mate with it.
- [ ] Die, quit before the countdown ends, load again: you start as your young (or, with none, as a new life and without the nest), and `bloodline` shows the generation kept across the reload.
- [ ] Does living on feel right? Should the line end some other way (e.g. keep the nest for a new egg)?

## Phase 10 play-test checklist, part 5 (owner): eggs and young

Run `tools/run.sh -- --start=adult --dragon=fire` (with a save, to try reloading; also `ice`, `earth`, `water`). Console: `nest spot`, `nest build`, `nest give …`, `wild fire`, `court accept`, `mate settle`, then `young` (your eggs and young), `young age <days>` (0.1 hatches, 2 a juvenile, 5 grown), `young hungry`, `young cold`, `young lay`, `mate fetch`. Pictures: `tools/screenshot.sh brood` → `out/brood_eggs.png`, `out/brood_hatchling.png`.

- [ ] Without a mate, holding N at your nest says you need one. With a mate, holding N in the nest lays an egg ("You lay an egg (1 of 2 in this clutch)") and costs a quarter of your food; a second egg the same day; a third is refused ("Your next clutch is due on day …"). Tapping N at the nest lists the eggs.
- [ ] Your claws, teeth and breath do not hurt your eggs; a fire breath on a fire egg warms it.
- [ ] Walk away from the nest: the mate goes and stands on the eggs. Send it for food (`mate fetch`) and stay away: after a while "Your egg is getting cold!", and later "Your egg went cold and died." (an ice egg keeps about three times as long as a fire egg). Come back in time and it warms again.
- [ ] An egg hatches about two minutes after it was laid ("An egg hatched!…"). The hatchling stays in the nest, wanders a little, and when hungry eats the meat your mate brings; it leaves other food alone. Kill its prey (lizard for fire) and drop it in the nest: it eats that too. Unfed for long it starves.
- [ ] As a juvenile (`young age 2`) it follows you about within 60 m, flying when you fly, and goes home when you leave it behind.
- [ ] Quit and load again: the eggs and young are back with their age. Fly over 900 m away and back: they are there again (nothing happened to them meanwhile).
- [ ] While the nest holds eggs or young, building a nest elsewhere is refused.
- [ ] Grown (`young age 5`) it leaves: "Your young fire dragon is grown and leaves the nest (1 raised)", and flies off. The nest report counts it.

## Phase 10 play-test checklist, part 4 (owner): the mate

Run `tools/run.sh -- --start=adult --dragon=fire` (with a save, to try reloading; also `earth`, `water`, `ice`). Console: `nest spot`, `nest build`, `nest give …`, `wild fire`, `court accept`, `mate` (what your mate is doing), `mate settle` (the follower settles now), `mate fetch` (it fetches food now), `npc earth` (a still stranger). Picture: `tools/screenshot.sh mate` → `out/mate_guard.png`.

- [ ] Win a wild dragon (task 3), fly home: when it comes within 20 m of your nest it settles: "Your mate settles at your nest and guards it." It walks to a spot beside the nest and stands guard, looking about. The nest report (tap N at the nest) ends with "Your mate guards it."
- [ ] It drives off animals near the nest and fights any other dragon that comes within 25 m (also a friend's), and one that strikes it. It never minds you, and your claws and teeth do nothing to it.
- [ ] `mate fetch`: it flies out of sight and comes back with food, which it lays in the nest. (It feeds young from task 5 on; until then it only fetches when asked.)
- [ ] Wild dragons of your species take no notice of your displays: "You have a mate already."
- [ ] Quit and load again: the mate is back at the nest with the health it had. Fly over 900 m away and back: it is there again.
- [ ] Build a new nest: the mate goes to it.
- [ ] Let it be killed (`wild fierce`, a wild dragon near the nest, or strike it as another player): "Your mate was killed. You may court again." A display now courts again.

## Phase 10 play-test checklist, part 3 (owner): courting a wild dragon

Run `tools/run.sh -- --nosave --start=adult --dragon=fire` (also `earth`, `water`, `ice`). New key: **R** (display). Console: `wild fire` (a wild fire adult with its lair where you stand; step 30 m away), `wild go` (to the nearest real lair), `court` (how the wild dragons of your species near you take you), `court display`, `court interest 0.9`, `court accept`, `nest spot`, `nest build`, `nest give …`. Pictures: `tools/screenshot.sh courtship_wild` → `out/courtship_wild_display.png`, `_follow.png`.

- [ ] Press R on the ground: your dragon rears up, spreads its wings high and calls (jaw open) for 1.6 s, standing still; it costs 12 stamina. Does it read as a display? Too long, too short?
- [ ] A wild adult of your species warns you (faces you, snaps). Press R before it attacks: it stops snapping and watches you from 15 m, and answers each display with its own. The HUD: "It watches you display: interest 8 %."
- [ ] Without a nest: "It will go no further: you have no nest." at 50 %.
- [ ] Build a nest, fill it (`nest give dry_grass 9`, `nest give horn 2`, `nest give stick 2` for fire), come back: it watches you at once (no new warning) and your displays count more. About 9 displays with a full nest; with a bare nest you need gifts too. Too many, too few?
- [ ] Gifts: drop (let go of Mouth 1) within 5 m in front of its mouth: a horn of another species is worth most, its favourite food (fire: lizard meat) next, a claw, a scale; its own kind's parts half; a stick or grass nothing ("takes no notice"). Is "in front of its mouth" easy to hit?
- [ ] At 100 %: "The wild fire dragon accepts you! It follows you home." It keeps 7 m behind you, flying when you fly. It does nothing at the nest yet (task 4).
- [ ] Strike it while it watches you: all interest is gone and it fights you.
- [ ] Walk off: after 10 s it goes home; the interest falls slowly (5 % an in-game hour).
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two --start=adult`): the client's display is seen on the host and courts a wild dragon there.

## Phase 10 play-test checklist, part 2 (owner): nest materials

Run `tools/run.sh -- --nosave --start=adult --dragon=fire` (also `earth`, `water`, `ice`), `nest spot`, hold N to build. Console: `nest status` (what your nest holds and wants), `nest give <material> [n]`, `thing dry_grass` / `thing stick` (one at your mouth), `part horn` (a horn). Pictures: `tools/screenshot.sh nest_materials` → `out/nest_materials_bare.png`, `_full.png`.

- [ ] Tap N at your nest: "Your nest: place …, comfort 0 %, quality 50 %" and a line per material ("Dry grass 0 / 6"). Readable? Is half the worth for a bare nest right?
- [ ] Strike a dry bush (desert), a bush or reeds with the claw (right mouse): a bundle of dry grass falls in front of you. A dead tree gives sticks (4), other trees one. Is the claw the right way to gather? Can you see which plants give something?
- [ ] Bite to carry it home, let go inside the ring: "The nest takes the dry grass: comfort …", the bundle is gone and lies in the bed. Outside the ring (3.6 m from the middle) it stays on the ground.
- [ ] A part your nest does not want (a scale in a fire nest): "This nest wants no more scale." and it stays.
- [ ] The wishes: fire dry grass 6, horn 2, stick 2; water dry grass 8, scale 2, stick 2; ice stick 4, scale 4; earth dry grass 6, stick 4, claw 2. Too much carrying, too little? Horns need a dead dragon (`wild` or `dragoncorpse`).
- [ ] With everything (`nest give dry_grass 9`, …): the bed is heaped, sticks lie on the ring, horns stand round it, claws lie on it, scales in the bed. Does it look furnished? (Comfort does nothing yet; courtship and eggs use it from task 3.)
- [ ] Quit and start again without `--nosave`: the nest keeps its materials; loose sticks and grass lie where they were.
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the client knocks grass off a bush, carries it to its nest and both see the nest take it.

## Time menu play-test checklist (owner request, between Phase 10 tasks 1 and 2)

Run `tools/run.sh` (or `-- --save=playtest-2026-11-14`). Top right: the day and hour, and five buttons: play, pause, x2, x4, x8 (the current one is orange). Keys: P pauses / plays again, `]` faster, `[` slower. Press Esc first to free the mouse for clicking. Console: `speed`, `speed 4`, `speed pause`. Pictures: `tools/screenshot.sh time_menu` → `out/time_menu_menu.png`, `_paused.png`.

- [ ] x8: the sun moves, the egg's "Hatching in" counts down 8 times as fast, the mother brings food more often. Your food and water drain at the normal rate (only in-game time is sped up, not movement or vitals). Is that what you wanted, or should hunger speed up too?
- [ ] Pause: everything stops (the dragon, animals, the clock) and the mouse is free; play or P goes on.
- [ ] Host or join a game: only the clock shows, no buttons.

Also fixed: "ObjectDB instances were leaked at exit" on quitting. Every mother and wild dragon stayed in memory (also when removed during play) because its NPC's `on_death` callback held it; it is now bound to a key. The warning should no longer appear when you quit.

## Phase 10 play-test checklist, part 1 (owner): building a nest

Run `tools/run.sh -- --nosave --start=adult --dragon=earth` (also `fire`, `water`, `ice`). New key: **N**. Tap it: the top left of the screen shows what the spot you stand on is like as a nesting place for your species (8 s). Hold it 1.5 s: you build a nest there if the spot is good enough (50 %). Console: `nest check` (the same report, with the measured numbers; `nest check water` for another species), `nest spot` (moves you to the nearest place that suits your species; for earth and ice it digs a hollow for you), `nest spot 100` (one at least 100 m away), `nest build`, `nest list`, `nest remove`. Pictures: `tools/screenshot.sh nest_build` → `out/nest_build_report.png`, `_built.png`.

- [ ] Earth, on open forest or plains ground, tap N: "Shelter: too open", "Depth: not deep enough", "Not good enough". Is the report readable and in a good place on the screen? Do you understand what to do?
- [ ] Dig yourself a home (hold E, look down): an earth dragon needs to be 3 m down and 60 % enclosed (a pit about 7 m wide and 6 m or more deep, or a tunnel with a chamber). Tap N as you go: the percentages rise. Is it too much digging, too little? (`nest spot` shows a hollow that is good enough: 9 m deep.)
- [ ] Hold N in the hollow: "You built a nest here", and the nest (the same ring of sticks and stones as your species' nest) lies on the floor. Is 1.5 s of holding right? Should building take time, or cost something?
- [ ] Build a second nest elsewhere: the first disappears ("Your old nest is given up"). One nest a player: right?
- [ ] The other species (`--dragon=fire`: hot open land in the desert or volcanic land; `water`: within 30 m of water on the coast or in a swamp, not underground; `ice`: in the snow, 45 % enclosed, e.g. a cleft, a cave mouth or a dug hollow). `nest spot` takes you to one. Are the four different enough? Is any too easy (fire and water need no digging) or too hard?
- [ ] As a juvenile (`grow juvenile`): "Too young to build a nest". Within 25 m of your species' nest or another player's nest: "Too close".
- [ ] Quit and start again without `--nosave` (a throw-away save: `-- --save=nesttest --start=adult --dragon=earth`): the nest is still there.
- [ ] The nest does nothing yet (you still start again as an egg in the species' nest when you die). Materials, a mate, eggs and living on as your offspring come in the next tasks.
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the client taps and holds N the same way; each sees the other's nest.
- [ ] An older problem fixed on the way: dig a hole, fly about 350 m away and come back. Before, you could be stuck unable to move beside your hole; now you should never be. If you ever stand frozen after flying back to a dug place, tell me.

## Phase 9 play-test checklist, part 7 (owner): chased and fighting

The phase's play-test: **get chased as a juvenile; win a fight as an adult.** Console: `wild earth` makes a wild adult whose lair is where you stand (`wild fire adolescent` for another species and age); `wild` shows what each does; `npc` shows health. Pictures: `tools/screenshot.sh chased` → `out/chased_chase_earth.png`, `_chase_fire.png`; `tools/screenshot.sh fight` → `out/fight_fight.png`, `_won.png`.

- [ ] Chased: `tools/run.sh -- --nosave --start=juvenile`, type `wild fire`, walk or fly 100 m off and come back into its sight (120 m). It attacks at once. Fly away and keep flying (flap up, glide, flap again; your stamina lasts 10 s of flapping): it follows a little slower than you glide and gives up 576 m from its lair, about 40 s. Is that a chase? Too easy, too long?
- [ ] Land, turn back or fly at a hillside while chased: it catches you and you die in a few seconds. Fair?
- [ ] On the ground within 30 m of a wild earth adult a juvenile dies of the first rock (45 damage, your health is 45). In the air it does not spit rocks at you. Is the rock too much against the small?
- [ ] Fight: `tools/run.sh -- --nosave --start=adult`, `wild ice adolescent`, walk 25 m off. It warns you (it no longer flees from an adult). Attack it: it fights back with claw, teeth and frost; four hits kill it and cost you about a quarter of your health. Is that a fight or a slaughter?
- [ ] `wild fire` (an equal): strike first and keep striking (left and right mouse in turn): you win in about 4 s with half your health; it flees at 30 % health and usually dies of your last hits. Stand still instead: its strikes come 1.2 s apart and kill you in about 5 s, sooner with its fire. Can you win without knowing the numbers? Should an equal be this beatable?
- [ ] `wild earth` (130 health, 7 hits): it flees after 5 and flies off; you cannot follow fast enough on foot. Chase it by air: can you finish it? Should you be able to?
- [ ] Eat from the body (hold F) and take a horn (left mouse at its head).
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the client is warned, attacked and hurt by the wild dragon like the host; both can fight it together (not tested: it minds one of you at a time).

## Phase 9 play-test checklist, part 6 (owner): dragon parts

Run `tools/run.sh -- --nosave --start=adult`. Console: `dragoncorpse earth` puts a dead earth dragon in front of you (`dragoncorpse ice 0.5` a small one); `parts` shows what the nearest body still holds, what you carry and how many you tore off; `part horn` (or `claw`, `scale`, then a species and a size) puts a loose part at your mouth. Pictures: `tools/screenshot.sh dragon_parts` → `out/dragon_parts_whole.png`, `_horn.png`, `_stripped.png`, `_closeup.png` (a whole and a stripped body from above), `_loose.png` (scale, claw, horn on the ground).

- [ ] Stand at the dead dragon's head and bite (hold left mouse): a horn comes off into your mouth and the body has one horn less. Let go: it lies on the ground. Is one bite per part too easy? Should tearing take time or stamina?
- [ ] At the feet you get claws (four), at the middle of the body scales (six, each leaves a dark red patch on the flank). Can you tell where to stand for which part? When a kind is gone you get the next nearest.
- [ ] A dropped part beside the body is picked up by the next bite, before anything else is torn off: to take a second part you must step away from the first (2.5 m) or carry it off. Annoying?
- [ ] The parts are life-size (a horn about half a metre) and have no name on screen. Can you find a dropped one in grass? Do they need a glint, a label or a place on the HUD?
- [ ] Carry a part while flying: it weighs nothing to speak of (6, 2 and 1 kg). Right?
- [ ] Hold F at a loose part: nothing is eaten. Parts never rot; a body rots after 15 minutes and takes the parts still on it with it, and so does a body eaten up. Should horns be left behind when the body goes?
- [ ] Every dragon now has a claw on each foot. Do they look right on the living ones (walking, in flight)?
- [ ] Kill a wild dragon (`wild earth`, `creative on`) and strip it. `dragoncorpse ice 0.5`: a small body gives small, lighter parts; stripped, it can be carried off whole.
- [ ] Quit and start again without `--nosave`: the body has the parts it had, loose parts lie where they lay.
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the other player sees the horn in your mouth, the part you drop, and the body without it; both can strip the same body.

## Phase 9 play-test checklist, part 5 (owner): dangers at the nest

Run `tools/run.sh -- --nosave` (you are an egg in your nest; your mother flies in within 20 s). Console: `mother off` sends her away (`mother on` brings one back), `spawn wolf 1 15` puts a wolf 15 m in front of you, `npc ice juvenile 20` a still dragon of another species 20 m in front of you (`npc ice adult 30`, `npc clear`), `mother` shows what she does (fights, bites, the dragon she is at), `timescale 30` hatches the egg in 4 s. Pictures: `tools/screenshot.sh nest_danger` → `out/nest_danger_broken.png`, `_fight.png`.

- [ ] `mother off`, then `spawn wolf 1 15`: the wolf runs up and bites the egg; four bites (under 5 s) kill it. The egg is gone, pieces of shell lie in the nest (90 s), "You died", and 5 s later you are a new egg beside them. Do the pieces read as a broken egg? Is dying as an egg, with nothing you can do, acceptable (it only happens without a mother)?
- [ ] `spawn deer 2 10` as an egg: the deer are not afraid of you.
- [ ] `mother on`, wait until she stands at the nest, `spawn wolf 1 20`: she runs at it and it flees or is clawed; the egg lives. Does the nest feel guarded? With several wolves (`spawn wolf 3 20`)?
- [ ] `npc ice juvenile 20`: she goes for it at once and kills it in a few seconds (claw, bite, her breath or rocks). `npc ice adult 30`: the same against an adult, no warning. Right that she never warns? Is 40 m round the nest the right range?
- [ ] `npc ice adult 60`: she leaves it alone (beyond 40 m).
- [ ] Hatch (`timescale 30`, then `timescale 1`) and walk about: she never turns on you. A strange dragon standing near you is still attacked; her claw and breath do not hurt you.
- [ ] Two windows with different species (`tools/run.sh -- --host --nosave` and `-- --connect=127.0.0.1 --name=Two --dragon=ice`; grow the visitor with `timescale 120` on the host until it flies): the visitor that comes within 40 m of the host's nest is attacked by the host's mother, and she follows it to 80 m; a visitor that strikes her from further off is chased as long as it keeps hurting her. She fights to the death (hers leaves the nest orphaned for a day). Too fierce for friends who play different species together?
- [ ] As a juvenile at your nest, with a wild adult about (`wild earth` 100 m from the nest): it leaves you and your mother alone. `grow adult` at the nest: now it warns and attacks you there (the nest shelters only the young).

## Phase 9 play-test checklist, part 4 (owner): aggression by size

Run `tools/run.sh -- --nosave --start=adult`. Console: `wild earth` makes a wild adult whose lair is where you stand (walk 30 m off first, or it starts on top of you); `wild fire juvenile`, `wild ice adolescent` for other species and ages; `grow juvenile` makes you small; `npc fire juvenile 40` puts a still dragon 40 m in front of you for it to attack; `wild` shows what each does (warnings, attacks, flights, whom it minds); `wild calm` makes them all take no notice of dragons, `wild fierce` ends that; `creative on` keeps you alive. Pictures: `tools/screenshot.sh wild_aggression` → `out/wild_aggression_warning.png`, `_attack.png`, `_fleeing.png`.

- [ ] As an adult, come within ~120 m of a wild adult inside its territory: it walks or flies up to 15 m from you, faces you and snaps its jaws. Can you tell it is a warning? (No sound or HUD sign yet.) Leave its territory (384 m from the lair) or get out of its sight: it goes home.
- [ ] Stay 10 s: it attacks: runs in, claw and bite in turn (1.2 s apart since task 7), fire, frost or water breath in reach, an earth dragon spits rocks from up to 30 m (2.5 s apart, 45 each). Too deadly, too tame? Can you win as an adult (`npc` and `wild` show its health)?
- [ ] Hit it first: it attacks at once, no warning. At 30 % health it flees (flies to the far side of its territory); after ~10 s unhurt it heals slowly.
- [ ] `grow juvenile`, then go near a wild adult: it attacks at once. Fly away: can you get away? It gives up 576 m from its lair, or when you are 200 m ahead of it.
- [ ] As an adult, go near a wild juvenile (`wild ice juvenile`): it flees from you, and comes back when you are gone (since task 7 an adolescent stands up to you instead: it warns, then attacks). Chase it: is it catchable? Should it be?
- [ ] `npc fire juvenile 40` near a wild adult: the wild one kills it. Two wild dragons (`wild earth`, walk 60 m, `wild fire adolescent`): the smaller flees or they fight.
- [ ] At your own species' nest (within 60 m) wild dragons leave you alone unless you struck them; since task 5 only while you are young (egg, hatchling, juvenile).
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the client sees the warning, the attack, the wild dragon's breath or rocks, and is hurt by them.

## Phase 9 play-test checklist, part 3 (owner): hunting, eating, drinking

Run `tools/run.sh -- --nosave --start=adult`. Console: `wild earth` makes a wild dragon whose lair is where you stand (or `wild go` to the nearest real one); `spawn deer 2 60` puts deer 60 m in front of you; `wild hungry` makes every wild dragon hungry now, `wild thirsty` thirsty; `wild` shows hunger, thirst, hunts, kills, meals, drinks and how far its water is; `corpse deer` and `dragoncorpse fire` put bodies down. They still take no notice of you (aggression is next). Pictures: `tools/screenshot.sh wild_hunt` → `out/wild_hunt_eating.png`, `_drinking.png`.

- [ ] `spawn deer 2 60`, then `wild hungry`: it takes off or runs at a deer, lands near it, runs it down and claws it (about 15 to 25 s for a deer), then lowers its head and eats the body (~2.5 s for a whole deer), then goes home. Does the hunt look like a hunt? Is eating too quick to see?
- [ ] It often strikes while still landing (a swoop). Good, or does it look wrong without a swoop animation?
- [ ] `corpse deer` near a hungry one: it walks over and eats it. It also eats your kills if you leave them in its territory, and dead dragons (its fill: about a fifth of an adult's body). Wanted?
- [ ] `wild thirsty`: it flies to the nearest water (within 600 m of its lair), stands in the shallows, drinks for ~3 s and flies home. Too short a drink to notice?
- [ ] Left alone it eats about once and drinks about twice an in-game day (hungry 18 hours after a full meal, thirsty every 12). With no animals in its territory it just stays hungry (it never starves). Too little hunting to ever see, too much?
- [ ] Stand in front of it while it claws a deer: its strike hurts you too (the same rule as your own claw). Acceptable?
- [ ] The mother still drives a wolf off the nest (`spawn wolf 1 15` as an egg or hatchling): she now strikes with the same claw rule and cannot hurt her own young.
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the client sees the hunt, the head go down, the body shrink.

## Phase 9 play-test checklist, part 2 (owner): wild dragons

Run `tools/run.sh -- --nosave --start=adult`. Wild dragons now live in every normal game (not only with the console). Console: `wild` lists the ones near you and says where the nearest territory is; `wild go` puts you 30 m from the nearest lair; `wild patrol` sends every wild dragon on its round now; `wild earth juvenile` makes one whose lair is where you stand; `wild off` / `on`. They take no notice of you yet and do not fight back (hunting is next, aggression after). Pictures: `tools/screenshot.sh wild_dragon` → `out/wild_dragon_resting.png`, `_patrol.png`.

- [ ] `wild go`: a dragon stands at its lair and looks about. The lair itself is not marked by anything. Does a resting dragon need more to do (lie down, sleep at night)?
- [ ] `wild patrol`: it takes off, flies a circle 200 m out and 40 m up (about 2 minutes), comes back and lands. Does the flight look acceptable from the ground and from the air beside it?
- [ ] Left alone it flies a round after every 4 to 8 in-game hours of rest (3 to 7 minutes), about three a day. Too often, too seldom?
- [ ] Fly across the land from the start (seed 1: the nearest is a fire adolescent 680 m away, lair at x -401, z 550): about one territory per 2.5 km², 2 in 5 cells of 768 m. Too many dragons, too few? Half are adults, a third adolescents, a quarter juveniles.
- [ ] They appear standing at the lair when you are within 600 m and vanish when you are 900 m away. Do you see them pop in?
- [ ] Species by biome: fire in desert and volcanic land, water on coasts and in swamps, ice in snow, earth in forest and plains. No lair within 300 m of a nest.
- [ ] Kill one (it does not fight back): its body stays, and no dragon lives there for two in-game days (40 minutes). Right?
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): the client sees the same wild dragons rest and fly.

## Phase 9 play-test checklist, part 1 (owner): dragons hurt dragons

Run `tools/run.sh -- --nosave --start=adult`. Console: `npc earth` puts a still earth dragon 12 m in front of you (`npc ice juvenile`, `npc fire hatchling 6` for other species, ages and distances); `npc` lists them with their health; `npc clear` removes them. They do not fight back yet (wild dragons come next). Pictures: `tools/screenshot.sh dragon_combat` → `out/dragon_combat_still.png`, `_burning.png`, `_body.png`.

- [ ] Walk up to the still dragon and bite (left mouse) and claw (right mouse): `npc` shows its health go down (bite 25, claw 18 for a fire adult). Is it easy enough to be in reach? You can stand inside it (dragons do not collide).
- [ ] An adult takes about 6 hits (130 health for earth, 100 fire and water, 110 ice); a juvenile about 3; a hatchling one or two. Too quick, too slow?
- [ ] Breath and rocks hurt it (Q): fire sets it burning, frost slows it, the water jet shoves it along the ground. It shows no sign of being hit or burning (no flash, no tint, no health bar): how much does that matter for now?
- [ ] Kill it: it is replaced at once by its body (a dead dragon you can eat). Acceptable without a death animation?
- [ ] Left alone for 10 s it heals slowly.
- [ ] Two windows (`-- --host --start=adult` and `-- --connect=127.0.0.1 --name=Two`): bite and claw the other player; it loses health. `setting pvp 0` on the host: nothing you do hurts, burns, slows or pushes the other player; `setting pvp 0.5` halves it. Should PvP be on or off by default?
- [ ] The mother can be killed, but not by players of her own species. Two windows: the host starts as an egg (`tools/run.sh -- --host --nosave`), a visitor of another species joins (`-- --connect=127.0.0.1 --name=Two --dragon=ice`; it is an egg in its own nest and cannot be made an adult from the host's console yet, so wait until it can fly, or use `timescale 120` on the host) and kills the host's mother: her body stays and no mother comes for one in-game day (`mother` says so, `mother on` brings one). Too harsh?

## Phase 8 play-test checklist, part 5 (owner): a whole young life

Run `tools/run.sh -- --nosave`. You are an egg in your nest; your mother flies in. Play it through without `grow`: `timescale 20` makes the egg hatch in 6 s and a day pass in a minute (hunger and thirst stay at normal speed, so growing is the only thing that speeds up); `timescale 1` to play at the real pace. `age` shows when you grow next, `mother` what she is doing. Pictures: `tools/screenshot.sh life` → `out/life_hatchling_fed.png`, `out/life_juvenile.png`.

- [ ] The play-test of the phase: egg → hatch → eat what your mother brings → walk to the water and drink → juvenile (day 2; at `timescale 20` about 2 minutes after hatching) → first flight. Does it hang together? Anything confusing without the console?
- [ ] Eating your mother's meat as a hatchling now takes under 3 s (it was 8 s). Right?
- [ ] At normal speed (`timescale 1`) a hatchling's food bar lasts 20 minutes and its water 13 minutes standing still; one meal from the mother fills two thirds of an empty food bar and she always has the next one there within ~3 minutes of you eating. So food is easy while you stay near the nest and water is your own job. Too easy? Should the mother bring less, or less often?
- [ ] Times at normal speed: egg 2 min, hatchling (cannot fly) 38 min, juvenile 60 min, adolescent 80 min, adult after 3 hours. Is 38 minutes on foot too long? Would you rather play young stages at a faster growth speed by default (`setting growth_speed 2`)?
- [ ] A juvenile's meal takes ~10 s while its ability bar has room (its own species' meat refills the bar) and ~3 s when the bar is full. OK?
- [ ] Two windows (`-- --host` and `-- --connect=127.0.0.1 --name=Two`): both start as eggs in one nest with one mother. Type `grow adult` on the host and watch the other window's egg from outside: it hatches, the mother feeds it, it grows (use `timescale 20` on the host). Does the mother look right on the client's screen too?

## Phase 8 play-test checklist, part 4 (owner): the mother

Run `tools/run.sh -- --nosave` (you start as an egg in the nest). Your mother flies in within 20 s and stands beside the nest. `timescale 30` hatches the egg in 4 s (then `timescale 1`). Console: `mother` (what she is doing, when the next trip is), `mother feed` (fetch food now), `mother off` / `on`, `spawn wolf 1 15` (a wolf 15 m in front of you), `grow adolescent` (she leaves), `egg` (she comes back). Pictures: `tools/screenshot.sh mother` → `out/mother_guard.png`, `_food.png`, `_wolf.png`.

- [ ] She flies in, lands and stands at the edge of the nest, looking about. Does the flying and landing look acceptable (she is moved by simple rules, not by the player's flight model)?
- [ ] When you hatch she flies off (250 m, out of sight for ~8 s) and comes back with meat in her mouth, about 45 s in all, then lowers her head and lays it in the nest. Walk to it and hold F. Is leaving right at the hatch good, or should she arrive with food?
- [ ] After that she fetches food every 3 in-game hours (2.5 minutes), but not while the last meat still lies there. Enough? The meat (half a portion for a hatchling) rots after half a day.
- [ ] A wolf or deer that comes within 25 m of the nest is run at and clawed. Does the nest feel safe? Is 25 m right?
- [ ] She cannot be hurt and takes no notice of other players. Acceptable until Phase 9?
- [ ] When you become an adolescent (day 5) she flies away for good. Too early, too late? (A juvenile, day 2–5, can fly and is still fed.)
- [ ] Two windows of the same species: one mother for both; another species' player has its own mother at its own nest. The client sees her fly, land, carry food and claw.

## Phase 8 play-test checklist, part 3 (owner): a new game

Run `tools/run.sh -- --nosave` (a new player; your `seed1` save keeps its adult, a new name also starts fresh: `-- --name=Egg`). You start as an egg in your species' nest. `timescale 30` hatches it in 4 s. Console: `nest` (where your nest is), `nest ice go` (fly to another species' nest), `kill`. `-- --start=adult` starts as before (adult at the spawn point); `--start=hatchling` starts in the nest already hatched. Pictures: `tools/screenshot.sh new_game` → `out/new_game_nest_egg.png`, `_nest_hatchling.png`, `_nest_new_egg.png`.

- [ ] The nest: a straw bed in a ring of sticks and stones, about 7 m across. Does it look like a nest? Easy to find again?
- [ ] Where the nests are (seed 1: fire in the desert ~340 m from the start, water on the coast, ice in the snow ~1.2 km out, earth next to the spawn): good places? Is water close enough for a hatchling (it walks ~40 m to the sea from the fire nest)?
- [ ] Die as a hatchling or older (`kill`): your body stays where you died and after 5 s you are a new egg in the nest. Right, or too harsh before Phase 10's offspring?
- [ ] Two windows of the same species (`-- --host` and `-- --connect=127.0.0.1 --name=Two`): two eggs side by side in one nest. Another species' player starts in its own nest.
- [ ] Is starting as an egg every time a good default for play-testing, or should `--start=adult` be the default until the mother exists (task 4)?

## Phase 8 play-test checklist, part 2 (owner): the egg

Run `tools/run.sh`. You still start as an adult; type `egg` in the console to become a fresh egg where you stand. `timescale 30` hatches it in 4 s. Pictures: `tools/screenshot.sh egg` → `out/egg_egg.png`, `egg_egg_rocking.png`, `egg_hatched.png`.

- [ ] The egg: speckled, in your species' colours (also `-- --dragon=water`, `ice`, `earth`), about 1.3 m tall. Does it look like a dragon egg? Is the camera right for it?
- [ ] W A S D (and Space, C) only rock the egg; nothing else works (eat, bite, claw, dig, Q). Is rocking enough to do for 2 minutes, or is 2 minutes too long?
- [ ] The HUD shows "Hatching in m:ss" instead of the bars. Readable?
- [ ] It hatches into a hatchling on the spot; the two shell halves lie there for 90 s. Good enough?
- [ ] Two windows: the other player sees your egg, sees it rock, and sees it hatch (shells too). On the client, the countdown is right.

## Phase 8 play-test checklist, part 1 (owner): growing up

Run `tools/run.sh`. You still start as an adult. Console: `grow hatchling` (also `juvenile`, `adolescent`, `adult`, or a day number like `grow 1.9`), `age` shows age, stage and when it grows next; `timescale 30` makes a day pass in 40 s. Pictures: `tools/screenshot.sh growth` → `out/growth_*.png`.

- [ ] Hatchling (3 m long, big head): slow (about half speed), cannot fly (Space does nothing; off a cliff it glides down steeply), no ability (Q), weak bite and claw, small bars. Does it feel like a baby? Is the camera close enough?
- [ ] Juvenile (half size): flies, weaker ability, shorter breath reach. Adolescent (three quarters): nearly an adult.
- [ ] With `timescale 30`, `grow 1.95`: after a few seconds it becomes a juvenile (the model and bars change; each bar keeps its share).
- [ ] Days to grow up (adult on day 9 = 3 hours of play at normal speed): too slow, too fast?
- [ ] `kill` as a juvenile: the body left behind is half size. (Since task 3 you then start again as an egg in the nest.)
- [ ] Two windows: the other player sees you shrink and grow when you use `grow` on the host (only the host can).

## Phase 7 play-test checklist, part 5 (owner): dead dragons

Run `tools/run.sh` (fire; also `-- --dragon=water` etc.). Console: `dragoncorpse fire` (or `water`, `ice`, `earth`; `dragoncorpse fire 1 30` rots in 30 s) puts a dead dragon in front of you; `setvital energy 5` empties the bar; hold F to eat. `kill` (wait 5 s): your body stays where you died. Pictures: `tools/screenshot.sh ability_fire` (also `_water`, `_ice`, `_earth`) → `out/ability_*_dragon_corpse.png`.

- [ ] A dead dragon looks like that species lying on its side, a little darker. Good enough?
- [ ] Eating a dead dragon of your own species fills the bar fast (~25 a second; a whole one is 540, five bars); another species' body gives food only. Too strong?
- [ ] It is 360 food (9 portions), cannot be carried (900 kg), rots in 15 minutes. Fire cooks it, frost freezes it, wolves come to eat it.
- [ ] Die (`kill`) and come back: your old body lies where you died. Is leaving a body behind wanted (until Phase 8 makes death an egg)?
- [ ] Two windows: the client sees the dead dragon and sees it shrink as the host eats it.

## Phase 7 play-test checklist, part 4 (owner): recharging the bar

Run `tools/run.sh` (fire), `-- --dragon=water`, `ice`, `earth`. Console: `setvital energy 5` empties the bar, `food lizard_meat` (also `fish_meat`, `goat_meat`, `boar_meat`, `fire_pepper`, `reed_shoots`, `frost_berries`, `crystal`) puts a portion in front of you, hold F to eat. Pictures: `tools/screenshot.sh ability_fire` (also `_water`, `_ice`, `_earth`) → `out/ability_*_<plant>.png`.

- [ ] Fire: lizards (desert, volcanic) give ~30 each; fire pepper bushes (red, volcanic and desert) ~36 a bush. Water: fish ~30 each; reeds (swamp, coast) ~30. Ice: a goat (snow) ~45; frost berry bushes (pale blue, snow) ~36. Earth: a boar (swamp, forest) ~44; crystal outcrops (grey rock with green crystals, forest and plains) ~36. Enough? Too easy to find?
- [ ] Eating your own food while full of food and water still works (for the bar); other species' food gives food only. Crystal is eaten only by earth dragons.
- [ ] Energy-rich food takes longer to eat (25 energy a second) while the ability bar has room; with a full bar it is eaten as fast as plain meat (changed in Phase 8 task 5). OK?
- [ ] Do the new plants look like what they are? Are they too rare or too common?

## Phase 7 play-test checklist, part 3 (owner): what abilities do

Run `tools/run.sh` (fire), `-- --dragon=water`, `ice`, `earth`. Console: `spawn deer 3` puts animals in front of you, `corpse deer` a corpse, `ability` shows hits and counts, `creatures` shows burning/slowed animals, `setvital energy 100` refills. Pictures: `tools/screenshot.sh ability_fire` (also `ability_water`, `ability_ice`, `ability_earth`) → `out/ability_*.png`.

- [ ] Fire on a deer: it takes ~20/s, turns orange and keeps burning 4 s after (5/s), and runs from you. A rabbit burns to death and leaves a corpse. Too strong, too weak?
- [ ] Fire on a corpse: it turns dark (cooked) and gives half as much food again (only once).
- [ ] Fire on a berry bush: the berries are gone (the bush still shows them, a known issue); eating there gets nothing.
- [ ] Water jet on a deer: little damage (6/s), but it is shoved away along the jet. Water on a bush you ate bare: it is full again at once.
- [ ] Frost on a deer: 12/s, it turns pale blue and crawls at 30 % speed for 5 s. Frost on a corpse: pale blue, does not rot for 10 minutes.
- [ ] Earth: a rock on an animal hits for 45 (a deer twice); one landing next to an animal hurts it too (1.5 m); every rock on the ground knocks a small crater. Too many craters?
- [ ] Earth: hold E to dig, then also hold Q: bigger, faster bites (×1.6), the bar drains (~10 s from full), no rock is shot. Useful?
- [ ] Two windows: the other player's breath hurts you (fire burns, frost slows you, water shoves you); damage between players follows the `damage` setting. Is being slowed or pushed by another player annoying?

## Phase 7 play-test checklist, part 2 (owner): the ability key

Run `tools/run.sh` (fire), `-- --dragon=water`, `ice`, `earth`. Hold **Q**. The bar is the violet one, now labelled "Ability". The breath does nothing to animals or plants yet (next task); this is about feel and look. Console: `ability` (bar, seconds breathed, shots), `abilities` (all numbers), `setvital energy 100` to refill, `ability water_jet` to try another breath on the same dragon. Pictures: `tools/screenshot.sh ability` → `out/ability_*.png`.

- [ ] Fire: hold Q: orange puffs stream from the mouth where you look, jaw open. A full bar lasts about 8 s. Does it look like fire breath? Too big, too small, too sparse?
- [ ] Water jet (narrow, long, blue) and frost breath (wide, short, white): different enough?
- [ ] Hold Q until the bar is empty: the breath stops and does not restart until you let go and press again; with an empty bar a press only gives a small grey puff.
- [ ] The bar comes back by itself very slowly (0.2/s, ~8 min empty to full). Eating the right food will be the real refill (task 4). Is the slow trickle acceptable meanwhile?
- [ ] Earth: each press spits a rock (~15 from the bar, 0.8 s apart, six from full) on an arc toward where you look; dust where it lands. Aiming fine? Rock too big?
- [ ] Creative mode: abilities cost nothing.
- [ ] Two windows: the other player's breath and rocks are visible.

## Phase 7 play-test checklist, part 1 (owner)

Play each species: `tools/run.sh -- --dragon=water` (also `ice`, `earth`; `fire` is the default). Console `dragontypes` lists the numbers. Pictures without playing: `tools/screenshot.sh dragon_types` → `out/dragon_types_*.png`.

- [ ] Do the four look different enough (colours, horns, back ridge, tail end: fire spade, water fin, ice spikes, earth club; water has head fins, earth is bulky with short wings)?
- [ ] Water: swims much faster (7.5 / 11 m/s with Shift) and goes up and down fast; slower on land and in the air.
- [ ] Ice: glides further (sinks 1.7 m/s instead of 2.2), more stamina (120), hunger slower.
- [ ] Earth: slow in the air (sprint 20 m/s, climbs slower), strong bite and claw (a deer in two claws), carries more, digs much faster (3 bites a second, bigger).
- [ ] Are the differences too small, too big? Any species no fun?
- [ ] Ability key: `Q` was chosen for abilities because `F` is already eat. OK, or would you rather have another key?

## Phase 6 play-test checklist, second half (owner)

Run `tools/run.sh`. Console: **`** (backquote).

- [ ] Hunt, carry home, eat: kill a deer (bite and hold, or claw), keep holding Mouse 1 and fly it somewhere, release, hold F. The corpse shrinks while you eat and goes when eaten up; the food bar rises by ~60 for a deer.
- [ ] Corpses look like the animal lying dead on its side (`corpse deer`, `corpse boar 1.3`, `corpse wolf`, `corpse fish`…). Good enough?
- [ ] A corpse left alone rots away after 10 minutes of game time (`corpse rabbit 1 20` rots in 20 s). Is 10 min right? (Corpses do not look different while rotting.)
- [ ] Wolves come and eat a corpse you leave lying (`spawn wolf 2` near one).
- [ ] Leave a half-eaten corpse, quit, start again: it is still there, the same size.
- [ ] Two windows: the client sees the corpse shrink when the host eats it, and both see it rot away.

## Phase 6 play-test checklist, first half (owner)

Run `tools/run.sh`. Console: **`** (backquote). New controls: **left mouse** = bite (hold = keep gripping / carry / cling to a tree), **right mouse** = claw strike. Animals appear by themselves round you.

- [ ] Walk or fly round forest, plains, snow, desert, swamp and the coast: are there animals (deer, goats, boars, rabbits, lizards, wolves, fish)? Too many, too few? (`fauna` counts them; `creatures` lists the nearest.)
- [ ] Do the animals look like what they are? (`spawn deer 3`, `spawn wolf`, `spawn rabbit`… puts them in front of you.)
- [ ] Deer and goats run from you in herds, rabbits zigzag, wolves chase deer and rabbits and eat the kill, fish scatter when you swim or skim the water. Believable?
- [ ] Land next to a deer and bite (left click): it is held and dies in your jaws; keep holding and fly: it hangs from your mouth and you climb slower. Release to drop it. Is the bite reach (2.5 m from the lowered mouth) easy enough to hit?
- [ ] Swoop down on a rabbit and bite it in passing. Possible?
- [ ] Claw (right click) at animals in front of you: hits feel right? Three strikes for a deer.
- [ ] Drop the corpse and hold F to eat it (it is a meat lump for now). 
- [ ] Find a berry bush (dark-red dots on a bush, forest and plains) and hold F at it: food goes up, then the bush is bare for a while. Cacti in the desert give water.
- [ ] Fly next to a tree trunk and click with nothing to bite: the dragon clings to the tree; release to drop off. Useful? Does it look acceptable?
- [ ] Two windows (host + client): the client sees the same animals moving, sees the host carrying a corpse, and can bite and carry itself.
- [ ] Frame rate with animals about (it should not change).

## Phase 5 play-test checklist, second half (owner)

Run `tools/run.sh`, open the console with **`** (backquote).

- [ ] `kill`: the dragon drops and lies on its side, "You died. Back in 5 s", then it is back at the spawn point with full bars. Is 5 s right? Does the body look dead enough?
- [ ] `hurt 30` takes 30 health; it comes back slowly while food and water are above half.
- [ ] Fly high, hold C to dive straight into the ground: you lose ~16 health (gliding or braking down costs nothing). Too harsh, too soft?
- [ ] `setvital food 0` and `setvital water 0`: you starve to death in about 50 s, then respawn.
- [ ] `difficulty easy` / `hard`, `settings`, `setting hunger 3`: drain changes as expected? Are the presets sensible?
- [ ] `creative on`: bars fill, "Creative" tag, nothing drains, you can flap forever, dives and `kill` do nothing. `creative off` brings it all back. Creative mode is safe?
- [ ] Quit while hungry (`setvital food 20`), start again: still hungry, same difficulty.
- [ ] Two windows (host + client): when the client dies (`kill` works only on the host's own dragon, so starve the client: let the host type `setting hunger 100` and wait), the host sees its body on its side; the client sees the death message and comes back. `setting` changes on the host show on the client (Creative tag).

## Phase 5 play-test checklist, first half (owner)

Run `tools/run.sh`. Press **`** (backquote, left of 1) for the debug console: `help` lists commands; `vitals`, `setvital <stat> <value>`, `food [meat|berries] [count]`. Hold **F** to eat food in front of you or drink at water.

- [ ] HUD bars (bottom left): readable, in the way, right size? The small dot in the screen centre helps aiming (digging, eating)?
- [ ] Food runs out in 30 min and water in 20 min standing still (faster when busy). Too fast, too slow? (`setvital food 5` to try being hungry.)
- [ ] `food meat` puts a chunk in front of you; hold F: the head goes down and food fills. Is F a good key?
- [ ] Walk to the shore or swim, hold F: water fills. Should sea water count as drinkable?
- [ ] With food at 0 (`setvital food 0`) health drops ~1 per second.
- [ ] Hold Space + Shift + W: after ~7–8 s of sprint-flapping you are exhausted (stamina bar flashes) and cannot climb; you can still glide. Normal flapping lasts ~12 s. Feels right? Should gliding recover stamina?
- [ ] Exhausted on the ground you cannot run (Shift does nothing) until stamina is back to a quarter.
- [ ] Digging costs a little stamina per bite (~25 s of non-stop digging from full).
- [ ] Two windows (host + client): the client's bars move, it gets exhausted too, and the host sees the client's dragon eating.

## Phase 4 play-test checklist (owner)

Run `tools/run.sh`. The world is now saved: in `~/.local/share/godot/app_userdata/DragonLife/saves/seed1/` (another world: `-- --seed=5` saves to `seed5`; `-- --nosave` for a throw-away game). Hold **E** to dig where the screen centre points (within ~5 m of the dragon's chest).

- [ ] Is **E** a good dig key? Is aiming with the camera centre easy enough without a crosshair?
- [ ] Dig straight down into a pit, then a sloping tunnel (look ahead and down, hold E, walk forward). Digging speed (2 bites a second, each ~3.6 m wide) too fast or too slow?
- [ ] Dig a chamber big enough to turn around in. Do you get stuck on bumps in your own tunnel?
- [ ] Debris thrown out of the hole, claws raking: visible and good enough? Tunnel walls turn rock-coloured a few metres down.
- [ ] Trees and bushes standing where you dig disappear?
- [ ] Quit (close the window), start again: the tunnel and chamber are still there, and the dragon is back where it was.
- [ ] With a second window (`tools/run.sh -- --host` and `tools/run.sh -- --connect=127.0.0.1 --name=Two`): the other player sees your holes being dug (and the debris); a player joining later sees holes dug before they joined.
- [ ] Dedicated server: `tools/server.sh`, join, dig, type `quit` + Enter in the server's terminal, start it again and join: holes still there.

## Phase 3 play-test checklist (owner)

Two copies of the game on one computer (or two computers on the same network; the host's firewall must let UDP port 24555 in):

1. `tools/run.sh -- --host` (first window, the host plays too)
2. `tools/run.sh -- --connect=127.0.0.1 --name=Two` (second window; from another computer use the host's IP address)

Or a headless server and two players: `tools/server.sh`, then `tools/run.sh -- --connect=127.0.0.1` twice.

- [ ] Both windows show both dragons, standing a few metres apart at the start.
- [ ] Fly around each other. Does the other dragon move smoothly (no jerks or stutter), flap, glide and land like your own?
- [ ] Does your own dragon still feel exactly like singleplayer (no lag, no snapping back)?
- [ ] Fly more than 1.5 km apart: the other dragon disappears; fly back and it reappears.
- [ ] Close the second window: its dragon disappears from the first.
- [ ] Close the host while the other is connected: the other window closes (there is no menu to fall back to yet).
- [ ] Optional, between two computers: does it still feel smooth?

## Phase 2 play-test checklist (owner)

Run `tools/run.sh` (another world: `tools/run.sh -- --seed=5`). Click to capture the mouse, Esc to release.

Controls: mouse = look, W A S D = move, Shift = run / fly faster, Space = take off and flap (hold), release Space = glide, C = dive (in water: swim down), S in the air = brake, mouse wheel = zoom, F3 = free camera.

- [ ] Stand still and move the mouse: does the head look around while the body stays? Feels right?
- [ ] Walk and run (Shift). Speeds right? Turning too slow or too fast? Does the leg animation look acceptable?
- [ ] Hold Space to take off; hold W + Space to fly; release Space to glide. Is the glide too floaty or too short (now 8 m forward per 1 m down)?
- [ ] Glide down a mountain, dive with C and pull out. Hold S to brake and land. Is landing easy enough?
- [ ] Steering in the air (the dragon turns toward where the camera looks while W is held): good, or would you rather steer differently?
- [ ] Swim: walk into the sea, swim, C to go under, Space at the surface to take off.
- [ ] The dragon's look: shape, size next to trees, colours, folded wings, flapping.
- [ ] Camera: distance, height, behaviour near cliffs and in caves.
- [ ] Any stutter or jitter of the dragon or camera while moving?

Pictures without playing: `tools/screenshot.sh dragon_model` (every pose), `dragon_flight`, `dragon_swim`, `dragon_walk` → `out/`.

## Phase 1 play-test checklist (owner)

F3 switches to the free camera (WASD, Space up, C down, Shift fast) — or just fly the dragon.

- [ ] Fly over forest, plains, desert, swamp, coast, snow and volcanic land. Do they look different enough? Are biomes too small or too large (now roughly 1 km patches)?
- [ ] Mountains and valleys: good shapes? Too steep, too tall, too rare?
- [ ] Find a cave mouth and go inside. Big enough for the dragon? Too many or too few?
- [ ] Sea and lakes look acceptable?
- [ ] Trees, bushes, rocks: density and size right next to the dragon (about 9 m long)?
- [ ] Does the frame rate hold while flying fast?

There is no on-screen console yet, so biomes cannot be jumped to in a normal run; screenshots of each are produced by `tools/screenshot.sh biomes` and `tools/screenshot.sh flora` in `out/`. Day and night: `tools/screenshot.sh daynight` (a full day takes 20 minutes in a normal run).

## Last session (2026-11-16, Phase 13 task 7)

- Play-test item applied: caves no longer hum or drip; every effect echoes in a cave (a reverb on the Effects bus by how far in) and sounds from outside fade out, silent deep in (`AmbienceRules.echo`, `outside_gain`; `Ambience.heard_from`). Scenario `ambience` (39 checks), `test_ambience_rules` (+1).
- Task 7 done: release builds. `export_presets.cfg` (Linux, Windows; committed), version 0.13.0 in project.godot, `tools/setup.sh --templates`, `tools/export.sh` → `build/0.13.0/` (folders + .tar.gz/.zip, `server.sh` / `server.bat`, README), smoke test on the exported Linux build (scenario `release`; its `server.sh` answering a bot, `tests/multiplayer/smoke.gd`; saves on `quit`), `tools/check.sh export`. Release builds flush stdout on print (the server's log was empty until it quit). The Windows build was not run here (no Wine).
- The full check found three scenarios broken since the flight play-test: scripted dragons had kept the player's flight controls. Fixed (`PlayerController.enabled` clears `player_flight`); `dragon_flight` pulls out of its dive with the player's controls. `corpse` and `dragon_flight` pass again.
- `chased`: since juveniles' flapping costs ×2 stamina (play-test 2026-11-15), a fleeing juvenile is caught ~550 m out by a fire adult's breath (an earth adult never gets within 70 m). The owner accepted it; `chased` now expects the fire adult to catch it.
- `tools/check.sh` passed in full after the fixes: 623 unit tests, 66 scenarios, the multiplayer test and the export smoke test; 40 min 45 s.

## Session before (2026-11-15, Phase 13 task 6)

- No play-test feedback had been given, so nothing was changed for Phases 1–13.
- Task 6 done: the balance pass. `BalanceTable` (plain: stages, foods and prey, the mother's food, levels along a typical life, fights against wild dragons by stage), console `balance [section] [species]`, the table in `docs/design/polish.md` "Balance table". `test_levelling_balance` now uses its life model.
- Outliers fixed: the mother (and a mate) brought a hatchling ~3× and a juvenile ~4.5× what it used; now after a new young one's first meal she fetches only when one has room for half its share (`MotherBrain.HUNGRY_ROOM`, `is_hungry`, a `hungry` count in the needs). The first level came ~40 real minutes after hatching; new `LevellingDef.xp_stage` (30 per stage reached, hatching too) brings it at ~21 (ice ~25); level 5 on the adult day for every species. Decisions in DECISIONS (Phase 13 task 6).
- Tests: `test_balance_table` (6), `test_mother_brain` (+3). Quick check passed: 606 unit tests; scenarios mother, life, family, brood, mate, bloodline, xp, growth, egg, upgrade (11 min 45 s). In `life` the first food still comes 44 s after hatching; while it grows at a high time scale the mother now makes no more trips (it is not hungry: hunger does not run with the time scale).

## Two sessions before (2026-11-15, Phase 13 task 5)

- No play-test feedback had been given, so nothing was changed for Phases 1–13.
- Task 5 done: the performance pass. `PerfStats` (time per part, ms per second; console `perf`) on the session's tick (in laps) and the per-frame nodes; scenario `perf_full` (juvenile at the nest with mother, animals, sound and music, then flight past a wild lair); `tools/run_perf_server.sh` (dedicated server + 4 spread bots, `tests/multiplayer/perf.gd`); `flythrough` lists its slow frames; `spikes/perf_bench.gd` times single calls.
- Everything was within budget: full scene avg ~1.4 ms, p99 2.5–3.0 ms (real renderer, uncapped); `flythrough` avg 1.4 ms, p99 5.3 ms, worst 13–16 ms (engine-side terrain arrival, accepted); server with 4 spread players 1.45 ms per tick. Fixes to the biggest server cost (animals): near animals step 10×/s (was 20), one terrain sample per step, states packed once per send (animals' server cost −30–45 %); the game-start sound bake runs in parallel. Results in DECISIONS (Phase 13 task 5).
- Tests: `test_perf_stats` (5); scenario `perf_full` (10 checks). Quick check passed: 597 unit tests (`test_fauna`'s step-rate test updated for 10 steps a second); scenarios flythrough, perf_full, fauna, fauna_spawn, hunt, chased, corpse, mother, nest_danger, sounds, sound_cues, ambience, music; mp (15 min). The game-start sound bake: 0.79 s (was ~1.0 s).

## Three sessions before (2026-11-15, Phase 13 task 4)

- No play-test feedback had been given, so nothing was changed for Phases 1–13.
- Task 4 done: music made in code. `MusicRules` (plain: three moods — day D major pentatonic, night A minor pentatonic slower and sparser, danger E "in" scale fast with a low pulse —, danger from low health, being hurt or a growl heard, the melody's random walk, phrases ending on the root, piece and quiet lengths), `MusicComposer` (plain, seeded: notes per beat), `Music` node (`Main/Music`, only with a screen and a player: a looping drone that fades to a new root, 8 voices, all on the Music bus; quiet → piece → quiet; danger breaks the quiet at once and ends 8 s after it passes; nothing networked). 4 instrument recipes (`music_drone`, `music_pad`, `music_pluck`, `music_bell`) baked on worker threads when the music starts (~40 frames), not at game start. Console `music`.
- Tests: `test_music_rules` (9); scenario `music` (44 checks). Quick check passed: 592 unit tests; scenarios music, ambience, sounds, sound_cues, menu_flow, options (2 min 47 s).

## Four sessions before (2026-11-15, Phase 13 task 3)

- No play-test feedback had been given, so nothing was changed for Phases 1–13.
- Task 3 done: ambience. `SoundDef.loop` + tremolo layer keys (loops cross-faded end into start), `AmbienceRules` (plain: wind by speed and height, water nearness from the terrain formula, caves by depth and enclosure, wildlife call rates by biome, daylight, cave and height), `Ambience` node (`Main/Ambience`, the camera is the ear, measures 4×/s, 3 flat loops + 4 3D call players, `busy` ratio; nothing networked, none on a server). Biomes name `day_calls`/`night_calls` with rates. 12 new recipes (wind, surf, cave_hum, drip, bird_chirp, bird_warble, gull, crow, owl, crickets, frog, cicada). Console `ambience`.
- The ambience's sounds bake on worker threads when it starts (~30 frames), not at game start (`SoundBank.warm(skip)`): game start still bakes the other sounds in ~1.0 s (measured; task 2's recipes had already raised it from task 1's 0.4–0.5 s).
- Tests: `test_ambience_rules` (6), loop/tremolo/background-bake tests in `test_sound_synth` (+5); scenario `ambience` (37 checks). Quick check passed: 583 unit tests; scenarios ambience, sounds, sound_cues, daynight, biomes (78.5 s; ambience, sounds, sound_cues rerun after the background bake).

## Five sessions before (2026-11-15, Phase 13 task 2)

- No play-test feedback had been given, so nothing was changed for Phases 1–13.
- Task 2 done: `Session.cue` (server: plays on the host in reach, one unreliable RPC to each client in reach; protocol 18), `cue_for` (flat, one player), `play_local` (shots, no network); `SoundCueRules` (reach, pitch, hearers, per-target gate), `SoundCues` (8 pooled 3D players + a flat one), `UiSounds` autoload (every button clicks). Cued: hits on dragons and animals, the grunts of others' dragons, animal cries and deaths (`FaunaDef.cry_sound`), the wild growl, the mother's call, egg cold, level up, nest built. Breath roars (`AbilityDef.sound`, from the `breathing` flag) and shot launch/landing (`sound`, `hit_sound`) play locally. 16 new recipes.
- Tests: `test_sound_cue_rules` (5), breath in `test_dragon_sound_cues`; scenario `sound_cues` (32 checks); sound checks added to ability_fire, ability_earth, mother, wild_aggression, nest_build, brood, menu_flow and the mp test (level chime only to its player; a growl only to those in reach). Quick check passed: 572 unit tests, 17 scenarios (15 min 41 s), mp (rerun after correcting the new mp check, which first counted BotB's own earlier level-up).

## Six sessions before (2026-11-15, Phase 13 task 1)

- No play-test feedback had been given, so nothing was changed for Phases 1–12.
- Phase 13 started: design note `docs/design/polish.md` (7 tasks: sound engine and body sounds, server cues and other effects, ambience, music, performance, balance, exports); ROADMAP has one box per task.
- Task 1 done: sounds are made in code. `SoundDef` recipes in `content/sounds/` (13: wing beat, footstep, land, splash, paddle, dig, chomp, bite snap, claw swipe, death, call, hurt, egg knock), `SoundSynth` (layers of waves and filtered noise → 16-bit 22 kHz samples), `SoundBank` (baked at game start, ~0.4–0.5 s), `DragonSoundCues` (plain: which sounds a dragon's state gives, timed to the drawn wing beats and strides), `DragonSounds` (four 3D players on the Effects bus, pitch by size), console `sound`.
- Tests: `test_sound_synth` (10), `test_dragon_sound_cues` (11); scenario `sounds` (28 checks, also with the real renderer). Quick check passed: 566 unit tests; scenarios sounds, dragon_flight, dragon_walk, dragon_model, egg, courtship_wild, menu_flow (3 min 21 s).

## Seven sessions before (2026-11-15, Phase 12 task 5)

- No play-test feedback had been given, so nothing was changed for Phases 1–12.
- Task 5 done, Phase 12 complete: `KeyBindings` (an override per action on top of `InputDefaults`, a key or a mouse button; a used key is swapped; `flap` + `ascend` move together; Esc reserved; `options.cfg` section `keys` by name, a file with shared keys falls back to the defaults; `apply()` writes the `InputMap`), `GameOptions.keys`; the Options screen's tabs *General* and *Controls* (click, press, Esc cancels, *Reset to defaults*; nothing in use before Apply); `InputDefaults.key_name` through `KeyBindings.shown` ("]" not "BracketRight"); the console leaves its key alone while a key is awaited.
- Tests: `test_key_bindings` (15); `test_input_defaults` also allows key codes in `key_bindings.gd`; scenario `menu_flow` (67 checks, also with the real renderer: screenshots `controls`, `game`, `loaded`).
- `tools/check.sh` passed in full: 545 unit tests, 60 scenarios and the multiplayer test; 36 min 52 s.

## Eight sessions before (2026-11-15, Phase 12 task 4)

- No play-test feedback had been given, so nothing was changed for Phases 1–12.
- Task 4 done: `GameOptions` (values, `user://options.cfg` with `version` 1, bad values keep their defaults, `active()`, `apply_engine`: Master/Music/Effects buses made in code, volumes, window mode and size, vsync, MSAA), read and applied once per run in `Main` before the menu (not for `--scenario` runs). `OptionsScreen` (Sound, Picture, Game; Back/Esc drops, Apply writes and applies), from the start menu (*Options*) and the pause menu (*Options* is no longer greyed). `World.use_options` (terrain view distance and viewers, terrain detail distance, shadows, plants' range via `FloraLayer.set_range_scale`), `Main.use_options` (also `Session.autosave_every`). New game and Join start with the name from the options. Defaults are the look before options.
- Tests: `test_game_options` (10); scenario `options` (47 checks headless, 53 with the real renderer: screenshots `start`, `pause`); `pause_menu` now checks that Options can be pressed. Quick check passed: 529 unit tests; scenarios options, pause_menu, start_menu, menu_join, flora (28 s).

## Nine sessions before (2026-11-15, Phase 12 task 3)

- No play-test feedback had been given, so nothing was changed for Phases 1–12.
- Task 3 done: `PauseMenu` (Resume, Options greyed until task 4, Save — server with a save only; the status line says when it last saved —, Main menu / Leave game — saves first —, Quit game — saves first; `quit_action` replaceable), opened by `Main` on Esc when the console and upgrade screen are closed; it pauses singleplayer through `TimeControl` and restores the state it found; it swallows the game's input and turns the controller off while open. `Session.saved(message, auto)`, `Session.last_saved_msec`, `Session.autosave_every` (0 = off; ready for the option); an explicit save is not repeated by `_exit_tree` in the same tick. HUD: a quiet "Saved" at the bottom right for 2.5 s after any save.
- Tests: `test_save_notice` (2); scenario `pause_menu` (43 checks; also with the real renderer: screenshots `open`, `hosted`). Quick check passed: 519 unit tests; scenarios pause_menu, menu_join, start_menu, time_menu (24 s); also upgrade_screen, hud, save_reload alone.

## Ten sessions before (2026-11-15, Phase 12 task 2)

- No play-test feedback had been given, so nothing was changed for Phases 1–12.
- Task 2 done: New game and Load can host (Players choice, Port; `GameSetup.host` / `port_text` / `host_problem` / `apply_host`); the start menu's Join page (`JoinSetup`, `NetConfig.parse_address` / `port_from_text`) and Connecting page (Cancel); `Session.end(reason)` (once), `Session.connect_timeout` (10 s without a welcome = "Could not reach"), `Session.start_error` (shown by the menu when a start fails, e.g. a port in use); `Main.leave_game(reason)` reloads the main scene with a static flag and shows the menu with the reason; a client whose server goes away, refuses it or cannot be reached (also one started with `--connect`) comes back to the menu.
- Bug fixed: a dedicated server told `quit` hung until its standard input closed (its reading thread waited for the next line); the thread now stops after `quit` (also gone: the "Thread object is being destroyed" warning).
- Tests: `test_join_setup` (4), `test_game_setup` (+1); scenario `menu_join` (34 checks: starts a real dedicated server process; unreachable, joined, refused, server quits, hosted new game, hosted load; also with the real renderer). Quick check passed: 517 unit tests; scenarios menu_join, start_menu; multiplayer test (2 min 49 s in all).

## Eleven sessions before (2026-11-15, Phase 12 task 1)

- No play-test feedback had been given, so nothing was changed for Phases 1–11.
- Phase 12 started: design note `docs/design/menus.md` (five tasks: start menu and saves; host and join; pause menu and autosave; options; key rebinding and the whole-way scenario).
- Task 1 done: `NetConfig.wants_menu` / `given` / `world_settings`, `GameSetup` (seed from text, problems, config), `SaveCatalog` (list with summaries, describe, delete, clean and unique names, config for a save), `world.json` format 3 (`player`, `start_stage`; migration), `Session._open_save` takes the dragon type and start stage from the save unless typed, a new world gets the chosen difficulty and mode, `MenuKit`, `StartMenu` (main, new game, load, confirm delete), `Main.start_game` / `show_start_menu`, `Scenario.wants_menu_of` (`const MENU := true`).
- Tests: `test_game_setup` (4), `test_save_catalog` (6), `test_net_config` (+2), `test_save_migrations` (+1); scenario `start_menu` (35 checks; also with the real renderer: screenshots main, new_game, load). Quick check passed: 512 unit tests; scenarios start_menu, save_reload, upgrade_screen, xp, hud.

## Twelve sessions before (2026-11-15, Phase 11 task 4)

- No play-test feedback had been given, so nothing was changed for Phases 1–11. (`docs/next_prompt.txt`, untracked, is an old resume prompt, not feedback; left alone.)
- Task 4 done, Phase 11 complete: scenario `bloodline` levels the parent and buys an upgrade before it dies (the heir has 25 % of the XP, no ranks, plain health; saved and loaded, the egg has 25 % of the hatchling's; a new line 0); the multiplayer test's levelling part (XP and the level line on BotA's client, two buys from the client through `Session.ask_upgrade`, a refusal for points, the client's ranks, health and bar match the server; BotB's heir XP on its client); `test_levelling_balance` (levels by the adult day per species, an adult's pace, juvenile/adolescent fight power against a plain adult).
- Balance: `xp_per_kg` 0.25 → 0.5 (hunting was a quarter of a day's XP; level 10 took 17–20 days after the adult day, now 11–14). DECISIONS, ADDING_CONTENT (balance test for new upgrades) and the design note updated.
- `tools/check.sh` passed in full: 499 unit tests, 55 scenarios and the multiplayer test (200 checks on the server); 36 min.

## Thirteen sessions before (2026-11-15, Phase 11 task 3)

- No play-test feedback had been given, so nothing was changed for Phases 1–11.
- `tools/check.sh` now times every part (`out/check_times.csv`) and takes scenario names for a quick check; at the owner's request the full check runs only at the end of a phase (CLAUDE.md).
- Task 3 done: action `upgrades` (U); `UpgradeScreen` (level, XP bar, points, a row per upgrade with pips, cost, "now → next", Buy greyed when it cannot be bought); `UpgradeRules.blocked`, `group_of`, `shown`, `preview`; `Session.ask_upgrade` (screen and console); `InputDefaults.key_name`; the level-up line says to press U; a click does not capture the mouse while the screen is open.
- Found on the way: with no points every row said "costs 1 point, you have 0" and the panel ran off a 720p screen; only reasons about the upgrade itself are written under a row now, and the rows scroll if the screen is too low.
- Tests: `test_upgrade_rules` (+3), scenario `upgrade_screen` (24 checks, with the real renderer: screenshots level1, open, spent). Quick check passed: 495 unit tests; scenarios xp, upgrade, upgrade_screen, time_menu, hud, brood.

## Fourteen sessions before (2026-11-15, Phase 11 task 2)

- No play-test feedback had been given, so nothing was changed for Phases 1–11.
- Task 2 done: `UpgradeDef` (kind `upgrades`, checked by the registry) and six upgrades in `content/upgrades/` (tough_hide, endurance, strong_claws, digger, inner_fire, lean_body; 5 ranks, 1 point each); `UpgradeRules` (factors per group, `apply` after the stage, `apply_ability`, points spent and left, `refusal`, `bought`); `Dragon.regrow()` (also used by `set_stage`); `Session.buy_upgrade` / `reset_upgrades` / `upgrade_points`, RPCs `request_upgrade` and `player_upgrades` (protocol 17); a new life clears the ranks; loading applies the ranks before the bars; console `upgrade [<id>|reset]`, `xp` shows the points left.
- Tests: `test_upgrade_rules` (8); scenario `upgrade` (25 checks: health +10 % keeping its share, a bite on an NPC dragon 25 → 30 with two ranks of strong claws, breath +10 %, food drain −6 %, digging 7 → 12 bites in 3 s at the server's rate gate with digger 5, refusals, reset, save record and load, a new egg has none).
- `tools/check.sh` passed in full: 492 unit tests, 54 scenarios and the multiplayer test.

## Fifteen sessions before (2026-11-15, Phase 11 task 1)

- No play-test feedback had been given, so nothing was changed for Phases 1–10.
- Phase 11 started: design note `docs/design/levelling.md` (four tasks: experience, upgrades as data, the upgrade screen, bloodline/multiplayer/balance).
- Task 1 done: `LevellingDef` + `content/levelling/default.tres`, `LevelRules`, `Experience` (`Dragon.experience`), XP from eating (`FeedRules.take_in` returns the food taken), animal kills (the fauna `died` event's killer), dragon kills (`CombatService.hurt_dragon`), whole days of age (`Session._grow`), hatches and young raised (`BroodService._grow`, `Session.give_family_xp`); `Session.give_xp` with the new world ratio `xp_gain` and a HUD line on a new level; a new life starts at 0 XP, an heir keeps 25 %; the HUD's XP bar and level; `player_xp` (protocol 16); `players.json` format 5 (`xp`, `upgrades`; migration); console `xp`.
- Tests: `test_level_rules` (8), `test_save_migrations` (+1), `test_world_settings` (+1), `test_world_save` (XP in the round trip); scenario `xp` (14 checks; also with the real renderer: screenshot `level2`).
- Found on the way: the level-up line replaced other HUD news given at the same moment (a young raised gives 150 XP, so "Your young is grown" vanished; `brood` failed). The level line is now added under the lines shown (`NestService.tell(…, append)`, `say_more`, RPC `nest_answer_more`).
- `tools/check.sh` passed in full except `brood` (above); after the fix `brood`, `xp`, the unit tests (484) and the multiplayer test were run again and pass: 484 unit tests, 53 scenarios and the multiplayer test.

## Sixteen sessions before (2026-11-14, Phase 10 task 7)

- No play-test feedback had been given, so nothing was changed for Phases 1–10.
- Task 7 done, Phase 10 complete: `PairRules` + `PairSide`, pairing in `CourtshipService` (displays answered within 8 s, `try_pair`), `BuiltNest.partner` / `belongs_to` / `owners` / `other_of`, `NestService.nest_of` finds shared nests, `pair`, `leave`, `same_family`, `tell_family`; both of a pair lay, warm, are followed and told; they and their nest's NPCs cannot hurt each other (`CombatRules.can_hurt` honours family between players); a player of a pair that dies with no young leaves the nest to the other; the mate becomes the parent of a player that lives on and leaves when it is grown (`mate["parent_of"]`); `nests.json` format 4 (migration), protocol 15; console `nest pair`, `nest leave`.
- Balance: egg warmth now clamps the nest's worth to 0.5..1.5 (was 0.25) and a parent warms an egg in 0.25 in-game hours (was 0.5) (found by `test_family_balance`).
- Tests: `test_pair_rules` (6), `test_family_balance` (3), `test_built_nest` (+1), `test_bloodline_rules` (+1), `test_combat_rules` (+1 check), `test_save_migrations` (+1); scenario `family` (22 checks); the multiplayer test's family part (pairing on real clients, laying from a client, warming, bloodline as the egg on a client, the nest kept by the other).
- `tools/check.sh` passed in full: 474 unit tests, 52 scenarios and the multiplayer test (185 checks on the server).

## Seventeen sessions before (2026-11-14, Phase 10 task 6)

- No play-test feedback had been given, so nothing was changed for Phases 1–10.
- Task 6 done: `BloodlineRules`, `BroodService.heir_of` / `take_heir` / `_parent_dragon` (a young player is not a parent to its siblings), `BroodService.needs_of` counts its young player, `MotherService._has_own_nest`, `Session.respawn_player` lives on as the heir or ends the line (`_take_over`, `_give_up_nest`), `Session._add_player` does the same for a player saved dead, `NetPlayer.generation`, `players.json` format 4 (migration), console `bloodline`. No protocol change.
- Tests: `test_bloodline_rules` (7), `test_save_migrations` (+1); scenario `bloodline` (31 checks, two processes).
- `tools/check.sh` passed in full: 462 unit tests, 51 scenarios and the multiplayer test.

## Eighteen sessions before (2026-11-14, Phase 10 task 5)

- No play-test feedback had been given, so nothing was changed for Phases 1–10.
- Task 5 done: `BroodRules`, `BroodService` (`Session.brood`), `NestYoung`, `YoungBrain` + `YoungSenses`, `NpcDragon.KIND_YOUNG`, `BuiltNest.young` / `next_young` / `clutch_day` / `clutch_laid` / `raised`, `DragonDef.young_foods` / `egg_keep_hours` / `egg_breath_warms`, `GrowthStageDef.follows_parent` / `leaves_nest`, `MotherBrain.brood` (the mate sits on the eggs), `MateService.needs_of` from the brood, `CombatService._is_family` between NPCs of one nest, `Session.set_npc_stage`, the nest key lays at your own nest, no new nest while it holds young, `nests.json` format 3 (migration), protocol 14, console `young`.
- Tests: `test_brood_rules` (9), `test_young_brain` (8), `test_mother_brain` (+1), `test_built_nest` (+1, young in the round trips), `test_save_migrations` (+1); scenario `brood` (47 checks; also with the real renderer: screenshots `eggs`, `hatchling`).
- `tools/check.sh` passed in full except one check of the `mate` scenario (it expected the mate line to be the last of the nest report, which now ends with the laying hint); the check was corrected and `mate` passes alone: 454 unit tests, 50 scenarios and the multiplayer test.

## Nineteen sessions before (2026-11-14, Phase 10 task 4)

- No play-test feedback had been given, so nothing was changed for Phases 1–10.
- Task 4 done: `GuardianService` (shared by `MotherService` and the new `MateService`, `Session.mates`), the record `Mother` renamed `Guardian`, `MotherBrain.resident` / `fetch_now` / `move_nest`, `NpcDragon.KIND_MATE` and `mate_of` (a mate and its player cannot hurt each other), `WildDragonService.release` and mates' territories kept empty, `BuiltNest.mate`, `NestService.add` carries the mate to a new nest, courtship refused while a player has a mate, `nests.json` format 2 (migration), protocol 13, console `mate`.
- Tests: `test_mother_brain` (+3), `test_built_nest` (+1, mate in the round trips), `test_save_migrations` (+1); scenario `mate` (43 checks; the follower settled 12.5 s after the player reached home).
- `tools/check.sh` passed in full: 434 unit tests, 49 scenarios and the multiplayer test.

## Twenty sessions before (2026-11-14, Phase 10 task 3)

- No play-test feedback had been given, so nothing was changed for Phases 1–10.
- Task 3 done: the `display` action (R; `Dragon.display_anim`, `DragonAnimator.displaying`, `DragonState.FLAG2_DISPLAY`, `DragonDef.display_stamina`), `CourtshipRules`, `PartDef.gift_value`, `WildBrain` states `COURTED` and `FOLLOW` (suitor, interest, mate), `CourtshipService` (`Session.courtship`: displays, stamina, gifts on a drop, HUD lines through `NestService.tell`), `WildDragonService` keeps a follower and minds its suitor first, protocol 12, console `court`.
- Tests: `test_courtship_rules` (6), `test_wild_brain` (+6 courtship), display in `test_dragon_state` and `test_dragon_animator`; scenario `courtship_wild` (also with the real renderer: screenshots `display`, `follow`). In the scenario, with a full nest (worth 100 %) it took 12 displays and a horn in all, of which 10 were made before the nest existed (stuck at 30 %); the follower caught up over 250 m in 19 s.
- Changed on the way: the displays' fade counts per meeting (it starts afresh when the wild dragon gives up and goes home); before that, displays made without a nest spoiled later ones (26 displays to win it).
- `tools/check.sh` passed in full: 429 unit tests, 48 scenarios and the multiplayer test.

## Twenty-one sessions before (2026-11-14, Phase 10 task 2)

- No play-test feedback had been given, so nothing was changed for Phases 1–10.
- Task 2 done: `ThingDef` + `content/things/` (dry grass, stick), `FoodItem.thing` (a plain "thing" kind; not renamed), `ThingMesh`, `FloraDef.gives`, `ThingHarvest`, `CombatService.knock_off` (a claw strike at a plant knocks a thing off), `NestDef.materials` for the four species, `NestRules.comfort` / `nest_quality` / `inside_ring`, `BuiltNest.take` / `comfort` / `worth`, `NestService.take_in` (on a drop) and the nest status report, `NestModel` draws the materials, protocol 11, console `nest give`, `nest status`, `thing`.
- Tests: `test_nest_materials` (10), scenario `nest_materials` (also with the real renderer: screenshots `bare`, `full`).
- `tools/check.sh` passed in full: 416 unit tests, 47 scenarios and the multiplayer test.

## Twenty-two sessions before (2026-11-14, Phase 10 task 1)

- No play-test feedback had been given, so nothing was changed for Phases 1–9.
- Phase 10 started: design note `docs/design/nesting.md` (seven tasks: suitability and building, materials, courtship with a wild dragon, the mate, eggs and young, bloodline, players and balance).
- Task 1 done: `NestDef` + `content/nests/`, `NestSurvey`, `NestRules`, `BuiltNest`, `NestService` (`Session.nesting`), the `nest` key (N) and its HUD report, built nests drawn, `nests.json`, protocol 10, console `nest check|build|list|remove|spot`, `GrowthStageDef.can_nest`.
- Found and fixed on the way: with the terrain's memory stream, a dug area lost full detail after a 340 m round trip and the dragon froze there (real renderer too). The terrain now uses the add-on's full load mode (`World._ready`); new scenario `dig_return`.
- Tests: 398 unit tests, 45 scenarios and the multiplayer test pass. `tools/check.sh` was run once in full after the terrain change: everything passed but `dig_return` (its own walking check was too strict) and `save_reload` (two checks that expected a far area to be uneditable); both scenarios were corrected and pass, together with `dig` and `nest_build`, run singly afterwards (the full check was not run a second time: it took 35 minutes with the game open beside it).

## Previous sessions (2026-11-14)

- Phase 9 task 7: scenarios `chased` and `fight`, multiplayer checks for the mother's fight, a wild dragon and a torn part, `test_npc_balance`; tuning (`WildBrain.CHASE_PACE` 0.9, no NPC shots at a dragon in the air or in reach, `StrikeTurn.PAUSE` 1.2 s, `AggressionRules.BIGGER` 1.4).
- Phase 9 task 6: `PartDef` + `content/parts/`, `DragonDef.parts`, `PartRules`, `FoodItem.parts` / `part` / `part_of`, `CombatService._tear_part`, `PartMesh`, claws on every dragon and the stripped body, entities save format 3, protocol 9, console `parts` and `part`.
- Phase 9 task 5: eggs are prey; a killed egg leaves a broken shell; `AggressionRules.guards_against`; `MotherBrain` state `FIGHT`; shared `NpcFight`, `FoeView`, `StrikeTurn`; nest peace narrowed to the young and the mother; predators slow down close to their target; egg health 0.3.
- Phase 9 task 4: `AggressionRules`; `WildBrain` states `WARN`, `ATTACK`, `FLEE`; the foe senses; NPC breath and shots through `AbilityService`; `DragonDef.flee_health`, `warn_seconds`; console `wild calm`, `wild fierce`.
- Phase 9 task 3: hunger and thirst clocks and the states `HUNT`, `EAT`, `TO_WATER`, `DRINK`; `CombatService.npc_claw` / `npc_bite`; family protects both ways; console `wild hungry`, `wild thirsty`.
- Phase 9 task 2: `Territory`, `Territories` (from the seed), `WildBrain` + `WildSenses` (rest, patrol, return), `WildDragonService` + `WildDragon` (`Session.wild`), console `wild`, `Scenario.wants_wild()`.
- Phase 9 task 1: design note, dragons hurt dragons (`NpcDragon`, `CombatService.hurt_dragon`, `pvp` ratio, the mother can be killed, console `npc`, scenario `dragon_combat`).

## Known issues / open questions

- Full check 2026-12-29 on `staging`: scenarios `corpse`, `creative`, `world_effects` and `first_person` fail (already before PRs #18/#19); `music` is flaky (timing). See "Night notes 2026-12-29".
- Wildfire char (`feature/wildfire-char`): burning fires are not saved (a save mid-fire loads with it out; the char and burnt trees are saved). The server's grass is from the biome only (no slope or biome-edge blend), so near a steep slope or biome edge the fire may cross a little bare ground or stop short of thin grass. The char is drawn 2 m a texel, within 512 m of the camera. Ancient trees and farm crops do not burn. The fire's spread has no sound. Moon light at night still comes from opposite the sun, not from the drawn moon. The serif font is whatever the system has (DejaVu/Liberation Serif on most Linux; Georgia/Times on Windows).
- RPG HUD (`feature/rpg-hud`): cooldown sweeps are predicted from the press, so a bite the server refuses still sweeps. Wet and frozen are shown for players only; NPC dragons and animals keep `slow_cold` but never get wet. Humans have no action bar (only the weapon line in its place).
- Aiming (`fix/aim-and-target`): a hill the camera sees over but the mouth does not still stops a straight breath or a low arc; moving targets are not led; the drawn head still looks along the look pitch, a little over a near spot the breath goes to; a held breath on a client uses the server's copy of the look (delayed by the network). R targeting has no line-of-sight test (a body behind a small rise can be picked; the ring shows it first).
- Sound (tasks 1–3): Nobody has listened to them: the recipes were judged by their numbers only. Eating and drinking share the chomp. In the `sounds` scenario digging was on only a few ticks in 3 s (the dig target comes and goes as the hole's collision is rebuilt); the crunch repeats at most every 0.35 s. Each dragon on a machine with a screen carries four 3D players (fine for tens of dragons; not measured with many).
- Music (task 4): nobody has listened to it; the instruments and moods were judged by numbers only. Danger is known on the listener's machine only from its own dragon's health, a hurt, or a growl heard (a wild dragon chasing without growling, or the mother attacking, counts only once it hurts); an animal biting counts too. The danger piece starts a moment after the hurt, with no sting. Notes are one recipe each played at another pitch (a high note is shorter). No music in the menus. The pause menu stops new notes but the drone keeps sounding.
- Ambience (task 3): heard from the camera, so the free camera hears where it is, not where the dragon is. The water sound uses the terrain formula: a dug pond or water in a cave is silent, and the sea is heard the same through a cliff. Caves are found by the formula's surface (a cave under an overhang the formula does not have is missed); no echo or reverb in caves. Wildlife is only heard, never seen, and calls do not stop near a dragon or fire. Rain and weather do not exist. The loops (4–6 s) add to the bake at game start.

- Upgrades: the per-rank amounts are first guesses, checked only against the balance test (a juvenile with every rank stays under 75 % of a plain adult's fight power). Buying from a real client is checked by the multiplayer test; the screen on a client was not looked at. Upgrades change no speeds and nothing on screen (a tougher dragon looks the same). A much-levelled line's heir that grows to an adolescent can, with its points on hide and claws, out-fight a plain adult (accepted).
- Levelling: the XP numbers are tuned by a model of a typical life only (`BalanceTable.life_xp`: drain × 1.3, deer for all food after the mother, 30 XP per stage reached), not by play. The balance table uses the fire dragon by default and scale-1 animals; upgrades and difficulty ratios are not in it. Kills by burning count only for animals (a dragon burnt to death gives its killer no XP). There is no sound or effect on a new level, only the HUD line.

- Pairs of players: a pair has no NPC mate and cannot take one; nothing shows which players are free to pair or that two players are a pair (only the nest report and the HUD lines). Two players of one pair may pair again with their own young that grew up (the game does not stop it). The display to another player is the same rearing call as to a wild dragon. Pairing was tried by bots on one machine, not by two people.
- Bloodline: the line ends only with no egg or young of the player's own nest; siblings that grew up and left do not count. The player's body is left where it died, and the heir's NPC simply vanishes (no hatch or swap effect). The generation is shown only by the HUD line at a death and the `bloodline` command. A parent mate that leaves when its young player is grown simply vanishes. On a client: checked by the multiplayer test (living on as the egg).

- Eggs and young: out of the game (no player within 900 m of the nest) nothing happens to them: eggs neither cool nor hatch, young neither grow nor hunger. Young have no thirst and do not hunt; they stand on the ground under a heaped bed (a hatchling in a full nest is half hidden in it, `out/brood_hatchling.png`) and walk through the mate and each other. Only the players of the nest and its mate warm eggs. Hatching takes 2.4 in-game hours (the Phase 8 egg stage); alone an egg keeps warm 0.5–1.5 hours (fire) by the nest's worth. A young dragon taken out and brought back starts at its egg spot in the nest, also a juvenile that was following its player. The cold warning and the deaths are HUD lines only (no sound, no sign on the egg). On a client: laying and warming checked by the multiplayer test; clients see the young as NPC dragons and the counts in the nest report. At high time scales the mate's flights (real seconds) fall behind the young's hunger (`family`: at time scale 6 a hatchling came near starving).

- The mate: it settles only on the ground within 20 m of the nest (a follower that cannot reach a dug burrow nest would not settle; `mate settle` does it at once). It fights any dragon within 25 m of the nest, also a visiting friend, without warning (as the mother). It has no hunger and does not hunt for itself; it fetches food when the nest has hatched young (or when asked), and while it is out its eggs are alone. It is out of the game with nobody within 900 m, and nothing happens to it there. A new nest far away: it walks or flies there from the old one. When it settles or comes back into the game, the wild dragon's net id changes (clients see one dragon vanish and another appear in its place). An NPC mate was not tried with a client (the multiplayer test covers a pair of players and the mother as guardians).

- Courtship: the display rears the body about its middle, so the hind feet may lift a little off the ground (`out/courtship_wild_display.png`). A dragon that accepted you but has not yet settled at your nest is not saved: quitting before you bring it home loses it. Far from its lair it does not fight back against a dragon that strikes it. A display in the air does nothing; the call has no sound. Gifts must land within 5 m of its mouth; nothing shows where. Any number of wild dragons may follow one player. The interest numbers are first guesses tuned by no one.

- Nest materials: nothing in the world shows which plants give dry grass or sticks, or how many are left; a bare plant only says so when struck. Things knocked off fall in a heap at the plant. Horns in the nest are thin pale spikes, hard to see from afar. Comfort is used by nothing yet (tasks 3 and 5). Any dragon may add to any nest; nothing is ever taken out, worn or stolen. Things lying on the ground never go away (like loose parts). Clients see knocked-off things only through the item sync (not tried by hand on a client).

- In a dug hollow the camera is squeezed between the walls (`out/nest_build_built.png`): a burrow nest is hard to look at. The nest's bed follows the round floor of a dug hole and looks like a mound there.
- Built nests: a nest does nothing yet beyond existing (tasks 2 to 6). Digging under or beside a nest does not move or remove it (its drawn pieces stay where the floor was). The quality is measured once, when it is built; changing the place afterwards (digging it open) does not change it. Anyone may dig into another player's nest. The report is plain text at the top left, in English, with raw temperature numbers.
- The four species' nest wishes are first guesses, tuned by no one: fire and water need no digging at all, ice needs 45 % enclosure (not tried by hand on real snow land: natural clefts may or may not be enough), earth needs a hollow about 6 m deep. Natural caves were not surveyed.
- `nest spot` digs a 7 m wide, 9 m deep shaft for earth and ice dragons; a hatchling could not get out of such a hole (matters from task 5).
- Terrain full load mode (replacing the memory stream) was checked by `dig_return`, `dig`, `save_reload` and the multiplayer test only; memory use with very many edits and the dedicated server over a long game were not measured.

- Dragon parts: which part a bite takes depends only on where the teeth are over the ground (no sign on screen); a loose part in reach is always picked up before another is torn off; parts are small and unnamed in the world; NPC dragons take none; a body that rots or is eaten up takes its remaining parts with it; loose parts never go away (a long game could gather many); a real client tearing, carrying and dropping one is checked by the multiplayer test.
- A wild dragon's warning shows only in its stance (it comes to 15 m, faces you, snaps its jaws): no sound, no HUD sign, and the 10 s are not shown. Leaving and coming back starts a new warning.
- A wild dragon's fight was tuned from two scripted scenarios only (task 7), not by a person: claw and bite in turn 1.2 s apart, rocks 2.5 s apart from up to 30 m at a dragon on the ground out of reach of its claws (the first one flies the moment the attack begins, and is a juvenile's whole health), a breath until the bar is empty. It chases through the air at 0.9 of its flight speed, so any dragon that keeps flying over open ground gets away, an adult easily. It does not swoop at a dragon on the ground (it lands and runs in), and it stands inside the other dragon to strike. A wild earth adult that flees at 30 % health gets away from a player on foot.
- A fleeing wild dragon comes home after 6 s without the bigger dragon in sight, so one whose lair you stay at flees, comes back and flees again. One fleeing at low health heals only after 10 s unhurt.
- Wild dragons leave the young (egg, hatchling, juvenile) and the mother alone within 60 m of their own species' nest unless these struck first; away from the nest they attack them, and the mother fights back. A nest inside a wild dragon's territory was not played through over a long time.
- The mother attacks every dragon that is not family within 40 m of the nest without warning and does not flee, also with `pvp` 0 and also a visiting friend of another species; nothing shows a visitor that a nest is guarded. Her fight is the wild dragons' (untuned, task 7); she drops her food where she is when a fight begins.
- A wolf near a guarded nest mostly runs from the mother before it bites; a pack against one egg, or wolves while she is away for food, were not tried. An unguarded egg can do nothing against a wolf.
- The broken shell is not networked (as the hatched shell): a player who arrives later sees none. The pieces lie where the new egg appears (beside it).
- Wild dragons take no notice of animals (no animal attacks one: wolves go only for dragons under 1.2 m, eggs and hatchlings). They walk and fly through trees, rocks and other dragons, as the mother does.
- A wild dragon's hunt has no swoop or pounce animation; it eats a deer in ~2.5 s and drinks in ~3 s (the players' rates), which is easy to miss. It does not hunt fish, carry food home or guard its kill; its hunger and thirst are not saved or kept when it is taken out and brought back. A dragon whose lair has no water within 600 m never drinks.
- An NPC's claw hurts every dragon in its arc (a player standing between a wild dragon and its deer is hit). An animal that runs into water deeper than 0.8 m is left alone, and the hunt waits 2 in-game hours.
- A wild dragon that cannot get its mouth to a body (very steep ground) gives up after 30 s and leaves it.
- A wild dragon appears standing at its lair (600 m from the nearest player) and vanishes at 900 m, in plain sight in open land; brought back it is fresh (full health, the same first rest). A lair is not marked by anything in the world.
- Killed wild dragons are remembered for the run only (a restart brings them back). At high time scales their rests shrink but their flights do not (as the mother's trips).
- On a real client a wild dragon was checked by numbers only (seen, in the right place, the client's health goes down, the body and a torn part are seen): nobody has watched its breath, rocks or warning there. The mother's fight was checked on the server and by the foe vanishing for a client; its body was out of item range of both bots.

- Corpses do not look different while they rot; a rotting corpse just vanishes at its time.
- Every death (except an egg's) leaves a dead dragon at the spot; a player dying often leaves many. A dead dragon has no collision (walked through) and is drawn whole while it shrinks as eaten.
- An eaten-bare berry bush still shows its berries.
- Animals ignore caves, trees, rocks and each other; they walk through dragons. Dropped things appear on the ground at once (no fall).
- Clinging puts the dragon reared up next to the trunk, not on it; it can cling at any height up to the trunk height.
- Animals near the host are drawn from the server's records; on a client 120 ms behind. Held animals and carried corpses hang at the mouth (no proper jaw attachment).
- Plants eaten bare are full again after a restart (not saved); animals are not saved (they respawn round players).
- Animals cost ~2–4 µs per tick each on the server (performance pass); the 400-animal cap is ~1–1.5 ms per tick.

- No person has played Phase 1 or Phase 2 yet: all feel (speeds, turning, glide, camera) and looks were judged from tests and screenshots only. Jitter cannot be seen in screenshots.
- The HUD shows vitals only, not speed, height or mode (`dragon` in the console shows them).
- Debug commands typed on a client mostly say "server only" (vitals, food, kill, settings changes); only the host or singleplayer can use them, and they act on the host's own dragon.
- Feet are not pinned to the ground (they slide a little, and the body does not tilt on slopes).
- Only the torso collides: neck, tail and wings pass through cliffs, cave walls and each other. Trees and rocks have no collision at all yet.
- Folded wings are a simple shape (scaled down, membranes do not pleat).
- An egg has nothing to do but rock. The shell halves are not networked: a player who arrives after the hatch sees none.
- Growth stages change size in steps (four times in a life), not smoothly. A hatchling's head is only a little bigger relative to its body. Only the host can use `grow` and `egg`.
- A client sees its own rock a round trip late. Breath hits reach through walls and terrain (no line-of-sight test), and the puffs pass through terrain.
- The breath is drawn from the head, aimed where the player looks (limited to how far the neck turns).
- New flora (fire peppers, frost berries, crystal outcrops) moved where plants stand in existing worlds (plants are recomputed from the seed; harmless, nothing about plants is saved).
- An eaten-bare fire pepper or frost berry bush still shows its fruit (as berry bushes); crystal outcrops always show their crystals.
- Push and slow on another player are only tested in unit tests (the mp test checks fire's burn between players).
- A burnt bush still shows its berries (as an eaten one).
- The species is chosen on the command line only (`--dragon=`); a saved player does not remember it, so loading a save with another `--dragon` changes species.
- No splash, no underwater look, camera can go under water. Water in dug holes is not swum in (water comes from the terrain formula).
- No landing or take-off animation; landing fast just slides to a stop (hard landings do cost health now).
- Worst frame during fast flight is 13–16 ms, over the 8 ms target set in Phase 0 (60 fps holds; 0 frames over 16.6 ms). The performance pass found these frames engine-side (terrain meshes arriving) and accepted them.
- Tiny dark specks and thin lines are visible on the terrain in screenshots; cause not found (possibly gaps between mesh cells).
- Caves are lit by ambient light like the outdoors; they should be dark (needs a design choice).
- Biome borders in the colour map are soft (32 m texels); thin beaches can look blurred.
- Networking was only tested with all processes on one machine (no real latency or packet loss), and only headless: nobody has looked at another player's dragon on screen yet.
- Other players are seen about 150 ms + network delay late; dragons do not collide with each other.
- No player names above dragons, no chat, no list of who is online (only the `players` debug command).
- Pause menu: the time menu cannot be clicked while it is open (the dimmed screen covers it); the "Saved" line also shows after a save from the menu or console. A client's pause menu (*Leave game*, greyed *Save*) was not looked at on screen; only the host was.
- Options: the window, vsync and quality were set by the scenario only with the window kept at 1280 × 720 (fullscreen, borderless and other sizes not looked at). The Options panel is about 650 px tall: on a window under ~700 px high it does not fit (no scroll). View distance does not change which dragons and animals are sent (server ranges).
- When the server goes away, refuses a client or cannot be reached, the client comes back to the start menu with the reason. While leaving, the voxel add-on prints a few harmless "Condition !is_inside_tree()" errors (mesh updates arriving for the terrain being freed). The menu has no list of games on the network (type the address).
- The server trusts a client's moves within speed limits; flapping while exhausted is checked, running while exhausted is not.
- A dedicated server loads no voxels at all now (terrain checks are computed). Anything it will simulate itself (fauna, NPC dragons) needs that in mind (DECISIONS, Phase 5 findings).
- `tp` from a client is honoured without any permission check.
- `tools/screenshot.sh` opens a real window on the desktop for a while (no Xvfb installed); `flythrough` takes about 80 s.
- Dig key default (`E`) is an assumption; confirm with owner (Phase 4 checklist).
- Aiming (digging, eating) is at the screen centre, now marked by a small dot.
- Water does not flow into dug holes; the water plane can show inside tunnels dug below sea level (y = 0).
- Far terrain (coarse detail) does not show edits until the area has been seen up close in this run.
- Ctrl+C or killing a dedicated server loses up to one minute (autosave); type `quit` in its terminal instead.
- Rock and soil dig the same (no materials or hardness), and sound the same.
- Dug tunnels are bumpy (overlapping spheres); not yet play-tested whether the dragon gets stuck.
- Saves are by player name; two players with the same name share one saved place (and vitals).
- Every death starts a new egg in the nest (offspring come in Phase 10). The server does not check that a dead remote dragon stays still.
- Nests are not changed by digging (a nest over a dug hole floats) and have no collision. Nests of species with no home biome within 3 km fall back to the spawn point. Siblings' places count dragons standing in the nest, so a returning player may lie on a hatchling.
- NPC dragons show nothing when hit (no flash, no burn or frost tint, no health bar; `npc` in the console shows health) and die without an animation: the node is swapped for the body in one tick; one killed in the air leaves its body on the ground below at once.
- Dragons still do not collide with each other: to bite or claw one you may stand inside it. A bite on a dragon is aimed by standing in front of it, not by the camera.
- Animals are still bitten from the lowered mouth only (an animal standing well above the dragon on a steep slope is out of reach); only dragons get the raised head.
- A rock passes through a dragon its shooter may not hurt (PvP off, a mother and her young), and a rock whose shooter left the game while it flew hurts no dragon.
- The orphan time of a nest is not saved (a restart brings a new mother).
- The mother walks and flies through trees, rocks and other dragons (as animals do). Her flight is simple (no gliding, no banking into the landing); she may land a few metres short and walk the rest. She is not saved: after a load she flies in again and her trip clock starts due.
- A mother is tied to the species, not to a player: she stays while any player of the species is young, and brings one lump for all of them to the one nest. A young dragon far from the nest (a juvenile that flew off) is still counted.
- A hatchling still gets ability energy from its mother's meat that it cannot use (its bar is always full); harmless since task 5 (it no longer slows the eating).
- The mother (and a mate) fetch by hunger since the Phase 13 balance pass (after a new young one's first meal, only when one has room for half its share); with two young of different hunger, the hungrier one sets the pace and the other may get more than it needs. Nothing makes a young dragon drink: a player who forgets the water dies of thirst in the nest.
- In the multiplayer test the mother and stages are checked from the server and two headless bots; nobody has watched a mother on a client's screen yet.
- At high time scales the mother's 3-hour clock runs fast but her flights do not: she is away most of the time (hunger does not speed up with the time scale either).
- A dragon teleported into the air spends a tick in ground mode first (stale `is_on_floor()`); harmless.
