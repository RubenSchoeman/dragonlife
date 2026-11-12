# Adding content

Content is data: `Resource` files (`.tres`) under `content/`. Adding a file is enough — no core code changes. (The `ContentRegistry` autoload arrives in Phase 6; until then each system loads its own folder.)

Edit the files in the Godot editor (`tools/run.sh --editor`) or as text.

## Biome — `content/biomes/<id>.tres` (`BiomeDef`)

| Field | Meaning |
|---|---|
| `id`, `display_name` | Unique id and shown name |
| `priority` | Lower is checked first; the highest number is the fallback |
| `temperature_min/max` | Effective temperature, about −1 (cold) to 1 (hot); falls with altitude |
| `moisture_min/max` | About −1 (dry) to 1 (wet) |
| `height_min/max` | Ground height in metres above sea level |
| `volcanic_min` | Volcanic value 0..1 must be at least this |
| `ground_color`, `cliff_color`, `cliff_start` | Look of flat ground and steep faces |
| `flora` | Flora id → plants per hectare |

A place gets the first biome, in priority order, whose ranges all match. Check the result with `tools/test.sh -gselect=test_biome_set` (prints the share of each biome) and in game with `findbiome <id>`.

A biome can only reuse the land shapes the generator makes. A new land shape needs a change to `TerrainShape` **and** `TerrainGraphBuilder` (see `docs/design/world.md`).

## Flora — `content/flora/<id>.tres` (`FloraDef`)

| Field | Meaning |
|---|---|
| `id`, `display_name` | Unique id and shown name |
| `kind` | Mesh builder: `conifer`, `broadleaf`, `palm`, `cactus`, `dead_tree`, `bush`, `rock`, `reed` |
| `color_primary`, `color_secondary` | Leaves (or rock) and trunk |
| `scale_min/max` | Size range |
| `draw_distance` | Metres; above 200 it is treated as a tree and kept loaded to 640 m |
| `max_slope` | Steepest ground it grows on (1 = 45°) |
| `max_water_depth` | Grows in water up to this depth (0 = dry land only) |
| `sink`, `casts_shadow` | Base sunk into the ground; whether it casts a shadow |

Then give it a density in one or more biomes' `flora` table. A new *shape* of plant needs a new `kind` in `src/world/flora_meshes.gd`.

Changing densities or adding flora changes where plants stand in existing worlds (plants are not saved; they are recomputed from the seed).
