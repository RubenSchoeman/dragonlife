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
