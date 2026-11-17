# Archers and catapults (Phase 17)

Goal: castles fight back at range. Archers on the walls shoot arrows at a dragon that circles or lands near; catapults in the courtyard throw heavy stones. Arrows can be dodged by flying fast; stones hurt badly but are slow and rare. A catapult is put out of action by killing its crew or by breaking it.

The umbrella note `docs/design/castles.md` holds the decisions that span phases (units are creatures, garrisons are counts until a player is near, `castles.json`, castle sync). `docs/design/humans.md` holds the humans themselves. This note holds what Phase 17 adds.

## Missiles are abilities

- **An arrow and a catapult stone are `AbilityDef`s** of kind `projectile` (`content/abilities/arrow.tres`, `catapult_stone.tres`). The flight (`AbilityRules.projectile_step`), the landing test, the `projectile_fired` / `projectile_hit` replay on clients and the splash test are the rock spit's. No second missile stack.
- **New `AbilityDef` fields:**
  - `shooter`: who uses it, one of `dragon`, `human`, `siege`. Only `dragon` abilities are dragons' abilities in the wiki's dragon table and the registry's checks of `DragonDef.ability`. The `ability <id>` console command still takes any (for testing).
  - `shape`: how a shot is drawn, `rock` (the sphere of today) or `arrow` (shaft, head and fletching, pointing along its velocity).
- `HumanDef.missile` names the archer's ability (`arrow`); the registry checks it exists and is a `human` one. A catapult's stone is named by its own def (task 3).
- Costs (`energy_per_*`) mean nothing for humans and siege: they have no bar. `cooldown` is the time between shots of one shooter.

## Shots with a non-dragon owner (task 1)

- `Projectile` keeps `owner_id` (a dragon's net id, 0 when none) and adds `creature_id` (the creature that shot it, 0 when none). Exactly one is set.
- `AbilityService.creature_fire(c, ab, origin, velocity)` (server) launches a shot for a creature and tells clients. The archer's brain (task 2) and the catapult (task 3) call it; the console command `missile` calls it for testing.
- **What a non-dragon shot hits:** dragons only — every live dragon (players, NPC dragons, the young of nests), through `CombatService.hurt_dragon(d, damage, null)`, the wolf path (the target's `damage_taken` ratio applies, no attacker ratios). It never hits animals or humans (no friendly fire; and the per-tick touch test then loops over a few dragons, not every creature).
- **No craters** from non-dragon shots, whatever the def says: every crater is a saved terrain edit for ever, and a castle shooting all day would fill the save. The stone's dust burst stays.
- Shots still fly through castle walls (the flight only tests the terrain). Archers shoot from wall tops, over the battlements, so it rarely shows. Revisit with Phase 20's segments if it does.
- **Network:** a non-dragon shot is sent (`projectile_fired`, `projectile_hit`) only to peers whose dragon is within 600 m of where it was shot (`SHOT_SEND_RANGE`), not to all: archers shoot often, and a far peer has nothing to draw. A dragon's shot still goes to everyone, as now.
- **XP and stats:** a non-dragon shot counts nothing on a player (`shots`, `ability_hits`); it goes to the world's `stats` (`human_shots`, `human_hits`).

## Archer aim (task 2)

- `ArcherAim` (plain class, unit-tested): given the shooter's position, the target's centre and velocity, and the ability, it gives the launch velocity.
  - **Lead:** the flight time from `lob_pitch`'s low arc to where the target is, then to where it will be after that time, twice (fixed point).
  - **Spread:** an angle error drawn from the seed of the shot, σ = `aim_spread` + `aim_spread_per_m` × distance (`HumanDef` fields), so near shots mostly hit and far ones mostly miss. A dragon that turns or changes speed after the shot is missed by the lead itself: dodging by flying fast falls out of the rule.
  - **Range:** no shot past the ability's reach on flat ground (`speed² / gravity`), scaled down 10 % so arcs stay sane; `HumanDef.missile_range` caps it lower.
- `HumanBrain`: an archer (a human with a `missile`) that sees a dragon in range **shoots** instead of chasing: state `SHOOT` (appended to `Creature.State`), stands, faces, draws (the `BipedPose` bow pose, a new branch), lets go every `cooldown` × a small jitter. Archers on the wall stay on the wall. A dragon within `attack_range` is fought with the knife as now (melee). Out of range, archers on the wall wait and watch; archers in the yard move to get in range, leashed as footmen are.
- They keep morale: hurt below `1 − morale`, they flee as footmen do.

## Catapults (task 3)

- **A catapult is a creature**, so it is spawned, synced, drawn, hurt and saved the way humans are: `SiegeDef extends FaunaDef` (`src/humans/siege_def.gd`, `content/siege/catapult.tres`, kind `siege`), body plan `catapult` (frame, wheels, arm, sling; built in code), behaviour `siege` (never moves). `FaunaDef.find` looks in `siege` too.
- `CastleDef.catapults` (already counted per style) places them on the layout's `catapult_spots`. The garrison counts them as the role `catapult` (saved and synced the same way). A crew of `SiegeDef.crew` (2) footmen is posted beside each catapult (`Creature.post_of`).
- `SiegeBrain` (plain class): with at least one live crew within 5 m, it turns toward the nearest dragon within its range (`min_range` 35 m to `max_range` ~160 m), winds up for `cooldown` (9 s) and throws the `catapult_stone` with `ArcherAim` (wider spread, no lead past half its flight). Without crew it stands idle.
- **Breaking it:** health 400, `armour` 0.5 against bites and claws, `breath_resist` 0 (fire and stones break wood). A broken catapult is a wreck (dead creature without meat) that rots away; the count drops, as a human's does.
- Stones: 35 damage, splash 3 m. They hurt a dragon on the ground or circling slow; a fast one is long gone.

## Numbers (start; balanced in task 4)

| | Arrow | Catapult stone |
|---|---|---|
| speed | 45 m/s (was 55) | 38 m/s |
| gravity | 9.8 m/s² | 9.8 m/s² |
| reach (flat) | ~205 m (capped to 140 m by the archer) | ~150 m |
| damage | 4 | 35, splash 3 m |
| cooldown | 2.5 s | 9 s |

An adult (110–130 health) hovering over a fort with 3 archers loses ~3–4 health a second at short range; a fast circle at 100 m loses little. A stone takes about a quarter of an adult's health.

## Balance (task 4)

- **Speed spread.** Lead alone could not make a fast dragon hard to hit: a steady circle is nearly a straight line over an arrow's 1–2 s flight. So the aim error also grows with how fast the dragon crosses the shooter's line of sight: σ += `aim_spread_per_speed` × crossing speed (`ArcherAim.crossing_speed`; archer 0.0012, catapult 0.006 rad per m/s). A hovering dragon, or one flying straight at the archer, gets no help.
- **Arrow 45 m/s** (was 55): longer flights, so a turn after the shot misses by more. `LEAD_PASSES` 4 (2 no longer converged on long shots).
- **Catapult `lead_share` 0.8** (was 0.5): with half lead a stone never hit even a slow circler.
- **Test autopilot.** `CircleFlight` (plain rule) on `Dragon.autopilot` flies a circle at a set speed and height, the flight rules skipped; console `circle [speed] [radius] [height]` / `circle off` (round the nearest castle).
- **Scenario `siege`:** an adult circles the big castle 90 m out, 25 m up, 45 s slow (8 m/s) then 45 s at sprint (24 m/s). Measured (several runs): slow ~6–10 % of arrows hit, 30–105 health lost (a stone in about half the runs); sprint ~1–3 %, 4–12 health lost. Checks: fast arrow rate and arrow damage under 0.6 of the slow ones, and a sprint circle loses under 60 % of health even with a stone.

## Performance

- Shots: a garrison of 6 archers fires ~2.4 shots a second; each lives ≤ 4 s. With the human cap (60) at most ~100 in flight. A non-dragon shot's touch test only looks at the dragons near it.
- Drawing: one mesh per shape and ability, shared by every shot (instanced); arrows are 7 triangles' worth of boxes.
- Network: one reliable message per shot to near peers, about 30 bytes.

## Testing

- Unit: the non-dragon owner (hits dragons, not animals or humans, no crater), the registry checks (`shooter`, `missile`), `ArcherAim` (lead, spread, range), the bow pose, `SiegeBrain` choices, the catapult mesh.
- Scenario `siege` (task 4): circle a castle slow and fast and count hits; a catapult's stone lands near a dragon on the ground; kill a crew and the catapult stops; break one. Plus `mp`: a client sees an arrow fly.
- Console: `missile <ability> [distance]` (a shot at your dragon from that far in front), `siege` (catapults near and their crews).

## As built — Phase 17

### Task 1: non-dragon shots, arrow and stone, arrow mesh (2026-11-16)

- `AbilityDef.shooter` (`SHOOTERS`: `dragon`, `human`, `siege`) and `shape` (`SHAPES`: `rock`, `arrow`). The registry checks both, that every `DragonDef.ability` is a `dragon` one, and that a `HumanDef.missile` is a `human` projectile. The wiki's abilities table lists only dragons'.
- Content: `arrow` (55 m/s, gravity 9.8, 4 damage, no splash, 2.5 s, `particle_size` 0.08 → 0.8 m long, sounds `bow_twang`/`arrow_hit`), `catapult_stone` (38 m/s, 35 damage, splash 3 m, 9 s, `catapult_throw`/`rock_crash`). The archer's `missile` is `arrow` (it does not shoot until task 2).
- `Projectile.creature_id`, `by_dragon()`. `AbilityService.fire_from(ab, origin, velocity, creature_id)`: hits only dragons (`_shot_targets`: every live one), counts `human_shots`/`human_hits` in `stats`, no crater (`AbilityRules.makes_crater`). `projectile_fired` carries the creature id; shot messages go through `_peers_for` (`AbilityRules.shot_peers`: all for a dragon's shot, within `SHOT_SEND_RANGE` 600 m otherwise).
- Two fixes found on the way: `lob_pitch` is now the exact low angle (it was exact only on flat ground); a shot that stops on a body hurts it even with no splash (`AbilityRules.splash_reach`).
- `AbilityRules.lob_velocity(ab, from, to)`: the launch velocity of that arc (task 2's aim builds on it).
- `AbilityView`: one mesh per ability, shared by its shots; `arrow_mesh` (square shaft, four-sided iron head, three vanes), `arrow_basis` (points it along its velocity each frame); an arrow's landing kicks up 4 small puffs instead of a dust cloud.
- Console `missile <ability> [distance] [height]` (40 m, 8 m: a wall top).
- Tests: `tests/unit/test_missiles.gd`; scenario `missile` (an arrow from 40 m, 20 m up takes 4 health of a standing adult; a stone 35, the deer beside it unhurt, no crater; screenshots `arrow`, `stone`).

### Task 2: archer aim (2026-11-17)

- `ArcherAim` (`src/humans/archer_aim.gd`): `reach` (90 % of speed²/g, capped by `HumanDef.missile_range` 140 m), `flight_time`, `lead` (two passes), `spread` (σ rad), `aim` (lob onto the lead point, then `scatter` by two normal draws of σ, yaw and pitch, from the archer's `rng`), `release_point` (the bow hand, 0.82 × height up, 0.4 m ahead).
- `HumanDef`: `missile_range` 140, `aim_spread` 0.006, `aim_spread_per_m` 0.00025 (σ ≈ 1.6° at 120 m), `missile_def()`; problems: a missile needs a range.
- `HumanBrain._archer`: knife within reach (`ATTACK`); in range → `SHOOT` (stand, face; entering it sets `attack_cooldown` to the draw time, `BipedPose.BOW_RELEASE` × cooldown); out of range on a wall (`on_wall`: its home stands over the plinth) → `ALERT` and watch; in the yard or open → `CHASE`. A high flyer is shot at, not just watched. An alarm heard on a wall: turn and look, stay. `Creature.State.SHOOT` appended.
- `FaunaSim._shoot`: when a `SHOOT` human's cooldown runs out: cooldown × (1 ± 0.15), and if the target dragon's centre is in range a `shoot` event; `FaunaService` launches it with `AbilityService.fire_from(..., creature.id)`. The dragons list now carries `centre` and `velocity` (`motion.velocity`, also known for remote players on the server); `CreatureSenses.dragon_centre`, `dragon_velocity`.
- No line-of-sight test: a hill between takes the arrow (the scenario turns the dragon to a clear heading).
- `BipedPose` bow branch (`shooting`): bow arm out (1.45 rad), string hand drawn up to the face until `BOW_RELEASE` (0.4 of the cycle), a snap as it lets go, down to the quiver; side-on (twist 0.4). The view runs the cycle over the missile's cooldown. The bow is its own mesh on the hand, kept upright against the arm's turn.
- Tests: `tests/unit/test_archer_aim.gd` (range, lead meets a steady target and misses a turning one, near 30 m ~100 % / far 130 m ~7 % within 2 m, brain states, sim shots, bow pose); scenario `archers` (3 archers at 40 m: 18 shots, ~78 % hit; at 115 m: ~5 %; screenshot `archer`).

### Task 3: catapults (2026-11-17)

- `SiegeDef` (`src/humans/siege_def.gd`, `content/siege/catapult.tres`): role `catapult`, missile `catapult_stone`, `crew` 2, `crew_reach` 5 m, `min_range` 35 m, `max_range` 130 m (the stone's 90 % flat reach is ~133 m), `aim_spread` 0.02 + 0.0003/m, `lead_share` 0.5, `armour` 0.5 (bites and claws only), health 400, `turn_rate` 0.5 rad/s, `release_height` 3 m, `kill_xp` 60, no meat. `FaunaDef.SIEGE`, `CATAPULT`, `KINDS` += `siege`, `is_siege()`. Registry: problems, id clash, missile is a `siege` projectile.
- `ArcherAim` takes any shooter def: range (`missile_range` / `max_range`, and a siege engine's `min_range`), spread, `lead(..., share)`, `release_point` (the arm for siege).
- `SiegeBrain`: crewed (`CreatureSenses.crew_near`) and the dragon in range → `SHOOT`, turn to it; on entering, wind-up = cooldown × (1 − `START`); else `IDLE`. `facing` (0.2 rad): FaunaSim waits 0.5 s more until it faces. `crew_spot` (1.3 m to each side, 3.2 m behind). `arm_angle(t)`: snap up to the stop beam (first 4 %), let down to rest (to 20 %), cranked back to cocked; the view starts a wind-up at rest and runs the cycle over the cooldown.
- Crews: `Creature.post_of`; `CreatureSenses.post_pos`/`post_yaw`; `HumanBrain._crew` (keep to the spot facing the dragon, fight within `CREW_DEFEND` 14 m of the engine, free when it is gone). `GarrisonService`: catapults spawn first on `catapult_spots`, facing away from the castle's middle (group 0, so they are not in the footmen's morale group); `assign_crews` posts free footmen (fresh ones put on their spots).
- Breaking: `SiegeDef.damage_taken`, no blood, a `rock_crash` cue on death, no corpse (`meat_food` empty); `LevelRules.creature_kill_xp` uses `kill_xp`. Skipped as prey by wild dragons and guardians, and by the hunt sense.
- Mesh (`CreatureMeshBuilder._catapult`): frame on four wheels, uprights with a padded stop beam, rope bundle, winch; the arm is its own mesh (pivot `CATAPULT_AXLE`, length 2.6 m, cup at the end).
- Console `siege`, `siege break`, `siege nocrew`. Tests: `tests/unit/test_siege.gd`; scenario `catapult` (a big castle's two catapults with crews; a dragon on the ground 80 m in front: 3 stones in 30 s, the nearest 5.6 m off; crew killed → idle; broken → the count drops; screenshot `catapult`).
- Not done: a wreck that lies after breaking; catapults are placed in the courtyard corners and throw through the walls (shots ignore walls, task 1).

### Task 4: scenario, balance, wiki (2026-11-17)

- See "Balance (task 4)" above: `aim_spread_per_speed` on `HumanDef`/`SiegeDef`, `ArcherAim.crossing_speed`, arrow 45 m/s, `LEAD_PASSES` 4, catapult `lead_share` 0.8.
- `CircleFlight` (`src/dragon/circle_flight.gd`), `Dragon.autopilot`, console `circle`.
- Tests: `tests/unit/test_circle_flight.gd`, `test_archer_aim.gd` (crossing speed, spread); scenario `siege` (screenshot `circle_8`, `circle_24`).
- Wiki: `humans.md` (fast crossing, the catapult's aim, "Flying past a castle" table), `console.md` (`circle`).
