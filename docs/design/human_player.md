# Play as a human (Phase 22)

Goal (owner request, 2026-11-16; umbrella note `docs/design/castles.md`, decision 12): a player can start as a human instead of a dragon, fight with different weapons, ride tame horses, and play against friends who are dragons.

Phase 22 runs over several sessions, in parts. Each part is one task and one commit, and leaves every dragon scenario green.

| Part | What | Task |
|---|---|---|
| A | Body refactor: a player holds a body (`Dragon` or, from Part B, `HumanBody`); no gameplay change | 1 |
| B | The human player: walk, run, jump, swim, stamina; camera and controls; start menu "Play as"; respawn at a friendly castle; save migration | 2 |
| C | Weapons as data: sword, spear, bow, crossbow; swing, block, draw; weapon switch | 3 |
| D | Riding: mount and dismount tame horses; mounted weapons | 4 |
| E | Humans vs dragons in multiplayer; balance; wiki | 5 |

## What is reused

- **Humans as creatures (Phases 16–19).** `HumanDef` looks (helmet, mail, plate, colours), `BipedPose` and the biped mesh in `CreatureMeshBuilder` draw the human player too. A player human is *not* a fauna creature: it is moved by its owner's machine like a dragon (client-predicted, server-checked), so it lives in the player stack, not in `FaunaSim`.
- **The player stack.** `NetPlayer`, `MoveCheck`, `DragonState` snapshots and move reports, `StateBuffer` puppets, `Interest`, `Vitals`, `Experience`, the HUD. Part A makes these talk to a body instead of a `Dragon`.
- **Missiles (Phase 17).** Bows and crossbows shoot `AbilityDef` missiles (`shooter` `human`) through `AbilityService.fire_from`.
- **Horses (Phase 18).** `MountRules` and `Creature.mount_id` for riding; a tame horse is a fauna creature.

## Part A: the body (task 1)

The player is a `Dragon` in ~36 files today (`player.dragon` ~200 times, `session.local_dragon` ~95). Part A puts one seam in, so Part B can add `HumanBody` beside `Dragon` without touching every dragon system again.

### `PlayerBody`

`PlayerBody` (`src/net/player_body.gd`, `extends CharacterBody3D`) is what a player plays and what the network moves. `Dragon extends PlayerBody`. It holds what every networked body has, moved up from `Dragon`:

- `world`, `vitals`, `net_id`, `owner_peer`, `player_name`, `simulated`, `net_buffer`.

And the calls the session, network, combat and HUD make (virtual; `Dragon` overrides each; the base does nothing or returns a neutral value):

| Call | What | Dragon |
|---|---|---|
| `body_kind()` | `&"dragon"` / `&"human"` | `&"dragon"` |
| `capture_state(id)` | its `DragonState` for snapshots and move reports | `DragonState.capture` |
| `apply_state(s, delta)` | a puppet shows a received state | `s.apply_to_puppet` |
| `apply_correction(s)` | its owner is put back by the server | teleport, mode, velocity, no flap |
| `teleport(pos, yaw)`, `heading()` | place it; its yaw | as before; `motion.yaw` |
| `is_dead()` | dead (puppets: from the state) | as before |
| `fastest_speed()` | top speed for `MoveCheck` | `MoveCheck.fastest_speed(def)` |
| `buried_point(at)` | the point that must not be inside the ground, for a body at `at` | body centre (`leg_length + body_radius` up) |
| `move_refusal(exhausted_s, from, to, climb)` | body-specific reason to refuse a reported move ("" = fine) | "flapping while exhausted" (`MoveCheck.flap_ok`) |
| `target_record()` | what animals and humans sense of it (`FaunaSim` `dragons` entry) | id, position, length, egg, centre, velocity |
| `hit_centre()`, `body_size()` | where blood and hit sounds come from; 1 = an adult dragon | `CombatRules.dragon_centre`, `size()` |

`DragonState` stays the one state record for every body: position, velocity, yaw, look, mode and flags fit a human too (mode `GROUND`/`WATER`/`AIR` for a jump; `biting` reads as a weapon swing). It keeps its name in Part A; the spawn message says which kind of body a state belongs to.

### Who holds what

- `NetPlayer.body: PlayerBody`; `NetPlayer.dragon` is a read-only `body as Dragon` (null for a human). `NetPlayer.new(peer, name, body)`; `move_check = MoveCheck.for_body(body)`.
- `Session.bodies`: net id → every networked `PlayerBody`. `Session.dragons` stays the `Dragon` subset (NPC dragons and dragon players), so the ~40 places that look for dragons are unchanged. `_add_body` / `_remove_body` keep both maps.
- `Session.local_body`; `Session.local_dragon` is `local_body as Dragon`. Signal `local_body_ready(body)` (Main: a dragon gets the dragon camera, controller and HUD; Part B adds the human's).

### What goes through the body (Part A)

- **Spawn.** `_add_player` makes the body (still a dragon). Joining, leaving and despawning use `bodies`. The spawn RPC is chosen by `body_kind()` (only `spawn_dragon` exists in Part A).
- **Snapshot.** `_send_snapshots` packs `capture_state` of every body; `_update_puppets` and `snapshot` push to and sample `net_buffer` of any body; the client reports `local_body.capture_state`.
- **Move check.** `report_move` reads `player.body`: `MoveCheck.move_ok` with `fastest_speed`, `buried_point`, `move_refusal`. `_correct` and `correct` use `apply_state` / `apply_correction`.
- **Listeners and interest.** Sound cues, blood, entity and fauna interest, garrison spawning range and raid "player near" read `player.body.global_position` / `simulated`.
- **Combat targets.** `FaunaService` builds the animals' and humans' target list from `body.target_record()`; hit cues read `hit_centre()` and `body_size()`.
- **HUD.** Bars and death text read `session.local_vitals()` (the local body's vitals); egg, home marker, prey and XP lines are drawn only for a dragon.
- **Dragon-only systems** (growth, feeding, digging, abilities, courtship, nests, brood, mates, upgrades, XP, saves of the player record) keep `player.dragon`; loops over all players skip a player whose `dragon` is null. Part B decides what each means for a human.

No gameplay, protocol or save change: `PROTOCOL_VERSION` and save formats stay.

## Part B: the human player (task 2)

Detailed 2026-11-19. A player may start as a human: a soldier on foot who walks, runs, jumps and swims, gets tired, hungry and thirsty, and starts (and comes back) at a castle. No weapons yet (Part C): the attack keys do nothing.

### Numbers as data: `BodyDef`

- `BodyDef` (`src/vitals/body_def.gd`, `extends Resource`): `id`, `display_name` and everything `Vitals` and `VitalsActivity` read — the "Vitals" group of `DragonDef` moves here unchanged (maximums, drains, regen, stamina costs, eat and drink rates, fall speeds). New: `swim_stamina` (stamina per second swimming at normal speed; 0 for dragons, so nothing changes for them). A virtual `safe_forward_speed()` is the forward speed a landing may carry without hurting (`Vitals.impact_speed`): a dragon's `glide_speed`, a human's run speed.
- `DragonDef extends BodyDef`; content files do not change (the property names stay).
- `HumanPlayerDef extends BodyDef` (`src/humans/human_player_def.gd`), a new content kind `players` (`content/players/human.tres`): `look` (a `HumanDef` id whose body and colours are drawn: `footman`), `height` 1.75, `radius` 0.3, `walk_speed` 1.6, `run_speed` 5.5, `ground_accel` 20, `turn_rate` 10, `gravity` 20, `jump_speed` 5 (about 0.6 m), `jump_stamina` 6, `swim_speed` 1.4, `swim_sprint_speed` 2.4, `swim_accel` 4, `float_depth` 1.4 (head out of water), `max_fall_speed` 45. Vitals: health 60, stamina 100 (run 8/s, swim 2/s, swim sprint 10/s, regen 15/s after 1 s), food and water like a dragon's, energy 0 (no ability bar: the HUD hides it), fall damage from 9 m/s, death at 18 m/s.

### Body and movement

- `HumanMotion` (`src/humans/human_motion.gd`, plain rules): `step(input, on_floor, submersion, delta)` with `DragonMode` modes `GROUND`, `AIR` (jumping and falling) and `SWIM`. Move keys walk where the camera looks; sprint runs; the body turns to face the way it moves. Jump (`flap`) on the ground and not exhausted. In water deeper than `float_depth` it swims at the surface; `descend` dives, `flap` comes up; it walks out where the ground rises. `sprint_allowed` false (exhausted) walks.
- `PlayerBody` gains what both bodies share: `input: DragonInput`, `is_terrain_ready()` (with `waiting_ticks`), `submersion()`, `mouth()` (where food and water are taken).
- `HumanBody extends PlayerBody` (`src/humans/human_body.gd`): an upright capsule (`radius`, `height`), `HumanMotion`, `HumanPlayerDef`. With a screen it draws a `CreatureView` of its `look` (attached: no position of its own; fed a `CreatureState` each frame for the walk, the swim and lying dead). Body calls: `capture_state` / `apply_state` fill the same `DragonState` (mode, velocity, yaw, look, dead; `flapping` = a jump), `fastest_speed` = run or swim sprint plus `max_fall_speed`, `buried_point` = half its height up, `move_refusal` "" (no flight to refuse), `target_record` adds `"human": true` (length 0.5), `hit_centre` 1 m up, `body_size` 0.3.
- Vitals: `Session._update_vitals` runs a human's vitals with `VitalsActivity.of_human` (rest, walk, run, swim, swim sprint; a jump costs `jump_stamina` once, charged by the server when it sees the jump begin), fall damage as for dragons; eating (food items in reach, water) as for a dragon with no ability energy. No growth, XP or upgrades.

### Friends and foes

- Castle humans do not see a human player (`FaunaSim._sense` skips `"human"` records for human creatures): no alarm, no chase, no arrows. Animals see a small body: predators may hunt it, grazers run. A predator's bite (`bite_dragon` event) hurts any player body (`CombatService.hurt_body`).

### Camera and controls

- `Main._on_local_body_ready` sets up camera, controller, HUD and menus for either body (`_setup_local`). The camera is the same `DragonCamera`, closer for a human (distance 5, 2–14, pivot 1.5 m up). `PlayerController` drives any `PlayerBody`'s `input`; the dragon-only bits (bank turn, dig aim) only for a dragon. Same InputMap actions: move, look, sprint, jump (`flap`), dive (`descend`), eat.

### Start menu, network, saves

- `NetConfig.body_kind` (`&"dragon"` or `&"human"`; command line `--body=human`; scenarios `const BODY := "human"`). Start menu New game and Join: "Play as" Dragon / Human (`GameSetup.body_kind`, `JoinSetup.body_kind`); the dragon choice stays for a dragon.
- `hello(version, name, dragon_type, body_kind)` (`PROTOCOL_VERSION` 23); `welcome` makes the client's own body of its kind; `spawn_human(id, owner, name, look, state)` shows another player's human.
- Save (players format 6, `_players_5_to_6`: `"body": "dragon"`): each player record keeps its dragon fields and gains `"body"` (what it played last) and, once it played a human, `"human": {position, yaw, vitals}`. Playing a human leaves the dragon's life as it was, and back. The Load page lists a save as "Human" when its player last played one and starts it as that.
- New human players start, and dead ones come back after `RESPAWN_SECONDS`, outside the gate of the nearest castle still held (not cleared) to where they died or to the world spawn (`Session.human_spawn_point`, `HumanBrain.gate_point`); with no castle within 3 km, at the world spawn.

### Testing (Part B)

- Unit: `test_human_motion` (walk and run speeds, turning, jump, fall, swim at the surface, dive, exhausted walks), `test_player_body` (a HumanBody's calls), `test_vitals` (a `HumanPlayerDef` in `Vitals`; swim stamina), `test_save_migrations` (players 5 → 6), `test_game_setup` (body kind), the fauna sim skipping a human player for castle humans.
- Scenario `human_walk`: a human player walks, runs (stamina falls, exhausted it walks), jumps, swims, drinks, dies of a fall and comes back at a castle gate; castle humans leave it alone; save and reload keeps it a human where it was.

## Part C: weapons (task 3)

- `WeaponDef` resources (`content/weapons/`: sword, spear, bow, crossbow): damage, reach, swing time, stamina cost, block share and arc, missile id and draw time for ranged weapons. Hits on dragons go through `CombatService.hurt_dragon(target, dmg, null)` with a player source for XP; on creatures through `FaunaService.damage`.
- Swing (attack key), block (block key, a shield arc like `HumanDef.shield_block`), draw-and-release for bows; a weapon switch key cycles what the player carries.

## Part D: riding (task 4)

- Mount a tame (stable) horse near you with the use key; the horse becomes part of the player's body state (`riding` flag, horse creature id). Speeds from the horse's `FaunaDef`; dismount, or thrown when the horse dies.
- Mounted weapons: lance charge (`KnightCharge` numbers), sword, horse bow.

## Part E: multiplayer and balance (task 5)

- Dragons and human players hurt each other (`can_hurt` rules, world ratio `pvp` already applies to dragons). XP for a human: kills of dragons and animals, days survived.
- Balance a human with a bow against a juvenile and an adult dragon; mp test with one human and one dragon bot; wiki page `docs/wiki/playing-as-a-human.md`.

## Testing

- Part A: the existing unit tests, the dragon scenarios most tied to the player path (`movement`, `fight`, `dragon_combat`, `hunt_sense`, `raid`, `save_reload`) and the mp test must pass unchanged. A unit test (`test_player_body`) checks the dragon's body calls (kind, fastest speed = `MoveCheck.fastest_speed`, buried point, target record, `NetPlayer.dragon`).
- Parts B–E each add a scenario (`human_walk`, `human_weapons`, `human_ride`, mp test section).
