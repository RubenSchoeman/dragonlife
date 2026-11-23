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
   | Human player, full draw (`bow.tres`) | 50 m/s | ≈ 129 m |
   | **Crown floor** | | **≥ 135 m** above the tree's foot (top of the crown ≈ 165–190 m) |

   The canopy is solid terrain, so arrows shot from the side at the crown hit wood.
4. **Uncommon.** Sites come from a ~1 km grid. Each cell has a chance of a tree, taken from its biome (`BiomeDef.ancient_tree_chance`, about 0.25). The tree is jittered inside the cell and placed only on gentle, dry land. It keeps clear of castles, farms, roads, saved nests and wild lairs. Rough result: one tree every ~4 km² of a biome, often one within 1–2 km, rarely two in one view.
5. **One tree per biome**, as content (`content/ancient_trees/*.tres`, `AncientTreeDef`), named by `BiomeDef.ancient_tree`:

   | Biome | Tree | Look |
   |---|---|---|
   | forest | Elder oak | broad crown, 6 long branches |
   | plains | Great oak | lower, wider spread, 7 branches |
   | snow | Giant fir | tall narrow trunk, tiers of short branches, white-green tips |
   | coast | Banyan | many root columns, flat wide crown |
   | swamp | Cypress | flared buttress roots, grey-green moss |
   | volcanic | Ashen giant | black bark, sparse ember-red leaf masses |
   | desert | Baobab | fat trunk, short stubby branches, olive crown |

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
8. **Nests: every dragon type may nest in the crown.** Inside a tree's crown zone (`AncientTreeShape.in_crown`), a nest's shelter needs (enclosure, depth) count as met. Its other needs (water within reach, spacing, quality) stay. The survey already finds the floor, since the platform is terrain.
9. **Elevated ground for NPCs.** `WorldCreatureTerrain` gets a y-aware sample. Near a tree, a creature whose y is near the crown floor stands on the platform, not on the ground under it. The mate, eggs and young of a tree nest stay up.
10. **Humans climb slowly.**
    - **Player:** a `CLIMB` mode in `HumanMotion`. At the trunk, facing it, hold forward: up at the def's `climb_speed` (~0.7 m/s, about 3 minutes to the crown); back to go down; jump lets go. At the top you step onto the platform. The server's move check gets a climb-rate cap, as dragons have.
    - **NPC raiders:** they walk to the trunk foot, then climb one after another at the same speed. On the platform they fight as usual. Off-screen raids on a tree nest (`RaidRules.settle`) get a defence bonus, since only a few raiders reach the top together.
11. **Nothing new is saved.** Trees come from the seed; nests already save their position; digs into a tree are ordinary edit ops. Old worlds get trees too, which is why the sites keep clear of saved nests.

## Tasks

See `docs/ROADMAP.md`, Phase 30:
1. Spike and this note.
2. Defs, shape, sites, mirror, reach test, console.
3. Modifiers in the world, bake cache, painting, keeping flora, castles and farms clear, scenario `ancient_tree`.
4. Tree nests and elevated NPC ground, scenario `tree_nest`.
5. Climbing for the player and raiders, scenarios `human_climb` and `tree_raid`.
6. mp, balance, wiki, `ADDING_CONTENT.md`.

## Known limits

- Leaf masses are solid terrain: you land on them, you cannot fly through them.
- The tree burns no more than the land does.
- Plants (`FloraScatter`) are not drawn inside a tree's footprint. Grass and bushes do not grow on branches.
