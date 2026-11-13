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

## Dragon type — `content/dragons/<id>.tres` (`DragonDef`)

Only `fire` exists so far; abilities, diet and preferred biome arrive with Phase 7. Try one with `tools/run.sh -- --dragon=<id>`.

| Group | Fields | Meaning |
|---|---|---|
| — | `id`, `display_name` | Unique id and shown name |
| Colours | `color_body`, `color_belly`, `color_wing`, `color_horn`, `color_eye` | Vertex colours of the code-built model |
| Proportions | `body_length`, `body_radius`, `neck_length`, `head_length`, `tail_length`, `leg_length`, `wing_length` | Adult size in metres; the skeleton and mesh are built from these |
| Ground | `walk_speed`, `run_speed`, `ground_accel`, `ground_turn_rate`, `gravity`, `fall_grace` | Walking and running |
| Air | `takeoff_speed`, `flap_climb`, `flap_speed`, `flap_sprint_speed`, `glide_speed`, `glide_sink`, `dive_speed`, `dive_sink`, `brake_speed`, `brake_sink`, `stall_sink`, `air_accel`, `air_vertical_accel`, `air_turn_rate`, `swoop_drag`, `swoop_lift` | Flying (see `docs/design/dragon.md`) |
| Water | `swim_speed`, `swim_sprint_speed`, `swim_vertical_speed`, `swim_accel`, `swim_turn_rate`, `float_depth` | Swimming |
| Digging | `dig_radius`, `dig_rate`, `dig_reach` | Bite size (m), bites per second (× the world's `dig_power`), reach from the chest (m); see `docs/design/digging.md` |

Speeds are m/s, turn rates rad/s. Glide ratio is `glide_speed / glide_sink` (8 by default). Check the look with `tools/screenshot.sh dragon_model` (pictures of every pose in `out/`).
