# Content framework, flora and fauna (Phase 6)

Goal: content is discovered from data by one registry; plants can be eaten; animals live in every biome, graze, flee, hunt and swim; the player bites (Mouse 1), grabs and carries (hold Mouse 1), clings to trees, strikes with claws (Mouse 2), kills animals and eats their corpses. **Play-test: hunt an animal, carry it home, eat it.**

Constraints carried forward (DECISIONS, Phases 4–5):

- The server has voxels only round the host's camera (none on a dedicated server). **Fauna never touches voxels or physics**: it moves on `TerrainShape.height_at` plus `World.terrain_sdf` (formula + edit log) for dug holes.
- All damage to dragons through `Vitals.damage(amount, ratios)`; damage players deal × `settings.damage_dealt`; attacks spend stamina through `Vitals.spend_stamina`.
- Food items move to `Interest`-based replication.
- `Session` is already 830 lines: new networking goes in its own node (`Session/Entities`).

## 1. ContentRegistry

`ContentRegistry` autoload (`src/core/content_registry.gd`). On first use it scans `res://content/<kind>/*.tres` for each known kind:

| Kind (folder) | Resource class |
|---|---|
| `biomes` | `BiomeDef` |
| `flora` | `FloraDef` |
| `foods` | `FoodDef` |
| `fauna` | `FaunaDef` (new) |
| `dragons` | `DragonDef` |

API: `get_def(kind, id)` (null if unknown), `has(kind, id)`, `all(kind)` (sorted by id), `ids(kind)`, `problems()` (list of strings). Validation on load: the file must be of the kind's class, `id` must equal the file name, ids unique, and references must resolve (a biome's flora ids, a flora's food id, a fauna's habitats / meat food / prey ids). Problems are printed as errors at start (`content` console command lists counts and problems); a unit test asserts the shipped content has none.

Existing loaders (`BiomeSet.load_content`, `FloraSet.load_content`, `FoodDef.load_by_id`, `DragonDef.load_by_id/exists`) go through the registry. Tests can scan another folder (`scan(root)`) on a fresh instance.

Adding a new *kind* of content is a core change (one line in the kinds table); adding a new *item* of a kind is a file.

## 2. Edible plants and food items

### Plants

`FloraDef` gets: `food` (FoodDef id, empty = not edible), `servings` (how many whole food portions one plant holds), `regrow_seconds`. Edible flora in the shipped content: new `berry_bush` (forest, plains, swamp; new mesh kind `berry_bush`: bush with coloured berry dots) and `cactus` (gives `cactus_pulp`: little food, much water).

Plants are deterministic, so a plant is named by a **plant key** (cell x, cell z, flora id, index in the cell's list). Eating (held `F`, as Phase 5): the server first looks for a food item in reach, then an edible plant whose base is within `FOOD_REACH + 0.5 × scale` of the mouth (`FloraScatter` of the mouth's cell and its neighbours; the result is cached per cell on the server), then water. `PlantHarvest` (plain class) keeps how much of each touched plant is left and refills it linearly over `regrow_seconds`. A bare plant still stands (no visual change yet — known issue). Not saved: plants are full again after a restart.

### Food items (and corpses)

`FoodItem` stays the record for anything edible lying about or carried: id, `FoodDef`, position, `left`, plus:

- `fauna` — FaunaDef id when the item is a corpse (drawn as that animal lying on its side, else a lump),
- `scale` — size of the animal (corpse) or 1,
- `carried_by` — net id of the dragon carrying it (0 = lying),
- `rot_at` — world time (s) when it disappears (corpses rot; 0 = never).

A corpse's food is `FaunaDef.meat × scale³`-ish (`FaunaDef.meat_for(scale)`), its mass `FaunaDef.mass × scale³`.

### Replication: `Session/Entities` and `Session/Fauna`

Built as three Session children, each owning its own RPCs (same node path on every machine):

- `EntitySync` (`Session/Entities`): food items and corpses. Per remote player an `Interest` (enter 400 m / leave 450 m); every 6 ticks one `item_sync(records, gone)` with the full record of items that entered or whose `version` changed (left, carrier, a drop), and the ids that left or were removed.
- `FaunaService` (`Session/Fauna`, `src/life/`): animals. Per remote player an `Interest` (enter 300 m / leave 350 m); `creature_roster(entered [id, fauna id, scale], gone)` reliable, `creature_states(bytes)` unreliable ordered on channel 4, 10 per second. The server also runs the FaunaSim and the FaunaSpawner here; the host's own screen draws the sim's animals within 350 m of its camera.
- `CombatService` (`Session/Combat`, `src/combat/`): `request_bite`, `request_claw`, gripping and carrying (section 4).

Singleplayer and the host's own view read the server records directly. Removal of an item or creature tells the clients that see it.

## 3. Fauna

### Data: `FaunaDef` (`content/fauna/<id>.tres`)

| Group | Fields |
|---|---|
| — | `id`, `display_name`, `behaviour` (`grazer`, `prey`, `predator`, `fish`) |
| Body | `body` (`quadruped` or `fish`), `length`, `height`, `leg_length`, `head_size`, `scale_min/max`, `color_body`, `color_belly`, `color_detail` |
| Movement | `walk_speed`, `run_speed`, `turn_rate`, `swim_depth_min` (fish) |
| Senses | `flee_distance` (from dragons), `calm_distance`, `flee_seconds` (then tired for `rest_seconds`) |
| Life | `max_health`, `mass`, `meat` (food in a corpse), `meat_food` (FoodDef id, default `meat`), `rot_seconds` |
| Group | `group_min`, `group_max`, `group_radius`, `home_radius` |
| Hunting | `prey` (fauna ids it hunts), `bite_damage`, `attack_range`, `attack_interval`, `attack_dragon_below` (attacks dragons whose `body_length` is under this, Phase 8 hatchlings) |
| Where | `habitats` (biome id → animals per km²) |

Spawn density lives in the fauna file (not in `BiomeDef` like flora), so adding an animal is one file.

Shipped: `deer` (grazer: forest, plains), `goat` (grazer: snow, volcanic edge, plains), `boar` (grazer: swamp, forest), `rabbit` (prey: plains, forest, snow), `lizard` (prey: desert, volcanic), `wolf` (predator: forest, snow, plains; hunts deer, goat, rabbit), `fish` (fish: any water deeper than 2 m).

### Simulation (server)

`Creature` — plain record: id, def, scale, position, yaw, speed, health, `state` (idle, wander, graze, flee, chase, attack, eat, swim, held, dead), timers, home point, group id, target. `CreatureBrain` — plain rules: given the creature, the nearby dragons (positions, sizes) and nearby creatures, choose state and a wanted direction and speed. `CreatureMotion` — plain rules: turn toward the wanted direction at `turn_rate`, accelerate, then put the creature on the ground through a `CreatureTerrain` (interface: `ground_y(x, z)`, `water_depth(x, z)`, `sea_floor(x, z)`).

- **Grazer**: wanders slowly near home, stops to graze, keeps loosely near its group's centre. A dragon within `flee_distance` → flees away from it at `run_speed` (the whole group, since each member sees the dragon) for up to `flee_seconds`, then must rest (walk only) for `rest_seconds`. Avoids water deeper than 0.4 m and slopes steeper than 1.2.
- **Prey** (rabbit, lizard): like a grazer but flees earlier, faster and zigzags (heading jitter every 0.5 s).
- **Predator** (wolf): wanders; picks the nearest `prey` creature within 60 m → chases at `run_speed`, attacks within `attack_range` every `attack_interval` (bite damage to the creature); a kill → eats the corpse for a while. A dragon whose `body_length < attack_dragon_below` within 30 m is attacked like prey (damage via `Vitals.damage`). Bigger dragons within `flee_distance` → flee.
- **Fish**: swims at a depth between `swim_depth_min` and the sea floor in water deeper than 2 m; turns away from shallow water; flees a dragon that is in or near the water (within `flee_distance` and less than 4 m above the surface).

Ground height (`WorldCreatureTerrain`): `shape.height_at(x, z)`; if `World.terrain_sdf` says air just below it (a dug hole), step down 0.5 m at a time (up to 30 m) to the first solid point. Caves under the surface are ignored. No collisions between creatures, or with dragons, trees or rocks.

### Spawning and throttling (server)

`FaunaSpawner` (plain class) works on **spawn cells** of 128 m:

- Every second, each cell whose centre is within `SPAWN_RADIUS` (300 m) of any player and is not active becomes active: its quota (from the biome at the cell centre and each fauna's `habitats` density × cell area, deterministic from seed + cell, minus animals killed there recently) is spawned in groups at points in the cell, never within 60 m of a player.
- A cell with no player within `DESPAWN_RADIUS` (450 m) is deactivated: its living creatures are removed (not saved) and the cell remembers how many died, which regrow by one every `REGROW_SECONDS` (300 s).
- Creatures within 150 m of a player step every 6 ticks (10 per second, the rate states are sent and drawn at; was 20 until the Phase 13 performance pass); further ones every 12 ticks (5 per second). Brains decide every 0.25 s (staggered by id). A soft cap (`MAX_CREATURES` 400) stops spawning.

The server pays for creatures only near players; a dedicated server simulates the same way.

### Look (clients)

`FaunaLayer` under World (only with a screen) keeps a `CreatureView` per known creature: low-poly flat-shaded parts built in code (`CreatureMeshBuilder`: body, head, tail as one mesh; four leg meshes swinging from the hips; fish: body and a wagging tail). Position and yaw are interpolated between the last two states (100 ms behind). Dead or carried creatures lie on their side.

### Wire format

`CreatureState`: id u32, position 3 × f32, yaw f16, speed f16, state u8, health u8 (share × 255), held-by u32 = 24 bytes; sent 10 per second per visible creature (≈ 50 creatures ≈ 12 KB/s per client).

## 4. Bite, grab, carry, cling (Mouse 1)

New actions `bite` (Mouse 1) and `claw` (Mouse 2) in `InputDefaults`. `DragonInput.bite` (held) and `claw` (held). New `DragonState` flags: `BITE` (bite animation running), `CLAW` (claw animation running), `GRIP` (Mouse 1 held).

Press Mouse 1 → **bite** (client asks the server; the host calls directly). The server (`CombatRules`, plain):

1. The nearest living creature within `bite_reach` (2.5 m + slack) of the **bite point** (the mouth: in front of the chest at head height, lowered toward the ground when the target is low) takes `bite_damage × damage_dealt`; stamina `bite_stamina`; at most one bite per `bite_cooldown` (0.4 s).
2. If Mouse 1 is still held and the target (now or after dying) weighs at most `carry_capacity`, it is **carried**: a corpse becomes a carried item; a living creature is `held` and takes `grip_damage` per second until it dies (then it is a carried corpse).
3. Else the nearest food item or corpse within reach is picked up (if light enough).

Releasing Mouse 1 drops what is carried from the mouth (see **Dropping** below). Carried things follow the carrier's mouth on every machine (the carrier's net id is in the item or creature state; clients place them from the carrier's interpolated dragon). Load slows flight: `DragonMotion.load` = carried mass / `carry_capacity` lowers flap climb and flap speed by up to 50 %.

**Cling to a tree** (replaced 2026-12-27 by climbing, `docs/design/climbing.md`: a bite near a trunk now starts a climb; nothing needs holding): pressing Mouse 1 in the air or on the ground with nothing to bite and a tree trunk (flora with `climbable`, i.e. trees) within 3 m of the chest → the dragon clings: new `DragonMode.CLING`, held in place (no gravity, no drain beyond resting), wings folded, body pitched up. Release Mouse 1 → it drops into AIR mode (can glide off) or GROUND. Decided by the client for its own dragon (deterministic flora; own movement is client-predicted, rule 1); the server's move check sees a dragon that does not move.

### Dropping (owner request 2026-11-25)

Let go of in the air, a carried item or a held animal or human **falls** (`FallRules`, plain; `Falls`, server, ticked by the `CombatService`): a plain arc under gravity (22 m/s², the dragons' own), starting with the carrier's velocity (sideways speed capped at 30 m/s, falling at most 60 m/s), no bounce or tumbling. The whole arc and where it meets the ground (`WorldCreatureTerrain.sample_near`: the ground, the sea floor, a tree's floor; for creatures the water's top) is traced once when it is let go, in 1/30 s steps.

- **Items**: the record (`FoodItem.to_record`, protocol 31) carries the fall (from, velocity, duration, time into it, landing point); a client draws the arc from when the record came, so a fall is one update. The server moves the item along it; it can be bitten (caught) on the way down. On landing a nest takes it in or a mate looks at it as a gift, as before. Saved where it lands.
- **Creatures**: stay `HELD` (out of play: nothing senses or attacks them) with `held_by` 0 while falling; their positions stream as always. Landing on ground hurts like a fall off a castle wall (`CastleStrike.fall_damage` of the height from the top of the arc: none up to 2.5 m, 10 % of full health a metre past it), counted as the dropping dragon's (kills give it XP). Landing in water does not hurt; a fish needs water at least 2 m deep or it dies.
- Not modelled: hitting a wall or cliff side on the way (the arc only checks what is below each point), sinking slowly through water.

## 5. Claw strike (Mouse 2)

Press Mouse 2 → swipe of the right front claw (animation 0.35 s). The server hits every living creature within `claw_reach` (3.5 m) of the chest and within ±60° of the dragon's heading, for `claw_damage × damage_dealt`; stamina `claw_stamina`; cooldown `claw_cooldown` (0.6 s). Dragons are not hit (PvP is Phase 9).

## 5b. Blood (owner request, 2026-11-16)

Every hit on a dragon (`CombatService.hurt_dragon`: bites, claws, breath, shots, from players, wild dragons or animals) and on an animal (`FaunaService.damage`) throws a burst of small red pixels from the body's centre. `BloodRules` (plain): pieces = (4 + 0.8 × health lost) × √size, 6..40; speed 2..5.5 m/s × √size; one body bleeds at most every 0.15 s (breath hurts every few ticks); seen within 120 m. The server sends it like a sound cue (`Session.blood`, unreliable RPC `blood_burst` to clients within range, shown here when the host's own dragon is near). `BloodSpatter` (`World.blood`, not on a headless server) draws it with 8 reused `CPUParticles3D` of unshaded billboard quads (0.14 m), dark to bright red, under gravity, 0.9 s. Starving, thirst and hard landings do not bleed (they do not go through those paths). Scenario `blood`, unit test `test_blood_rules`.

## 5c. Friends of dragons: the big cats (owner request, 2026-11-24)

Leopards (forest, plains, desert), snow leopards (snow peaks) and black panthers (swamp, forest) are predators with `dragon_ally = true`: they hunt alone, never take a dragon or an egg as prey and never flee one. Whatever hurts a dragon is remembered by `FaunaSim.dragon_attacked(foe)` for `FOE_SECONDS` (30 s; foe = a creature's id, or −net id of a human player): an animal's bite (`FaunaService`, `bite_dragon`), a creature's missile (`AbilityService._impact`, arrows and catapult stones), a human player's blow (`CombatService.hurt_by`). Dragon on dragon does not count. An ally's senses (`CreatureSenses.foe_*`, `FaunaSim._find_foe`) pick the nearest foe within its `defend_range` (60 m); `CreatureBrain._predator` then chases and attacks it before anything else. Bites on a human player go out as `bite_dragon` like a wolf's. Look: `feature = &"cat"` (round ears, a long tail curling up, rosettes in `color_detail`; jointed legs and tail, see 5d). Tests: `test_fauna` (content, brain, a leopard kills a wolf that bit a hatchling, goes for a human player who hurt a dragon, forgets after 30 s), scenario `leopard`.

## 5d. Big cats: body and motion (owner request, 2026-11-26)

The legs and tail were drawn apart from the torso (the hips hung under the
body's ellipsoid and the tail began behind it). Cats now get their own limbs
(`CreatureMeshBuilder._cat_limbs`): each leg hangs from a hip inside the torso
(`CAT_HIP_DROP` 0.12 of the thickness under its middle), its top reaching up
into the body, in two parts that bend at the knee (`CAT_UPPER` 0.52 of the leg
above it); the tail is its own two-part mesh rooted inside the rump, hanging
to about the hocks with the tip curling up. A carcass draws the tail stiffly.

`CatPose` (plain rules) poses them each frame in `CreatureView._cat`: the leg
timings of `DragonGait` (a cat's lateral walk, a mild rotary gallop, blended
by speed between `walk_speed` and `run_speed`); a planted foot sweeps back as
far as the body moves over it (no skating), a swinging leg folds at the knee;
at a gallop the back flexes (±0.08 rad) and the body rises once a stride;
walking it sways a little; the tail sways slowly standing and streams out
behind galloping. When the view rises or sinks faster than it moves (a
climb), the body tips nose up (or down) along the trunk and the legs keep
stepping. Cost: 11 node transforms per cat a frame, only for cats drawn
(near ones); no new network data. Tests: `test_cat_pose`, scenario
`cat_moves` (a leopard on a treadmill: `stand`, `walk_*`, `run_*`, `climb`).

## 5d+. Every animal's legs and tail joined (owner request, 2026-11-26)

The same gap as the cats' was in every four-legged animal: the hips sat on
the body's lowest line, which curves up toward chest and rump, so deer,
horse, cow, goat, boar, pig, wolf, rabbit and lizard showed 5–24 cm between
leg and body (the sheep's fleece hid it); the tails began just behind the
rump. Now `_quadruped` hangs the legs from hips inside the torso
(`HIP_DROP` 0.12 of the thickness under its middle, z ±0.42/0.38 of half
the length), each leg's top reaching 0.4 of the thickness up into the body;
tails (the plain one, the horse's, the pig's curl) are rooted inside the
rump. The chicken and the humans were already joined. Tests:
`test_animal_joints` (every quadruped), scenario `animal_lineup` (each kind
close up from the side, screenshot per kind).

## 5e. Big cats climb trees (owner request, 2026-11-26)

Leopards, snow leopards and black panthers have `FaunaDef.climbs_trees`
(and `climb_speed`: 3, 2.5, 3 m/s). `CatClimb` (plain rules) does the rest:

- *Resting up a tree.* When a cat picks its next idle spell, now and then
  (`REST_CHANCE` 0.3) it goes to rest in a tree: the nearest ancient tree
  within 90 m, else the nearest climbable plain tree (`FloraDef.climbable`)
  within 30 m (`CreatureTerrain.rest_tree`, a `FloraFinder` made when a cat
  first looks). It walks to the trunk's foot (gives up after 30 s), climbs
  at its climb speed, and rests 25–70 s from when it gets there: up a plain
  tree among the leaves (0.25 m into the crown, there are no branch shapes),
  up an ancient tree on its crown floor (the raiders' trunk line,
  `ClimbRules.npc_climb` with the cat's speed: ~45 s to 136 m). It comes
  down head first (`ClimbRules.npc_descend`) when the rest is over, a foe
  shows up below, or it is hungry with prey near.
- *After a foe up an ancient tree.* A cat that climbs judges foes by flat
  distance; a foe up in a crown over it sends it to the foot and up; on the
  crown floor it leaves the tree state and fights there (the floor is
  ground: `sample_near`); it does not walk off a branch (a drop over 2.5 m
  by a tree is blocked); with nothing to do up there it climbs down.
- Server only (`Creature.tree`, `tree_climb`, `tree_goal`); clients see the
  cat rise and sink, and the view tips it along the trunk (5d). Grabbed by a
  dragon, it lets go of the tree; killed on a trunk or up a plain tree, its
  corpse falls to the foot.
- Console `catclimb [ancient|down]`; `creatures` says "up a tree".
- Tests: `test_cat_climb` (geometry, up/rest/down a plain and an ancient
  tree, the choices, a sim cat resting and coming down, a sim cat going up
  after a foe on a crown), scenario `cat_climb` (screenshots `plain`,
  `trunk`, `crown`).

## 6. Corpses

A creature at 0 health becomes a corpse item at its place: `FoodDef` = `meat_food`, `left` 1, food `meat_for(scale)` (stored as `portions` of `meat_food`), `rot_at` = now + `rot_seconds` (default 600 s of world time). Eaten with held `F` like any food (Phase 5 rate: 25 food/s; a deer gives ~21, a rabbit 3 since the owner request of 2026-11-24, meat × 0.35); shrinks on screen as it is eaten. Wolves eat corpses too. Saved in `entities.json` (format 2 added `portions`, `fauna`, `scale`, `rot_at`; migration gives the defaults). Carried corpses are dropped (saved where the carrier was) when saving.

## As built

- Scenarios run with spawning off unless they override `Scenario.wants_fauna()` (spawning would put corpses and animals into unrelated tests); `fauna_spawn` and the multiplayer test turn it on. `FaunaService.paused` freezes the sim (screenshots, deterministic bites).
- Plant food: a plant with less than a quarter serving is bare (`PlantHarvest.MIN_SERVINGS`), so holding F does not nibble the regrowth.
- Grazers and prey also flee predators that hunt them (`CreatureSenses.predator_*`).
- Bite point = `Dragon.mouth()` (the lowered mouth of Phase 5); remote dragons get 2 m slack (`CombatRules.REMOTE_SLACK`). Grabbing a remote player's target ignores a released grip for 0.5 s (`GRIP_GRACE`), since its state arrives late; the local player has no grace.
- A held fish let go over shallow water (< 2 m) dies. Dropped things land at the formula ground (no falling animation).
- Corpses (task 7): drawn by `FoodItems.corpse_node` from the animal's `CreatureMeshBuilder` meshes, on its right side with stiff legs, at the animal's scale × cube root of what is left (`FoodItems.draw_scale`: an eighth left is half as big). The amount is in `portions` (of `meat_food`), not a separate `amount`; entities format 2 already had the fields, so no format 3.
- Rotting: `FaunaService.rot_items()` once a second (server) removes every item with `rot_at` ≤ world clock, lying or carried (the carrier just ends up holding nothing). World time, so `time_scale` 0 stops rotting and saved `rot_at` stays right after loading. Corpses do not look different as they rot.
- Cost: about 0.7 ms per server tick with 20 animals (mostly `TerrainShape.height_at`); 3.4 ms on a tick that fills cells.

## Debug commands

`content` (registry summary and problems), `spawn <fauna> [count]` (in front of the dragon), `fauna` (counts near the player, active cells), `creatures` (list nearby with state and health), `killall` (remove creatures), `corpse <fauna> [scale] [rot seconds]` (a dead animal in front of the dragon), `fauna off|on` (stop spawning, for tests).

## Tests

Unit: registry (shipped content clean; validation of a broken fixture folder), `PlantHarvest`, `CreatureBrain` per behaviour, `CreatureMotion` on a fake terrain, `FaunaSpawner` (deterministic quota, cell activation, regrowth), `CombatRules` (reach, arc, cooldown, carry weight), `CreatureState` pack/unpack, item records and save migration, `FallRules` (arc, landing, top speed, a falling item's record and save).
Scenarios: `berries` (eat from a bush), `fauna` (spawn and screenshot every animal; grazers flee; wolf kills a rabbit; fish stay in water), `hunt` (bite and kill, grab, carry by flying, drop; cling), `drop` (meat and a knight let go of high up fall, land, the knight is hurt and back in play), `corpse` (hunt, carry home 40 m, drop, eat up with F, rot on the ground and in the mouth, every corpse on screen), `claw`, `save_reload` (a part-eaten corpse comes back with its fields). Multiplayer test: creatures and items seen by both bots, a corpse eaten by one disappears for the other.
