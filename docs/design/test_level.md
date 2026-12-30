# Test level (`fix/climb-legs`, owner request 2026-12-28)

Owner request: "spawn yourself in an open field or a test plain/level to test
the climbing on. Sometimes when testing movement and abilities your view is
obstructed by trees. If we had a place with flat ground and some obstacles we
can test things there first, then test it in the real game world."

## What it is

A world of its own: flat open ground 12 m above the sea, short grass, no
caves, no scattered plants, no rolled castles or wild dragons (`TerrainShape.rolls_sites`; two placed castles, below), and a
few plain blocks round the spawn point (0, 12, 0). Forward at spawn (yaw 0)
is −Z, north. Further out: a pool, a desert patch for nests, a garden of
plants and a lone oak (`feature/test-level-features`, 2026-12-29).

| Name | Where (x, z) | What | For |
|---|---|---|---|
| `wall` | (0, −30) north | 40 × 6 m, 20 m high | Climbing up, down and across a flat wall |
| `pillar` | (30, 0) east | 5 × 5 m, 25 m high | Climbing round corners |
| `roof_wall` + `roof` | (0, 40) / (0, 31) south | A wall 10 m high holding a 24 × 20 m slab 8–10 m up | Climbing onto a roof from below, hanging under it |
| `step_1` … `step_8` | (−25, −12 … 12) west | 6 × 6 m blocks 1, 2, 4 and 8 m high | Step-ups, mantling, landing |
| `ramp_30`, `ramp_50` | (−52, ∓12) far west | 20 × 12 m slopes rising east at 30° and 50° | Walkable versus climbable slopes |
| `hill_40` + `hill_rock_1` … `4` | (−52, 36) far west | A 20 × 12 m slope rising east at 40°, with four rocks 0.6 m proud of it | Running and flying up rough steep ground (the 180° spin, fix/movement-smoothness) |
| pool | (0, 130) south, 58 m round | A round pool: flat bed 10 m deep inside 20 m, a steep side to the shallows (1.5 m deep at 26 m), shallows to the waterline (≈ 33.5 m), a 28° shore up to the ground at 58 m | Swimming, drinking, diving, fish (deeper than 6 m inside ≈ 23 m), ice on water, getting wet |
| desert | (180 … 300, −60 … 60) far east | A patch classified as the desert (warm 0.4, dry −0.5), flat, no plants | Fire dragons' nests: `nest spot` finds it, water (the pool) under 300 m away |
| garden | (60 … 76, −70 … −110) north-east | Rows of three, 8 m apart: berry bush (z −70), fire pepper (−80), frost berry (−90), crystal outcrop (−100), dry bush (−110) | Eating, recharging abilities, gathering nest materials, burning and watering plants |
| reeds | (≈ 31, 124 … 136) | Three reeds in the pool's east shallows | Water plants |
| oak | (−70, −80) north-west | One oak, scale 2.2 (a ≈ 10 m climbable trunk) | Climbing a tree, setting a tree alight, cats resting |
| arboretum | (−600 … −432, 900 … 940) south-west | One of each newer tree (redwood, birch, vine oak, willow, mangrove …), 24 m apart in two rows, past the trees' draw distance from the spawn | Looking at every kind, climbing a redwood (scenario `tree_types`) |
| ancient trees | great oak (0, −2600) north; elder oak, giant fir, banyan, baobab, bald cypress, ashen giant, elder redwood in a row east (x 1300 … 7600, z −2600) | One of each kind (`TestLevelShape.ANCIENT_TREES`, placed through `TerrainShape.placed_ancient_trees`), past the view distance from the spawn: reach them with `tptree` | Climbing, cats, nests in a crown, every kind's shape |
| castle `0_0` | (2000, 1500) east, in a plains patch ±700 m | The big castle style (catapults, archers, stable, riders), yaw 0, 3 farms (farm, farm, grain) and their roads, worked out by the real rules; human players start at its gate | Castle, garrison, siege, raid, farm and human-player scenarios (`docs/design/test_level_castle.md`) |
| fort `0_-1` | (2300, −1200) north-east, in a plains patch ±600 m | A fort, 2 dairy farms; a castle road (2820 m) to `0_0` | Castle roads, a castle near the tree row (tree_raid) |
| oasis | (240, 100), just north of the desert | A pool of the first one's profile; its water reaches into the desert's north edge | Water within 120 m of the fire nest (`NestSites.WATER_RANGE`) |
| wild lair | (−1500, 0) west, on the open ground | One territory (`TestLevelShape.TERRITORIES`, through `TerrainShape.placed_territories`): an earth adult, 1.5 km from the spawn (past `Territories.DESPAWN_RADIUS`, so no other scenario meets it with wild dragons on) | wild_dragon (a territory's dragon comes and goes, rests, patrols, dies, comes back) |
| grove | (30, 990), 1 km south | Placed plants (`TestLevelShape.PLANTS`): a big pine (scale 3, spread reach 8 m) with four small pines 7.5 m beside and beside-south of it, out of the fire breath's cone from 9 m south (else the breath lights them all and nothing is left to spread), and two bushes; past the trees' draw distance from the spawn, in one flora cell | wildfire (a tree lit, spread, grass fire, charred ground, burnt trees back) |
| plains patch + tree pool | (−400 … 400, −2950 … −2150) round the great oak; a second pool at (0, −2400) | Classified as the plains (moisture 0.3); the pool as the first | An earth (or any plains) dragon's nest in the great oak's crown, water under 300 m |
| open ground | (100, 0) east | Flat, 40 m or more from all of the above | `Scenario.open_ground()` |

```
            z −110  dry bushes ┐
     oak  ·         crystals   │ garden (x 60–76)
 (−70,−80)          frost      │
                    peppers    │
            z −70   berries    ┘
            wall (z −30)
ramps steps  ● spawn  pillar (30,0)   ○ open ground (100,0)   [ desert x 180–300 ]
            roof (z 31–41)
            ( pool, centre (0,130), dry rim at 58 m; reeds at x ≈ 31 )
```

`TestLevelShape.place_of(name)` gives a block's centre on the ground,
`TestLevelShape.plants_of(id)` the placed plants of a kind, for scenarios.

## How it works

- **One seed means the test level:** `TestLevelShape.SEED` (−1). `World` makes
  a `TestLevelShape` and a one-biome `BiomeSet` for that seed instead of the
  usual ones. Peers make terrain from the seed (rule 2), so a client joining a
  host on the test level gets the same ground with no protocol change. Normal
  seeds are 1 and up (`GameSetup.seed_from_text`), so no real world is lost.
- **Shape:** `TestLevelShape extends TerrainShape` and overrides `sample`
  (the ground height with the pool, the climate of the zone, no cave-mouth
  zone), `sdf_with_height` (the ground joined with the blocks), the cave
  functions (no caves), `find_water` (the nearest point of the pool that
  deep) and `placed_flora`. Every system that asks the shape (spawn,
  digging, flora, water, cave finder) works unchanged.
- **Pool:** the ground height falls with the distance from `POOL_CENTRE`
  along `POOL_PROFILE` (straight between its points). Water is the sea plane
  (`TerrainShape.SEA_LEVEL`, 0), so the pool is the only water: everything
  that asks `water_depth_at`/`is_in_water` sees it.
- **Voxels:** `TerrainGraphBuilder` builds the same SDF from the same tables
  (`_build_test_level`): the pool's height from the distance (clamped
  segments), boxes as the max of six planes, ramps as a box cut by a sloping
  plane. Change both together, as for the real terrain;
  `tests/unit/test_test_level.gd` checks they agree.
- **Biomes:** `TestLevelShape.biome()`: the plains (colours, grass, sounds)
  with no flora and no ancient tree, and grass 0.35 m high, id `test_level`.
  `ZONES` are rectangles of another climate; `biomes()` adds a bare copy of
  each zone's real biome (no flora, no ancient tree), and the real rule
  (`BiomeSet.classify`) picks it there. The desert zone is the only one: a
  fire dragon's home biome, so its nest rules pass there, and so do the
  species' own nest (`NestSites`: a mother, when a scenario wants one) and
  a wild fire dragon's lair (when a scenario wants wild dragons). No real
  rule is bypassed. Castles want plains, forest or coast, so none appear;
  farms and roads follow the castles.
- **Placed plants:** `PLANTS` lists plants by id, spot and scale.
  `TerrainShape.placed_flora(cell)` gives them per scatter cell (none in a
  real world) and `FloraScatter.scatter` puts them first in the cell, so
  they are drawn, found, eaten, burnt and climbed as any plant.
  `Scenario.placed_plant(id, i)` gives one as the plant finders do
  (`{"key", "def", "position", "scale"}`); `AbilityScenario.find_plant`
  returns it on the test level.
- **Saves:** `--testlevel` plays without saving unless `--save=<name>` is given
  (each run starts clean).

## Using it

- Play: `tools/run.sh -- --testlevel` (add `--host` for others to join).
- Scenarios: `const TEST_LEVEL := true` (`Scenario.test_level_of`). The first
  is `test_level_climb`.
- Prefer the test level for scenarios of movement, abilities and animation;
  check in the real world afterwards when the terrain matters.

## Placing things in scenarios (testing overhaul, 2026-12-29)

- The dragon spawns facing north, with the 20 m `wall` 30 m ahead. A scenario that walks or flies forward 30 m or more hits it, and an animal running from it does too. North-east (yaw −π/4) and north-west are open. `open_ground()` gives (100, 0), 40 m or more from everything (an offset up to 20 m stays clear); (150, 150) is clear too.
- The pool is 50 m across at the waterline. `tp x z` drops the body from 30 m, and a dragon glides past the pool from there: teleport it a few metres over the water instead (`session.teleport_local`), as dragon_swim and wet_frozen do.
- The grass burns: a fire breath sets it alight, and an animal standing in a ground fire runs from that fire, which may be beyond it (ability_fire).
- Nest scenarios: `nest spot` finds the desert (fire dragons, the default). Another species' nest needs a zone of its home biome (add one to `ZONES`: a cold patch for ice, a coast for water).
- `shape.height_at()` ignores the blocks, ramps and hill. To find where a body stands near a block, use `world().terrain_sdf()` or `wait_for_ground()`. tail_sweep uses `ramp_30` by name.
- `tp x z` drops the body from 30 m up, and it may glide before it lands. Call `wait_for_landing()` after it.
- A scenario that moves `camera()` more than about 100 m from the dragon can have the ground's collision unload under the dragon, so the dragon falls through. Teleport it back and wait for landing after `set_freecam(false)` (see horses).
