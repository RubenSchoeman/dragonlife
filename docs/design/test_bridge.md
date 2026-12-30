# Live-game test bridge (`feature/test-bridge`, 2026-12-29)

Claude probed the game by writing a scenario per question: a new file, a
whole game start (load, terrain), one answer, quit. The bridge lets Claude
(or a person, or a script) start **one** game and keep asking it things:
run console commands, read its state as JSON, let time pass, look again.
The scenario suite (`tools/check.sh`, one process per scenario) is not
changed by this: scenarios stay the regression tests; the bridge is for
exploring and debugging.

## Pieces

| Piece | What |
|---|---|
| `TestBridge` autoload (`src/testing/test_bridge.gd`) | Inert unless the game has `-- --bridge[=port]` (default 24600). A `TCPServer` on **127.0.0.1 only**, polled in `_process` (`PROCESS_MODE_ALWAYS`, so it answers while paused): all work runs on the main thread, as the debug console's does |
| `BridgeRequest` (`src/testing/bridge_request.gd`) | Parses and checks one request line, fills defaults, makes the reply line (unit-tested) |
| `StateDump` (`src/testing/state_dump.gd`) | The `state` answer as plain data (unit-tested piece by piece) |
| `BridgeLog` (`src/testing/bridge_log.gd`) | A `Logger` (`OS.add_logger`) keeping printed lines and errors for `log` (mutex: Godot logs from any thread) |
| `tools/game.sh` | Starts the game in the background and waits until it is ready; sends one request per call and prints the reply |
| `tools/mcp/game_bridge.py` | The client (Python standard library), used by `game.sh` and the MCP server |
| `tools/mcp/dragonlife_mcp.py` | An MCP stdio server (JSON-RPC 2.0) with the same operations as tools, registered in `.mcp.json` |

## Protocol

One JSON object per line each way. Request `{"id": <any>, "op": "<op>", ...}`;
reply `{"id": <same>, "ok": true, "result": ...}` or
`{"id": ..., "ok": false, "error": "..."}`. Requests on one connection are
answered in order (a `step` holds the ones after it). Whole-number ids come
back as integers.

| Op | Arguments | Result |
|---|---|---|
| `ping` | | `{ready, game, headless, debug, port, physics_frame}`; `ready` = the local player's body is in loaded terrain |
| `cmd` | `line` | The console's answer (`DebugConsole.execute`), a string |
| `state` | `radius` (m, default 60, max 2000) | `tick`, `physics_frame`, `paused`, `server`, `clock` {day, hour, seconds, night, speed}, `player` {kind, type, stage, age_days, ability, pos, heading, grounded, climbing, flying, swimming, resting, asleep, digging, eating, xp, level, motion {mode, vel, speed, yaw, flapping, mantling}, cooldowns {slot: seconds left}}, `vitals` {health/food/water/stamina/energy: [value, max], dead, asleep, exhausted}, `nearby` [other bodies, NPC dragons and animals within `radius`, nearest first, at most 40: {kind, id, type, pos, dist, ...}] |
| `step` | `n` (1–36000, default 1), `until` (Expression), `state` (true or a radius) | Answers after `n` physics ticks have run, or as soon as `until` (inputs as `eval`, checked after each tick) is true: `{physics_frames, tick, ticks[, until_met][, state]}` |
| `input` | `press`, `release` (InputMap action names), `release_all`, `look` [yaw, pitch rad, pitch 0 = level], `n` (ticks to hold the pressed keys, 0 = until released), `state` | Presses keys as a player would (`Input.action_press`; the PlayerController reads them, for a dragon or a human) and turns the camera; with `n` it runs those ticks, then lets go: `{held[, physics_frames, tick, ticks][, state]}`. An unknown action is an error |
| `eval` | `expr` | A Godot `Expression` with inputs `main`, `session`, `world`, `dragon`, `body`, `tree`; **debug builds only** (release: error). Objects come back as their string form |
| `shot` | `w`, `h` (default 640×360) | Waits for a drawn frame, saves it scaled to `out/bridge/shot_<port>_<n>.png`: `{path, w, h}`. Headless: an error |
| `log` | | `{lines, dropped}`: printed lines and errors since the last `log` (the newest 2000 are kept) |
| `quit` | | Answers, then quits the game (as the console's `quit`) |

Vectors are `[x, y, z]` rounded to centimetres; numbers are rounded to keep
the JSON short (a `state` is ≈ 300–800 tokens, against ≈ 1,500 for a
screenshot that says less).

## Using it

```
tools/game.sh start --testlevel -- --start=adult   # headless, never saves; prints the ping
tools/game.sh cmd "tp 0 20 -20"
tools/game.sh state
tools/game.sh step 60
tools/game.sh eval "dragon.motion.velocity.length()"
tools/game.sh log
tools/game.sh stop
```

`start` takes `--testlevel` (default), `--cavelevel=<n>` or `--seed=<n>`
(the full world), `--windowed` (the real renderer, needed for `shot`) and
`--port=<p>` (several games at once); game arguments go after `--`. A new
game starts at the game's default stage (an egg) unless `-- --start=<stage>`
is given. Without `--port`, later calls use the last started port. The game's
output is in `out/game/<port>.log`.

Through MCP (Claude Code reads `.mcp.json` in the project): `game_start`
(`fast`, `lockstep`), `game_cmd`, `game_state`, `game_step` (`until`,
`state`), `game_input`, `game_eval`, `game_shot` (image content),
`game_log`, `game_stop`, `run_scenario` (runs `tools/run_scenario.sh <name>`
and returns `out/<name>.json` plus the exit code), `run_unit_tests`,
`run_check` and `wiki_check` (below).

## Lockstep and fast time (`feature/mcp-tools`, 2026-12-30)

`tools/game.sh start --lockstep` (`-- --lockstep`): once the game is ready it
stands paused (`SceneTree.paused`) between requests and runs only for a
`step` or an `input` with `n`, so nothing happens between two calls.
`--fast` adds `--fixed-fps 60` (as a FAST scenario): game time then runs as
fast as the CPU allows during a step (120 ticks: 0.12 s against 2.0 s in
real time) without racing on while idle. Without lockstep a fast game ran
whole game days unasked and the dragon starved within two minutes. While
paused the frame rate is capped at 60 (`IDLE_FPS`) so it does not spin.
Fast time is for test and cave levels: the full world streams terrain in
real time (`game_start` refuses `fast` with `seed=`).

Keys: a bridge game counts the mouse as captured, so `bite` and `claw`
work headless (`PlayerController`, `TestBridge.is_active()`). Writing
`dragon.input` through `eval` does nothing: the PlayerController rewrites
it every tick; use `input`.

## MCP tools beyond the bridge

`run_unit_tests` (`select`: one script pattern) returns the passing and
failing counts and only the failing tests' lines and script errors.
`run_check` (`scenarios`, `tag`, `jobs`) runs `tools/check.sh` and returns
its summary lines (each part's PASS/FAIL, FLAKY, HUNG, FAILED, the total);
the full check needs `full=true`, given only when the owner asked for one.
`run_scenario` takes `brief=true` for just passed, failures and exit code.
`wiki_check` runs `tools/wiki.sh --check`. Changes to the MCP server reach
Claude Code after it reconnects the server (`/mcp`) or restarts.

## Limits

- Without `--fast`, physics runs in real time (60 ticks a second); `step 600` takes 10 s.
- Only this machine can connect (127.0.0.1); there is no authentication.
  The bridge only exists when `--bridge` is given, so normal play and
  release builds without it are unaffected; `eval` refuses in release builds.
- One game per port; `game.sh start` refuses a port whose game still runs.
