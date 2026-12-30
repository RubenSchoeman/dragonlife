# DragonLife

3rd-person multiplayer open-world dragon survival game. You start as an egg, grow up, dig caves, hunt, fight, court, nest and raise offspring. **Performance and gameplay come before visuals.**

## Session protocol (do this every session)

0. **Branches** (see `CONTRIBUTING.md`): never commit to `main` or `staging`. Work on a `feature/<name>` or `fix/<name>` branch made from an up-to-date `staging` (`git switch staging && git pull && git switch -c feature/<name>`), or carry on in the branch the owner names. When the branch's work is done, push it and tell the owner to open a pull request into `staging`.
1. Read `docs/PROGRESS.md` — current phase, next task, known issues.
2. Read the current phase in `docs/ROADMAP.md` and its design note in `docs/design/` (write the note first if the phase is just starting).
3. Do the next task. Keep to one phase per session; do not start a new phase late in a session.
4. Run the tests. After each task: the quick check `tools/check.sh <scenarios>` (unit tests + scenarios of the systems the task touched; add `mp` when networking changed; parts run side by side). That is the default for everyone. After changes to shared code, add the core check `tools/check.sh --tag smoke` (~40 s). **Claude runs every test through the `dragonlife` MCP tools, never the scripts in Bash** (`run_check`, `run_unit_tests`, `run_scenario`, `wiki_check`: short summaries instead of whole logs). A hook (`.claude/settings.json`, `tools/mcp/bash_guard.py`) refuses those scripts in Claude's Bash; if the MCP server is not connected, ask the owner to run `/mcp` (escape hatch: `DRAGONLIFE_BASH_TESTS=1` in front of the command, and say so). People run the scripts as before. To find out how something behaves, probe the live game (`game_start` with `fast=true` on a test level, then `game_input` to press keys, `game_step` with `until`, `game_state`, `game_cmd`, `game_eval`; `tools/game.sh` for people) instead of writing a throwaway scenario or reading code to guess, and read state as JSON rather than screenshots (`docs/design/testing.md`); a probe worth keeping becomes a scenario with `game_save_scenario`; multiplayer behaviour is probed live with `game_start_mp`. **The full `tools/check.sh` is not routine**: not per task, not per pull request, and not automatically at the end of a phase or before `staging` goes into `main`. When Claude judges a full check is needed (see "When to ask for a full check" in `CONTRIBUTING.md`), it says so and why, and runs it only when the owner says yes.
5. Commit on the feature branch (one commit per completed task) and push it.
6. Update `docs/PROGRESS.md` (and tick boxes in `docs/ROADMAP.md`) before ending. Keep PROGRESS short: the current state, open branches and open issues. Play-test checklists go at the top of `docs/PLAYTEST.md`.
   **The docs come with the work, never in a pull request of their own** (owner rule 2026-12-30). A branch's last commit, before its pull request is opened, writes `docs/PROGRESS.md` and `docs/progress_archive.md` as they will read once that pull request is merged: the branch's log goes straight to the top of the archive ("merged into `staging` by PR #N"), PROGRESS says `staging` has the work and lists it under open branches no longer, its known issues are updated, and the resume prompt is the one for after the merge. Open the pull request, then put its number in on the same branch and push. If the pull request changes before it is merged, its branch's docs change with it. Never make a `docs/progress-…` branch just to record that something was merged.

### Context clears (owner request)

The owner clears the Claude context between chunks of work. Claude must say when:

- **Tell the owner to clear** at the end of every phase (or phase part), and earlier if the session has grown long (many large file reads, long test logs, or a context summary has already happened). Do not start a new phase in a used context.
- **Before saying so**, finish the current task, run tests, commit, and update `docs/PROGRESS.md` so nothing lives only in the conversation.
- **Then end the message with** a line "Now is a good time to clear the context (`/clear`)." followed by the resume prompt in a code block for copy-paste. Keep the same prompt up to date under "Resume prompt" in `docs/PROGRESS.md`.
- If it is not yet time to clear, do not mention it.

Only load the design notes for the systems being touched. Record any new decision in `docs/DECISIONS.md`. When a player-facing feature changes, update its page in `docs/wiki/` (player wiki); after content changes run `tools/wiki.sh`.

## Stack

- Engine: Godot 4 — exact version and binary location are pinned in `docs/DECISIONS.md` (set in Phase 0).
- Language: GDScript (typed). Terrain: Zylann `godot_voxel` native add-on, smooth voxels with LOD.
- Tests: GUT (`addons/gut`).
- Platform: Linux first. Windows export in the polish phase.

## Commands

A fresh clone needs `tools/setup.sh` once (downloads the pinned Godot binary and voxel add-on).

| Purpose | Command |
|---|---|
| First-time setup | `tools/setup.sh` (`--templates` also fetches the export templates, 1.3 GB) |
| Unit tests (headless) | `tools/test.sh` (`-gselect=<file>` for one script) · Claude: `run_unit_tests` (`select`) |
| Scenario test (scripted bot, headless) | `tools/run_scenario.sh <name>` → `out/<name>.json`, exit 0 = pass · Claude: `run_scenario` (`brief`) |
| Scenario with real renderer + screenshots | `tools/screenshot.sh <name>` or `--tag visual` → `out/<name>_<label>.png` (opens a window on DISPLAY) · Claude: `run_scenario` `visual=true` |
| Dedicated server (headless) | `tools/server.sh [--port=24555] [--seed=1] [--save=<name>]` (type `quit` + Enter to save and stop) |
| Host / join a game | `tools/run.sh -- --host` / `tools/run.sh -- --connect=<ip>[:port]` |
| Multiplayer test (1 server + 2 bots) | `tools/run_mp_test.sh` · Claude: `run_check` `scenarios=["mp"]` |
| Server performance (1 server + 4 spread bots) | `tools/run_perf_server.sh` → `out/perf_server/perf.json` · Claude: `run_perf` (`bots`) |
| Flat test level (no trees; wall, pillar, roof, steps, ramps) | `tools/run.sh -- --testlevel`; scenarios: `const TEST_LEVEL := true` (docs/design/test_level.md) |
| Cave test level n (only caves: rooms and tunnels sized for each stage) | `tools/run.sh -- --cavelevel[=<n>]`; scenarios: `const CAVE_LEVEL := <n>` (docs/design/cave_level.md) |
| Run the game / open editor | `tools/run.sh` (start menu) or `tools/run.sh -- --seed=<n>` etc. to skip it (saves to `user://saves/seed<n>`; `-- --save=<name>`, `-- --nosave`) / `tools/run.sh --editor` |
| Everything headless (unit tests + all scenarios + mp test + export; only when asked for, see protocol step 4) | `tools/check.sh` (`-j N` games at once, default 8; times each part → `out/check_times.csv`; logs `out/run/<part>.log`) |
| Quick check after a task (unit tests + named scenarios) | `tools/check.sh xp upgrade [mp]` · Claude: `run_check` `scenarios=[...]` |
| Core check (tagged `smoke`, ~40 s) | `tools/check.sh --tag smoke` · Claude: `run_check` `tag="smoke"` |
| Free disk (out/, old builds; `--all` also .godot/) | `tools/clean.sh` |
| Refresh the player wiki's tables from `content/` | `tools/wiki.sh` (`--check`: exit 1 if out of date · Claude: `wiki_check`) |
| Release builds (Linux + Windows) + smoke test | `tools/export.sh` → `build/<version>/` (`--smoke-only`, `--no-smoke`; in check.sh as `export`) · Claude: `run_export` |
| Live game for probing (bridge, docs/design/test_bridge.md) | `tools/game.sh start [--testlevel\|--cavelevel=<n>\|--seed=<n>] [--windowed] [--fast\|--lockstep] [--server[=<net port>]\|--connect=<net port>] [--port=<p>] [-- --start=adult]` (background, headless, no save; waits until ready; `--fast`: paused between requests, fast game time, test levels; `--server`/`--connect`: live multiplayer in real time, one `--port` each; `stop-all`) |
| Talk to the live game (one JSON line each) | `tools/game.sh cmd "<console line>"`, `state [radius]`, `step <n> [until-expr]`, `input '{"press": ["move_forward"], "n": 60}'`, `eval "<expr>"`, `shot [w h]` (windowed), `log`, `stop` |
| The same as MCP tools for Claude | `tools/mcp/dragonlife_mcp.py` (in `.mcp.json`): `game_start`, `game_start_mp` (a server + clients), `game_cmd`, `game_state`, `game_step`, `game_input`, `game_eval`, `game_shot`, `game_log`, `game_stop` (`all`), `game_save_scenario` (the probe so far as a scenario), `run_scenario` (`visual`), `run_unit_tests` (`reimport`), `run_check`, `run_perf`, `run_export`, `wiki_check`; Claude's Bash may not run the test, perf or export scripts (`tools/mcp/bash_guard.py --selftest`) |

After adding a new `class_name` script, run with `REIMPORT=1` once (e.g. `REIMPORT=1 tools/test.sh`; Claude: `run_unit_tests` `reimport=true`) so Godot rebuilds its class cache.

Scenarios live in `tests/scenarios/<name>.gd` and extend `Scenario` (`src/testing/scenario.gd`): override `run()`, use `check()`, `note()`, `wait_frames()`, `screenshot()`. `dragon()` gives the player's dragon to drive by writing its `input`; `camera()` switches to the free-fly debug camera. **Test levels first (owner rule 2026-12-29: scenarios take too long).** Whenever a scenario can run on a test level, it must: the flat test level (`const TEST_LEVEL := true`: no trees, quick to load) or a cave level (`const CAVE_LEVEL := <n>`), leaving `wants_fauna()`, `wants_farms()`, `wants_mother()`, `wants_wild()` off (their default) unless the scenario needs them. Load the full world only when the scenario truly needs it (world generation, biomes, flora, fauna spawning, castles, farms, weather over real terrain) and say why in the scenario's doc comment. On a test level add `const FAST := true` (fast game time; time game events with `game_seconds()`/`game_msec()`, not `Time.get_ticks_msec()`), and tag it: `const TAGS := ["smoke"|"visual"|"world"]`. Keep scenarios short: no long waits; screenshots only in `visual` scenarios; assert on data. Details: `docs/design/testing.md`. When you touch an old scenario that loads the full world without needing it, move it to a test level.

## Architecture rules

1. **Server-authoritative.** All gameplay state (vitals, AI, combat, terrain edits, growth, saves) lives on the server. Clients send input and render. Singleplayer runs a local in-process server — there is only one code path. Only the player's own movement is client-predicted (server sanity-checks it).
2. **Terrain is deterministic from the seed.** Peers generate terrain locally; only edit operations are networked and saved. Never send raw generated voxel data.
3. **Data-driven content.** Dragon types, abilities, foods, fauna, flora, biomes, nest requirements and upgrades are `Resource` files under `content/`, discovered by the `ContentRegistry` autoload. Adding content must not require core code changes. See `docs/ADDING_CONTENT.md`.
4. **Logic separate from nodes.** Game rules (drain, growth, damage, nest suitability, XP) are plain classes with no scene-tree dependency so they can be unit-tested headless. Nodes are thin wrappers.
5. **Everything tunable is a ratio.** Difficulty and creative mode work through multipliers on the stat system, never through special-case code.
6. **Inputs go through InputMap actions**, never hard-coded keys (keys are rebindable).
7. **Saves are versioned**; changing a save format requires a migration function.
8. **Art is generated in code** (procedural meshes and animation), flat-shaded low-poly. No external art dependencies without asking.

## Conventions

- Typed GDScript, `snake_case` files, `PascalCase` class names, one class per file.
- Every rule class gets a unit test in `tests/unit/`. Every player-facing feature gets a scenario in `tests/scenarios/`.
- Debug console commands are added alongside features so scenarios and play-testers can reach any game state quickly.
- Scratch/spike code lives in `spikes/` and is never imported by `src/`.

## Layout

```
src/      core, net, world, dragon, vitals, combat, abilities, ai, life, progression, ui
content/  dragons, abilities, foods, fauna, flora, biomes, upgrades
tests/    unit, integration, scenarios
tools/    shell scripts for running and testing
docs/     ROADMAP, PROGRESS (current state only), PLAYTEST (play-test checklists), progress_archive (history),
          DECISIONS, ADDING_CONTENT, design/<system>.md, wiki/ (player wiki)
```
