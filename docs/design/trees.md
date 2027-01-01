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

Vines: the `vine_tree` mesh (vine oak, vine cypress) hangs 11 vines from the crown and winds one up the trunk; the willow has a curtain of strands. They are part of the tree's mesh: only a look, they cannot be climbed apart from the trunk.

The old kinds were thinned as the new ones came in, so a forest has about as many trees as before.

## Leaves

Owner request (2026-12-31): "The landscape and grass looks amazing but the trees looks almost as if it is from another game." The trees were 26 to 212 big faces of one colour that never moved, beside grass of thousands of small blades. Now `FloraLeaves` covers each crown in small triangles, as the grass is made of blades; the owner after the trial: "it looks amazing so we have to implement it".

- **From the bare shape:** `FloraMeshes` still makes the tree and marks every triangle in its colour's alpha as `LEAF`, `VINE` or `WOOD`. Leaves are spread over the leaf triangles (hanging down a conifer's layers, standing out from any other crown), small ones along vines and a willow's strands, and a palm gets fronds. So a new kind of tree has leaves by itself. Trunks stay as they were (climbing, shots). Bare kinds (cactus, dead tree, charred pine) and the charred wood after a fire are unchanged.
- **The old crown is not drawn near by** (owner, 2027-01-01: "Let's switch off the first method. We add in the open spaces at 250 meters, like you suggested"). At CLOSE and FULL big dark leaves a little way inside the crown (`FloraLeaves._fill`) close the gaps instead, and under a conifer's layers they spread from the trunk like boughs, where there were flat dark plates. Pines and spruces get the rest of their trunk. THIN and SPARSE keep the old crown, darkened, as the inside behind their few leaves; SIMPLE is nothing else.
- **Colour:** dark and cool low in the crown, light and warm at the top, leaning to the grass's green; every tree a little lighter, darker, yellower or bluer than the next, from its place. A chunky tint near by, as on the grass.
- **Wind:** crowns lean and leaf tips flutter in the grass's wind (`WindField`), in the shader only.
- **Levels of detail:**

| Level | Drawn | Triangles, oak / pine / redwood |
|---|---|---|
| CLOSE | to 64 m | 2319 / 2774 / 4220, smaller leaves, no old crown |
| FULL | to 250 m | 1089 / 1251 / 1931, no old crown |
| THIN | to 700 m | 236 / 265 / 400, bigger leaves |
| SPARSE | past that | 114 / 105 / 164, no vines |
| SIMPLE | past the *Leafy trees* distance | 70 / 46 / 76: the bare shape, 24 % darker, as a leafy crown looks from afar |

- `FloraLayer` picks the level by whole cells (64 m) and joined blocks, and draws a cell again from its buffers when it needs another: no new draw calls. A level is kept one cell longer on the way out, so nothing flips at a border.
- Far leaves are one colour each and the shader keeps colours in range: a leaf smaller than a pixel is shaded beside itself, which gave stray dark pixels (`spikes/leafy_pixels.gd`: 31 in six pictures before, none after).
- **Option:** *Leafy trees* (`GameOptions.leaf_distance`): no leaves, 250, 500 (default), 1000, 1500, 2048 m, all trees. Console `trees leaves <m>`.
- Cost: docs/PERFORMANCE.md, "Leafy trees" (measured before the old crown was left out near by).
- **Left for later, not asked for:** fading one level into the next (they change at once, by whole cells); leafy bushes (still bare lumps); bigger joined blocks past about 1000 m (fewer draws, trees at the horizon coming and going in bigger squares). Looked at and not chosen: textured leaves and pictures of trees far off, which clash with the flat low-poly look.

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

Units `test_flora_leaves` (every kind has every level, each lighter than the last; the same trunk), `test_flora_meshes` (every kind has a mesh, under 240 triangles, two or more trees per biome), `test_biome_set`. `test_flora_groups`: joining, taking apart, burning and unloading keep exactly the same trees. Scenario `tree_fire`: a dragon breathes on one of every kind of tree until it burns, and each leaves its charred wood. Scenario `leafy_trees` (renderer only): the arboretum at each level, and close-ups. Scenario `tree_types`: the test level's arboretum has one of each, and an adult climbs the redwood's 39 m of trunk and perches; with a renderer, a picture of each. `tree_distance -- --biome=redwood` measures.
