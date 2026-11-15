# Life cycle (Phase 8)

Goal: a dragon's life has a shape. You start as an egg in a nest of your species, hatch, are fed by your mother while small, grow through stages by in-game day (bigger, stronger, faster, abilities unlock), and when you die your body stays and you start again as a new egg. Phase 10 adds bloodlines (continue as your own offspring).

Everything about stages is data (rule 3: `content/growth/`) and every stage effect is a ratio on the species' numbers (rule 5). The world ratio `growth_speed` (already in `WorldSettings` since Phase 5, unused so far) speeds or slows growing.

## Age and stages (task 1)

**Age** is the dragon's own clock: in-game days since its egg was laid, `Dragon.age_days`. The server advances it every tick for every player by `delta × clock.time_scale × growth_speed / day_length`, so it only runs while the player is in the game (a player who leaves does not come back grown up, and a mother is never left waiting for an absent child). Saved per player (`age_days` in `players.json`).

**Stages** are `GrowthStageDef` resources in `content/growth/` (new registry kind `growth`). The stage of a dragon is the last one whose `from_day` ≤ its age. Each stage holds ratios applied to the species' `DragonDef`:

| Field | Applies to |
|---|---|
| `from_day` | Age (in-game days) the stage starts at |
| `size` | Every length: body, neck, head, tail, legs, wings, horns, ridge, float depth, bite/claw/dig/cling reach, dig radius |
| `head_scale` | Extra on head length and horns (babies have big heads) |
| `health` | `max_health` (and health regen) |
| `capacity` | `max_food`, `max_water`, `max_energy`, their drains and eat/drink rates (time to empty unchanged) |
| `hunger` | Extra on food and water drain (young dragons eat often) |
| `stamina` | `max_stamina` and its regen |
| `speed` | Walk, run, swim, flap, glide, dive and brake speeds |
| `strength` | Bite, claw and grip damage, carrying capacity |
| `dig` | Bites per second |
| `ability` | Ability damage and effect strength; 0 = the ability key does nothing |
| `can_fly` | False = cannot flap (falling opens the wings: it glides down, sinking `sink` times faster) |
| `sink` | Glide sink speed |
| `flight_cost` | Extra on flapping's stamina costs (young wings tire fast; play-test 2026-11-15) |
| `rock_seconds` | An egg: real seconds of hatching time each rock takes off (`GrowthRules.ROCK_RATE` = 2.2 rocks a second while a move key is held; play-test 2026-11-15) |
| `starts_in_nest` | A player starting a life in this stage starts in the species' nest (was: every stage that cannot fly) |
| `mother_feeds` | The mother brings food while her young are in this stage (task 4) |

First guesses (day = 20 real minutes at time scale 1, so adult after 3 hours of play):

| Stage | From day | Size | Health | Capacity | Hunger | Stamina | Speed | Strength | Dig | Ability | Flies | Mother feeds |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| egg | 0 | — | 0.1 | — | 0 | — | 0 | 0 | 0 | 0 | no | yes |
| hatchling | 0.1 | 0.3 (head ×1.4) | 0.25 | 0.3 | 1.5 | 0.6 | 0.55 | 0.2 | 0.3 | 0 | yes, flapping ×3 stamina (~2.5 s), sink ×2 | yes |
| juvenile | 2 | 0.5 (head ×1.25) | 0.45 | 0.5 | 1.25 | 0.8 | 0.75 | 0.45 | 0.5 | 0.5 | yes, flapping ×2 stamina (~5 s) | yes |
| adolescent | 5 | 0.75 (head ×1.1) | 0.7 | 0.75 | 1.1 | 0.9 | 0.9 | 0.75 | 0.8 | 0.8 | yes | no |
| adult | 9 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | yes | no |

**How it is applied.** `GrowthRules` (plain, unit-tested) makes a *grown* copy of the species def for a stage (`grown_def`) and of its ability (`grown_ability`: damage, damage per second and effect strength × `ability`; reach, splash and particle size × `size`). The copy keeps the species id, so everything that already reads `dragon.def` (movement, vitals, combat, digging, feeding, the server's move check, the mesh builder) follows without changes. `Dragon.species` keeps the original. The grown copy's `model_scale` is the stage's size: the rig and mesh builder's small fixed offsets (toes, jaw, joints, eyes) are an adult's and are multiplied by it, so a young dragon's paws and jaw shrink with the rest. `Dragon.set_stage()` swaps in the grown def, rebuilds the collision capsule and the model (only when the stage changes: four times in a life), and rescales the vitals keeping each bar's share. The camera's height and distance follow the dragon's size.

**Network.** The stage is decided by the server. `welcome` and `spawn_dragon` carry the stage id; a reliable `dragon_stage(id, stage)` goes to every peer when it changes. Protocol 7.

**Saves.** Players' `age_days` (players format 3; the migration gives old players 20 days, so existing dragons stay adults). Dead dragons are left at their stage's size (`make_dragon_corpse` already takes a size).

**Commands.** `age` (age, stage, next stage in how long), `grow <stage|days>` (sets the age; server only). Until task 3 new players still start as adults, and a respawn keeps the age.

**As built (task 1).** `src/life/growth_stage_def.gd`, `growth_rules.gd`, `life_commands.gd`; `Dragon.species`, `stage`, `age_days`, `set_stage()`, `size()`; `Vitals.resize`; `Session._grow`, `set_player_age`, `dragon_stage`; `DragonCamera` scales by size. The egg stage file comes with task 2 (until then age 0 is a hatchling). Tests: `test_growth_rules`, scenario `growth` (screenshots per stage), `save_reload` checks the age comes back.

## Egg and hatching (task 2)

The egg is the first stage (`egg`, flag `is_egg`). The player is the egg: the same `Dragon` node and network path, drawn as an `EggModel` (speckled ellipsoid in the species' colours) instead of the dragon. Limited control: the camera orbits as usual; movement keys only rock the egg (a wobble flag sent to others); it cannot move, eat, bite or use its ability. Vitals do not drain (hunger 0); an egg can still be hurt (it has a little health) — predators come in Phase 9 (done: `docs/design/npc_dragons.md`, "Dangers at the nest"; egg health is 0.3 since then, a killed egg leaves a broken shell, and the mother fights dragons too). When the age reaches the hatchling's `from_day` (0.1 day = 2 minutes) it hatches: shell halves are left on the ground for a while (visual), the hatchling stands where the egg was. The HUD shows "Hatching in m:ss" instead of the bars. Console `egg` turns the player back into a fresh egg where it stands.

`DragonState` grows one byte (second flags: wobble).

**As built (task 2).** `content/growth/egg.tres` (`GrowthStageDef.is_egg`; size 0.3, health 0.1, hunger 0, speed/strength/dig/ability 0, hatches at day 0.1); `GrowthRules.egg`, `hatch_day`, `seconds_until`. `Dragon.is_egg()`, `wobbling`, `egg_model`: the egg's input is ignored like a dead dragon's (the look is kept), eating/biting/clawing/digging/ability are off, move, flap or dive keys rock it. The server refuses an egg's bites, claws (`"an egg"`), digs (`"an egg cannot dig"`) and feeding; a carried thing is dropped; animals ignore eggs. `src/life/egg_model.gd` (flat-shaded speckled egg in the species' belly and body colours, 0.55 × torso length tall, rocks ±0.22 rad) and `egg_shells.gd` (bottom half standing, top half tipped over; 90 s; left by every machine in `Dragon.set_stage` when an egg stage ends). `DragonState` 31 bytes (second flags byte, wobble); protocol 8; the owner gets its age in `welcome` and `player_age` and runs its copy on (HUD countdown). `Session.make_egg` (console `egg`: age 0, full bars, put on the ground, still), `Session.hatch_seconds_left`. HUD: "Hatching in m:ss" instead of the bars. A dead egg leaves no body; respawning keeps it an egg until task 3. Tests: `test_growth_rules` (egg stage, no drain, `seconds_until`, an egg dragon ignores its keys), `test_dragon_state` (wobble), scenario `egg` (screenshots egg, egg_rocking, hatched).

## Nests and the new-game flow (task 3)

**Nest sites** are generated, not built: `NestSites` (plain, unit-tested) finds, deterministically from the seed, the nearest good spot to the world centre for each species: a spiral of candidate points 48 m apart out to 3 km; a spot qualifies if its biome is one of the species' `home_biomes`, it is land (≥ 2 m above sea level), fairly flat (height difference ≤ 2.5 m across 8 m) and drinkable water is within 120 m (a hatchling cannot fly to water; if no spot has water nearby, the first spot without it). Every machine computes it (rule 2: no data sent); the nest is drawn as a ring of sticks and stones (procedural, flat-shaded). Not saved; digging there is allowed.

**New game.** A new player (or one whose save is from another species) starts as an egg in its species' nest, age 0. Players of the same species share the nest (siblings). `--start=<stage>` on the command line starts new players at another stage, at the world spawn point if not an egg or hatchling (scenarios use `adult` by default, like `DRAGON_TYPE`; a scenario can declare `const START_STAGE`). Choosing the species and the start in a menu comes in Phase 12.

**Death** leaves the body (as since Phase 7, now sized by stage) and the player starts again as a new egg in its species' nest (age 0) — or, with `--start=adult`, at the spawn point as now. Phase 10 turns this into "continue as your offspring, else a new egg".

**As built (task 3).** `src/life/nest_sites.gd` (`World.nests`; `site_of`, `ground_of`, `search`, `qualifies`, `bump`, `water_near`, `egg_offset`): spots also must not be in a cave-mouth zone; "drinkable water" = sea or lake at least 0.5 m deep (checked on 6 rings × 16 points out to 120 m). On seed 1: earth (48, 0) next to the spawn, fire (48, 336), water (336, −240), ice (816, −816); 2–3 ms each. `src/life/nest_model.gd`: straw bed (radius 3 m) inside 64 sticks in three layers and 13 stones (radius 2.7–3.75 m), every piece on the formula ground; one per species under `World/Nests` on every client. `NetConfig.start_stage` (`--start=`, default `egg`; checked against content in `Main`); `Scenario.start_stage_of` (`const START_STAGE`, default `adult`). `Session.start_stage()`, `starts_in_nest(stage)` (`is_egg` or cannot fly), `new_life_point(species, stage, peer)` (nest centre, siblings round it at `NestSites.EGG_RING`; spawn point otherwise or without a nest). `_add_player` uses them for every fresh start; `respawn_player` is now the next life (body left unless an egg, age to the start stage via `set_player_age`, full bars, carried things dropped, moved to the nest). Console `nest [species|go]`. Tests: `test_nest_sites` (6), `test_net_config.test_start_stage`, scenario `new_game` (egg in the nest, nest drawn, sibling place, hatch, hatchling walks 40 m to the water and drinks, a dead hatchling's body stays and a new egg lies in the nest, a dead egg leaves nothing; screenshots nest_egg, nest_hatchling, nest_new_egg).

## Mother (task 4)

The mother is an NPC adult dragon of the nest's species, present while at least one dragon of that nest is in a `mother_feeds` stage. She is a `Dragon` node owned by nobody (`owner_peer` 0), moved on the server by a `MotherBrain` (plain class: state machine, unit-tested) through a kinematic pilot that follows the ground from `World.terrain_sdf` (a dedicated server has no voxel collision; Phase 9's wild dragons reuse the pilot). Everyone else sees her through the normal snapshots.

- **Guard**: stands at the nest, turns to look round; an animal that comes within 25 m is chased and clawed (wolves first) and she returns.
- **Forage**: every `feed_interval` (3 in-game hours at least; since the Phase 13 balance pass, after a new young one's first meal only when one of them has room for half its share, `MotherBrain.HUNGRY_ROOM`) she takes off, flies 250 m away (out of sight), waits a while and flies back.
- **Deliver**: lands at the nest and drops food from `DragonDef.mother_food` (food id; her species' meat), enough for every young dragon of the nest (portions per child by stage).
- **Leave**: when no young dragon of the nest needs her any more she flies off and is removed. A new egg in the nest brings her back (she flies in).

Water: the nest is near water (task 3); hatchlings walk to drink.

**As built (task 4).**

- `src/ai/npc_pilot.gd` (`NpcPilot`, plain): position, heading, velocity, mode and wing beat of an NPC dragon, moved without physics over a `CreatureTerrain` (the animals' ground: terrain formula plus dug holes through `World.terrain_sdf`). Order per tick: a target, fly or not, run or not, and a heading to face when standing. On foot it walks the way it faces (the species' walk/run speeds and turn rate), feet on the ground, swimming at its floating depth in deep water. Flying it takes off, cruises at the target's height but at least 12 m over the ground below and 20/40 m ahead (slowing to 40 % when it has much to climb), and lands on a slope of 1 m down per 2 m forward, sinking at most 8 m/s.
- `src/life/mother_brain.gd` (`MotherBrain`, plain) with `MotherSenses`: states coming home, guarding, chasing, delivering, flying out, foraging, leaving, gone. Her post is 5.5 m from the nest's middle (a direction from her seed). A foraging trip goes 250 m out at 40 m height in a new direction each time, stays 8 s, and comes back with food; at her post she turns to the nest, lowers her head for 1 s and puts it down. The trip clock counts in-game hours only while a young one eats (eggs do not), starts due (so the first trip is made when the first egg hatches) and a trip is skipped while her last food still lies at the nest. A mother who arrives when a young one already eats comes with food.
- `src/life/mother_service.gd` (`MotherService`, `Session.mothers`, server only) with a `Mother` record per species: twice a second it brings a mother to the nest of every species with a player's dragon in a `mother_feeds` stage (dead ones count: they are eggs again in 5 s); she starts 250 m out in the air. Each tick: senses → brain → pilot → her `Dragon` node (owner 0, name "Mother", a non-simulated dragon without a state buffer, made by `Session.add_npc_dragon`), so snapshots and `spawn_dragon`/`despawn_dragon` carry her to clients unchanged. Guarding: the animal within 25 m of the nest to drive off is a predator first, else the nearest (not fish, not one in a dragon's mouth); she runs at it and strikes with her claw (the species' claw damage and cooldown) while it stays within 25 m. Animals see her as a grown dragon (prey and wolves run from her). Food: a `FoodItem` of `DragonDef.mother_food` (fire lizard, water fish, ice goat, earth boar meat; default `meat`), the sum of the young's `GrowthStageDef.mother_portions` (hatchling 0.5, juvenile 1; at least 0.5), carried in her mouth (`carried_by`) from the far point, laid on the ground under her lowered mouth (inside the nest ring), rotting after 600 world seconds. When the last young one has grown out of `mother_feeds` she flies 250 m off and her dragon is removed.
- Not saved: after loading a world the mothers fly in again. Nothing hurts a mother yet (bites, claws and breath only reach animals and players' dragons). No new network messages (protocol stays 8).
- Scenarios get no mothers unless they override `wants_mother()` (like `wants_fauna()`). Console `mother` (what each is doing), `mother feed` (fetch food now), `mother on|off`.
- Tests: `test_npc_pilot` (6), `test_mother_brain` (7), scenario `mother` (flies in, guards, a hatched egg sends her for food, food in the nest, the hatchling eats it, a wolf is driven off, she leaves when her young one is an adolescent, a new egg brings one back; screenshots guard, food, wolf).

## Play-test and balance (task 5)

A `life` scenario plays egg → hatch → eat the mother's food → juvenile at high time scale; the multiplayer test checks a client sees another player's stage and the mother. Owner checklist: start a new game, hatch, survive on the mother's food, grow to juvenile with `timescale 20`.

**The numbers** (time scale 1, a day = 20 real minutes; every species has the same bars, so the table holds for all four):

| Stage | Lasts (real) | Food bar | Full → empty at rest | Water bar | Full → empty at rest | Mother's share | Share eaten in |
|---|---|---|---|---|---|---|---|
| egg | 2 min | — | never | — | never | — | — |
| hatchling | 38 min | 30 | 20 min | 30 | 13 min | 0.5 portion = 20 food | 2.7 s |
| juvenile | 60 min | 50 | 24 min | 50 | 16 min | 1 portion = 40 food | 3.2 s (9.6 s while its ability bar has room) |
| adolescent | 80 min | 75 | 27 min | 75 | 18 min | — (hunts for itself) | |
| adult | from 3 h | 100 | 30 min | 100 | 20 min | — | |

- The mother's trip is due every 3 in-game hours (2.5 real minutes) but she does not go while her last food lies in the nest, and it keeps for 10 minutes. Between two trips even a young one that never stops running or flapping uses 6 (hatchling) or 10 (juvenile) food, so a share covers it three to four times over: a young dragon that goes home to eat cannot starve. What it must do itself is drink (water is at most 120 m from the nest, 40 m for the fire nest on seed 1; a hatchling walks there and back in a minute or two).
- One share fills two thirds of an empty hatchling's bar and four fifths of a juvenile's, so nothing is wasted and a starving one needs two meals.
- These first guesses were kept; nothing in the content files changed. `test_life_balance` holds them together for every species and fed stage (a share covers a busy wait for the next trip 1.5 times over, fits in the bar and fills at least half of it; the food keeps longer than the wait; bars last 15–40 min (food) and 10–30 min (water) at rest; the egg hatches in 1–5 min, the first flight is after 20–60 min, adult after 2–5 hours), so a new species or a changed stage that breaks them fails a test.

**Eating speed.** One rule changed: a dragon eats `eat_rate` points a second of whatever the food gives most of *that it still has room for* (`FeedRules.portions_per_tick_for`). Before, its own species' food was always eaten at the pace of its ability energy (120 a portion against 40 food), so a hatchling, whose ability bar is full because it cannot use it, needed 8 s for its half portion. Now it takes 2.7 s. For grown dragons nothing changes while the ability bar has room; with a full bar their own food is eaten as fast as plain meat.

**As built (task 5).**

- Scenario `life` (`wants_mother()`, starts as an egg): egg in the nest, mother comes and guards, hatch at time scale 60, she fetches food (44 s), the hatchling walks to it and eats its share (20 food in 2.7 s), time scale 120 until it is a juvenile (19 s), alive with full health, the mother stays and its share is a whole portion, first flight and landing. Screenshots: hatchling_fed, juvenile.
- Multiplayer test (`tests/multiplayer/mp.gd`, mothers on): the server makes BotA a hatchling; BotA and BotB both see the stage; a mother comes and both bots see her (owner 0, "Mother", adult of BotA's species, flying) where the server has her (under 1 m off); BotA is moved 3 km away and back and BotB meets it again as a hatchling (the stage in `spawn_dragon`); grown up again, BotB sees the adult, the mother turns to leave, and when she is removed she goes for BotB too.
- `test_life_balance` (3 tests), `test_feed_rules.test_eating_speed_counts_only_what_there_is_room_for`.

## Tasks

1. Age and growth stages: `GrowthStageDef` content, `GrowthRules`, `Dragon.set_stage`, network, save migration, camera, commands, `growth` scenario.
2. Egg stage and hatching: egg model, limited control, hatch timer, HUD, `egg` scenario.
3. Nest sites and the new-game flow: `NestSites`, nest look, start as an egg, death → new egg, `--start`, `new_game` scenario.
4. Mother NPC: pilot, `MotherBrain`, food delivery, guarding, leaving at maturity, `mother` scenario.
5. Life scenario at accelerated time, multiplayer test, balance, docs.
