# Progress

## Resume prompt

Paste this after `/clear` to continue:

```
Continue DragonLife. Read docs/PROGRESS.md first. If I have given play-test feedback on Phases 1–4 or on the first half of Phase 5 (vitals, docs/design/vitals.md), apply it first. Then continue Phase 5 (survival vitals): read Phase 5 in docs/ROADMAP.md, docs/design/vitals.md and the Phase 5 "Findings to carry forward" in docs/DECISIONS.md, and do the remaining tasks in order (death and respawn stub, per-save difficulty ratios, creative mode), testing (tools/check.sh) and committing each one. Tell me when to clear the context again.
```

## Current phase

**Phase 5 — Survival vitals: tasks 1–4 of 7 done** (stat system, HUD, eating/drinking, stamina costs). Phases 1–4 are still waiting for the owner's play-test.

## Next task

1. Phase 5 task 5: death and respawn stub. Design is in `docs/design/vitals.md` ("Death and respawn stub"): `Vitals.dead` exists and `Vitals.fall_damage()` is written but not yet called; still to do: respawn after 5 s at the spawn point (`Session`), `respawn`/`kill`/`hurt` commands, dead flag in `DragonState` (bit 8) and the animator (body on its side), fall damage on landing (track the fastest fall over the last few ticks: on the tick of impact `move_and_slide` has already zeroed the vertical speed), the HUD already shows the death message.
2. Task 6: difficulty ratios — `WorldSettings` exists (Session has `settings`; `dig_power` is still a separate `Session.dig_power` and must move into it); save in `world.json` (world format 2 + migration), vitals per player in `players.json` (players format 2 + migration), `settings`/`setting`/`difficulty` commands, `world_settings` message to clients (also after `welcome`; clients need `dig_power` and `creative`).
3. Task 7: creative mode (`WorldSettings.effective()` already zeroes drain and damage; add the `creative` command, fill vitals when turned on, `kill` refused, scenario `creative`).
4. Then Phase 5 docs: play-test checklist, DECISIONS (tasks 5–7), tell the owner to clear.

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

## Last session (2026-11-13, Phase 5 tasks 1–4)

- No play-test feedback had been given for Phases 1–4, so nothing was changed there.
- `docs/design/vitals.md` written. `Stat`, `Vitals`, `VitalsActivity`, `WorldSettings`; vitals numbers in `DragonDef`; the server steps every player's vitals each tick and sends the owner a copy (protocol version 3).
- `Hud` (bars, death message, creative tag, aiming dot) and `ConsoleOverlay` (on-screen debug console, `` ` ``).
- Eating and drinking: `eat` action (F), `FeedRules`, `FoodDef` (`content/foods/meat`, `berries`), `FoodItems` (replicated, saved in `entities.json`), `food` command, head-down animation, eating flag in `DragonState`.
- Stamina: exhausted dragons cannot flap or run (`DragonMotion.sprint_allowed`), bites cost stamina, server rejects flapping/climbing while exhausted (`MoveCheck.flap_ok`, smoothed climb). `flapallowed` command removed (use `setvital stamina 0`).
- **Bug found and fixed:** `VoxelLodTerrain` loads full detail round only one viewer (`spikes/two_viewers.gd`). The server's per-player viewers (Phase 3) did not work for more than one player, and on a host the detailed terrain could follow a client. The server now checks terrain with `World.terrain_sdf` (formula + edit log) and adds no viewers for remote players. Also: frozen dragons no longer report wing beats (caused an endless rejection loop), physics interpolation is off without a screen.
- New scenarios `hud`, `vitals`, `stamina`; multiplayer test checks vitals, eating, honest and cheating exhausted flight, and compares the server's computed terrain with the bots' voxels. 171 unit tests, 17 scenarios and the multiplayer test pass (`tools/check.sh`).

## Known issues / open questions

- No person has played Phase 1 or Phase 2 yet: all feel (speeds, turning, glide, camera) and looks were judged from tests and screenshots only. Jitter cannot be seen in screenshots.
- The HUD shows vitals only, not speed, height or mode (`dragon` in the console shows them).
- Debug commands typed on a client mostly say "server only" (vitals, food, dig); only the host or singleplayer can use them.
- Feet are not pinned to the ground (they slide a little, and the body does not tilt on slopes).
- Only the torso collides: neck, tail and wings pass through cliffs, cave walls and each other. Trees and rocks have no collision at all yet.
- Folded wings are a simple shape (scaled down, membranes do not pleat).
- Dragon size is fixed at adult; growth scaling comes in Phase 8.
- No splash, no underwater look, camera can go under water. Water in dug holes is not swum in (water comes from the terrain formula).
- No landing or take-off animation; landing fast just slides to a stop. No fall damage yet (Phase 5 task 5).
- Worst frame during fast flight is 13–16 ms, over the 8 ms target set in Phase 0 (60 fps still holds). Left for the performance pass.
- Tiny dark specks and thin lines are visible on the terrain in screenshots; cause not found (possibly gaps between mesh cells).
- Caves are lit by ambient light like the outdoors; they should be dark (needs a design choice).
- Biome borders in the colour map are soft (32 m texels); thin beaches can look blurred.
- Networking was only tested with all processes on one machine (no real latency or packet loss), and only headless: nobody has looked at another player's dragon on screen yet.
- Other players are seen about 150 ms + network delay late; dragons do not collide with each other.
- No player names above dragons, no chat, no list of who is online (only the `players` debug command).
- When the server goes away the client quits (no menu yet). A refused client (wrong version or dragon type) also quits.
- The server trusts a client's moves within speed limits; flapping while exhausted is checked, running while exhausted is not.
- A dedicated server loads no voxels at all now (terrain checks are computed). Anything it will simulate itself (fauna, NPC dragons) needs that in mind (DECISIONS, Phase 5 findings).
- Food items are sent to every client regardless of distance (few items; Phase 6 should use `Interest`).
- `tp` from a client is honoured without any permission check.
- `tools/screenshot.sh` opens a real window on the desktop for a while (no Xvfb installed); `flythrough` takes about 80 s.
- Dig key default (`E`) is an assumption; confirm with owner (Phase 4 checklist).
- Aiming (digging, eating) is at the screen centre, now marked by a small dot.
- Water does not flow into dug holes; the water plane can show inside tunnels dug below sea level (y = 0).
- Far terrain (coarse detail) does not show edits until the area has been seen up close in this run.
- Ctrl+C or killing a dedicated server loses up to one minute (autosave); type `quit` in its terminal instead. Quitting the server prints a harmless "Thread object is being destroyed" warning.
- Rock and soil dig the same (no materials or hardness). No sound.
- Dug tunnels are bumpy (overlapping spheres); not yet play-tested whether the dragon gets stuck.
- Saves are by player name; two players with the same name share one saved place.
