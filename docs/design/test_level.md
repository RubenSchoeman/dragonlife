# Test level (`fix/climb-legs`, owner request 2026-12-28)

Owner request: "spawn yourself in an open field or a test plain/level to test
the climbing on. Sometimes when testing movement and abilities your view is
obstructed by trees. If we had a place with flat ground and some obstacles we
can test things there first, then test it in the real game world."

## What it is

A world of its own: flat open ground 12 m above the sea, short grass, no trees,
no caves, no water, no castles, farms, roads or wild dragons, and a few plain
blocks round the spawn point (0, 12, 0). Forward at spawn (yaw 0) is −Z, north.

| Name | Where (x, z) | What | For |
|---|---|---|---|
| `wall` | (0, −30) north | 40 × 6 m, 20 m high | Climbing up, down and across a flat wall |
| `pillar` | (30, 0) east | 5 × 5 m, 25 m high | Climbing round corners |
| `roof_wall` + `roof` | (0, 40) / (0, 31) south | A wall 10 m high holding a 24 × 20 m slab 8–10 m up | Climbing onto a roof from below, hanging under it |
| `step_1` … `step_8` | (−25, −12 … 12) west | 6 × 6 m blocks 1, 2, 4 and 8 m high | Step-ups, mantling, landing |
| `ramp_30`, `ramp_50` | (−52, ∓12) far west | 20 × 12 m slopes rising east at 30° and 50° | Walkable versus climbable slopes |
| `hill_40` + `hill_rock_1` … `4` | (−52, 36) far west | A 20 × 12 m slope rising east at 40°, with four rocks 0.6 m proud of it | Running and flying up rough steep ground (the 180° spin, fix/movement-smoothness) |

`TestLevelShape.place_of(name)` gives a block's centre on the ground, for
scenarios.

## How it works

- **One seed means the test level:** `TestLevelShape.SEED` (−1). `World` makes
  a `TestLevelShape` and a one-biome `BiomeSet` for that seed instead of the
  usual ones. Peers make terrain from the seed (rule 2), so a client joining a
  host on the test level gets the same ground with no protocol change. Normal
  seeds are 1 and up (`GameSetup.seed_from_text`), so no real world is lost.
- **Shape:** `TestLevelShape extends TerrainShape` and overrides `sample` (flat
  height, a fixed climate, no cave-mouth zone), `sdf_with_height` (the ground
  joined with the blocks), the cave functions (no caves) and `find_water`
  (none). Every system that asks the shape (spawn, digging, flora, cave finder)
  works unchanged.
- **Voxels:** `TerrainGraphBuilder` builds the same SDF from the same tables
  (`_build_test_level`): boxes as the max of six planes, ramps as a box cut by
  a sloping plane. Change both together, as for the real terrain.
- **Biome:** `TestLevelShape.biome()`: the plains (colours, grass, sounds) with
  no flora and no ancient tree, and grass 0.35 m high. Castles, ancient trees,
  nests and wild dragons' territories all look for biomes the test level does
  not have, so none appear; farms and roads follow the castles.
- **Saves:** `--testlevel` plays without saving unless `--save=<name>` is given
  (each run starts clean).

## Using it

- Play: `tools/run.sh -- --testlevel` (add `--host` for others to join).
- Scenarios: `const TEST_LEVEL := true` (`Scenario.test_level_of`). The first
  is `test_level_climb`.
- Prefer the test level for scenarios of movement, abilities and animation;
  check in the real world afterwards when the terrain matters.

## Placing things in scenarios (testing overhaul, 2026-12-29)

- The dragon spawns facing north, with the 20 m `wall` 30 m ahead. A scenario that walks or flies forward 30 m or more hits it. North-east (yaw −π/4) and north-west are open, and so is open ground at (100, 0) and (150, 150).
- `shape.height_at()` ignores the blocks, ramps and hill. To find where a body stands near a block, use `world().terrain_sdf()` or `wait_for_ground()`. tail_sweep uses `ramp_30` by name.
- `tp x z` drops the body from 30 m up, and it may glide before it lands. Call `wait_for_landing()` after it.
- A scenario that moves `camera()` more than about 100 m from the dragon can have the ground's collision unload under the dragon, so the dragon falls through. Teleport it back and wait for landing after `set_freecam(false)` (see horses).
