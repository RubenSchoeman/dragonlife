# Progress

## Resume prompt

Paste this after `/clear` to continue:

```
Continue DragonLife. First check the new dragonlife MCP tools from feature/mcp-gaps inside Claude Code: the tool list must have game_start_mp, game_save_scenario, run_perf and run_export (if not, ask the owner to restart Claude Code). Then game_start_mp clients=2 args=["--start=adult"]; game_input port=24611 press=["move_forward"] n=120; game_state port=24610 (players lists Bot1 and Bot2, Bot1 moved); game_stop all=true; game_start fast=true args=["--start=adult"]; game_input press=["flap"]; game_step n=600 until="dragon.motion.mode == 1"; game_save_scenario name="probe_check" checks=["dragon != null"]; game_stop; run_scenario name="probe_check" brief=true (passes); delete tests/scenarios/probe_check.gd. Fix anything that fails on that branch. Then read docs/PROGRESS.md and ask the owner what comes next: Phase 32 (trade), the engine-side slow frames as meshes arrive, or nest_build off the full world. Tell me when to clear the context again.
```

## Where things stand (2026-12-30)

- **`staging`** has everything up to the testing overhaul and the MCP tools (PRs #27–#30). Phases 1–31 are done (docs/ROADMAP.md); several side branches are merged but not yet play-tested by the owner (checklists in `docs/PLAYTEST.md`).
- **Open branches:** `feature/mcp-gaps` (below; pushed, pull request into `staging` to open). `feature/mcp-tools` was merged by PR #30 (log in `docs/progress_archive.md`).
- **Next (owner's pick):** Phase 32 (trade, docs/design/economy.md), the engine-side slow frames as meshes arrive, or `nest_build` off the full world (forest/plains ground near the test level's spawn).
- **How Claude tests:** only through the `dragonlife` MCP tools (CLAUDE.md step 4); a hook refuses the test, perf and export scripts in Claude's Bash. The PR #30 tools work inside Claude Code (checked 2026-12-30); the `feature/mcp-gaps` ones (`game_start_mp`, `game_save_scenario`, `run_perf`, `run_export`) were tested over JSON-RPC only so far.
- **MCP gaps left:** `game_shot` only in real time; an hour-long full check in one MCP call is untested.
- **History:** finished branch logs, phase notes and old session notes are in `docs/progress_archive.md` (newest first); play-test checklists in `docs/PLAYTEST.md`.

## Branch `feature/mcp-gaps` (2026-12-30, from `staging`, owner's pick: the remaining MCP gaps)

The MCP tools of PR #30 were first checked inside Claude Code this session (all present; smoke green, the walk/flap probe as in the resume prompt, `test_bridge_request` 10/10, wiki up to date). Decisions: docs/DECISIONS.md, "MCP gaps closed"; how: docs/design/test_bridge.md.

- [x] Live multiplayer probing: `tools/game.sh start --server[=<net port>]` / `--connect=<net port>`, `stop-all`; `ping` says `role` and a dedicated server is `ready` once its world exists; `state` lists `players`. MCP `game_start_mp` (server 24610 + clients Bot1.. 24611..), `game_start` `role`/`net_port`, `game_stop all`. Probed: server + 2 ice clients on the test level, Bot1 walked from its client, the server saw it move; fast with a client and saving a client's probe are refused.
- [x] Probe to scenario: the bridge client journals cmd/input/step/eval in `out/game/<port>.probe.jsonl`; `game_save_scenario` (`tools/mcp/probe_scenario.py`, `--selftest`) writes a `ProbeScenario` (`src/testing/probe_scenario.gd`). Kept one as `probe_replay` (smoke tag): passes, 6 checks.
- [x] `run_perf` (2 bots: pass, server 104 ms/s) and `run_export` (`smoke_only` on build 0.13.0: pass); the Bash guard refuses `run_perf_server.sh` and `export.sh` (28 cases).
- Unit tests 1600 green (reimport for the new class). The new tools were tested over JSON-RPC against the new server; **they reach Claude Code after `/mcp` reconnects or a restart.** Still open: `game_shot` only in real time; an hour-long full check in one `run_check` call is untested.

## Open issues from the owner's play-test (2026-12-29)

Owner: "when running or trying to fly uphill the dragon sometimes spin around 180 for a moment once every few steps. We also have to check the performance. There is a lot of stuttering in the game at the moment. We also have to make the dragon movement animation in the air with a mouse more smooth. The animation jitters when turning slow with a mouse."
- [x] **180° spin uphill:** fixed on `fix/movement-smoothness`. Cause: on rough hillsides each steep bump (a smoothed rock face steeper than 55°) counted as a climbing wall; the running or flying dragon grabbed it, its yaw snapped to face into it and the climb pose stood it up the face, then it let go: a spin every few steps. Now a face with a floor just over it, at most 0.75 × leg length out of the slope under the feet, is a step: it hops up (walking) or flies on (flying), keeping its heading (`DragonClimb.step_height`/`is_step`/`step_speed`, `Dragon._ledge_over`). Test: rocky 40° hill `hill_40` on the test level, scenario `uphill_heading` (failed before the fix: 110–118 ticks clinging, stuck).
- [x] **Stuttering:** profiled (perf_full with a new hitch list, flythrough, motion_smoothness on the test level with vsync on, run_perf_server). The worst: building terrain collision for the second detail level, 57–170 frames over 16.6 ms in a 60 s flythrough (a regression since the Phase 13 pass). Collision is now on the finest level only (bodies never stood on the other), and the crosshair finds far terrain by its SDF (`AimRules.terrain_hit`): 13–24 frames over 16.6 ms. Numbers in docs/DECISIONS.md. Not fixed: the remaining engine-side slow frames as meshes arrive.
- [x] **Air turn jitter with the mouse:** fixed. A slow mouse moves the look by 0–3 counts a tick; the flight heading snapped to it each tick, so the turn rate driving the bank and tail jumped. A player's flight heading now eases toward the look (`AIR_TURN_EASE` 8/s). `air_turn_smooth` (test level, real renderer): bank step per frame 0.0128 → 0.0026 rad, heading-rate jitter 8× smaller.
Worked on branch `fix/movement-smoothness` (pushed; pull request into `staging` to open). The owner should play-test all three in the real world.
- [x] **Test levels first (owner rule 2026-12-29):** new and touched scenarios run on a test level when they can (CLAUDE.md). The pass moving the rest was done on branches `feature/test-overhaul` and `feature/test-level-more` (128 of 152 on a test level by 2026-12-30; what is left is under "Branch `feature/test-level-more`").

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
