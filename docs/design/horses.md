# Horses (Phase 18)

Goal: wild horse herds roam the plains and are worth hunting; castles keep tame horses in a stable; footmen and archers ride them, chase a dragon across open ground and fall back to fighting on foot when the horse dies. **Play-test: hunt a wild horse; riders chase you across a plain; kill a rider and watch the horse run off.**

The umbrella note `docs/design/castles.md` holds the cross-phase decisions: units are creatures (decision "Units = creatures"), mounted units are two creatures linked by `mount_id` (decision 6), garrisons are numbers until a player is near (decision 5).

## Horses are animals (task 1)

- **`content/fauna/horse.tres`**, a plain `FaunaDef`: behaviour `grazer`, body `quadruped`. No new class: everything a horse needs is data plus two new fields any animal can use.
  - Size: 2.3 m nose to rump, 1.75 m at the back, legs 0.95 m (a deep barrel), head 0.36 m, scale 0.9–1.1. An adult dragon (about 3 m at the back) stands over it.
  - Movement: walk 1.6 m/s, gallop 15 m/s (deer 11, wolf 12): the fastest thing on the ground, so a juvenile cannot run one down; a flying dragon can. `turn_rate` 2.5 (wide turns at speed).
  - Senses: flees at 60 m, calms at 110 m; runs 20 s, then rests 10 s. Big open plains, so it sees you coming.
  - Life: 120 health, 350 kg, 140 meat. Heavier than an adult carries (`carry_capacity` 120–180): eaten where it falls, or dragged by nothing. A big meal.
  - Herds: 4–9 animals, `group_radius` 18 m, `home_radius` 150 m.
  - Where: plains 12 per km² (a herd every ~0.5 km²). Plains only.
- **New `FaunaDef` fields** (default off, so other animals are unchanged):
  - `neck_rise` (m): how much higher the head is carried than the back's top (default 0). A horse holds its head up on a long neck: 0.45.
  - `herd` (bool): when one member flees a danger it saw, the whole group flees from that same point, even members that have not seen it. Horses: true.
- **Body feature `mane`** (`FaunaDef.feature`, in `CreatureMeshBuilder._quadruped`, like antlers and tusks): a ridge of dark hair along the top of the neck and a forelock, upright ears, and a long tail hanging from the rump in `color_detail`. The body mesh stays one mesh.
- **Herd alarm** (`CreatureBrain._flee`, `FaunaSim._group_centres`): a grazer that sees a threat itself records it (`Creature.spooked_by`, INF when it does not). The group record carries one spooked member's threat point; `CreatureSenses.herd_alarm` gets it. A `herd` animal with no threat of its own but a herd alarm flees from that point as if it saw it at `flee_distance`. The alarm lasts only while some member still sees the threat itself (no member keeps another running forever).
- **Look:** the quadruped legs already swing in diagonal pairs with a stride of 2.2 leg lengths; a horse's long legs give a long stride at the gallop. The cry is the deer's bleat for now (`cry_bleat`; a whinny is a sound task for later).
- Console: `spawn horse [count]` (exists). Scenario `horses`: a herd spawns on plains, is drawn with its mane and long legs (screenshots), one member that sees the dragon sets the whole herd running, horses outrun a deer, a dead horse leaves a 140-meat corpse. Unit tests: the herd alarm in `test_fauna`, the horse in the shipped content.

## Tame horses (task 2)

- A castle style lists `stable` (count of tame horses) in `CastleDef`. `CastleGarrison` counts horses like a role (`horse`), saved and synced as the other roles are.
- A tame horse is the same `horse` creature with `castle` set: it does not flee to the wild, it stands on the courtyard spots near a seeded stable corner (a simple open-sided shed mesh in `CastleMeshes`), and when frightened it runs to the far side of the courtyard, not out.

## Mounted humans (task 3)

- `Creature.mount_id` on both: the rider points at its horse and the horse at its rider.
- The horse moves; the rider's `HumanBrain` decides (want_dir, want_speed) and `FaunaSim` hands its wishes to the horse (gallop instead of run). The rider's position is the saddle (horse position + its back height), its state is sent as usual, and the view draws it sitting (`BipedPose` riding pose: legs forward and apart).
- The rider dies → the link breaks; the horse becomes wild (`castle` cleared, `group` new) and flees.
- The horse dies → the link breaks; the rider drops to the ground and fights on foot.
- Riders strike down from the saddle with more reach (melee) or shoot from it (archers, with the speed spread they already have).

## Cavalry in the garrison (task 4)

- `HumanDef.mounted` (exists) marks a mounted role: `rider` (a footman on a horse) and `horse_archer`. A castle's mounted roles take horses from its stable when they spawn; with no horse left they spawn on foot.
- Mounted units sally out farther (they chase a dragon across the plain, up to ~400 m from the castle) and come back.
- Scenario `cavalry`; wiki `docs/wiki/humans.md` (riders) and `docs/wiki/animals` page for horses.

## Performance

- A horse costs what a deer costs. A mounted pair is two creatures but one brain decision that matters; the horse skips its own brain while ridden.
- The herd alarm adds one Vector3 per group to the existing group pass: no new loop.

## Testing

- Unit: herd alarm (a member that sees nothing still flees; the alarm ends when none sees the threat), shipped horse content, the riding link rules (task 3), `CastleGarrison` horses (task 2).
- Scenarios: `horses` (task 1), `cavalry` (task 4); `mp` when the mount link is sent (task 3).

## As built — Phase 18

### Task 1: wild horse herds (2026-11-17)

- `content/fauna/horse.tres`: 2.3 m long, 1.75 m at the back, legs 0.95 m, head 0.36 m, bay with a black mane and tail; walk 1.6, gallop 15 m/s, turn 2.5 rad/s; flees at 60 m, calm at 110 m, runs 20 s, rests 10 s; 120 health, 350 kg, 140 meat; herds of 4–9 (`group_radius` 18, `home_radius` 150); plains 12 per km²; cry `cry_whinny` (new sound: a falling, trembling saw).
- New `FaunaDef` fields `neck_rise` (horse 0.45 m) and `herd` (horse true); feature `mane` (`CreatureMeshBuilder._mane`: a ridge of hair along the neck, forelock, ears, a tail hanging from the rump; the stub tail is skipped).
- Herd alarm as planned: `Creature.spooked_by`, the group record's third entry, `CreatureSenses.herd_alarm`, `CreatureBrain._flee`.
- Kill XP cap `LevellingDef.xp_max_kill` 50 (see DECISIONS): a horse gives 50 XP (hunted 100). The wiki table generator uses `LevelRules.kill_xp`.
- Adding the horse shifts the spawner's per-cell rolls for the kinds after it (lizard, rabbit, wolf): which cells hold them changed. Not saved, so no migration.
- Scenario `horses` (plains near the spawn: a horse beside a deer, a close view, a 5-horse herd where only one is within 60 m runs as one at 15 m/s, a dead horse leaves 140 food). Unit tests in `test_fauna` (herd alarm in the brain and the sim, the horse's look and speed) and `test_level_rules` (the cap). Wiki `food-and-hunting.md`.

### Task 2: tame horses at castle stables (2026-11-17)

- `CastleDef.stable` (castle 6, fort 3) is the garrison role `horse` (`CastleGarrison.HORSE`): saved, synced and folded like the other roles; spawned last (short of the live cap, people first). A dead horse lowers the count but not `lost()` (morale), and a castle with only horses left is cleared. Older saves have no `horse` key: a full stable, no migration.
- `CastleLayout._find_stable` (own seeded random numbers, the rest of the layout unchanged): a courtyard corner away from the gate and the catapults; `stable_spots` = the `stable` open spots nearest it (clear of catapults and the gate by 6 m); `stable` = the shed box over up to 4 of them, grown spot by spot while clear of the stone (3.2 m high). The shed (`CastleMeshes._stable`: four posts, a plank roof, a hay rack along the wall side) is only a look: nothing collides with it.
- Spawn: `GarrisonService.post` puts horse n at `TameBrain.stall(l, n)` (a stable spot, 1.2 m aside past the spots); the stable's horses are a group of their own (their herd), not the men's.
- `TameBrain` (new plain class; `CreatureBrain.think` uses it for any non-human creature with `castle` set whose castle is known, `FaunaSim._sense` gives it `s.castle`): calm, it grazes (55 %) or walks to another stall; a danger (a hit, a dragon or predator within `flee_distance`, or the herd alarm) sends it to the courtyard spot farthest from the danger that it can reach in a straight run clear of the keep and towers (`refuge`, `clear_run`; a new refuge only when starting, blocked, or one 8 m farther opens), speed ≤ 1.5 × distance, and there it stands facing away. Out of the castle (not expected) it routes in by the gate.
- Console: `tpcastle … stable` (the courtyard spot farthest from the stable), `castle info` lists the stable; `garrison` shows `horse n/m`.
- Scenario `stable` (the fort near the spawn: 3 horses by the shed, a dragon landing by it sends every horse off across the courtyard and none leaves the castle, a dead horse leaves a corpse and stays gone after folding). Unit tests `test_tame_brain` (layout, shed mesh, brain, in the sim) and `test_garrison` (counts, morale, cap order, the herd group, stalls).
- Known: in the fort the keep hides the far corner from the stable, so horses run ~18 m (to the far side they can see) rather than across the whole courtyard.

### Task 3: mounted humans (2026-11-17)

- `Creature.mount_id` on both; `MountRules` (new plain class): `mount`, `saddle` (horse position + 0.97 × its back height), `seat` (the rider takes the horse's place, heading, speed and `blocked`), `command` (the rider's wishes to the horse: speed 0 stays; a walk is the horse's walk in step; faster is a gallop, half when the rider is tired; chasing a dragon the gallop is ≤ 1.5 × the distance left before it can strike, down to 30 %; the horse's state mirrors flee/chase), `unlink`, `go_wild`.
- `FaunaSim.step`: a ridden horse does not sense or think (its timers still count); a rider thinks, then commands its horse; a rider is not moved by `CreatureMotion` but seated on its horse after the horse moves. `_partner` breaks a link whose other half is gone, dead or held in a dragon's mouth; `damage` and `remove` break it too.
- Rider dies, held or removed → the horse goes wild: `castle` cleared, a new group, `home` where it is, state FLEE running on the way it was going; its own senses then keep it running while a dragon is within its calm distance. Horse dies → the rider drops to the ground and fights on foot.
- Reach: `HumanBrain.in_reach` and `FaunaSim._attack` give a rider `REACH` 1.2 m more and `STRIKE_DOWN` 2 m lower. Charging riders fan out (`MountRules.FAN` 0 / ±0.4 rad by id) so three do not end on one spot. Archers shoot from the saddle standing still (their shot starts higher).
- Look: `CreatureState.riding` (a new byte, 28 bytes; `PROTOCOL_VERSION` 20); `BipedPose.riding` (thighs forward 0.55 rad and spread 0.45 rad round the barrel, hands at the reins, a forward lean at the gallop; strikes and shots as on foot); `CreatureView` draws the hips at the rider's position (the saddle).
- `HumanDef.mount_fauna` (default `horse`): what a mounted human rides. Console `rider <role> [count] [distance]` (riders in front of the dragon; near a castle they belong to it).
- Scenario `riders` (plains: seated footman and archer screenshots; three riders 80 m off gallop at 15 m/s and strike within ~7 s; a killed rider's horse runs off ~40 m in 3 s; a killed horse leaves its rider fighting on foot). Unit tests `test_mount`. The multiplayer test checks a client sees a rider riding and its horse after the rider dies.
- Not yet (task 4): a garrison horse that loses its rider stays in the castle's live list; garrisons give riders their stable's horses.

### Task 4: cavalry in the garrison (2026-11-17)

- Content: `content/humans/rider.tres` (role `rider`: a footman's body, blue tunic, spear and shield, mail, sight 110, morale 0.55) and `horse_archer.tres` (role `horse_archer`: an archer posted in the yard), both `mounted`. Stone castle: 2 riders, 2 horse archers (6 horses: 2 stay in the stable); fort: 2 riders, `stable` 3 → 4 (2 stay).
- Spawn (`GarrisonService._spawn_missing`): a mounted role takes a horse from the stable when one is left (`horse` count minus the live horses), spawns it under itself (the stable's herd group, `castle` set) and mounts; none left: on foot. The horses left take the stalls from the first. Riders stand on the courtyard spots from the far end of the seeded order (footmen from the first). A pair costs two of the live cap.
- Runaway horses: a garrison horse whose rider died (now wild, `castle` cleared) leaves the castle's live list and its `horse` count goes down for good (`release_strays`, every update and before folding; `died` also finds one killed before that). It becomes a wild animal of the spawner cell where it is (emptied with it; out of every active cell it is removed).
- Brain: a mounted human's leash is `HumanBrain.MOUNTED_LEASH` 400 m (on foot 120). Past it (or losing sight) it goes back to its courtyard spot at a canter (`RIDE_HOME`: more than 30 m off it asks for half its run; `MountRules.horse_speed` makes anything between a walk and a run half a gallop, `CANTER`). A horse archer inside the walls with the dragon outside rides out of the gate before it shoots.
- Courtyard riding: inside its castle a ridden horse goes no faster than `MountRules.WALLED_SPEED` 4 m/s (a 15 m/s horse turning at 2.5 rad/s overshot the gate and stuck against its towers); `HumanBrain.around` sends a mounted man leaving the courtyard by a spot both it and the yard side of the gate see clear of the keep (`TameBrain.clear_run`); a blocked mounted man turns along the stone (a random side each time) until the way is clear.
- Scenario `cavalry` (the fort near the spawn: riders seated in the courtyard, 2 horses at the stalls; a dragon 60 m out of the gate brings both out at ~15 m/s to strike in ~12 s; it runs ~190 m off over dry ground and both follow, footmen within ~100 m; 650 m away they canter home at ~7.5 m/s; a killed rider's horse is wild and off the stable, a killed horse leaves its rider on foot; folded and back: 1 rider on the 2 horses left). Unit tests in `test_garrison` (counts, horses taken, on foot with none left, runaway counted once, the leash, every mounted man rides out of 6 layouts and fights). Scenario `stable` counts only the unridden horses. Wiki `humans.md`, `castles.md`, `console.md`.
