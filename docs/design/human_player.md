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

Detailed 2026-11-19. A human player carries a sword (with a shield), a spear, a bow and a crossbow, and switches between them. It swings, blocks and shoots; the server decides every hit. Dragons-vs-human XP and balance are Part E.

### Weapons as data: `WeaponDef`

`WeaponDef` (`src/humans/weapon_def.gd`), a new content kind `weapons` (`content/weapons/<id>.tres`):

| Field | What |
|---|---|
| `held` | the mesh in the hand (`HumanDef.WEAPONS`: sword, spear, bow, new `crossbow`); `shield` a round shield on the left arm |
| `damage` | a melee hit; for a missile, its damage at a full draw (`Projectile.damage`, over the ability's own) |
| `reach`, `arc` | melee: metres from the chest to the target's body; degrees each side of the facing |
| `swing_time`, `stamina` | seconds between attacks; stamina an attack costs |
| `block_share`, `block_arc`, `block_stamina` | blocking: a hit from within `block_arc` of the facing is × (1 − `block_share`) and costs `block_stamina` (none left: no block); 0 = cannot block |
| `missile`, `missile_speed` | ranged: an `AbilityDef` (`shooter` `human`) and its launch speed at a full draw |
| `draw_time`, `min_draw` | bow: hold the attack key to draw (full after `draw_time`), let go to loose; under `min_draw` nothing flies; speed and damage × (0.5 + 0.5 × draw). Crossbow (`reload` true): a press shoots at once at full power, then it reloads for `draw_time` |

Numbers (first pass; Part E balances): sword 14 damage, reach 1.6 m, arc 55°, 0.8 s, 8 stamina, shield blocks 70 % in 65° for 4 stamina; spear 18, 2.6 m, 20°, 1.1 s, 10 stamina, blocks 35 % in 45°; bow arrow (`arrow`) 10 damage at 50 m/s, draw 1.0 s, min 0.3, 4 stamina; crossbow bolt (new ability `bolt`) 22 damage at 70 m/s, reload 3.0 s, 3 stamina. `HumanPlayerDef.weapons` = [sword, spear, bow, crossbow].

### Rules: `WeaponHand` and `WeaponRules`

- `WeaponHand` (`src/humans/weapon_hand.gd`, plain): what one body holds and does — `index`, `blocking`, draw start, crossbow `loaded` / reload end, next attack time, the last attack's time (the animation). Calls at a time `now` (s): `switch(i)` (0.5 s before the next attack; cancels a draw and a block), `press()` → `{act: swing | draw | shoot, power}` or `{why}` (too fast, blocking, reloading), `release()` → a bow's `shoot` with its power, `set_block(on)` (not while drawing; a weapon with no block cannot), `slowed()` (blocking or drawing: it walks). State for the network: `index`, `swinging`, `blocking`, `drawing`.
- `WeaponRules` (`src/humans/weapon_rules.gd`, static): `melee_hits(chest, yaw, weapon, target, radius, slack)`, `block_factor(weapon, blocking, forward, to_source)`, `shot_velocity(look_yaw, look_pitch, weapon, power)`, `draw_power(share)`.

### Who runs it

- `HumanBody` notices edges of its `input` (Mouse 1 `bite` = attack, Mouse 2 `claw` = block, new action `switch_weapon` X = next weapon) and queues them (`weapon_intents`). `WeaponService` (`Session/Weapons`, every machine) takes the local body's intents each tick: the server applies them at once (`press`, `release`, `block`, `switch` for a peer); a client also runs them on its own `hand` (its animation, no effect) and sends them by reliable RPC. The server's `hand` of each human player is the real one (time = physics frames / tick rate on each machine).
- Server effects. A swing: every animal in reach and arc (`FaunaService.damage`, `-net_id` as killer, `from` the body for a garrison shield) and every dragon it may hurt (`CombatService.hurt_by(target, damage, body)`: `CombatRules.can_hurt` with the human as a player, `pvp` between players, `dealt_ratio`). A shot: `AbilityService.fire_from(missile, eye, velocity, 0, net_id, damage)`; a human player's shot hits animals and the dragons it may hurt, makes no crater. Neither hits its friends: castle humans, catapults, stable horses (`Creature.castle` set). Stamina is spent on the server (too tired: nothing happens).
- Block: `CombatService.hurt_body(target, amount, from)`: a human player blocking toward `from` takes × (1 − `block_share`) and spends `block_stamina`. Animal bites pass `from` (the biter).

### Network and view

- `DragonState` of a human: `biting` = an attack animation running, `grip` = blocking, `breathing` = drawing a bow, second flags byte bits 3–4 = weapon index. `PROTOCOL_VERSION` 24. The server's captured state comes from its own `hand`; another client's puppet shows the state (`HumanBody.shown`).
- `HumanBody` makes one `CreatureView` per carried weapon (its `look` with that weapon, shield and missile) and shows the held one. Attacking: `ATTACK` (spear thrust, sword swing over `swing_time`), a bow drawing: the shot pose held at the draw (`CreatureView.hold_attack`), a crossbow: held to the shoulder after a shot; blocking: `CreatureView.guard` (shield or weapon raised). New crossbow mesh and pose (`BipedPose`, both hands forward).
- HUD: the weapon held and its state ("Bow — drawn 70 %", "Crossbow — reloading").
- Saves: none. Every life starts with the first weapon (the sword); saving the held weapon would need the welcome message to set the client's own hand too, not worth it now.

### Console and testing

- Console `weapon [<id>|next]` (switch; no argument: what it holds and its state). `spawn` and `npc` work for a human body.
- Unit: `test_weapon_hand` (switch, swing cooldown, bow draw and release powers, crossbow reload, block only with a block weapon, slowed), `test_weapon_rules` (reach and arc, block arc and share, shot velocity), `test_dragon_state` (weapon flags round trip), content check (every `WeaponDef` valid; a missile is a `human` ability).
- Scenario `human_weapons`: a human player kills a deer with the sword (stamina falls, too-fast swings do nothing), hits a still NPC dragon with the spear at 2.4 m where the sword misses, draws the bow (a short draw shoots nothing, a full one hits the dragon 20 m off), shoots the crossbow (a second press while reloading does nothing), blocks a wolf's bites with the shield (less damage than unblocked), and castle humans are never hurt by its blows.

## Part D: riding (task 4)

Detailed 2026-11-19. A human player rides a tame horse: it gets on with the use key, trots and gallops at the horse's speeds, fights from the saddle with the sword, the bow or a couched lance, and gets off with the same key. Hits on a mounted player fall mostly on the horse; when the horse dies the rider is thrown.

### Which horses

- A horse is rideable when its `FaunaDef.rideable` is true (`horse.tres`; data, so a pony or mule can follow). It must be tame: a castle's stable horse (`Creature.castle` set) or one a player got off (`Creature.tame`, new). Wild herd horses cannot be ridden. Alive, not ridden by a castle rider (`mount_id` 0), not held, within `RideRules.MOUNT_REACH` (3 m, flat) of the player.
- Taking a stable horse takes it from its castle for good: `GarrisonService.take(cid)` releases it from the live list and stable count (as a runaway, Phase 18), so the castle regrows it. Castle humans do not mind (a human player is a friend).

### The horse is part of the body

- While ridden the horse is **not** a fauna creature: `FaunaService` removes it, and the player's `HumanBody` carries it (`horse: FaunaDef`, `horse_scale`, `horse_health`). Getting off puts it back: a new creature (`tame`, its own group, the health it had) standing where the body is, facing its way. A tame horse with no castle grazes and flees as a wild one but stays where it was left (its home) and is never a target of its owner's (or any human player's) blows (`WeaponService.is_friend`).
- One record for every machine: `DragonState` second flags byte: weapon index in bits 3–5 (0..7; Part C's two bits are now three), the ridden kind in bits 6–7 (0 = on foot, 1..3 = index + 1 in `RideRules.kinds()`, the rideable `FaunaDef`s sorted by id). `PROTOCOL_VERSION` 25. Puppets draw the horse from it; the owner learns its own mount by RPC `RideService.mounted(kind, health, max)` (sent whenever the server's mount or its rounded health changes).
- Saves: the human record gains an optional `"horse": {fauna, scale, health}`; a load puts it back in the saddle (absent = on foot: no migration needed, players format stays 6).

### Moving on a horse: `HumanMotion` with a horse

- `HumanMotion.horse` (a `FaunaDef` or null). Mounted: the move keys trot at `RideRules.TROT` (0.45) of the horse's `run_speed` (6.75 m/s for a horse), sprint gallops at `run_speed` (15 m/s); acceleration `RideRules.ACCEL` 6 m/s², turning at the horse's `turn_rate` (2.5 rad/s); no jumping; the rider spends no stamina (the horse does not tire: a first pass). Water deeper than `RideRules.wade_depth(horse)` (half its height) is refused: `HumanBody` stops a step into it. In deeper water anyway (a teleport) the server puts the rider off.
- `HumanBody` swaps its capsule for a mounted one (radius 0.55, height of the horse + 0.9) and draws a `CreatureView` of the horse at its origin with the rider's view seated on it (`CreatureState.riding`, hips at `MountRules.saddle` height). `fastest_speed` adds the horse's gallop; `target_record` is as long as the horse (animals see a horse-sized body); `hit_centre` the horse's middle.
- Vitals: riding counts as resting (`VitalsActivity.REST`); falls still hurt the rider.

### Getting on and off: `RideService`

`RideService` (`src/humans/ride_service.gd`, `Session/Rides`, every machine), as `WeaponService`: `HumanBody` turns a press of the use key (the dig action, `E`; a human does not dig) into a ride intent; the server applies it at once, a client sends it by RPC `request_ride`.

- `use(peer)` (server): mounted → get off; on foot → get on the nearest rideable horse in reach (or say why not: "no tame horse near"). Not while dead or swimming.
- Every tick (server): a dead rider's horse is put back; a mounted body in deep water gets off; the owner is told of a changed mount.
- Thrown: when `horse_health` reaches 0 the horse dies — a corpse at the spot (`FaunaService.make_corpse`), the killer's XP as for any animal kill — and the rider falls off and takes `Vitals.fall_damage` at the speed it was riding (a gallop: ~25 % of a human's health; standing: none).

### Hits on a mounted player

`CombatService.hurt_body` of a mounted human (after its block): `RideRules.HORSE_SHARE` (0.7) of the hit goes to the horse, the rest to the rider. The horse's share kills it at 0 (thrown).

### Mounted weapons

- `WeaponDef.use_on`: `both` (sword, spear, bow), `foot` (crossbow: no reloading in the saddle), `horse` (the new `lance`). `WeaponHand.mounted`: switching skips weapons it cannot use now; getting on or off with an unusable one in hand takes up the first usable.
- Melee from the saddle: blows start from the rider's chest (saddle + 0.6 m) and reach `MountRules.REACH` (1.2 m) farther, so a sword reaches a wolf at the horse's feet.
- The lance (`content/weapons/lance.tres`, held `lance`, `couch` true): hold Mouse 1 to couch it (the knights' couched pose), let go to raise it. While couched at `charge_min_speed` (9 m/s) or more, the first animal or dragon the tip meets (reach 3.2 m, arc 15°) is struck once for `damage` (30, the knights' `charge_damage`) × speed / the horse's gallop, and the lance comes up (`swing_time` 1.5 s before it can couch again). The server checks a couched lance every tick (`WeaponService.server_tick`).
- `HumanPlayerDef.weapons` = sword, spear, bow, crossbow, lance (a human on foot carries the lance but cannot take it up).

### Console and testing

- Console `ride` (what it rides), `ride on` / `ride off` (the use key's action), `ride horse` (a tame horse beside a human player, for tests), `ride hurt <n>` (the horse takes `n`).
- Unit: `test_ride_rules` (mountable: tame, rideable, reach, ridden, wild; speeds; hit split; throw damage; lance damage; kinds index round trip), `test_weapon_hand` (mounted switching skips, couch and strike), `test_human_motion` (trot, gallop, no jump mounted), `test_dragon_state` (three weapon bits, kind bits).
- Scenario `human_ride`: a human player near a castle stable gets on a stable horse (the stable count falls by one), trots and gallops at the horse's speeds, cannot take up the crossbow mounted, kills a deer with the sword from the saddle, couches the lance and strikes a still NPC dragon at a gallop (a slow pass does nothing), refuses deep water, gets off (the horse stands there, tame) and on again, and is thrown when the horse dies (corpse, rider hurt, on foot).

## Part E: humans vs dragons, XP, balance (task 5)

Detailed 2026-11-19. Until Part E a human player could hurt dragons but nothing a dragon did reached it (only animal bites did). Part E closes the loop: every blow a dragon deals can hit a human player, a human earns XP, and the numbers are set so that a lone archer can beat a juvenile but must not stand and trade blows with an adult.

### A human player as a target

- Hit as a ball: centre `HumanBody.hit_centre()` (as before), radius `HumanBody.hit_radius()` — 0.45 m on foot, the horse's `length × 0.4 × scale` mounted (as an animal is hit).
- `CombatService.human_targets(attacker: Dragon) -> Array[HumanBody]`: the living human players a dragon may hurt, by `CombatRules.can_hurt(attacker is a player, true, family = false, pvp)`: a player's dragon hurts a human player only while the world's `pvp` > 0; an NPC or wild dragon always.
- `CombatService.hurt_body(target, amount, from, attacker: PlayerBody = null)`: with an attacker it first checks `can_hurt` and multiplies by `CombatRules.dealt_ratio` (`damage_dealt`, `pvp` between players); then, as before, the block (toward `from`), the horse's share (`RideRules.split`; a horse killed by a dragon gives that dragon the animal kill XP, `hurt_horse(..., killer)`), the target's `damage_taken`, the hit cue. A human player killed by a player's dragon gives it `LevelRules.human_player_kill_xp()` (the kill XP of the human's `look`, a footman: `creature_kill_xp`); an NPC dragon counts the kill on its record.
- **Bite** (`_bite_something`, `npc_bite`): the nearest of an animal, a dragon and a human player to the teeth is bitten (gap = distance to the centre − radius, by `bite_reach`). A human is not held or carried.
- **Claw** (`_claw_strike`): every human player in reach and arc too (`CombatRules.claw_hits` on its ball).
- **Breath** (`_breath_hits`): every human player in the cone takes the breath's damage, from the mouth (a shield held toward the dragon blocks it, as a blow). Fire sets it burning (`NetPlayer.effects`, now run for any body by `_burn`). Slow and push (ice, water) are not applied to a human (`HumanMotion` has no effects): a follow-up.
- **Shots** (`_shot_touches`, `_impact`): a dragon's projectile touches and splashes human players too. Castle archers' and catapults' shots still never hit a human player (a friend), and human players' shots do not hit each other (no human-vs-human fighting yet).

### XP for a human

- `experience: Experience` moves from `Dragon` to `PlayerBody`, so both bodies have one. `Session.give_xp(player, …)` works on `player.body.experience`; on a new level a human is told only "Level N!" (humans have no upgrades: the upgrade key says so). `give_xp_to_dragon` becomes `give_xp_to_body` (any player's body by net id).
- Sources: animals killed (as a dragon: `creature_kill_xp`, no hunt mark), dragons killed (`hurt_by`: `dragon_kill_xp(target size)`, as a dragon gets), whole in-game days survived (`HumanBody.days`, the time since it last came back: `xp_per_day` each). No food XP, no stage XP.
- A human's XP is its record as a soldier: it is kept when it dies (unlike a dragon's life); the days count starts again. Saved in the human record (`"xp"`, `"days"`; absent = 0, so the players format stays 6).
- Network: `_send_vitals` sends a human's XP as a dragon's (`player_xp` now sets `local_body.experience`); `PROTOCOL_VERSION` 26. HUD: the XP bar for either body (the hunt line only for a dragon).

### Balance: a bow against a juvenile and an adult

`BalanceTable` gains a section `humans` (console `balance humans [species]`): for each flying stage (juvenile, adolescent, adult) of a species, the human's arrows (full draw), bolts and sword blows to kill it and seconds of bow fire (a full draw + `swing_time` per arrow), and the dragon's strikes (bite and claw in turn) to kill a human on foot, unblocked and behind a raised shield, and its seconds of breath (or shots) to kill one.

Targets (checked by `test_balance_table` for every species):

| | Target | Why |
|---|---|---|
| Arrows to kill a juvenile | 4–8 | a juvenile is an even fight the archer wins from range (earth, the tough one: 8) |
| A juvenile's strikes to kill a human | ≥ 5 | it must close in and keep at it |
| Arrows to kill an adult | ≥ 12 (≥ 15 s of fire) | a lone archer does not shoot an adult down |
| An adult's strikes to kill a human | ≤ 3 | an adult that reaches a man kills him |
| An adult's breath to kill a human | ≤ 10 s | fire 3 s, frost about as fast; water's jet pushes more than it hurts (10 s) |
| A bolt | ≥ 2 arrows | the crossbow is the heavy shot |

Changes: the bow's arrow 10 → 8 damage at a full draw (a fire juvenile, 45 health: 6 arrows in 8 s; an adult, 100: 13 arrows, 18 s); the rest already met the targets (a fire adult's bite 25 + claw 18: 3 strikes, 10 behind a shield; its breath 20/s: 3 s; a juvenile's 11.2 / 8.1: 7 strikes). The numbers are data (weapons, dragons), so the table follows content.

### Multiplayer test: a human bot

`tools/run_mp_test.sh` starts a third bot, `BotH`, with `--body=human`, once the server writes `out/mp_server/want_human` (so the dragon sections run as before). The server's section `_human_vs_dragon` (after the raid):

- BotH is welcomed as a human and stands at a castle gate; the server puts it 12 m in front of BotA. BotA sees BotH's human where the server has it, BotH sees BotA's dragon.
- BotH draws the bow fully and looses at BotA: BotA loses health on the server.
- BotA bites and claws BotH: BotH's health falls on the server and on BotH's client.
- A tame horse beside BotH; BotH presses the use key: mounted on the server; BotA sees it riding (state bits); BotH gallops 4 s with no rejected moves and BotA sees it near where the server has it; BotA claws it: the horse takes most.
- A deer killed by BotH (server): BotH's client gets the XP.
- BotA kills BotH: BotA gains the human kill XP; BotH comes back at a castle gate, on foot, XP kept.
- BotH leaves.

### Console and testing

- Console: `balance humans [species]`; `xp` works for a human.
- Unit: `test_combat_rules` (a human's ball: claw and bite reach), `test_balance_table` (the targets above), `test_level_rules` (human kill XP), `test_player_body` (experience on the base, `hit_radius`).
- Scenario `human_vs_dragon`: a human player with a bow against a still NPC juvenile (arrows to kill as the table says, XP for it) and a still NPC adult; the adult's bite, claw, breath (burning) and a rock spit hurt the human, a raised shield takes less, mounted the horse takes most; killed, the human keeps its XP and comes back at a gate; with `pvp` 0 nothing a player's dragon does hurts it.

## Testing

- Part A: the existing unit tests, the dragon scenarios most tied to the player path (`movement`, `fight`, `dragon_combat`, `hunt_sense`, `raid`, `save_reload`) and the mp test must pass unchanged. A unit test (`test_player_body`) checks the dragon's body calls (kind, fastest speed = `MoveCheck.fastest_speed`, buried point, target record, `NetPlayer.dragon`).
- Parts B–E each add a scenario (`human_walk`, `human_weapons`, `human_ride`, mp test section).
