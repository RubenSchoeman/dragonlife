# Cave test level (`feature/cave-test-level`, owner request 2026-12-29)

Owner request: "Create a test level that is only a cave system. It does not
have to be large but large enough that I can properly test the dragon stages
in the caves. It can generate with a seed so we can generate different cave
systems."

## What it is

Solid rock under a flat, bare surface at 80 m (the test level's biome: short
grass, no trees, castles, farms, nests, water or wild dragons), with one cave
system about 300 m across made from the level number n (1, 2, 3 …). Each
number gives a different system; the same number always gives the same one.

| Part | Name | Size | For |
|---|---|---|---|
| Hub cavern | `hub` | 56 × 56 m, 17 m high, floor at 32 m | Spawn (eggs too: there is no nest); adults fly |
| Caverns | `room_<i>` (kind cavern) | 30–44 m across, 13–17 m high | Flying, nesting |
| Chambers | `room_<i>` (kind chamber) | 14–22 m across, 7–10 m high | Walking, landing |
| Pit | `pit` | 26 m across, under a cavern, floor 20 m lower | Flying up and down, climbing the drop shaft (`drop`, 10 m wide) |
| Dens | `den_<i>` | 6–8 m across, 3 m high | Dead ends only the small stages reach |
| Way out | `shaft` | 10 m wide, from the hub's roof up through the surface | Light from outside, a cave mouth |

Eight rooms (caverns about 40 %, chambers the rest), a pit when one fits
(about three levels in four) and three dens. Room floors stay 20–46 m up, so
there is always at least 15 m of rock overhead; deeper than 8–20 m under the
surface counts as a cave (dark, glow, fog; docs/design/caves.md).

### Tunnel widths and who fits

A tunnel is a capsule with a flat floor cut 0.6 × its radius under its
middle line: 1.6 × radius high and wide at the floor. Walls wander ±12 %.

| Class | Radius | High | Hatchling (0.75 m) / juvenile (1.25 m) | Adolescent (1.9 m) | Adult (2.5 m, 13 m wingspan) |
|---|---|---|---|---|---|
| `crawl` | 1.0 m | 1.6 m | walk | dig | dig |
| `narrow` | 2.0 m | 3.2 m | walk | walk | walk (no flying) |
| `wide` | 4.5 m | 7.2 m | fly | walk, hop | walk, hop |
| `grand` | 9.0 m | 14.4 m, 18 m across | fly | fly | fly |

(Heights are each stage's collision capsule.) The rooms are joined as a tree
from the hub by `narrow`, `wide` and `grand` tunnels (each at least once), so
an adult can walk to every room. On top: one `crawl` shortcut and one
`narrow` loop between rooms not yet joined, and each den hangs off a room by
a `crawl` tunnel. Tunnels run from rim to rim of the rooms' floors (from the
middle a tunnel to a lower room cut a trench across the room), rise at most
about 24°, and are named `<class>_<i>`.

## How it works

- **Seeds:** level n is the world seed −1000 − n (`CaveLevelShape.seed_of`,
  `is_cave_seed`: −1001 and below). `World` makes a `CaveLevelShape` and the
  test level's biome set for such a seed. Peers make terrain from the seed
  (rule 2), so a client joining a host on a cave level gets the same caves
  with no protocol change. The flat test level is −1; real seeds are 1 up.
- **Layout:** `CaveLevelLayout` (plain) places the rooms and tunnels from
  the level number with its own RandomNumberGenerator: rooms grow out from
  the hub (each beside a room already placed, 25–55 m of rock between their
  walls, kept 10 m apart from other rooms and clear of tunnels, within
  170 m), then the loops, the pit, the dens and the shaft.
- **Shape:** `CaveLevelShape extends TerrainShape`: `sample` gives the flat
  surface; `sdf_with_height` = `max(y − 80, −caves)`, where `caves` is the
  min over rooms (stretched spheres cut flat at the floor) and tunnels
  (capsules cut flat), with one 3D noise (period 9 m) making walls wander in
  proportion to each one's radius, so a crawl tunnel never pinches shut.
  Each room and tunnel has a box; the GDScript skips those farther than 12 m
  (decor scans and digging stay cheap). `cave_parts` names rooms as caverns,
  wide and grand tunnels as tunnels, crawl and narrow ones as noodles, so
  `cave find|go` works. `find_land` and `spawn_height` (new on
  `TerrainShape`, used by `Session._spawn_point`) put the spawn on the hub's
  floor.
- **Voxels:** `TerrainGraphBuilder._build_cave_level` builds the same SDF
  (without the 12 m skip; values that far are deep rock either way). The
  parity test samples blocks round the walls; blocks the engine proves all
  air or all rock come back as a constant and are skipped.
- **Cave decor** (stalactites, stalagmites, crystals) comes for free: it
  scans the shape's SDF.
- **Saves:** `--cavelevel` plays without saving unless `--save=<name>`.

## Using it

- Play: `tools/run.sh -- --cavelevel` (level 1) or `-- --cavelevel=<n>`;
  add `--start=hatchling` (or `egg`, `juvenile`, …) to start at a stage,
  `grow <stage>` in the console to change stage, `cave go tunnel|noodle|cavern`
  to jump to a kind of cave.
- Scenarios: `const CAVE_LEVEL := <n>` (`Scenario.cave_level_of`).
  `CaveLevelShape.place_of(name)` gives a room's centre on its floor or a
  tunnel's middle on its floor; `layout.tunnels_of(&"crawl")` etc. list a
  class. The first is `cave_level`.
