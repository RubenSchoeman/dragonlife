# Testing

How DragonLife is tested, and why it is set up this way. The decisions behind it are in `docs/DECISIONS.md`, "Testing overhaul 2026-12-29". The live-game bridge has its own note, `docs/design/test_bridge.md`.

## The layers

| Layer | What | Command | Typical time |
|---|---|---|---|
| Unit tests | Rule classes, no scene tree (GUT, `tests/unit/`) | `tools/test.sh` (`-gselect=<file>` for one) | ~9 s, 4 shards |
| Scenarios | A real game, headless, driven by a script (`tests/scenarios/`) | `tools/run_scenario.sh <name>` | 3–5 s on a test level with FAST; 20–180 s on the full world |
| Multiplayer | 1 server + 3 bots | `tools/run_mp_test.sh` | ~6 min |
| Live game | One persistent game Claude (or you) can query and drive with keys | `tools/game.sh` (`--fast`), MCP tools | 120 ticks in 0.12 s with `--fast` |
| Pictures | Scenarios with a real renderer | `tools/screenshot.sh <name>`, `--tag visual` | — |

## Checks

- **Quick check after a task** (the default): `tools/check.sh <scenarios of what you touched> [mp]`. It runs the unit tests too.
- **Core check:** `tools/check.sh --tag smoke`. A fixed set of fast scenarios, one or more for each main system, in under a minute (38 s on 16 cores). Run it after changes to shared code when a full check is not due.
- **Full check:** `tools/check.sh`, everything: 585 s (9 min 45 s) with `-j 8` on 16 cores on 2026-12-30 (was 92 min on 2026-12-28 and 25 min on 2026-12-29). The slowest parts then: mp_test 390 s, perf_full 102, save_reload 89, ambience 60, siege 59, flythrough 57, storm 48, biomes 44, fauna_spawn 40, grass 39. Run it only when it is asked for (`CONTRIBUTING.md`, "When to ask for a full check").

`check.sh` runs parts side by side: `-j N` games at once (default half the cores, at most 8; the unit tests' 4 shards count as 4). The slowest start first, using their last times in `out/check_times.csv`. Each game gets its own `user://` (`out/run/<part>/data`), so saves and options never clash. Only the ancient tree cache is shared, and it is written atomically. Each game's log is `out/run/<part>.log`, and a failure names its log. A scenario that fails beside others runs once more on its own: if it passes then, it is reported as FLAKY, not failed. Real-time scenarios on the full world can lose time when 8 games share the CPU (seen: crops, wild_aggression, dragon_climb). A scenario that times the CPU itself (a ms-per-tick or ms-per-second limit checked headless) declares `const ALONE := true`; `check.sh` runs those one at a time after the side-by-side parts (now `perf_full`, `fauna_spawn`). Waits for loading on the full world use wall-clock time: the helpers' default is `LOAD_WAIT_SECONDS` (90 s, `src/testing/scenario.gd`), since loading beside 7 other games took over 30 s. Work done over time (digging, walking) is timed in game ticks or until it is done, never in wall-clock seconds.

## Writing a scenario

1. **Level.** Use the flat test level (`const TEST_LEVEL := true`) or a cave level (`const CAVE_LEVEL := <n>`) whenever you can. The test level has a pool (water, fish), a desert patch where a fire dragon can nest, a garden of plants and one oak (docs/design/test_level.md). Use the full world only for world generation, biomes, scattered flora, natural spawning, castles, farms, roads, wild territories, the sea or weather over real terrain, and say why in the doc comment.
2. **Fast game time.** On a test level add `const FAST := true`: the game runs with `--fixed-fps 60`, so game seconds pass as fast as the CPU allows (gecko_climb 34 → 4.4 s). On the full world don't: terrain streams in on threads in real time, and a dragon in fast time outruns it.
3. **Timing.** Time what happens in the game with `game_seconds()`/`game_msec()`, not `Time.get_ticks_msec()`. `wait_seconds()` and `wait_physics_frames()` are game time. Use the wall clock only for loading and frame cost. The runner's timeout (`timeout_seconds()`) and the `wait_for_*` helpers are wall-clock. Outside the game, `tools/run_scenario.sh` and `tools/screenshot.sh` kill a game that runs `timeout_seconds()` + 90 s of wall clock (`SCENARIO_LIMIT=<s>` overrides; `tools/common.sh` `scenario_limit`): a game that wrote a passing result but hangs at quit (once seen: the voxel add-on's worker threads, "Waiting for all tasks to be completed is taking a long time") then still passes, with a `[scenario] HUNG` line, and `tools/check.sh` lists it under "HUNG AT QUIT". `check.sh` gives the unit tests and the multiplayer test 600 s each.
4. **Tags.** Add `const TAGS := [...]`:
   - `smoke`: in the core check. Fast, on a test level, and covering a main system.
   - `visual`: about how things look. Its screenshots matter, and `tools/screenshot.sh --tag visual` runs it.
   - `world`: needs the full world.
   A scenario on a level that is neither smoke nor visual needs no tag.
5. **Data, not pictures.** Assert on numbers and `note()` the measurements. A screenshot costs Claude ~1,500 tokens and gives no exact values. Take shots only in `visual` scenarios.
6. **Short.** No long waits. Set game state with console commands (`DebugConsole.execute`) rather than playing up to it.

## Debugging with the live game

Rather than writing a scenario for each question, start one game and ask it:

```
tools/game.sh start --testlevel
tools/game.sh cmd "spawn deer"
tools/game.sh state 30
tools/game.sh step 120
tools/game.sh stop
```

Claude Code uses the same through the MCP server in `.mcp.json`, and only that way (a PreToolUse hook, `.claude/settings.json` → `tools/mcp/bash_guard.py`, refuses the test scripts and `game.sh` in Claude's Bash and names the MCP tool to use; `--selftest` checks its 28 cases; escape hatch `DRAGONLIFE_BASH_TESTS=1` when the server is not connected): `game_start` with `fast=true` on a test level (paused between calls, fast game time), `game_input` to press keys and turn the camera (`{"press": ["move_forward"], "n": 120, "state": true}`), `game_step` with `until` (`"dragon.is_grounded()"`), `game_state`, `game_cmd`, `game_eval`. The tests too: `run_check` (quick or core check), `run_unit_tests`, `run_scenario`, `wiki_check`, each returning a short summary instead of the whole log. Turn a probe that found something into a scenario (`game_save_scenario` writes one that replays the probe) or a unit test. Multiplayer: `game_start_mp` (a server and clients, real time). Perf and release: `run_perf`, `run_export`.

```
tools/game.sh start --fast -- --start=adult
tools/game.sh input '{"press": ["flap"]}'
tools/game.sh step 600 "dragon.motion.mode == 1"
tools/game.sh input '{"release_all": true, "press": ["move_forward"], "n": 180, "state": 10}'
tools/game.sh stop
```

## Disk

All test output is local and gitignored: `out/` (results, logs, screenshots) and `build/`. `tools/clean.sh` removes it, keeping the timing files and the newest build. `--all` also removes the newest build and `.godot/`.

## Open work

- Test-level content added (`feature/test-level-features`): a pool, a desert patch for fire nests, placed plants and an oak (docs/design/test_level.md); 25 more scenarios moved. Nests of other species (ice, water, earth) would need a zone of their home biome.
