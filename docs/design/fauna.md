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

### Replication: `Session/Entities`

A new node `EntitySync` (`src/net/entity_sync.gd`) under the Session owns all item and creature RPCs. Per remote player it keeps two `Interest`s (items: enter 400 m / leave 450 m; creatures: enter 300 m / leave 350 m). Every 6 ticks (10 per second) it sends each client:

- items entering (full record), leaving (id), and changed (left, position, carried_by — only items whose `version` changed);
- creatures entering (id, fauna id, scale, state), leaving, and one `creature_snapshot` with the compact state of every visible creature (see 3).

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
- Creatures within 150 m of a player step every 3 ticks (20 per second); further ones every 12 ticks (5 per second). Brains decide every 0.25 s (staggered by id). A soft cap (`MAX_CREATURES` 400) stops spawning.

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

Releasing Mouse 1 drops what is carried where the mouth is (it falls to the ground below). Carried things follow the carrier's mouth on every machine (the carrier's net id is in the item or creature state; clients place them from the carrier's interpolated dragon). Load slows flight: `DragonMotion.load` = carried mass / `carry_capacity` lowers flap climb and flap speed by up to 50 %.

**Cling to a tree**: pressing Mouse 1 in the air or on the ground with nothing to bite and a tree trunk (flora with `climbable`, i.e. trees) within 3 m of the chest → the dragon clings: new `DragonMode.CLING`, held in place (no gravity, no drain beyond resting), wings folded, body pitched up. Release Mouse 1 → it drops into AIR mode (can glide off) or GROUND. Decided by the client for its own dragon (deterministic flora; own movement is client-predicted, rule 1); the server's move check sees a dragon that does not move.

## 5. Claw strike (Mouse 2)

Press Mouse 2 → swipe of the right front claw (animation 0.35 s). The server hits every living creature within `claw_reach` (3.5 m) of the chest and within ±60° of the dragon's heading, for `claw_damage × damage_dealt`; stamina `claw_stamina`; cooldown `claw_cooldown` (0.6 s). Dragons are not hit (PvP is Phase 9).

## 6. Corpses

A creature at 0 health becomes a corpse item at its place: `FoodDef` = `meat_food`, `left` 1, food `meat_for(scale)` (the item stores its own food amount via `amount`), `rot_at` = now + `rot_seconds` (default 600 s of world time). Eaten with held `F` like any food (Phase 5 rate: 25 food/s; a deer gives ~60, a rabbit 10); shrinks on screen as it is eaten. Wolves eat corpses too. Saved in `entities.json` (format 3 adds `fauna`, `scale`, `amount`, `rot_at`; migration gives the defaults). Carried corpses are dropped (saved where the carrier was) when saving.

## Debug commands

`content` (registry summary and problems), `spawn <fauna> [count]` (in front of the dragon), `fauna` (counts near the player, active cells), `creatures` (list nearby with state and health), `killall` (remove creatures), `corpse <fauna>`, `fauna off|on` (stop spawning, for tests).

## Tests

Unit: registry (shipped content clean; validation of a broken fixture folder), `PlantHarvest`, `CreatureBrain` per behaviour, `CreatureMotion` on a fake terrain, `FaunaSpawner` (deterministic quota, cell activation, regrowth), `CombatRules` (reach, arc, cooldown, carry weight), `CreatureState` pack/unpack, item records and save migration.
Scenarios: `berries` (eat from a bush), `fauna` (spawn and screenshot every animal; grazers flee; wolf kills a rabbit; fish stay in water), `hunt` (bite and kill, grab, carry by flying, drop, eat the corpse), `claw`, `cling`. Multiplayer test: creatures and items seen by both bots, a corpse eaten by one disappears for the other.
