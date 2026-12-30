# Ancient trees (Phase 30)

Owner request (2026-11-23): one kind of huge tree per biome, the **ancient tree**. It is massive next to other trees, with branches that reach out to the sides. A dragon can build its nest in it, high enough that archers cannot reach. Humans can climb it, but slowly. Ancient trees are uncommon. Owner's idea: **build the tree as terrain and paint it like a tree**, so that from far away it is plain colours like the land.

## Decisions

1. **The tree is terrain.** Each tree is a `VoxelModifierMesh` (add) on the `VoxelLodTerrain`. Its `VoxelMeshSDF` is baked from a mesh that is built in code from the tree's skeleton.
   - The voxel LOD draws it cheaply at any distance.
   - Collision, stopping arrows, the nest survey and digging all come from the terrain code that already exists.
   - Spike results are in `docs/DECISIONS.md`, "Phase 30".
2. **The GDScript mirror decides gameplay.** `AncientTreeShape.sdf(p)` is a union of tapered capsules and ellipsoids, the same parts the mesh is built from. `World.terrain_sdf` / `TerrainShape.sdf_at` take the union with the nearby trees. The server's checks therefore never need loaded voxels, the same as for the rest of the terrain. The voxels match the formula to about 1 m.
3. **Truly out of arrow range.** The crown floor sits above the highest point any arrow can reach, plus 5 m. A unit test reads the numbers from content, so a faster bow later breaks the test, not the promise.

   | Shooter | Arrow speed | Highest point straight up (v²/2g + release height) |
   |---|---|---|
   | NPC archer (`arrow.tres`) | 45 m/s | ≈ 105 m |
   | Human player, full draw (`bow.tres`) | 50 m/s | ≈ 125 m |
   | Catapult (`catapult_stone`) | 38 m/s | ≈ 77 m |
   | Human player's crossbow (`bolt`) | 70 m/s, 4 s flight | ≈ 205 m: **the one exception** |
   | **Crown floor** | | **136–140 m** above the tree's foot (top of the crown ≈ 175–200 m) |

   The crossbow (a slow, foot-only, reloading weapon of the human player) can reach a crown. That is kept on purpose: with climbing, it is a human player's answer to a tree nest. Putting the crown above it would need a 210 m crown. `test_ancient_tree_reach` names it in `EXEMPT`. The apex counts the missile's flight time (`max_flight`).

   The canopy is solid terrain, so arrows shot from the side at the crown hit wood.
4. **Uncommon.** `AncientTreeSites` cuts the world into 1024 m cells.
   - Each cell rolls once against its biome's chance (`BiomeDef.ancient_tree_chance`; after task 6's balance: snow 0.1, swamp and desert 0.12, forest and plains 0.2, volcanic and coast 0.7).
   - It then tries 3 × 3 jittered spots round its middle and takes the first that passes: its biome's chance is above the roll, no cave mouth, the ground on a ring at the roots' reach at least 1 m over the sea and rising at most 14 m (task 6: was 4 m and 10 m, which left the coast and the volcanic highlands almost bare).
   - Clearances: 650 m from a castle's middle (its farms and farm roads lie inside that), 250 m from a species' nest site, 150 m from a wild lair.
   - The foot sits 1.5 m under the lowest ground on the ring; roots sink 5 m more.
   - Measured on seed 1 over 1024 cells (task 6): one tree per 4–7 km² in every biome (forest 5.2, swamp 6.1, desert 6.6, snow 6.9, volcanic 4.0, plains ~4.5); the coast gets fewer (its cells are mostly sea).
5. **One tree per biome**, as content (`content/ancient_trees/*.tres`, `AncientTreeDef`), named by `BiomeDef.ancient_tree`:

   | Biome | Tree (id) | Look |
   |---|---|---|
   | forest | Elder oak (`elder_oak`) | broad crown, 6 long branches |
   | redwood forest | Elder redwood (`elder_redwood`) | the elder oak's body in red bark (must stay so: `trees.md`) |
   | plains | Great oak (`great_oak`) | widest spread, 7 branches |
   | snow | Giant fir (`giant_fir`) | narrow trunk, 4 tiers of branches growing longer downwards, a spire on top |
   | coast | Banyan (`banyan`) | 5 pillar roots hanging from its branches, flat wide crown |
   | swamp | Bald cypress (`bald_cypress`) | 8 tall buttress roots, grey-green leaves |
   | volcanic | Ashen giant (`ashen_giant`) | black bark, steep branches, small ember-red leaf masses |
   | desert | Baobab (`baobab`) | fat trunk, short thick branches, olive crown |

   Every def gives:
   - heights (crown floor, top);
   - trunk radius at the foot and under the crown, and the root flare;
   - branch count, length, rise and thickness;
   - leaf-mass size;
   - bark and leaf colours;
   - climb speed.

   Each site varies only by yaw, so one bake serves all trees of a def (checked in task 3; if modifiers ignore rotation, all trees of a def face the same way).
6. **Baked once, cached.** An accurate bake at 128 cells takes ~9 s per def. Faster modes give wrong signs where the parts overlap. Bakes run on a worker thread the first time a def is needed. The result is saved to `user://cache/ancient_trees/<id>_<hash>.res`, keyed on the shape fields and `AncientTreeShape.VERSION`. Until a def is baked, its trees are not in the voxels. Gameplay checks still see them through the mirror.
7. **Painted, not textured.** The terrain shader gets a third world-map texture: rgb = leaf colour, a = tree mask, plus a bark colour. Inside the mask and well above the ground height:
   - up-facing faces get the leaf colour (moss on branches, leaf masses);
   - all other faces get the bark colour.

   From far away it is just flat colour, like the land.
8. **Nests: every dragon type may nest in the crown.** Inside a tree's crown zone (`AncientTreeShape.in_crown`), a nest's shelter needs (enclosure, depth) count as met. Its other needs (water within reach, spacing, quality) stay, except in a tree of the species' own land (2026-12-30, "Nests in every kind's tree" below). The survey already finds the floor, since the platform is terrain.
9. **Elevated ground for NPCs.** `WorldCreatureTerrain` gets a y-aware sample. Near a tree, a creature whose y is near the crown floor stands on the platform, not on the ground under it. The mate, eggs and young of a tree nest stay up.
10. **Humans climb slowly.**
    - **Player:** a `CLIMB` mode in `HumanMotion`. At the trunk, facing it, hold forward: up at the def's `climb_speed` (~0.7 m/s, about 3 minutes to the crown); back to go down; jump lets go. At the top you step onto the platform. The server's move check gets a climb-rate cap, as dragons have.
    - **NPC raiders:** they walk to the trunk foot, then climb one after another at the same speed. On the platform they fight as usual. Off-screen raids on a tree nest (`RaidRules.settle`) get a defence bonus, since only a few raiders reach the top together.
11. **Nothing new is saved.** Trees come from the seed; nests already save their position; digs into a tree are ordinary edit ops. Old worlds get trees too. Sites keep clear of the species' nest sites from the seed, but not of a player's saved nest: sites must not depend on save state, or machines would disagree. A tree landing on an old player nest is rare (one tree per ~8 km²) and kept as a known limit.

## Tasks

See `docs/ROADMAP.md`, Phase 30:
1. Spike and this note.
2. Defs, shape, sites, mirror, reach test, console.
3. Modifiers in the world, bake cache, painting, keeping flora, castles and farms clear, scenario `ancient_tree`.
4. Tree nests and elevated NPC ground, scenario `tree_nest`.
5. Climbing for the player and raiders, scenarios `human_climb` and `tree_raid`.
6. mp, balance, wiki, `ADDING_CONTENT.md`.

## Code (task 2)

- `AncientTreeDef` (`src/world/ancient_tree_def.gd`), content kind `ancient_trees`; `BiomeDef.ancient_tree`, `ancient_tree_chance`.
- `AncientTreeShape`: the parts list, `sdf`, `in_crown`, `crown_floor`, `trunk_radius_at`, `reach`, `bounds`; `VERSION` keys the bake cache. Outside its bounds + 4 m, `sdf` is the distance to the bounds.
- `AncientTreeSite` (foot, yaw, def, frames) and `AncientTreeSites` (`site_of`, `by_id`, `near`, `nearest`, `covering`, `sdf`); main thread only.
- `World.ancient_trees()`; `World.terrain_sdf` takes the union with the trees.
- Console: `tree [id|nearest]`, `tptree [id|nearest] [crown|foot|above]`.

## Code (task 3)

- `AncientTreeMesh.build(shape)`: a closed mesh of the parts (cylinders, balls, stretched balls) for the bake.
- `AncientTreeBakes` (node): `get_sdf(shape)` returns the baked `VoxelMeshSDF` or null while it bakes (`bake_async`); done bakes are saved to `user://cache/ancient_trees/<id>_<key>.res` (`key_of`: the def's numbers, `VERSION`, `CELLS`). Measured: great oak 2.1 s, the spike's test tree 9 s; from the cache at once.
- `AncientTreeLayer` (node under `World`, every machine): every 0.5 s, for each terrain viewer, brings in the trees within its view distance + the biggest reach (a `VoxelModifierMesh`, add, at the foot, turned by the yaw: checked, the voxels match the formula to ~1 m on a turned tree) and takes out those 600 m past that. Headless servers have 300 m viewers round players, so they hold only the trees near players.
- `TerrainEdits.gate = AncientTreeLayer.is_ready_at`: a dig within a tree's reach + 40 m waits until that tree is in the voxels, so it cuts the tree instead of being buried under it (an edited voxel block does not take a modifier added later).
- Paint: `WorldMap.paint_trees` fills three 256² maps (`world_map_tree_leaf` rgb leaf + mask, `world_map_tree_bark` rgb bark + leafiness by distance from the trunk, `world_map_tree_info` all-leaf height and ground height). The terrain shader paints faces more than ~2 m over the ground inside the mask: leaf colour on up-facing faces, out past the crown floor and over the top-leaf height; bark elsewhere. Colours are stored unweighted and divided by the bilinear mask, so edges blend cleanly.
- `FloraScatter.trees_for` / `_on_tree`: no plants within `AncientTreeShape.ground_reach` of the foot (trunk, roots, pillar roots). `RoadRoute` closes a circle of the ground reach + 4 m round each tree near the road (`RoadNet.trees`).
- Scenario `ancient_tree`: lands on the crown floor and at the foot, voxels against the formula, wood between the ground and the crown, no plants round the foot, a dig opens the trunk; with a renderer, pictures near, over the crown and from 1.6 km.

## Code (task 4)

- `NestSurvey.in_ancient_tree` (measured with an `in_crown` callable; `NestService.survey` passes the trees): `NestRules.report` then gives one "Shelter" line, score 1, "in an ancient tree's crown" (`NestRules.IN_TREE`), and no depth line, for every kind that has a shelter or depth need. Land, warmth and water still count (an earth dragon's tree must be in its land with water within 200 m).
- `CreatureTerrain.sample_near(x, z, y)`: the floor under a creature at height y. `WorldCreatureTerrain` traces the nearest tree's SDF down from y (`AncientTreeSite.floor_below`: sphere tracing, a few dozen SDF looks) when y is over 2 m above the ground; else the ground.
- `NpcPilot` stands, lands and flies with `sample_near`. On foot, a floor more than 3 m under it (over the water line) puts it in the air and it glides down (`DROP_TO_AIR`): a mate or young that walks off a branch comes down instead of snapping to the ground. `place` still snaps.
- `CombatService.ground_below` (things let go, wild dragons spawned, teleports) uses `sample_near` too: an item dropped in the crown lands on it.
- Scenario `tree_nest`: an earth dragon builds in an elder oak's crown (open, on the surface), gets a mate there and lays an egg; after 6 s the egg and the mate are still on the crown floor.

## Code (task 5, part a: the player climbs)

- `ClimbRules` (plain): grab steep wood you move into (within 0.9 m, facing it); held 0.15 m off it; W climbs "up" the surface (world up laid on it; under an overhang, outward), S down, A/D round; a floor (normal.y > 0.64) is stood on; a jump pushes off; the wood gone (over 1.6 m), it falls.
- **Hauling up** (changed from the plan's "step onto the platform"): crawling over the branch tangle under the crown got stuck in the corners where branches meet leaf masses. In the haul zone (round the trunk, from 12 m under where the top branches leave it up to the crown floor), pressing up under an overhang hauls the climber straight through the branches to the crown floor beside the trunk's top, at the climb speed. `HumanBody` turns its collision off for the haul; the server lets a climber in that zone be inside the wood (`PlayerBody.may_be_inside`).
- `AncientTreeSite.surface_at(p, radius)`: the probe (gap, normal from the SDF's gradient, out, speed, haul, haul_to).
- `HumanMotion` climbs in `DragonMode.CLING`; `HumanBody.wood()` feeds the probe each physics step.
- Server: `MoveCheck.smooth_climb` also smooths CLING; `HumanBody.move_refusal` refuses a climber rising over the fastest kind's climb speed + 0.6 m/s.
- Measured (`human_climb`): 0.6 m/s up a great oak's trunk (0.7 set; the pull to the bark takes a little): about 4 minutes from the foot to the crown.
- Scenario `human_climb`: holds on walking into the trunk, climbs at the tree's pace, hangs on with no key, lets go with a jump; from under the crown it hauls up and stands on the crown floor.

## Code (task 5, part b: raiders climb)

- `FaunaSim._sense_tree`: a raider (not going home, not climbing) whose goal (its target, else its nest) is in a tree's crown at least 10 m over the ground, while it is lower, gets `CreatureSenses.climb_from`: its foot spot by the trunk (`ClimbRules.npc_foot`, on its side).
- `HumanBrain._to_tree` (first thing in `_raid`): runs there and sets `Creature.climbing`; archers do not climb (they stay below, out of range).
- `CreatureMotion._climb`: straight up its side of the trunk at the tree's climb speed (`ClimbRules.npc_climb`, through the branches near the top, as a hauling player), then out onto the crown floor beside the trunk's top. Creatures step with `sample_near`, so raiders up there walk the crown floor and do not step off it (`HUMAN_DROP`).
- `dragon_above` is measured from the higher of the ground under the dragon and the human itself: a raider on the crown fights the eggs, young and mate there instead of watching them as "out of reach".
- No limit on how many climb at once (the plan's "one at a time" was dropped: a party is 3–6, they arrive spread out). Off-screen (`RaidRules.settle`), a tree nest's mate gets `TREE_EDGE` (× 2 on top of `HOME_EDGE`): five footmen beat a fire mate on the ground but not up a tree.
- Scenario `tree_raid` (raiders put by the tree, the climb 10 × faster): footmen climb, come out on the crown, break an egg; no archer climbs.

## Phase 30b: grown trees (owner request 2026-11-24)

The Phase 30 trees (capsules and ellipsoids baked from a mesh) look lopsided and have gaps: overlapping closed meshes bake badly (a cell takes its sign from the nearest triangle, so hidden surfaces near the outside punch holes and sink floors), and the leaf masses are blobs. The owner accepts leafless trees if that is what a natural shape costs.

**Grow, then write the distance field directly** (spike `spikes/tree_grow.gd`, `spikes/tree_grow_spike.gd`):
- Skeleton of short tapered segments: a trunk (flared, a slight lean that comes back), buttress roots running out and down into the ground, a crotch (flattened swelling) at the great fork whose top is the crown floor, main limbs evenly round the fork, side limbs in tiers lower down, every limb forking in two (a 0.55–0.65 / rest share) to thin tips.
- Natural rules: pipe model radii (r_parent^2.3 = sum of the children's), fork planes turned by the golden angle each level (the crown fills evenly, no lopsidedness), a small bend up and out per step, a little noise; seeded per kind.
- Each segment writes into a float grid (1.5 m cells) only round itself, with a smooth union (polynomial smin, k from the thinner radius), so forks swell like wood. Oak: 224 segments, 1.8 M samples, 0.7 s in GDScript; a big baobab 1.3 s. Once per kind, cached.
- The grid is handed to the add-on as baked data: `VoxelMeshSDF._set_data({v: 0, res, sdf_f32, min_pos, max_pos})`, `sdf_f32` with y fastest, then x, then z. **The terrain reads sample i at `min_pos + i * (max_pos - min_pos) / res`** (measured with a slab): corners, with `max_pos` one cell past the last sample. The add-on's own bake writes cell-centre values, so baked SDFs sit half a cell off: that is where Phase 30's 1.3 m floor sink came from.
- Measured: voxels match the grid to 0.16 m mean (1.4 worst), a ray lands on the crown floor 0.13 m from the grid's floor, frame time unchanged (6.9 ms median flying round 10 trees). The runtime cost is the same as before (a modifier per tree); only the one-off fill differs.
- **The server samples the same grid** (trilinear) instead of the analytic parts, so server checks and voxels agree by construction (task 2 chose instead to work out the same smooth union per call, from which the grid is filled: the same values, no grid needed on the server). The crown floor, trunk axis and crown are measured from the skeleton and grid, not set by hand.
- Leafless. Up-facing wood can take a moss tint; the leaf textures go.
- The crotch floor comes out a few metres over the set crown height (the smooth union swells it); task 2 measures it and the reach test uses the measured floor.
- A fir needs its own form (a leader up the middle with whorls of level branches); the spike's fir is only a narrower oak. The baobab's limbs rise steeply and put its floor at 154 m.

## Code (Phase 30b task 2)

- `TreeGrower` (`src/world/tree_grower.gd`): the skeleton from the def (trunk, buttress roots, crotch, main limbs, side tiers, a fir's leader and whorls, banyan pillar roots); `fork_y`, `trunk_radius`. Without a leader the trunk stops a fork's radius under the fork: a capsule's ball end would otherwise bulge up through the crown floor (the spike's floor came out 5 m high for that reason).
- `AncientTreeShape` (VERSION 3): parts from the grower, each with a smoothing `k` and a box (its bounds grown by k + 3 m); `sdf()` is the smooth union of the parts whose box holds the point (8 m lookup buckets, ~3 µs a call), `FAR` (6 m) where none does; `fill_grid()` writes exactly those values into the grid (same parts, same order); `sample_grid()`. The crown floor is measured: traced down 2 m off the axis between the first two limbs (a fir: just past its leader); `floor_point(side)` is a spot there toward a side, used for `crown_point`, `tptree`, a haul's end and a raider's arrival. `crotch_bottom()` starts the haul zone, which reaches out to the crotch's radius.
- `AncientTreeGrids` (was `AncientTreeBakes`): makes a kind's grid on a `WorkerThreadPool` task (or reads it from `user://cache/ancient_trees/<id>_<key>.grid`, zstd), hands it to a `VoxelMeshSDF` with `_set_data`; `AncientTreeMesh` is gone.
- Fill: 0.55–0.9 s per kind, grids 3.6–13 MB (banyan the widest), floors at the set crown height (136–140 m).
- Leaf masses are gone; the leaf paint stays until task 3.

## Code (Phase 30b task 3)

- Paint: bark everywhere on a tree, moss (the kind's `leaf_color`) on near-flat upper faces (`0.65 * smoothstep(0.8, 0.97, normal.y)`: limb tops, the crown floor); no leaf zones by height or distance any more. The world-map textures keep their slots (leaf rgb = moss, a = mask; bark rgb; info g = ground height).
- `min_radius` default 2.5 m: thinner tips broke into floating bits in the far voxel LODs. A few small bits can still show at the very ends far off.
- Scenario `tree_kinds`: the nearest tree of every kind (searching cells outward), the dragon put on each crown floor (lands within 0.2 m for all seven), pictures from the side and of the crown, frame time circling each tree (`--kinds=a,b` for some).
- Measured (GTX 1080 Ti, 1280×720, uncapped): circling each kind 1.9–2.6 ms median, 3.6–7.4 ms p95; one long frame per kind (67–144 ms) as the circling starts (not pinned down: the vsync switch or terrain streaming at the new spot). `flythrough` unchanged (1.42 ms average, 5.65 ms p99). Server (`run_perf_server.sh`): the tree layer 0.01 ms/s.
- Every kind's grid is ready in under 1 s after it comes near (from the cache at once).

## Nests in every kind's tree (owner request 2026-12-30, `feature/tree-crown-nests`)

Owner: "The giant fir has no place at the top to make a nest. We need to flatten out the top and make it that dragon can nest in it. All dragons must be able to nest in their specific biome ancient tree."

- **Flat crown floor.** The crotch was an ellipsoid: a dome, flat only at its middle. A fir's leader fills that middle, so its floor was a sloping ring with a fillet up into the leader: 12 spots in the whole crown passed the nest's flatness (1.5 m over 2.5 m), and none where `tptree` and a hauling climber come out (2.6 m). The crotch is now a `DISC` part (`AncientTreeShape.Kind.DISC`: an upright cylinder, top flat out to `floor_radius` minus a 3 m rounded rim, `TreeGrower.floor_rim`), its top where the ellipsoid's was (the crown height), so the floor heights and the arrow-reach promise are unchanged. `VERSION` 4 (grids made again). The giant fir's `floor_radius` 16 → 22 m (a flat ring 8–19 m from its axis), and a leader tree's floor point is halfway out that ring. Measured (`spikes/crown_flat.gd`, flat spots on a 1 m grid): great oak 876 → 1063, elder oak 546 → 754, giant fir 12 → 736, banyan 956 → 1084, baobab 305 → 299, bald cypress 348 → 470, ashen giant 291 → 425; every floor point 0.03–0.30 m uneven.
- **Own land's tree.** Flat was not enough: over 19 × 19 cells of seed 1 and of the owner's world, water dragons' banyans and cypresses often had no water within 45 m, volcanic ashen giants none within 400 m and their highland ground was too cold (−0.74), and one great oak's crown spot read as the coast beside it. In the crown of a tree growing in one of a species' wanted biomes (`NestRules.in_own_tree`, the survey's `tree_biome`), land, warmth and water count as met ("its own land's ancient tree"); shelter and depth as before (decision 8); flatness still counts. A tree of another land keeps decision 8's rule. Measured (`spikes/tree_nest_stats.gd`): 46 of 46 trees in both worlds nestable for their species.
- Scenario `tree_nest_kinds` (full world: the real biomes round each kind): the nearest tree of every kind scored for its species, and an ice dragon builds in a giant fir's crown with the nest key.

## Known limits

- NPC raiders climb only for a target in a crown; a player dragon sitting in a crown with no nest there is only watched from below.
- A hauling climber is hidden in the wood of the fork for its last metres (from 12 m under the crotch).
- The human's picture has no climbing pose yet (it is drawn standing).
- The trees are leafless (Phase 30b): no shade, no leaf cover for a nest.
- The tree burns no more than the land does.
- Flying NPC dragons only look ahead at the ground, not at trees: one cruising low can pass through a trunk or a limb (no physics for NPCs).
- Plants (`FloraScatter`) are not drawn inside a tree's footprint. Grass and bushes do not grow on branches.
- Thin branch ends can show small floating bits far off (the coarse voxel LODs); the thinnest wood is 2.5 m to keep that rare.
- Old grid files for changed kinds stay in the cache folder (a few MB each, compressed).
- From far off a tree is grey-blue in the haze like the mountains: fine for now (performance first).
