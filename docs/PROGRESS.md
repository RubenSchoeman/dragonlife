# Progress

## Resume prompt

Paste this after `/clear` to continue:

```
Continue DragonLife. Read docs/PROGRESS.md first. If I have given play-test feedback on Phase 1 (world, docs/design/world.md), Phase 2 (dragon controller, docs/design/dragon.md), Phase 3 (networking, docs/design/networking.md) or Phase 4 (digging and saves, docs/design/digging.md), apply it first. Then start Phase 5 (survival vitals): read Phase 5 in docs/ROADMAP.md and the "Findings to carry forward" lists in docs/DECISIONS.md, write docs/design/vitals.md first, then work through the Phase 5 tasks in order, testing (tools/check.sh) and committing each one. Tell me when to clear the context again.
```

## Current phase

**Phase 4 — Digging and terrain persistence: all tasks done, waiting for the owner's play-test.** Phases 1, 2 and 3 are also still waiting for their play-tests. Next is Phase 5 (survival vitals), not started.

## Next task

1. Owner play-tests Phases 1–4 (checklists below) and gives feedback.
2. Apply feedback. Digging numbers are `dig_radius`, `dig_rate`, `dig_reach` in `DragonDef` (`content/dragons/fire.tres` can override them) and `BITE_DEPTH` in `src/dragon/dig_rules.gd`.
3. Start Phase 5: write `docs/design/vitals.md`. Stamina must also be checked by `MoveCheck` (flapping) and could cost per bite; `dig_power` and other ratios become per-save difficulty settings (`WorldSave.settings`).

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

## Last session (2026-11-13, Phase 4)

- No play-test feedback had been given for Phases 1–3, so nothing was changed there.
- `docs/design/digging.md` written; decisions in `DECISIONS.md`. Spike `spikes/dig_persist.gd` showed edits are lost on unload without a voxel stream.
- Digging: `DigOp`, `EditLog`, `TerrainEdits` (pending ops applied near viewers), `DigRules`; `dig` input action (E); `Session.try_dig` validates bites; `dig`/`edits` commands.
- Replication: `terrain_edit` (live) and `edit_log` (after `welcome`); protocol version 2.
- Feedback: `DigDebris` bursts, claw-raking animation (`DragonState` digging flag), rock colour in dug walls.
- Saves: `WorldSave`, `SaveMigrations`, `--save`/`--nosave`, autosave every minute, save on quit, `save`/`saveinfo` commands, `ServerConsole` (stdin) on dedicated servers.
- Flora over dug holes is hidden. Scenario runner no longer hangs on a script that does not compile.
- New scenarios `dig`, `save_reload`; multiplayer test extended (edits before join, live edits, refused bite). 135 unit tests, 13 scenarios and the multiplayer test pass (`tools/check.sh`, about 5 minutes).

## Known issues / open questions

- No person has played Phase 1 or Phase 2 yet: all feel (speeds, turning, glide, camera) and looks were judged from tests and screenshots only. Jitter cannot be seen in screenshots.
- No on-screen HUD or console: the player cannot see speed, height or mode, and cannot type debug commands in a normal run. Add the console overlay with the first HUD (Phase 5), or earlier if play-testing needs it.
- Feet are not pinned to the ground (they slide a little, and the body does not tilt on slopes).
- Only the torso collides: neck, tail and wings pass through cliffs, cave walls and each other. Trees and rocks have no collision at all yet.
- Folded wings are a simple shape (scaled down, membranes do not pleat).
- Dragon size is fixed at adult; growth scaling comes in Phase 8.
- No splash, no underwater look, camera can go under water. Water in dug holes is not swum in (water comes from the terrain formula).
- No landing or take-off animation; landing fast just slides to a stop. No fall damage (vitals are Phase 5).
- Worst frame during fast flight is 13–16 ms, over the 8 ms target set in Phase 0 (60 fps still holds). Left for the performance pass.
- Tiny dark specks and thin lines are visible on the terrain in screenshots; cause not found (possibly gaps between mesh cells).
- Caves are lit by ambient light like the outdoors; they should be dark (needs a design choice).
- Biome borders in the colour map are soft (32 m texels); thin beaches can look blurred.
- Networking was only tested with all processes on one machine (no real latency or packet loss), and only headless: nobody has looked at another player's dragon on screen yet.
- Other players are seen about 150 ms + network delay late; dragons do not collide with each other.
- No player names above dragons, no chat, no list of who is online (only the `players` debug command).
- When the server goes away the client quits (no menu yet). A refused client (wrong version or dragon type) also quits.
- The server trusts a client's moves within speed limits; flapping without stamina is not checked yet (Phase 5).
- `tp` from a client is honoured without any permission check.
- `tools/screenshot.sh` opens a real window on the desktop for a while (no Xvfb installed); `flythrough` takes about 80 s.
- Dig key default (`E`) is an assumption; confirm with owner (Phase 4 checklist).
- No crosshair: digging aims at the screen centre, which the player has to guess.
- Water does not flow into dug holes; the water plane can show inside tunnels dug below sea level (y = 0).
- Far terrain (coarse detail) does not show edits until the area has been seen up close in this run.
- Ctrl+C or killing a dedicated server loses up to one minute (autosave); type `quit` in its terminal instead. Quitting the server prints a harmless "Thread object is being destroyed" warning.
- Rock and soil dig the same (no materials or hardness). No sound.
- Dug tunnels are bumpy (overlapping spheres); not yet play-tested whether the dragon gets stuck.
- Saves are by player name; two players with the same name share one saved place.
