# Survival vitals (Phase 5)

Goal: a dragon has health, food, water, stamina and ability energy. Food and water run down over time (faster when busy); empty food or water hurts; flapping, running and digging cost stamina; an exhausted dragon cannot flap or run. Health at zero kills the dragon (stub: it comes back at the spawn point). Every number is a ratio the world settings can change; creative mode sets the drains and damage to zero.

The server owns all vitals (CLAUDE.md rule 1). Clients only see a copy of their own dragon's vitals (for the HUD and to stop flapping when exhausted).

## Stats

Five stats, each a value between 0 and a maximum (100 for an adult; growth in Phase 8 changes the maximum):

| Stat | Id | Full means | Goes down | Goes up |
|---|---|---|---|---|
| Health | `health` | unhurt | starving, thirst, falls (later: fights) | slowly by itself while fed and watered |
| Food | `food` | not hungry | always, faster when active | eating |
| Water | `water` | not thirsty | always, faster when active and in hot biomes later | drinking |
| Stamina | `stamina` | rested | flapping, running, sprint-swimming, digging (later: attacks) | resting, gliding (slower) |
| Energy | `energy` | ability ready | abilities (Phase 7) | slowly by itself |

Food and water are stored as "how full", so all five bars read the same way (full bar = good). The roadmap's "hunger" and "thirst" are the drains of these two.

### Code

- `Stat` — one value with a maximum; `add()`, `fraction()`, clamped.
- `Vitals` — the five stats plus `dead` and `exhausted`, and the rules: `step(activity, ratios, delta)`, `spend_stamina()`, `damage()`, `eat()`, `drink()`, `reset()`. Plain class, no nodes (rule 4); unit-tested.
- `VitalsDef` numbers live in `DragonDef` (export group "Vitals"), so dragon types can differ (rule 3).
- `VitalsActivity` — what the dragon is doing this tick (resting, walking, running, flapping, flap-sprinting, gliding, swimming, sprint-swimming), worked out from the dragon's movement state: mode, flapping flag and speed. On the server these come from the dragon itself (local player) or from the last reported state (remote players), so the same function covers both.
- `WorldSettings` — the ratios (below). `Vitals.step` takes the effective ratios.

### Numbers (adult, normal difficulty)

Times are real seconds; a game day is 20 minutes.

| Number | Value | Result |
|---|---|---|
| Food drain at rest | 100 / 1800 s | full to empty in 30 min standing still |
| Water drain at rest | 100 / 1200 s | full to empty in 20 min |
| Drain multiplier when walking / running / flapping / swimming | 1.2 / 1.6 / 2.0 / 1.3 | busy dragons get hungry faster |
| Starving or parched damage | 1 health/s each (both empty: 2/s) | about 100 s from full health to death |
| Health regen | 0.5/s while food and water are both above 50 % | full in a little over 3 min |
| Regen costs | each health point regained costs 0.2 food | |
| Stamina cost | running 6/s, sprint-swimming 6/s, flapping 8/s, sprint-flapping 14/s, one bite of digging 2 (≈25 s of steady digging) | ~12 s of steady flapping from full |
| Stamina regen | 20/s on the ground or swimming slowly, 8/s gliding; starts 1 s after the last spending | full in 5 s of rest |
| Low food or water | stamina regen halved while either is empty | |
| Exhausted | stamina reaches 0; ends when it is back to 25 % | cannot flap or run while exhausted |
| Energy regen | 2/s | |
| Eating | 25 food per second from food in reach | a meat chunk (40) takes under 2 s |
| Drinking | 30 water per second with the head at water | |
| Fall damage | landing faster than 14 m/s downward: 4 health per m/s over | a full dive into the ground costs ~16 |

Gliding is free and even recovers stamina slowly: the intended way to travel far is climb (flap) and glide, and to use thermals/swoops later.

## Activity and stamina (task "stamina cost for flying and fighting")

The server charges stamina each tick from `VitalsActivity`. When stamina is empty the dragon is **exhausted**:

- `DragonMotion.flap_allowed = false` (already in Phase 2: it can glide but not take off or climb) and a new `DragonMotion.sprint_allowed = false` (walks instead of running, swims slowly).
- The server sends the vitals (with the exhausted flag) to the owner, whose client sets those two flags on its own dragon.
- **Server check** (`MoveCheck.flap_ok`): once a player has been exhausted for more than 1 s (time for the message to reach the client), a reported state that flaps, or that climbs faster than gliding/swooping can explain, is rejected and the dragon is put back (no velocity). This is the Phase 3 finding "MoveCheck does not check flapping yet".
- Digging costs stamina per bite; a bite is refused ("too tired") when stamina is below the cost.
- Fighting does not exist yet (Phase 6/7). Attacks will call the same `Vitals.spend_stamina()`; the cost goes in their data.

Running is detected by speed (faster than walking speed + 15 %), not by trusting a client flag.

## Eating and drinking (task "drinking, eating placeholder food")

One held action, `eat` (default `F`, rebindable). The client sets `DragonInput.eat`; the dragon's `eating` flag goes to the server with the movement report and to other players (head-down animation), like `digging`.

Each tick a dragon is eating, the server checks what is in reach of its **mouth** (`VitalsRules.mouth()`: front of the chest plus most of the neck, lowered to the ground):

1. a food item within 2.5 m of the mouth: eat from it (food and water values from its `FoodDef`), else
2. water: the ground under the mouth is under water and the mouth is within 3 m above the water surface (standing at the shore, wading or swimming): drink.

All water is drinkable (no salt water yet). Water still comes from the terrain formula, so dug holes below sea level hold no water (Phase 4 finding).

### Placeholder food

Real food (plants, prey, carcasses) is Phase 6. For now:

- `FoodDef` resources in `content/foods/` (`meat`, `berries`): food and water per item, colour and size. Discovered by file name like `DragonDef` (the full `ContentRegistry` is Phase 6).
- `FoodItem` — server-side record: id, food type, position, amount left. A `FoodItems` node (under World) keeps them and draws a small flat-shaded lump for each where there is a screen.
- Spawned only by the debug command `food [type] [count]` (in front of the player's dragon). Saved in `entities.json` (`{"kind": "food", ...}`).
- Replicated to every client without range limits (there are only a few): `item_spawn`, `item_remove`, and all items after `welcome`. Phase 6 replaces this with `Interest`-based entity replication.

## Death and respawn stub

Health 0 → `Vitals.dead`. The server:

- stops the drains, clears exhaustion; the dragon gets no input (it drops to the ground and lies there: the animator rolls the body onto its side);
- after 5 s (or the `respawn` command) moves it to the spawn point with full vitals ("a new egg" in Phase 8; continuing as an offspring in Phase 10).

The dead flag is in `DragonState` (flags bit 3) so other players see the body. The owner's client also gets it with the vitals and ignores its own input while dead.

Built (task 5):

- `Session._update_dead` starts the countdown the first tick a player's vitals are dead (from any cause: drain, fall, `kill`, `hurt`), `respawn_player()` refills the vitals, clears the fall tracker and teleports to `_spawn_point(0)`; a remote owner gets its vitals at once.
- `Dragon` ignores its input while `vitals.dead` (keeps the look direction) and sets `DragonMotion.limp`: in the air it drops with gravity instead of gliding; on the ground it slows to a stop. On a client the owner's vitals copy carries the flag, so the same code runs there.
- `DragonState.dead` (`FLAG_DEAD = 8`): captured from `Dragon.is_dead()`; puppets keep it in `Dragon._puppet_dead`. The server overwrites the flag in a client's move report with its own vitals.
- `DragonAnimator.dead` blends to a pose lying on the left side (`DEAD_ROLL` 1.45 rad, body lowered to the ground, legs stiff, neck and tail flat, wings folded).
- **Fall damage**: `FallTracker` (plain class, one per `NetPlayer`) is fed the dragon's mode and vertical speed each server tick (for remote players: the puppet's interpolated state). When the mode goes from air to ground it reports the fastest fall of the last 6 ticks (`move_and_slide` zeroes the speed on the impact tick). Landing in water never hurts. A server teleport clears it.
- The server does not yet check that a dead remote dragon stays put (a cheating client could walk while dead; there is nothing to gain yet).

The `kill`, `hurt <n>` and `respawn` commands exist for tests. Damage goes through `Vitals.damage(amount, ratios)`, so `damage_taken` (and creative) apply to every source.

## World settings: difficulty ratios and creative mode

`WorldSettings` (plain class), stored in `world.json` `settings` (world format 2; migration adds the defaults to format-1 saves):

| Setting | Default | Multiplies |
|---|---|---|
| `hunger` | 1 | food drain |
| `thirst` | 1 | water drain |
| `stamina_cost` | 1 | stamina spending |
| `damage_taken` | 1 | all damage to players (starving, falls, later fights) |
| `damage_dealt` | 1 | damage players do (Phase 7) |
| `dig_power` | 1 | digging speed (Phase 4) |
| `growth_speed` | 1 | growing up (Phase 8) |
| `pvp` | 1 | damage players' dragons do to each other, on top of `damage_dealt`; 0 = none, and no burning, slowing or pushing either (Phase 9) |
| `creative` | false | see below |

Presets via `difficulty <easy|normal|hard>`: easy = hunger/thirst 0.5, damage_taken 0.5, stamina_cost 0.7; hard = 1.5, 1.5, 1.2 (dealt 0.8). Single settings with `setting <name> <value>`; `settings` lists them. Server only; the change is saved with the world and sent to every client (`world_settings` message, also after `welcome`) because clients need `dig_power` (dig rate) and `creative` (HUD).

**Creative mode** is not special-case code (rule 5): `WorldSettings.effective()` returns the ratios with hunger, thirst, stamina_cost and damage_taken at 0 when `creative` is on. With no drain and no damage the dragon cannot die; `kill` says so. Turning creative on also fills every player's vitals. Health regen stays on.

Built (task 6): `Session.settings` is the only copy of the ratios (`Session.dig_power` is gone); `Session.apply_settings()` replaces them and sends `world_settings` to every client (and to each joining client right after `welcome`). Commands live in `SettingsCommands`. `world.json` `settings` is `WorldSettings.to_dict()`; `SaveMigrations._world_1_to_2` fills in defaults (keeping an old `dig_power`). A player saved while dead comes back at the spawn point with full vitals.

Per-player vitals are saved in `players.json` (players format 2; migration gives format-1 players full vitals), so quitting does not refill a starving dragon.

## Messages (added to Session; protocol version 3)

| Message | Direction | Channel | Content |
|---|---|---|---|
| `vitals` | server → owner | unreliable ordered, 10 per second | 5 values (u8 each, 0–255 of max), flags (dead, exhausted), respawn countdown |
| `world_settings` | server → all | reliable | the settings dictionary |
| `item_spawn` / `item_remove` | server → all | reliable | id, food type, position / id |

The owner learns of exhaustion 0–100 ms + half a round trip late; the server allows 1 s.

## Server terrain (bug found in this phase)

While testing exhaustion in the multiplayer test, the dedicated server refused a bite "area not loaded" right under a player that had flown 30 m. Spike `spikes/two_viewers.gd`: **`VoxelLodTerrain` loads full-detail (editable, collidable) voxels round only one viewer**; with two viewers 200 m or 600 m apart, only one end is loaded. So since Phase 3:

- a dedicated server's move check ("inside the ground") and dig checks only worked near one player (the tests happened to dig near it);
- a host added a viewer for every client to its own terrain, so the host's detailed terrain could follow a client instead of the host's camera.

Fix (decision in DECISIONS.md): the server no longer adds viewers for remote players. Its terrain questions use **`World.terrain_sdf(pos)`**: `TerrainShape.sdf_at` (the GDScript copy of the voxel graph, kept equal by a unit test) with every dug sphere carved out by `EditLog.carve` (ops are only sphere removals). Works anywhere, loaded or not, and costs a few noise samples per call. The multiplayer test now compares the server's computed values with both bots' voxels (within 0.03).

Consequence for later phases: anything the server simulates away from the host's camera (fauna in Phase 6, NPC dragons in Phase 9) has no voxel collision there. It must move on `terrain_sdf` / `height_at`, or a separate multi-viewer `VoxelTerrain` must be added for the server then.

Also fixed on the way: a dragon frozen while terrain loads no longer reports its last wing beat (the server rejected its reports for flapping while exhausted, each correction froze it again: an endless loop); dragons on a screen-less server have physics interpolation off.

## HUD and console

- `Hud` (CanvasLayer, only where there is a screen and a local player): since the RPG HUD branch, one block at the bottom centre: status chips, health, stamina (flashes when exhausted), the action bar with the ability circle, food and water gauges, XP with a level badge; "Creative" tag; a death message with the respawn countdown. See `docs/design/rpg_hud.md`. Reads `Session.local_vitals` (the copy) and `Session.local_status`; does no game logic.
- **On-screen debug console** (known issue from Phase 1–4): `` ` `` (backquote, action `toggle_console`) opens a text line over the game; Enter runs the line through `DebugConsole`, output above. While open, the player controller ignores keys. Needed so play-testers can use `food`, `kill`, `creative`, `difficulty` in a normal run.

## Tests

- Unit: `Stat`, `Vitals` (drain, ratios, starvation, regen, exhaustion hysteresis, death, creative = no change), `FallTracker`, limp `DragonMotion`, dead pose in `DragonAnimator`, `VitalsActivity`, `WorldSettings` (presets, effective ratios, round trip), `MoveCheck.flap_ok`, `DragonState` flag bits, `FoodDef` loading, save migrations (world 1→2, players 1→2).
- Scenarios: `vitals` (drain, ratio changes, drink at the shore, eat spawned meat), `death` (hurt, kill, lying still, respawn after 5 s at the spawn point, fall damage from a dive, starving to death, `respawn`), `save_reload` (difficulty and vitals survive a reload), `stamina` (flap until exhausted, cannot climb, recovers by gliding/landing), `creative` (no drain, `kill` refused, flight forever).
- Multiplayer test: a bot flapping until exhausted keeps getting corrected if it cheats (keeps flapping), honest bot is never corrected; vitals reach the owner; a killed bot is told, the other bot sees the body, it comes back at the spawn point; settings reach late joiners and changes reach everyone.

## Open questions for the owner

- Are the drain times right (food 30 min, water 20 min at rest)? Survival games range from ~10 min to hours.
- Should sea water be drinkable?
- Is `F` a good eat/drink key? (Mouse 1 will be bite/grab in Phase 6; eating might move there.)
- Should gliding recover stamina?
- Is 5 s lying dead right? Is fall damage (a full dive into the ground costs ~16 health) too harsh or too soft?
- Are the easy/hard presets sensible?
