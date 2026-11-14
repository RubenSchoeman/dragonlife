# NPC dragons (Phase 9)

Goal: the world has other dragons in it. Wild dragons of every species and age hold territories, hunt, and judge you by your size: a big one chases a juvenile off or kills it, an adult's equal warns first, a smaller one flees. Dragons can hurt each other (players too), a dead dragon can be eaten and stripped of parts, and the nest is no longer safe by itself: eggs and hatchlings have predators and the mother fights for them.

Play-test of the phase: get chased as a juvenile; win a fight as an adult.

What exists already (Phase 8): `Session.add_npc_dragon` (a `Dragon` node with owner 0 that the server moves; clients see it through the normal snapshots), `NpcPilot` (kinematic walking, swimming and flying over the terrain formula, no voxel collision needed), and the mother as the pattern: a plain brain reads plain senses and orders the pilot; a service on the server fills the senses and applies what the brain asks.

## Dragons hurt dragons (task 1)

Until now bites and claws reached animals only, abilities reached animals and players' dragons, and nothing could hurt an NPC dragon.

**One body for hits.** A dragon is hit as a ball round its torso: `CombatRules.dragon_centre` (middle of the torso) and `dragon_radius` (half the torso length; both from the grown def, so a hatchling is a small target). Bites, claws, breath cones, shots and splashes all use it.

**Bite and claw.** A bite takes the nearest body in reach of the mouth, animal or dragon; a claw strike hits every animal and dragon in its arc. A dragon cannot be held in the jaws (only animals can); carrying small dragons is left out.

**Who can hurt whom** (`CombatRules.can_hurt`, `dealt_ratio`; `CombatService.hurt_dragon` applies them):

| Attacker → target | Damage × | Notes |
|---|---|---|
| player → animal | `damage_dealt` | as before |
| player → NPC dragon | `damage_dealt` | not if the NPC is *family*: a mother cannot be hurt by players of her own species |
| player → player | `damage_dealt` × `pvp` × target's `damage_taken` | new world ratio `pvp` (default 1; 0 = players cannot hurt, burn, slow or push each other) |
| NPC dragon or animal → player | target's `damage_taken` | creative mode still protects |
| NPC dragon or animal → NPC dragon | 1 | world ratios are about players |

**NPC dragons as fighters.** Every NPC dragon has a record on the server, `NpcDragon` (`Session.npcs`, by net id): its `Dragon`, its `StatusEffects` (burning, slowed, pushed), who hurt it last and when (for the brains of later tasks), the species that counts as family, and a callback for its death. Its health is its `Vitals` (the same bar a player has; it regenerates as a resting dragon's, nothing else drains). `NpcPilot` takes a speed factor and a push velocity so frost and water work on NPCs as on players. When an NPC dragon dies its body is left as a dead dragon (the Phase 7 corpse, sized by stage) and its node is removed; its owner is told.

**The mother** can now be hurt (not by her own young). If she dies, her nest is orphaned: no new mother comes for one in-game day. She does not fight back yet (task 5).

**Console.** `npc <species> [stage] [distance]` puts a still NPC dragon in front of you (a target to try bites, claws and abilities on); `npc` lists every NPC dragon with its health; `npc clear` removes the still ones. `setting pvp 0` switches PvP off.

**As built (task 1).**

- `CombatRules`: `dragon_centre`, `dragon_radius`, `bite_point` (biting a dragon, the teeth rise from the lowered mouth toward the target, up to half the neck's length over the back: a dragon standing higher on a slope is reached), `can_hurt`, `dealt_ratio`.
- `CombatService`: `dragon_targets(d)` (living dragons `d` may hurt), `can_hurt`, `dealt_ratio`, `hurt_dragon(target, amount, attacker)` (plain damage in, ratios applied) and `apply_damage` (amount already scaled; burning uses it). A bite takes the dragon or animal nearest the teeth (result `bit <name>` / `killed <name>`); a claw strike counts dragons in its `hit n, killed n`. `NetPlayer.dragon_hits` counts them. A dragon in reach also stops a bite from clinging to a tree.
- `AbilityService`: breath cones, shots and splashes go over `dragon_targets` (NPC dragons included, family and PvP respected); an NPC keeps burn, slow and push in its record; players as before.
- `NpcDragon` (`src/ai/npc_dragon.gd`), `Session.npcs`, `npc_of`, `add_npc_dragon(def, name, pos, yaw, stage, kind)`, `_update_npcs` (effects, regeneration after 10 s unhurt, death: body left, `on_death`, removed; still ones are moved here). Animals see every NPC dragon as they see players' (wolves go for small ones) and their bites go through `hurt_dragon`.
- `NpcPilot.speed_factor` and `knock`.
- `WorldSettings.pvp` (in `RATIOS`: saved, sent to clients, `setting pvp <ratio>`).
- `MotherService`: her record is kind `mother`, family = her species; `_died` drops her food and orphans the nest for `ORPHAN_DAYS` (1 in-game day; `mother on` forgets it); `mother` shows her health and says when a nest is orphaned.
- `NpcCommands` (`npc`), `NpcCommands.spawn_still`.
- Tests: `test_combat_rules` (+4), `test_world_settings.test_pvp_ratio`, `test_npc_dragon` (5), `test_npc_pilot` (+2), scenario `dragon_combat` (38 checks: bite, claw, creative mode, fire and burning, death and body, hatchling, family, water push, mother killed and orphan rule; screenshots still, burning, body), multiplayer test (BotA's claw hurts BotB by the claw's damage, BotB knows, not with `pvp` 0).
- Numbers seen: an adult fire dragon's bite takes 25 and its claw 18 from an adult earth dragon's 130 health (about 6 hits, 4 s of claws); a hatchling (25–33 health) dies of a bite or two; a second of fire takes ~25 and 20 more burning.

## Wild dragons (task 2)

**Territories** are worked out from the seed, never saved or sent (rule 2). The world is cut into territory cells (first guess 768 m). A hash of the cell decides whether it holds a dragon (about 2 in 5), its age stage (adult 50 %, adolescent 30 %, juvenile 20 %) and its lair: a dry, fairly flat spot near the cell's middle. Its species is one whose `home_biomes` include the biome at the lair (none: the cell is empty). Cells within 300 m of any nest site stay empty, so a new game does not start beside a wild adult.

**Spawning** follows the fauna pattern: `WildDragonService` (`Session.wild`, server) brings a territory's dragon in (at its lair) when a player comes within 600 m and removes it when none is within 900 m; at most 6 live at once. A killed one stays dead for two in-game days (remembered per cell for the run, not saved). Scenarios get none unless they ask (`wants_wild()`), like fauna and mothers.

**Brain.** `WildBrain` + `WildSenses` (plain, unit-tested), run through `NpcPilot`: rest at the lair, patrol (fly a circle round the territory, ~200 m out, 40 m up, a few times a day), come back and land. Later tasks add states to it. Console `wild` (list), `wild <species> [stage]` (one here, with its lair where you stand), `wild on|off`.

**As built (task 2).**

- `Territory` (`src/ai/territory.gd`): cell, lair (a point on the ground), species, stage, radius (half a cell, 384 m; used from task 4), `from_seed`, `brain_seed`.
- `Territories` (`src/ai/territories.gd`; plain): `territory_of(cell)` (cached; the cell's rolls come from `hash([seed, x, z, salt])`; up to 8 spots within 190 m of the cell's middle are tried for the lair: 2 m over the sea, not in a cave-mouth zone, at most 3.5 m of bump over 8 m, a biome some species is at home in; within 300 m of a nest the cell is empty), `nearest(from)`, `to_spawn(viewers, live, room, is_dead, new_cells)` (lair within 600 m of a viewer; at most 2 cells not seen before are worked out per call) and `is_out_of_sight` (no viewer within 900 m of the lair).
- `WildBrain` + `WildSenses` (`src/ai`; plain): `REST` (stands at the lair, the head looks another way every ~5 s, walks back if more than 1 m off), `PATROL` (8 legs round a circle 200 m out and 40 m over the lair, starting anywhere, either way round; a leg ends within 30 m of its point), `RETURN` (lands at the lair; then rests 4 to 8 in-game hours). The first round comes 0 to 8 hours after it is brought in. One that cannot fly walks a 40 m circle instead (only the console makes those).
- `WildDragonService` (`Session.wild`, server) + `WildDragon`: checks twice a second; brings a dragon in standing at its lair (`NpcDragon` kind `wild`, name "Wild dragon"), removes it when nobody is within 900 m, at most 6 from territories at once; killed, its cell stays empty for `DEAD_DAYS` (2 in-game days, for this run). `spawn_at(species, stage, at)` makes one that is not from the seed (not counted in the 6, its death not remembered; it goes like the others when nobody is near).
- Console `wild`: lists the living ones (state, health, next round) and the nearest territory; `wild <species> [stage]` makes one with its lair where you stand; `wild patrol` sends all on a round now; `wild go` moves you 30 m from the nearest lair whose dragon is alive; `wild on|off`.
- Scenarios get none unless `wants_wild()` returns true.
- Tests: `test_territories` (10), `test_wild_brain` (7), scenario `wild_dragon` (52 checks: the nearest territory is the same worked out again; its dragon is not there from 660 m, is there from 500 m, at its lair, the territory's species and stage; rests; `wild patrol`: takes off, flies the round, lands at the lair; removed from 1050 m and back again near; killed: body at the lair, no new one for two days, one after; `wild ice juvenile`; `wild off` and `on`; screenshots resting, patrol).
- Numbers seen (seed 1): 105 territories in the 441 cells of the middle 16 km square (about one per 2.5 km²; many cells are sea): 38 earth, 29 fire, 20 ice, 18 water; 44 adults, 34 adolescents, 27 juveniles. The nearest to the start is a fire adolescent 680 m away (lair at -401, 550). A round takes 83 s over flat ground and 110 s there (188 m out at most, 40 m over the lair); about 3 rounds an in-game day. A new cell costs 0.02 ms on average.
- Not yet: a wild dragon takes no notice of anything (tasks 3 to 5).

## Hunting and eating (task 3)

A wild dragon gets hungry and thirsty (two plain clocks in the brain, in in-game hours; it never starves). Hungry, it looks for an animal within its territory, flies there, lands, runs it down and strikes with claw and teeth (the players' reach, arc and damage through `CombatService`, with its own cooldowns), eats the corpse where it lies (it shrinks as a player's meal does) and goes home. It also eats corpses it finds, dead dragons included, and drinks at the nearest water. The mother's claw is the same NPC strike.

**As built (task 3).**

- **Clocks** (`WildBrain`): `hunger` and `thirst` run from 0 to 1 in 36 and 24 in-game hours (as a player's bars standing still) and stop at 1. It looks for food from 0.5 on and for water from 0.5 on: about one meal and two drinks a day. Brought in, it is somewhere between 0.1 and 0.6 on both. Eating takes hunger down by the food eaten ÷ its food bar (a deer, 60 food, is 0.6 for an adult); drinking by `drink_rate` ÷ its water bar a second (a full drink takes ~3 s). It stops at 0.02. After a hunt, meal or drink that came to nothing it does not try again for 2 in-game hours.
- **States** added to `REST`, `PATROL`, `RETURN`: `HUNT`, `EAT`, `TO_WATER`, `DRINK`. Resting, on its round or on the way home, a hungry dragon that knows of a corpse goes to eat it, else one that knows of an animal hunts it, else a thirsty one that has a drinking place goes there. Going anywhere (`_travel`): on the ground it takes off when the place is more than 70 m away, in the air it starts to land within 30 m (150 m for the lair), 25 m over the place while cruising.
- **Hunt**: it follows the animal (flying, landing toward it, running on the ground) and strikes whenever the service says claw or teeth would reach and are ready, in the air too, so it often kills in the landing swoop. It gives up after 90 s, or when the animal is gone. A kill makes the body its meal.
- **Eat**: it goes to the spot on its side of the body from which its lowered mouth is over it, faces it, and eats while the service says the mouth reaches (the players' rule, `FeedRules.FOOD_REACH`), until it has had enough or the body is gone. Standing there without reaching for 3 s (the body lies up a steep slope) it tries from a quarter turn round; after 30 s near the food without eating it gives up.
- **Drink**: the drinking place is 2 m into the shallows past the nearest shore (`Territories.water_along`: 16 directions from the lair, 24 m steps to 600 m, one direction a tick after it is brought in; none found: it never drinks). It lands or walks there, faces out over the water, and drinks while its lowered mouth reaches water (`FeedRules.can_drink`).
- **Service** (`WildDragonService._run`): fills `WildSenses` every tick (prey id and place, `prey_in_claw`, `prey_in_bite`, `claw_ready`, `bite_ready`; food id, place, `food_stand`, `food_in_reach`; `water`, `can_drink`); six times a second, and only while the brain wants food, picks the corpse (nearest within 150 m, inside the territory, not carried) and the animal (nearest within 200 m, inside the territory, no fish, none held in a mouth, none standing in water deeper than 0.8 m; kept until it is 60 m outside the territory). It applies `claw` and `bite` (`CombatService.npc_claw`, `npc_bite`), `eat` (the item's `left` goes down at `eat_rate`, as `Session._feed` does for a player) and `drink`.
- **NPC strikes** (`CombatService`): `npc_claw(npc)` hits every animal and dragon in the arc in front of the chest (`_claw_strike`, shared with the players' `claw`), `npc_bite(npc)` the animal or dragon nearest the teeth (not held, not carried); cooldowns and counts (`claws`, `bites`, `kills`) are on the `NpcDragon` record, which also runs the strike animations down. `claw_would_hit` and `bite_would_reach` tell a brain when to strike. The mother uses `npc_claw` (her sense is `threat_in_reach`).
- **Family both ways**: `CombatRules.can_hurt` now keeps a mother from hurting players of her species as well (her claw strikes all in its arc; her hatchlings stand in it).
- Console: `wild hungry`, `wild thirsty` (all of them, now); `wild` shows hunger, thirst, hunts, kills, meals, drinks and the drinking place.
- Tests: `test_wild_brain` (+10: clocks, fed it ignores food, a hunt of a fleeing deer with the kill eaten, eating its fill, stepping back from food under it, another side, food carried off, a failed hunt, the trip to the water, water it cannot drink at), `test_territories` (+1: `water_along`), `test_combat_rules` (family both ways), scenario `wild_hunt` (36 checks: drinking place known; fed, a deer is ignored; `wild hungry`: hunt, kill, body eaten, home; a dead dragon eaten to its fill; `wild thirsty`: to the water, drinks, home; screenshots eating, drinking).
- Numbers seen: an adult earth dragon kills a deer 90 m away in 14 to 25 s with three claw strikes (it catches it when the deer tires, or in the landing swoop), eats it in ~2.5 s, eats 70 food of a dead dragon's 360; water 100 m from the lair: there, drunk and back in under 2 minutes.
- Not yet: it does not hunt fish, carry food home, or guard a kill; other dragons standing in its claw's arc are hurt by the strike meant for the deer (the players' rule).

## Aggression by size (task 4)

`AggressionRules` (plain): how an NPC dragon takes another dragon, from the ratio of body sizes (other ÷ self, grown defs) and where they are.

| Other dragon is | Inside the territory (or within 40 m) | Elsewhere |
|---|---|---|
| much smaller (ratio ≤ 0.7) | attack | ignore |
| about its size | warn (face it, roar, step toward); attack if it stays 10 s or strikes | ignore |
| much bigger (ratio ≥ 1.3) | flee | flee if within 40 m |

Hit by anyone: fight back unless the attacker is much bigger; flee below 30 % health. A chase ends at the territory's edge (1.5 × its radius). Eggs are not attacked by dragons. Attacking: on the ground run in, claw and bite; in the air fly at the target and bite in passing; use the breath or shot when in reach and the ability bar allows. Fleeing: fly to the far side of the territory, or away from it if cornered. NPC dragons take each other the same way, so two wild dragons can fight.

All thresholds are numbers in one place (and per species where it matters, in `DragonDef`), so tuning is data.

**As built (task 4).**

- `AggressionRules` (`src/ai/aggression_rules.gd`; plain): `size_ratio` (the other's `body_length` ÷ its own, grown defs: by stage an adult sees a juvenile as 0.5, an adolescent as 0.75; an adolescent sees an adult as 1.33), `stance(ratio, inside, dist, provoked, health, flee_health)` → `IGNORE`, `WARN`, `ATTACK` or `FLEE` (the table above; *provoked*: no warning, and outside the territory too; below `flee_health` it flees whoever provoked it or is inside or near), `rank` (flee before attack before warn), `chase_over`. Numbers: much smaller ≤ 0.7, much bigger ≥ 1.3, near 40 m, sight 120 m (200 m for the dragon it is already busy with), a grudge lasts 30 s after the last hurt, a chase ends 1.5 radii (576 m) from the lair.
- Per species (`DragonDef`, group Temper): `flee_health` (0.3) and `warn_seconds` (10).
- `WildSenses`: `health`, `foe_id`, `foe_pos`, `foe_ratio`, `foe_provoked`, `foe_airborne`, `foe_in_claw`, `foe_in_bite`, `foe_in_ability`, `ability_ready`.
- `WildBrain`: `_react` runs before everything else, in every state. New states:
  - `WARN`: it lands, walks to 15 m from the other dragon, faces it, looks at it and snaps its jaws (`threat`; about once a second). After `warn_seconds` of it the state is `ATTACK`. If the other leaves the territory (and is further than 40 m) it goes home; coming back starts a new warning.
  - `ATTACK`: it runs at the other (flying first when it is more than 70 m away, as for prey), flies straight at one that is in the air, stands still when claw or teeth reach, and strikes: claw and bite in turn, 0.9 s between strikes (`STRIKE_PAUSE`). `ability` is set whenever the ability reaches and is ready. It keeps after the one it attacks outside the territory too, until that one or itself is 1.5 radii from the lair, the other is dead or out of sight, or it must flee.
  - `FLEE`: it takes off (runs if it cannot fly) for the point 0.8 radii beyond the lair from the other dragon; when it is there already, or the other is nearer to that point than itself, straight away from the other, 150 m at a time (so out of the territory if need be). After 6 s with nothing to flee from it goes home.
  - Counts `warnings`, `attacks`, `flees`; `foe` is the dragon it is busy with.
- `WildDragonService`: six times a second `_look_for_foe` picks the dragon that matters most (highest `rank`, then nearest) among all living dragons that are not eggs, players' and NPC alike, within sight; the one it attacks stays the one. A dragon within 60 m of its own species' nest is left alone unless it struck first (`NEST_PEACE`; until the mother fights, task 5). Every tick it fills the foe senses (in the air = more than 6 m over ground or water; `CombatService.claw_would_hit_dragon`, `bite_would_reach_dragon`; the ability's aim and reach), turns the head to the other dragon, and applies `ability`. `aggressive` (console `wild calm` / `wild fierce`) switches all of it off.
- **NPC ability use** (`AbilityService`): a breath is the `breathing` flag on the NPC's dragon (set by its service each tick): the server spends its bar and runs the same hit pass as for a player (`_breathe`, `_breath_hits` now take the dragon; animals, dragons, corpses and plants are affected alike). A breath starts with at least 20 % of the bar and goes on until it is empty. `npc_shoot` fires the projectile ability where the head points (the players' cost and cooldown; the service adds a 2.5 s pause between shots and aims the low arc with `AbilityRules.lob_pitch` at dragons within 30 m). An NPC's ability bar comes back at the species' `energy_regen` (0.2 a second), as a player's does without eating.
- Kills: `CombatService.hurt_dragon` counts a dragon killed by an NPC dragon on its record however it struck (claw, bite, breath, shot; not burning afterwards).
- Console: `wild calm`, `wild fierce`; `wild` shows warnings, attacks, flights and the dragon it minds.
- Tests: `test_aggression_rules` (6), `test_wild_brain` (+11: warned then attacked, a warned one that leaves, the much smaller attacked at once with strikes in turn and the ability, one in the air flown at, flight to the far side, cornered, fights back, flees the bigger attacker, gives up badly hurt, the chase limit, a dragon before a meal), `test_ability_rules` (+1: `lob_pitch`), scenario `wild_aggression` (37 checks: an earth adult warns the adult player, faces it from 15 m, does not strike; the player gone, it goes home; the player staying is attacked after ~9 s and hurt; struck, it attacks at once; a dragon 170 m off is no matter; a still juvenile in the territory is attacked without warning and killed, rocks spat; a wild juvenile flees from the adult player in the air; a fire adult warns an adolescent, attacks, breathes fire and sets it burning; `wild calm`; screenshots warning, attack, fleeing). The scenarios `wild_dragon` and `wild_hunt` run with `aggressive` off.
- Numbers seen: the first rock hits the standing player 0.3 s after the attack begins (45 of its 100 health); a still fire juvenile (45 health) 40 m from the lair is dead 3.7 s after it is seen; a fleeing ice juvenile is 70 m further off after 8 s.
- Not yet: nothing tells the player it is being warned but the dragon's stance (no sound, no HUD); no swoop from the air at a dragon on the ground (it lands and runs in); breath and shots go through terrain and trees as the players' do; tuning of the fight is task 7.

## Dangers at the nest (task 5)

Animals stop ignoring eggs: predators treat an egg as the smallest dragon (wolves come for it). The mother fights whatever threatens the nest: animals as now, and dragons that are not family within the guard range, whatever their size, as long as young are there; hurt by a dragon, she turns on it. A dead egg leaves broken shells. Mothers of wild dragons (wild eggs and young) wait for Phase 10.

**As built (task 5).**

- **Eggs as prey.** `FaunaService._step` puts players' eggs in the dragon list of the fauna simulation with `"egg": true`; `FaunaSim._sense` lets only predators see them (a deer or a fish takes no notice). A wolf takes an egg as it takes a hatchling (both 0.72 m long, under its `attack_dragon_below` of 1.2 m), from 30 m. Its bite goes through `CombatService.hurt_dragon` as before.
- **Predators close in** (`CreatureBrain.CLOSE_IN`): chasing, a predator slows to 2 × its distance to the target (not below its walking speed), so it stops at a still target instead of running past it.
- **Egg health** is 0.3 of the species' (30 fire and water, 33 ice, 39 earth; was 0.1): four wolf bites.
- **A killed egg** (`Dragon._process`, every machine): when the egg it draws is dead, it leaves `EggShells` in the broken form (node `BrokenShells`: a low bowl, a crushed ring and the cap upside down, lying round the spot; 90 s) and hides the egg until it lives again. No body is left (as before); the player starts as a new egg after the usual 5 s.
- **The mother fights dragons.** `AggressionRules.guards_against(from_nest, from_self, young, provoked, fighting)`: a dragon within `GUARD_RANGE` (40 m, measured in 3D so one flying over is no matter) of the nest while she has young; the one she fights is kept to `GUARD_CHASE` (80 m); one that hurt her in the last 30 s counts within 200 m of herself, with or without young. `MotherService._find_foe` (six times a second) picks among living dragons she may hurt (not her species' players), not eggs, not other mothers: one that hurt her first, then the nearest to the nest.
- `MotherBrain` state `FIGHT` (before everything else, in every state but `GONE`): she drops what she carries, runs at the dragon (flies at one in the air or further than 70 m), stands when claw or teeth reach and strikes with them in turn 0.9 s apart, and uses her ability when it reaches. No warning, whatever the size, and she does not flee. The dragon dead or gone, she goes back to her post (or goes on leaving). `fights` counts them; `mother` in the console shows bites, fights and the dragon she is at.
- **Shared with the wild dragons**: `NpcFight.look` (a `FoeView`: place, size ratio, provoked, in the air, in reach of claw, teeth and ability, the aim) and `NpcFight.act` (breath flag or shot, with the 2.5 s pause); `StrikeTurn` (claw and teeth in turn). `WildDragonService` and `WildBrain` use them; their behaviour is unchanged.
- **Nest peace** narrowed (`WildDragonService._at_its_nest`): wild dragons leave alone the young a mother feeds (egg, hatchling, juvenile) and the mother herself within 60 m of their own species' nest, unless they struck first. A grown dragon gets no shelter there any more. A wild dragon that comes within 40 m of a guarded nest (chasing a grown dragon, say) is attacked by the mother.
- Tests: `test_aggression_rules` (+1), `test_strike_turn` (2), `test_mother_brain` (+4: fights and returns, a dragon before an animal and before food, flies at one in the air or far off, fights back while leaving), `test_fauna` (+1: a wolf bites an egg, a deer ignores it), scenario `nest_danger` (33 checks: a deer ignores the egg; a wolf kills the unguarded egg, broken shell, no body, a new egg; with the mother the wolf is driven off and the egg lives; she kills a strange juvenile 22 m from the nest, attacks a strange adult at once, leaves one 65 m off alone until it hurts her, never minds her own juvenile; a wild adult 100 m off leaves juvenile and mother alone, a wild juvenile 25 m off is attacked and flees or dies, the player grown up is the wild adult's business; screenshots broken, fight).
- Numbers seen: the wolf's first bite on the egg 1.9 s after it appears 18 m away, the egg dead after 4.6 s; with the mother on guard the wolf runs before it bites (she is the nearer dragon once she runs at it, and it is faster than she is: 13 against 11 m/s); a still ice juvenile (50 health) 22 m from a fire nest is dead 2.5 s after it appears (claw, bite, fire).
- Not yet: nothing tells a visitor that a nest is guarded before the mother is on it; she fights visitors in a game with `pvp` 0 too; a wolf pack against one egg was not tried.

## Dragon parts (task 6)

A dead dragon holds parts (horns, claws, scales; per species in `DragonDef`, the items as content files). A dragon at the body can tear one off and carry it away; the body shows it. What parts are for comes later (nest materials and courtship gifts in Phase 10, maybe upgrades in Phase 11), so this task only makes them exist, be carried, dropped, saved and seen by other players. The item format is settled when the task starts (the food item system carries them unless that proves wrong).

As built:

- **Content.** `PartDef` files in `content/parts/` (`horn`, `claw`, `scale`): `shape` (one of `horn`, `claw`, `scale`: how the loose part looks, where on the body it sits, what the body loses), `mass` (kg from an adult: 6, 2, 1) and `size` (how much bigger than life it is drawn). `DragonDef.parts` says how many of each a dead one holds (default 2 horns, 4 claws, 6 scales; the registry checks the ids). A hornless species (`horn_length` 0) holds no horns.
- **Item format.** The food item system carries them. A dead dragon's `FoodItem` has `parts` (part id → how many are left); a loose part is a `FoodItem` with `part` and `part_of` (the species it came from) set and no food (`def` is null, `is_part()`); `scale` is the size of the dragon it came from. A part cannot be eaten (`FoodItems.nearest(..., FOOD)` skips it), is no corpse (animals, wild dragons, cooking and freezing pass it by) and does not rot. A body that rots or is eaten up takes the parts still on it with it.
- **Tearing off** (`CombatService._tear_part`, rules in `PartRules`). A bite (Mouse 1) at a dead dragon with nothing in the mouth tears off one part and holds it, as a bite picks up food. Which kind: the one whose place on the lying body is nearest the teeth over the ground (`PartRules.part_at`): horns at the head, claws at the four feet, scales at the middle of the body; when a kind is gone the next nearest. A loose part in reach of the mouth (2.5 m) is picked up before anything is torn off. A body that still holds parts is never picked up itself; stripped, it is carried if it is light enough (a small one), as before.
- **Carrying.** As food: held while the bite is held, dropped on the ground below the mouth when it is let go, weight `mass` × size³ (a hatchling carries an adult's horn).
- **The body shows it** (`DragonMeshBuilder` `missing`, `DragonModel.show_missing`, `FoodItems`). Every dragon now has a claw on each foot (a spike in the horn colour). A dead dragon is drawn without the horns and claws torn off it (the right horn first, the side that lies up), and each lost scale is a dark red bare patch on the flank that lies up (two rows, up to eight). The loose part is a spike (horn, claw) or a ridged plate (scale) in the species' colours (`PartMesh`).
- **Saves.** Entities format 3: bodies save `parts`, a loose part is an entity of kind `part` (part, dragon, position, scale, yaw). Bodies from format 2 have no parts left (`SaveMigrations._entities_2_to_3`). A carried part is saved as dropped, as carried food is.
- **Network.** The item record has three more fields (`parts`, `part`, `part_of`); protocol 9. Clients draw bodies and parts from the records they get anyway (EntitySync).
- **Console.** `parts` (what the nearest dead dragon still holds, loose parts about, what you carry, how many you tore off), `part <id> [species] [size]` (a loose part at your mouth). `dragoncorpse <species>` makes a body with all its parts.
- Tests: `test_part_rules` (13: what a body holds, the lying body's places, the mouth decides the part, the next nearest when a kind is gone, what is missing by shape, weight, part and body through save and item record, the save step, only food is found for eating, the stripped mesh and the part shapes), scenario `dragon_parts` (25 checks: a bite tears a part off into the mouth, the body holds one less and stays, the part is light, stays in the mouth, drops to the ground, is picked up again without tearing; a part cannot be eaten and does not rot; teeth at the horn, claw and scale places get a horn, a claw, a scale; twelve bites strip the body, both horns first at the head; a stripped adult gives nothing and is too heavy; body and part come back from a save; screenshots whole, horn, stripped, closeup, loose).
- Not yet: NPC dragons take no parts; a part is not shown on a player's HUD or named in the world (`parts` in the console tells); a real client tearing and carrying a part is for task 7's multiplayer test (the records are unit-tested); nothing uses parts (Phases 10 and 11).

## Play-test, multiplayer, balance (task 7)

Scenarios `chased` (a juvenile in an adult's territory is attacked, flees and gets away) and `fight` (an adult player kills a wild adolescent and eats it); the multiplayer test checks a wild dragon and a fight on a real client; numbers written down and held by a balance test (bites to kill by stage, time to flee, how many wild dragons a player meets per kilometre).

## Network and saves

No new entity kind: NPC dragons are dragons in the snapshots. Task 1 needs no new message (protocol stays 8; the `pvp` ratio travels with the world settings, and old saves without it read 1). Wild dragons are not saved (territories come from the seed; losses are forgotten on a restart). Task 2 needs no new message either: a wild dragon is spawned, moved and despawned on clients like any dragon. Nor does task 3: strikes, the lowered head and shrinking corpses already travel in the dragon states and item records. Nor task 4: an NPC's breath is the breath flag and look direction in its dragon state, its shots are the `projectile_fired` message players' shots use. Task 6 adds three fields to the item record (protocol 9) and a save step (entities format 3).

## Tasks

1. Dragons hurt dragons: one body for hits, bite and claw reach dragons, `NpcDragon` records with health, effects and death, the `pvp` ratio, the mother can be killed (orphan rule), console `npc`, scenario `dragon_combat`, multiplayer check.
2. Wild dragons: territories from the seed, `WildDragonService`, `WildBrain` (rest, patrol), console `wild`, scenario `wild_dragon`.
3. Hunting and eating: hunger and thirst clocks, hunt animals, eat corpses, drink; shared NPC bite and claw (`CombatService.npc_bite`, `npc_claw`), scenario `wild_hunt`.
4. Aggression by size: `AggressionRules`, warn / attack / flee toward players and NPC dragons, NPC ability use, chase limits.
5. Dangers at the nest: predators and eggs, the mother fights dragons and fights back, shells of a dead egg.
6. Dragon parts.
7. Scenarios `chased` and `fight`, multiplayer test, balance, docs.
