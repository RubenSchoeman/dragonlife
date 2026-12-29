# Humans on foot (Phase 16)

Goal: castles are held by humans. Foot soldiers patrol, spot a dragon, raise the alarm, gather and fight it on foot, and run when they lose heart. Killed humans stay dead across saves and for every player. Archers are only stubs here (they fight on foot). Their bows come in Phase 17, knights in Phase 19.

The umbrella note `docs/design/castles.md` holds the decisions that span phases (units are creatures, garrisons are numbers until a player is near, saves, network). This note holds how Phase 16 builds them.

## Humans are creatures

- **`HumanDef extends FaunaDef`** (`src/humans/human_def.gd`, files in `content/humans/`, registry kind `humans`). A human is a `Creature` with a `HumanDef`. It runs in `FaunaSim`, is sent by `FaunaService` (roster and packed states) and is drawn by `CreatureView`. There is no second unit stack.
  - Behaviour `human` (a new `FaunaDef.BEHAVIOURS` entry). Body `biped` (a new body plan).
  - **Melee weapon = the hunting fields:** `bite_damage`, `attack_range` and `attack_interval` are the weapon's damage, reach and swing time. The fauna attack path (`CombatService.hurt_dragon(target, dmg, null)`) is reused.
  - `habitats` stays empty, so the wild spawner never makes humans. Only garrisons do (task 3), plus the `human` console command.
  - **`FaunaDef.find(id)`** looks in `fauna`, then `humans`. The roster on clients, corpses and food items use it, so a human id resolves everywhere.
- **HumanDef adds:**
  - `role` (`footman`, `archer`, later `knight`).
  - `weapon`, the look of the weapon (`sword`, `spear`, `axe`, `bow`); `shield` (bool).
  - `armour` (damage taken × (1 − armour)) and `breath_resist` (breath and ability damage × (1 − breath_resist)). Both are ratios, as rule 5 asks.
  - `sight` (m, for an adult dragon; it scales with the dragon's length: a hatchling is seen at a third of it).
  - `morale` (0..1: how much loss it takes before it runs, task 2).
  - `alarm_radius` (m): how far its shout carries.
  - `missile` (an ability id; Phase 17, empty now) and `mounted` (Phase 19).
  - Colours: `color_body` is the tunic, `color_belly` the trousers, `color_detail` the metal (helmet, blade, mail), plus `color_skin`, `color_hair`, `color_wood` (shaft, bow, shield).
- **Size.** About 1.75 m tall (`height` = top of the head), legs 0.85 m. An adult dragon stands ~3 m at the back, so a human reaches its belly. Scale 0.92–1.08.

## Body and animation (task 1)

- `CreatureMeshBuilder._biped`: flat-shaded, built in code like the animals.
  - Body mesh: torso (tunic), belt, hips, neck, head, a helmet (by role), eyes. Mail on the chest for footmen.
  - One leg mesh (thigh, shin, boot) hanging from each hip. One arm mesh (sleeve, hand) hanging from each shoulder.
  - Weapon meshes on the right hand (sword, spear, axe, bow), a round shield on the left forearm if the role has one.
- **The pose is a plain class.** `BipedPose.at(phase, walk, run, attack_t, attacking)` returns leg, arm and torso angles, so it is unit-tested headless (rule 4).
  - Walking: the legs swing opposite to each other, and the arms opposite to their own side's leg. Running swings wider and leans forward.
  - Attack: one swing per `attack_interval`. The weapon arm winds back over the shoulder (first 50 %), strikes down fast (next 15 %), and recovers. Spears thrust forward instead. The torso turns with the strike, and the shield arm stays raised while in `ATTACK`.
  - Dead: lies on its back (the fauna "on its side" turn, about x).
- `CreatureView` keeps a body-plan branch: quadruped and fish are unchanged, biped uses `BipedPose`. The view does not know about castles.

## Brain (task 2)

- `HumanBrain` (plain class) is called by `CreatureBrain.think` for behaviour `human`. It reuses `Creature` fields: `target` (the dragon's negative net id), `timer`, `attack_cooldown`, `home`.
- States (added at the end of `Creature.State`, so old numbers keep their meaning): `PATROL` (walk between courtyard spots or along the wall walk, pause), `ALERT` (seen a dragon: stop, shout, face it for ~1 s; the alarm reaches every human of the same castle within `alarm_radius`), then `CHASE` and `ATTACK` (the fauna ones), and `FLEE` (morale broken: run for the gate and away, come back calmer later).
- **Spotting** is by size: a dragon is seen within `sight × clamp(dragon_length / adult_length, 0.33, 1.5)`, and only within the castle's draw of attention (`home` + 120 m). A dragon flying high over the castle (above 60 m over the ground) is seen but not chased: the humans gather in the courtyard.
- **Morale:** a human flees when its health fraction drops below `1 − morale`, or when more than `morale` of its group lies dead nearby. Footmen 0.6, archers 0.4.
- **Ground:** humans walk on the castle, not through it. `CastleGround` (plain class) gives the standing height at (x, z): the plinth top inside the footprint (the courtyard), a wall top when the human is already up there (archers), and the terrain outside. Walls, towers and the keep block a move the way water and cliffs do (`Creature.blocked`). The way in and out is the gate.

## Garrison (task 3)

- `CastleGarrison` (plain class) per castle: counts per role, worked out from `CastleDef.garrison` and the save's differences.
- `GarrisonService` (server): for every castle within 600 m of a player, the garrison's humans are spawned in the courtyard (footmen on the open spots, archers on the wall walk), up to the live cap (60 humans for the whole server, nearest castles first). Beyond 900 m of every player, live humans are folded back into the counts (a hurt human comes back whole). Hysteresis prevents spawn-despawn flicker.
- Every live human remembers its castle (`Creature.castle`, the site id) and role. Its death lowers the count at once.

## Saves and sync (task 4)

- `castles.json`, a new kind in `WorldSave` and `SaveMigrations.STEPS`. It stores only castles that differ from the seed: `{id: {"garrison": {role: count}}}`. A missing file means every castle is full. Later phases add segment damage, the cleared flag and clocks to the same record.
- Castle state is sent the `EntitySync` way: a versioned record per castle (garrison size per role) to peers within 1500 m. Humans themselves go through the fauna roster and states like any animal.
- Multiplayer test: two clients see the same humans fight; a human killed by one is gone for the other.

## Death (task 5)

- A human dies into a corpse (food: meat, small) and gives XP for the kill (`XpRules`, a `human` entry in the levelling content).
- Scenario `garrison`; wiki page `docs/wiki/humans.md`.

## Performance

- A human costs what an animal costs (brain at 4/s through the fauna throttle, motion at 10/s). With the cap of 60, that is ≤ 0.25 ms per tick of the server.
- A biped view has 7 moving parts (2 legs, 2 arms, weapon, shield, body). Meshes are cached per role and drawn by the shared fauna material.

## Testing

- Unit: `HumanDef` content (`problems()`), `BipedPose`, the biped meshes, `HumanBrain` choices, `CastleGround`, `CastleGarrison`, the `castles.json` round trip.
- Scenarios: `human_body` (task 1, the look and swings, screenshots), `garrison` (task 5), and the `mp` test.
- Console: `human <role> [count]` (spawn in front of you), `humans` (list near), `garrison [id]`, `garrison fill|empty [id]`.

## As built — Phase 16

### Task 1: HumanDef, biped body, swings (2026-11-16)

- `HumanDef` (`src/humans/human_def.gd`, kind `humans`; see `docs/ADDING_CONTENT.md`): `footman` (sword and round shield, kettle helmet, mail, armour 0.2, 60 hp, 6 damage per 1.2 s, reach 1.9 m, morale 0.6) and `archer` (bow, hood, armour 0.05, 45 hp, 4 per 1.1 s, sight 130 m, morale 0.4). Both walk 1.4 m/s and run 5.5–6 m/s. `damage_taken(amount, breath)` holds the armour rule (used from task 2 on).
- `FaunaDef.HUMAN`, `FaunaDef.BIPED`, `FaunaDef.find(id)` (animals, then humans). The client roster, food items and corpses use `find`. The registry checks humans' `problems()`, their meat food and cry, and that no animal has the same id. Garrison roles are not checked yet: the `castle` style names knights (Phase 19).
- `CreatureMeshBuilder._biped`: hips, torso, belt, mail, neck, head (eyes, nose), a helmet (kettle: dome and two-sided brim; cap; hood; or hair), legs (thigh, shin, boot), arms (sleeve, mail or bare forearm, hand); the weapon in the right arm's mesh (sword, spear, axe, bow), the shield on the left. `half_width` 0.12 m (lying).
- `BipedPose` (`src/humans/biped_pose.gd`): walking swings legs against each other and arms against their own leg; running swings wider and leans forward; an attack plants the feet, holds the shield up (0.5 rad, facing forward and a little up) and swings: wind-up over the shoulder (50 %), a strike 2.6 times as fast (15 %), recovery; a spear draws back and thrusts 0.28 m forward.
- `CreatureView`: a biped branch (hips at `leg_length`, arm pivots at the shoulders); the swing loops at `attack_interval` while the state is `ATTACK` (not yet in step with the server's hits); dead humans lie on their back. `pose_now()` for scenarios.
- Until task 2 humans use the grazer brain: they wander and run from dragons.
- Console: `human <role> [count] [distance]` (spawn facing the dragon), `humans` (list the nearest).
- Tests: `tests/unit/test_humans.gd`; scenario `human_body` (server spawn reaches the client's fauna layer, a row of poses; screenshots `row`, `swing0..2`, `beside_dragon`).

### Task 2: HumanBrain, CastleGround, gate ramp (2026-11-16)

- `HumanBrain` (`src/humans/human_brain.gd`), called by `CreatureBrain.think` for behaviour `human` (before the "scared by an ability" run, which humans skip).
  - `PATROL`: walk to a random courtyard spot of its castle (`Creature.castle`, the site id), pause 2–7 s (`IDLE`), on; blocked → next spot. Without a castle: within 12 m of home.
  - Spotting: nearest dragon within `sight × clamp(length / 2.4, 0.33, 1.5)` and within 120 m of home (`LEASH`), or any dragon within 8 m.
  - First sight: `ALERT` 1 s (stop, face, shout). FaunaSim spreads the shout to every human of the same castle (or the same group, without one) within `alarm_radius`: they run to where the dragon was for 20 s (`alarm_id`, `alarm_pos`, `alarm_time`). A "shout" event plays the human's cry.
  - Then `CHASE` (run, by the gate if needed) and `ATTACK` within `attack_range × scale + dragon length / 2`, and within 3 m up or down. A dragon over 60 m above the ground is watched from the courtyard's middle (`ALERT`), not chased.
  - `FLEE` when broken (health fraction < 1 − morale, or the group's dead share > morale): out through the gate when inside, else away; back to patrol 4 s after the dragon is past `calm_distance`.
  - `route()`: when one end is inside the footprint and the other outside, the way goes by the yard side of the gate and the ramp's foot.
- `CastleGround` (`src/world/castle_ground.gd`): standing height on a castle (see Decisions); `WorldCreatureTerrain` uses it, so animals are kept out by the plinth and walls too.
- Gate ramp: `CastleGround.ramp_size/ramp_frame`, `CastleMeshes.ramp_points` (drawn, and a collision hull). Plants keep off it.
- `CreatureMotion`: humans step up 0.4 m at any pace, never down more than 2.5 m.
- Armour: `FaunaSim.damage(id, amount, killer, breath)` applies `HumanDef.damage_taken`; abilities and burns pass `breath = true`. The group's dead are counted for morale.
- Console: `human` spawned within 100 m of a castle's middle belong to it (`humans` shows "of <id>").
- Tests: `tests/unit/test_human_brain.gd` (ground, walls block, out and back by the ramp, deer kept out, sight by size, alert → chase → attack, high dragon, morale, patrol spots, route by the gate, the alarm, armour, a sally of four that strikes and breaks); scenario `human_fight`.
- Known: the attack swing is not in step with the server's hits; humans inside the castle chasing a dragon on a wall stand at its foot; a human hurt from beyond its sight does not turn on its attacker unless it sees it.

### Task 3: garrisons (2026-11-16)

- `CastleGarrison` (`src/humans/castle_garrison.gd`): `full` and `left` per role (from `CastleDef.garrison`), `died`, `fill`, `empty`, `lost()`, `differs()` (for task 4's save), `roles()` (footmen first).
- `GarrisonService` (`src/humans/garrison_service.gd`, plain class; `FaunaService.garrisons`, updated once a second): castles within `ENTER` 600 m of a player get their missing humans, nearest castles first, up to `CAP` 60 live; castles with live humans past `LEAVE` 900 m of every player are folded back (removed, counts kept). `died(c)` (from FaunaService's "died" event) lowers the count only for a live garrison human; animals' deaths go on to the spawner as before.
- Posts: `HumanDef.post` (`yard`: shuffled courtyard spots; `wall`: the wall walk, spread round the walls). `HumanBrain.next_spot` keeps a wall human within 3 m of its post.
- Morale: `FaunaSim.castle_losses` (site id -> dead share); the larger of it and the group's loss counts.
- Console `garrison [fill|empty] [id]`, `garrison on|off`. Scenarios turn garrisons off unless they want fauna (`ScenarioRunner`).
- Tests: `tests/unit/test_garrison.gd`; scenario `garrison` (spawned near, archers on walls, empty and fill, folded far away).

### Task 4: saves and sync (2026-11-16)

- `castles.json` (`WorldSave.castles`, `SaveMigrations.STEPS["castles"]`, format 1): `{id: {"garrison": {role: count}}}` for the castles whose garrison differs. Missing file (older saves): every castle full.
- `GarrisonService.to_save/from_save`: loaded records wait in `_saved` until `garrison_of` first makes that castle's garrison (counts kept within 0..full, unknown roles dropped); records of castles not looked at are saved again unchanged.
- `CastleGarrison.version` goes up with each change. `EntitySync._sync_castles` (once a second) sends changed castles within `CASTLE_RANGE` 1500 m to each client; `castle_sync` fills `EntitySync.castles` on the client. `garrison` on a client shows that record.
- Multiplayer test (`tests/multiplayer/mp.gd`, `_humans`): two footmen strike BotA; both bots see them; one killed is gone for both; a castle's count reaches BotA (the test widens `castle_range`).
- Tests: `test_garrison` (save keeps only changed castles, records wait, bad numbers; `castles.json` round trip, old saves, newer format refused).

### Task 5: death, XP, wiki (2026-11-16)

- Corpses already came from task 1 (`FaunaService.corpse_of`: meat, `fauna = footman`/`archer`, rots in 10 minutes).
- XP: `LevelRules.creature_kill_xp(def, hunted)` = the mass rule × `LevellingDef.xp_human_factor` (1.25) for a `HumanDef`; `FaunaService` uses it for every kill. A footman gives 53 XP, an archer 47 (an 80 kg deer 40).
- Scenario `garrison` extended: two footmen killed by the dragon leave meat corpses and give the XP; the count drops by two; away 1.2 km and back, two fewer are about.
- Wiki: `docs/wiki/humans.md` (garrison, how they fight, killing them, a generated `humans` table, console); a "Killing a human" XP row; the castles page links to it.

# Knights (Phase 19 addendum)

Goal: knights are the castle's best soldiers. They ride out with a lance, charge a dragon at a gallop, wheel round and charge again, and fight on with a sword when their horse dies. Plate and a shield make them hard to hurt, and fire does little to them. An adult dragon beats a knight with real effort; a juvenile should flee.

Knights are humans like the others: a `HumanDef` (`content/humans/knight.tres`), mounted on a stable horse (Phase 18). Every way they are tougher is a ratio on `HumanDef` (rule 5); no code asks "is this a knight?".

## Content and look (task 1)

- **`knight.tres`:** role `knight`, `mounted`, about 200 health, `armour` 0.55, `breath_resist` 0.5, morale 0.9 (it almost never runs), slower on foot (plate). Its main weapon is the `lance` (the hunting fields: damage, reach, swing time while mounted); task 2 adds the charge and the sword.
  - An adult's bite (25) does 11 to it; fire (20 per s) does 4.5 per s. A footman takes 20 and 20.
- **New looks** (data, any human may use them):
  - `plate` (bool): a breastplate and backplate over the tunic, pauldrons on the shoulders, plated forearms and greaves. `color_detail` is the steel; `color_body` shows as a tabard below the breastplate and on the shield.
  - Helmet `great`: a flat-topped great helm over the whole head with a dark eye slit.
  - Weapon `lance`: a 3.6 m shaft with a cone guard (vamplate) by the hand and a steel point. It points forward from the hand. A lance needs `mounted` (`problems()`).
  - Until task 2 a lance is posed like a spear (held forward, thrust).
- **Stables:** the big `castle` style keeps 2 riders, 2 horse archers and 2 knights mounted, so its `stable` goes 6 → 8 (two spare horses stay in the stalls). The fort has no knights.
- **Registry:** every garrison role must now be a `HumanDef` (or the stable's `horse`); an unknown role is a content problem.

## Charge, shield and sword (task 2)

- **Lance charge** (`KnightCharge`, a plain class used by `HumanBrain` for a mounted human with a `lance`):
  - Run-up: when the dragon is near, the knight rides away from it to `charge_run_up` (~35 m) if closer, turns, and gallops straight at where the dragon is.
  - The pass: when its lance point comes within reach of the dragon at speed over `charge_min_speed` (~9 m/s), it strikes once: `charge_damage` × speed / full gallop. It does not stop; it rides on through for ~20 m, wheels round in a wide turn and charges again.
  - A dragon in the air above lance reach is not charged; the knight waits at a canter below it, as riders do.
  - Fields on `HumanDef`: `charge_damage`, `charge_min_speed`, `charge_run_up`.
- **Shield:** `shield_block` (0..1) and `shield_arc` (degrees each side of straight ahead). A hit from a dragon within the arc in front of the human's facing is × (1 − `shield_block`); breath too. Knights 0.5 over 60°. Footmen and riders keep 0 (no change) until balance asks.
- **Sword on foot:** `foot_weapon` with `foot_damage`, `foot_range`, `foot_interval`. A knight without a horse (its horse dead, or none left in the stable) fights with these, swinging like a footman. The view draws the lance while riding and the sword on foot (two right-arm meshes).
- Sound: the charge's hit plays the shout cry and the bite-hit sound the dragon already hears.

## A few per castle, balance, wiki (task 3)

- `castle` 2 knights (already in its garrison), `fort` 1. **Regrow last:** a `HumanDef.regrow_rank` (knights highest) that Phase 20's regrowth reads; `CastleGarrison.roles()` orders by it.
- XP: a knight is worth more than its mass says: `HumanDef.xp_factor` (default 1; knight ~2), on top of `xp_human_factor`.
- Scenario `knight`: a knight charges an adult, wheels and charges again; hits from the front are blocked; fire hurts it little; kill its horse and it fights on foot with a sword; an adult kills a knight with real effort (it takes a beating), a juvenile loses.
- Balance numbers are set in this task and written into "As built".
- Wiki `humans.md`: knights, the charge, how to fight one (from the side or behind, bite rather than burn, kill the horse).

## Performance

- Nothing new per tick beyond `HumanBrain`'s branch: the charge is a few vector sums at the brain's 4/s. Knights are 2 per big castle.

## Testing

- Unit: knight content and `problems()` (lance needs mounted), the looks build, the armour numbers, garrison roles in the registry (task 1); `KnightCharge` (run-up, pass, strike once, wheel, re-charge), shield arc and block, foot weapon (task 2); regrow rank and XP (task 3).
- Scenarios: `human_body` gets a knight in its row (task 1); `knight` (task 3); `cavalry` and `stable` still pass with the bigger stable.

## As built — Phase 19

### Task 1: knight content (2026-11-17)

- `content/humans/knight.tres`: 200 health, `armour` 0.55, `breath_resist` 0.5, morale 0.9, sight 120 m, walk 1.3 / run 4.5 m/s, 115 kg, `mounted`, `lance` 12 per 1.4 s with reach 3.2 m (a placeholder until task 2's charge), shield, red tabard and steel.
- `HumanDef`: `plate` (bool), helmet `great`, weapon `lance`; `problems()`: a lance needs `mounted`.
- `CreatureMeshBuilder._biped`: plate = a breastplate over a tabard skirt that hangs below the hips, pauldrons, steel upper arms, forearms and hands, steel thighs, greaves and shoes; a plated human's shield face is its tabard colour. Great helm: an 8-sided flat-topped cylinder with a dark eye slit. Lance: 0.9 m of butt behind the hand, a cone guard, 2.5 m of shaft and a point (3.65 m).
- `BipedPose`: a lance is posed as a spear until task 2.
- `castle.tres` `stable` 6 → 8. The registry checks garrison roles are humans; `GarrisonService` lost its "knights later" skip comment (the skip stays for unknown roles).
- Console: `human knight` and `rider knight` work as for any role.
- Known: a save made before this keeps the castles it changed at their old stable count (6 horses: every mounted man rides, no spare).
- Tests: `test_humans` (knight content and its ratios, a lance needs a horse, plate/great helm/lance meshes, every role a human, stables hold every mounted man and spare); scenario `human_body` adds a standing and a thrusting knight and a `knight` screenshot.

### Task 2: charge, shield and sword (2026-11-17)

- `KnightCharge` (plain, `src/humans/knight_charge.gd`): phases on `Creature.charge` (none, run-up, charge, pass, wheel). Run-up: away from the dragon bent 0.5 rad to one side (by id) until `charge_run_up`; wheel: turn ≤ `WHEEL_RATE` 1.2 rad/s until within 0.35 rad of the dragon, or, with the dragon inside its turn circle (radius speed / `WHEEL_RATE`, `inside_turn`; it would circle it for ever), back to the run-up; charge: gallop at it, following ≤ `CHARGE_RATE` 0.8 rad/s (with `LANCE_ARC` 0.8 a step aside on the ground does not make it miss: measured 2026-12-29, an adult gets ~2 m aside); pass: straight on to 20 m, then wheel. A miss (dragon behind, within 20 m) is a pass too. A dragon more than `STRIKE_HEIGHT` (3 m) over the saddle: wait below it (canter, a walk within 15 m) and start again with a run-up.
- `HumanBrain._fight` hands a mounted lance-bearer to `KnightCharge` unless it or the dragon is inside its castle's walls (then the old rider thrust, 12 per 1.4 s). `FaunaSim._strike_gap` is INF while charging (no slowing, no fan).
- The strike: `FaunaSim.step` checks `KnightCharge.hits` every step in the charge phase (speed ≥ `charge_min_speed`, the dragon within 0.8 rad of straight ahead, `HumanBrain.in_reach` from the saddle); a hit is a `bite_dragon` of `charge_damage` × speed / the horse's gallop plus a `shout` event (its cry), and the phase becomes pass.
- `knight.tres`: `charge_damage` 40, `charge_min_speed` 9, `charge_run_up` 35, `shield_block` 0.5 over 60°, sword on foot 14 per 1.3 s, reach 1.4 m. In the unit test a knight on open ground strikes a standing dragon every ~5.5 s at full gallop (40 each, ~7 per s).
- Shield: `HumanDef.shield_factor`; `FaunaSim.damage`/`FaunaService.damage` take `from` (bites and claws: the dragon's position; breath: the mouth; shots: the impact). Burns and the grip of a held body are not blocked.
- Weapon in hand: `HumanDef.held_weapon`/`strike_damage`/`strike_range`/`strike_interval(on_horse)`; `HumanBrain.strike_range(c)`; `FaunaSim._attack` and `in_reach` use them.
- Look: the lance is carried tipped up (`LANCE_CARRY` 0.6) while riding and couched level with the shield up and the body leaning in when galloping (> 6 m/s) in the chase state (`BipedPose.riding(..., couched)`); `CreatureMeshBuilder` gives a human with a `foot_weapon` an `arm_r_foot` mesh, and `CreatureView` shows it instead of the lance arm when not riding.
- Tests: `test_knight` (numbers and problems, shield arc and damage from the front/back, the charge strikes once a pass and comes again, a close dragon is ridden off from first, a strike needs speed and the dragon ahead, a flyer is waited under, the sword on foot, the couched pose and the sword arm). The `knight` scenario is task 3.

### Task 3: a fort knight, regrow rank, XP, balance (2026-11-17)

- `fort.tres`: 1 knight; `stable` 4 → 5 (3 mounted men, 2 spare).
- `HumanDef.regrow_rank` (footman and archer 0, rider and horse archer 1, knight 2) and `HumanDef.xp_factor` (default 1; knight 1.6). `CastleGarrison.roles()` orders catapults first, then humans by rank (footmen first within a rank, then by name), horses last; a castle short of the 60-cap room loses its knights first. Phase 20's regrowth reads the same order.
- XP: `LevelRules.creature_kill_xp` × `xp_factor`: a knight 100 (a footman 53). The wiki table uses the same rule.
- 2026-12-29 (`fix/test-overhaul-bugs`): on the flat test level the fixed knight charges every ~8 s and no sidestep works; the scenario's bot now flies over each charge and drops on the knight when it waits below: an adult wins in ~98 s, two charges taken, down to ~37 %. The owner kept the balance as it is, to be play-tested.
- Balance: `charge_damage` 40 → 30 (three full hits no longer kill an adult outright). Measured in scenario `knight` (fire adult, 100 health): a bot that dodges every other charge, bites the horse while it wheels and finishes the knight on foot wins in ~23 s down to ~70 %; one that dodges nothing would lose a third of its health a pass. A juvenile (45 health) is dead after two charges. Bite 25 → 11 on plate from the side, 5.6 from the front; a second of fire 4.5 (a footman 17.6).
- Scenario `knight`: the charge (three strikes at a standing adult, riding 40+ m out between them), shield and plate numbers, fire, the sword on foot, an adult's fight and a juvenile's. `cavalry` counts riders by role (the fort's knight is mounted too).
