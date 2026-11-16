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
