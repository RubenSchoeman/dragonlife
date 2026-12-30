# Adding content

Content is data: `Resource` files (`.tres`) under `content/<kind>/`. Adding a file is enough — no core code changes. The `ContentRegistry` autoload finds every file at start, by folder:

| Folder | Resource class |
|---|---|
| `content/biomes/` | `BiomeDef` |
| `content/flora/` | `FloraDef` |
| `content/foods/` | `FoodDef` |
| `content/fauna/` | `FaunaDef` |
| `content/dragons/` | `DragonDef` |
| `content/abilities/` | `AbilityDef` |
| `content/growth/` | `GrowthStageDef` |
| `content/parts/` | `PartDef` |
| `content/castles/` | `CastleDef` |
| `content/humans/` | `HumanDef` |

Rules the registry checks (problems are printed as errors at start; the console command `content` lists everything it found and any problems; `tools/test.sh -gselect=test_content_registry` fails on any problem):

- the file name is the id: `content/foods/meat.tres` must have `id = &"meat"`;
- the file uses its folder's class;
- every id it mentions exists (a biome's flora, a flora's food, a fauna's habitats, meat food and prey).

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
| `grass_density`, `grass_height`, `grass_color`, `grass_tip_color` | Grass (visual only, `docs/design/grass.md`): share of the full density (0 = none, 1 = 24 blades per m²), blade height in metres, root and tip colour (sRGB). Blended across biome edges on the terrain colour's 32 m grid, so pick a root colour close to `ground_color`. Patches (long grass in clumps, as on the plains): `grass_patch_size` (m, 0 = an even cover), `grass_patch_cover` (share of the ground in patches), `grass_between_density` and `grass_between_height` (the grass between them as shares; 0 density = bare ground). Check with `tools/screenshot.sh grass` and console `grass` |
| `ancient_tree`, `ancient_tree_chance` | Its kind of ancient tree (`content/ancient_trees`, or empty) and the share of ~1 km cells that try for one (0.1–0.2 gives one per ~5 km² on gentle land; rough or wet land needs more, up to 0.7) |
| `day_calls`, `day_call_rate` | Wildlife heard by day: sound id → weight, and calls a minute in full daylight (birds) |
| `night_calls`, `night_call_rate` | The same at night (crickets, frogs, owls); dawn and dusk mix the two |

A place gets the first biome, in priority order, whose ranges all match. Check the result with `tools/test.sh -gselect=test_biome_set` (prints the share of each biome) and in game with `findbiome <id>`.

A biome can only reuse the land shapes the generator makes. A new land shape needs a change to `TerrainShape` **and** `TerrainGraphBuilder` (see `docs/design/world.md`).

## Flora — `content/flora/<id>.tres` (`FloraDef`)

| Field | Meaning |
|---|---|
| `id`, `display_name` | Unique id and shown name |
| `kind` | Mesh builder (`FloraMeshes.KINDS`): trees `conifer`, `spruce`, `redwood`, `broadleaf`, `birch`, `dome`, `columnar`, `umbrella` (flat top), `vine_tree` (hanging vines), `willow`, `mangrove`, `palm`, `joshua`, `dead_tree`, `snag` (burnt conifer); others `cactus`, `bush`, `berry_bush`, `rock`, `crystal` (rock with crystal spikes in the secondary colour), `reed` |
| `color_primary`, `color_secondary` | Leaves (or rock) and trunk |
| `scale_min/max` | Size range (a tree at most `FloraFinder.MAX_TREE_SCALE`; its trunk counts as 0.4 m × scale thick) |
| `draw_distance` | Metres; above 200 it is treated as a tree and kept loaded to 640 m |
| `max_slope` | Steepest ground it grows on (1 = 45°) |
| `max_water_depth` | Grows in water up to this depth (0 = dry land only) |
| `sink`, `casts_shadow` | Base sunk into the ground; whether it casts a shadow |
| `climbable`, `trunk_height` | A dragon can cling to its trunk (hold Mouse 1 next to it) up to `trunk_height` m (× scale) |
| `food`, `servings`, `regrow_seconds` | Edible plants: the FoodDef id eaten from it (hold F at it), whole portions on a full plant, seconds to grow them back |
| `gives`, `gives_count`, `gives_regrow_seconds` | Nest material: the ThingDef id a claw strike at the plant knocks off (dry grass, a stick), how many a full plant holds, seconds to grow them back (600) |
| `flammability`, `burn_seconds` | Wildfire: how readily it catches and passes fire on, 0–1 (0 = never, rocks; 1 = dry wood), and how long it burns before it is gone (a climbable tree leaves a charred trunk). See `docs/design/abilities.md`, "Wildfire" |

The test level's arboretum (`TestLevelShape.PLANTS`, scenario `tree_types`) is the place to look at a new tree.

Then give it a density in one or more biomes' `flora` table. A new *shape* of plant needs a new `kind` in `src/world/flora_meshes.gd`; a tree also its charred wood in `build_charred`, and every tree a `flammability` of at least 0.2 (owner rule: all trees burn and char; checked by `test_flora_meshes`).

Changing densities or adding flora changes where plants stand in existing worlds (plants are not saved; they are recomputed from the seed).

## Ancient tree — `content/ancient_trees/<id>.tres` (`AncientTreeDef`)

A huge, rare, leafless tree grown from its numbers (`TreeGrower`) and built into the terrain (see `docs/design/ancient_trees.md`, "Phase 30b"): no new code for a new kind. Angles in degrees.

| Field | Meaning |
|---|---|
| `id`, `display_name` | Unique id and shown name |
| `seed` | Turns the branches' small random bends (change it for another look with the same numbers) |
| `crown_height` | Height of the crown floor over the foot (m). Must stay over every missile's reach: `test_ancient_tree_reach` |
| `trunk_radius`, `fork_radius`, `trunk_bulge` | Trunk radius at the foot and at the fork; a bottle swell halfway up (baobab, 0.25) |
| `root_count`, `root_reach`, `root_radius`, `root_height` | Buttress roots: how far out past the trunk, how thick, how high they leave it |
| `floor_radius`, `floor_thickness` | The crotch at the fork: its top is the crown floor (where dragons land and nest) |
| `limbs`, `limb_rise`, `limb_length` | Main limbs round the fork: how many, how steeply they leave, the first stretch's length |
| `length_ratio`, `fork_angle`, `depth`, `min_radius` | Each fork's children are `length_ratio` as long and split `fork_angle` wide, `depth` times, never thinner than `min_radius` (keep it ≥ 2.5 m: thinner wood breaks up in the voxels far off) |
| `bend`, `spread` | Per 7 m a limb turns this much up and out |
| `side_tiers`, `side_rise`, `side_length` | Side limbs lower on the trunk: heights as shares of `crown_height` (each later tier 20 % longer), how steeply they leave, length as a share of `limb_length` |
| `leader_height`, `whorl_gap` | A fir: the trunk goes on to this height with whorls of level branches every `whorl_gap` (0: no leader) |
| `pillars`, `pillar_radius` | Pillar roots hanging from that many main limbs (banyan) |
| `bark_color`, `leaf_color` | Painted on the terrain (leaf: the moss on the wood's upper side) |
| `climb_speed` | How fast humans climb it (m/s) |

Then name it in a biome's `ancient_tree` with a chance. Check it with `tools/test.sh -gselect=test_ancient_tree` and in game with `tree` / `tptree`. Changing a kind's numbers reshapes its trees in existing worlds (they are not saved).

## Food — `content/foods/<id>.tres` (`FoodDef`)

| Field | Meaning |
|---|---|
| `id`, `display_name` | Unique id and shown name |
| `food`, `water` | Food and water one whole portion gives (a dragon's bars hold 100); either may be 0 (crystal gives only ability energy, to the species that lists it) |
| `color`, `size` | Colour and size (m) of the lump drawn on the ground |

Try one in game with the console: `food <id>` puts one in front of the dragon (hold F to eat).

## Fauna — `content/fauna/<id>.tres` (`FaunaDef`)

| Group | Fields | Meaning |
|---|---|---|
| — | `id`, `display_name`, `behaviour` | `grazer` (wanders, grazes, flees in groups), `prey` (flees early, zigzags), `predator` (hunts its `prey`, flees big dragons), `fish` (swims in water deeper than 2 m) |
| Body | `body`, `length`, `height`, `leg_length`, `head_size`, `scale_min/max`, `color_body/belly/detail`, `feature` | `body` is `quadruped`, `fish` or `bird` (two legs, two wings that flap as it runs: a chicken); sizes in m at scale 1; `feature` adds `antlers`, `horns`, `tusks`, `ears`, `mane` (mane, forelock, ears, long tail), `udder` (cow: patches, udder, ears, short horns), `snout` (pig: snout, flop ears, curly tail), `wool` (sheep: fleece, dark face and legs) or `comb` (a bird's comb and wattle); `neck_rise` lifts the head above the back (m) |
| Movement | `walk_speed`, `run_speed`, `turn_rate`, `swim_depth_min` | m/s, rad/s; fish keep at least `swim_depth_min` under the surface |
| Senses | `flee_distance`, `calm_distance`, `flee_seconds`, `rest_seconds` | Flees a dragon closer than `flee_distance` until it is `calm_distance` away; can run `flee_seconds`, then walks for `rest_seconds` |
| Life | `max_health`, `mass`, `meat`, `meat_food`, `rot_seconds` | At scale 1 (mass and meat grow with scale³); `meat_food` is the FoodDef of its corpse; corpses rot after `rot_seconds` |
| Group | `group_min/max`, `group_radius`, `home_radius`, `herd` | Spawned in groups; wanders within `home_radius` of its spawn point; `herd`: when one member flees a danger it sees, the whole group flees from it |
| Riding | `rideable` | A human player may ride a tame one (a castle's stable animal, or one a player got off) at its `run_speed` (a gallop; the move keys trot at 0.45 of it), turning at its `turn_rate`; at most 3 rideable kinds (`RideRules.MAX_KINDS`). Check with `tools/run_scenario.sh human_ride` |
| Hunting | `prey`, `bite_damage`, `attack_range`, `attack_interval`, `attack_dragon_below` | Predators: fauna ids it hunts; attacks dragons shorter than `attack_dragon_below` m, eggs included (an egg and a hatchling are 0.3 × the species' `body_length`: 0.72 m); `dragon_ally` (the big cats): never hunts or flees a dragon and goes for any creature or human player that hurt a dragon within `defend_range` m in the last 30 s. `feature = &"cat"` draws round ears, a long tail and rosettes in `color_detail` |
| Produce | `produce`, `produce_hours`, `produce_by`, `produce_max` | Farm animals: the good it gives (`milk`, `eggs`, `wool`), in-game hours for one unit from one head, `farmer` (milked/sheared) or `self` (laid in the pen), units a head holds before no more come; `produce` and `produce_hours` go together. Check with `tools/test.sh -gselect=test_farm_animals` |
| Where | `habitats` | Biome id → animals per km². Farm animals have none: they live only in farm pens (`FarmDef.pens` names them; a pen holds a grazer or prey). The registry reports an animal with no habitats that no farm keeps |

See `docs/design/fauna.md` for the behaviours.

## Dragon type — `content/dragons/<id>.tres` (`DragonDef`)

Four species ship: `fire`, `water`, `ice`, `earth` (see `docs/design/abilities.md`). Play one with `tools/run.sh -- --dragon=<id>`; the console `dragontypes` lists them. A field left out of the file keeps the default, which is the fire dragon's number. Each names one ability (below) and the foods that refill its bar (`energy_foods`).

| Group | Fields | Meaning |
|---|---|---|
| — | `id`, `display_name` | Unique id and shown name |
| Colours | `color_body`, `color_belly`, `color_wing`, `color_horn`, `color_eye` | Vertex colours of the code-built model |
| Look | `horn_length`, `horn_rise`, `ridge_height`, `tail_tip`, `head_fins` | Horn length (m, 0 = none) and angle (0 swept back … 1 upright); tallest back spike (m, 0 = no ridge); tail end `none`, `spade`, `fin`, `club` or `spikes`; fins on the head |
| Habitat | `home_biomes` | Biome ids where the species is at home; checked by the registry. Its nest (where new players start as eggs) is the nearest flat land in one of these, near water, within 3 km of the world centre (`NestSites`; check with `tools/test.sh -gselect=test_nest_sites` and console `nest`). Without such a spot its players start at the world spawn point |
| Care | `mother_food` | Food id the mother brings to her young at the nest (the species' prey meat; default `meat`); checked by the registry |
| Care | `young_foods` | Food ids the young of a player's nest eat (they leave anything else); include `mother_food`, which the mate brings (`test_brood_rules` checks) |
| Care | `egg_keep_hours`, `egg_breath_warms` | In-game hours a warm egg keeps warm alone in a nest worth 1 (scaled by the nest's worth); whether a breath of its own species warms its eggs instead of hurting them (fire) |
| Ability | `ability`, `element`, `energy_foods` | Id of its ability (`content/abilities/`), used with the ability key (`Q`); its element (default its id), passed on to its young (a hybrid when the parents' differ, below); foods that refill the ability bar: food id → energy per whole portion eaten, on top of the food and water (other species get only those). Both checked by the registry. Give each species an animal (`meat_food`) and a plant in its `home_biomes` |
| Parts | `parts` | What a dead one holds for other dragons to tear off: part id (`content/parts/`) → how many (default 2 horns, 4 claws, 6 scales; checked by the registry). Horns need `horn_length` above 0 |
| Dead body | `same_type_energy`, `corpse_meat`, `corpse_mass`, `corpse_rot_seconds` | A dead dragon of this species leaves a corpse (food `dragon_meat`): its own species gets `same_type_energy` per portion eaten (60), others only the food. Meat (food points, 360), weight (kg, 900: too heavy to carry) and seconds before it rots (900) are for an adult |
| Proportions | `body_length`, `body_radius`, `neck_length`, `head_length`, `tail_length`, `leg_length`, `wing_length` | Adult size in metres; the skeleton and mesh are built from these |
| Ground | `walk_speed`, `run_speed`, `ground_accel`, `ground_turn_rate`, `gravity`, `fall_grace` | Walking and running |
| Air | `takeoff_speed`, `flap_climb`, `flap_speed`, `flap_sprint_speed`, `glide_speed`, `glide_sink`, `dive_speed`, `dive_sink`, `brake_speed`, `brake_sink`, `stall_sink`, `air_accel`, `air_vertical_accel`, `air_turn_rate`, `swoop_drag`, `swoop_lift` | Flying (see `docs/design/dragon.md`) |
| Water | `swim_speed`, `swim_sprint_speed`, `swim_vertical_speed`, `swim_accel`, `swim_turn_rate`, `float_depth` | Swimming |
| Digging | `dig_radius`, `dig_rate`, `dig_reach` | Bite size (m), bites per second (× the world's `dig_power`), reach from the chest (m); see `docs/design/digging.md` |
| Vitals | `max_health` … `fall_damage_per_speed` | See `docs/design/vitals.md` |
| Temper | `flee_health`, `warn_seconds` | As an NPC: flees a fight below this share of its health (0.3); seconds it warns a dragon of about its size before attacking (10); see `docs/design/npc_dragons.md` |
| Combat | `bite_damage`, `bite_reach`, `bite_stamina`, `bite_cooldown`, `grip_damage`, `carry_capacity`, `claw_damage`, `claw_reach`, `claw_arc`, `claw_stamina`, `claw_cooldown`, `tail_damage`, `tail_reach`, `tail_arc`, `tail_stamina`, `tail_cooldown`, `tail_knock`, `cling_reach` | Mouse 1 bite and grip (damage per second), heaviest load (kg), Mouse 2 claw (arc = half-width in rad), Z tail sweep (reach from the hips, arc = half-width round straight backward, knock in m/s; `docs/design/tail_sweep.md`); see `docs/design/fauna.md` |

Speeds are m/s, turn rates rad/s. Glide ratio is `glide_speed / glide_sink` (8 by default). Check the look with `tools/screenshot.sh dragon_model` (pictures of every pose in `out/`) and `tools/screenshot.sh dragon_types` (all species side by side); `tools/test.sh -gselect=test_dragon_types` checks every species' model stays sane.

## Hybrid — `content/hybrids/<id>.tres` (`HybridDef`)

Phase 31 (`docs/design/kin.md`): a young of two parents of different elements (`DragonDef.element`) is a hybrid. It keeps one parent's body species (its look, numbers, home and food) and takes the hybrid's ability. Six ship, one per pair of the four elements: `steam`, `magma`, `lightning`, `hail`, `mud`, `crystal`. A new species' element needs a hybrid with each other element (`test_hybrid_rules` checks every pair has one). Console `hybrid <element> [element]` makes the player's dragon one.

| Field | Meaning |
|---|---|
| `id`, `display_name` | Unique id and shown name ("Steam dragon") |
| `elements` | The two elements, any order; each pair at most once (checked by the registry) |
| `ability` | Its ability (a dragon's, checked by the registry); replaces the body species' |
| `tint`, `tint_share` | Colour its body, belly and wings lean towards, and how far (0..1); its wings are the other parent's species' |

## Ability — `content/abilities/<id>.tres` (`AbilityDef`)

Named by `DragonDef.ability`; spends the ability bar (the `energy` vital, refilling by itself at only `energy_regen` 0.2/s). The console `abilities` lists them; `ability <id>` gives the player's dragon another one for testing. Four dragons' ship: `fire_breath`, `water_jet`, `frost_breath`, `rock_spit`, and six hybrids' (`steam_breath`, `magma_spit`, `lightning_bolt`, `hail_breath`, `mud_spit`, `crystal_shot`; a straight shot has `gravity` 0). Humans' and siege engines' missiles are abilities too (`shooter`): `arrow` (an archer's `HumanDef.missile`) and `catapult_stone`; they have no bar (costs mean nothing), hurt only dragons, and never knock craters. `missile <id> [distance] [height]` shoots one at your dragon. A new ability of an existing kind and effect is one file; a new kind or effect needs code (`AbilityService`).

| Group | Fields | Meaning |
|---|---|---|
| — | `id`, `display_name`, `kind` | `breath` (held: a cone from the mouth while the bar lasts) or `projectile` (one shot per press on a ballistic arc) |
| — | `shooter` | `dragon` (a species' ability; the only kind `DragonDef.ability` may name), `human` (a `HumanDef.missile`, a projectile) or `siege` (a catapult's) |
| Cost | `energy_per_second`, `energy_per_use`, `cooldown` | Breath: bar per second held; projectile: bar per shot and seconds between shots (× the world's `ability_cost`; free in creative) |
| Reach | `reach`, `cone_angle`, `speed`, `gravity`, `max_flight` | Breath: reach (m) and half-angle (rad); projectile: launch speed (m/s), gravity (m/s²), longest flight (s) |
| Hit | `damage_per_second`, `damage`, `splash_radius`, `effect`, `effect_strength`, `effect_seconds`, `plant_effect`, `corpse_effect`, `corpse_seconds`, `crater_radius`, `dig_boost` | Damage (× `damage_dealt`) to animals and other dragons. Effect `none`, `burn` (strength = damage per second for `effect_seconds` after the last hit), `push` (strength = m/s away from the mouth, fading over `effect_seconds`) or `slow` (strength = speed factor for `effect_seconds`); a hit animal runs away. Plant effect `none`/`burn` (strips edible plants bare)/`water` (eaten plants grow back at once; a breath also waters the farm plot it lands on)/`knock` (a shot knocks down the plants that burn where it lands, 30 min). Corpse effect `none`/`cook` (+50 % food, once)/`freeze` (no rot for `corpse_seconds`). Projectile: `damage` (and its `effect`, Phase 31) to all within `splash_radius` of where it comes down, a crater of `crater_radius` in the ground. `stone_ratio`: the share of its damage castle walls take (breath per second, a shot's to every segment in its splash; 0 = none). `dig_boost` > 1: holding the key while digging multiplies dig rate and bite size, paid at `energy_per_second` |
| Look | `color`, `particle_size`, `shape` | Breath puff colour and size at the mouth (puffs grow to the cone's width); projectile size; `shape` `rock` (a sphere `particle_size` across) or `arrow` (a shaft `particle_size` × 10 long, pointing along its flight) |

Check them with `tools/screenshot.sh ability` (`out/ability_*.png`), the scenarios `ability_fire`, `ability_water`, `ability_ice`, `ability_earth`, and `tools/test.sh -gselect=test_ability_rules` / `test_status_effects`.

## Ground patch — `content/patches/<id>.tres` (`PatchDef`)

What an ability leaves on the world (Phase 31 part b): frost, ice, … An ability names one for land (`AbilityDef.patch`) and one for water (`AbilityDef.water_patch`); a breath lays it where its cone meets land or water, a shot where it lands. Laying a kind near its own kind feeds it (it lasts longer). Fire is not a patch (`FireService`). Console: `patch list`, `patch <id> [m ahead]`, `patch clear`. Ships: `frost`, `ice`, `wet` (water jet), `steam` (steam breath, magma on water), `lava` (magma spit), `mud` (mud spit), `crystal` (crystal shot). A lightning-like effect is not a patch: `AbilityDef.strikes` (m) sets the ground where a shot lands and the nearest plant that burns (a tree first) within that alight.

| Group | Fields | Meaning |
|---|---|---|
| — | `id`, `display_name` | |
| Size | `radius`, `height`, `seconds` | Reach round its foot (m, at most 8), how high over the foot something is in it (m; a cloud is tall), how long it lasts (s) |
| What it does | `slow`, `damage_per_second`, `burns`, `blocks_fire`, `douses`, `clears`, `walkable`, `hides`, `lights` | Speed factor for what walks or swims in it (not flying over it); damage a second; sets what is in it burning; no fire catches in it; puts fires out where laid; patch ids it takes away where laid; a floor at sea level (only as a `water_patch`); animals do not see a dragon in it from further than 4 m (steam); plants that burn within this many m catch fire when it is laid (lava) |
| Look | `look`, `color`, `glow` | `disc` (on the ground), `ice` (opaque, on the water), `cloud` (puffs) or `shards` (crystal spikes); colour and opacity; how much it glows (lava) |

Check with `tools/test.sh -gselect=test_patch_field` and `tools/screenshot.sh patches` (the hybrids' patches: `tools/screenshot.sh hybrid_effects`).

## Growth stage — `content/growth/<id>.tres` (`GrowthStageDef`)

A stage of every dragon's life (all species share them). A dragon is in the last stage whose `from_day` is not after its age (in-game days since its egg was laid; `growth_speed` in the world settings speeds it up). The stages are ratios on the species' `DragonDef` numbers (`GrowthRules.grown_def`, `grown_ability`); the oldest stage should be all ones (the species as written). Five ship: `egg` (day 0, `is_egg`), `hatchling` (0.1), `juvenile` (2), `adolescent` (5), `adult` (9). A stage with `is_egg` is drawn as an `EggModel` in the species' colours and cannot move, eat, bite, dig or use its ability (move keys rock it); set `hunger` 0 so it does not drain. Console: `age`, `grow <stage|days>`, `egg`.

| Group | Fields | Meaning |
|---|---|---|
| — | `id`, `display_name`, `from_day` | Age (days) the stage starts at |
| Body | `is_egg`, `size`, `head_scale` | Still an egg; every length and reach; extra on head and horns |
| Vitals | `health`, `capacity`, `hunger`, `stamina` | Max health (and regen, starving and fall damage); max food, water and ability bar with their drains and eat/drink rates; extra food/water drain; max stamina and its regen |
| Abilities | `speed`, `strength`, `dig`, `ability`, `can_fly`, `sink` | Movement speeds; bite/claw/grip damage and carrying; bites per second; ability damage and effect (0 = no ability; reach × `size`, cost × `capacity`); whether it can flap; glide sink |
| Care | `can_nest` | A dragon in this stage may build a nest (Phase 10) |
| Care | `follows_parent`, `leaves_nest` | Young of a player's nest in this stage follow their player (juvenile); reaching this stage they leave the nest grown (adolescent) |
| Care | `mother_feeds`, `mother_portions` | A mother stays at the nest while a young one is in this stage; portions of the species' `mother_food` she brings for it each trip (0 for an egg). While young are in such a stage she also fights dragons that are not family near the nest, and wild dragons leave dragons in such a stage alone at their own nest |

Check with `tools/test.sh -gselect=test_growth_rules` and the `growth`, `egg` and `mother` scenarios (`tools/screenshot.sh growth` → `out/growth_*.png`, `tools/screenshot.sh egg`).

## Dragon part — `content/parts/<id>.tres` (`PartDef`)

Three ship: `horn`, `claw`, `scale` (see `docs/design/npc_dragons.md` "Dragon parts"). A dead dragon holds the parts its species names in `parts`; a dragon tears one off with a bite at the body and carries it. Console: `parts`, `part <id> [species] [size]`.

| Field | Meaning |
|---|---|
| `id`, `display_name` | Unique id and shown name |
| `shape` | `horn`, `claw` or `scale`: how the loose part looks (a spike, a small spike, a ridged plate, in the species' colours), where on the body it sits (head, feet, middle; a bite takes the kind nearest the teeth) and what the body loses (a horn, a foot's claw, a bare patch). A new part must use one of these shapes; a new shape needs code (`PartRules.places`, `PartMesh`, `DragonMeshBuilder`) |
| `mass` | Weight (kg) of one from an adult; a smaller dragon's weighs size³ of it |
| `size` | How much bigger than life the loose part is drawn (1.6 for the claw, so it is seen in a mouth) |

## Thing — `content/things/<id>.tres` (`ThingDef`)

Plain things found in the land that are not eaten, brought to nests as materials. Two ship: `dry_grass` (from bushes, dry bushes and reeds) and `stick` (from dead trees and other trees). A plant gives one with its `gives` field; a claw strike at it knocks one off and a bite carries it. Console: `thing <id>`. An id must not also be a part's id (nest materials name both by id).

| Field | Meaning |
|---|---|
| `id`, `display_name` | Unique id and shown name |
| `shape` | `bundle` (a sheaf of blades) or `stick` (a forked branch): how it is drawn (`ThingMesh`) |
| `mass` | Weight (kg) |
| `size` | Length (m) as drawn |
| `color` | Its colour |

## Nest wishes — `content/nests/<species id>.tres` (`NestDef`)

What a species wants of the place it builds its nest in (see `docs/design/nesting.md`). The `id` must be a dragon type's id; a species without a file cannot build nests. Every field is a wanted range and the defaults ask for nothing. A spot scores 1 for a requirement inside its range and less the further outside (`NestRules`); the lowest score is the nest's quality and it needs 0.5. Console: `nest check [species]` (the spot you stand on), `nest spot` (go to a place that suits your species), `nest build`, `nest list`, `nest remove`.

| Field | Meaning |
|---|---|
| `id` | The species' id |
| `biomes` | Biome ids the nest may be in; empty = the species' `home_biomes` |
| `temperature_min`, `temperature_max` | Effective temperature (about −1 cold .. 1 hot, colder higher up); 0.3 outside still scores above 0 |
| `enclosure_min`, `enclosure_max` | Share (0..1) of the directions from the nest, level and upward, that end in ground within 14 m: 0 open land, 1 a closed cave (a 3 m pit is about 0.3, a 10 m one 0.9) |
| `depth_min`, `depth_max` | Metres of the nest floor below the land surface above it |
| `water_max` | Drinkable water within this distance (m; at most 400 is looked for) |
| `materials` | Part or thing id → how many the nest wants brought. Comfort is the share of these pieces present; a nest is worth its place's quality × (0.5 + 0.5 × comfort). Every material that is a thing must grow in the nest's land (`test_nest_materials` checks it); parts come from dead dragons. Console: `nest give <id> [n]`, `nest status` |

A growth stage lets a dragon build with `can_nest` (`GrowthStageDef`, group Care; only `adult` ships with it).

Check with `tools/test.sh -gselect=test_nest_rules` (it also holds that no species can build in another's kind of place: add your species' kind of place to `test_every_species_has_nest_wishes_that_tell_them_apart`) and the `nest_build` scenario; materials with `test_nest_materials` and the `nest_materials` scenario.


## Levelling numbers — `content/levelling/default.tres` (`LevellingDef`)

One file (id `default`) with what earns XP and how much each level needs (see `docs/design/levelling.md`): `xp_per_food`, `xp_per_kg` (animals by mass, at least `xp_min_kill`, at most `xp_max_kill`), `xp_dragon_kill` (× the victim's stage size), `xp_per_day`, `xp_hatch`, `xp_raised`; the curve `level_base × (L − 1)^level_power`, `max_level`, `points_per_level`; `upgrade_tiers` (an upgrade's `max_rank` is one tier) and `tier_falloff` (a rank of tier t counts 1 / (1 + tier_falloff × t) first-tier ranks); `heir_share`. An animal's XP comes from its `mass`, so new fauna need nothing extra. Console: `xp`, `xp add <n>`, `xp set <n>`; world ratio `xp_gain`. Check with `tools/test.sh -gselect=test_level_rules`, `-gselect=test_levelling_balance` (levels by the adult day, an adult's pace) and the `xp` scenario.

## Upgrade — `content/upgrades/<id>.tres` (`UpgradeDef`)

What a dragon can spend its level points on (see `docs/design/levelling.md`): `display_name`, `description`, `max_rank`, `cost` (points per rank), `min_level`, and per-rank ratios (0.1 = +10 % a rank) on any of `health`, `stamina`, `dig`, `strength` (bite and claw), `ability` (damage and effect; refused for a species without an ability) and `hunger` (negative = less food and water drain). Ranks of one group add up. The registry reports an upgrade that changes nothing or has a rank, cost or level under 1. A new file shows up on the upgrade screen (U) by itself; its "now → next" number is that of its first group (`UpgradeRules.shown`). Console: `upgrade`, `upgrade <id>`, `upgrade reset`. Check with `tools/test.sh -gselect=test_upgrade_rules`, `-gselect=test_levelling_balance` (a juvenile with every rank must stay well under a plain adult: keep `health` and `strength` ranks small) and the `upgrade` scenario.

## Sound — `content/sounds/<id>.tres` (`SoundDef`)

A sound is a recipe, not an audio file (see `docs/design/polish.md`): `layers`, each a dictionary with `wave` (`sine`, `triangle`, `saw`, `square`, `noise`), `freq` / `freq_end` (Hz, swept over attack + decay), `cutoff` / `cutoff_end` (low-pass Hz, 0 = open; noise is shaped by it), `attack`, `decay` (seconds to −40 dB), `delay`, `volume`, `wobble_rate` / `wobble_depth` (vibrato); missing keys take `SoundDef.LAYER_DEFAULTS`. Then `length`, `volume_db`, `variants` (takes baked), `variant_spread`, `pitch_jitter`, `size_pitch` (bigger dragons lower), `max_distance`, `bus` (`Effects` or `Music`). The registry reports unknown waves, keys or buses, no layers and a bad length or decay. The dragon's body sounds are found by the ids in `DragonSoundCues.ALL` (replace a file to change one); an ability names its breath roar or shot launch in `sound` and a shot's landing in `hit_sound`; an animal its cry (hurt and dying) in `cry_sound` (empty = silent); the registry reports a sound id that does not exist. A `loop` sound (at least 1 s) sounds steadily: no envelope or sweeps, only `tremolo_rate` / `tremolo_depth` (loudness swells, 0..1; also usable in one-off sounds, e.g. an insect's buzz), and its end is cross-faded into its start; keep `tremolo_rate` × `length` a whole number. The ambience plays the loops `wind` and `surf` by these ids (in a cave every Effects sound echoes instead; there is no cave sound); wildlife calls are named by biomes (`day_calls`, `night_calls`). Console: `ambience` (what is heard here), `ambience <id>` (a call 12 m away), `ambience busy <x>`. The music plays `music_drone` (a loop), `music_pad`, `music_pluck` and `music_bell` by these ids, each written at C (261 Hz; the drone 65.25 Hz) and played at other notes; its moods are in `MusicRules.MOODS`. Console: `music`, `music play`, `music stop`, `music mood <mood>`. Server cues by id: `hit`, `growl`, `mother_call`, `egg_cold`, `level_up`, `nest_built`; menus: `ui_click`. Console: `sound` (list), `sound <id> [loudness]` (play at the dragon). Check with `tools/test.sh -gselect=test_sound_synth` and the `sounds` scenario; listen with `tools/run.sh -- --seed=1` and `sound <id>` in the console.

## Castle style — `content/castles/<id>.tres` (`CastleDef`)

A style of human castle (see `docs/design/castles.md`). `biome_weights` (biome id → weight) says where it is built: castles stand only in biomes some style has a weight for, and each site picks a style by these weights. `footprint` (side, m) is at most `CastleSites.FOOTPRINT` (56 m, the size the site check looks at). Walls: `wall_height`, `wall_thickness` (thick enough to land on), `wall_piece` (long runs are cut into pieces this long, each breaking on its own). Towers: `tower_size`, `tower_height` (four corners), `side_towers` (0–3 more on each side without the gate), `gate_towers` (two flanking the gate). Gate: `gate_width`, `gate_height` (the gatehouse is 2 m over the walls). Keep: `keep_size`, `keep_height`, `keep_gap` (room to the back wall). Health per kind: `wall_health`, `tower_health`, `gate_health`, `keep_health`; `claw_ratio` is the share of a dragon's claw damage its stone takes (breath and shots: the ability's `stone_ratio`). `garrison` (human role id → count; roles come with `content/humans` in Phase 16), `catapults`, `stable`, and `clear_xp` (XP to each player within 600 m when its last human dies). Raids (Phase 21, `docs/design/raids.md`): `raid_range` (m, at most `RaidRules.SEARCH` 2000), `raid_days_min`/`raid_days_max` (in-game days between raids), `raid_base` + `raid_per_level` × level (raiders wanted, × the world ratio `raids`), `raid_keep` (share of the humans left that stays home), `raid_warning` (in-game hours before a raid that the war horn sounds; less than `raid_days_min` days), `raid_time` (in-game hours a party stays at the nest before it turns for home). A raid nobody sees is settled from the humans' `max_health`, `armour`, `bite_damage` and `attack_interval` and the mate species' `bite_damage`, `claw_damage` and `health_regen` (it heals between raids) (`RaidRules.settle`, check with `-gselect=test_raid_settle`; `tools/wiki.sh` refreshes the raid-size table in `docs/wiki/raids.md`). Farms (Phase 23, `docs/design/farms.md`): `farms_min`/`farms_max` (0–3; each castle draws a seeded count and gets that many farms 150–350 m out where the ground allows; check with `-gselect=test_farm_sites`, which prints every castle's farms on seed 1). Farms' defence and goods (Phase 28): `sally_max` (most soldiers sent when one of its farms raises the alarm), `store_capacity` (units its store holds; its farms' carts fill it, at least 1), `start_coin` (its purse at the start, Phase 29, `docs/design/economy.md`). Look: `stone_color`, `roof_color`. The registry reports a size too big, a gate or keep that does not fit, no or zero biome weights and unknown biomes. Check with `tools/test.sh -gselect=test_castle_layout` (every style must build a closed ring with one open gate) and `-gselect=test_castle_sites` (prints how many of each style seed 1 builds) and `-gselect=test_raid_rules`.

## Farm style — `content/farms/<id>.tres` (`FarmDef`)

A style of farm (see `docs/design/farms.md`). Each castle's farm sites (`FarmSites`, Phase 23) pick a style by `biome_weights` (biome id → weight; farms stand only in biomes some style has a weight for). Yard: `yard` (side, 16 m up to `FarmSites.YARD` 32 m, on an earth terrace), `fence_height`, `gate_width` (the gate is in the front, facing the castle; a lane from it to the middle stays clear). Buildings: `house_size`, `barn_size` (width, wall height, depth; the barn is the store), `store_capacity` (units the barn holds), `start_coin` (its purse at the start, Phase 29). Pens: `pens` (animal kind → head count, one fenced pen each with a gate on its inner side) and `pen_area` (kind → m² a head; others get `default_pen_area`). Fields: `plots` (wanted; fewer where the ground is too steep), `plot_size`, `max_field_slope` (degrees), `crop_weights` (crop id → weight). People: `farmers`. Health: `house_health`, `barn_health`, `well_health`, `fence_health` (yard fence, pen fences and gates), `claw_ratio`. Look: `wood_color`, `wall_color`, `roof_color`, `stone_color`, `soil_color`. The registry reports pen kinds that are no grazer or prey fauna, unknown crop ids, sizes out of range, no biome weights and unknown biomes. Check with `tools/test.sh -gselect=test_farm_layout` (every style must pack its barn, house, pens and well into its yard for 24 seeds) and `-gselect=test_farm_sites` (prints how many of each style seed 1 builds and how many plots are found).

## Crop — `content/crops/<id>.tres` (`CropDef`)

A field crop (Phase 26, `docs/design/farms.md`). Farm styles sow it by their `crop_weights`. A plot goes stubble → ploughed → sown → sprouting → growing → ripe; farmers plough, sow, water and harvest. Growth: `stage_hours` (three in-game hours: sown → sprouting, sprouting → growing, growing → ripe), `water_stages` (which of sown 2, sprouting 3, growing 4 wait for watering; the stage's time runs from the watering), `spoil_hours` (ripe and not harvested this long: back to stubble). Yield: `yield_good` (a `GoodDef` id) and `yield_amount` (units a farmer brings to the store; a part-eaten plot gives less). Food: `food` (a `FoodDef` id: make the food too) and `portions` (a ripe plot's portions for a dragon; growing: half). Look: `shape` (`grain`, `leafy`, `root`), `height` (ripe, m), `color_green`, `color_ripe`. The registry reports a wrong number of stage hours, unknown water stages or shapes, no yield, an unknown food and a yield that is no good. Check with `tools/test.sh -gselect=test_field_rules`.

## Farm good — `content/goods/<id>.tres` (`GoodDef`)

A good a farm's store holds (Phase 27, `docs/design/farms.md`): what crops yield (`CropDef.yield_good`) and animals give (`FaunaDef.produce`). `display_name`, `color`, `weight` (kg a unit, what a farmer carries), `food` (a `FoodDef` id a dragon gets by eating it from the store; empty: not food, as wool) and `portions` (food portions a unit gives; for a crop's good, the plot's portions / its yield), `base_price` (coin a unit where a store holds what it wants; prices run from half to twice it, Phase 29, `docs/design/economy.md`; over 0). A dragon raiding a store eats the most filling good first (food × portions). The registry reports a weight of 0, a food good without portions, an unknown food, and crops and animals naming a good that does not exist. Check with `tools/test.sh -gselect=test_goods`; run `tools/wiki.sh` for the wiki's goods table.

## Human soldier — `content/humans/<id>.tres` (`HumanDef`)

A human is a creature, so a `HumanDef` has every `FaunaDef` field (body, movement, senses, life, sound) and these rules on top:

- `behaviour` is `human` and `body` is `biped` (set by the class); `habitats` stays empty: only castle garrisons make humans (and the console `human <id>`). The id must not be an animal's.
- The melee weapon is the hunting group: `bite_damage` (per swing), `attack_range` (reach, m), `attack_interval` (one swing, s, over 0.2).
- `role` (`footman`, `archer`, `rider`, `horse_archer`, `knight`; garrisons in `CastleDef.garrison` count by role, and every role there must be a `HumanDef`), `weapon` (`sword`, `spear`, `axe`, `bow`, `lance`: its look and swing; a spear thrusts; a lance needs `mounted`), `shield`, `helmet` (`kettle`, `cap`, `hood`, `great`, `none`), `mail`, `plate` (breastplate, pauldrons, greaves: a look; toughness is `armour` and `breath_resist`).
- `armour` and `breath_resist` (0..0.9): damage taken × (1 − armour), breath and ability damage also × (1 − breath_resist).
- `sight` (m, an adult dragon; smaller dragons nearer), `morale` (0..1: how much loss before it runs), `alarm_radius` (m), `missile` (a `human` projectile ability, e.g. `arrow`; Phase 17 task 2 makes archers shoot it), `mounted` (Phase 19), `post` (`yard`: a garrison puts it on courtyard spots; `wall`: on the wall walk, where it keeps to its wall piece). A castle's `garrison` names roles: the human whose id is the role is spawned.
- Colours: `color_body` tunic, `color_belly` trousers, `color_detail` metal, `color_skin`, `color_hair`, `color_wood` (shafts, bows, shields, boots).
- `height` about 1.75 m (top of the head), `leg_length` about 0.85 m.

## Human player — `content/players/<id>.tres` (`HumanPlayerDef`)

What a player who plays a human is (`docs/design/human_player.md`, Phase 22). `human.tres` is the one played. It has the vital numbers every body has (`BodyDef`, the same names as a dragon's "Vitals" group: `max_health`, drains, `run_stamina`, `swim_stamina` (stamina per second swimming; dragons have 0), `swim_sprint_stamina`, `stamina_regen`, `eat_rate`, `drink_rate`, `fall_damage_speed`, `fall_lethal_speed`; `max_energy` near 0: a human has no ability bar), and: `look` (a `content/humans` id it is drawn as; the registry reports an unknown one), `height`, `radius` (its capsule), `walk_speed`, `run_speed`, `ground_accel`, `turn_rate`, `gravity`, `jump_speed`, `jump_stamina`, `max_fall_speed`, `air_control`, `swim_speed`, `swim_sprint_speed`, `swim_vertical_speed`, `swim_accel`, `float_depth`. The registry reports speeds below zero or out of order and a capsule shorter than it is wide. Check with `tools/test.sh -gselect=test_human_motion` and `tools/run_scenario.sh human_walk`. `weapons` lists what it carries (`content/weapons` ids, in switch order; it starts with the first).

## Weapon — `content/weapons/<id>.tres` (`WeaponDef`)

A weapon a human player carries (Phase 22 part C). `held` is the mesh in the hand (`HumanDef.WEAPONS`: `sword`, `spear`, `axe`, `bow`, `crossbow`, `lance`), `shield` a round shield on the left arm. "Attack": `damage` (a melee hit, or a missile's at a full draw), `reach` (m, chest to the target's body) and `arc` (degrees each side) for melee, `swing_time` (s between attacks, at least 0.2), `stamina` per attack. "Block" (melee only): `block_share` (0..0.95; 0 = cannot block), `block_arc`, `block_stamina` per blocked hit. "Missile": `missile` (an ability with `shooter` `human`, e.g. `arrow`, `bolt`), `missile_speed` (m/s at a full draw), `draw_time` (a bow: seconds to a full draw while held; with `reload`: seconds to load again after a shot), `min_draw` (a bow: a shorter draw shoots nothing). The registry reports bad numbers, a ranged weapon that blocks and an unknown missile. "Used": `use_on` `both`, `foot` (e.g. the crossbow) or `horse` (the lance); the switch key skips a weapon not usable now. "Lance": `couch` (hold the attack key to couch it; at `charge_min_speed` m/s or more the first body the tip meets is struck once for `damage` × speed / the horse's gallop); `held` `lance` needs `couch` and `use_on` `horse`. A player carries at most 8 weapons. Add its id to a player's `weapons` to carry it. Check with `tools/test.sh -gselect=test_weapon` and `tools/run_scenario.sh human_weapons`.

## Cloud kind — `content/clouds/<id>.tres` (`CloudDef`)

How often it appears (`weight` against `CloudField.CLEAR_WEIGHT`, `min_cover`), base height, width, depth ratio and height ranges, `shape` (one of `CloudDef.SHAPES`: heap, tower, sheet, bank, puffs, streaks), blob count and size, squash and lumpiness, `forms` (heaps: which of `CloudShape.HEAP_FORMS` a cloud may take), top and base colours, `haze` (share of the distance haze, storm clouds only) and `shadow` (0 = casts none). Changing a kind changes the sky of every world, which is fine: clouds are not saved. See `docs/design/clouds.md`.

## Weather kind — `content/weather/<id>.tres` (`WeatherDef`)

`weight` (chance of an 8-hour spell; 0 = console only), `cover` (cloud cover multiplier), `kinds` (cloud kind id → multiplier on its weight; the registry checks the ids), `overcast` (0..1, the grey deck), `rain` (0..1), `sun` (light multiplier), `grey` (how grey the sky turns, 0..1), `fog` (fog density multiplier). Changing weights changes every world's weather, which is fine: only the console's setting is saved. See `docs/design/clouds.md`, "Weather".

## Storm kind — `content/storms/<id>.tres` (`StormDef`)

`weight` (chance among storm kinds), `per_day` (storms a day on average, times the world ratio `storms`), size and path (`length`, `width`, `edge`, `speed`, `spawn_distance`, `aim_spread`, `grow_seconds`, `fade_seconds`), clouds (`cell`, the cloud kinds `shelf`, `tower`, `scud` — kinds with `weight` 0 so the normal sky never picks them — and `tower_front`, `tower_back`), look (`rain`, `sun`, `grey`, `fog`), wind (`push`, `gust`, `updraft`, `gust_scale`, `gust_rate`) and lightning (`strikes_per_minute`, `target_share`, `aim_miss`, `hit_radius`, `fire_chance`). The registry checks the cloud ids and the sizes. The storm on now is saved with its kind's id. See `docs/design/storms.md`.

## The player wiki

`docs/wiki/` shows most content in tables made from these files. After adding or changing content, run `tools/wiki.sh`; the unit test `test_wiki` fails until you do. A new kind of content, or a new field players should see, needs a table in `tools/wiki/wiki_tables.gd` and its marker on a page.

