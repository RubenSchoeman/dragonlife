# Trees: redwood forests, vines and more kinds per biome

Owner request (2026-12-30): "Lets add more trees to the game. I want redwood forests and trees that have vines. Lets add more tree types for each biome."

These are ordinary flora (`FloraDef`, `FloraScatter`, `FloraLayer`; see `world.md`, "Flora"), not ancient trees.

## Redwood forest: a biome cut out of the forest

`content/biomes/redwood.tres` (priority 55, just before the forest's 60) takes the cool (temperature ≤ 0.05), damp (moisture ≥ 0.08) part of what was forest: about 4 % of the world against 7 % forest left (seeds 1 and 2), the nearest one 136–560 m from the origin on the four seeds tried. `findbiome redwood`.

**Old saves still load.** `GENERATOR_VERSION` is not raised, because nothing a save depends on moves:
- the ground's shape does not depend on the biome;
- redwood land is only ever former forest, and castles, farms, dragons' home lands and ancient trees treat the two the same, so they stay where they were;
- its ancient tree, the elder redwood, is the elder oak's body in red bark (same numbers and seed), so a nest saved in a crown still lies on its floor.

`test_redwoods_grow_only_where_forest_was` guards all of this. Changing the elder redwood's shape, or giving redwood its own castle weights, needs a new generator version. Plants themselves do move (they are recomputed from the seed); a tree burnt in an old save may come back early.

## Kinds

| Biome | New trees |
|---|---|
| Redwood forest | redwood (40–67 m), with vine oaks, maples and pines under them |
| Forest | birch, maple (autumn red), vine oak |
| Plains | poplar, wild cherry (pink) |
| Swamp | vine cypress, willow |
| Desert | acacia, joshua tree |
| Coast | mangrove (stilt roots, grows in up to 1.2 m of water), stone pine |
| Snow peaks | snowy spruce, frost birch |
| Volcanic highlands | charred pine, ember tree |

Vines: the `vine_tree` mesh (vine oak, vine cypress) hangs 11 vines from the crown and winds one up the trunk; the willow has a curtain of strands. They are part of the tree's mesh: only a look, they do not sway and cannot be climbed apart from the trunk.

The old kinds were thinned as the new ones came in, so a forest has about as many trees as before.

## Fire

Owner rule (2026-12-30): all trees can catch fire and have a charred version. Every kind leaves its own bare black wood (`FloraMeshes.build_charred`; oak, swamp tree, willow and the vine trees share one). See `abilities.md`, "Wildfire". Redwoods first could not be lit from the ground (a breath had to meet a tree's middle, 20 m up); now it may meet it anywhere up the trunk.

## A redwood is a big scale, not a special case

Its mesh is 9 m tall and drawn at scale 4.5–7.5, so its trunk (0.4 m × scale: 1.8–3 m radius) fits the rules every trunk follows: clinging, shots stopping at it, fire. Two things had to know about big trees: `FloraFinder.MAX_TREE_SCALE` (how far over a cell's edge a shot looks for trunks) and `FloraScatter._trunk_extra` (trees over scale 3 keep further off roads).

As with every plain tree, a dragon flies or walks through the trunk unless it grabs it.

## Cost

`tree_distance` (free camera over woods, real renderer, vsync off), average ms a frame. The old forest spot is redwood now, so those two columns look at the same place.

| Trees drawn to | before | redwood |
|---|---|---|
| 640 m (default) | 3.34 | 3.68 |
| 1280 m | 3.21 | 4.40 |
| 2048 m | 3.67 | 5.49 |
| 3072 m | 5.18 | 8.82 |

The cost was draw calls (one MultiMesh per kind per 64 m cell: 444 → 968 at 640 m, 5699 → 11661 at 3072 m), not triangles, and it fell on the main thread: the owner saw 45 fps by day at 3072 m with the graphics card about 30 % busy.

**Far trees are joined** (`fix/far-tree-groups`): from 6 cells (384 m) off, a block of 4 × 4 cells is one MultiMesh per kind (`FloraLayer.GROUP`, `JOIN_FROM`). The same trees in the same places; near blocks stay by cell, so what is behind the camera is not drawn. A burnt or dug-away tree in a joined block has its block made again. At the very edge of the tree distance trees now come and go by 256 m blocks instead of 64 m cells.

A 40 m/s flight at 1080p on a GTX 1080 Ti (seed 235925812, view distance 150 %, high quality, vsync off, trees and terrain loaded before moving; two runs each):

| Trees drawn to | | Average ms | Frames over 16.7 ms a second | MultiMeshes |
|---|---|---|---|---|
| 3072 m | before joining | 13.9–14.7 | 20–24 | 13325 |
| 3072 m | joined | 8.7–8.9 | 9–10 | 3202 |
| 640 m | before joining | 6.6–6.7 | 3.5–5 | 753 |
| 640 m | joined | 6.9 | 4–5 | 583 |

Measure at the owner's settings (3072 m, 150 %, high) too, not only at the defaults.

## Tests

Units `test_flora_meshes` (every kind has a mesh, under 240 triangles, two or more trees per biome), `test_biome_set`. `test_flora_groups`: joining, taking apart, burning and unloading keep exactly the same trees. Scenario `tree_fire`: a dragon breathes on one of every kind of tree until it burns, and each leaves its charred wood. Scenario `tree_types`: the test level's arboretum has one of each, and an adult climbs the redwood's 39 m of trunk and perches; with a renderer, a picture of each. `tree_distance -- --biome=redwood` measures.
