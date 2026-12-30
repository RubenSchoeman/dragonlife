# A castle on the test level (`feature/test-level-more`, owner request 2026-12-29)

Goal: the castle, farm, road, raid and human-player scenarios (~27 of the 54
still on the full world, ~1600 s of the full check) run on the flat test
level, as the wild-dragon, ancient-tree and mother groups already do. See
`docs/design/test_level.md` for the level and `docs/design/castles.md`,
`farms.md`, `roads.md` for the systems.

## What the systems need (survey 2026-12-29)

- **Castles** (`CastleSites`, 2500 m cells, 75 % roll): a spot in a biome some
  style's `biome_weights` names (plains, forest, coast), ≥ 400 m from nests and
  lairs, the 56 m footprint ≥ 4 m over the sea and rising ≤ 8 m. The castle is
  code-built meshes and box collision on a plinth (`CastleLayer`): **no terrain
  change**, so neither `TestLevelShape.sdf_with_height` nor the voxel graph
  needs to know. Cheap: a site is worked out in a few ms; drawn within 1800 m,
  collision within 500 m.
- **Farms** (`FarmSites`) follow a castle: yards 150–350 m out, ≥ 120 m apart,
  2–3 for the `castle` style (1–2 for a `fort`), each in a plains/forest/coast
  biome, rising ≤ 6 m, no water over 0.5 m deep between it and the castle;
  plots up to ~40 m past the yard.
- **Roads** (`RoadRoute`, A* over `shape.sample` heights, 8 m grid): castle to
  each farm, and castle to castle between neighbours ≤ 4000 m apart. Work on
  flat ground as they are; they do not see the test level's blocks and ramps,
  so keep castles and farms away from them.
- **Distances that reach other scenarios:** raids hit any player nest within
  2000 m of a castle (`RaidRules`); a human player spawns at a castle gate
  within 3000 m of the spawn (`Session`); garrisons go live within 600 m.
- Found on the way, fixed: the plains patch round the great oak (ancient-tree
  group) let the seed roll a real fort `0_-2` there (2753 m north, a grain
  farm). `TerrainShape.rolls_sites()` (false on the test level) now stops
  every rolled castle; placed ones (below) are the only ones.

## Decisions

1. **Placed, not rolled.** `TerrainShape.placed_castles()`:
   `[{"style", "at", "yaw", "layout_seed"}]`, empty in a real world. When the
   shape places castles, `CastleSites.site_of(cell)` returns the placed castle
   of that cell, built through `try_spot` (the real flatness and clearance
   checks run; a failing spot is an error, not skipped). Same pattern as
   `placed_ancient_trees`. Farms and roads stay rolled from their castle (they
   are deterministic from the castle site), so the real farm and road rules are
   what the scenarios test.
2. **Two castles:**
   - a `castle` style (catapults, archers, stable of 8, riders, 2–3 farms) at
     **(2000, 1500)**: 2.3 km from the desert nest and 2.5 km from the spawn, so
     no raids on the spawn's nest but human players start at its gate;
   - a `fort` at **(2300, −1200)**: 2.7 km from the castle (a castle road
     between them, for `road`) and 1.4 km from the giant fir in the tree row
     (for `tree_raid`); 2.4 km from the desert nest, 2.5 km from the earth nest
     by the tree pool.
   Both clear of the wild chases (x ≤ 720 at z 200), the tree row (z −2600)
   and everything near the origin.
3. **Plains zones** round each (castle ±700 m, fort ±600 m, moisture 0.3 like
   the tree's patch), so castles and farms pass their biome checks. Yaw and
   layout seed fixed in the table; gate toward open ground.
4. **Scenarios find castles by `nearest`**, never by a seed-1 id. `road`'s
   hardcoded `site_of(Vector2i(-1, 0))` becomes the nearest castle that has a
   castle road.

## Plan (one commit each, each scenario 3/3 green, then all off-world twice)

1. **Done.** Hook + placement + zones; unit tests (two sites, styles, farms found, a road
   between the castles, nothing rolled in a real world unchanged). Probe live:
   `castles`, `farms`, `roads`, `tpcastle`.
2. **Done.** Castle scenarios: castle, castle_break, castle_clear, garrison, human_fight,
   stable, cavalry, siege, catapult.
3. **Done.** Farm scenarios: farm, crops, farm_store, farm_defence, farm_animals,
   castle_refill, castle_food.
4. **Done.** Raids: raid_warning, raid_march, raid, raid_offline, tree_raid.
5. **Done.** Human players: human_walk, human_ride, human_weapons, human_vs_dragon; road.
6. **Done** (the oak already placed by the spawn; owner 2026-12-29). world_effects needs a forest: a small forest zone or the placed oak (owner
   to say if it should move at all).

## Open questions for the owner

- Human players now start at the test level's castle gate (2.5 km out)
  instead of the spawn. The test-level human scenarios already green
  (e.g. `wing_gust_human`) then start there too. Alternative: the castles
  past 3 km and the human scenarios use `tpcastle`. **Owner 2026-12-29: at
  the gate** (2.5 km, the real rule); re-run the test-level human scenarios
  in step 1.
- `farm_animals` may want the dairy farm (the only one with sheep and goats);
  if the rolled farms of the placed castle have none, a placed farm style is
  needed.
