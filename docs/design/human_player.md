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

## Part B: the human player (task 2; to be detailed when it starts)

- `HumanBody extends PlayerBody`: capsule `CharacterBody3D`, `HumanMotion` rules (walk 1.6, run 5.5 m/s, jump, swim; no flight), stamina for running and swimming; the biped mesh and `BipedPose` driven by its state.
- Its numbers in content: `content/players/human.tres`, a `HumanPlayerDef`. The vital numbers `Vitals` reads (`max_*`, drains, regen) move from `DragonDef` into a shared base `BodyDef` that both extend, so `Vitals` works for both (rule 3).
- Camera: a closer third-person follow; same InputMap actions (move, look, jump, sprint; bite = attack, claw = block).
- Start menu "Play as: dragon / human"; `NetConfig.body_kind`, `hello` carries it (protocol bump); save player record gains `"body"` (migration: old records are dragons).
- Respawn at the nearest castle not cleared (its gate), else the world spawn. Humans of castles are friendly to a human player (no alarm), dragons are not.
- A `spawn_human` RPC; the human's look comes from the `HumanDef` it plays.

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
